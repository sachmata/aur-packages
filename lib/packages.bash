# Per-package upstream knowledge, sourced by check-updates and update-package.
#
# For each package directory <pkgname>:
#   upstream_<pkgname>          prints the latest upstream version as [epoch:]pkgver
#   update_<pkgname> <version>  edits ./PKGBUILD to that version, taking the
#                               pinned checksums from upstream's published
#                               metadata (signed where upstream signs it)

fetch() { curl -fsSL --retry 2 --max-time 60 "$@"; }

die() { echo "error: $*" >&2; return 1; }

# Prints [epoch:]pkgver from a package directory's .SRCINFO
local_version() {
  awk -F' = ' '
    $1 ~ /^\tepoch$/  { epoch = $2 }
    $1 ~ /^\tpkgver$/ { ver = $2 }
    END { print (epoch ? epoch ":" : "") ver }
  ' "$1/.SRCINFO"
}

# Highest Version: in a Debian Packages index read from stdin
apt_latest_version() { awk '/^Version:/ { print $2 }' | sort -V | tail -n1; }

# Prints <field> of the entry whose Version: matches the awk regex <version_re>,
# from a Debian Packages index read from stdin
apt_field() {
  # The regex goes through the environment: awk -v would process its escapes
  VERSION_RE="^Version: ${1}\$" awk -v field="$2" '
    BEGIN { RS = ""; FS = "\n"; re = ENVIRON["VERSION_RE"] }
    {
      matched = 0; value = ""
      for (i = 1; i <= NF; i++) {
        if ($i ~ re) matched = 1
        if (index($i, field ": ") == 1) value = substr($i, length(field) + 3)
      }
      if (matched) { print value; exit }
    }
  '
}

# Escapes the ERE metacharacters of a fixed string (e.g. the + in 4.0.3+p7)
ere_escape() { sed 's/[][\\.*^$+?(){}|]/\\&/g' <<<"$1"; }

# set_var NAME VALUE: rewrite NAME=VALUE in ./PKGBUILD, keeping its quoting
set_var() {
  local name=$1 value=$2
  grep -qE "^${name}=" PKGBUILD || die "${name}= not found in PKGBUILD" || return
  sed -i -E "s/^(${name}=)(['\"]?)[^'\"]*(['\"]?)\$/\1\2${value}\3/" PKGBUILD
  grep -qE "^${name}=['\"]?$(ere_escape "$value")['\"]?\$" PKGBUILD || die "failed to set ${name}"
}

# set_sum ARRAY HASH: replace the first checksum of ARRAY in ./PKGBUILD, which
# must sit on the same line as the opening "ARRAY=("
set_sum() {
  local array=$1 sum=$2
  [[ $sum =~ ^[0-9a-f]{64}([0-9a-f]{64})?$ ]] || die "invalid checksum for ${array}: '${sum}'" || return
  grep -qE "^${array}=\('[0-9a-f]+'" PKGBUILD || die "${array}=('<checksum>' not found in PKGBUILD" || return
  sed -i -E "s/^(${array}=\(')[0-9a-f]+'/\1${sum}'/" PKGBUILD
  grep -qE "^${array}=\('${sum}'" PKGBUILD || die "failed to set ${array}"
}

# set_sum_at ARRAY INDEX HASH: replace the INDEX-th (0-based) checksum of ARRAY
# in ./PKGBUILD, where the array lists one quoted checksum per line
set_sum_at() {
  local array=$1 index=$2 sum=$3 tmp
  [[ $sum =~ ^[0-9a-f]{64}([0-9a-f]{64})?$ ]] || die "invalid checksum for ${array}[${index}]: '${sum}'" || return
  tmp=$(awk -v array="$array" -v index_="$index" -v sum="$sum" '
    index($0, array "=(") == 1 { inarray = 1; n = 0 }
    inarray && match($0, /'"'"'[0-9a-f]+'"'"'/) {
      if (n == index_) { $0 = substr($0, 1, RSTART) sum substr($0, RSTART + RLENGTH - 1); done = 1 }
      n++
    }
    inarray && /\)/ { inarray = 0 }
    { print }
    END { exit !done }
  ' PKGBUILD) || die "${array}[${index}] checksum not found in PKGBUILD" || return
  printf '%s\n' "$tmp" > PKGBUILD
}

# --- claude-code --------------------------------------------------------------

_claude_code_releases=https://downloads.claude.ai/claude-code-releases

upstream_claude-code() {
  fetch "${_claude_code_releases}/latest"
}

update_claude-code() {
  local ver=$1 manifest
  # Signed by Anthropic; makepkg verifies the signature and prepare() rechecks
  # the binary against it at build time
  manifest=$(fetch "${_claude_code_releases}/${ver}/manifest.json") || return
  [[ $(jq -r .version <<<"$manifest") == "$ver" ]] || die "manifest is not for ${ver}" || return

  set_var pkgver "$ver" &&
    set_sum sha256sums_x86_64 "$(jq -r '.platforms["linux-x64"].checksum' <<<"$manifest")" &&
    set_sum sha256sums_aarch64 "$(jq -r '.platforms["linux-arm64"].checksum' <<<"$manifest")"
}

# --- claude-desktop -----------------------------------------------------------

_claude_desktop_dists=https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable

upstream_claude-desktop() {
  fetch "${_claude_desktop_dists}/main/binary-amd64/Packages" | apt_latest_version
}

update_claude-desktop() {
  local ver=$1 re amd64 arm64
  re=${ver//./\\.}
  # Listed in the Packages indexes covered by the signed Release file;
  # makepkg and prepare() verify that chain at build time
  amd64=$(fetch "${_claude_desktop_dists}/main/binary-amd64/Packages" | apt_field "$re" SHA256) || return
  arm64=$(fetch "${_claude_desktop_dists}/main/binary-arm64/Packages" | apt_field "$re" SHA256) || return

  set_var pkgver "$ver" &&
    set_sum sha256sums_x86_64 "$amd64" &&
    set_sum sha256sums_aarch64 "$arm64"
}

# --- docker-credential-secretservice-bin --------------------------------------

_docker_credential_repo=docker/docker-credential-helpers

upstream_docker-credential-secretservice-bin() {
  fetch "https://api.github.com/repos/${_docker_credential_repo}/releases/latest" |
    jq -er '.tag_name | ltrimstr("v")'
}

update_docker-credential-secretservice-bin() {
  local ver=$1 checksums license amd64 arm64
  # Upstream publishes checksums.txt with each release, but signs nothing
  checksums=$(fetch "https://github.com/${_docker_credential_repo}/releases/download/v${ver}/checksums.txt") || return
  amd64=$(awk -v f="*docker-credential-secretservice-v${ver}.linux-amd64" '$2 == f { print $1 }' <<<"$checksums")
  arm64=$(awk -v f="*docker-credential-secretservice-v${ver}.linux-arm64" '$2 == f { print $1 }' <<<"$checksums")
  license=$(fetch "https://raw.githubusercontent.com/${_docker_credential_repo}/v${ver}/LICENSE" | sha256sum | cut -d' ' -f1) || return

  set_var pkgver "$ver" &&
    set_sum sha256sums "$license" &&
    set_sum sha256sums_x86_64 "$amd64" &&
    set_sum sha256sums_aarch64 "$arm64"
}

# --- anthropic-cli-bin --------------------------------------------------------

_anthropic_cli_repo=anthropics/anthropic-cli

upstream_anthropic-cli-bin() {
  fetch "https://api.github.com/repos/${_anthropic_cli_repo}/releases/latest" |
    jq -er '.tag_name | ltrimstr("v")'
}

update_anthropic-cli-bin() {
  local ver=$1 checksums entry carch goarch sum
  # Upstream publishes ant_<version>_checksums.txt with each release, but signs
  # nothing
  checksums=$(fetch "https://github.com/${_anthropic_cli_repo}/releases/download/v${ver}/ant_${ver}_checksums.txt") || return

  set_var pkgver "$ver" || return
  for entry in x86_64:amd64 aarch64:arm64 i686:386 armv6h:armv6; do
    carch=${entry%%:*} goarch=${entry#*:}
    sum=$(awk -v f="ant_${ver}_linux_${goarch}.tar.gz" '$2 == f { print $1 }' <<<"$checksums")
    set_sum "sha256sums_${carch}" "$sum" || return
  done
}

# --- spotify ------------------------------------------------------------------

_spotify_packages=https://repository.spotify.com/dists/testing/non-free/binary-amd64/Packages

upstream_spotify() {
  # Debian version 1:1.3.4.258.gc60b10b0946a -> 1:1.3.4.258 (the commit is _commit)
  fetch "$_spotify_packages" | apt_latest_version | sed -E 's/\.g[0-9a-f]+$//'
}

update_spotify() {
  local ver=$1 epoch pkgver packages debver sum
  epoch=${ver%%:*}
  pkgver=${ver#*:}
  [[ $ver == *:* ]] || die "spotify version needs an epoch, e.g. 1:${ver}" || return

  # Listed in the Packages index covered by the signed Release file;
  # makepkg and prepare() verify that chain at build time
  packages=$(fetch "$_spotify_packages") || return
  debver=$(apt_field "${epoch}:${pkgver//./\\.}\\.g[0-9a-f]+" Version <<<"$packages")
  [[ -n $debver ]] || die "spotify ${ver} not found in the repository" || return
  sum=$(apt_field "${debver//./\\.}" SHA512 <<<"$packages")

  set_var pkgver "$pkgver" &&
    set_var epoch "$epoch" &&
    set_var _commit "${debver##*.}" &&
    set_sum sha512sums "$sum"
}

# --- gpvpn --------------------------------------------------------------------

# Own private repository (https://github.com/sachmata/gpvpn), read over ssh
_gpvpn_repo=git@github.com:sachmata/gpvpn.git

upstream_gpvpn() {
  # Release tags only (v1.2.3): not other v-prefixed names or pre-releases,
  # which sort -V would rank above the release and pacman can't take as pkgver
  git ls-remote --tags --refs "$_gpvpn_repo" |
    sed -nE 's|.*\trefs/tags/v([0-9]+(\.[0-9]+)*)$|\1|p' | sort -V | tail -n1
}

update_gpvpn() {
  local ver=$1 refs commit
  # Tags are unsigned, so pin the commit the tag points to; prepare() checks
  # the tag still matches at build time. An annotated tag's commit is its
  # peeled ^{} line; a lightweight tag has only the plain line.
  refs=$(git ls-remote "$_gpvpn_repo" "refs/tags/v${ver}" "refs/tags/v${ver}^{}") || return
  commit=$(awk -v t="refs/tags/v${ver}" '
    $2 == t "^{}" { peeled = $1 }
    $2 == t       { plain = $1 }
    END           { print (peeled ? peeled : plain) }
  ' <<<"$refs")
  [[ $commit =~ ^[0-9a-f]{40}$ ]] || die "tag v${ver} not found in ${_gpvpn_repo}" || return

  set_var pkgver "$ver" &&
    set_var _commit "$commit"
}

# --- openfoam-com -------------------------------------------------------------

# Releases are tags OpenFOAM-v<api>, patch releases OpenFOAM-v<api>.<yymmdd>;
# pkgver is the part after "OpenFOAM-". Upstream signs nothing, so PKGBUILD pins
# the commit the tag points to, and prepare() checks the tag still names it.
# The bundled submodules are pinned at the commits that commit records.
_openfoam_com_repo=https://gitlab.com/openfoam/core/openfoam.git
# PKGBUILD variable for each bundled submodule's path
_openfoam_com_submodules=(
  plugins/cfmesh:_commit_cfmesh
  modules/adios:_commit_adios
  modules/OpenQBMM:_commit_OpenQBMM
  modules/visualization:_commit_visualization
  modules/external-solver:_commit_external_solver
  plugins/bindings/pybFoam:_commit_pybFoam
  plugins/bindings/pyOFTools:_commit_pyOFTools
  plugins/bindings/vtk-hdf:_commit_vtk_hdf
)

upstream_openfoam-com() {
  # Only v<digits>[.<digits>] tags: not the odd underscore patch tags of
  # v2012, or anything pacman couldn't order
  git ls-remote --tags --refs "$_openfoam_com_repo" 'OpenFOAM-v*' |
    sed -nE 's|.*\trefs/tags/OpenFOAM-(v[0-9]+(\.[0-9]+)?)$|\1|p' | sort -V | tail -n1
}

update_openfoam-com() {
  local ver=$1 refs commit tag
  [[ $ver =~ ^v[0-9]+(\.[0-9]+)?$ ]] ||
    die "openfoam-com version must look like v2606, not '${ver}'" || return
  tag=refs/tags/OpenFOAM-${ver}
  # An annotated tag's commit is its peeled ^{} line; a lightweight tag has
  # only the plain line
  refs=$(git ls-remote "$_openfoam_com_repo" "$tag" "${tag}^{}") || return
  commit=$(awk -v t="$tag" '
    $2 == t "^{}" { peeled = $1 }
    $2 == t       { plain = $1 }
    END           { print (peeled ? peeled : plain) }
  ' <<<"$refs")
  [[ $commit =~ ^[0-9a-f]{40}$ ]] || die "tag OpenFOAM-${ver} not found in ${_openfoam_com_repo}" || return

  # Read the submodule commits (gitlinks) from a shallow, blobless fetch of
  # the release commit: about 2 MB
  local tmp gitlinks entry path var sub
  tmp=$(mktemp -d) || return
  if ! git init -q "$tmp" ||
    ! git -C "$tmp" fetch -q --depth=1 --filter=blob:none "$_openfoam_com_repo" "$commit" ||
    ! gitlinks=$(git -C "$tmp" ls-tree -r "$commit"); then
    rm -rf "$tmp"
    die "could not read the submodules of OpenFOAM-${ver} (${commit})" || return
  fi
  rm -rf "$tmp"

  set_var pkgver "$ver" &&
    set_var _commit "$commit" || return
  for entry in "${_openfoam_com_submodules[@]}"; do
    path=${entry%%:*} var=${entry#*:}
    sub=$(awk -v p="$path" '$2 == "commit" && $4 == p { print $3 }' <<<"$gitlinks")
    [[ $sub =~ ^[0-9a-f]{40}$ ]] ||
      die "OpenFOAM-${ver} has no submodule ${path}" || return
    set_var "$var" "$sub" || return
  done
}

# --- btrustbiss ---------------------------------------------------------------

# Upstream signs nothing. Its software page links the archive (an unversioned
# URL) and Checksum-SHA256-BISS<digits>.txt, which lists the archive's SHA-256.
_btrustbiss_page=https://b-trust.bg/en/services/software
_btrustbiss_archive=BtrustPrivateFile/24/docs/B-TrustBISS.tar

upstream_btrustbiss() {
  fetch "$_btrustbiss_page" |
    sed -nE 's/.*Verify your download \(v\.([0-9]+(\.[0-9]+)+)\).*/\1/p' | head -n1
}

update_btrustbiss() {
  local ver=$1 page path checksums sum
  page=$(fetch "$_btrustbiss_page") || return
  # PKGBUILD downloads this URL; fail if the page stopped linking it
  grep -qF "$_btrustbiss_archive" <<<"$page" ||
    die "${_btrustbiss_page} no longer links ${_btrustbiss_archive}: update source= by hand" || return
  path=$(grep -oE 'BtrustPrivateFile/[0-9]+/docs/Checksum-SHA256-BISS[0-9]+\.txt' <<<"$page" | head -n1)
  [[ $path == *"BISS${ver//./}.txt" ]] ||
    die "the checksum file linked from ${_btrustbiss_page} is not for ${ver}: '${path}'" || return
  checksums=$(fetch "https://www.b-trust.bg/attachments/${path}" | tr -d '\r') || return
  sum=$(awk -v f="B-TrustBISS-${ver}.tar" '$2 == f && /\(Linux Archive DEB\)/ { print tolower($1) }' <<<"$checksums")

  set_var pkgver "$ver" &&
    set_sum sha256sums "$sum"
}

# --- sac-core -----------------------------------------------------------------

# Thales doesn't publish the Linux client openly: the AUR package tracks the
# certificate authorities' mirrors, and its host moves (id.ee, DigiCert,
# GlobalSign). Its version and source URL are taken as hints only: the zip's
# checksum is pinned from the download, and prepare() checks Thales's PGP
# signature on the .deb inside, which is what makes a build trustworthy.
_sac_core_aur=https://aur.archlinux.org/cgit/aur.git/plain/.SRCINFO?h=sac-core

upstream_sac-core() {
  fetch "$_sac_core_aur" | awk -F' = ' '$1 ~ /^\tpkgver$/ { print $2; exit }'
}

update_sac-core() {
  local ver=$1 srcinfo url sum
  srcinfo=$(fetch "$_sac_core_aur") || return
  [[ $(awk -F' = ' '$1 ~ /^\tpkgver$/ { print $2; exit }' <<<"$srcinfo") == "$ver" ]] ||
    die "the AUR's sac-core is not at ${ver}" || return
  url=$(awk -F' = ' '$1 ~ /^\tsource$/ && $2 ~ /\.zip$/ { sub(/^[^:]*::/, "", $2); print $2; exit }' <<<"$srcinfo")
  [[ $url =~ ^https://[^[:space:]\"\'\|\&]+\.zip$ ]] || die "no usable .zip source in the AUR's sac-core: '${url}'" || return
  sum=$(fetch "$url" | sha256sum | cut -d' ' -f1) || return

  set_var pkgver "$ver" || return
  grep -qE '^source=\("SAC-Linux-\$\{pkgver\}\.zip::' PKGBUILD || die 'source=("SAC-Linux-${pkgver}.zip::... not found in PKGBUILD' || return
  sed -i -E "s|^(source=\(\"SAC-Linux-\\\$\{pkgver\}\.zip::)[^\"]*\"|\1${url}\"|" PKGBUILD
  grep -qF "::${url}\"" PKGBUILD || die "failed to set the source URL" || return
  set_sum sha256sums "$sum"
}

# --- antigravity --------------------------------------------------------------

# Google signs nothing and the download page links only a .tar.gz with no
# checksum. The app's auto-updater manifest (unsigned, over HTTPS) lists the
# current release's AppImage (its .deb before 2.42.0) with its SHA-512 (base64),
# and only the current one: older versions can't be pinned from it.
_antigravity_manifest=https://antigravity-hub-auto-updater-974169037036.us-central1.run.app/manifest/latest-x64-linux.yml

upstream_antigravity() {
  fetch "$_antigravity_manifest" | sed -nE 's/^version: ([0-9]+(\.[0-9]+)+)$/\1/p'
}

update_antigravity() {
  local ver=$1 manifest url build b64 sum
  manifest=$(fetch "$_antigravity_manifest") || return
  [[ $(sed -n 's/^version: //p' <<<"$manifest") == "$ver" ]] ||
    die "the update manifest is not for ${ver} (it lists only the latest release)" || return
  # The AppImage's entry: "  - url: <url>" followed by "    sha512: <base64>"
  url=$(awk '$1 == "-" && $2 == "url:" && $3 ~ /\/Antigravity\.AppImage$/ { print $3; exit }' <<<"$manifest")
  b64=$(awk '$1 == "-" && $2 == "url:" { appimage = ($3 ~ /\/Antigravity\.AppImage$/) }
             appimage && $1 == "sha512:" { print $2; exit }' <<<"$manifest")
  # PKGBUILD builds this URL from pkgver and _build
  [[ $url =~ ^https://storage\.googleapis\.com/antigravity-public/antigravity-hub/${ver//./\\.}-([0-9]+)/linux-x64/Antigravity\.AppImage$ ]] ||
    die "unexpected AppImage URL in the update manifest: '${url}'" || return
  build=${BASH_REMATCH[1]}
  sum=$(base64 -d <<<"$b64" 2>/dev/null | od -An -v -tx1 | tr -d ' \n')

  set_var pkgver "$ver" &&
    set_var _build "$build" &&
    set_sum sha512sums_x86_64 "$sum"
}

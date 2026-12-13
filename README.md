# aur-packages

Personal AUR package customizations, one directory per package.

## Packages

| Package | Vendored from | AUR commit | Version |
| --- | --- | --- | --- |
| [spotify](spotify/) | https://aur.archlinux.org/spotify.git | `0af779c` | 1:1.2.96.518-2 |
| [docker-credential-secretservice-bin](docker-credential-secretservice-bin/) | https://aur.archlinux.org/docker-credential-secretservice-bin.git | `a8ab347` | 0.9.9-1 |
| [claude-code](claude-code/) | https://aur.archlinux.org/claude-code.git | `9a43483` | 2.1.296-1 |
| [claude-desktop](claude-desktop/) | https://aur.archlinux.org/claude-desktop.git | `20669f6` | 2.31226.1-1 |
| [anthropic-cli-bin](anthropic-cli-bin/) | https://aur.archlinux.org/anthropic-cli-bin.git | `a7a89fb` | 1.42.0-1 |
| [openfoam-com](openfoam-com/) | https://aur.archlinux.org/openfoam-com.git | `cbd6f08` | v2606-1 |
| [gpvpn](gpvpn/) | own: https://github.com/sachmata/gpvpn (not on the AUR) | — | 0.7.1-1 |
| [btrustbiss](btrustbiss/) | https://aur.archlinux.org/btrustbiss.git | `a2d90ef` | 3.46-1 |
| [sac-core](sac-core/) | https://aur.archlinux.org/sac-core.git | `9cf0670` | 10.9.6885-1 |
| [antigravity](antigravity/) | https://aur.archlinux.org/antigravity.git | `25153e0` | 2.40.0-1 |

## Checking for updates

```sh
./check-updates            # all packages
./check-updates <package>  # selected packages
```

Compares each package's `pkgver` with the latest upstream release. It exits 1 when an update is available and 2 when an upstream check failed.

## Updating a package

```sh
./update-package <package>             # to the latest upstream release
./update-package <package> <version>   # to a specific version
./update-package --no-build <package>  # edit only, skip the build
git commit -am 'Update <package> to <version>-1' && git push
paru -Syu
```

`paru -Syu` pulls this repository, builds the new version into the local repository and installs it (see [Installing with paru](#installing-with-paru)).

`update-package` sets `pkgver`, resets `pkgrel` to 1, pins the new checksums from upstream's published metadata (Anthropic's signed release manifest and apt index, Spotify's signed apt index, the GitHub releases' `checksums.txt`, Antigravity's update manifest, the commit of OpenFOAM's release tag and the submodule commits it records), regenerates `.SRCINFO` and builds the package, which verifies upstream's signatures. If an edit fails, `PKGBUILD` and `.SRCINFO` are restored.

Don't use `updpkgsums` on packages with `SKIP` entries for repository metadata: it replaces them with fixed hashes that break the build once upstream publishes a new release.

The per-package logic lives in `lib/packages.bash`: an `upstream_<pkgname>` function that prints the latest version, used by both scripts, and an `update_<pkgname>` function that updates the `PKGBUILD`.

## Building

```sh
cd <package>
makepkg -f
```

A test build only; install through paru (below), so the package lands in the local repository.

## Installing with paru

Some of these packages also exist in a sync repository (e.g. `claude-code` and `claude-desktop` in `cachyos`), and `pacman -Syu` would replace a local build with the repository one. To prevent that, paru builds this repository's packages into a local pacman repository listed above all others, and checks this git repository for their updates.

This takes two repositories with different jobs:

- `sachmata` is this git repository, a PKGBUILD repository known only to paru (`paru.conf`). Paru compares its pushed `.SRCINFO` with the installed versions and builds from its `PKGBUILD`s. Pacman can't build, so it can't use it.
- `sachmata-local` is a pacman repository of built packages (`pacman.conf`, and `LocalRepo` in `paru.conf`). Paru adds each build to it and pacman installs from it. Being listed first keeps your builds ahead of `cachyos`; a package installed as a loose file with `pacman -U` would be replaced by a newer sync-repository version.

1. Create the local repository:

   ```sh
   sudo install -d -o $USER -g $USER /var/lib/repo/sachmata-local
   ```

2. In `/etc/pacman.conf`, add it **above the first other repository** (pacman takes a package from the first repository that has it):

   ```ini
   [sachmata-local]
   SigLevel = Optional TrustAll
   Server = file:///var/lib/repo/sachmata-local
   ```

3. In `~/.config/paru/paru.conf` (paru reads only this file when it exists, so copy the options from `/etc/paru.conf` too):

   ```ini
   [options]
   LocalRepo = sachmata-local

   [sachmata]
   Url = ssh://git@github.com/sachmata/aur-packages.git
   SkipReview
   ```

   paru needs a URL with a scheme; `git@github.com:...` fails with `relative URL without a base`.

   `SkipReview` turns off paru's diff review for this repository: its changes are reviewed when they are committed here. Paru's review of PKGBUILD repositories also marks the pre-merge commit as seen, so every diff would be shown again on the next upgrade.

4. Download this repository's PKGBUILDs, and import the upstream signing keys (makepkg checks signatures against your keyring):

   ```sh
   paru -Sy --pkgbuilds
   gpg --import ~/.cache/paru/clone/repo/sachmata/*/keys/pgp/*.asc
   ```

   `--pkgbuilds` limits the refresh to PKGBUILD repositories. A plain `-Sy` would also sync `sachmata-local`, whose database doesn't exist until paru adds the first package, and fail with `failed retrieving file 'sachmata-local.db'`.

5. Install the first package without `-y`, so paru builds it and creates the database:

   ```sh
   paru -S sachmata/<package>
   ```

   From then on, install with `paru -Sy sachmata/<package>`; `paru -Syu` upgrades them from this repository's pushed `.SRCINFO`, ahead of the AUR.

`paru -Qu` doesn't give the PKGBUILD repository priority: it reports AUR versions of these packages (e.g. a newer AUR `pkgrel`) and misses this repository's updates. Check with `paru -Syu`, which lists the upgrades before asking.

Don't list these packages in `IgnorePkg`: paru honours it too and would skip their upgrades.

### Removing a package

`LocalRepo` puts every package paru builds into `sachmata-local`, including AUR packages and their build-only dependencies, and uninstalling doesn't remove them. Paru keeps checking them against the AUR (e.g. `:: marked out of date: <package>` for a package no longer installed). After uninstalling, remove it from the local repository too:

```sh
repo-remove /var/lib/repo/sachmata-local/sachmata-local.db.tar.gz <package>
rm /var/lib/repo/sachmata-local/<package>-*.pkg.tar.zst
rm -rf ~/.cache/paru/clone/<package>   # paru's AUR clone, if any
sudo pacman -Sy
```

`pacman -Sl sachmata-local` lists the repository; entries without `[installed]` are leftovers.

## Adding a package

Copy the package files from the AUR, without its git history:

```sh
git clone https://aur.archlinux.org/<package>.git /tmp/<package>
git -C /tmp/<package> log -1 --format=%h   # record in the table above
rm -rf /tmp/<package>/.git
cp -r /tmp/<package> <package>
```

Add a row to the table above with the AUR source, the commit and the version it was based on, and `upstream_<pkgname>` and `update_<pkgname>` functions to `lib/packages.bash`. Once pushed, install it with `paru -Sy sachmata/<package>`.

For a package of your own project, follow "Own packages" in `AGENTS.md` instead of copying from the AUR.

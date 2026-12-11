#!/bin/sh
# B-Trust BISS (Browser Independent Signing Service) on Arch's Java 17.
#
# Upstream's .deb runs the jar on a jpackage-bundled Java 17.0.2 runtime
# (/opt/btrustbiss/bin/BISS); this package drops that runtime. The options
# below are upstream's lib/app/BISS.cfg (pkgver @PKGVER@), unchanged.
#
# BISS keeps its lock file, settings and log in <user.home>/AppData/Roaming/BISS/
# (hardcoded in the jar), and JavaFX unpacks its natives to <user.home>/.openjfx.
# user.home is only used for those, so point it at an XDG data directory to keep
# them out of $HOME. The process's HOME is unchanged, so the PKCS#11 modules and
# the file dialogs see the real home.
_home=${XDG_DATA_HOME:-$HOME/.local/share}/btrustbiss
mkdir -p "$_home"
# One-time move of data from before this change
if [ -d "$HOME/AppData/Roaming/BISS" ] && [ ! -e "$_home/AppData/Roaming/BISS" ]; then
    mkdir -p "$_home/AppData/Roaming" &&
        mv "$HOME/AppData/Roaming/BISS" "$_home/AppData/Roaming/" &&
        rmdir "$HOME/AppData/Roaming" "$HOME/AppData" 2>/dev/null
fi

# Added: -Dserver.address=127.0.0.1. Upstream listens on all interfaces
# (*:53952), exposing the signing service to the network; the B-Trust pages
# only connect to https://localhost:53952, which reaches 127.0.0.1.
exec /usr/lib/jvm/java-17-openjdk/bin/java \
    -Duser.home="$_home" \
    -Dserver.address=127.0.0.1 \
    -Djpackage.app-version=@PKGVER@ \
    --add-modules java.smartcardio \
    --add-exports java.smartcardio/javax.smartcardio=ALL-UNNAMED \
    --add-exports java.base/sun.security.x509=ALL-UNNAMED \
    --add-exports java.base/sun.security.pkcs=ALL-UNNAMED \
    --add-exports java.base/sun.security.pkcs10=ALL-UNNAMED \
    -Dserver.ssl.key-store-password=ZgslZ6E0Rd \
    --add-exports java.base/sun.security.util=ALL-UNNAMED \
    --add-opens java.base/java.nio.charset=ALL-UNNAMED \
    --add-opens java.base/java.security.cert=ALL-UNNAMED \
    --add-opens java.smartcardio/sun.security.smartcardio=ALL-UNNAMED \
    -Dbiss.version=@PKGVER@ \
    -Dspring.profiles.active=linux \
    -jar /opt/btrustbiss/lib/app/biss-@PKGVER@.jar "$@"

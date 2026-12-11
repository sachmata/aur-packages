#!/bin/sh
# B-Trust BISS (Browser Independent Signing Service) on Arch's Java 17.
#
# Upstream's .deb runs the jar on a jpackage-bundled Java 17.0.2 runtime
# (/opt/btrustbiss/bin/BISS); this package drops that runtime. The options
# below are upstream's lib/app/BISS.cfg (pkgver @PKGVER@), unchanged.
#
# BISS keeps its lock file, settings and log in ~/AppData/Roaming/BISS/: the
# paths are hardcoded in the jar.
#
# Added: -Dserver.address=127.0.0.1. Upstream listens on all interfaces
# (*:53952), exposing the signing service to the network; the B-Trust pages
# only connect to https://localhost:53952, which reaches 127.0.0.1.
exec /usr/lib/jvm/java-17-openjdk/bin/java \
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

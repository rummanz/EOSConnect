#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PKG_NAME="eos-connect"
VERSION="$(grep -m1 "version:" meson.build | sed -E "s/.*version: '([^']+)'.*/\1/")"
ARCH="$(dpkg --print-architecture)"
MULTIARCH="$(dpkg-architecture -qDEB_HOST_MULTIARCH 2>/dev/null || gcc -print-multiarch)"
BUILD_DIR="$ROOT/build-deb"
DIST_DIR="$ROOT/dist"
STAGE_DIR="$DIST_DIR/${PKG_NAME}_${VERSION}_${ARCH}"
DEB_FILE="$DIST_DIR/${PKG_NAME}_${VERSION}_${ARCH}.deb"
WORK_DIR="$ROOT/build-deb/.packaging"

if [ -z "$VERSION" ]; then
    echo "Unable to determine project version from meson.build" >&2
    exit 1
fi

rm -rf "$BUILD_DIR" "$STAGE_DIR"
mkdir -p "$DIST_DIR" "$WORK_DIR/debian"

meson setup "$BUILD_DIR" --prefix=/usr --buildtype=release
ninja -C "$BUILD_DIR"
DESTDIR="$STAGE_DIR" meson install -C "$BUILD_DIR" --no-rebuild

mkdir -p "$STAGE_DIR/usr/share/doc/$PKG_NAME"

cat > "$STAGE_DIR/usr/share/doc/$PKG_NAME/copyright" <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: EOSConnect
Source: https://github.com/rummanz/EOSConnect

Files: *
Copyright: 2018-2026 EOSConnect contributors
License: GPL-2+
 On Debian systems, the complete text of the GNU General Public License
 version 2 can be found in "/usr/share/common-licenses/GPL-2".
EOF

cat > "$STAGE_DIR/usr/share/doc/$PKG_NAME/changelog" <<EOF
$PKG_NAME ($VERSION) unstable; urgency=medium

  * Initial public release.

 -- rummanz <rummanz@users.noreply.github.com>  Tue, 01 Dec 2026 00:00:00 +0000
EOF
gzip -9n "$STAGE_DIR/usr/share/doc/$PKG_NAME/changelog"

# Strip the installed binaries like a normal Debian build would.
if command -v strip >/dev/null 2>&1; then
    strip --strip-unneeded "$STAGE_DIR/usr/bin/com.github.gyan000.eos-connect"
    strip --strip-unneeded "$STAGE_DIR/usr/lib/$MULTIARCH/wingpanel/libeos-connect-wingpanel.so"
fi

# Let dpkg compute the shared-library dependencies from the installed binaries.
cat > "$WORK_DIR/debian/control" <<EOF
Source: $PKG_NAME
Section: utils
Priority: optional
Maintainer: rummanz <rummanz@users.noreply.github.com>
Standards-Version: 4.6.2

Package: $PKG_NAME
Architecture: any
Depends: \${shlibs:Depends}, \${misc:Depends}
EOF

SHLIBS_DEPS="$(cd "$WORK_DIR" && dpkg-shlibdeps -O \
    -e"$STAGE_DIR/usr/bin/com.github.gyan000.eos-connect" \
    -e"$STAGE_DIR/usr/lib/$MULTIARCH/wingpanel/libeos-connect-wingpanel.so" \
    2>/dev/null | sed -n 's/^shlibs:Depends=//p')"

if [ -z "$SHLIBS_DEPS" ]; then
    echo "Unable to compute shared-library dependencies" >&2
    exit 1
fi

INSTALLED_SIZE="$(du -sk "$STAGE_DIR" | cut -f1)"

mkdir -p "$STAGE_DIR/DEBIAN"
cat > "$STAGE_DIR/DEBIAN/control" <<EOF
Package: $PKG_NAME
Version: $VERSION
Architecture: $ARCH
Maintainer: rummanz <rummanz@users.noreply.github.com>
Installed-Size: $INSTALLED_SIZE
Depends: $SHLIBS_DEPS, libglib2.0-bin
Section: utils
Priority: optional
Homepage: https://github.com/rummanz/EOSConnect
Description: KDE Connect client for elementary OS
 EOSConnect is a GTK KDE Connect client written in Vala. It discovers,
 pairs with, and connects to KDE Connect-compatible Android devices, and
 provides file transfer, SMS, notifications, media control, remote input,
 and other plugins.
 .
 This package also installs the optional Wingpanel indicator when the
 Wingpanel development files are available at build time.
EOF

cat > "$STAGE_DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e

if command -v glib-compile-schemas >/dev/null 2>&1; then
    glib-compile-schemas /usr/share/glib-2.0/schemas || true
fi

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database /usr/share/applications || true
fi

exit 0
EOF

cat > "$STAGE_DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e

if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
    if command -v glib-compile-schemas >/dev/null 2>&1; then
        glib-compile-schemas /usr/share/glib-2.0/schemas || true
    fi

    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database /usr/share/applications || true
    fi
fi

exit 0
EOF

chmod 0755 "$STAGE_DIR/DEBIAN/postinst" "$STAGE_DIR/DEBIAN/postrm"

# Normalize permissions so the package does not inherit the build umask.
find "$STAGE_DIR" -type d -exec chmod 0755 {} +
find "$STAGE_DIR" -type f -exec chmod 0644 {} +
chmod 0755 "$STAGE_DIR/usr/bin/com.github.gyan000.eos-connect"
chmod 0755 "$STAGE_DIR/DEBIAN/postinst" "$STAGE_DIR/DEBIAN/postrm"

dpkg-deb --build --root-owner-group "$STAGE_DIR" "$DEB_FILE"

echo
echo "Built $DEB_FILE"
dpkg-deb --info "$DEB_FILE"

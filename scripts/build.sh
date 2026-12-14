#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
stage="$(mktemp -d .build/package.XXXXXXXX)"
trap 'rm -rf -- "$stage"' EXIT
name='X87 键盘助手'
app="$stage/$name.app"
binary="$app/Contents/MacOS/$name"
archive="X87-Keyboard-macOS-universal.zip"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
plutil -lint Resources/Info.plist
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/按键说明.txt "$app/Contents/Resources/"
swift scripts/icon.swift "$stage/AppIcon.iconset"
iconutil -c icns -o "$app/Contents/Resources/AppIcon.icns" "$stage/AppIcon.iconset"
for arch in arm64 x86_64; do
    swiftc -O -warnings-as-errors -target "${arch}-apple-macosx14.0" \
        -module-name X87Keyboard -o "$stage/$arch" Sources/*.swift
done
lipo -create "$stage/arm64" "$stage/x86_64" -output "$binary"
for arch in arm64 x86_64; do
    lipo "$binary" -verify_arch "$arch"
done
codesign --force --sign - --identifier local.x87.keyboard "$app"
codesign --verify --strict --deep --all-architectures "$app"
# Mark Chinese paths as UTF-8 for Finder and third-party ZIP readers alike.
python3 - "$app" "$stage/$archive" <<'PY'
from pathlib import Path
from sys import argv
from zipfile import ZIP_DEFLATED, ZipFile

bundle = Path(argv[1])
with ZipFile(argv[2], "w", compression=ZIP_DEFLATED) as archive:
    for path in sorted(bundle.rglob("*")):
        if path.is_file():
            archive.write(path, path.relative_to(bundle.parent))
PY
ditto -x -k "$stage/$archive" "$stage/extracted"
codesign --verify --strict --deep --all-architectures "$stage/extracted/$name.app"
test -x "$stage/extracted/$name.app/Contents/MacOS/$name"
mv "$stage/$archive" "dist/$archive"
(
    cd dist
    shasum -a 256 "$archive" > SHA256SUMS.txt
    shasum -a 256 -c SHA256SUMS.txt
)
echo "已生成 dist/$archive"

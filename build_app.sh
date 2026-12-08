#!/bin/bash
# 맥에서 실행: ./build_app.sh  →  BuddhaSutra.app 생성
set -euo pipefail
cd "$(dirname "$0")"

# Intel(x86_64)과 Apple Silicon(arm64)을 모두 지원하는 유니버설 바이너리
ARCHS="--arch arm64 --arch x86_64"
swift build -c release $ARCHS
BIN=$(swift build -c release $ARCHS --show-bin-path)

APP="BuddhaSutra.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/BuddhaSutra" "$APP/Contents/MacOS/BuddhaSutra"
cp -R Sources/BuddhaSutra/Resources/sutras "$APP/Contents/Resources/sutras"
# SwiftPM 리소스 번들도 함께 (예비 경로)
[ -d "$BIN/BuddhaSutra_BuddhaSutra.bundle" ] && cp -R "$BIN/BuddhaSutra_BuddhaSutra.bundle" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>불경 독송 길잡이</string>
  <key>CFBundleDisplayName</key><string>불경 독송 길잡이</string>
  <key>CFBundleIdentifier</key><string>com.example.buddhasutra</string>
  <key>CFBundleExecutable</key><string>BuddhaSutra</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "완료: $(pwd)/$APP  (더블클릭 또는: open $APP)"

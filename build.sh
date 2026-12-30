#!/bin/zsh
# Builds "build/Monitor Controls.app".
set -e
cd "${0:A:h}"
swift build -c release
app="build/Monitor Controls.app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/MonitorControls "$app/Contents/MacOS/MonitorControls"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.ekhoury.monitorcontrols</string>
<key>CFBundleName</key><string>Monitor Controls</string>
<key>CFBundleExecutable</key><string>MonitorControls</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$app"
echo "Built $app"
ditto -c -k --norsrc --keepParent "$app" build/Monitor-Controls.zip
echo "Packed build/Monitor-Controls.zip"

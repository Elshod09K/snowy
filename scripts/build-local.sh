#!/bin/zsh
# Builds build/Snowy.app with only Apple's Command Line Tools (no Xcode, no Metal toolchain).
# The shader ships as source and compiles at launch; there is no bundled updater.
set -euo pipefail
cd "${0:A:h:h}"
# The macOS 27 SDK's SwiftUI needs an Xcode-only macro plugin, so prefer the macOS 26 SDK.
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
if [[ -z "${SDKROOT:-}" && -d "$sdk" ]]; then export SDKROOT="$sdk"; fi
swift build -c release --product Snowy
bin="$(swift build -c release --show-bin-path)"
app=build/Snowy.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp "$bin/Snowy" "$app/Contents/MacOS/Snowy"
cp App/Info.plist "$app/Contents/Info.plist"
# A local fork must not pull the upstream project's updates over itself.
plutil -replace SUEnableAutomaticChecks -bool false "$app/Contents/Info.plist"
plutil -remove SUFeedURL "$app/Contents/Info.plist"
cp Sources/Snowy/Shaders/Snow.metal "$app/Contents/Resources/Snow.metal"
ditto "$bin/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
codesign --force --deep --sign - "$app"
# A zip to hand to friends; ditto keeps the signature and framework links intact.
ditto -c -k --keepParent "$app" build/Snowy-macOS-arm64.zip
print "Built $app and build/Snowy-macOS-arm64.zip"

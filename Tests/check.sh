#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
scratch=$(mktemp -d "${TMPDIR:-/tmp}/AgeRangeProbe.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
for config in Debug Release; do
    xcodebuild -quiet -project AgeRangeProbe.xcodeproj -scheme AgeRangeProbe \
        -configuration "$config" -derivedDataPath "$scratch/Build" \
        -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO \
        PRODUCT_BUNDLE_IDENTIFIER=org.example.CommunityProbe build
    echo "$config build passed"
done
app="$scratch/ProbeSigningTests.app/Contents"
mkdir -p "$app/MacOS"
plutil -create xml1 "$app/Info.plist"
plutil -insert CFBundleIdentifier -string org.example.CommunityProbe "$app/Info.plist"
plutil -insert CFBundleExecutable -string ProbeSigningTests "$app/Info.plist"
xcrun --sdk macosx swiftc -swift-version 6 ProbeSigning.swift Tests/ProbeSigningTests.swift -o "$app/MacOS/ProbeSigningTests"
"$app/MacOS/ProbeSigningTests"

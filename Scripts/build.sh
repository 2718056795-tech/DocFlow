#!/bin/bash
set -euo pipefail
mkdir -p dist
mode=${1:-compatible}
spec=project.yml
if [[ "$mode" == standalone ]]; then spec=standalone.yml; fi
xcodegen generate --spec "$spec"
args=(-project DocFlow.xcodeproj -scheme DocFlow -derivedDataPath "build/$mode" CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}")
xcodebuild -version | tee dist/version.txt
xcodebuild "${args[@]}" -resolvePackageDependencies 2>&1 | tee dist/resolve.log
if [[ "$mode" == simulator ]]; then
  runtime=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys
print(max((r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and ".iOS-" in r["identifier"]),key=lambda r:tuple(map(int,r["version"].split("."))))["identifier"])')
  echo "$runtime" | tee -a dist/version.txt
  phone=$(xcrun simctl create "DocFlow test" com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max "$runtime")
  trap 'xcrun simctl delete "$phone" || true' EXIT
  args+=(-configuration Debug -destination "platform=iOS Simulator,id=$phone" -parallel-testing-enabled NO)
  xcodebuild "${args[@]}" build-for-testing 2>&1 | tee dist/simulator.log
  xcrun simctl bootstatus "$phone" -b
  code=0
  xcodebuild "${args[@]}" test-without-building -resultBundlePath dist/Tests.xcresult 2>&1 | tee dist/tests.log || code=$?
  xcrun xcresulttool export attachments --path dist/Tests.xcresult --output-path dist/screens
  exit "$code"
fi
xcodebuild "${args[@]}" -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | tee "dist/$mode.log"
app="build/$mode/Build/Products/Release-iphoneos/DocFlow.app"
test -s "$app/DocFlow"
test -s "$app/PrivacyInfo.xcprivacy"
if [[ "$mode" == compatible ]]; then test ! -d "$app/PlugIns"; else test -s "$app/PlugIns/Receive.appex/Receive"; fi
for key in CFBundleShortVersionString CFBundleVersion; do
  /usr/libexec/PlistBuddy -c "Print :$key" "$app/Info.plist" | tee -a dist/version.txt
done
mkdir -p "build/$mode/Payload"
ditto "$app" "build/$mode/Payload/DocFlow.app"
(cd "build/$mode" && zip -qr "../../dist/DocFlow-$mode.ipa" Payload)
unzip -t "dist/DocFlow-$mode.ipa" > dist/contents.txt
wc -c "dist/DocFlow-$mode.ipa" | tee -a dist/version.txt
shasum -a 256 "dist/DocFlow-$mode.ipa" | tee -a dist/version.txt

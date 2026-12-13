#!/bin/sh
# Xcode Cloud runs this before each xcodebuild command.
#
# The Mac app's iCloud (CloudKit) and push entitlements are restricted: macOS
# launches an app that carries them only with a provisioning profile that
# covers the Mac it runs on. Xcode Cloud's test Macs aren't covered, so the
# Test - macOS action failed with "Could not launch $teady ... Launchd job
# spawn failed". The UI tests run with -UITesting, which uses an in-memory
# store and no iCloud, so for test builds on macOS we sign the app with only
# the sandbox and network entitlements. Archives (TestFlight/App Store) and
# local builds keep the full entitlements.
set -eu

if [ "${CI_XCODEBUILD_ACTION:-}" = "build-for-testing" ] && [ "${CI_PRODUCT_PLATFORM:-}" = "macOS" ]; then
    entitlements="$CI_PRIMARY_REPOSITORY_PATH/HabitsMac/HabitsMac.entitlements"
    echo "Test build on macOS: dropping restricted entitlements from $entitlements"
    cat > "$entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.app-sandbox</key>
	<true/>
	<key>com.apple.security.network.client</key>
	<true/>
</dict>
</plist>
PLIST
fi

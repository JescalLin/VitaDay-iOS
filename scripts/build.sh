#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodebuild >/dev/null || { echo 'macOS + Xcode required'; exit 1; }
command -v xcodegen >/dev/null || { echo 'Install XcodeGen: brew install xcodegen'; exit 1; }
IDENTITY=${VITADAY_SIGNING_IDENTITY:--}
if [[ "$IDENTITY" == - ]]; then
    SPEC=project.yml
    if [[ "${VITADAY_INTERACTIVE_WIDGET:-true}" == true ]]; then
        SPEC=project-widget.yml
        # The IPA is re-signed on device. Request HealthKit even without a CI identity.
        if [[ "${VITADAY_HEALTHKIT:-true}" == true ]]; then SPEC=project-signed.yml; fi
    fi
    OUT="$PWD/dist/VitaDay.ipa"
else
    [[ -f "${VITADAY_APP_PROFILE:-}" && -f "${VITADAY_WIDGET_PROFILE:-}" ]] ||
        { echo 'Both VitaDay provisioning profiles are required'; exit 1; }
    SPEC=project-signed.yml
    OUT="$PWD/dist/VitaDay-signed.ipa"
fi
# Use the same source art in every build, including notification renditions.
ICONSET="App/Assets.xcassets/AppIcon.appiconset"
cp VitaSport.png "$ICONSET/AppIcon.png"
xcodebuild -version
xcodegen generate --spec "$SPEC"
xcodebuild -project DailyRitual.xcodeproj -scheme DailyRitual -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' build
APP="$PWD/build/Build/Products/Release-iphoneos/DailyRitual.app"
test -d "$APP/PlugIns/DailyRitualWidget.appex" || { echo 'Missing embedded check-in widget'; exit 1; }
mkdir -p dist
rm -f "$OUT"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/Payload"
STAGED_APP="$TMP/Payload/DailyRitual.app"
STAGED_WIDGET="$STAGED_APP/PlugIns/DailyRitualWidget.appex"
ditto "$APP" "$STAGED_APP"

# The signed Shortcut is specific to the post-install bundle ID. Keep it
# out of the public sources, and install it before sealing the .app.
WATER_FILE="$STAGED_APP/VitaDay水份同步.shortcut"
if [[ -n "${VITADAY_WATER_RESOURCE:-}" ]]; then
    OPENSSL="$(brew --prefix openssl@3)/bin/openssl"
    "$OPENSSL" enc -d -aes-256-cbc -pbkdf2 -iter 100000 -md sha256 \
        -pass env:VITADAY_WATER_RESOURCE -in scripts/WaterShortcut.enc -out "$WATER_FILE"
    unset VITADAY_WATER_RESOURCE
    [[ "$(shasum -a 256 "$WATER_FILE" | cut -d' ' -f1)" == "e093785be083b063e2e561dbdbe13adee2edb3291f78bcbc669a4d3c30d7a1d2" ]] || exit 1
elif [[ "${VITADAY_REQUIRE_WATER_SHORTCUT:-false}" == true ]]; then
    echo "The signed water shortcut is required for this build."
    exit 1
fi

APP_ID=$(plutil -extract CFBundleIdentifier raw -o - "$STAGED_APP/Info.plist")
WIDGET_ID=$(plutil -extract CFBundleIdentifier raw -o - "$STAGED_WIDGET/Info.plist")
WIDGET_POINT=$(plutil -extract NSExtension.NSExtensionPointIdentifier raw -o - "$STAGED_WIDGET/Info.plist")
[[ "$WIDGET_ID" == "$APP_ID.checkins" && "$WIDGET_POINT" == com.apple.widgetkit-extension ]] ||
    { echo 'Invalid WidgetKit extension configuration'; exit 1; }

SIGNING_TEAM=
sign_with_entitlements() {
    local bundle="$1"
    local profile="$3"
    local entitlements="$TMP/PackageEntitlements.plist"
    local extracted="$TMP/ExtractedEntitlements.plist"
    cp "$2" "$entitlements"
    /usr/libexec/PlistBuddy -c "Set :com.apple.security.application-groups:0 $GROUP" "$entitlements"
    if [[ "$IDENTITY" != - ]]; then
        local profile_plist="$TMP/${bundle##*/}.profile.plist" bundle_id team
        bundle_id=$(plutil -extract CFBundleIdentifier raw -o - "$bundle/Info.plist")
        security cms -D -i "$profile" -o "$profile_plist"
        python3 scripts/signing_entitlements.py "$entitlements" "$profile_plist" "$bundle_id" "$IDENTITY"
        team=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.team-identifier' "$entitlements")
        [[ -z "$SIGNING_TEAM" || "$SIGNING_TEAM" == "$team" ]] ||
            { echo 'The app and widget profiles must belong to the same team'; exit 1; }
        SIGNING_TEAM="$team"
        cp "$profile" "$bundle/embedded.mobileprovision"
    fi
    local signing_options=(--force --sign "$IDENTITY")
    if [[ -n "${VITADAY_SIGNING_KEYCHAIN:-}" ]]; then
        signing_options+=(--keychain "$VITADAY_SIGNING_KEYCHAIN")
    fi
    codesign "${signing_options[@]}" --generate-entitlement-der --entitlements "$entitlements" "$bundle"
    codesign --verify --strict "$bundle"
    codesign -d --entitlements - --xml "$bundle" > "$extracted"
    [[ $(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' "$extracted") == "$GROUP" ]] ||
        { echo "Missing App Group in $bundle"; exit 1; }
}

if [[ "$SPEC" == project.yml ]]; then
    codesign --force --sign - "$STAGED_WIDGET"
    codesign --force --sign - "$STAGED_APP"
else
    GROUP=$(plutil -extract RitualAppGroup raw -o - "$STAGED_APP/Info.plist")
    WIDGET_GROUP=$(plutil -extract RitualAppGroup raw -o - "$STAGED_WIDGET/Info.plist")
    [[ "$GROUP" == group.* && "$GROUP" == "$WIDGET_GROUP" ]] || { echo 'App Group configuration mismatch'; exit 1; }
    sign_with_entitlements "$STAGED_WIDGET" Widget/DailyRitualWidget.entitlements "${VITADAY_WIDGET_PROFILE:-}"
    sign_with_entitlements "$STAGED_APP" App/DailyRitual.entitlements "${VITADAY_APP_PROFILE:-}"
    if [[ "$SPEC" == project-signed.yml ]]; then
        [[ $(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.healthkit' "$TMP/ExtractedEntitlements.plist") == true ]]
        for key in NSHealthUpdateUsageDescription NSHealthShareUsageDescription; do
            [[ -n "$(plutil -extract "$key" raw -o - "$STAGED_APP/Info.plist")" ]] || exit 1
        done
        echo "Verified HealthKit entitlement and privacy descriptions before re-signing."
    fi
fi
codesign --verify --deep --strict "$STAGED_APP"

(cd "$TMP" && zip -qry "$OUT" Payload)
ls -lh "$OUT"

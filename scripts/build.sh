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
    fi
    OUT="$PWD/dist/VitaDay.ipa"
else
    [[ -f "${VITADAY_APP_PROFILE:-}" && -f "${VITADAY_WIDGET_PROFILE:-}" ]] ||
        { echo 'Both VitaDay provisioning profiles are required'; exit 1; }
    SPEC=project-signed.yml
    OUT="$PWD/dist/VitaDay-signed.ipa"
fi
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
    if [[ "$IDENTITY" != - ]]; then
        [[ $(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.healthkit' "$TMP/ExtractedEntitlements.plist") == true ]]
    fi
fi
codesign --verify --deep --strict "$STAGED_APP"

(cd "$TMP" && zip -qry "$OUT" Payload)
ls -lh "$OUT"

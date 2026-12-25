#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bash -n scripts/build.sh
PYTHONPYCACHEPREFIX="$tmp" python3 -m py_compile scripts/signing_entitlements.py
python3 scripts/test_signing.py
swiftc -frontend -parse -target arm64-apple-ios26.0 App/*.swift Shared/*.swift Widget/*.swift
swiftc -frontend -parse -target arm64-apple-ios26.0 -D VITADAY_HEALTHKIT App/*.swift Shared/*.swift
swiftc -warnings-as-errors App/Models.swift Shared/COROSHealth.swift Shared/Operation66.swift \
    Shared/RunningRace.swift Shared/HealthReports.swift Shared/InBodyReports.swift \
    Shared/WellnessRecords.swift Shared/PlanBackups.swift Shared/PlanRepository.swift App/COROSResponses.swift \
    scripts/ModelTests.swift -o "$tmp/ritual-tests"
for zone in Asia/Taipei America/New_York UTC; do
    echo "Testing $zone"
    TZ="$zone" "$tmp/ritual-tests"
done

"""Prepare iOS signing entitlements only after checking the provisioning profile."""

import datetime
import hashlib
import plistlib
import sys
from pathlib import Path


def main():
    entitlements_path, profile_path, bundle_id, certificate_hash = sys.argv[1:]
    path = Path(entitlements_path)
    entitlements = plistlib.loads(path.read_bytes())
    profile = plistlib.loads(Path(profile_path).read_bytes())
    allowed = profile.get("Entitlements", {})
    app_id = allowed.get("application-identifier", "")
    team = allowed.get("com.apple.developer.team-identifier")

    def fail(message):
        raise SystemExit(f"{bundle_id}: {message}")

    if app_id.partition(".")[2] != bundle_id or team not in profile.get("TeamIdentifier", []):
        fail("The profile must match this exact bundle ID and belong to the signing team.")
    expiration = profile.get("ExpirationDate")
    if not expiration or expiration.replace(tzinfo=datetime.timezone.utc) <= datetime.datetime.now(datetime.timezone.utc):
        fail("The provisioning profile has expired.")
    if not profile.get("ProvisionedDevices"):
        fail("Use a development or Ad Hoc profile that includes your device.")

    certificates = {hashlib.sha1(cert).hexdigest().upper() for cert in profile.get("DeveloperCertificates", [])}
    if certificate_hash.upper() not in certificates:
        fail("The signing certificate is absent from this provisioning profile.")

    for key, requested in entitlements.items():
        available = allowed.get(key)
        if isinstance(requested, list):
            if not isinstance(available, list) or not set(requested).issubset(available):
                fail(f"The provisioning profile does not grant {key}.")
        elif requested != available:
            fail(f"The provisioning profile does not grant {key}.")

    entitlements["application-identifier"] = app_id
    entitlements["com.apple.developer.team-identifier"] = team
    path.write_bytes(plistlib.dumps(entitlements))


if __name__ == "__main__":
    main()

"""Check provisioning validation on synthetic data only."""
import datetime
import hashlib
import plistlib
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class SigningTests(unittest.TestCase):
    def test_profiles(self):
        cert = b"fixture"
        group = "com.apple.security.application-groups"
        requested = {group: ["group.test"]}
        team, bundle = "TEAM", "test.vitaday"
        allowed = {**requested, "application-identifier": team + "." + bundle,
                   "com.apple.developer.team-identifier": team}
        profile = {
            "ExpirationDate": datetime.datetime(2099, 1, 1),
            "TeamIdentifier": [team], "Entitlements": allowed,
            "ProvisionedDevices": ["example"], "DeveloperCertificates": [cert],
        }
        cases = [
            ("valid", {}),
            ("expired", {"ExpirationDate": datetime.datetime(2001, 1, 1)}),
            ("team", {"TeamIdentifier": ["OTHER"]}),
            ("certificate", {"DeveloperCertificates": []}),
            ("missing device", {"ProvisionedDevices": []}),
            ("group", {"Entitlements": {**allowed, group: []}}),
            ("bundle", {"Entitlements": {**allowed, "application-identifier": "TEAM.test.other"}}),
        ]
        with tempfile.TemporaryDirectory() as tmp:
            entitlements, source = Path(tmp) / "requested", Path(tmp) / "profile"
            for name, change in cases:
                with self.subTest(name=name):
                    entitlements.write_bytes(plistlib.dumps(requested))
                    source.write_bytes(plistlib.dumps({**profile, **change}))
                    process = subprocess.run(
                        [sys.executable, str(Path(__file__).with_name("signing_entitlements.py")),
                         str(entitlements), str(source), bundle, hashlib.sha1(cert).hexdigest()],
                        text=True, capture_output=True)
                    actual = plistlib.loads(entitlements.read_bytes())
                    if name == "valid":
                        self.assertEqual(process.returncode, 0, process.stderr)
                        self.assertEqual(actual, allowed)
                    else:
                        self.assertNotEqual(process.returncode, 0)
                        self.assertEqual(actual, requested)


if __name__ == "__main__":
    unittest.main()

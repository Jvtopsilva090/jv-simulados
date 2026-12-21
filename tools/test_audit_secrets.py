import base64
import json
import unittest

from audit_secrets import secret_types


def jwt(role):
    payload = base64.urlsafe_b64encode(json.dumps({"role": role}).encode()).rstrip(b"=")
    return b".".join((b"eyJ" + b"hbGciOiJIUzI1NiJ9", payload, b"signature"))


class SecretAuditTest(unittest.TestCase):
    def test_supabase_secret_key(self):
        self.assertIn("supabase-secret", secret_types(b"sb_" + b"secret_" + b"a" * 24))
        self.assertFalse(secret_types(b"sb_" + b"publishable_" + b"a" * 24))

    def test_only_privileged_jwt_is_flagged(self):
        self.assertIn("supabase-service-role", secret_types(jwt("service_role")))
        self.assertFalse(secret_types(jwt("anon")))
        self.assertFalse(secret_types(b"eyJabc.invalid.signature"))


if __name__ == "__main__":
    unittest.main()

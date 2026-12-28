"""Unit tests for Python receipt QR, SSRF, loop, and field extraction."""

from __future__ import annotations

import unittest

from verifier import extract_receipt_fields, is_safe_receipt_url


class TestReceiptVerifier(unittest.TestCase):
    def test_ssrf_blocks_http_and_disallowed_domains(self) -> None:
        ok, reason = is_safe_receipt_url("http://apps.cbe.com.et/receipt")
        self.assertFalse(ok)
        self.assertIn("disallowed_scheme", reason)

        ok, reason = is_safe_receipt_url("https://evil.example.com/receipt")
        self.assertFalse(ok)
        self.assertIn("disallowed_domain", reason)

        ok, reason = is_safe_receipt_url("https://127.0.0.1/admin")
        self.assertFalse(ok)

    def test_extracts_cbe_reference_and_amount(self) -> None:
        sample = (
            "Commercial Bank of Ethiopia\n"
            "Transaction ID: FT24332ABC99\n"
            "Transferred Amount: ETB 3,600.00\n"
            "Status: Completed"
        )
        ref, amt = extract_receipt_fields(sample)
        self.assertEqual(ref, "FT24332ABC99")
        self.assertAlmostEqual(amt or 0.0, 3600.0, places=2)


if __name__ == "__main__":
    unittest.main()

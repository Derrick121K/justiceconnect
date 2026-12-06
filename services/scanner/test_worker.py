import subprocess
import unittest
from unittest.mock import patch
from worker import scan, scanner_self_test


class ScanTests(unittest.TestCase):
    @patch("worker.subprocess.run")
    def test_exact_clean_result(self, run):
        run.return_value = subprocess.CompletedProcess([], 0, b"stdin: OK\n")
        self.assertEqual(scan(b"%PDF-test", "application/pdf", 9), "clean")

    @patch("worker.subprocess.run")
    def test_detection_and_failed_scans(self, run):
        run.return_value = subprocess.CompletedProcess([], 1, b"stdin: Test FOUND\n")
        self.assertEqual(scan(b"%PDF-test", "application/pdf", 9), "infected")
        for code, output in [(0, b""), (2, b"stdin: OK\n")]:
            run.return_value = subprocess.CompletedProcess([], code, output)
            with self.assertRaises(RuntimeError):
                scan(b"%PDF-test", "application/pdf", 9)

    def test_mismatched_format_and_size(self):
        self.assertEqual(scan(b"%PDF-x", "image/png", 6), "error")
        self.assertEqual(scan(b"%PDF-x", "application/pdf", 1), "error")

    @patch("worker.scan_bytes")
    def test_health_requires_clean_and_detected_test_pattern(self, scan_bytes):
        scan_bytes.side_effect = ["clean", "infected"]
        self.assertTrue(scanner_self_test())
        scan_bytes.side_effect = ["clean", "clean"]
        self.assertFalse(scanner_self_test())
        scan_bytes.side_effect = ["infected"]
        self.assertFalse(scanner_self_test())

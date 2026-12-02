"""Tests for src/app/main.py. Plain unittest, no AWS needed."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


class TestMain(unittest.TestCase):
    def test_actuator_health(self):
        res = client.get("/actuator/health")
        self.assertEqual(res.status_code, 200)
        self.assertEqual(res.json(), {"status": "ok"})

    def test_health(self):
        res = client.get("/health")
        self.assertEqual(res.status_code, 200)

    def test_db_check_returns_a_result(self):
        # No secret configured here, so it reports an error, not a crash.
        res = client.get("/db-check")
        self.assertEqual(res.status_code, 200)
        self.assertIn("db", res.json())


if __name__ == "__main__":
    unittest.main()

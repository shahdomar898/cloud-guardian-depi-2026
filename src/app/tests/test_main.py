"""Tests for src/app/main.py. Plain unittest, no AWS needed."""

import sys
import unittest
from pathlib import Path
from unittest.mock import patch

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

    def test_security_headers_on_health_and_item_responses(self):
        health_res = client.get("/health")
        item_res = client.post("/items", json={"name": "demo item"})
        self.assertEqual(item_res.status_code, 400)

        for res in (health_res, item_res):
            self.assertEqual(res.headers["X-Content-Type-Options"], "nosniff")
            self.assertEqual(res.headers["X-Frame-Options"], "DENY")
            self.assertEqual(
                res.headers["Referrer-Policy"], "strict-origin-when-cross-origin"
            )

    def test_db_check_returns_a_result(self):
        # No secret configured here, so it reports an error, not a crash.
        res = client.get("/db-check")
        self.assertEqual(res.status_code, 200)
        self.assertIn("db", res.json())

    def test_db_check_hides_exception_details(self):
        with patch("main._creds", side_effect=RuntimeError("sensitive details")):
            res = client.get("/db-check")

        self.assertEqual(res.json()["detail"], "Database check failed")
        self.assertNotIn("sensitive details", res.text)


if __name__ == "__main__":
    unittest.main()

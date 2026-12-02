"""Tests for src/app/items.py. Fake boto3/psycopg2, no AWS needed."""

import json
import os
import sys
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

# --- Fake AWS / DB modules, installed before importing items --------
DB = []


class FakeCursor:
    def __init__(self, db):
        self.db = db
        self._result = []

    def execute(self, sql, params=None):
        low = sql.strip().lower()
        if low.startswith("insert"):
            row = (len(self.db) + 1, params[0], params[1], "2026-12-02")
            self.db.append(row)
            self._result = [row]
        elif low.startswith("select"):
            self._result = list(reversed(self.db))
        # CREATE TABLE: nothing to do

    def fetchall(self):
        return self._result

    def fetchone(self):
        return self._result[0] if self._result else None


class FakeConn:
    def __init__(self, db):
        self.db = db

    def cursor(self):
        return FakeCursor(self.db)

    def commit(self):
        pass

    def close(self):
        pass


class _Secrets:
    def get_secret_value(self, SecretId):
        return {"SecretString": json.dumps({"username": "app", "password": "app"})}


fake_boto3 = types.ModuleType("boto3")
fake_boto3.client = lambda name: _Secrets()
fake_psycopg2 = types.ModuleType("psycopg2")
fake_psycopg2.connect = lambda **kw: FakeConn(DB)

sys.modules["boto3"] = fake_boto3
sys.modules["psycopg2"] = fake_psycopg2

os.environ["DB_SECRET_ARN"] = "arn:aws:secretsmanager:us-east-1:123456789012:secret:demo"
os.environ["DB_HOST"] = "localhost"

from fastapi import FastAPI
from fastapi.testclient import TestClient

from items import router

app = FastAPI()
app.include_router(router)
client = TestClient(app)


class TestItems(unittest.TestCase):
    def setUp(self):
        DB.clear()

    def test_add_and_list_items(self):
        res = client.post("/items", json={"name": "demo item", "owner": "admin"})
        self.assertEqual(res.status_code, 201)
        self.assertEqual(res.json()["name"], "demo item")
        res = client.get("/items")
        self.assertEqual(res.status_code, 200)
        self.assertEqual(len(res.json()["items"]), 1)
        self.assertEqual(res.json()["items"][0]["owner"], "admin")

    def test_rejects_sql_injection(self):
        res = client.post(
            "/items", json={"name": "x'; DROP TABLE items;--", "owner": "admin"}
        )
        self.assertEqual(res.status_code, 400)

    def test_rejects_empty_name(self):
        res = client.post("/items", json={"name": "   ", "owner": "admin"})
        self.assertEqual(res.status_code, 400)


if __name__ == "__main__":
    unittest.main()

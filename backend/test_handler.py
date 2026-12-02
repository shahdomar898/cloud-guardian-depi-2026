"""Tests for backend/handler.py. Plain unittest, no boto3 needed."""

import sys
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

import handler


def _event(route, groups=None, body=None):
    event = {"routeKey": route, "body": body, "rawQueryString": ""}
    if groups is not None:
        event["requestContext"] = {"authorizer": {"jwt": {"claims": {"cognito:groups": groups}}}}
    return event


class TestHandler(unittest.TestCase):
    def test_health_is_public(self):
        res = handler.lambda_handler(_event("GET /health"))
        self.assertEqual(res["statusCode"], 200)

    def test_protected_route_without_token_is_401(self):
        res = handler.lambda_handler(_event("GET /secure"))
        self.assertEqual(res["statusCode"], 401)

    def test_viewer_cannot_access_admin(self):
        res = handler.lambda_handler(_event("GET /admin", ["viewer"]))
        self.assertEqual(res["statusCode"], 403)
        # Groups also arrive as a string like "[viewer]".
        res = handler.lambda_handler(_event("GET /secure", "[viewer]"))
        self.assertEqual(res["statusCode"], 200)

    def test_sqli_input_is_400(self):
        res = handler.lambda_handler(
            _event("POST /secure", ["admin"], '{"q": "SELECT * FROM users"}')
        )
        self.assertEqual(res["statusCode"], 400)

    def test_s3_save_errors_are_not_silently_discarded(self):
        s3 = Mock()
        s3.put_object.side_effect = RuntimeError("S3 unavailable")
        boto3 = Mock()
        boto3.client.return_value = s3

        with patch.dict("os.environ", {"APP_BUCKET": "app-bucket"}), patch.dict(
            "sys.modules", {"boto3": boto3}
        ):
            with self.assertRaisesRegex(RuntimeError, "S3 unavailable"):
                handler._save({"id": "item-1"})

    def test_s3_list_errors_are_not_silently_discarded(self):
        s3 = Mock()
        s3.list_objects_v2.side_effect = RuntimeError("S3 unavailable")
        boto3 = Mock()
        boto3.client.return_value = s3

        with patch.dict("os.environ", {"APP_BUCKET": "app-bucket"}), patch.dict(
            "sys.modules", {"boto3": boto3}
        ):
            with self.assertRaisesRegex(RuntimeError, "S3 unavailable"):
                handler._list()


if __name__ == "__main__":
    unittest.main()

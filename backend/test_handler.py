import json
import unittest

from backend.handler import handler, _get_user_roles


def make_event(path, claims=None, method="GET"):
    return {
        "rawPath": path,
        "requestContext": {
            "requestId": "test-request-id",
            "http": {"method": method},
            "authorizer": {
                "jwt": {
                    "claims": claims or {},
                }
            },
        },
    }


def response_body(response):
    return json.loads(response["body"])


class HandlerTests(unittest.TestCase):

    def test_health_is_public(self):
        response = handler(make_event("/health"), None)

        self.assertEqual(response["statusCode"], 200)
        self.assertEqual(response_body(response)["status"], "ok")

    def test_secure_rejects_missing_subject(self):
        response = handler(make_event("/secure"), None)

        self.assertEqual(response["statusCode"], 401)
        self.assertEqual(response_body(response)["error"], "unauthorized")

    def test_secure_accepts_authenticated_viewer(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["viewer"]',
        }
        response = handler(make_event("/secure", claims), None)

        self.assertEqual(response["statusCode"], 200)
        self.assertEqual(response_body(response)["roles"], ["viewer"])

    def test_secure_accepts_api_gateway_bracketed_viewer(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": "[viewer]",
        }
        response = handler(make_event("/secure", claims), None)

        self.assertEqual(response["statusCode"], 200)
        self.assertEqual(response_body(response)["roles"], ["viewer"])

    def test_multiple_bracketed_roles_are_parsed(self):
        roles = _get_user_roles({
            "cognito:groups": "[analyst, admin]",
        })

        self.assertEqual(roles, {"analyst", "admin"})

    def test_malformed_groups_fail_closed(self):
        roles = _get_user_roles({
            "cognito:groups": "viewer",
        })

        self.assertEqual(roles, set())

    def test_secure_rejects_user_without_group(self):
        claims = {"sub": "user-123"}
        response = handler(make_event("/secure", claims), None)

        self.assertEqual(response["statusCode"], 403)

    def test_secure_rejects_unknown_group(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["unknown-role"]',
        }
        response = handler(make_event("/secure", claims), None)

        self.assertEqual(response["statusCode"], 403)

    def test_analytics_rejects_viewer(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["viewer"]',
        }
        response = handler(make_event("/analytics", claims), None)

        self.assertEqual(response["statusCode"], 403)

    def test_analytics_accepts_analyst(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["analyst"]',
        }
        response = handler(make_event("/analytics", claims), None)

        self.assertEqual(response["statusCode"], 200)

    def test_admin_rejects_analyst(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["analyst"]',
        }
        response = handler(make_event("/admin", claims), None)

        self.assertEqual(response["statusCode"], 403)

    def test_admin_accepts_admin(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["admin"]',
        }
        response = handler(make_event("/admin", claims), None)

        self.assertEqual(response["statusCode"], 200)

    def test_unknown_path_returns_not_found(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["viewer"]',
        }
        response = handler(make_event("/unknown", claims), None)

        self.assertEqual(response["statusCode"], 404)

    def test_non_get_method_is_rejected_for_protected_route(self):
        claims = {
            "sub": "user-123",
            "cognito:groups": '["viewer"]',
        }
        response = handler(
            make_event("/secure", claims, method="POST"),
            None,
        )

        self.assertEqual(response["statusCode"], 405)

    def test_security_headers_are_present(self):
        response = handler(make_event("/health"), None)

        self.assertEqual(
            response["headers"]["cache-control"],
            "no-store",
        )
        self.assertEqual(
            response["headers"]["x-content-type-options"],
            "nosniff",
        )


if __name__ == "__main__":
    unittest.main()

import unittest

from fastapi.testclient import TestClient

from container_service.main import app
from container_service.auth import get_current_user


class ContainerAPITests(unittest.TestCase):

    def setUp(self):
        self.client = TestClient(app)

    def tearDown(self):
        app.dependency_overrides.clear()

    def authenticate_as(self, roles):
        app.dependency_overrides[get_current_user] = lambda: {
            "sub": "test-user",
            "cognito:groups": roles,
        }

    def test_health_is_public(self):
        response = self.client.get("/health")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "ok")

    def test_health_has_security_headers(self):
        response = self.client.get("/health")

        self.assertEqual(
            response.headers["x-content-type-options"],
            "nosniff",
        )
        self.assertEqual(
            response.headers["cache-control"],
            "no-store",
        )

    def test_secure_rejects_missing_token(self):
        response = self.client.get("/secure")

        self.assertEqual(response.status_code, 401)

    def test_viewer_can_access_secure(self):
        self.authenticate_as(["viewer"])

        response = self.client.get("/secure")

        self.assertEqual(response.status_code, 200)

    def test_viewer_cannot_access_analytics(self):
        self.authenticate_as(["viewer"])

        response = self.client.get("/analytics")

        self.assertEqual(response.status_code, 403)

    def test_analyst_can_access_analytics(self):
        self.authenticate_as(["analyst"])

        response = self.client.get("/analytics")

        self.assertEqual(response.status_code, 200)

    def test_analyst_cannot_access_admin(self):
        self.authenticate_as(["analyst"])

        response = self.client.get("/admin")

        self.assertEqual(response.status_code, 403)

    def test_admin_can_access_all_protected_routes(self):
        self.authenticate_as(["admin"])

        for path in ["/secure", "/analytics", "/admin"]:
            with self.subTest(path=path):
                response = self.client.get(path)
                self.assertEqual(response.status_code, 200)

    def test_unknown_role_cannot_access_analytics(self):
        self.authenticate_as(["unknown-role"])

        response = self.client.get("/analytics")

        self.assertEqual(response.status_code, 403)


if __name__ == "__main__":
    unittest.main()

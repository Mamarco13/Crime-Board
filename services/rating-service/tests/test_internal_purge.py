"""Purga interna de valoraciones asociada al borrado de cuenta."""

from __future__ import annotations

from collections.abc import Iterator
from datetime import UTC, datetime, timedelta

import pytest
from app.main import app
from fastapi.testclient import TestClient
from jose import jwt

USER_A = "usr_purge_a"
USER_B = "usr_purge_b"


def _auth(user_id: str) -> dict[str, str]:
    now = datetime.now(UTC)
    token = jwt.encode(
        {
            "sub": user_id,
            "username": f"detective_{user_id}",
            "iss": "crime-board-user-service",
            "iat": now,
            "exp": now + timedelta(hours=1),
        },
        "test-secret",
        algorithm="HS256",
    )
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture()
def client(monkeypatch: pytest.MonkeyPatch) -> Iterator[TestClient]:
    monkeypatch.delenv("DATABASE_URL", raising=False)
    monkeypatch.delenv("APP_SECRET_KEY", raising=False)
    monkeypatch.setenv("JWT_SECRET_KEY", "test-secret")
    monkeypatch.setenv("JWT_ALGORITHM", "HS256")
    monkeypatch.setenv("JWT_ISSUER", "crime-board-user-service")
    monkeypatch.setenv("INTERNAL_API_KEY", "internal-test")
    with TestClient(app) as test_client:
        yield test_client


def _rate(client: TestClient, user_id: str, level_id: str, stars: int) -> None:
    response = client.post(
        "/api/ratings/",
        headers=_auth(user_id),
        json={"level_id": level_id, "user_id": user_id, "stars": stars},
    )
    assert response.status_code == 200


def test_purge_requires_internal_key(client: TestClient) -> None:
    _rate(client, USER_A, "faro-002", 5)

    missing = client.delete(f"/api/internal/ratings/users/{USER_A}")
    wrong = client.delete(
        f"/api/internal/ratings/users/{USER_A}",
        headers={"X-Internal-Api-Key": "otra-clave"},
    )

    assert missing.status_code == 401
    assert wrong.status_code == 401
    assert client.get("/api/ratings/me", headers=_auth(USER_A)).json() != []


def test_purge_removes_only_target_user_and_is_idempotent(
    client: TestClient,
) -> None:
    _rate(client, USER_A, "faro-002", 5)
    _rate(client, USER_A, "tutorial-001", 3)
    _rate(client, USER_B, "faro-002", 1)

    first = client.delete(
        f"/api/internal/ratings/users/{USER_A}",
        headers={"X-Internal-Api-Key": "internal-test"},
    )
    second = client.delete(
        f"/api/internal/ratings/users/{USER_A}",
        headers={"X-Internal-Api-Key": "internal-test"},
    )

    assert first.status_code == 200
    assert first.json() == {"deleted": 2}
    assert second.status_code == 200
    assert second.json() == {"deleted": 0}
    assert client.get("/api/ratings/me", headers=_auth(USER_A)).json() == []
    assert len(client.get("/api/ratings/me", headers=_auth(USER_B)).json()) == 1
    summary = client.get("/api/ratings/levels/faro-002").json()
    assert summary["total_votes"] == 1
    assert summary["average_rating"] == 1.0

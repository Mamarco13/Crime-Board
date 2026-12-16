"""Coordinación del borrado de cuenta entre servicios."""

from __future__ import annotations

import asyncio
from collections.abc import Iterator
from typing import ClassVar, Self

import httpx
import pytest
from app.config import Settings
from app.levels import anonymize_level_creator
from app.main import app
from app.ratings import purge_ratings_data
from fastapi.testclient import TestClient

USERNAME = "detective_baja"
EMAIL = "baja@example.com"
PASSWORD = "Password123!"


def _settings(
    monkeypatch: pytest.MonkeyPatch,
    *,
    rating_url: str | None = None,
    level_url: str | None = None,
) -> Settings:
    monkeypatch.setenv("JWT_SECRET_KEY", "test-secret")
    monkeypatch.setenv("INTERNAL_API_KEY", "internal-test")
    if rating_url is None:
        monkeypatch.delenv("RATING_SERVICE_URL", raising=False)
    else:
        monkeypatch.setenv("RATING_SERVICE_URL", rating_url)
    if level_url is None:
        monkeypatch.delenv("LEVEL_MANAGEMENT_SERVICE_URL", raising=False)
    else:
        monkeypatch.setenv("LEVEL_MANAGEMENT_SERVICE_URL", level_url)
    return Settings.from_env()


class FakeResponse:
    def __init__(self, error: Exception | None = None) -> None:
        self._error = error

    def raise_for_status(self) -> None:
        if self._error is not None:
            raise self._error


class FakeClient:
    instances: ClassVar[list[FakeClient]] = []
    error: ClassVar[Exception | None] = None

    def __init__(self, *, timeout: float) -> None:
        self.timeout = timeout
        self.calls: list[tuple[str, str, dict]] = []
        self.response = FakeResponse(type(self).error)
        FakeClient.instances.append(self)

    async def __aenter__(self) -> Self:
        return self

    async def __aexit__(self, *args) -> None:
        return None

    async def delete(
        self,
        url: str,
        *,
        headers: dict[str, str],
        params: dict[str, str] | None = None,
    ) -> FakeResponse:
        self.calls.append((url, headers.get("X-Internal-Api-Key", ""), params or {}))
        return self.response


def test_rating_purge_uses_internal_endpoint(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    settings = _settings(monkeypatch, rating_url="http://rating:8000")
    FakeClient.instances.clear()
    monkeypatch.setattr("app.ratings.httpx.AsyncClient", FakeClient)

    assert asyncio.run(purge_ratings_data(settings, "usr_baja")) is True

    url, key, _ = FakeClient.instances[0].calls[0]
    assert url == "http://rating:8000/api/internal/ratings/users/usr_baja"
    assert key == "internal-test"

    monkeypatch.setattr(FakeClient, "error", httpx.ConnectError("sin red"))
    assert asyncio.run(purge_ratings_data(settings, "usr_baja")) is False


def test_level_anonymization_uses_query_username(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    settings = _settings(monkeypatch, level_url="http://level:8000")
    FakeClient.instances.clear()
    monkeypatch.setattr("app.levels.httpx.AsyncClient", FakeClient)

    assert asyncio.run(anonymize_level_creator(settings, USERNAME)) is True

    url, key, params = FakeClient.instances[0].calls[0]
    assert url == "http://level:8000/api/internal/levels/creators"
    assert key == "internal-test"
    assert params == {"username": USERNAME}


@pytest.fixture()
def client(monkeypatch: pytest.MonkeyPatch) -> Iterator[TestClient]:
    monkeypatch.delenv("DATABASE_URL", raising=False)
    monkeypatch.setenv("JWT_SECRET_KEY", "test-secret")
    monkeypatch.setenv("INTERNAL_API_KEY", "internal-test")
    monkeypatch.setenv("PROGRESS_SERVICE_URL", "http://progress:8000")
    monkeypatch.setenv("RATING_SERVICE_URL", "http://rating:8000")
    monkeypatch.setenv("LEVEL_MANAGEMENT_SERVICE_URL", "http://level:8000")
    with TestClient(app) as test_client:
        yield test_client


def _register_and_login(client: TestClient) -> tuple[str, str]:
    payload = {"username": USERNAME, "email": EMAIL, "password": PASSWORD}
    registered = client.post("/api/users/register", json=payload)
    assert registered.status_code == 201
    user_id = registered.json()["user_id"]
    login = client.post(
        "/api/users/login",
        json={"username": USERNAME, "password": PASSWORD},
    )
    assert login.status_code == 200
    return user_id, login.json()["access_token"]


def test_delete_aborts_when_a_purge_fails_and_keeps_account(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    user_id, token = _register_and_login(client)
    headers = {"Authorization": f"Bearer {token}"}

    async def ok(*args, **kwargs) -> bool:
        return True

    async def fail(*args, **kwargs) -> bool:
        return False

    monkeypatch.setattr("app.main.purge_progress_data", ok)
    monkeypatch.setattr("app.main.purge_ratings_data", fail)
    monkeypatch.setattr("app.main.anonymize_level_creator", ok)

    response = client.delete(f"/api/users/{user_id}", headers=headers)

    assert response.status_code == 503
    still_there = client.get("/api/users/me", headers=headers)
    assert still_there.status_code == 200
    assert still_there.json()["user_id"] == user_id


def test_delete_removes_account_after_all_purges_succeed(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    user_id, token = _register_and_login(client)
    headers = {"Authorization": f"Bearer {token}"}
    calls: list[str] = []

    async def progress(*args, **kwargs) -> bool:
        calls.append("progress")
        return True

    async def ratings(*args, **kwargs) -> bool:
        calls.append("ratings")
        return True

    async def levels(*args, **kwargs) -> bool:
        calls.append("levels")
        return True

    monkeypatch.setattr("app.main.purge_progress_data", progress)
    monkeypatch.setattr("app.main.purge_ratings_data", ratings)
    monkeypatch.setattr("app.main.anonymize_level_creator", levels)

    response = client.delete(f"/api/users/{user_id}", headers=headers)

    assert response.status_code == 204
    assert calls == ["progress", "ratings", "levels"]
    assert client.get("/api/users/me", headers=headers).status_code == 401

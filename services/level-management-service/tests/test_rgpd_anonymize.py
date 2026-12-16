"""Anonimización de la autoría al eliminar una cuenta."""

from __future__ import annotations

import asyncio
from collections.abc import Iterator
from datetime import UTC, datetime, timedelta

import pytest
from app.main import app
from app.models import LevelCreate
from app.repository import InMemoryLevelRepository
from fastapi.testclient import TestClient
from jose import jwt


def _payload(level_id: str) -> LevelCreate:
    return LevelCreate(
        level_id=level_id,
        title="Caso de prueba",
        description="Contenido comunitario",
        difficulty="easy",
        cards=[
            {
                "id": "suspect-a",
                "type": "SUSPECT",
                "title": "Sospechoso",
                "description": "Declaración",
            }
        ],
        solution_card_ids=["suspect-a"],
    )


def _auth(username: str) -> dict[str, str]:
    now = datetime.now(UTC)
    token = jwt.encode(
        {
            "sub": f"usr_{username}",
            "username": username,
            "iss": "crime-board-user-service",
            "iat": now,
            "exp": now + timedelta(hours=1),
        },
        "test-secret",
        algorithm="HS256",
    )
    return {"Authorization": f"Bearer {token}"}


def test_repository_anonymizes_only_matching_creator() -> None:
    repository = InMemoryLevelRepository()
    asyncio.run(repository.create(_payload("nivel-uno"), creator_username="Alice"))
    asyncio.run(repository.create(_payload("nivel-dos"), creator_username="Bob"))
    asyncio.run(repository.create(_payload("nivel-tres"), creator_username="alice"))

    updated = asyncio.run(repository.anonymize_creator("ALICE"))

    assert updated == 2
    assert asyncio.run(repository.get("nivel-uno")).creator_username == "Anónimo"
    assert asyncio.run(repository.get("nivel-dos")).creator_username == "Bob"
    assert asyncio.run(repository.get("nivel-tres")).creator_username == "Anónimo"


@pytest.fixture()
def client(monkeypatch: pytest.MonkeyPatch) -> Iterator[TestClient]:
    monkeypatch.delenv("DATABASE_URL", raising=False)
    monkeypatch.delenv("APP_SECRET_KEY", raising=False)
    monkeypatch.setenv("JWT_SECRET_KEY", "test-secret")
    monkeypatch.setenv("INTERNAL_API_KEY", "internal-test")
    monkeypatch.setenv("SEED_DEMO_DATA", "false")
    with TestClient(app) as test_client:
        yield test_client


def test_internal_endpoint_requires_key_and_anonymizes(client: TestClient) -> None:
    created = client.post(
        "/api/levels/",
        headers=_auth("Alice"),
        json=_payload("nivel-alice").model_dump(mode="json"),
    )
    assert created.status_code == 201
    assert created.json()["creator_username"] == "Alice"

    assert (
        client.delete(
            "/api/internal/levels/creators", params={"username": "Alice"}
        ).status_code
        == 401
    )
    response = client.delete(
        "/api/internal/levels/creators",
        params={"username": "Alice"},
        headers={"X-Internal-Api-Key": "internal-test"},
    )
    assert response.status_code == 200
    assert response.json() == {"updated": 1}

    public = client.get("/api/levels/nivel-alice")
    assert public.status_code == 200
    assert public.json()["creator_username"] == "Anónimo"

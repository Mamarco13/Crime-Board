"""Purga de valoraciones al eliminar una cuenta.

User Service avisa a Rating Service mediante la clave interna compartida.
La operación es idempotente: repetirla devuelve cero eliminaciones sin error.
"""

from __future__ import annotations

import logging
from urllib.parse import quote

import httpx

from .config import Settings

logger = logging.getLogger(__name__)


async def purge_ratings_data(settings: Settings, user_id: str) -> bool:
    """Elimina las valoraciones del usuario; devuelve False si falla."""
    if settings.rating_service_url is None:
        logger.debug(
            "RATING_SERVICE_URL no definida: se omite la purga de valoraciones"
        )
        return False

    headers = {
        "Accept": "application/json",
        "User-Agent": "open-crime-user-service/1.2",
    }
    if settings.internal_api_key:
        headers["X-Internal-Api-Key"] = settings.internal_api_key

    url = (
        f"{settings.rating_service_url}/api/internal/ratings/users/"
        f"{quote(user_id, safe='')}"
    )
    try:
        async with httpx.AsyncClient(
            timeout=settings.progress_timeout_seconds
        ) as client:
            response = await client.delete(url, headers=headers)
            response.raise_for_status()
        logger.info("Valoraciones purgadas para el usuario %s", user_id)
        return True
    except httpx.HTTPError as exc:
        logger.warning(
            "No se pudieron purgar las valoraciones del usuario %s: %s",
            user_id,
            exc,
        )
        return False

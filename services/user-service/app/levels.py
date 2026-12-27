"""Anonimización de la autoría de niveles al eliminar una cuenta.

Los niveles publicados se conservan como contenido comunitario, pero se
desvinculan del nombre de usuario eliminado.
"""

from __future__ import annotations

import logging

import httpx

from .config import Settings

logger = logging.getLogger(__name__)


async def anonymize_level_creator(settings: Settings, username: str) -> bool:
    """Sustituye el creador por Anónimo; devuelve False si falla."""
    if settings.level_management_service_url is None:
        logger.debug(
            "LEVEL_MANAGEMENT_SERVICE_URL no definida: se omite la "
            "anonimización de niveles"
        )
        return False

    headers = {
        "Accept": "application/json",
        "User-Agent": "open-crime-user-service/1.2",
    }
    if settings.internal_api_key:
        headers["X-Internal-Api-Key"] = settings.internal_api_key

    url = (
        f"{settings.level_management_service_url}"
        "/api/internal/levels/creators"
    )
    try:
        async with httpx.AsyncClient(
            timeout=settings.progress_timeout_seconds
        ) as client:
            response = await client.delete(
                url,
                headers=headers,
                params={"username": username},
            )
            response.raise_for_status()
        logger.info("Autoría anonimizada en los niveles del usuario")
        return True
    except httpx.HTTPError as exc:
        logger.warning("No se pudo anonimizar la autoría de niveles: %s", exc)
        return False

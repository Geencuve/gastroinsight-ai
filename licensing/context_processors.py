import logging

from . import services

log = logging.getLogger("licensing")


def license_status(request):
    """Agrega license_status y license_is_manager a todas las plantillas."""
    if not services.is_enabled() or not getattr(request, "user", None) or not request.user.is_authenticated:
        return {"license_status": None}
    try:
        return {"license_status": services.get_status(),
                "license_is_manager": services.is_manager(request.user)}
    except Exception:  # un fallo de licencia nunca debe tumbar una pantalla
        log.exception("No se pudo calcular el estado de la licencia")
        return {"license_status": None}

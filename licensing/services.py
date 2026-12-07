import logging

from django.conf import settings
from django.core.cache import cache
from django.utils import timezone

from . import keys
from .models import LicenseState
from .status import compute_status
from .tokens import LicenseError, verify_token

log = logging.getLogger("licensing")
CACHE_KEY = "licensing:status"
CACHE_TTL = 300


def is_enabled():
    return bool(getattr(settings, "LICENSING_ENABLED", False))


def public_key_pem():
    return getattr(settings, "LICENSING_PUBLIC_KEY_PEM", "") or keys.PUBLIC_KEY_PEM


def is_manager(user):
    if not getattr(user, "is_authenticated", False):
        return False
    if user.is_superuser:
        return True
    roles = getattr(settings, "LICENSING_MANAGER_ROLES", ("admin",))
    profile = getattr(user, "profile", None)
    return getattr(profile, "role", None) in roles


def get_status():
    """Estado actual. Con LICENSING_ENABLED=False todo está permitido."""
    if not is_enabled():
        return {"code": "disabled", "level": "ok", "allows_operation": True,
                "days_left": None, "expires_on": None, "clock_rollback": False,
                "message": ""}
    today = timezone.localdate()
    cached = cache.get(CACHE_KEY)
    if cached and cached["today"] == today:
        return cached["status"]
    state = LicenseState.get()
    status = compute_status(state.expires_on, today, state.last_seen_on)
    if status["clock_rollback"]:
        log.warning("Retroceso del reloj detectado: hoy=%s, última fecha vista=%s", today, state.last_seen_on)
    elif state.last_seen_on is None or today > state.last_seen_on:
        state.last_seen_on = today
        state.save(update_fields=["last_seen_on"])
    cache.set(CACHE_KEY, {"today": today, "status": status}, CACHE_TTL)
    return status


def activate(token_text, user=None):
    """Valida y guarda una licencia. Lanza LicenseError si se rechaza."""
    state = LicenseState.get()
    try:
        payload = verify_token(token_text, public_key_pem())
        if payload["loc"] != state.installation_code:
            raise LicenseError(f"Esta licencia es de otro local. Pide una con el código {state.installation_code}.")
        if state.expires_on and payload["vence"] <= state.expires_on:
            raise LicenseError("Esta licencia no es más reciente que la que ya está activa.")
    except LicenseError as e:
        log.warning("Licencia rechazada (%s): %s", getattr(user, "username", "consola"), e)
        raise
    state.token = "".join(token_text.split())
    state.customer = payload.get("cliente", "")
    state.plan = payload["plan"]
    state.billing = payload["modalidad"]
    state.issued_on = payload["emitida"]
    state.expires_on = payload["vence"]
    state.activated_at = timezone.now()
    state.save()
    cache.delete(CACHE_KEY)
    log.info("Licencia activada por %s: plan=%s vence=%s", getattr(user, "username", "consola"), state.plan, state.expires_on)
    return state

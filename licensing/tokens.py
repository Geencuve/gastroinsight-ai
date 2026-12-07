"""Formato y verificación de licencias. Sin dependencias de Django.

Formato del archivo licencia.gi (una línea):
    base64url(JSON del payload) + "." + base64url(firma Ed25519)

Payload (v=1):
    {"v":1,"loc":"LOC-XXXX-XXXX","cliente":"...","plan":"...",
     "modalidad":"mensual|anual","emitida":"AAAA-MM-DD","vence":"AAAA-MM-DD"}
"""
import base64
import binascii
import json
from datetime import date

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.serialization import load_pem_public_key


class LicenseError(Exception):
    """Licencia rechazada. El mensaje se muestra al administrador."""


REQUIRED = ("v", "loc", "plan", "modalidad", "emitida", "vence")


def _b64d(s):
    s = s.strip()
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def verify_token(token, public_key_pem):
    """Devuelve el payload (dict) si la firma es válida; si no, LicenseError."""
    if not public_key_pem:
        raise LicenseError("Esta instalación no tiene clave pública de licencias configurada.")
    token = "".join((token or "").split())
    if token.count(".") != 1:
        raise LicenseError("Formato no reconocido. Pega el contenido completo de licencia.gi.")
    p64, s64 = token.split(".")
    try:
        raw, sig = _b64d(p64), _b64d(s64)
    except (binascii.Error, ValueError):
        raise LicenseError("Formato no reconocido. Pega el contenido completo de licencia.gi.")
    try:
        key = load_pem_public_key(public_key_pem.encode())
        key.verify(sig, raw)
    except InvalidSignature:
        raise LicenseError("La firma no coincide: el archivo fue modificado o no es una licencia emitida por GastroInsight.")
    except Exception:
        raise LicenseError("No se pudo verificar la licencia con la clave pública instalada.")
    try:
        payload = json.loads(raw)
        missing = [k for k in REQUIRED if k not in payload]
        if missing or payload["v"] != 1:
            raise ValueError
        payload["emitida"] = date.fromisoformat(payload["emitida"])
        payload["vence"] = date.fromisoformat(payload["vence"])
    except (ValueError, TypeError):
        raise LicenseError("El contenido de la licencia está incompleto o es de una versión no soportada.")
    if payload["vence"] < payload["emitida"]:
        raise LicenseError("La licencia tiene fechas inconsistentes.")
    return payload

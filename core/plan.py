"""Edición del producto: "completo" (con visión artificial) o "salon" (sin visión)."""
from django.conf import settings

VISION_PREFIXES = ("/ai/", "/vision/")
PLAN_MESSAGE = "Esta función está disponible en el Plan Completo."


def is_salon() -> bool:
    return getattr(settings, "GI_PLAN", "completo") == "salon"


def is_completo() -> bool:
    return not is_salon()

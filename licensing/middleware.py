from django.contrib import messages
from django.http import JsonResponse
from django.shortcuts import redirect
from django.conf import settings

from . import services

SAFE = {"GET", "HEAD", "OPTIONS"}
DEFAULT_BLOCKED = ("/api/v1/ventas/", "/api/v1/telemetria/")


class LicenseMiddleware:
    """En modo limitado bloquea escrituras en las rutas operativas.

    Lectura y exportación siguen funcionando. Completa LICENSING_BLOCKED_PREFIXES
    en settings con las rutas operativas reales (pedidos, atenciones, cámaras...).
    """

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if request.method not in SAFE and services.is_enabled():
            prefixes = getattr(settings, "LICENSING_BLOCKED_PREFIXES", DEFAULT_BLOCKED)
            if any(request.path.startswith(p) for p in prefixes):
                status = services.get_status()
                if not status["allows_operation"]:
                    if request.path.startswith("/api/"):
                        return JsonResponse({"detail": "Licencia vencida: modo limitado."}, status=403)
                    messages.error(request, status["message"])
                    return redirect("licensing:license")
        return self.get_response(request)

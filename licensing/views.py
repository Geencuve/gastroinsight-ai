from django.contrib import messages
from django.contrib.auth.decorators import login_required
from django.core.exceptions import PermissionDenied
from django.shortcuts import redirect, render

from . import services
from .models import LicenseState
from .tokens import LicenseError

# Qué se puede hacer en cada estado (para la tabla de la pantalla)
CAPS = [("Consultar datos y paneles", True), ("Exportar CSV y auditoría", True),
        ("Sazón (consultas)", True), ("Atenciones y pedidos", "op"),
        ("Cámaras y alertas", "op"), ("API de ventas y telemetría", "op"), ("Tus datos", True)]


@login_required
def license_page(request):
    if not services.is_manager(request.user):
        raise PermissionDenied
    if request.method == "POST":
        up = request.FILES.get("archivo")
        text = up.read(20_000).decode("utf-8", "ignore") if up else request.POST.get("token", "")
        try:
            st = services.activate(text, user=request.user)
            messages.success(request, f"Licencia activada. Vence el {st.expires_on:%d-%m-%Y}.")
        except LicenseError as e:
            messages.error(request, str(e))
        return redirect("licensing:license")
    state = LicenseState.get()
    status = services.get_status()
    caps = [(n, True if v is True else status["allows_operation"]) for n, v in CAPS]
    return render(request, "licensing/license.html",
                  {"state": state, "status": status, "caps": caps, "enabled": services.is_enabled()})

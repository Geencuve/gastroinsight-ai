from django.core.management.base import BaseCommand, CommandError

from licensing import services
from licensing.models import LicenseState
from licensing.tokens import LicenseError


class Command(BaseCommand):
    help = "Activa una licencia desde un archivo (licencia.gi) o muestra el código del local."

    def add_arguments(self, parser):
        parser.add_argument("--archivo", help="Ruta del archivo licencia.gi")
        parser.add_argument("--codigo", action="store_true", help="Muestra el código de este local")

    def handle(self, *args, **opts):
        state = LicenseState.get()
        if opts["codigo"] or not opts["archivo"]:
            self.stdout.write(f"Código del local: {state.installation_code}")
            if not opts["archivo"]:
                return
        try:
            with open(opts["archivo"], encoding="utf-8") as f:
                st = services.activate(f.read())
        except (OSError, LicenseError) as e:
            raise CommandError(str(e))
        self.stdout.write(self.style.SUCCESS(f"Licencia activada. Plan {st.plan}, vence {st.expires_on:%d-%m-%Y}."))

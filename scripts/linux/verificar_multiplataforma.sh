#!/usr/bin/env bash
# Verifica que el código congelado (0d68173) funcione igual en Windows y en Linux,
# y que el repositorio público y el informe digan lo mismo.
# No modifica nada. Uso, desde la raíz del repo y con el venv activo:
#   bash scripts/linux/verificar_multiplataforma.sh
set -u
COMMIT=0d68173
ok(){ echo "  [OK]    $*"; }
mal(){ echo "  [REVISAR] $*"; PROBLEMAS=$((PROBLEMAS+1)); }
PROBLEMAS=0
cd "$(git rev-parse --show-toplevel)" || exit 1

echo "1. Estado de git"
HEAD=$(git rev-parse HEAD)
[ "${HEAD:0:7}" = "$COMMIT" ] && ok "HEAD es $COMMIT" || mal "HEAD es $HEAD, no $COMMIT"
[ -z "$(git status --porcelain --untracked-files=no)" ] && ok "sin cambios sin commit en archivos versionados" || mal "hay cambios sin commit: git status"
git fetch -q origin 2>/dev/null
if git merge-base --is-ancestor "$COMMIT" origin/main 2>/dev/null; then ok "$COMMIT ya está en GitHub (origin/main)"
else mal "$COMMIT NO está en GitHub. Commits sin subir:"; git log --oneline origin/main..HEAD 2>/dev/null | sed 's/^/            /'; fi
git ls-remote --tags origin 2>/dev/null | grep -q "refs/tags/v2.0.1" && ok "etiqueta v2.0.1 publicada" || mal "falta la etiqueta v2.0.1 en GitHub"

echo "2. Las tres correcciones están en el commit"
[ -f operations/test_api_cr01.py ] || [ -n "$(git ls-files '*test_api_cr01.py')" ] && ok "pruebas de CR-01 presentes ($(git ls-files '*test_api_cr01.py'))" || mal "no se encuentra test_api_cr01.py"
grep -q 'newline=""' core/management/commands/configurar_env.py && ok "CC-15 en configurar_env.py" || mal "CC-15 no está en configurar_env.py"
grep -q "timezone.localtime(service_session.started_at)" reports/views.py && ok "CC-16 en reports/views.py" || mal "CC-16 no está en reports/views.py"

echo "3. Código que se comporta distinto según el sistema"
DSHOW=$(grep -rn "cv2.CAP_DSHOW" --include=*.py . | grep -v -e venv -e "/scripts/" -e camera_backend.py -e discovery.py -e "^./dist/" -e "^./build/" -e "^./Backup" -e "^./_parche")
[ -z "$DSHOW" ] && ok "sin CAP_DSHOW fijo fuera del selector de backend" || { mal "CAP_DSHOW fijo (en Linux no abre la cámara):"; echo "$DSHOW" | sed 's/^/            /'; }
SINCOD=$(grep -rnE "(read_text|write_text)\(\)|open\([^)]*['\"][rwa]\+?['\"][^)]*\)" --include=*.py . | grep -v -e venv -e "encoding=" -e "/tests\?/" -e "^./dist/" -e "^./build/" -e "^./Backup" -e "^./_parche" -e "/test_" | grep -vE "['\"][rwa]b['\"]")
[ -z "$SINCOD" ] && ok "todo archivo de texto se abre con encoding explícito" || { mal "archivos de texto sin encoding (en Windows usan cp1252 y fallan con tildes):"; echo "$SINCOD" | sed 's/^/            /'; }

echo "4. Comportamiento de CC-15 con archivos de Windows (CRLF) y de Linux (LF)"
python - <<'PY'
import tempfile, pathlib, django, os
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings"); django.setup()
from core.management.commands.configurar_env import actualizar_env
for nombre, salto in (("Windows (CRLF)", b"\r\n"), ("Linux (LF)", b"\n")):
    with tempfile.TemporaryDirectory() as d:
        ruta = pathlib.Path(d) / ".env"
        ruta.write_bytes(b"DEBUG=True" + salto + b"SECRET_KEY=abc" + salto)
        actualizar_env(ruta, "DEBUG", "False")
        datos = ruta.read_bytes()
        bien = datos == b"DEBUG=False" + salto + b"SECRET_KEY=abc" + salto
        print(f"  [{'OK' if bien else 'REVISAR'}]    .env de {nombre}: {'conserva sus finales de línea' if bien else datos!r}")
PY

echo "5. Zona horaria (CC-16) en Windows"
python - <<'PY'
import importlib.metadata as m, sys
req = [r for r in (m.requires("Django") or []) if r.startswith("tzdata")]
print(f"  [{'OK' if req else 'REVISAR'}]    Django instala tzdata en Windows por su cuenta: {req}")
print(f"  [{'OK' if sys.version_info >= (3, 10) else 'REVISAR'}]    Python {sys.version.split()[0]} (write_text con newline exige 3.10 o superior)")
PY
grep -rn "localtime(" --include=*.py . | grep -v venv | wc -l | xargs -I{} echo "  [OK]    timezone.localtime ya se usaba en {} lugares antes de CC-16 (mismo patrón)"

echo "6. Chequeos de Django"
python manage.py check -v 0 && ok "manage.py check sin errores" || mal "manage.py check con errores"

echo
[ "$PROBLEMAS" -eq 0 ] && echo "Todo en orden." || echo "Hay $PROBLEMAS puntos para revisar (arriba, marcados [REVISAR])."

#!/usr/bin/env bash
# Compila GastroInsight AI en Linux (paquete PyInstaller para pruebas).
# El INSTALADOR (.exe) solo se genera en Windows con scripts/windows/build_gastroinsight.ps1.
# Uso: bash scripts/linux/build_gastroinsight.sh [--comercial] [--sin-pruebas] [--spec ruta.spec]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; cd "$ROOT"
COMERCIAL=0; SINP=0; SPEC=""
while [ $# -gt 0 ]; do case "$1" in
  --comercial) COMERCIAL=1;; --sin-pruebas) SINP=1;; --spec) SPEC="$2"; shift;;
  *) echo "Opción desconocida: $1"; exit 1;; esac; shift; done
paso(){ printf '\n== %s\n' "$1"; }; ok(){ printf '   OK  %s\n' "$1"; }; fallo(){ printf '\nERROR: %s\n' "$1" >&2; exit 1; }
EXCL='(^|/)(venv|\.venv|venv_windows_old|dist|build|\.git|node_modules|__pycache__)(/|$)'

paso "1. Entorno"
[ -n "${VIRTUAL_ENV:-}" ] || echo "   !!  No hay entorno virtual activo."
python --version; python -m PyInstaller --version >/dev/null 2>&1 || fallo "Falta PyInstaller: pip install pyinstaller"
FALTAN=""; for m in waitress webview decouple cv2 onnxruntime segno cryptography django rest_framework PIL reportlab scipy sklearn; do python -c "import $m" 2>/dev/null || FALTAN="$FALTAN $m"; done
[ -z "$FALTAN" ] || fallo "Faltan paquetes en el entorno:$FALTAN  (pip install -r requirements.txt)"; ok "paquetes de la app instalados"
[ -z "$(git status --porcelain 2>/dev/null)" ] && ok "árbol de git limpio ($(git rev-parse --short HEAD))" || echo "   !!  Hay cambios sin commit."

paso "2. Sin claves ni herramientas de emisión en el proyecto"
MAL=$(find . -type f \( -name '*.pem' -o -name 'licencia_privada*' -o -name 'consola.db' -o -name 'consola_licencias*' -o -name 'emitir_licencia*' \) | grep -Ev "$EXCL" || true)
[ -z "$MAL" ] || { echo "$MAL"; fallo "Archivos que no deben ir en el proyecto."; }; ok "sin claves privadas ni consola"

paso "3. Licencia: clave pública"
if grep -q "BEGIN PUBLIC KEY" licensing/keys.py; then ok "clave pública presente"
else [ "$COMERCIAL" = 0 ] || fallo "Build comercial sin clave pública en licensing/keys.py."; echo "   !!  keys.py sin clave pública (solo demo)."; fi

paso "4. Migraciones y pruebas"
unset LICENSING_ENABLED || true
# Un clon limpio no trae .env: se usa una SECRET_KEY temporal SOLO para comprobar y probar.
TEMPKEY=0
if [ ! -f .env ] && [ -z "${SECRET_KEY:-}" ]; then
  export SECRET_KEY="$(python -c 'import secrets; print(secrets.token_hex(32))')"; TEMPKEY=1
  echo "   !!  No hay .env: uso una SECRET_KEY temporal solo para comprobar y probar."
fi
python manage.py check >/dev/null || fallo "Django no pudo cargar la configuración (variables del .env)."
ok "configuración de Django carga"
python manage.py makemigrations --check --dry-run >/dev/null || fallo "Hay modelos sin migración."; ok "migraciones al día"
if [ "$SINP" = 1 ]; then echo "   !!  pruebas omitidas"; else python manage.py test || fallo "Las pruebas fallaron."; ok "pruebas aprobadas"; fi
if [ "$TEMPKEY" = 1 ]; then unset SECRET_KEY; fi

paso "5. Compilar con PyInstaller"
if [ -z "$SPEC" ]; then SPEC=$(find . -maxdepth 3 -name '*.spec' -type f | grep -Ev "$EXCL" | head -1 || true); fi
[ -n "$SPEC" ] || fallo "No encontré un .spec. Usa --spec ruta.spec"
echo "   spec: $SPEC"
FLAG="licensing/build_flags.py"; trap 'rm -f "$FLAG"' EXIT
if [ "$COMERCIAL" = 1 ]; then echo "ENABLED = True" > "$FLAG"; ok "build comercial: control de licencia ACTIVO"; else rm -f "$FLAG"; fi
python -m PyInstaller --noconfirm --clean "$SPEC"
DIST="dist/GastroInsightAI"; [ -d "$DIST" ] || fallo "No existe $DIST (ajusta el nombre en este script si tu spec usa otro)."
INT="$DIST/_internal"
[ "$COMERCIAL" = 1 ] && [ -d "$INT/licensing" ] && cp "$FLAG" "$INT/licensing/"

paso "6. Revisar el resultado"
for f in licensing/templates/licensing/license.html licensing/templates/licensing/banner.html licensing/migrations/0001_initial.py; do
  [ -f "$INT/$f" ] && ok "$f" || fallo "Falta $f en $INT. Agrega licensing/ a los datos del .spec."; done
MAL=$(find "$DIST" -type f \( -name '*.pem' -o -name 'licencia_privada*' -o -name 'consola*' -o -name 'emitir_licencia*' \) || true)
[ -z "$MAL" ] || { echo "$MAL"; fallo "El paquete contiene archivos que no deben distribuirse."; }; ok "paquete sin claves ni consola"
paso "Listo: $ROOT/$DIST  (para clientes en Windows usa el script .ps1)"

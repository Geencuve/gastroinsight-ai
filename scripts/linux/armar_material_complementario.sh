#!/usr/bin/env bash
# Arma la carpeta de Material Complementario del informe GastroInsight AI (v29, ocho carpetas).
# Combina el material del equipo v12 (base) con el v13 (lo actualiza) y agrega código, scripts y evidencias.
# Uso (desde la raíz del repositorio):
#   bash scripts/linux/armar_material_complementario.sh
# Ajusta estas rutas antes de correrlo:

MC_V12="$HOME/Proyectos/Material_complementario_v12"   # zip v12 de Gustavo, descomprimido
MC_V13="$HOME/Proyectos/Material_complementario_v13"   # zip v13 de Gustavo, descomprimido
ECON3_CORREGIDO="$HOME/Descargas/econ3.py"              # econ3.py con la ruta de salida corregida (modelo v12, histórico)
ECON6="$HOME/Descargas/econ6.py"                        # modelo económico v15 (vigente)
XLSX15="$HOME/Descargas/Modelo_economico_v15.xlsx"      # libro del modelo v15 (vigente)
MANUALES="$HOME/Proyectos/material_fuentes/manuales"   # manual de usuario y documentación técnica

set -u
REPO="$(git rev-parse --show-toplevel)" || { echo "Corre esto dentro del repositorio."; exit 1; }
SALIDA="$REPO/../Material_Complementario_GastroInsight"
COMMIT="0d68173"
faltan=0
falta() { echo "  FALTA: $1"; faltan=$((faltan+1)); }
copia() { [ -d "$1" ] && [ -n "$(ls -A "$1" 2>/dev/null)" ] && cp -r "$1"/. "$2"/ && return 0; return 1; }
exige() { compgen -G "$1" >/dev/null || falta "$2"; }
exige_r() { [ -n "$(find "$1" -name "$2" -print -quit 2>/dev/null)" ] || falta "$3"; }   # busca también en subcarpetas

rm -rf "$SALIDA"
mkdir -p "$SALIDA"/{01_diagramas,02_economia,03_estadistica,04_scripts,05_codigo,06_scripts_medicion,07_evidencias,08_manuales}

echo "01 Diagramas (v12 + BPMN y figuras de v13)"
copia "$MC_V12/diagramas" "$SALIDA/01_diagramas"
copia "$MC_V13/bpmn"      "$SALIDA/01_diagramas"
copia "$MC_V13/figuras"   "$SALIDA/01_diagramas"
exige "$SALIDA/01_diagramas/*.bpmn"            "archivos .bpmn (v13)"
exige "$SALIDA/01_diagramas/validacion_bpmn.csv" "validacion_bpmn.csv (v13)"
exige_r "$SALIDA/01_diagramas" "*.dot" "fuentes Graphviz .dot (v12)"
exige_r "$SALIDA/01_diagramas" "*.mmd" "fuentes Mermaid .mmd (v12)"

echo "02 Economía (modelo v15 vigente; v12 como registro histórico)"
copia "$MC_V12/economia"          "$SALIDA/02_economia"
copia "$MC_V13/modelo_economico"  "$SALIDA/02_economia"
[ -f "$ECON3_CORREGIDO" ] && cp "$ECON3_CORREGIDO" "$SALIDA/02_economia/econ3.py"
exige "$SALIDA/02_economia/Modelo_economico_v12.xlsx" "Modelo_economico_v12.xlsx"
exige "$SALIDA/02_economia/econ3.py"                  "econ3.py"
exige "$SALIDA/02_economia/build_xlsx3.py"            "build_xlsx3.py (v12)"
[ -f "$ECON6" ]  && cp "$ECON6"  "$SALIDA/02_economia/econ6.py"
[ -f "$XLSX15" ] && cp "$XLSX15" "$SALIDA/02_economia/Modelo_economico_v15.xlsx"
exige "$SALIDA/02_economia/econ6.py"                  "econ6.py (modelo v15)"
exige "$SALIDA/02_economia/Modelo_economico_v15.xlsx" "Modelo_economico_v15.xlsx"

echo "03 Estadística (v12)"
copia "$MC_V12/estadistica" "$SALIDA/03_estadistica"
exige "$SALIDA/03_estadistica/potencia_correlacion.py" "potencia_correlacion.py (v12)"

echo "04 Scripts (v12)"
copia "$MC_V12/scripts" "$SALIDA/04_scripts"
exige "$SALIDA/04_scripts/check_refs.py" "check_refs.py (v12)"

echo "05 Código de la versión congelada ($COMMIT)"
if git -C "$REPO" cat-file -e "$COMMIT^{commit}" 2>/dev/null; then
  git -C "$REPO" archive --format=zip -o "$SALIDA/05_codigo/gastroinsight_ai_$COMMIT.zip" "$COMMIT"
  git -C "$REPO" log -1 --format='%H  %ad  %an' "$COMMIT" > "$SALIDA/05_codigo/commit.txt"
else falta "commit $COMMIT"; fi

echo "06 Scripts de medición"
copia "$REPO/scripts/linux" "$SALIDA/06_scripts_medicion" || falta "scripts/linux"

echo "07 Evidencias (repo + YOLO y Roboflow de v13)"
for e in E02 E03 E04 E06 E07 E08 E10 E21 E26 E28 F1; do
  if [ -d "$REPO/evidencias/$e" ]; then cp -r "$REPO/evidencias/$e" "$SALIDA/07_evidencias/"; else falta "evidencias/$e"; fi
done
mkdir -p "$SALIDA/07_evidencias/E26/roboflow"
copia "$MC_V13/yolo"     "$SALIDA/07_evidencias/E26"
copia "$MC_V13/roboflow" "$SALIDA/07_evidencias/E26/roboflow"
copia "$MC_V12/evidencias/E26" "$SALIDA/07_evidencias/E26/roboflow"   # panel de Roboflow del 07-11-2026
exige "$SALIDA/07_evidencias/E26/results_yolo26s.csv" "results_yolo26s.csv"
exige "$SALIDA/07_evidencias/E26/roboflow/*.png"      "capturas de Roboflow (v13)"

# Matriz de configuración (Anexo AD): diferencias entre 2.0.0 y la versión congelada, y huellas SHA-256
INSTALADOR_200="$HOME/Descargas/GastroInsightAI-Setup-2.0.0.exe"
DIF="$SALIDA/07_evidencias/diferencias_2.0.0_a_2.0.1.txt"
HUE="$SALIDA/07_evidencias/huellas_v2.txt"
if git -C "$REPO" cat-file -e 2886309^{commit} 2>/dev/null && git -C "$REPO" cat-file -e 0d68173^{commit} 2>/dev/null; then
  G="git -C $REPO --no-pager"
  { echo "Diferencias entre la versión 2.0.0 (commit 2886309) y la versión congelada (commit 0d68173)"; echo;
    echo "1. Commits incluidos"; $G log --oneline 2886309..0d68173; echo;
    echo "2. Cambios de contenido (se ignoran espacios y finales de línea CRLF/LF)";
    $G diff -w --ignore-cr-at-eol --name-status 2886309 0d68173 -- . ':!evidencias'; echo;
    $G diff -w --ignore-cr-at-eol --stat 2886309 0d68173 -- . ':!evidencias'; echo;
    echo "3. Archivos que solo cambian en espacios o finales de línea (sin cambio de contenido)";
    comm -23 <($G diff --name-only 2886309 0d68173 -- . ':!evidencias' | sort) \
             <($G diff -w --ignore-cr-at-eol --name-only 2886309 0d68173 -- . ':!evidencias' | sort) | wc -l | sed 's/$/ archivos/'; } > "$DIF"
else falta "commits 2886309 y 0d68173 en el repositorio"; fi
{ echo "Huellas SHA-256 ($(date -I))"; echo;
  ( cd "$REPO/ai_vision/ml_models" 2>/dev/null && sha256sum *.onnx ) || echo "SIN MODELOS ONNX";
  [ -f "$INSTALADOR_200" ] && ( cd "$(dirname "$INSTALADOR_200")" && sha256sum "$(basename "$INSTALADOR_200")" ); } > "$HUE"
grep -q "\.onnx" "$HUE" || falta "modelos ONNX en ai_vision/ml_models"
grep -q "Setup-2.0.0" "$HUE" || falta "GastroInsightAI-Setup-2.0.0.exe en ~/Descargas (para su huella)"

echo "08 Manuales"
copia "$MANUALES" "$SALIDA/08_manuales" || falta "manuales"

# Nota de origen de los datos de E06 (el resumen del script dice «conjunto propio»)
cat > "$SALIDA/07_evidencias/E06/LEEME.txt" <<'TXT'
Las 79 imágenes de rostros usadas en esta evaluación son sintéticas, generadas con Gemini (Google)
y etiquetadas por el equipo según la expresión mostrada. No corresponden a personas reales.
Véase la Tabla 12.4 del informe.
TXT
# Seguridad y tamaño: sin secretos, sin bases de datos y sin instaladores (se conserva su huella SHA-256)
find "$SALIDA" \( -name ".env" -o -name "*.sqlite3" -o -name "*.key" -o -name "*.exe" \) -print -delete

echo
if [ "$faltan" -eq 0 ]; then
  (cd "$SALIDA/.." && rm -f Material_Complementario_GastroInsight.zip && zip -qr Material_Complementario_GastroInsight.zip Material_Complementario_GastroInsight)
  echo "Listo: $(realpath "$SALIDA/../Material_Complementario_GastroInsight.zip")"
else
  echo "Faltan $faltan elementos. Revisa las rutas de arriba y vuelve a correrlo."
fi

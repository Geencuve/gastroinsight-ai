#!/usr/bin/env bash
# =============================================================================
# GastroInsight AI - Arma el ZIP de entrega para Drive (Fedora / terminal de VS Code)
#
# Qué hace:
#   1. Parte del ZIP de material complementario que ya tienes (diagramas, economía,
#      estadística, scripts del informe, manuales) y lo deja en una carpeta limpia.
#   2. Reemplaza 05_codigo, 06_scripts_medicion y 07_evidencias con lo ACTUAL de tu repositorio,
#      tomando el código desde la etiqueta de Git (no desde un commit fijo escrito a mano).
#   3. Quita lo que no debe ir: archivos de bloqueo (.~lock*), "Claude outputs/", BPMN antiguos,
#      .env, bases de datos, claves e instaladores (de estos últimos solo queda la huella SHA-256).
#   4. Verifica que todo sea coherente (mismo commit en código y en E28, pruebas sin fallas, etc.).
#   5. Si no hay fallas, genera el ZIP final y su SHA-256.
#
# Uso (dentro del repositorio, en la terminal de VS Code):
#   bash scripts/linux/armar_entrega_drive.sh
#
# Variables opcionales (se pasan antes del comando, o se exportan):
#   ETIQUETA=v2.0.1                         etiqueta de Git que se entrega
#   BASE_ZIP=~/Descargas/Material_Complementario_GastroInsight.zip
#   SALIDA_BASE=~/Proyectos/entrega         carpeta donde queda el resultado
#   BPMN_DIR=/ruta/a/bpmn_nuevos            (opcional) carpeta con .bpmn/.svg/.png más nuevos
#   MANUALES_DIR=/ruta/a/manuales           (opcional) manuales más nuevos (reemplazan 08_manuales)
#   INFORME=/ruta/al/informe.docx|.pdf      (opcional) se copia a 00_informe/
#   INSTALADORES_DIR=~/Descargas            (opcional) donde buscar GastroInsightAI-Setup-*.exe (solo huella)
# Ejemplo:
#   MANUALES_DIR=~/Proyectos/manuales INFORME=~/Documentos/Informe_final.docx bash scripts/linux/armar_entrega_drive.sh
# =============================================================================
set -uo pipefail

ETIQUETA="${ETIQUETA:-v2.0.1}"
BASE_ZIP="${BASE_ZIP:-$HOME/Descargas/Material_Complementario_GastroInsight.zip}"
SALIDA_BASE="${SALIDA_BASE:-$HOME/Proyectos/entrega}"
BPMN_DIR="${BPMN_DIR:-}"
MANUALES_DIR="${MANUALES_DIR:-}"
INFORME="${INFORME:-}"
INSTALADORES_DIR="${INSTALADORES_DIR:-$HOME/Descargas}"
COMMIT_V200="2886309"     # versión 2.0.0, para la tabla de diferencias (Anexo AD)

NOMBRE="Material_Complementario_GastroInsight"
fallas=0; avisos=0
falla() { echo "  [FALLA]  $1"; fallas=$((fallas+1)); }
aviso() { echo "  [AVISO]  $1"; avisos=$((avisos+1)); }
ok()    { echo "  [ok]     $1"; }
paso()  { echo; echo "== $1"; }

# --- 0. Requisitos ----------------------------------------------------------------------------
paso "0. Requisitos"
for cmd in git unzip zip sha256sum python3 tar; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Falta '$cmd'. En Fedora: sudo dnf install git zip unzip python3 tar"; exit 1; }
done
REPO="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "Corre esto dentro del repositorio (terminal de VS Code)."; exit 1; }
[ -f "$BASE_ZIP" ] || { echo "No encuentro BASE_ZIP: $BASE_ZIP"; echo "Indica la ruta: BASE_ZIP=/ruta/al.zip bash $0"; exit 1; }
COMMIT="$(git -C "$REPO" rev-parse --verify -q "$ETIQUETA^{commit}")" || { echo "La etiqueta $ETIQUETA no existe en este repositorio (git tag)."; exit 1; }
CORTO="$(git -C "$REPO" rev-parse --short=7 "$COMMIT")"
ok "repositorio: $REPO"
ok "entrega: $ETIQUETA -> $CORTO ($(git -C "$REPO" log -1 --format='%ad' --date=short "$COMMIT"))"
if [ -n "$(git -C "$REPO" status --porcelain -- . ':!evidencias' ':!scripts/linux' 2>/dev/null)" ]; then
  aviso "hay cambios sin confirmar en el código: el ZIP usa la etiqueta $ETIQUETA, no esos cambios"
fi
if [ "$(git -C "$REPO" rev-parse HEAD)" != "$COMMIT" ]; then
  aviso "HEAD no está en $ETIQUETA: las evidencias de evidencias/ podrían ser de otro commit (se revisa más abajo)"
fi

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
SALIDA="$SALIDA_BASE/$NOMBRE"
rm -rf "$SALIDA"; mkdir -p "$SALIDA"/{01_diagramas,02_economia,03_estadistica,04_scripts,05_codigo,06_scripts_medicion,07_evidencias,08_manuales}

# --- 1. Base: el ZIP que ya tienes -----------------------------------------------------------
paso "1. Base (01-04 y 08) desde $(basename "$BASE_ZIP")"
unzip -q "$BASE_ZIP" -d "$TMP/base" || { echo "No pude abrir BASE_ZIP"; exit 1; }
RAIZ="$TMP/base"
[ -d "$RAIZ/$NOMBRE" ] && RAIZ="$RAIZ/$NOMBRE"
for d in 01_diagramas 02_economia 03_estadistica 04_scripts 07_evidencias 08_manuales; do
  [ -d "$RAIZ/$d" ] && cp -a "$RAIZ/$d/." "$SALIDA/$d/" && ok "$d"
done

# --- 2. Diagramas: solo la versión nueva de los BPMN ------------------------------------------
paso "2. Diagramas BPMN"
if [ -n "$BPMN_DIR" ]; then
  [ -d "$BPMN_DIR" ] && cp -a "$BPMN_DIR/." "$SALIDA/01_diagramas/" && ok "BPMN reemplazados desde $BPMN_DIR" || falla "BPMN_DIR no existe: $BPMN_DIR"
fi
if [ -d "$SALIDA/01_diagramas/bpmn_2_0_2" ]; then
  rm -rf "$SALIDA/01_diagramas/bpmn_2_0_2"; ok "quitada la carpeta antigua bpmn_2_0_2/"
fi
rm -f "$SALIDA"/01_diagramas/png/bpmn[A-I].png && ok "quitados png/bpmnA..I.png antiguos (los vigentes están en la raíz de 01_diagramas)"
n_call=$(grep -l "callActivity" "$SALIDA"/01_diagramas/*.bpmn 2>/dev/null | wc -l)
if [ "$n_call" -ge 1 ]; then ok "BPMN vigentes con callActivity: $n_call archivos"; else falla "ningún .bpmn tiene callActivity: son la versión antigua"; fi

# --- 3. Código congelado, desde la etiqueta de Git --------------------------------------------
paso "3. 05_codigo ($ETIQUETA = $CORTO)"
mkdir -p "$TMP/codigo"
git -C "$REPO" archive "$COMMIT" | tar -x -C "$TMP/codigo" || falla "git archive falló"
rm -rf "$TMP/codigo/Claude outputs"
find "$TMP/codigo" \( -name '.~lock*' -o -name '.env' -o -name '*.sqlite3' -o -name '*.key' -o -name '*.exe' \) -print -delete | sed 's/^/           quitado: /'
rm -f "$SALIDA"/05_codigo/*.zip
( cd "$TMP/codigo" && zip -qr "$SALIDA/05_codigo/gastroinsight_ai_$CORTO.zip" . ) && ok "gastroinsight_ai_$CORTO.zip"
git -C "$REPO" log -1 --format='%H  %ad  %an' "$COMMIT" > "$SALIDA/05_codigo/commit.txt"
git -C "$REPO" tag --points-at "$COMMIT" | sed 's/^/etiqueta: /' >> "$SALIDA/05_codigo/commit.txt"

# --- 4. Scripts de medición (de tu carpeta de trabajo) ----------------------------------------
paso "4. 06_scripts_medicion"
rm -rf "$SALIDA/06_scripts_medicion"; mkdir -p "$SALIDA/06_scripts_medicion"
if [ -d "$REPO/scripts/linux" ]; then
  cp -a "$REPO/scripts/linux/." "$SALIDA/06_scripts_medicion/"
  find "$SALIDA/06_scripts_medicion" -name '.~lock*' -print -delete | sed 's/^/           quitado: /'
  ok "scripts/linux copiado"
else falla "no existe scripts/linux en el repositorio"; fi
[ -f "$REPO/scripts/windows/verificar_windows.ps1" ] && cp "$REPO/scripts/windows/verificar_windows.ps1" "$SALIDA/06_scripts_medicion/" && ok "verificar_windows.ps1"
[ -f "$REPO/verificar_windows.ps1" ] && cp "$REPO/verificar_windows.ps1" "$SALIDA/06_scripts_medicion/" && ok "verificar_windows.ps1"

# --- 5. Evidencias (de tu carpeta de trabajo) -------------------------------------------------
paso "5. 07_evidencias"
for e in E02 E03 E04 E06 E07 E08 E10 E21 E26 E28 F1; do
  if [ -d "$REPO/evidencias/$e" ]; then cp -a "$REPO/evidencias/$e/." "$SALIDA/07_evidencias/$e/" 2>/dev/null || { mkdir -p "$SALIDA/07_evidencias/$e"; cp -a "$REPO/evidencias/$e/." "$SALIDA/07_evidencias/$e/"; }; ok "$e (actualizada desde el repositorio)"
  elif [ -d "$SALIDA/07_evidencias/$e" ]; then aviso "$e no está en el repositorio: se conserva la del ZIP base"
  else falla "falta la evidencia $e"; fi
done
if [ -d "$REPO/evidencias/E28/windows" ]; then ok "E28/windows presente (suite en Windows)"; else aviso "no hay E28/windows: la v2.0.1 aún no se corrió en Windows (pendiente 1)"; fi

# Diferencias entre 2.0.0 y la versión entregada, y huellas SHA-256
DIF="$SALIDA/07_evidencias/diferencias_2.0.0_a_$ETIQUETA.txt"
rm -f "$SALIDA"/07_evidencias/diferencias_*.txt
if git -C "$REPO" cat-file -e "$COMMIT_V200^{commit}" 2>/dev/null; then
  G="git -C $REPO --no-pager"
  { echo "Diferencias entre la versión 2.0.0 (commit $COMMIT_V200) y la entregada ($ETIQUETA, commit $CORTO)"; echo
    echo "1. Commits incluidos"; $G log --oneline "$COMMIT_V200..$COMMIT"; echo
    echo "2. Cambios de contenido (se ignoran espacios y finales de línea CRLF/LF)"
    $G diff -w --ignore-cr-at-eol --name-status "$COMMIT_V200" "$COMMIT" -- . ':!evidencias'; echo
    $G diff -w --ignore-cr-at-eol --stat "$COMMIT_V200" "$COMMIT" -- . ':!evidencias'; } > "$DIF"
  ok "$(basename "$DIF")"
else aviso "no está el commit $COMMIT_V200 (2.0.0): no se generó la tabla de diferencias"; fi

HUE="$SALIDA/07_evidencias/huellas_v2.txt"
{ echo "Huellas SHA-256 ($(date -I))"; echo
  ( cd "$REPO/ai_vision/ml_models" 2>/dev/null && sha256sum ./*.onnx 2>/dev/null ) || echo "SIN MODELOS ONNX en ai_vision/ml_models"
  for f in "$INSTALADORES_DIR"/GastroInsightAI-Setup-*.exe "$REPO"/dist/GastroInsightAI-Setup-*.exe; do
    [ -f "$f" ] && ( cd "$(dirname "$f")" && sha256sum "$(basename "$f")" )
  done; } > "$HUE"
grep -q "\.onnx" "$HUE" && ok "huellas de modelos ONNX" || aviso "sin modelos ONNX en ai_vision/ml_models (no se registró su huella)"
grep -q "Setup-" "$HUE" && ok "huellas de instaladores" || aviso "no encontré instaladores GastroInsightAI-Setup-*.exe (huella no registrada)"

# --- 6. Manuales e informe --------------------------------------------------------------------
paso "6. 08_manuales e informe"
if [ -n "$MANUALES_DIR" ]; then
  if [ -d "$MANUALES_DIR" ]; then rm -rf "$SALIDA/08_manuales"; mkdir -p "$SALIDA/08_manuales"; cp -a "$MANUALES_DIR/." "$SALIDA/08_manuales/"; ok "manuales reemplazados desde $MANUALES_DIR"
  else falla "MANUALES_DIR no existe: $MANUALES_DIR"; fi
fi
[ -n "$(ls -A "$SALIDA/08_manuales" 2>/dev/null)" ] && ok "08_manuales: $(ls "$SALIDA/08_manuales" | wc -l) archivos" || falla "08_manuales está vacía"
for m in "$SALIDA"/08_manuales/*.docx; do
  [ -f "$m" ] || continue
  ver=$(python3 - "$m" <<'PY'
import re, sys, zipfile
x = zipfile.ZipFile(sys.argv[1]).read("word/document.xml").decode("utf8", "ignore")
t = re.sub(r"<[^>]+>", "", x)
m = re.search(r"Versi[oó]n\s+(\d+\.\d+\.\d+)", t)
print(m.group(1) if m else "")
PY
)
  etq="${ETIQUETA#v}"
  if [ -n "$ver" ] && [ "$ver" != "$etq" ]; then aviso "$(basename "$m") dice versión $ver y se entrega $etq (¿se actualiza o se aclara en el informe?)"
  elif [ -n "$ver" ]; then ok "$(basename "$m") versión $ver"; fi
done
if [ -n "$INFORME" ]; then
  if [ -f "$INFORME" ]; then mkdir -p "$SALIDA/00_informe"; cp "$INFORME" "$SALIDA/00_informe/"; ok "informe copiado a 00_informe/"
  else falla "INFORME no existe: $INFORME"; fi
fi

# --- 7. Limpieza final y verificaciones -------------------------------------------------------
paso "7. Limpieza y verificaciones"
find "$SALIDA" \( -name '.~lock*' -o -name '.env' -o -name '*.sqlite3' -o -name '*.key' -o -name '*.exe' -o -name '*.onnx' \) -print -delete | sed 's/^/           quitado: /'
# uname -a imprime el nombre del equipo; si es una IP local, se reemplaza en los equipo.txt
for f in $(find "$SALIDA/07_evidencias" -name 'equipo.txt'); do
  if grep -qE '^Linux [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+ ' "$f"; then
    sed -i -E '1s/^Linux [0-9.]+ /Linux equipo-local /' "$f"; aviso "anonimizado el nombre del equipo (IP) en ${f#$SALIDA/}"
  fi
done
[ -z "$(find "$SALIDA" -name '.~lock*' -print -quit)" ] && ok "sin archivos de bloqueo" || falla "quedan archivos de bloqueo"
[ -z "$(unzip -Z1 "$SALIDA"/05_codigo/*.zip | grep -E '(^|/)\.~lock|^Claude outputs/' | head -1)" ] && ok "el ZIP de código no trae bloqueos ni 'Claude outputs/'" || falla "el ZIP de código trae archivos que no deben ir"
IP_LOCAL='192[.]168[.]1[.]9'   # IP del equipo que aparece en el bloqueo y en uname (escrita así para no marcarse a sí mismo)
if grep -rIlE "$IP_LOCAL" "$SALIDA" >/dev/null 2>&1; then falla "aparece la IP local del equipo en: $(grep -rIlE "$IP_LOCAL" "$SALIDA" | head -3 | tr '\n' ' ')"; else ok "sin la IP local del equipo"; fi

E28="$SALIDA/07_evidencias/E28"
if [ -f "$E28/commit.txt" ]; then
  c28="$(sed -n 's/^Commit: //p' "$E28/commit.txt" | head -1)"
  if [ "$c28" = "$COMMIT" ]; then ok "E28 se corrió sobre el commit entregado ($CORTO)"
  else falla "E28 es del commit ${c28:0:7} y se entrega $CORTO. Vuelve a correr: bash scripts/linux/e28_regenerar_evidencias.sh"; fi
else falla "falta E28/commit.txt"; fi
if [ -f "$E28/resumen.txt" ]; then
  tot=$(sed -n 's/^Total de pruebas: *//p' "$E28/resumen.txt" | head -1)
  apr=$(sed -n 's/^Aprobadas: *//p' "$E28/resumen.txt" | head -1)
  cob=$(sed -n 's/^Cobertura total: *//p' "$E28/resumen.txt" | head -1)
  [ -n "$tot" ] && [ "$tot" = "$apr" ] && ok "pruebas $apr/$tot, cobertura $cob" || falla "pruebas no aprobadas del todo ($apr de $tot)"
else falla "falta E28/resumen.txt"; fi

# --- 8. Índice y ZIP final --------------------------------------------------------------------
paso "8. Índice y ZIP"
cat > "$SALIDA/LEEME.md" <<TXT
# GastroInsight AI - Material complementario del informe

Versión entregada: $ETIQUETA (commit $CORTO). Armado el $(date '+%Y-%m-%d %H:%M').
Los datos de imágenes y rostros son sintéticos (ver 07_evidencias/E06/LEEME.txt).

| Carpeta | Contenido |
|---|---|
| 00_informe | Informe final (si se incluyó) |
| 01_diagramas | BPMN 2.0 editables (.bpmn), imágenes (.svg/.png), fuentes Graphviz/Mermaid y casos de uso |
| 02_economia | Modelo económico (v12 histórico y v15 vigente) y sus scripts |
| 03_estadistica | Cálculo de potencia estadística |
| 04_scripts | Scripts con los que se generaron figuras y diagramas del informe |
| 05_codigo | Código de $ETIQUETA (gastroinsight_ai_$CORTO.zip) y commit.txt |
| 06_scripts_medicion | Scripts para repetir las mediciones y las pruebas (ver LEEME.md de la carpeta) |
| 07_evidencias | Evidencias E02..E28 y F1, diferencias entre 2.0.0 y $ETIQUETA, y huellas SHA-256 |
| 08_manuales | Manual de usuario (.docx) y manual interactivo (.html) |

No se incluyen instaladores ni modelos .onnx; su huella SHA-256 está en 07_evidencias/huellas_v2.txt.
TXT
if [ "$fallas" -eq 0 ]; then
  ( cd "$SALIDA_BASE" && rm -f "$NOMBRE.zip" && zip -qr "$NOMBRE.zip" "$NOMBRE" && sha256sum "$NOMBRE.zip" > "$NOMBRE.zip.sha256" )
  echo
  echo "LISTO ($avisos avisos): $SALIDA_BASE/$NOMBRE.zip  ($(du -h "$SALIDA_BASE/$NOMBRE.zip" | cut -f1))"
  cat "$SALIDA_BASE/$NOMBRE.zip.sha256"
else
  echo
  echo "NO se generó el ZIP: $fallas fallas y $avisos avisos. Corrige las líneas [FALLA] y vuelve a correr."
  exit 1
fi

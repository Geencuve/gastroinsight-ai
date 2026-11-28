# -*- mode: python ; coding: utf-8 -*-
from pathlib import Path

from PyInstaller.utils.hooks import collect_data_files, collect_submodules

ROOT = Path(SPECPATH).parent
import os

# Edicion a compilar: GI_BUILD_PLAN=salon (sin modelos de vision) o completo (por defecto).
PLAN = os.environ.get("GI_BUILD_PLAN", "completo").strip().lower()
assert PLAN in ("salon", "completo"), "GI_BUILD_PLAN debe ser salon o completo"
LOCAL_APPS = ["config", "core", "authentication", "venues", "menus", "cameras", "ai_vision", "analytics", "chatbot",
              "api", "reports", "operations", "monitoring", "privacy", "assistant_chat", "sales"]

datas = []
for folder in LOCAL_APPS + ["templates", "staticfiles"]:
    for path in (ROOT / folder).rglob("*"):
        if path.is_file() and "__pycache__" not in path.parts and path.suffix != ".pyc" \
                and not (PLAN == "salon" and path.suffix == ".onnx"):
            datas.append((str(path), str(path.parent.relative_to(ROOT))))
datas += collect_data_files("django", include_py_files=True)
datas += collect_data_files("rest_framework", include_py_files=True)
datas += collect_data_files("reportlab")
if PLAN == "salon":
    plan_file = ROOT / "build_salon" / "plan.txt"
    plan_file.parent.mkdir(parents=True, exist_ok=True)
    plan_file.write_text("salon", encoding="utf-8")
    datas.append((str(plan_file), "."))

hiddenimports = ["decouple", "waitress", "webview", "cv2", "numpy", "scipy", "scipy.stats", "sklearn",
                 "sklearn.linear_model", "sklearn.model_selection", "PIL", "reportlab", "reportlab.platypus",
                 "reportlab.lib", "segno", "rest_framework", "onnxruntime"]
hiddenimports += collect_submodules("django.contrib") + collect_submodules("rest_framework")

# El código de la aplicación se copia como datos, así que PyInstaller no ve sus imports:
# se agregan aquí todos los módulos que importa (CC-17; por ejemplo, PIL.ImageDraw).
import ast


def _imports_de_la_app():
    modulos = set()
    for app in LOCAL_APPS:
        for py in (ROOT / app).rglob("*.py"):
            if py.name.startswith("test") or "tests" in py.parts:
                continue
            try:
                arbol = ast.parse(py.read_text(encoding="utf-8-sig"))
            except (SyntaxError, UnicodeDecodeError):
                continue
            for nodo in ast.walk(arbol):
                if isinstance(nodo, ast.Import):
                    modulos.update(a.name for a in nodo.names)
                elif isinstance(nodo, ast.ImportFrom) and nodo.module and nodo.level == 0:
                    modulos.add(nodo.module)
                    modulos.update(f"{nodo.module}.{a.name}" for a in nodo.names)
    return sorted(m for m in modulos if m.split(".")[0] not in LOCAL_APPS)


hiddenimports += _imports_de_la_app() + collect_submodules("PIL")

a = Analysis(
    [str(ROOT / "desktop" / "launcher.py")],
    pathex=[str(ROOT)],
    datas=datas,
    hiddenimports=hiddenimports,
    excludes=["tensorflow", "keras", "torch", "tkinter", "matplotlib", "IPython", "pytest", "black", "mypy"],
)
pyz = PYZ(a.pure)
exe = EXE(pyz, a.scripts, [], exclude_binaries=True, name="GastroInsightAI", console=False,
          icon=str(ROOT / "desktop" / "icon.ico"))
coll = COLLECT(exe, a.binaries, a.datas, name="GastroInsightAI")

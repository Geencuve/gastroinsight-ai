<#
.SYNOPSIS
  Compila GastroInsight AI y genera el instalador (Windows).
.EXAMPLE
  .\scripts\windows\build_gastroinsight.ps1 -Comercial      # versión que se vende (licencia activa)
  .\scripts\windows\build_gastroinsight.ps1                 # versión demo (licencia apagada)
  -SinPruebas  salta python manage.py test      -SinInstalador  solo PyInstaller      -Spec ruta\archivo.spec
Ejecutar con el entorno virtual activado, desde cualquier carpeta.
#>
param([switch]$Comercial, [switch]$SinPruebas, [switch]$SinInstalador, [string]$Spec = "")
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
Set-Location $Root
$t0 = Get-Date
function Paso($m) { Write-Host "`n== $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "   OK  $m" -ForegroundColor Green }
function Aviso($m){ Write-Host "   !!  $m" -ForegroundColor Yellow }
function Fallo($m){ Write-Host "`nERROR: $m" -ForegroundColor Red; exit 1 }
$Excluir = '\\(venv|\.venv|venv_windows_old|dist|build|\.git|node_modules|__pycache__)\\'

Paso "1. Entorno"
if (-not $env:VIRTUAL_ENV) { Aviso "No hay entorno virtual activo." }
python --version
if ($LASTEXITCODE -ne 0) { Fallo "No encuentro python." }
python -m PyInstaller --version
if ($LASTEXITCODE -ne 0) { Fallo "Falta PyInstaller: pip install pyinstaller" }
$faltan = @(); $eap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
foreach ($m in "waitress webview decouple cv2 onnxruntime segno cryptography django rest_framework PIL reportlab scipy sklearn".Split(" ")) { python -c "import $m" 2>&1 | Out-Null; if ($LASTEXITCODE -ne 0) { $faltan += $m } }
$ErrorActionPreference = $eap
if ($faltan.Count -gt 0) { Fallo "Faltan paquetes en el entorno: $($faltan -join ', ')  (pip install -r requirements.txt)" }
Ok "paquetes de la app instalados"
$sucio = git status --porcelain 2>$null
if ($sucio) { Aviso "Hay cambios sin commit. El instalador no coincidirá con un hash de git." } else { Ok "árbol de git limpio ($(git rev-parse --short HEAD))" }

if (-not (Test-Path "desktop\icon.ico")) { Fallo "Falta desktop\icon.ico (el .spec lo exige). Agrégalo al repositorio con git add -f si está ignorado." }
Paso "2. Que no haya claves ni herramientas de emisión dentro del proyecto"
$prohibidos = Get-ChildItem -Recurse -File -Force -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -notmatch $Excluir } |
  Where-Object { $_.Extension -eq ".pem" -or $_.Name -like "licencia_privada*" -or $_.Name -eq "consola.db" -or $_.Name -like "consola_licencias*" -or $_.Name -like "emitir_licencia*" }
if ($prohibidos) { $prohibidos | ForEach-Object { Write-Host "     $($_.FullName)" }; Fallo "Archivos que no deben ir en el proyecto (revisa la lista)." }
Ok "sin claves privadas ni consola"

Paso "3. Licencia: clave pública"
$tienePub = Select-String -Path "licensing\keys.py" -Pattern "BEGIN PUBLIC KEY" -Quiet
if ($Comercial -and -not $tienePub) { Fallo "Build comercial sin clave pública en licensing\keys.py. Genera claves con la consola y pégala." }
if ($tienePub) { Ok "clave pública presente" } else { Aviso "keys.py sin clave pública (solo válido para demo)." }

Paso "4. Migraciones y pruebas"
Remove-Item Env:LICENSING_ENABLED -ErrorAction SilentlyContinue
# Un clon limpio no trae .env y Django exige SECRET_KEY: se usa una clave temporal SOLO para comprobar y probar.
$usoTemp = $false
if (-not (Test-Path ".env") -and -not $env:SECRET_KEY) {
  $env:SECRET_KEY = [guid]::NewGuid().ToString("N") + [guid]::NewGuid().ToString("N")
  $usoTemp = $true
  Aviso "No hay .env: uso una SECRET_KEY temporal solo para comprobar y probar (no entra al paquete)."
}
python manage.py check
if ($LASTEXITCODE -ne 0) { Fallo "Django no pudo cargar la configuración (revisa el mensaje de arriba, p. ej. variables del .env)." }
Ok "configuración de Django carga"
python manage.py makemigrations --check --dry-run
if ($LASTEXITCODE -ne 0) { Fallo "Hay modelos sin migración. Ejecuta makemigrations y haz commit." }
Ok "migraciones al día"
if ($SinPruebas) { Aviso "pruebas omitidas" } else {
  python manage.py test
  if ($LASTEXITCODE -ne 0) { Fallo "Las pruebas fallaron." }
  Ok "pruebas aprobadas"
}
if ($usoTemp) { Remove-Item Env:SECRET_KEY -ErrorAction SilentlyContinue }

Paso "5. Versión del instalador"
$iss = "desktop\installer.iss"
if (-not (Test-Path $iss)) { Fallo "No encuentro $iss" }
$ver = Select-String -Path $iss -Pattern '#define\s+\w*Version\w*\s+"([^"]+)"' | Select-Object -First 1
if ($ver) { Write-Host "   El instalador dirá: $($ver.Matches[0].Groups[1].Value)  (si no es la correcta, ejecuta actualizar_version y vuelve a correr)" -ForegroundColor White } else { Aviso "No pude leer la versión de $iss" }

Paso "6. Compilar con PyInstaller"
if (-not $Spec) {
  $f = Get-ChildItem -Recurse -Depth 2 -Filter *.spec -File | Where-Object { $_.FullName -notmatch $Excluir } | Select-Object -First 1
  if (-not $f) { Fallo "No encontré un .spec. Indica uno con -Spec ruta\archivo.spec" }
  $Spec = $f.FullName
}
Write-Host "   spec: $Spec"
$flag = "licensing\build_flags.py"
try {
  if ($Comercial) { Set-Content -Path $flag -Value "ENABLED = True" -Encoding ascii; Ok "build comercial: control de licencia ACTIVO" }
  elseif (Test-Path $flag) { Remove-Item $flag }
  python -m PyInstaller --noconfirm --clean $Spec
  if ($LASTEXITCODE -ne 0) { Fallo "PyInstaller falló." }
  $dist = "dist\GastroInsightAI"
  if (-not (Test-Path $dist)) { Fallo "No existe $dist. Si tu spec usa otro nombre, ajusta `$dist en este script." }
  $int = Join-Path $dist "_internal"
  if ($Comercial) { $dst = Join-Path $int "licensing"; if (Test-Path $dst) { Copy-Item $flag $dst -Force } }
} finally { if (Test-Path $flag) { Remove-Item $flag } }

Paso "7. Revisar el resultado"
$debe = @("licensing\templates\licensing\license.html","licensing\templates\licensing\banner.html","licensing\migrations\0001_initial.py")
foreach ($d in $debe) { if (Test-Path (Join-Path $int $d)) { Ok $d } else { Fallo "Falta $d dentro de $int. Agrega la carpeta licensing/ a los datos del .spec." } }
if ($Comercial) { if (Test-Path (Join-Path $int "licensing\build_flags.py")) { Ok "build_flags.py incluido" } else { Aviso "No encontré build_flags.py en $int; verifica el control de licencia al instalar." } }
$malos = Get-ChildItem -Recurse -File $dist | Where-Object { $_.Extension -eq ".pem" -or $_.Name -like "licencia_privada*" -or $_.Name -like "consola*" -or $_.Name -like "emitir_licencia*" }
if ($malos) { $malos | ForEach-Object { Write-Host "     $($_.FullName)" }; Fallo "El paquete contiene archivos que no deben distribuirse." }
Ok "paquete sin claves ni consola"

if ($SinInstalador) { Paso "Listo (sin instalador)"; exit 0 }
Paso "8. Instalador (Inno Setup)"
$cand = @("$env:ProgramFiles(x86)\Inno Setup 6\ISCC.exe","$env:ProgramFiles\Inno Setup 6\ISCC.exe","$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe")
$iscc = $cand | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { $c = Get-Command ISCC.exe -ErrorAction SilentlyContinue; if ($c) { $iscc = $c.Source } }
if (-not $iscc) { Fallo "No encuentro Inno Setup (ISCC.exe). Instálalo desde jrsoftware.org." }
& $iscc $iss
if ($LASTEXITCODE -ne 0) { Fallo "Inno Setup falló." }
$exe = Get-ChildItem -Recurse -File -Filter *Setup*.exe | Where-Object { $_.FullName -notmatch $Excluir -and $_.LastWriteTime -gt $t0 } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $exe) { Fallo "No encontré el instalador generado." }
$h = (Get-FileHash $exe.FullName -Algorithm SHA256).Hash
Paso "Listo"
Write-Host "   $($exe.FullName)"
Write-Host "   SHA-256: $h"
Write-Host "   Tiempo: $([int]((Get-Date) - $t0).TotalSeconds) s"

# Construye la edicion Plan Salon de GastroInsight AI para Windows (sin modelos de vision).
# Uso: powershell -ExecutionPolicy Bypass -File desktop\build_windows_salon.ps1
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)
.\venv\Scripts\Activate.ps1
$env:PYTHONIOENCODING = "utf-8"
$env:GI_BUILD_PLAN = "salon"
$version = "2.1.0"

Write-Host "1/5 Dependencias de escritorio..." -ForegroundColor Cyan
python -m pip install -q -r requirements-desktop.txt

Write-Host "2/5 Icono (esta edicion no incluye los modelos de IA)..." -ForegroundColor Cyan
python desktop\make_icon.py

Write-Host "3/5 Archivos estaticos..." -ForegroundColor Cyan
python manage.py collectstatic --noinput --clear -v 0

Write-Host "4/5 Empaquetando con PyInstaller (puede tardar 10-15 minutos)..." -ForegroundColor Cyan
pyinstaller desktop\gastroinsight.spec --noconfirm --clean --distpath dist_salon --workpath build_salon
$modelos = Get-ChildItem dist_salon -Recurse -Filter *.onnx -ErrorAction SilentlyContinue | Where-Object { $_.FullName -like "*ml_models*" }
if ($modelos) { throw "El paquete Salon no debe incluir los modelos de vision (ml_models)." }
$planFile = Get-ChildItem dist_salon -Recurse -Filter plan.txt | Select-Object -First 1
if (-not $planFile -or (Get-Content $planFile.FullName -Raw).Trim() -ne "salon") { throw "Falta plan.txt con el valor salon en el paquete." }

Write-Host "5/5 Creando el instalador..." -ForegroundColor Cyan
function Find-Iscc {
    foreach ($p in @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
                     "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe")) { if (Test-Path $p) { return $p } }
    return $null
}
$iscc = Find-Iscc
if (-not $iscc) { throw "No se encontro Inno Setup 6. Instalalo desde jrsoftware.org y vuelve a ejecutar." }

function Swap([string]$t, [string]$old, [string]$new) {
    if (-not $t.Contains($old)) { throw "No se encontro en installer.iss: $old" }
    return $t.Replace($old, $new)
}
$utf8bom = New-Object System.Text.UTF8Encoding($true)
$txt = [IO.File]::ReadAllText("desktop\installer.iss", [Text.Encoding]::UTF8)
$txt = Swap $txt '#define AppName "GastroInsight AI"' '#define AppName "GastroInsight AI Salon"'
$txt = Swap $txt '#define AppVersion "2.0.0"' "#define AppVersion `"$version`""
$txt = Swap $txt 'AppId={{8F3B2C1A-5D4E-4F6A-9B7C-1E2D3F4A5B6C}' 'AppId={{7C1E5A93-2D84-4B6F-A0C7-3E9D8F1B2A56}'
$txt = Swap $txt 'DefaultDirName={localappdata}\Programs\GastroInsight AI' 'DefaultDirName={localappdata}\Programs\GastroInsight AI Salon'
$txt = Swap $txt 'DefaultGroupName=GastroInsight AI' 'DefaultGroupName=GastroInsight AI Salon'
$txt = Swap $txt 'OutputBaseFilename=GastroInsightAI-Setup-{#AppVersion}' 'OutputBaseFilename=GastroInsightAI-Salon-Setup-{#AppVersion}'
$txt = Swap $txt '"..\dist\GastroInsightAI\*"' '"..\dist_salon\GastroInsightAI\*"'
$txt = [regex]::Replace($txt, 'Name: "(\{[a-z]+\})\\GastroInsight AI', 'Name: "$1\GastroInsight AI Salon')
$gen = "desktop\installer_salon.generated.iss"
[IO.File]::WriteAllText($gen, $txt, $utf8bom)
try { & $iscc $gen } finally { Remove-Item $gen -ErrorAction SilentlyContinue }

$setup = Get-ChildItem dist\GastroInsightAI-Salon-Setup-*.exe | Select-Object -First 1
$hash = (Get-FileHash $setup.FullName -Algorithm SHA256).Hash.ToLower()
"$hash  $($setup.Name)" | Set-Content "$($setup.FullName).sha256.txt" -Encoding ASCII
Write-Host ""
Write-Host "Listo: $($setup.FullName) ($([math]::Round($setup.Length / 1MB)) MB)" -ForegroundColor Green
Write-Host "SHA-256: $hash" -ForegroundColor Green

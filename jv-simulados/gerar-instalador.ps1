param(
    [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$AppVersion = '0.1.52',
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]*$')][string]$ImageLabel = '0.1.52-beta'
)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

if (-not (Get-Command jpackage -ErrorAction SilentlyContinue)) { throw 'jpackage do JDK 21 não encontrado.' }
if (-not (Get-Command candle -ErrorAction SilentlyContinue) -or -not (Get-Command light -ErrorAction SilentlyContinue)) {
    throw 'WiX Toolset 3 não encontrado; necessário para gerar instalador EXE.'
}

$image = Join-Path $PSScriptRoot "dist\JVSimulados-$ImageLabel\JVSimulados"
$launcher = Join-Path $image 'JVSimulados.exe'
$destination = Join-Path $PSScriptRoot "dist\installer-beta-v$AppVersion-$ImageLabel"
$expected = Join-Path $destination "JVSimulados-$AppVersion.exe"
if (-not (Test-Path -LiteralPath $launcher)) { throw "Aplicativo portátil não encontrado: $launcher" }
if (Test-Path -LiteralPath $destination) { throw "Destino já existe; não será sobrescrito: $destination" }
New-Item -ItemType Directory -Path $destination | Out-Null

& jpackage --type exe --app-image $image --name JVSimulados --app-version $AppVersion --vendor 'J.V.' --install-dir 'JVSimuladosBeta' --win-upgrade-uuid '879b52ec-4af7-4a9d-9980-aee62960c923' --dest $destination --temp (Join-Path $PSScriptRoot "target\jpackage-installer-$ImageLabel") --win-per-user-install
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $expected)) { throw 'Geração do instalador falhou.' }
Write-Host "Instalador criado: $expected"

param([ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]*$')][string]$PackageLabel = '0.1.38',
      [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$AppVersion = '0.1.38')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

if (-not (Get-Command mvn -ErrorAction SilentlyContinue)) { throw 'Maven não encontrado no PATH.' }
if (-not (Get-Command jpackage -ErrorAction SilentlyContinue)) { throw 'JDK 21 com jpackage não encontrado no PATH.' }

$project = [xml](Get-Content -LiteralPath (Join-Path $PSScriptRoot 'pom.xml') -Raw)
$version = [string]$project.project.version
if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Versão inválida no pom.xml.' }
if ($AppVersion -ne $version) { throw 'AppVersion deve corresponder à versão do pom.xml.' }
$inputDir = Join-Path $PSScriptRoot 'target\jpackage-input'
$outputDir = Join-Path $PSScriptRoot "dist\JVSimulados-$PackageLabel"
$exePath = Join-Path $outputDir 'JVSimulados\JVSimulados.exe'
if (Test-Path -LiteralPath $outputDir) { throw "Destino já existe; escolha uma nova versão antes de empacotar: $outputDir" }

& mvn -q test package
if ($LASTEXITCODE -ne 0) { throw 'Compilação ou testes falharam.' }
& mvn -q org.apache.maven.plugins:maven-dependency-plugin:3.7.0:copy-dependencies "-DincludeScope=runtime" "-DoutputDirectory=$inputDir"
if ($LASTEXITCODE -ne 0) { throw 'Cópia das dependências falhou.' }
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "target\jv-simulados-$version.jar") -Destination $inputDir -ErrorAction Stop

& jpackage --type app-image --input $inputDir --name JVSimulados --app-version $AppVersion --main-jar "jv-simulados-$version.jar" --main-class br.com.jvsimulados.ui.Launcher --icon (Join-Path $PSScriptRoot 'assets\jv-simulados.ico') --dest $outputDir --temp (Join-Path $PSScriptRoot "target\jpackage-work-$PackageLabel") --java-options '-Dfile.encoding=UTF-8'
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exePath)) { throw 'Empacotamento falhou.' }
Write-Host "Aplicativo portátil criado: $exePath"

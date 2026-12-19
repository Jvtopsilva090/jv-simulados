$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if (-not (Get-Command java -ErrorAction SilentlyContinue)) { throw 'Java 21 ou superior não encontrado no PATH.' }
if (-not (Get-Command mvn -ErrorAction SilentlyContinue)) { throw 'Maven não encontrado no PATH.' }
mvn javafx:run
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

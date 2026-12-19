$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if (-not (Get-Command mvn -ErrorAction SilentlyContinue)) { throw 'Maven não encontrado no PATH.' }
mvn clean test package
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

param(
    # Gera o WinTool.ps1 a partir de src\ antes de testar.
    [switch]$Build,
    [ValidateSet("None", "Normal", "Detailed", "Diagnostic")]
    [string]$Output = "Detailed"
)

# Roda a suite Pester do GL WinTool. Nenhum teste altera o Windows:
# registro, AppX, winget e servicos nunca sao executados de verdade.

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

$pester = Get-Module -ListAvailable Pester | Where-Object { $_.Version -ge [version]"5.5.0" } | Sort-Object Version -Descending | Select-Object -First 1
if (-not $pester) {
    throw "Pester 5.5+ nao encontrado. Instale com: Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -Force -SkipPublisherCheck"
}
Import-Module $pester -Force

if ($Build) {
    & (Join-Path $projectRoot "Build-WinToolScript.ps1")
}

$config = New-PesterConfiguration
$config.Run.Path = Join-Path $projectRoot "tests"
$config.Run.Exit = $true
$config.Output.Verbosity = $Output
$config.TestResult.Enabled = $true
$config.TestResult.OutputPath = Join-Path $projectRoot "dist\test-results.xml"
New-Item -ItemType Directory -Path (Join-Path $projectRoot "dist") -Force | Out-Null

Invoke-Pester -Configuration $config

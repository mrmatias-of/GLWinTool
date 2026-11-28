param(
    # Apenas confere se o WinTool.ps1 esta sincronizado com src\WinTool, sem gravar nada.
    [switch]$Check,
    [string]$OutputPath = "WinTool.ps1"
)

# Gera o WinTool.ps1 (arquivo unico distribuido) a partir dos modulos em src\WinTool.
# Os modulos sao concatenados em ordem alfabetica (prefixo numerico) e cada linha
# "#include <caminho>" e substituida pelo conteudo do arquivo indicado (relativo a src\).
# Edite sempre os arquivos em src\ e rode este script; nunca edite o WinTool.ps1 direto.

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcRoot = Join-Path $projectRoot "src"
$moduleRoot = Join-Path $srcRoot "WinTool"

function Get-WinToolScriptContent {
    $modules = @(Get-ChildItem -LiteralPath $moduleRoot -Filter "*.ps1" -File | Sort-Object Name)
    if ($modules.Count -eq 0) {
        throw "Nenhum modulo encontrado em $moduleRoot"
    }

    $output = [System.Collections.Generic.List[string]]::new()
    foreach ($module in $modules) {
        foreach ($line in [IO.File]::ReadAllLines($module.FullName)) {
            if ($line -match '^\s*#include\s+(\S+)\s*$') {
                $includePath = Join-Path $srcRoot ($Matches[1] -replace '/', '\')
                if (-not (Test-Path -LiteralPath $includePath)) {
                    throw "Include nao encontrado em $($module.Name): $includePath"
                }
                foreach ($includeLine in [IO.File]::ReadAllLines($includePath)) {
                    $output.Add($includeLine)
                }
            } else {
                $output.Add($line)
            }
        }
    }
    return (($output -join "`r`n") + "`r`n")
}

$content = Get-WinToolScriptContent
$outputFullPath = Join-Path $projectRoot $OutputPath

if ($Check) {
    $current = if (Test-Path -LiteralPath $outputFullPath) { [IO.File]::ReadAllText($outputFullPath) } else { "" }
    if (($current -replace "`r`n", "`n") -ne ($content -replace "`r`n", "`n")) {
        Write-Host "WinTool.ps1 desatualizado. Rode: powershell -ExecutionPolicy Bypass -File .\Build-WinToolScript.ps1" -ForegroundColor Yellow
        exit 1
    }
    Write-Host "WinTool.ps1 sincronizado com src\WinTool."
    exit 0
}

New-Item -ItemType Directory -Path (Split-Path -Parent $outputFullPath) -Force | Out-Null
[IO.File]::WriteAllText($outputFullPath, $content, [Text.UTF8Encoding]::new($false))
Write-Host "Gerado: $outputFullPath"

# Carrega somente os modulos "puros" do GL WinTool (sem WPF, sem efeitos colaterais)
# para testes unitarios. Use com dot-source dentro de BeforeAll:
#   . "$PSScriptRoot\TestHelpers.ps1"

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:ModuleRoot = Join-Path $script:RepoRoot "src\WinTool"

foreach ($moduleName in @("03-Core.ps1", "04-Validation.ps1", "05-Selection.ps1", "07-Tweaks.ps1")) {
    . (Join-Path $script:ModuleRoot $moduleName)
}

# Write-Log real depende da caixa de log WPF; nos testes guardamos as mensagens.
$script:TestLog = [System.Collections.Generic.List[string]]::new()
function Write-Log {
    param([string]$Message)
    $script:TestLog.Add($Message)
}

# Funcoes de interface chamadas pelas selecoes: neutras nos testes.
function Refresh-AppGrid { }
function Show-AppxView { }

function Initialize-TestCatalogs {
    $configRoot = Join-Path $script:RepoRoot "config"
    $script:Catalog = Get-Content -LiteralPath (Join-Path $configRoot "apps.json") -Raw | ConvertFrom-Json
    $script:Tweaks = Get-Content -LiteralPath (Join-Path $configRoot "tweaks.json") -Raw | ConvertFrom-Json
    $script:Presets = Get-Content -LiteralPath (Join-Path $configRoot "presets.json") -Raw | ConvertFrom-Json
    $script:AppxCatalog = Get-Content -LiteralPath (Join-Path $configRoot "appx.json") -Raw | ConvertFrom-Json
    $script:SelectedAppIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $script:SelectedTweakNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $script:SelectedAppxNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $script:TweakCheckboxes = [System.Collections.ArrayList]::new()
    $script:SelectedCountText = $null
    $script:IconRoot = Join-Path $script:RepoRoot "assets\icons"
}

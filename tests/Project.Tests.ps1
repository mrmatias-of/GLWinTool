BeforeDiscovery {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $moduleFiles = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot "src\WinTool") -Filter "*.ps1" | ForEach-Object { @{ Name = $_.Name; Path = $_.FullName } })
    $jsonFiles = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot "config") -Filter "*.json" | ForEach-Object { @{ Name = $_.Name; Path = $_.FullName } })
}

BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    $script:ScriptPath = Join-Path $script:RepoRoot "WinTool.ps1"
    $script:Apps = Get-Content -LiteralPath (Join-Path $script:RepoRoot "config\apps.json") -Raw | ConvertFrom-Json
    $script:TweakCatalog = Get-Content -LiteralPath (Join-Path $script:RepoRoot "config\tweaks.json") -Raw | ConvertFrom-Json
    $script:AppxItems = Get-Content -LiteralPath (Join-Path $script:RepoRoot "config\appx.json") -Raw | ConvertFrom-Json
    $script:AllTweakItems = @(foreach ($category in $script:TweakCatalog.PSObject.Properties) { @($category.Value) })

    function Get-ParseErrors([string]$Path) {
        $tokens = $null
        $errors = $null
        [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors) | Out-Null
        return @($errors)
    }
}

Describe "Build do WinTool.ps1" {
    It "WinTool.ps1 esta sincronizado com src\WinTool (rode Build-WinToolScript.ps1)" {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:RepoRoot "Build-WinToolScript.ps1") -Check | Out-Null
        $LASTEXITCODE | Should -Be 0
    }

    It "WinTool.ps1 gerado nao tem erros de sintaxe" {
        Get-ParseErrors $script:ScriptPath | Should -BeNullOrEmpty
    }

    It "WinTool.ps1 fica somente em ASCII (compativel com Windows PowerShell 5.1 sem BOM)" {
        $text = [IO.File]::ReadAllText($script:ScriptPath)
        [regex]::IsMatch($text, '[^\x00-\x7F]') | Should -BeFalse
    }

    It "modulo <Name> nao tem erros de sintaxe" -ForEach $moduleFiles {
        Get-ParseErrors $Path | Should -BeNullOrEmpty
    }

    It "nenhuma funcao e definida em dois modulos" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $names = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and -not ($n.Parent.Parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) }, $true) | ForEach-Object Name)
        $duplicates = @($names | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
        $duplicates | Should -BeNullOrEmpty
    }

    It "MainWindow.xaml e XML valido e carrega no WPF" {
        $xamlPath = Join-Path $script:RepoRoot "src\ui\MainWindow.xaml"
        [xml](Get-Content -LiteralPath $xamlPath -Raw) | Should -Not -BeNullOrEmpty
        # WPF exige thread STA: carrega em um powershell.exe -STA separado.
        $probe = Join-Path $TestDrive "load-xaml.ps1"
        Set-Content -LiteralPath $probe -Encoding ASCII -Value @'
param($Path)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName PresentationFramework
$reader = [System.Xml.XmlReader]::Create([System.IO.StringReader](Get-Content -LiteralPath $Path -Raw))
$window = [Windows.Markup.XamlReader]::Load($reader)
foreach ($name in @("InstallTab", "TweaksTab", "ConfigTab", "UpdatesTab", "AppxTab", "Win11Tab", "LogBox", "AppsPanel", "SearchBox", "CategoryBox")) {
    if (-not $window.FindName($name)) { throw "Controle ausente: $name" }
}
"ok"
'@
        $loaded = & powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File $probe -Path $xamlPath
        $LASTEXITCODE | Should -Be 0
        ($loaded -join "") | Should -Be "ok"
    }
}

Describe "Versao" {
    BeforeAll {
        $script:Version = (Get-Content -LiteralPath (Join-Path $script:RepoRoot "VERSION") -Raw).Trim()
    }

    It "VERSION segue x.y.z" {
        $script:Version | Should -Match '^\d+\.\d+\.\d+(-dev)?$'
    }

    It "update.json usa a mesma versao do arquivo VERSION" {
        (Get-Content -LiteralPath (Join-Path $script:RepoRoot "update.json") -Raw | ConvertFrom-Json).version | Should -Be $script:Version
    }

    It "BundledVersion do WinTool.ps1 acompanha VERSION" {
        (Get-Content -LiteralPath $script:ScriptPath -Raw) | Should -Match ('\$script:BundledVersion = "' + [regex]::Escape($script:Version) + '"')
    }

    It "app nativo (GLWinToolNative.cs) acompanha VERSION" {
        $cs = Get-Content -LiteralPath (Join-Path $script:RepoRoot "src\native-single\GLWinToolNative.cs") -Raw
        $cs | Should -Match ('AppVersion = "' + [regex]::Escape($script:Version) + '"')
        $cs | Should -Match ('AssemblyInformationalVersion\("' + [regex]::Escape($script:Version) + '"\)')
        $cs | Should -Match ('AssemblyFileVersion\("' + [regex]::Escape($script:Version) + '\.0"\)')
    }

    It "README mostra a versao atual" {
        (Get-Content -LiteralPath (Join-Path $script:RepoRoot "README.md") -Raw) | Should -Match ('Versao atual: <code>' + [regex]::Escape($script:Version) + '</code>')
    }

    It "links de atualizacao apontam para o repositorio GLWinTool" {
        $manifest = Get-Content -LiteralPath (Join-Path $script:RepoRoot "update.json") -Raw | ConvertFrom-Json
        foreach ($url in @($manifest.releaseUrl, $manifest.zipUrl, $manifest.exeUrl)) {
            $url | Should -Match '^https://github\.com/mrmatias-of/GLWinTool/'
        }
    }
}

Describe "Catalogos em config" {
    It "<Name> e JSON valido" -ForEach $jsonFiles {
        { Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json } | Should -Not -Throw
    }

    It "todo app tem nome, id, categoria e descricao" {
        $broken = @($script:Apps | Where-Object { -not $_.name -or -not $_.id -or -not $_.category -or -not $_.description } | ForEach-Object { "$($_.id)" })
        $broken | Should -BeNullOrEmpty
    }

    It "ids de apps sao unicos (sem diferenciar maiusculas)" {
        $duplicates = @($script:Apps | Group-Object { $_.id.ToLowerInvariant() } | Where-Object Count -gt 1 | ForEach-Object Name)
        $duplicates | Should -BeNullOrEmpty
    }

    It "todo app tem icone em assets\icons" {
        $missing = @($script:Apps | Where-Object {
            $file = ($_.id -replace '[^a-zA-Z0-9.-]', '_') + ".png"
            -not (Test-Path -LiteralPath (Join-Path $script:RepoRoot "assets\icons\$file"))
        } | ForEach-Object id)
        $missing | Should -BeNullOrEmpty
    }

    It "ajustes tem nomes unicos" {
        $duplicates = @($script:AllTweakItems | Group-Object name | Where-Object Count -gt 1 | ForEach-Object Name)
        $duplicates | Should -BeNullOrEmpty
    }

    It "ajustes de registro seguros sao reversiveis e bem formados" {
        $broken = @($script:AllTweakItems | Where-Object { $_.safe -and $_.type -eq "registry" } | Where-Object {
            ($_.path -notmatch '^(HKCU|HKLM|HKCR|HKU|HKCC):\\') -or
            [string]::IsNullOrWhiteSpace($_.property) -or
            ($null -eq $_.undoValue) -or
            ($_.valueKind -and $_.valueKind -notin @("DWord", "QWord", "String", "ExpandString", "MultiString", "Binary"))
        } | ForEach-Object name)
        $broken | Should -BeNullOrEmpty
    }

    It "ajustes de comando usam apenas executaveis do sistema conhecidos" {
        $unexpected = @($script:AllTweakItems | Where-Object { $_.type -eq "command" -and $_.command -notin @("powercfg.exe") } | ForEach-Object name)
        $unexpected | Should -BeNullOrEmpty
    }

    It "AppX tem pacote unico e flag safe definida" {
        @($script:AppxItems | Where-Object { -not $_.package -or $null -eq $_.safe }) | Should -BeNullOrEmpty
        @($script:AppxItems | Group-Object package | Where-Object Count -gt 1) | Should -BeNullOrEmpty
    }
}

Describe "Autotestes embutidos do WinTool.ps1" {
    It "-ValidateOnly termina com sucesso" {
        $output = & powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File $script:ScriptPath -ValidateOnly
        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match "ValidateOnly OK"
    }

    It "-SelfTest termina com sucesso" {
        $output = & powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File $script:ScriptPath -SelfTest
        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match "SelfTest OK"
    }
}

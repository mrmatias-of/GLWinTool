BeforeAll {
    . "$PSScriptRoot\TestHelpers.ps1"
    Initialize-TestCatalogs
}

Describe "Get-WingetPackageArguments" {
    It "monta install silencioso e exato pelo winget" {
        $wingetArgs = Get-WingetPackageArguments -Action install -PackageId "Notepad++.Notepad++"
        $wingetArgs[0] | Should -Be "install"
        $wingetArgs | Should -Contain "--exact"
        $wingetArgs | Should -Contain "--silent"
        $wingetArgs | Should -Contain "--accept-package-agreements"
        $wingetArgs[$wingetArgs.IndexOf("--source") + 1] | Should -Be "winget"
        $wingetArgs[$wingetArgs.IndexOf("--id") + 1] | Should -Be "Notepad++.Notepad++"
    }

    It "usa a origem msstore e remove o prefixo para apps da Microsoft Store" {
        $wingetArgs = Get-WingetPackageArguments -Action install -PackageId "msstore:9NKSQGP7F2NH"
        $wingetArgs[$wingetArgs.IndexOf("--source") + 1] | Should -Be "msstore"
        $wingetArgs[$wingetArgs.IndexOf("--id") + 1] | Should -Be "9NKSQGP7F2NH"
    }

    It "aceita o prefixo msstore sem diferenciar maiusculas" {
        $wingetArgs = Get-WingetPackageArguments -Action upgrade -PackageId "MSSTORE:9NKSQGP7F2NH"
        $wingetArgs | Should -Contain "msstore"
    }

    It "nao envia --accept-package-agreements no uninstall" {
        $wingetArgs = Get-WingetPackageArguments -Action uninstall -PackageId "Git.Git"
        $wingetArgs[0] | Should -Be "uninstall"
        $wingetArgs | Should -Not -Contain "--accept-package-agreements"
    }

    It "retorna vazio para id <Id>" -ForEach @(@{ Id = "na" }, @{ Id = " " }) {
        @(Get-WingetPackageArguments -Action install -PackageId $Id).Count | Should -Be 0
    }

    It "rejeita acao desconhecida" {
        { Get-WingetPackageArguments -Action remove -PackageId "Git.Git" } | Should -Throw
    }

    It "upgrade --all inclui pacotes desconhecidos e e silencioso" {
        $wingetArgs = Get-WingetUpgradeAllArguments
        $wingetArgs | Should -Contain "--all"
        $wingetArgs | Should -Contain "--include-unknown"
        $wingetArgs | Should -Contain "--silent"
    }
}

Describe "Get-ActionLabel" {
    It "traduz <Action> para <Label>" -ForEach @(
        @{ Action = "install"; Label = "Instalar" },
        @{ Action = "uninstall"; Label = "Desinstalar" },
        @{ Action = "upgrade"; Label = "Atualizar" }
    ) {
        Get-ActionLabel -Action $Action | Should -Be $Label
    }
}

Describe "Get-AppListPreview" {
    It "lista todos quando abaixo do limite" {
        $apps = @([pscustomobject]@{ name = "A" }, [pscustomobject]@{ name = "B" })
        Get-AppListPreview -Apps $apps -Limit 5 | Should -Be "- A`n- B"
    }

    It "resume o excedente acima do limite" {
        $apps = 1..5 | ForEach-Object { [pscustomobject]@{ name = "App$_" } }
        $preview = Get-AppListPreview -Apps $apps -Limit 2
        $preview | Should -Be "- App1`n- App2`n... e mais 3 app(s)."
    }
}

Describe "Convert-RegistryPathForRegExe" {
    It "converte <In> em <Out>" -ForEach @(
        @{ In = "HKCU:\Software\Teste"; Out = "HKEY_CURRENT_USER\Software\Teste" },
        @{ In = "HKLM:\SOFTWARE\Policies"; Out = "HKEY_LOCAL_MACHINE\SOFTWARE\Policies" },
        @{ In = "HKCR:\.txt"; Out = "HKEY_CLASSES_ROOT\.txt" },
        @{ In = "HKU:\.DEFAULT"; Out = "HKEY_USERS\.DEFAULT" },
        @{ In = "HKCU:/Software/Barra"; Out = "HKEY_CURRENT_USER\Software\Barra" },
        @{ In = ""; Out = "" }
    ) {
        Convert-RegistryPathForRegExe -Path $In | Should -Be $Out
    }
}

Describe "ConvertTo-ProcessArgument" {
    It "mantem argumentos simples sem aspas" {
        ConvertTo-ProcessArgument -Argument "/y" | Should -Be "/y"
        ConvertTo-ProcessArgument -Argument "C:\sem\espaco\" | Should -Be "C:\sem\espaco\"
    }

    It "coloca aspas quando ha espaco" {
        ConvertTo-ProcessArgument -Argument "C:\Program Files\x.reg" | Should -Be '"C:\Program Files\x.reg"'
    }

    It "dobra a barra final antes da aspa de fechamento" {
        ConvertTo-ProcessArgument -Argument "C:\Pasta Com Espaco\" | Should -Be '"C:\Pasta Com Espaco\\"'
    }

    It "escapa aspas internas e barras que as antecedem" {
        ConvertTo-ProcessArgument -Argument 'diz "oi"' | Should -Be '"diz \"oi\""'
        ConvertTo-ProcessArgument -Argument 'a\"b c' | Should -Be '"a\\\"b c"'
    }

    It "representa string vazia como aspas vazias" {
        ConvertTo-ProcessArgument -Argument "" | Should -Be '""'
    }

    It "chega intacto ao processo filho: <Value>" -ForEach @(
        @{ Value = "simples" },
        @{ Value = "com espaco" },
        @{ Value = "C:\Pasta Com Espaco\" },
        @{ Value = 'aspas "internas" aqui' },
        @{ Value = 'barra\"aspa e espaco' }
    ) {
        $echo = Join-Path $TestDrive "echo-arg.ps1"
        Set-Content -LiteralPath $echo -Value '[Console]::Out.Write($args[0])' -Encoding ASCII
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.FileName = "powershell.exe"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$echo`" " + (ConvertTo-ProcessArgument -Argument $Value)
        $psi.RedirectStandardOutput = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $process = [System.Diagnostics.Process]::Start($psi)
        $output = $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
        $output | Should -BeExactly $Value
    }
}

Describe "Get-AllTweaks" {
    It "achata todas as categorias do tweaks.json" {
        $expected = 0
        foreach ($category in $script:Tweaks.PSObject.Properties) { $expected += @($category.Value).Count }
        @(Get-AllTweaks).Count | Should -Be $expected
    }

    It "preserva a categoria e converte safe em booleano" {
        $tweak = Get-AllTweaks | Select-Object -First 1
        $tweak.category | Should -Not -BeNullOrEmpty
        $tweak.safe | Should -BeOfType [bool]
    }
}

Describe "Select-TweakPreset" {
    It "Minimo seleciona os 6 ajustes previstos (nenhum nome orfao)" {
        Select-TweakPreset -Preset Minimo
        $script:SelectedTweakNames.Count | Should -Be 6
    }

    It "Padrao seleciona os 19 ajustes previstos (nenhum nome orfao)" {
        Select-TweakPreset -Preset Padrao
        $script:SelectedTweakNames.Count | Should -Be 19
    }

    It "Avancado seleciona todos os ajustes seguros" {
        Select-TweakPreset -Preset Avancado
        $script:SelectedTweakNames.Count | Should -Be @(Get-AllTweaks | Where-Object { $_.safe }).Count
    }

    It "Clear-TweakSelection zera a selecao" {
        Select-TweakPreset -Preset Padrao
        Clear-TweakSelection
        $script:SelectedTweakNames.Count | Should -Be 0
    }
}

Describe "Selecao de apps e AppX" {
    It "Set-AppSelection adiciona e remove sem diferenciar maiusculas" {
        $app = [pscustomobject]@{ id = "Git.Git"; name = "Git" }
        Set-AppSelection -App $app -Selected $true
        $script:SelectedAppIds.Contains("git.git") | Should -BeTrue
        Set-AppSelection -App $app -Selected $false
        $script:SelectedAppIds.Count | Should -Be 0
    }

    It "Set-AppSelection ignora app sem id" {
        Set-AppSelection -App ([pscustomobject]@{ id = ""; name = "X" }) -Selected $true
        $script:SelectedAppIds.Count | Should -Be 0
    }

    It "Get-SelectedApps segue a ordem do catalogo" {
        $script:SelectedAppIds.Clear()
        $last = $script:Catalog[-1]
        $first = $script:Catalog[0]
        [void]$script:SelectedAppIds.Add($last.id)
        [void]$script:SelectedAppIds.Add($first.id)
        $selected = @(Get-SelectedApps)
        $selected[0].id | Should -Be $first.id
        $selected[1].id | Should -Be $last.id
        $script:SelectedAppIds.Clear()
    }

    It "Select-SafeAppx marca apenas os itens seguros" {
        Select-SafeAppx
        $safe = @($script:AppxCatalog | Where-Object { $_.safe }).Count
        $script:SelectedAppxNames.Count | Should -Be $safe
    }

    It "Select-SafeAppx nunca marca item bloqueado" {
        $script:AppxCatalog = @($script:AppxCatalog) + @([pscustomobject]@{ name = "Critico"; package = "Teste.Critico"; safe = $false })
        Select-SafeAppx
        $script:SelectedAppxNames.Contains("Teste.Critico") | Should -BeFalse
        Initialize-TestCatalogs
    }

    It "Get-AppxCategory classifica <Package> como <Category>" -ForEach @(
        @{ Package = "Microsoft.XboxApp"; Category = "Jogos e Xbox" },
        @{ Package = "Microsoft.BingWeather"; Category = "Conteudo e IA" },
        @{ Package = "MicrosoftTeams"; Category = "Produtividade e conexao" },
        @{ Package = "Clipchamp.Clipchamp"; Category = "Midia e criacao" },
        @{ Package = "Microsoft.WindowsCalculator"; Category = "Sistema e utilitarios" }
    ) {
        Get-AppxCategory -Appx ([pscustomobject]@{ name = ""; package = $Package }) | Should -Be $Category
    }
}

Describe "Test-AssistenteConfig" {
    BeforeEach { Initialize-TestCatalogs }

    It "aceita os catalogos oficiais" {
        { Test-AssistenteConfig } | Should -Not -Throw
    }

    It "detecta id duplicado" {
        $script:Catalog = @($script:Catalog) + @($script:Catalog[0])
        { Test-AssistenteConfig } | Should -Throw "*duplicado*"
    }

    It "detecta app sem nome" {
        $script:Catalog = @($script:Catalog) + @([pscustomobject]@{ id = "Novo.App"; name = "" })
        { Test-AssistenteConfig } | Should -Throw "*sem nome*"
    }

    It "detecta preset apontando para app inexistente" {
        $script:Presets = [pscustomobject]@{ Quebrado = [pscustomobject]@{ description = "x"; apps = @("Nao.Existe") } }
        { Test-AssistenteConfig } | Should -Throw "*Nao.Existe*"
    }

    It "detecta tweak de registro seguro sem propriedade" {
        $script:Tweaks = [pscustomobject]@{ Teste = @([pscustomobject]@{ name = "Quebrado"; type = "registry"; safe = $true; path = "HKCU:\X"; property = "" }) }
        { Test-AssistenteConfig } | Should -Throw "*incompleto*"
    }
}

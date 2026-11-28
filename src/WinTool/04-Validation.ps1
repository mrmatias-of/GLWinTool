function Test-AssistenteConfig {
    $ids = @{}
    foreach ($app in $script:Catalog) {
        if ([string]::IsNullOrWhiteSpace($app.name)) {
            throw "Existe app sem nome no catalogo."
        }
        if ([string]::IsNullOrWhiteSpace($app.id)) {
            throw "App sem id no catalogo: $($app.name)"
        }
        if ($ids.ContainsKey($app.id)) {
            throw "ID duplicado no catalogo: $($app.id)"
        }
        $ids[$app.id] = $true

        foreach ($actionName in @("install", "upgrade", "uninstall")) {
            $arguments = Get-WingetPackageArguments -Action $actionName -PackageId $app.id
            if ($arguments.Count -eq 0) {
                throw "Argumentos winget vazios para $($app.name) em $actionName."
            }
            if ($actionName -eq "uninstall" -and $arguments -contains "--accept-package-agreements") {
                throw "Argumento invalido no uninstall para $($app.name): --accept-package-agreements"
            }
            if (($app.id -like "msstore:*") -and -not ($arguments -contains "msstore")) {
                throw "App Microsoft Store sem source msstore: $($app.name)"
            }
        }
    }

    foreach ($preset in $script:Presets.PSObject.Properties) {
        foreach ($appId in @($preset.Value.apps)) {
            if (-not $ids.ContainsKey($appId)) {
                throw "Preset $($preset.Name) referencia app inexistente: $appId"
            }
        }
    }

    foreach ($tweak in (Get-AllTweaks)) {
        if ([string]::IsNullOrWhiteSpace($tweak.name)) {
            throw "Existe tweak sem nome no catalogo."
        }
        if ([string]::IsNullOrWhiteSpace($tweak.type)) {
            throw "Tweak sem tipo: $($tweak.name)"
        }
        if ($tweak.safe -and $tweak.type -eq "registry") {
            if ([string]::IsNullOrWhiteSpace($tweak.path) -or [string]::IsNullOrWhiteSpace($tweak.property)) {
                throw "Tweak de registro incompleto: $($tweak.name)"
            }
        }
        if ($tweak.safe -and $tweak.type -eq "command") {
            if ([string]::IsNullOrWhiteSpace($tweak.command)) {
                throw "Tweak de comando sem executavel: $($tweak.name)"
            }
        }
    }
}

function Test-AssistenteSelfTest {
    Test-AssistenteConfig

    $sampleWinget = Get-WingetPackageArguments -Action "install" -PackageId "Notepad++.Notepad++"
    if ($sampleWinget -notcontains "install" -or $sampleWinget -notcontains "--silent") {
        throw "Autoteste falhou: argumentos de instalacao invalidos."
    }

    $sampleUninstall = Get-WingetPackageArguments -Action "uninstall" -PackageId "Notepad++.Notepad++"
    if ($sampleUninstall -contains "--accept-package-agreements") {
        throw "Autoteste falhou: uninstall contem argumento invalido."
    }

    $sampleStore = Get-WingetPackageArguments -Action "install" -PackageId "msstore:9NKSQGP7F2NH"
    if ($sampleStore -notcontains "msstore") {
        throw "Autoteste falhou: app Microsoft Store sem source msstore."
    }

    foreach ($presetName in @("Minimo", "Padrao", "Avancado")) {
        Select-TweakPreset -Preset $presetName
        if ($script:SelectedTweakNames.Count -eq 0) {
            throw "Autoteste falhou: preset $presetName nao selecionou ajustes."
        }
    }
    Clear-TweakSelection

    $emptyUndo = Get-AllTweaks | Where-Object { $_.name -eq "Ocultar inicio das Configuracoes" } | Select-Object -First 1
    if ($emptyUndo -and "$($emptyUndo.undoValue)" -ne "") {
        throw "Autoteste falhou: reversao por remocao de propriedade nao configurada."
    }

    Select-SafeAppx
    if ($script:SelectedAppxNames.Count -eq 0) {
        throw "Autoteste falhou: selecao segura de AppX vazia."
    }
    $script:SelectedAppxNames.Clear()

    $requiredButtons = @(
        "InstallTab", "TweaksTab", "ConfigTab", "UpdatesTab", "AppxTab", "Win11Tab",
        "ApplyPresetButton", "ApplyDnsButton", "RestorePointButton", "BackupsButton",
        "HealthButton", "ReloadButton", "ClearButton"
    )
    foreach ($buttonName in $requiredButtons) {
        if (-not $window.FindName($buttonName)) {
            throw "Autoteste falhou: botao ausente $buttonName."
        }
    }

    return "SelfTest OK: argumentos, presets, AppX, botoes e catalogos validados sem executar acoes destrutivas."
}


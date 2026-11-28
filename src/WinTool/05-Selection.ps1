function Invoke-SafeUiAction {
    param(
        [Parameter(Mandatory=$true)][Alias("Action")][scriptblock]$ActionBlock,
        [string]$Name = "acao"
    )

    if ($script:IsBusy) {
        Write-Log "Aguarde: outra acao ainda esta em execucao."
        return
    }

    try {
        $script:IsBusy = $true
        Write-Log "----- Inicio: $Name -----"
        if ($script:ProgressBar) {
            $script:ProgressBar.Visibility = "Visible"
            $script:ProgressBar.IsIndeterminate = $true
        }
        if ($script:StatusText) {
            $script:StatusText.Text = "Executando: $Name"
        }
        & $ActionBlock
        Write-Log "----- Fim: $Name -----"
    } catch {
        Write-Log "Erro ao executar ${Name}: $($_.Exception.Message)"
        if ($_.ScriptStackTrace) {
            Write-Log $_.ScriptStackTrace
        }
        Write-Log "----- Falha: $Name -----"
    } finally {
        if ($script:ProgressBar) {
            $script:ProgressBar.IsIndeterminate = $false
            $script:ProgressBar.Visibility = "Collapsed"
        }
        $script:IsBusy = $false
    }
}

function New-IconBadge {
    param(
        [string]$Text,
        [string]$Accent = "#2563EB",
        [int]$Size = 38
    )

    $badge = [System.Windows.Controls.Border]::new()
    $badge.Width = $Size
    $badge.Height = $Size
    $badge.CornerRadius = "10"
    $badge.Background = $Accent
    $badge.Margin = "0,0,10,0"

    $label = [System.Windows.Controls.TextBlock]::new()
    $label.Text = $Text
    $label.Foreground = "#FFFFFF"
    $label.FontWeight = "Bold"
    $label.FontSize = 12
    $label.HorizontalAlignment = "Center"
    $label.VerticalAlignment = "Center"
    $label.TextAlignment = "Center"
    $badge.Child = $label
    return $badge
}

function Get-AppIconPath {
    param([object]$App)
    $safeName = ($App.id -replace '[^a-zA-Z0-9.-]', '_') + ".png"
    return Join-Path $script:IconRoot $safeName
}

function New-AppIcon {
    param([object]$App)

    $path = Get-AppIconPath -App $App
    if (Test-Path -LiteralPath $path) {
        try {
            $bitmap = [System.Windows.Media.Imaging.BitmapImage]::new()
            $bitmap.BeginInit()
            $bitmap.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $bitmap.UriSource = [Uri]$path
            $bitmap.EndInit()
            $bitmap.Freeze()

            $border = [System.Windows.Controls.Border]::new()
            $border.Width = 40
            $border.Height = 40
            $border.CornerRadius = "7"
            $border.Margin = "0,0,10,0"
            $border.Background = "#E2E8F0"

            $image = [System.Windows.Controls.Image]::new()
            $image.Width = 40
            $image.Height = 40
            $image.Source = $bitmap
            $border.Child = $image
            return $border
        }
        catch {
            Write-Log "Icone invalido ignorado: $($App.name)"
        }
    }

    return New-IconBadge -Text $App.icon -Accent $App.accent
}

function Get-SelectedApps {
    $selected = New-Object System.Collections.Generic.List[object]
    foreach ($app in $script:Catalog) {
        if ($script:SelectedAppIds.Contains($app.id)) {
            [void]$selected.Add($app)
        }
    }
    return $selected
}

function Update-SelectedCount {
    if (-not $script:SelectedCountText) { return }
    if ($script:ActiveView -eq "Tweaks") {
        $script:SelectedCountText.Text = "Ajustes selecionados: $($script:SelectedTweakNames.Count)"
    } elseif ($script:ActiveView -eq "Appx") {
        $script:SelectedCountText.Text = "AppX selecionados: $($script:SelectedAppxNames.Count)"
    } else {
        $script:SelectedCountText.Text = "Apps selecionados: $($script:SelectedAppIds.Count)"
    }
}

function Set-AppSelection {
    param(
        [object]$App,
        [bool]$Selected
    )

    if (-not $App -or [string]::IsNullOrWhiteSpace($App.id)) { return }
    if ($Selected) {
        [void]$script:SelectedAppIds.Add($App.id)
    } else {
        [void]$script:SelectedAppIds.Remove($App.id)
    }
    Update-SelectedCount
}

function Clear-AppSelection {
    $script:SelectedAppIds.Clear()
    foreach ($child in $script:AppsPanel.Children) {
        $checkbox = $child.Tag
        if ($checkbox -and $checkbox -is [System.Windows.Controls.CheckBox]) {
            $checkbox.IsChecked = $false
        }
    }
    Update-SelectedCount
}

function Select-PresetApps {
    param([Parameter(Mandatory=$true)][string]$PresetName)

    $preset = $script:Presets.PSObject.Properties[$PresetName]
    if (-not $preset) {
        Write-Log "Preset nao encontrado: $PresetName"
        return
    }

    Clear-AppSelection
    foreach ($appId in @($preset.Value.apps)) {
        [void]$script:SelectedAppIds.Add($appId)
    }
    Refresh-AppGrid
    Write-Log "Preset aplicado: $PresetName ($($script:SelectedAppIds.Count) apps)."
}

function Select-InstalledApps {
    Invoke-SafeUiAction -Name "mostrar apps instalados" -Action {
        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $wingetCommand) {
            Write-Log "Instalador padrao do Windows nao foi encontrado neste sistema."
            return
        }

        Write-Log "Lendo aplicativos instalados..."
        $originalEncoding = [Console]::OutputEncoding
        try {
            [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
            $installedText = (& $wingetCommand.Source list --accept-source-agreements --disable-interactivity 2>&1) -join "`n"
        } finally {
            [Console]::OutputEncoding = $originalEncoding
        }

        Clear-AppSelection
        foreach ($app in $script:Catalog) {
            $packageId = ($app.id -replace "^msstore:", "")
            if ([string]::IsNullOrWhiteSpace($packageId)) { continue }
            $pattern = "(?im)[^\S\r\n]{2,}$([regex]::Escape($packageId))(?=[^\S\r\n]{2,}|$)"
            if ($installedText -match $pattern) {
                [void]$script:SelectedAppIds.Add($app.id)
            }
        }

        Refresh-AppGrid
        Write-Log "Apps instalados marcados: $($script:SelectedAppIds.Count)."
    }
}

function Set-TweakSelection {
    param(
        [object]$Tweak,
        [bool]$Selected
    )

    if (-not $Tweak -or [string]::IsNullOrWhiteSpace($Tweak.name)) { return }
    if ($Selected) {
        [void]$script:SelectedTweakNames.Add($Tweak.name)
    } else {
        [void]$script:SelectedTweakNames.Remove($Tweak.name)
    }
    Update-SelectedCount
}

function Clear-TweakSelection {
    $script:SelectedTweakNames.Clear()
    foreach ($checkbox in $script:TweakCheckboxes) {
        if ($checkbox) { $checkbox.IsChecked = $false }
    }
    Update-SelectedCount
}

function Refresh-TweakCheckboxStates {
    foreach ($checkbox in $script:TweakCheckboxes) {
        if (-not $checkbox) { continue }
        $tweak = $checkbox.Tag
        if ($tweak) {
            $checkbox.IsChecked = $script:SelectedTweakNames.Contains($tweak.name)
        }
    }
    Update-SelectedCount
}

function Select-SafeTweaks {
    Clear-TweakSelection
    foreach ($tweak in (Get-AllTweaks | Where-Object { $_.safe })) {
        [void]$script:SelectedTweakNames.Add($tweak.name)
    }
    Refresh-TweakCheckboxStates
    Write-Log "Ajustes seguros selecionados: $($script:SelectedTweakNames.Count)."
}

function Select-TweakPreset {
    param([ValidateSet("Minimo", "Padrao", "Avancado")][string]$Preset)

    $names = switch ($Preset) {
        "Minimo" {
            @(
                "Mostrar extensoes de arquivos",
                "Mostrar arquivos ocultos",
                "Abrir Explorer em Este Computador",
                "Desativar ID de publicidade",
                "Desativar teclas de aderencia",
                "Ocultar botao Visao de Tarefas"
            )
        }
        "Padrao" {
            @(
                "Mostrar extensoes de arquivos",
                "Mostrar arquivos ocultos",
                "Abrir Explorer em Este Computador",
                "Mostrar sempre barras de rolagem",
                "Desativar busca do Bing no iniciar",
                "Desativar recomendacoes do iniciar",
                "Desativar ID de publicidade",
                "Desativar historico de atividades",
                "Desativar consumidor Microsoft",
                "Ativar caminhos longos",
                "Desativar teclas de aderencia",
                "Ativar Num Lock na inicializacao",
                "Tema escuro para aplicativos",
                "Tema escuro do sistema",
                "Desativar transparencia",
                "Ocultar botao Visao de Tarefas",
                "Desativar Modo Jogo",
                "Desativar descoberta automatica do Explorer",
                "Desativar otimizacao de entrega"
            )
        }
        "Avancado" {
            @((Get-AllTweaks | Where-Object { $_.safe }) | Select-Object -ExpandProperty name)
        }
    }

    Clear-TweakSelection
    foreach ($name in $names) {
        $tweak = Get-AllTweaks | Where-Object { $_.safe -and $_.name -eq $name } | Select-Object -First 1
        if ($tweak) { [void]$script:SelectedTweakNames.Add($name) }
    }
    Refresh-TweakCheckboxStates
    Write-Log "Preset de ajustes aplicado: $Preset ($($script:SelectedTweakNames.Count) ajustes)."
}

function Get-AppxCategory {
    param([object]$Appx)
    $name = if ($Appx.name) { $Appx.name } else { $Appx.Name }
    $package = if ($Appx.package) { $Appx.package } else { $Appx.Package }
    $text = "$name $package".ToLowerInvariant()

    if ($text -match "xbox|gaming|solitaire") { return "Jogos e Xbox" }
    if ($text -match "bing|news|weather|start|copilot") { return "Conteudo e IA" }
    if ($text -match "teams|outlook|office|todo|sticky|phone|crossdevice") { return "Produtividade e conexao" }
    if ($text -match "clipchamp|zunemusic|photos|paint|camera|sound|screensketch") { return "Midia e criacao" }
    return "Sistema e utilitarios"
}

function Select-SafeAppx {
    $script:SelectedAppxNames.Clear()
    foreach ($appx in $script:AppxCatalog) {
        $package = if ($appx.package) { $appx.package } else { $appx.Package }
        $safe = if ($null -ne $appx.safe) { $appx.safe } else { $appx.Safe }
        if ($safe) { [void]$script:SelectedAppxNames.Add($package) }
    }
    Show-AppxView
    Write-Log "AppX seguros selecionados: $($script:SelectedAppxNames.Count)."
}

function Show-SelectedAppsPreview {
    $apps = Get-SelectedApps
    if ($apps.Count -eq 0) {
        Show-GLabInfo -Title "Apps marcados" -Message "Nenhum app marcado no momento."
        return
    }
    Show-GLabInfo -Title "Apps marcados" -Message (Get-AppListPreview -Apps $apps -Limit 40)
}

function Show-SelectedTweaksPreview {
    $selected = @((Get-AllTweaks) | Where-Object { $script:SelectedTweakNames.Contains($_.name) } | Sort-Object category, name)
    if ($selected.Count -eq 0) {
        Show-GLabInfo -Title "Ajustes marcados" -Message "Nenhum ajuste marcado no momento."
        return
    }
    $lines = @($selected | Select-Object -First 40 | ForEach-Object {
        $state = if ($_.safe) { "seguro" } else { "bloqueado" }
        "- $($_.name) ($state)"
    })
    if ($selected.Count -gt 40) { $lines += "... e mais $($selected.Count - 40) ajuste(s)." }
    Show-GLabInfo -Title "Ajustes marcados" -Message ($lines -join "`n")
}

function Show-SelectedAppxPreview {
    $selected = @($script:AppxCatalog | Where-Object {
        $package = if ($_.package) { $_.package } else { $_.Package }
        $script:SelectedAppxNames.Contains($package)
    } | Sort-Object name)
    if ($selected.Count -eq 0) {
        Show-GLabInfo -Title "AppX marcados" -Message "Nenhum AppX marcado no momento."
        return
    }
    $lines = @($selected | Select-Object -First 40 | ForEach-Object {
        $name = if ($_.name) { $_.name } else { $_.Name }
        $safe = if ($null -ne $_.safe) { $_.safe } else { $_.Safe }
        $state = if ($safe) { "seguro" } else { "bloqueado" }
        "- $name ($state)"
    })
    if ($selected.Count -gt 40) { $lines += "... e mais $($selected.Count - 40) item(ns)." }
    Show-GLabInfo -Title "AppX marcados" -Message ($lines -join "`n")
}


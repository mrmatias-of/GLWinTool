function Clear-MainPanel {
    $script:AppsPanel.Children.Clear()
}

function Write-Status {
    param([string]$Section, [string]$Detail)
    if ($script:StatusText) {
        $script:StatusText.Text = "$Section - $Detail"
    }
}

function Set-ActiveTab {
    param([string]$TabName)
    foreach ($name in @("InstallTab", "TweaksTab", "ConfigTab", "UpdatesTab", "AppxTab", "Win11Tab")) {
        $button = $window.FindName($name)
        if (-not $button) { continue }
        if ($name -eq $TabName) {
            $button.Background = "#0F172A"
            $button.Foreground = "#FFFFFF"
            $button.BorderBrush = "#22D3EE"
        } else {
            $button.Background = "#FFFFFF"
            $button.Foreground = "#0F172A"
            $button.BorderBrush = "#B8C4D6"
        }
    }
}

function Update-SidebarForView {
    if (-not $window) { return }
    Update-SelectedCount
}

function Refresh-AppGrid {
    $script:ActiveView = "Install"
    Set-ActiveTab -TabName "InstallTab"
    Update-SidebarForView
    $query = $script:SearchBox.Text.Trim().ToLowerInvariant()
    $category = $script:CategoryBox.SelectedItem.Tag

    Clear-MainPanel
    $apps = $script:Catalog | Where-Object {
        $category -eq "All" -or $_.category -eq $category
    } | Where-Object {
        if (-not $query) { return $true }
        $haystack = "$($_.name) $($_.id) $($_.category) $($_.description) $($_.tags -join ' ')".ToLowerInvariant()
        return $haystack.Contains($query)
    } | Sort-Object category, name

    $script:AppsPanel.Children.Add((New-ActionBar -Actions @(
        [pscustomobject]@{ Label = "Instalar"; Primary = $true; Action = { Invoke-WingetForSelection -Action "install" } },
        [pscustomobject]@{ Label = "Atualizar"; Primary = $false; Action = { Invoke-WingetForSelection -Action "upgrade" } },
        [pscustomobject]@{ Label = "Desinstalar"; Primary = $false; Action = { Invoke-WingetForSelection -Action "uninstall" } },
        [pscustomobject]@{ Label = "Marcar instalados"; Primary = $false; Action = { Select-InstalledApps } },
        [pscustomobject]@{ Label = "Ver marcados"; Primary = $false; Action = { Show-SelectedAppsPreview } },
        [pscustomobject]@{ Label = "Limpar selecao"; Primary = $false; Action = { Clear-AppSelection } }
    ))) | Out-Null

    $lastCategory = $null
    if (@($apps).Count -eq 0) {
        if ($category -eq "Windows novo") {
            $script:AppsPanel.Children.Add((New-SectionHeader -Title "Windows novo" -Subtitle "Apps para instalar apos formatacao.")) | Out-Null
            $script:AppsPanel.Children.Add((New-InfoCard -Title "Categoria vazia" -Body "Ainda nao ha apps nesta categoria. Ela ficou reservada para sua lista de pos-formatacao." -Icon "WN" -Accent "#2563EB")) | Out-Null
        } else {
            $script:AppsPanel.Children.Add((New-InfoCard -Title "Nada encontrado" -Body "Tente buscar por outro nome, categoria ou ID do aplicativo." -Icon "?" -Accent "#64748B")) | Out-Null
        }
    }
    foreach ($app in $apps) {
        if ($app.category -ne $lastCategory) {
            $script:AppsPanel.Children.Add((New-SectionHeader -Title $app.category -Subtitle "Marque os apps e escolha uma acao acima.")) | Out-Null
            $lastCategory = $app.category
        }
        $script:AppsPanel.Children.Add((New-AppCard -App $app)) | Out-Null
    }

    Update-SelectedCount
    Write-Status "Instalar" "$($apps.Count) apps visiveis"
}

function Show-TweaksView {
    $script:ActiveView = "Tweaks"
    Set-ActiveTab -TabName "TweaksTab"
    Update-SidebarForView
    Clear-MainPanel
    $script:TweakCheckboxes.Clear()

    $script:AppsPanel.Children.Add((New-ActionBar -Actions @(
        [pscustomobject]@{ Label = "Minimo"; Primary = $false; Action = { Select-TweakPreset -Preset "Minimo" } },
        [pscustomobject]@{ Label = "Padrao"; Primary = $false; Action = { Select-TweakPreset -Preset "Padrao" } },
        [pscustomobject]@{ Label = "Avancado"; Primary = $false; Action = { Select-TweakPreset -Preset "Avancado" } },
        [pscustomobject]@{ Label = "Verificar"; Primary = $false; Action = { Show-TweakStatusReport } },
        [pscustomobject]@{ Label = "Aplicar"; Primary = $true; Action = { Invoke-SafeTweaks } },
        [pscustomobject]@{ Label = "Desfazer"; Primary = $false; Action = { Invoke-UndoSelectedTweaks } },
        [pscustomobject]@{ Label = "Ver marcados"; Primary = $false; Action = { Show-SelectedTweaksPreview } },
        [pscustomobject]@{ Label = "Limpar selecao"; Primary = $false; Action = { Clear-TweakSelection } }
    ))) | Out-Null

    $grid = [System.Windows.Controls.Grid]::new()
    $grid.Width = 930
    $grid.Margin = "4"
    $left = [System.Windows.Controls.ColumnDefinition]::new()
    $left.Width = "*"
    $right = [System.Windows.Controls.ColumnDefinition]::new()
    $right.Width = "*"
    $grid.ColumnDefinitions.Add($left)
    $grid.ColumnDefinitions.Add($right)

    $leftPanel = [System.Windows.Controls.StackPanel]::new()
    $rightPanel = [System.Windows.Controls.StackPanel]::new()

    $leftBorder = [System.Windows.Controls.Border]::new()
    $leftBorder.Padding = "10"
    $leftBorder.Margin = "0,0,5,0"
    $leftBorder.Background = "#FFFFFF"
    $leftBorder.BorderBrush = "#CBD5E1"
    $leftBorder.BorderThickness = "1"
    $leftBorder.CornerRadius = "8"
    $leftBorder.Child = $leftPanel

    $rightBorder = [System.Windows.Controls.Border]::new()
    $rightBorder.Padding = "10"
    $rightBorder.Margin = "5,0,0,0"
    $rightBorder.Background = "#FFFFFF"
    $rightBorder.BorderBrush = "#CBD5E1"
    $rightBorder.BorderThickness = "1"
    $rightBorder.CornerRadius = "8"
    $rightBorder.Child = $rightPanel

    [System.Windows.Controls.Grid]::SetColumn($leftBorder, 0)
    [System.Windows.Controls.Grid]::SetColumn($rightBorder, 1)
    $grid.Children.Add($leftBorder) | Out-Null
    $grid.Children.Add($rightBorder) | Out-Null

    $titleLeft = [System.Windows.Controls.TextBlock]::new()
    $titleLeft.Text = "Ajustes essenciais e avancados"
    $titleLeft.FontFamily = "Consolas"
    $titleLeft.FontSize = 13
    $titleLeft.Foreground = "#0F172A"
    $titleLeft.Margin = "0,0,0,6"
    $leftPanel.Children.Add($titleLeft) | Out-Null

    $titleRight = [System.Windows.Controls.TextBlock]::new()
    $titleRight.Text = "Preferencias rapidas"
    $titleRight.FontFamily = "Consolas"
    $titleRight.FontSize = 13
    $titleRight.Foreground = "#0F172A"
    $titleRight.Margin = "0,0,0,8"
    $rightPanel.Children.Add($titleRight) | Out-Null

    foreach ($tweak in (Get-AllTweaks | Sort-Object category, name)) {
        $headerText = $null
        if ($script:lastTweakCategory -ne $tweak.category) {
            $headerText = $tweak.category
            $script:lastTweakCategory = $tweak.category
        }

        $targetPanel = if ($tweak.category -in @("Aparencia", "Barra de tarefas e menu iniciar")) { $rightPanel } else { $leftPanel }
        if ($headerText) {
            $header = [System.Windows.Controls.TextBlock]::new()
            $header.Text = $headerText
            $header.FontFamily = "Consolas"
            $header.FontSize = 12
            $header.Margin = "0,8,0,3"
            $header.Foreground = "#334155"
            $targetPanel.Children.Add($header) | Out-Null
        }
        $targetPanel.Children.Add((New-TweakCard -Tweak $tweak)) | Out-Null
    }
    $script:lastTweakCategory = $null
    $script:AppsPanel.Children.Add($grid) | Out-Null
    $safeCount = @((Get-AllTweaks) | Where-Object { $_.safe }).Count
    Update-SelectedCount
    Write-Status "Ajustes" "$safeCount ajustes seguros disponiveis"
}

function Show-ConfigView {
    $script:ActiveView = "Config"
    Set-ActiveTab -TabName "ConfigTab"
    Update-SidebarForView
    Clear-MainPanel
    $adminStatus = if (Test-IsAdmin) { "Executando elevado." } else { "Nao elevado; algumas acoes podem pedir permissao." }
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    $wingetStatus = if ($winget) { "Disponivel: $($winget.Source)" } else { "Nao encontrado no PATH desta sessao." }
    $presetCount = @($script:Presets.PSObject.Properties).Count
    $tweakCount = @((Get-AllTweaks)).Count
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
    $osText = if ($os) { "$($os.Caption) build $($os.BuildNumber)" } else { "Nao foi possivel ler a versao do Windows." }
    $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction SilentlyContinue
    $diskText = if ($disk -and $disk.Size) { "Livre em C: {0:N1} GB de {1:N1} GB" -f ($disk.FreeSpace / 1GB), ($disk.Size / 1GB) } else { "Disco principal nao identificado." }

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "O que voce quer resolver?" -Subtitle "Atalhos pensados para pessoas: escolha o sintoma e o Assistente executa o fluxo seguro correspondente.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Meu PC esta lento" -Body "Limpa temporarios, reinicia a interface e prepara uma base segura para manutencao." -ButtonText "Melhorar agora" -Icon "PC" -Accent "#16A34A" -ClickAction { Invoke-SlowPcRescue })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Apps nao instalam" -Body "Repara a lista do instalador, atualiza fontes e mostra atualizacoes disponiveis." -ButtonText "Corrigir apps" -Icon "AP" -Accent "#2563EB" -ClickAction { Invoke-AppInstallRescue })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Internet com problema" -Body "Limpa DNS, renova IP e redefine componentes basicos de rede." -ButtonText "Corrigir internet" -Icon "NET" -Accent "#0284C7" -ClickAction { Invoke-NetworkRepair })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Windows Update travou" -Body "Refaz caches de atualizacao com backup e reinicia servicos essenciais." -ButtonText "Reparar updates" -Icon "WU" -Accent "#7C3AED" -ClickAction { Invoke-WindowsUpdateRepair })) | Out-Null

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Antes de mexer" -Subtitle "Use estas acoes para criar uma trilha de recuperacao antes de ajustes maiores.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Criar ponto de restauracao" -Body "Recomendado antes de ajustes maiores no Windows." -ButtonText "Criar agora" -Icon "PR" -Accent "#16A34A" -ClickAction { New-GLabRestorePoint })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Abrir backups" -Body "Mostra os backups e inventarios salvos pelo Assistente." -ButtonText "Abrir pasta" -Icon "BK" -Accent "#2563EB" -ClickAction { Open-BackupFolder })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Pasta do assistente" -Body "Abre a copia local em execucao para conferencia tecnica." -ButtonText "Abrir pasta" -Icon "PA" -Accent "#64748B" -ClickAction { Open-AppFolder })) | Out-Null

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Corrigir problemas" -Subtitle "Rotinas de manutencao para quando o Windows esta lento, instavel ou com falhas.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Limpar arquivos temporarios" -Body "Remove sobras em pastas temporarias do usuario e do sistema." -ButtonText "Limpar" -Icon "LT" -Accent "#F59E0B" -ClickAction { Invoke-TempCleanup })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Reparar imagem do Windows" -Body "Executa DISM e SFC. Pode demorar alguns minutos." -ButtonText "Reparar" -Icon "SF" -Accent "#7C3AED" -ClickAction { Invoke-SystemRepair })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Reiniciar Explorer" -Body "Aplica ajustes visuais sem reiniciar o computador." -ButtonText "Reiniciar" -Icon "EX" -Accent "#0EA5E9" -ClickAction { Restart-ExplorerShell })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Relatorio de saude" -Body "Mostra versao do Windows, memoria, discos, servicos e instalador." -ButtonText "Gerar relatorio" -Icon "RS" -Accent "#0F766E" -ClickAction { Show-SystemHealthReport })) | Out-Null

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Internet e horario" -Subtitle "Acoes comuns para problemas de rede, DNS e relogio fora de sincronia.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Reparar rede" -Body "Limpa DNS, renova IP e redefine Winsock/IP com backup previo." -ButtonText "Reparar rede" -Icon "RD" -Accent "#0284C7" -ClickAction { Invoke-NetworkRepair })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Corrigir horario" -Body "Ativa o servico de tempo do Windows e solicita sincronizacao NTP." -ButtonText "Sincronizar" -Icon "HR" -Accent "#4F46E5" -ClickAction { Invoke-TimeRepair })) | Out-Null

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Windows Update" -Subtitle "Controle o comportamento das atualizacoes ou repare componentes quando o Windows Update travar.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Padrao do Windows" -Body "Remove politicas locais criadas pelo assistente." -ButtonText "Restaurar padrao" -Icon "UP" -Accent "#2563EB" -ClickAction { Set-WindowsUpdateMode -Mode "Padrao" })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Baixar e avisar" -Body "Baixa atualizacoes e avisa antes da instalacao." -ButtonText "Aplicar modo aviso" -Icon "AV" -Accent "#0891B2" -ClickAction { Set-WindowsUpdateMode -Mode "Seguranca" })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Desativar automaticas" -Body "Opcao avancada. Exige confirmacao antes de aplicar." -ButtonText "Desativar" -Icon "!" -Accent "#DC2626" -ClickAction { Set-WindowsUpdateMode -Mode "Desativar" })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Reparar Windows Update" -Body "Refaz caches de atualizacao com backup e reinicia servicos essenciais." -ButtonText "Reparar update" -Icon "WU" -Accent "#7C3AED" -ClickAction { Invoke-WindowsUpdateRepair })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Abrir configuracoes" -Body "Abre a tela oficial do Windows Update." -ButtonText "Abrir Windows" -Icon "WU" -Accent "#0EA5E9" -ClickAction { Open-WindowsUpdateSettings })) | Out-Null

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Diagnostico do ambiente" -Subtitle "Leitura local do estado usado pelo GL WinTool.")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Windows" -Body $osText -Icon "OS" -Accent "#0EA5E9")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Armazenamento" -Body $diskText -Icon "HD" -Accent "#16A34A")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Catalogo JSON" -Body $script:ConfigPath -Icon "JS" -Accent "#2563EB")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Administrador" -Body $adminStatus -Icon "AD" -Accent "#64748B")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Instalador do Windows" -Body $wingetStatus -Icon "IN" -Accent "#7C3AED")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Predefinicoes" -Body "$presetCount predefinicoes carregadas de $script:PresetsPath" -Icon "PR" -Accent "#0EA5E9")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Ajustes" -Body "$tweakCount ajustes carregados de $script:TweaksPath" -Icon "AJ" -Accent "#16A34A")) | Out-Null
    Write-Status "Configurar" "Ambiente e configuracoes inspecionados"
}

function Show-UpdatesView {
    $script:ActiveView = "Updates"
    Set-ActiveTab -TabName "UpdatesTab"
    Update-SidebarForView
    Clear-MainPanel
    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Atualizar o GL WinTool" -Subtitle "Confira se existe uma versao nova publicada no GitHub antes de atualizar aplicativos do Windows.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Checar versao do Assistente" -Body "Compara a versao instalada com o manifesto online do projeto." -ButtonText "Checar agora" -Icon "GL" -Accent "#0F172A" -ClickAction { Invoke-CheckAssistenteUpdate })) | Out-Null

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Atualizar aplicativos" -Subtitle "Verifique, atualize selecionados ou rode uma atualizacao geral com confirmacao.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Verificar atualizacoes" -Body "Lista no log quais aplicativos possuem atualizacao disponivel." -ButtonText "Verificar" -Icon "VR" -Accent "#2563EB" -ClickAction { Invoke-CheckAppUpdates })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Atualizar selecionados" -Body "Atualiza apenas os aplicativos marcados na aba Instalar." -ButtonText "Atualizar marcados" -Icon "AT" -Accent "#16A34A" -ClickAction { Invoke-WingetForSelection -Action "upgrade" })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Atualizar todos" -Body "Atualiza todos os aplicativos detectados. Pede confirmacao antes de iniciar." -ButtonText "Atualizar tudo" -Icon "TD" -Accent "#DC2626" -ClickAction { Invoke-UpgradeAll })) | Out-Null

    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Manutencao do instalador" -Subtitle "Use quando a lista de apps falhar, ficar lenta ou nao encontrar pacotes conhecidos.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Atualizar lista de apps" -Body "Sincroniza as fontes do instalador padrao do Windows." -ButtonText "Atualizar lista" -Icon "LI" -Accent "#0EA5E9" -ClickAction {
        Invoke-SafeUiAction -Name "Atualizar lista de apps" -Action {
            $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
            if (-not $wingetCommand) {
                Write-Log "Instalador padrao do Windows nao foi encontrado neste sistema."
                return
            }
            Update-WingetSources -WingetPath $wingetCommand.Source
        }
    })) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionCard -Title "Reparar fontes" -Body "Restaura e sincroniza as fontes usadas para encontrar aplicativos." -ButtonText "Reparar fontes" -Icon "RF" -Accent "#7C3AED" -ClickAction { Invoke-RepairPackageManager })) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Registro" -Body "Todos os resultados aparecem no console inferior do GL WinTool." -Icon "LOG" -Accent "#111827")) | Out-Null
    Write-Status "Atualizar" "Verificacao e manutencao disponiveis"
}

function Show-AppxView {
    $script:ActiveView = "Appx"
    Set-ActiveTab -TabName "AppxTab"
    Update-SidebarForView
    Clear-MainPanel
    $panel = [System.Windows.Controls.StackPanel]::new()
    $panel.Width = 930
    $panel.Margin = "6"
    $query = $script:SearchBox.Text.Trim().ToLowerInvariant()
    $script:AppsPanel.Children.Add((New-ActionBar -Actions @(
        [pscustomobject]@{ Label = "Marcar seguros"; Primary = $false; Action = { Select-SafeAppx } },
        [pscustomobject]@{ Label = "Remover"; Primary = $true; Action = { Invoke-AppxRemoval } },
        [pscustomobject]@{ Label = "Reinstalar"; Primary = $false; Action = { Invoke-AppxInstall } },
        [pscustomobject]@{ Label = "Ver marcados"; Primary = $false; Action = { Show-SelectedAppxPreview } },
        [pscustomobject]@{ Label = "Limpar selecao"; Primary = $false; Action = { $script:SelectedAppxNames.Clear(); Show-AppxView } }
    ))) | Out-Null
    $panel.Children.Add((New-SectionHeader -Title "Aplicativos do Windows" -Subtitle "Marque o que deseja remover ou reinstalar. O Assistente pede confirmacao antes de executar.")) | Out-Null

    $items = @($script:AppxCatalog | Where-Object {
        if (-not $query) { return $true }
        $name = if ($_.name) { $_.name } else { $_.Name }
        $package = if ($_.package) { $_.package } else { $_.Package }
        $description = if ($_.description) { $_.description } else { $_.Description }
        return ("$name $package $description".ToLowerInvariant()).Contains($query)
    })

    foreach ($group in ($items | Group-Object { Get-AppxCategory -Appx $_ } | Sort-Object Name)) {
        if ($group.Count -eq 0) { continue }
        $panel.Children.Add((New-SectionHeader -Title $group.Name -Subtitle "$($group.Count) itens nesta categoria.")) | Out-Null
        foreach ($appx in ($group.Group | Sort-Object name)) {
            $panel.Children.Add((New-AppxRow -Appx $appx)) | Out-Null
        }
    }
    if ($items.Count -eq 0) {
        $panel.Children.Add((New-InfoCard -Title "Nada encontrado" -Body "Tente buscar por outro nome ou pacote do Windows." -Icon "?" -Accent "#64748B")) | Out-Null
    }
    $script:AppsPanel.Children.Add($panel) | Out-Null
    Update-SelectedCount
    $safeCount = @($script:AppxCatalog | Where-Object { if ($null -ne $_.safe) { $_.safe } else { $_.Safe } }).Count
    Write-Status "AppX" "$safeCount remocoes seguras disponiveis"
}

function Show-Win11View {
    $script:ActiveView = "Win11"
    Set-ActiveTab -TabName "Win11Tab"
    Update-SidebarForView
    Clear-MainPanel
    $script:AppsPanel.Children.Add((New-SectionHeader -Title "Preparar Windows 11" -Subtitle "Comece pelas fontes oficiais. A criacao de pendrive sera adicionada com selecao segura de disco.")) | Out-Null
    $script:AppsPanel.Children.Add((New-ActionBar -Actions @(
        [pscustomobject]@{ Label = "Download oficial"; Primary = $true; Action = { Open-Windows11Creator } },
        [pscustomobject]@{ Label = "Gerar AutoUnattend"; Primary = $false; Action = { New-AutoUnattendFile } },
        [pscustomobject]@{ Label = "Gerenciamento de disco"; Primary = $false; Action = { Open-DiskManagement } },
        [pscustomobject]@{ Label = "Pasta Downloads"; Primary = $false; Action = { Open-DownloadsFolder } }
    ))) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "ISO oficial" -Body "Baixe a imagem ou a ferramenta da Microsoft antes de preparar a midia." -Icon "ISO" -Accent "#2563EB")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Pendrive" -Body "Use um dispositivo dedicado. A gravacao apaga dados e tera confirmacao propria." -Icon "USB" -Accent "#F59E0B")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "Drivers" -Body "Separe drivers de rede, chipset e armazenamento antes da instalacao." -Icon "DR" -Accent "#0F766E")) | Out-Null
    $script:AppsPanel.Children.Add((New-InfoCard -Title "AutoUnattend" -Body "Gera um modelo inicial em pt-BR para instalacoes assistidas, sem chave e sem formatacao automatica." -Icon "AU" -Accent "#7C3AED")) | Out-Null
    Write-Status "Windows 11" "Preparacao inicial disponivel"
}


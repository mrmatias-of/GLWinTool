function Invoke-RepairPackageManager {
    Invoke-SafeUiAction -Name "Reparar instalador" -Action {
        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $wingetCommand) {
            Write-Log "Instalador padrao do Windows nao foi encontrado nesta sessao."
            Write-Log "Abra a Microsoft Store e atualize o 'Instalador de Aplicativo'."
            return
        }
        Write-Log "Reparando fontes do instalador padrao do Windows..."
        Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments @("source", "reset", "--force", "--disable-interactivity") | Out-Null
        Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments @("source", "update", "--disable-interactivity") | Out-Null
        Write-Log "Reparo das fontes concluido."
    }
}

function Invoke-AppInstallRescue {
    Invoke-SafeUiAction -Name "Corrigir instalacao de apps" -Action {
        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $wingetCommand) {
            Write-Log "Instalador de apps nao encontrado nesta sessao."
            Write-Log "Abra a Microsoft Store e atualize o 'Instalador de Aplicativo'."
            return
        }

        if (-not (Confirm-GLabAction -Title "Corrigir instalacao de apps" -Message "Reparar a lista do instalador e verificar atualizacoes disponiveis?`n`nUse quando apps nao aparecem, falham ao baixar ou o Assistente nao encontra pacotes conhecidos.")) {
            Write-Log "Correcao do instalador cancelada pelo usuario."
            return
        }

        Write-Log "Corrigindo instalador de apps..."
        Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments @("source", "reset", "--force", "--disable-interactivity") | Out-Null
        Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments @("source", "update", "--disable-interactivity") | Out-Null
        Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments @("upgrade", "--accept-source-agreements", "--disable-interactivity") | Out-Null
        Write-Log "Instalador de apps corrigido e lista de atualizacoes verificada."
    }
}

function Invoke-SlowPcRescue {
    Invoke-SafeUiAction -Name "Melhorar PC lento" -Action {
        if (-not (Confirm-GLabAction -Title "Melhorar PC lento" -Message "Executar uma manutencao segura para PC lento?`n`nO Assistente vai criar um ponto de restauracao quando possivel, limpar temporarios, reiniciar o Explorer e gerar um relatorio rapido no log.")) {
            Write-Log "Manutencao para PC lento cancelada pelo usuario."
            return
        }

        if (Test-IsAdmin) {
            New-SafeRestorePoint -Description "GL WinTool - manutencao"
        } else {
            Write-Log "Ponto de restauracao ignorado: execute como administrador para habilitar."
        }

        $targets = @($env:TEMP, (Join-Path $env:SystemRoot "Temp"))
        foreach ($target in $targets) {
            if (-not (Test-Path -LiteralPath $target)) { continue }
            Write-Log "Limpando temporarios em $target"
            Get-ChildItem -LiteralPath $target -Force -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
                } catch {
                    Write-Log "Ignorado: $($_.FullName)"
                }
            }
        }

        Write-Log "Reiniciando Explorer para renovar a interface."
        Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Process explorer.exe
        Write-Log "Manutencao para PC lento finalizada. Veja o relatorio de saude para proximos passos."
    }
}

function Invoke-SafeTweaks {
    Invoke-SafeUiAction -Name "tweaks seguros" -Action {
        $selectedTweaks = @((Get-AllTweaks) | Where-Object { $_.safe -and $script:SelectedTweakNames.Contains($_.name) })
        if ($selectedTweaks.Count -eq 0) {
            Write-Log "Nenhum ajuste marcado. Escolha Minimo, Padrao, Avancado ou marque ajustes manualmente."
            return
        }

        Write-Log "Aplicando $($selectedTweaks.Count) ajustes selecionados."
        $backupDir = New-BackupSession -Reason "ajustes"
        New-SafeRestorePoint -Description "GL WinTool - ajustes"
        foreach ($tweak in $selectedTweaks) {
            Invoke-TweakItem -Tweak $tweak -BackupDir $backupDir
        }
        Write-Log "Ajustes selecionados finalizados."
        Restart-ExplorerShell
    }
}

function Invoke-UndoSelectedTweaks {
    Invoke-SafeUiAction -Name "Desfazer ajustes" -Action {
        $selectedTweaks = @((Get-AllTweaks) | Where-Object { $_.safe -and $script:SelectedTweakNames.Contains($_.name) })
        if ($selectedTweaks.Count -eq 0) {
            Write-Log "Nenhum ajuste selecionado para desfazer."
            return
        }
        $reversible = @($selectedTweaks | Where-Object { $_.type -eq "registry" -and $null -ne $_.undoValue })
        if ($reversible.Count -eq 0) {
            Write-Log "Nenhum dos ajustes marcados possui reversao automatica."
            return
        }
        $names = ($reversible | ForEach-Object { "- " + $_.name }) -join "`n"
        if (-not (Confirm-GLabAction -Title "Desfazer ajustes" -Message "Desfazer $($reversible.Count) ajustes selecionados?`n`n$names`n`nUm backup sera salvo antes da reversao.")) {
            Write-Log "Reversao de ajustes cancelada."
            return
        }
        $backupDir = New-BackupSession -Reason "desfazer-ajustes"
        foreach ($tweak in $reversible) {
            Undo-TweakItem -Tweak $tweak -BackupDir $backupDir
        }
        Write-Log "Reversao finalizada."
        Restart-ExplorerShell
    }
}

function Test-TweakState {
    param([Parameter(Mandatory=$true)][psobject]$Tweak)
    if ($Tweak.type -ne "registry") { return "Nao verificavel automaticamente" }
    try {
        if (-not (Test-Path -LiteralPath $Tweak.path)) { return "Nao aplicado" }
        $current = (Get-ItemProperty -LiteralPath $Tweak.path -Name $Tweak.property -ErrorAction Stop).$($Tweak.property)
        if ("$current" -eq "$($Tweak.value)") { return "Aplicado" }
        return "Diferente do esperado"
    } catch {
        return "Nao aplicado"
    }
}

function Show-TweakStatusReport {
    Invoke-SafeUiAction -Name "Verificar ajustes" -Action {
        $safeTweaks = @((Get-AllTweaks) | Where-Object { $_.safe })
        Write-Log "Verificando estado de $($safeTweaks.Count) ajustes seguros..."
        foreach ($tweak in $safeTweaks) {
            Write-Log "$($tweak.name): $(Test-TweakState -Tweak $tweak)"
        }
        Write-Log "Verificacao de ajustes finalizada."
    }
}

function Set-GLabDns {
    param([Parameter(Mandatory=$true)][psobject]$Preset)
    Invoke-SafeUiAction -Name "Configurar DNS" -Action {
        $adapters = @(Get-NetAdapter | Where-Object { $_.Status -eq "Up" })
        if ($adapters.Count -eq 0) { Write-Log "Nenhum adaptador de rede ativo encontrado."; return }
        $backupDir = New-BackupSession -Reason "dns"
        Get-DnsClientServerAddress |
            Select-Object InterfaceAlias, InterfaceIndex, AddressFamily, ServerAddresses |
            ConvertTo-Json -Depth 5 |
            Set-Content -LiteralPath (Join-Path $backupDir "dns-atual.json") -Encoding UTF8
        Write-Log "Configuracao DNS atual salva antes da alteracao."
        foreach ($adapter in $adapters) {
            if ([string]::IsNullOrWhiteSpace($Preset.Primary)) {
                Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ResetServerAddresses
                Write-Log "DNS automatico restaurado em $($adapter.Name)."
            } else {
                Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ServerAddresses @($Preset.Primary, $Preset.Secondary)
                Write-Log "DNS $($Preset.Name) aplicado em $($adapter.Name): $($Preset.Primary), $($Preset.Secondary)."
            }
        }
    }
}

function Invoke-SystemRepair {
    Invoke-SafeUiAction -Name "Reparo do sistema" -Action {
        Write-Log "Iniciando DISM /RestoreHealth."
        Invoke-LoggedProcess -FilePath "dism.exe" -Arguments @("/Online", "/Cleanup-Image", "/RestoreHealth") | Out-Null
        Write-Log "Iniciando SFC /scannow."
        Invoke-LoggedProcess -FilePath "sfc.exe" -Arguments @("/scannow") | Out-Null
    }
}

function Show-SystemHealthReport {
    Invoke-SafeUiAction -Name "Relatorio de saude" -Action {
        Write-Log "Gerando relatorio rapido de saude do sistema..."
        $backupDir = New-BackupSession -Reason "relatorio-saude"
        $reportPath = Join-Path $backupDir "relatorio-saude.txt"
        $report = [System.Collections.Generic.List[string]]::new()
        $report.Add("GL WinTool - Relatorio de saude")
        $report.Add("Gerado em: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
        $report.Add("")

        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($os) {
            $report.Add("Windows: $($os.Caption) build $($os.BuildNumber)")
            $report.Add("Ultima inicializacao: $($os.LastBootUpTime)")
            $report.Add(("Memoria livre: {0:N1} GB" -f ($os.FreePhysicalMemory / 1MB)))
        }

        $report.Add("")
        $report.Add("Discos:")
        Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue | ForEach-Object {
            $free = if ($_.Size) { ($_.FreeSpace / $_.Size) * 100 } else { 0 }
            $report.Add(("- {0}: {1:N1} GB livres de {2:N1} GB ({3:N0}%)" -f $_.DeviceID, ($_.FreeSpace / 1GB), ($_.Size / 1GB), $free))
        }

        $report.Add("")
        $report.Add("Servicos:")
        $services = "wuauserv", "bits", "cryptsvc"
        foreach ($serviceName in $services) {
            $service = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
            if ($service) {
                $report.Add("- ${serviceName}: $($service.Status)")
            }
        }

        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if ($wingetCommand) {
            $report.Add("")
            $report.Add("Instalador de apps: disponivel em $($wingetCommand.Source)")
        } else {
            $report.Add("")
            $report.Add("Instalador de apps: nao encontrado")
        }
        $report | Set-Content -LiteralPath $reportPath -Encoding UTF8
        foreach ($line in $report) {
            if (-not [string]::IsNullOrWhiteSpace($line)) { Write-Log $line }
        }
        Start-Process explorer.exe $backupDir
        Write-Log "Relatorio rapido finalizado."
    }
}

function Invoke-NetworkRepair {
    Invoke-SafeUiAction -Name "Reparar rede" -Action {
        if (-not (Confirm-GLabAction -Title "Confirmar reparo de rede" -Message "Executar reparo basico de rede?`n`nSerao aplicados flushdns, renovacao de IP e reset de Winsock/IP. Pode ser necessario reiniciar o computador depois.")) {
            Write-Log "Reparo de rede cancelado pelo usuario."
            return
        }
        $backupDir = New-BackupSession -Reason "rede"
        Get-NetIPConfiguration |
            ConvertTo-Json -Depth 6 |
            Set-Content -LiteralPath (Join-Path $backupDir "rede-atual.json") -Encoding UTF8
        Write-Log "Configuracao de rede atual salva."
        Invoke-LoggedProcess -FilePath "ipconfig.exe" -Arguments @("/flushdns") | Out-Null
        Invoke-LoggedProcess -FilePath "ipconfig.exe" -Arguments @("/release") | Out-Null
        Invoke-LoggedProcess -FilePath "ipconfig.exe" -Arguments @("/renew") | Out-Null
        Invoke-LoggedProcess -FilePath "netsh.exe" -Arguments @("winsock", "reset") | Out-Null
        Invoke-LoggedProcess -FilePath "netsh.exe" -Arguments @("int", "ip", "reset") | Out-Null
        Write-Log "Reparo de rede finalizado. Reinicie o computador se a conexao continuar instavel."
    }
}

function Invoke-TimeRepair {
    Invoke-SafeUiAction -Name "Corrigir horario" -Action {
        if (-not (Confirm-GLabAction -Title "Confirmar correcao de horario" -Message "Sincronizar horario do Windows e ajustar o servico de tempo para automatico?")) {
            Write-Log "Correcao de horario cancelada pelo usuario."
            return
        }
        $backupDir = New-BackupSession -Reason "horario"
        Get-Service -Name "w32time" -ErrorAction SilentlyContinue |
            Select-Object Name, Status, StartType |
            ConvertTo-Json -Depth 3 |
            Set-Content -LiteralPath (Join-Path $backupDir "servico-horario.json") -Encoding UTF8
        Set-Service -Name "w32time" -StartupType Automatic -ErrorAction SilentlyContinue
        Start-Service -Name "w32time" -ErrorAction SilentlyContinue
        Invoke-LoggedProcess -FilePath "w32tm.exe" -Arguments @("/resync", "/force") | Out-Null
        Write-Log "Sincronizacao de horario solicitada."
    }
}

function New-GLabRestorePoint {
    Invoke-SafeUiAction -Name "Criar ponto de restauracao" -Action {
        if (-not (Test-IsAdmin)) {
            Write-Log "Criar ponto de restauracao exige execucao como administrador."
            return
        }
        Write-Log "Criando ponto de restauracao do sistema..."
        New-SafeRestorePoint -Description "GL WinTool"
    }
}

function Invoke-TempCleanup {
    Invoke-SafeUiAction -Name "Limpar temporarios" -Action {
        $targets = @($env:TEMP, (Join-Path $env:SystemRoot "Temp"))
        foreach ($target in $targets) {
            if (-not (Test-Path -LiteralPath $target)) { continue }
            Write-Log "Limpando temporarios em $target"
            Get-ChildItem -LiteralPath $target -Force -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
                } catch {
                    Write-Log "Ignorado: $($_.FullName)"
                }
            }
        }
        Write-Log "Limpeza de temporarios finalizada."
    }
}

function Restart-ExplorerShell {
    Invoke-SafeUiAction -Name "Reiniciar Explorer" -Action {
        Write-Log "Reiniciando Explorer para aplicar ajustes visuais."
        Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Process explorer.exe
        Write-Log "Explorer reiniciado."
    }
}

function Set-WindowsUpdateMode {
    param([ValidateSet("Padrao", "Seguranca", "Desativar")][string]$Mode)
    Invoke-SafeUiAction -Name "Configurar Windows Update" -Action {
        if ($Mode -ne "Padrao") {
            if (-not (Confirm-GLabAction -Title "Confirmar Windows Update" -Message "Aplicar modo '$Mode' ao Windows Update? Essa acao altera politica local do sistema.")) {
                Write-Log "Alteracao do Windows Update cancelada pelo usuario."
                return
            }
        }
        $path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU"
        $backupDir = New-BackupSession -Reason "windows-update"
        Export-RegistryBackup -RegistryPath $path -BackupDir $backupDir
        if (-not (Test-Path -LiteralPath $path)) { New-Item -Path $path -Force | Out-Null }
        switch ($Mode) {
            "Padrao" {
                Remove-ItemProperty -Path $path -Name "NoAutoUpdate" -ErrorAction SilentlyContinue
                Remove-ItemProperty -Path $path -Name "AUOptions" -ErrorAction SilentlyContinue
                Write-Log "Windows Update restaurado para o comportamento padrao."
            }
            "Seguranca" {
                New-ItemProperty -Path $path -Name "AUOptions" -Value 3 -PropertyType DWord -Force | Out-Null
                Write-Log "Windows Update configurado para baixar e avisar antes de instalar."
            }
            "Desativar" {
                New-ItemProperty -Path $path -Name "NoAutoUpdate" -Value 1 -PropertyType DWord -Force | Out-Null
                Write-Log "Atualizacoes automaticas desativadas por politica local."
            }
        }
    }
}

function Rename-WindowsUpdateCache {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Log "Cache nao encontrado: $Path"
        return
    }

    $parent = Split-Path -Parent $Path
    $leaf = Split-Path -Leaf $Path
    $backupName = "{0}.glab-bak-{1}" -f $leaf, (Get-Date -Format "yyyyMMdd-HHmmss")
    $target = Join-Path $parent $backupName
    try {
        Rename-Item -LiteralPath $Path -NewName $backupName -ErrorAction Stop
        Write-Log "Cache preservado como backup: $target"
    } catch {
        Write-Log "Nao foi possivel renomear ${Path}: $($_.Exception.Message)"
    }
}

function Invoke-WindowsUpdateRepair {
    Invoke-SafeUiAction -Name "Reparar Windows Update" -Action {
        if (-not (Test-IsAdmin)) {
            Write-Log "Reparar Windows Update exige execucao como administrador."
            return
        }
        if (-not (Confirm-GLabAction -Title "Confirmar reparo do Windows Update" -Message "Reparar componentes do Windows Update agora?`n`nO Assistente vai salvar informacoes atuais, parar servicos, renomear caches antigos e reiniciar os servicos. Pode ser necessario reiniciar o computador depois.")) {
            Write-Log "Reparo do Windows Update cancelado pelo usuario."
            return
        }

        $backupDir = New-BackupSession -Reason "windows-update-reparo"
        Export-RegistryBackup -RegistryPath "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -BackupDir $backupDir
        Get-Service -Name "wuauserv","bits","cryptsvc","appidsvc" -ErrorAction SilentlyContinue |
            Select-Object Name, Status, StartType |
            ConvertTo-Json -Depth 3 |
            Set-Content -LiteralPath (Join-Path $backupDir "servicos-windows-update.json") -Encoding UTF8

        Write-Log "Parando servicos de atualizacao..."
        foreach ($serviceName in @("wuauserv", "bits", "cryptsvc", "appidsvc")) {
            try {
                Stop-Service -Name $serviceName -Force -ErrorAction Stop
                Write-Log "Servico parado: $serviceName"
            } catch {
                Write-Log "Servico nao parado ou indisponivel: $serviceName"
            }
        }

        Rename-WindowsUpdateCache -Path (Join-Path $env:SystemRoot "SoftwareDistribution")
        Rename-WindowsUpdateCache -Path (Join-Path $env:SystemRoot "System32\catroot2")

        Write-Log "Reiniciando servicos de atualizacao..."
        foreach ($serviceName in @("appidsvc", "cryptsvc", "bits", "wuauserv")) {
            try {
                Start-Service -Name $serviceName -ErrorAction Stop
                Write-Log "Servico iniciado: $serviceName"
            } catch {
                Write-Log "Servico nao iniciado automaticamente: $serviceName"
            }
        }

        if (Get-Command "UsoClient.exe" -ErrorAction SilentlyContinue) {
            Invoke-LoggedProcess -FilePath "UsoClient.exe" -Arguments @("StartScan") | Out-Null
        } elseif (Get-Command "wuauclt.exe" -ErrorAction SilentlyContinue) {
            Invoke-LoggedProcess -FilePath "wuauclt.exe" -Arguments @("/resetauthorization", "/detectnow") | Out-Null
        }

        Write-Log "Reparo do Windows Update finalizado. Se ainda houver erro, reinicie o computador e tente novamente."
    }
}

function Open-BackupFolder {
    Invoke-SafeUiAction -Name "Abrir backups" -Action {
        New-Item -ItemType Directory -Path $script:BackupRoot -Force | Out-Null
        Start-Process explorer.exe $script:BackupRoot
        Write-Log "Pasta de backups aberta."
    }
}

function Open-AppFolder {
    Invoke-SafeUiAction -Name "Abrir pasta do app" -Action {
        Start-Process explorer.exe $script:Root
        Write-Log "Pasta local do GL WinTool aberta."
    }
}

function Open-WindowsUpdateSettings {
    Invoke-SafeUiAction -Name "Abrir Windows Update" -Action {
        Start-Process "ms-settings:windowsupdate"
        Write-Log "Configuracoes do Windows Update abertas."
    }
}


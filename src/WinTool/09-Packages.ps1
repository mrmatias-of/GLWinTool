function Invoke-WingetForSelection {
    param([ValidateSet("install", "uninstall", "upgrade")][string]$Action)

    Invoke-SafeUiAction -Name "winget $Action" -Action {
        $apps = Get-SelectedApps
        if ($apps.Count -eq 0) {
            Write-Log "Nenhum app selecionado."
            return
        }

        $actionLabel = Get-ActionLabel -Action $Action
        if ($Action -eq "uninstall" -or $apps.Count -ge 5) {
            $preview = Get-AppListPreview -Apps $apps
            if (-not (Confirm-GLabAction -Title "Confirmar $($actionLabel.ToLower())" -Message "$actionLabel os apps selecionados?`n`n$preview")) {
                Write-Log "$actionLabel cancelado pelo usuario."
                return
            }
        }

        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $wingetCommand) {
            Write-Log "Instalador padrao do Windows nao foi encontrado neste sistema."
            return
        }

        Update-WingetSources -WingetPath $wingetCommand.Source
        $backupDir = New-BackupSession -Reason "apps-$Action"
        $apps | Select-Object name, id, category, description |
            ConvertTo-Json -Depth 4 |
            Set-Content -LiteralPath (Join-Path $backupDir "fila-apps.json") -Encoding UTF8
        Write-Log "Aplicativos na fila: $($apps.Count)."
        Write-Log "Fila salva em: $backupDir"

        foreach ($app in $apps) {
            Write-Log "${actionLabel}: $($app.name)"
            $args = Get-WingetPackageArguments -Action $Action -PackageId $app.id
            if ($args.Count -eq 0) {
                Write-Log "Pacote ignorado: id vazio ou nao suportado para $($app.name)."
                continue
            }
            $exitCode = Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments $args
            if ($exitCode -ne 0) {
                Write-Log "Atencao: $($app.name) terminou com codigo $exitCode."
            }
        }
    }
}

function Invoke-UpgradeAll {
    Invoke-SafeUiAction -Name "winget upgrade --all" -Action {
        if (-not (Confirm-GLabAction -Title "Confirmar atualizacao geral" -Message "Atualizar todos os aplicativos detectados pelo instalador do Windows?`n`nIsso pode demorar e alguns programas podem reiniciar componentes em segundo plano.")) {
            Write-Log "Atualizacao geral cancelada pelo usuario."
            return
        }
        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $wingetCommand) {
            Write-Log "Instalador padrao do Windows nao foi encontrado neste sistema."
            return
        }
        Update-WingetSources -WingetPath $wingetCommand.Source
        Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments (Get-WingetUpgradeAllArguments) | Out-Null
    }
}

function Invoke-CheckAppUpdates {
    Invoke-SafeUiAction -Name "Verificar atualizacoes" -Action {
        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $wingetCommand) {
            Write-Log "Instalador padrao do Windows nao foi encontrado neste sistema."
            return
        }
        Update-WingetSources -WingetPath $wingetCommand.Source
        Write-Log "Verificando atualizacoes disponiveis..."
        Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments @("upgrade", "--accept-source-agreements", "--disable-interactivity") | Out-Null
    }
}


function Set-AppxSelection {
    param([object]$Appx, [bool]$Selected)
    if (-not $Appx) { return }
    $package = if ($Appx.package) { $Appx.package } else { $Appx.Package }
    if ($Selected) { [void]$script:SelectedAppxNames.Add($package) } else { [void]$script:SelectedAppxNames.Remove($package) }
    Update-SelectedCount
}

function Invoke-AppxRemoval {
    Invoke-SafeUiAction -Name "Remover AppX" -Action {
        $selected = @($script:AppxCatalog | Where-Object {
            $package = if ($_.package) { $_.package } else { $_.Package }
            $safe = if ($null -ne $_.safe) { $_.safe } else { $_.Safe }
            $script:SelectedAppxNames.Contains($package) -and $safe
        })
        if ($selected.Count -eq 0) { Write-Log "Nenhum AppX seguro selecionado para remocao."; return }
        $names = ($selected | ForEach-Object { "- " + $(if ($_.name) { $_.name } else { $_.Name }) }) -join "`n"
        $message = "Remover $($selected.Count) aplicativos AppX selecionados?`n`n$names`n`nAntes da remocao sera salvo um inventario local dos pacotes."
        if (-not (Confirm-GLabAction -Title "Confirmar remocao AppX" -Message $message)) {
            Write-Log "Remocao AppX cancelada pelo usuario."
            return
        }
        $backupDir = New-BackupSession -Reason "appx"
        Export-AppxInventory -BackupDir $backupDir
        New-SafeRestorePoint -Description "GL WinTool - AppX"
        foreach ($appx in $selected) {
            $name = if ($appx.name) { $appx.name } else { $appx.Name }
            $package = if ($appx.package) { $appx.package } else { $appx.Package }
            Write-Log "Removendo AppX: $name"
            Get-AppxPackage -Name $package -AllUsers | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
            Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -eq $package } | Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Out-Null
        }
        Write-Log "Remocao AppX finalizada."
    }
}

function Invoke-AppxInstall {
    Invoke-SafeUiAction -Name "Reinstalar AppX" -Action {
        $selected = @($script:AppxCatalog | Where-Object {
            $package = if ($_.package) { $_.package } else { $_.Package }
            $script:SelectedAppxNames.Contains($package)
        })
        if ($selected.Count -eq 0) { Write-Log "Nenhum AppX selecionado para reinstalar."; return }

        $wingetCommand = Get-Command winget -ErrorAction SilentlyContinue
        if (-not $wingetCommand) {
            Write-Log "Instalador de apps nao encontrado. Abra a Microsoft Store para reinstalar manualmente."
            return
        }

        $names = ($selected | ForEach-Object { "- " + $(if ($_.name) { $_.name } else { $_.Name }) }) -join "`n"
        if (-not (Confirm-GLabAction -Title "Confirmar reinstalacao AppX" -Message "Reinstalar $($selected.Count) apps do Windows selecionados?`n`n$names`n`nO Assistente tentara usar o instalador de apps do Windows.")) {
            Write-Log "Reinstalacao AppX cancelada pelo usuario."
            return
        }

        Update-WingetSources -WingetPath $wingetCommand.Source
        foreach ($appx in $selected) {
            $name = if ($appx.name) { $appx.name } else { $appx.Name }
            $package = if ($appx.package) { $appx.package } else { $appx.Package }
            Write-Log "Reinstalando AppX: $name"
            $exitCode = Invoke-LoggedProcess -FilePath $wingetCommand.Source -Arguments @("install", "--id", $package, "--exact", "--accept-package-agreements", "--accept-source-agreements", "--silent", "--disable-interactivity")
            if ($exitCode -ne 0) {
                Write-Log "Atencao: $name pode exigir reinstalacao pela Microsoft Store."
            }
        }
        Write-Log "Reinstalacao AppX finalizada."
    }
}


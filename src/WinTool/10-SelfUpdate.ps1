function Invoke-CheckAssistenteUpdate {
    Invoke-SafeUiAction -Name "Checar atualizacao do Assistente" -Action {
        Write-Log "Versao instalada: $script:AppVersion"
        try {
            $manifest = Invoke-RestMethod -Uri $script:UpdateManifestUrl -UseBasicParsing
            Write-Log "Versao publicada: $($manifest.version)"
            if ("$($manifest.version)" -ne "$script:AppVersion") {
                Write-Log "Existe uma versao diferente publicada."
                Write-Log "Pagina de releases: $($manifest.releaseUrl)"
            } else {
                Write-Log "GL WinTool ja esta na versao publicada."
            }
            if ($manifest.notes) { Write-Log "Notas: $($manifest.notes)" }
        } catch {
            Write-Log "Nao foi possivel checar atualizacao do Assistente: $($_.Exception.Message)"
        }
    }
}

function Get-AssistenteUpdateManifest {
    try {
        return Invoke-RestMethod -Uri $script:UpdateManifestUrl -UseBasicParsing
    } catch {
        return $null
    }
}

function Test-LegacyExeRun {
    $processPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    return ($processPath -and [IO.Path]::GetExtension($processPath) -ieq ".exe" -and [IO.Path]::GetFileNameWithoutExtension($processPath) -notmatch "^(powershell|pwsh)$")
}

function Save-AssistenteUpdatePackage {
    param([Parameter(Mandatory=$true)][psobject]$Manifest)
    $url = if ($Manifest.zipUrl) { "$($Manifest.zipUrl)" } elseif ($Manifest.legacyZipUrl) { "$($Manifest.legacyZipUrl)" } else { "$($Manifest.releaseUrl)" }
    if ([string]::IsNullOrWhiteSpace($url)) {
        throw "Manifesto de atualizacao sem link de download."
    }

    $version = if ($Manifest.version) { "$($Manifest.version)" } else { "nova" }
    $target = Join-Path $script:Root ("GL-WinTool-{0}.zip" -f $version)
    $fallbacks = @($url)
    if ($Manifest.legacyZipUrl) { $fallbacks += "$($Manifest.legacyZipUrl)" }
    $fallbacks += $script:FallbackPackageUrl
    Save-RemoteFileWithFallback -Urls $fallbacks -OutFile $target | Out-Null

    $processPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $isExeRun = $processPath -and [IO.Path]::GetExtension($processPath) -ieq ".exe" -and (Test-Path -LiteralPath $processPath)
    if ($isExeRun) {
        $extractRoot = Join-Path $env:TEMP ("GL-WinTool-native-update-{0}" -f ([guid]::NewGuid().ToString("N")))
        New-Item -ItemType Directory -Path $extractRoot -Force | Out-Null
        Expand-Archive -LiteralPath $target -DestinationPath $extractRoot -Force
        $nativeExe = Get-ChildItem -LiteralPath $extractRoot -Filter "GL-WinTool.exe" -File -Recurse | Select-Object -First 1
        if ($nativeExe) {
            if ($Manifest.version) {
                Set-Content -LiteralPath (Join-Path $script:Root "VERSION") -Value "$($Manifest.version)" -Encoding UTF8
            }
            $updaterPath = Join-Path $extractRoot "Apply-GL-WinTool-Update.ps1"
            $updater = @'
param(
    [Parameter(Mandatory=$true)][string]$CurrentExe,
    [Parameter(Mandatory=$true)][string]$NewExe,
    [Parameter(Mandatory=$true)][string]$WorkingDir,
    [Parameter(Mandatory=$true)][int]$OldPid
)
$ErrorActionPreference = "SilentlyContinue"
Wait-Process -Id $OldPid -Timeout 20
Start-Sleep -Milliseconds 800
Copy-Item -LiteralPath $NewExe -Destination $CurrentExe -Force
Start-Sleep -Milliseconds 300
Start-Process -FilePath $CurrentExe -WorkingDirectory $WorkingDir
'@
            Set-Content -LiteralPath $updaterPath -Value $updater -Encoding UTF8
            Start-Process -FilePath "powershell.exe" -WindowStyle Hidden -ArgumentList @(
                "-NoProfile",
                "-ExecutionPolicy", "Bypass",
                "-File", $updaterPath,
                "-CurrentExe", $processPath,
                "-NewExe", $nativeExe.FullName,
                "-WorkingDir", $script:Root,
                "-OldPid", ([System.Diagnostics.Process]::GetCurrentProcess().Id)
            )
            return "restart-pending"
        }
    }

    Expand-GLWinToolRuntimePackage -ZipPath $target -TargetRoot $script:Root -IncludeVersion
    if ($Manifest.version) {
        Set-Content -LiteralPath (Join-Path $script:Root "VERSION") -Value "$($Manifest.version)" -Encoding UTF8
    }
    return $target
}

function Restart-GLWinTool {
    $processPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    if ($processPath -and (Test-Path -LiteralPath $processPath) -and [IO.Path]::GetExtension($processPath) -ieq ".exe") {
        Start-Process -FilePath $processPath -WorkingDirectory $script:Root
        return $true
    }

    $scriptPath = Join-Path $script:Root "WinTool.ps1"
    if (Test-Path -LiteralPath $scriptPath) {
        Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File", $scriptPath) -WorkingDirectory $script:Root
        return $true
    }

    return $false
}

function Show-StartupUpdateScreen {
    if ($ValidateOnly -or $SelfTest) { return $true }

    $splash = [System.Windows.Window]::new()
    $splash.Title = "GL WinTool $script:AppVersion"
    $splash.Width = 680
    $splash.Height = 430
    $splash.WindowStartupLocation = "CenterScreen"
    $splash.ResizeMode = "NoResize"
    $splash.Background = "#060A17"
    $splash.FontFamily = "Segoe UI"

    $panel = [System.Windows.Controls.StackPanel]::new()
    $panel.Margin = "34,28,34,28"
    $panel.HorizontalAlignment = "Stretch"
    $panel.VerticalAlignment = "Center"

    $logoBox = [System.Windows.Controls.Border]::new()
    $logoBox.Width = 520
    $logoBox.Height = 210
    $logoBox.CornerRadius = "22"
    $logoBox.BorderBrush = "#1D4ED8"
    $logoBox.BorderThickness = "1"
    $logoBox.Background = "#020617"
    $logoBox.HorizontalAlignment = "Center"
    $logoBox.ClipToBounds = $true
    if (Test-Path -LiteralPath $script:SplashLogoPath) {
        $img = [System.Windows.Controls.Image]::new()
        $bmp = [System.Windows.Media.Imaging.BitmapImage]::new()
        $bmp.BeginInit()
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.UriSource = [Uri]$script:SplashLogoPath
        $bmp.EndInit()
        $bmp.Freeze()
        $img.Source = $bmp
        $img.Stretch = "Uniform"
        $logoBox.Child = $img
    }
    $panel.Children.Add($logoBox) | Out-Null

    $title = [System.Windows.Controls.TextBlock]::new()
    $title.Text = "Versao $script:AppVersion"
    $title.FontSize = 15
    $title.FontWeight = "SemiBold"
    $title.Foreground = "#BFDBFE"
    $title.HorizontalAlignment = "Center"
    $title.Margin = "0,14,0,4"
    $panel.Children.Add($title) | Out-Null

    $status = [System.Windows.Controls.TextBlock]::new()
    $status.Text = "Buscando atualizacoes..."
    $status.FontSize = 14
    $status.Foreground = "#93C5FD"
    $status.TextAlignment = "Center"
    $status.TextWrapping = "Wrap"
    $status.Margin = "0,0,0,18"
    $panel.Children.Add($status) | Out-Null

    $progress = [System.Windows.Controls.ProgressBar]::new()
    $progress.Height = 8
    $progress.IsIndeterminate = $true
    $progress.Margin = "0,0,0,18"
    $panel.Children.Add($progress) | Out-Null

    $button = [System.Windows.Controls.Button]::new()
    $button.Content = "Baixar atualizacao"
    $button.Height = 38
    $button.Width = 180
    $button.HorizontalAlignment = "Center"
    $button.Visibility = "Collapsed"
    $button.Add_Click({
        $manifest = $this.Tag
        if ($manifest) {
            $this.IsEnabled = $false
            $this.Content = "Baixando..."
            try {
                $result = Save-AssistenteUpdatePackage -Manifest $manifest
                $status.Text = "Atualizacao aplicada. Reiniciando..."
                $restartTimer = [System.Windows.Threading.DispatcherTimer]::new()
                $restartTimer.Interval = [TimeSpan]::FromSeconds(1)
                $restartTimer.Add_Tick({
                    $this.Stop()
                    $restarted = $false
                    if ($result -ne "restart-pending") {
                        $restarted = Restart-GLWinTool
                    }
                    $splash.DialogResult = $false
                    $splash.Close()
                    [System.Windows.Application]::Current.Shutdown()
                })
                $restartTimer.Start()
            } catch {
                $status.Text = "Nao foi possivel baixar. Abrindo pagina de release."
                if ($manifest.releaseUrl) { Start-Process "$($manifest.releaseUrl)" }
            } finally {
                $this.Content = "Baixar atualizacao"
                $this.IsEnabled = $true
            }
        }
    })
    $panel.Children.Add($button) | Out-Null

    $splash.Content = $panel
    $splash.Add_ContentRendered({
        $manifest = Get-AssistenteUpdateManifest
        $progress.IsIndeterminate = $false
        $shouldMigrateLegacyExe = $manifest -and (Test-LegacyExeRun) -and $manifest.zipUrl
        if ($manifest -and (("$($manifest.version)" -ne "$script:AppVersion") -or $shouldMigrateLegacyExe)) {
            if ($shouldMigrateLegacyExe -and "$($manifest.version)" -eq "$script:AppVersion") {
                $status.Text = "Migracao para o app nativo disponivel. Atualize para continuar."
            } else {
                $status.Text = "Atualizacao disponivel: $($manifest.version). Baixe para continuar."
            }
            $button.Tag = $manifest
            $button.Visibility = "Visible"
        } else {
            $status.Text = "Sem atualizacao disponivel."
            $timer = [System.Windows.Threading.DispatcherTimer]::new()
            $timer.Interval = [TimeSpan]::FromSeconds(3)
            $timer.Add_Tick({
                $this.Stop()
                $splash.DialogResult = $true
                $splash.Close()
            })
            $timer.Start()
        }
    })

    return [bool]$splash.ShowDialog()
}


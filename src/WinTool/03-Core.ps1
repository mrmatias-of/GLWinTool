function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Load-JsonFile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Name
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "$Name nao encontrado: $Path"
    }
    return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
}

function Load-AppCatalog {
    return Load-JsonFile -Path $script:ConfigPath -Name "Catalogo de apps"
}

function Load-TweakCatalog {
    return Load-JsonFile -Path $script:TweaksPath -Name "Catalogo de tweaks"
}

function Load-PresetCatalog {
    return Load-JsonFile -Path $script:PresetsPath -Name "Catalogo de presets"
}

function Load-AppxCatalog {
    return Load-JsonFile -Path $script:AppxPath -Name "Catalogo AppX"
}

function Write-Log {
    param([string]$Message)
    if (-not $script:LogBox) { return }
    $stamp = Get-Date -Format "HH:mm:ss"
    $script:LogBox.Dispatcher.Invoke([Action]{
        $script:LogBox.AppendText("[$stamp] $Message`r`n")
        $script:LogBox.ScrollToEnd()
    })
}

function New-BackupSession {
    param([string]$Reason = "acao")
    $safeReason = ($Reason -replace '[^a-zA-Z0-9_-]', '-').Trim("-")
    if ([string]::IsNullOrWhiteSpace($safeReason)) { $safeReason = "acao" }
    $session = Join-Path $script:BackupRoot ("{0}-{1}" -f (Get-Date -Format "yyyyMMdd-HHmmss"), $safeReason)
    New-Item -ItemType Directory -Path $session -Force | Out-Null
    Write-Log "Backup iniciado: $session"
    return $session
}

function Convert-RegistryPathForRegExe {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    return ($Path -replace '^HKCU:', 'HKEY_CURRENT_USER' -replace '^HKLM:', 'HKEY_LOCAL_MACHINE' -replace '^HKCR:', 'HKEY_CLASSES_ROOT' -replace '^HKU:', 'HKEY_USERS' -replace '^HKCC:', 'HKEY_CURRENT_CONFIG') -replace '/', '\'
}

function Export-RegistryBackup {
    param(
        [Parameter(Mandatory=$true)][string]$RegistryPath,
        [Parameter(Mandatory=$true)][string]$BackupDir
    )

    $regPath = Convert-RegistryPathForRegExe -Path $RegistryPath
    if ([string]::IsNullOrWhiteSpace($regPath)) { return }
    $fileName = (($regPath -replace '[\\/:*?"<>| ]', '_').Trim("_")) + ".reg"
    $target = Join-Path $BackupDir $fileName
    try {
        Invoke-LoggedProcess -FilePath "reg.exe" -Arguments @("export", $regPath, $target, "/y") | Out-Null
        Write-Log "Registro salvo antes da alteracao: $regPath"
    } catch {
        Write-Log "Nao foi possivel salvar backup do registro: $regPath"
    }
}

function Export-AppxInventory {
    param([Parameter(Mandatory=$true)][string]$BackupDir)
    try {
        Get-AppxPackage -AllUsers |
            Select-Object Name, PackageFullName, PackageUserInformation |
            ConvertTo-Json -Depth 6 |
            Set-Content -LiteralPath (Join-Path $BackupDir "appx-instalados.json") -Encoding UTF8
        Get-AppxProvisionedPackage -Online |
            Select-Object DisplayName, PackageName |
            ConvertTo-Json -Depth 4 |
            Set-Content -LiteralPath (Join-Path $BackupDir "appx-provisionados.json") -Encoding UTF8
        Write-Log "Inventario AppX salvo antes da remocao."
    } catch {
        Write-Log "Nao foi possivel salvar inventario AppX."
    }
}

function New-SafeRestorePoint {
    param([string]$Description = "GL WinTool")
    if (-not (Test-IsAdmin)) {
        Write-Log "Ponto de restauracao ignorado: execute como administrador para habilitar."
        return
    }
    try {
        Checkpoint-Computer -Description $Description -RestorePointType "MODIFY_SETTINGS"
        Write-Log "Ponto de restauracao solicitado."
    } catch {
        Write-Log "Ponto de restauracao nao criado: $($_.Exception.Message)"
    }
}

function ConvertTo-ProcessArgument {
    # Escapa um argumento segundo as regras do CommandLineToArgvW/MSVCRT:
    # barras invertidas so precisam ser dobradas quando antecedem aspas
    # (inclusive a aspa de fechamento adicionada aqui).
    param([AllowEmptyString()][string]$Argument)

    if ($Argument -eq "") { return '""' }
    if ($Argument -notmatch '[\s"]') { return $Argument }

    $escaped = $Argument -replace '(\\*)"', '$1$1\"'
    $escaped = $escaped -replace '(\\+)$', '$1$1'
    return '"' + $escaped + '"'
}

function Invoke-LoggedProcess {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [Parameter(Mandatory=$true)][string[]]$Arguments
    )

    Write-Log "> $FilePath $($Arguments -join ' ')"
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $FilePath
    $escapedArguments = foreach ($argument in $Arguments) {
        if ($null -eq $argument) { continue }
        ConvertTo-ProcessArgument -Argument $argument
    }
    $psi.Arguments = $escapedArguments -join " "
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true

    $process = [System.Diagnostics.Process]::Start($psi)
    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    $process.WaitForExit()

    if ($stdout -and $stdout.Trim()) { Write-Log $stdout.Trim() }
    if ($stderr -and $stderr.Trim()) { Write-Log $stderr.Trim() }
    Write-Log "Exit code: $($process.ExitCode)"
    return $process.ExitCode
}

function Get-WingetPackageArguments {
    param(
        [Parameter(Mandatory=$true)]
        [ValidateSet("install", "uninstall", "upgrade")]
        [string]$Action,

        [Parameter(Mandatory=$true)]
        [string]$PackageId
    )

    if ([string]::IsNullOrWhiteSpace($PackageId) -or $PackageId -eq "na") {
        return @()
    }

    $source = "winget"
    $id = $PackageId
    if ($id.StartsWith("msstore:", [System.StringComparison]::OrdinalIgnoreCase)) {
        $source = "msstore"
        $id = $id.Substring("msstore:".Length)
    }

    switch ($Action) {
        "install" {
            return @("install", "--id", $id, "--exact", "--source", $source, "--accept-package-agreements", "--accept-source-agreements", "--silent", "--disable-interactivity")
        }
        "upgrade" {
            return @("upgrade", "--id", $id, "--exact", "--source", $source, "--accept-package-agreements", "--accept-source-agreements", "--silent", "--disable-interactivity")
        }
        "uninstall" {
            return @("uninstall", "--id", $id, "--exact", "--source", $source, "--silent", "--disable-interactivity")
        }
    }
}

function Get-WingetUpgradeAllArguments {
    return @("upgrade", "--all", "--include-unknown", "--accept-package-agreements", "--accept-source-agreements", "--silent", "--disable-interactivity")
}

function Get-ActionLabel {
    param([ValidateSet("install", "uninstall", "upgrade")][string]$Action)
    switch ($Action) {
        "install" { return "Instalar" }
        "uninstall" { return "Desinstalar" }
        "upgrade" { return "Atualizar" }
    }
}

function Get-AppListPreview {
    param([object[]]$Apps, [int]$Limit = 12)
    $names = @($Apps | Select-Object -First $Limit | ForEach-Object { "- $($_.name)" })
    if ($Apps.Count -gt $Limit) {
        $names += "... e mais $($Apps.Count - $Limit) app(s)."
    }
    return ($names -join "`n")
}

function Confirm-GLabAction {
    param(
        [Parameter(Mandatory=$true)][string]$Title,
        [Parameter(Mandatory=$true)][string]$Message
    )

    $result = [System.Windows.Forms.MessageBox]::Show($Message, $Title, [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
    return $result -eq [System.Windows.Forms.DialogResult]::Yes
}

function Show-GLabInfo {
    param(
        [Parameter(Mandatory=$true)][string]$Title,
        [Parameter(Mandatory=$true)][string]$Message
    )
    [System.Windows.Forms.MessageBox]::Show($Message, $Title, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
}

function Update-WingetSources {
    param([Parameter(Mandatory=$true)][string]$WingetPath)
    Write-Log "Atualizando lista de aplicativos disponiveis..."
    Invoke-LoggedProcess -FilePath $WingetPath -Arguments @("source", "update", "--disable-interactivity") | Out-Null
}


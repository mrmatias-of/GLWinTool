function Get-AllTweaks {
    $items = @()
    foreach ($category in $script:Tweaks.PSObject.Properties) {
        foreach ($tweak in @($category.Value)) {
            $items += [pscustomobject]@{
                category = $category.Name
                name = $tweak.name
                description = $tweak.description
                scope = $tweak.scope
                safe = [bool]$tweak.safe
                type = $tweak.type
                path = $tweak.path
                property = $tweak.property
                value = $tweak.value
                undoValue = $tweak.undoValue
                valueKind = $tweak.valueKind
                command = $tweak.command
                arguments = @($tweak.arguments)
            }
        }
    }
    return $items
}

function Set-RegistryTweak {
    param(
        [Parameter(Mandatory=$true)][psobject]$Tweak,
        [string]$BackupDir = ""
    )

    if ([string]::IsNullOrWhiteSpace($Tweak.path) -or [string]::IsNullOrWhiteSpace($Tweak.property)) {
        throw "Tweak de registro incompleto: $($Tweak.name)"
    }

    if ($BackupDir) {
        Export-RegistryBackup -RegistryPath $Tweak.path -BackupDir $BackupDir
    }

    if (-not (Test-Path -LiteralPath $Tweak.path)) {
        New-Item -Path $Tweak.path -Force | Out-Null
    }

    $propertyType = if ([string]::IsNullOrWhiteSpace($Tweak.valueKind)) { "DWord" } else { $Tweak.valueKind }
    New-ItemProperty -Path $Tweak.path -Name $Tweak.property -Value $Tweak.value -PropertyType $propertyType -Force | Out-Null
}

function Invoke-TweakItem {
    param(
        [Parameter(Mandatory=$true)][psobject]$Tweak,
        [string]$BackupDir = ""
    )

    if (-not $Tweak.safe) {
        Write-Log "Tweak ignorado por nao estar marcado como seguro: $($Tweak.name)"
        return
    }

    switch ($Tweak.type) {
        "registry" {
            Set-RegistryTweak -Tweak $Tweak -BackupDir $BackupDir
            Write-Log "Tweak aplicado: $($Tweak.name)"
        }
        "command" {
            Invoke-LoggedProcess -FilePath $Tweak.command -Arguments @($Tweak.arguments) | Out-Null
            Write-Log "Ajuste aplicado: $($Tweak.name)"
        }
        default {
            Write-Log "Tweak ainda nao implementado: $($Tweak.name)"
        }
    }
}

function Undo-TweakItem {
    param(
        [Parameter(Mandatory=$true)][psobject]$Tweak,
        [string]$BackupDir = ""
    )

    if ($Tweak.type -ne "registry" -or $null -eq $Tweak.undoValue) {
        Write-Log "Sem reversao automatica para: $($Tweak.name)"
        return
    }

    if ("$($Tweak.undoValue)" -eq "") {
        if ($BackupDir) {
            Export-RegistryBackup -RegistryPath $Tweak.path -BackupDir $BackupDir
        }
        Remove-ItemProperty -LiteralPath $Tweak.path -Name $Tweak.property -ErrorAction SilentlyContinue
    } else {
        $undoTweak = [pscustomobject]@{
            name = $Tweak.name
            path = $Tweak.path
            property = $Tweak.property
            value = $Tweak.undoValue
            valueKind = $Tweak.valueKind
        }
        Set-RegistryTweak -Tweak $undoTweak -BackupDir $BackupDir
    }
    Write-Log "Ajuste desfeito: $($Tweak.name)"
}


function Open-Windows11Creator {
    Invoke-SafeUiAction -Name "Windows 11 Creator" -Action {
        Write-Log "Abrindo download oficial do Windows 11. A gravacao de USB permanece bloqueada ate existir selecao segura de disco."
        Start-Process "https://www.microsoft.com/software-download/windows11"
    }
}

function Open-DiskManagement {
    Invoke-SafeUiAction -Name "Abrir gerenciamento de disco" -Action {
        Start-Process "diskmgmt.msc"
        Write-Log "Gerenciamento de Disco aberto."
    }
}

function Open-DownloadsFolder {
    Invoke-SafeUiAction -Name "Abrir Downloads" -Action {
        $downloads = Join-Path $env:USERPROFILE "Downloads"
        if (Test-Path -LiteralPath $downloads) {
            Start-Process explorer.exe $downloads
            Write-Log "Pasta Downloads aberta."
        } else {
            Write-Log "Pasta Downloads nao encontrada."
        }
    }
}

function New-AutoUnattendFile {
    Invoke-SafeUiAction -Name "Gerar AutoUnattend" -Action {
        if (-not (Confirm-GLabAction -Title "Gerar AutoUnattend" -Message "Gerar um modelo inicial de AutoUnattend.xml?`n`nEle sera salvo em uma pasta de backup do Assistente. Nada sera aplicado no computador e nenhum disco sera alterado.")) {
            Write-Log "Geracao de AutoUnattend cancelada pelo usuario."
            return
        }

        $outputDir = New-BackupSession -Reason "win11-autounattend"
        $target = Join-Path $outputDir "AutoUnattend.xml"
        $xml = @'
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="windowsPE">
    <component name="Microsoft-Windows-International-Core-WinPE" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <SetupUILanguage>
        <UILanguage>pt-BR</UILanguage>
      </SetupUILanguage>
      <InputLocale>pt-BR</InputLocale>
      <SystemLocale>pt-BR</SystemLocale>
      <UILanguage>pt-BR</UILanguage>
      <UserLocale>pt-BR</UserLocale>
    </component>
  </settings>
  <settings pass="oobeSystem">
    <component name="Microsoft-Windows-International-Core" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <InputLocale>pt-BR</InputLocale>
      <SystemLocale>pt-BR</SystemLocale>
      <UILanguage>pt-BR</UILanguage>
      <UserLocale>pt-BR</UserLocale>
    </component>
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <TimeZone>E. South America Standard Time</TimeZone>
      <OOBE>
        <HideEULAPage>true</HideEULAPage>
        <HideOEMRegistrationScreen>true</HideOEMRegistrationScreen>
        <HideOnlineAccountScreens>false</HideOnlineAccountScreens>
        <HideWirelessSetupInOOBE>false</HideWirelessSetupInOOBE>
        <ProtectYourPC>3</ProtectYourPC>
      </OOBE>
    </component>
  </settings>
</unattend>
'@
        Set-Content -LiteralPath $target -Value $xml -Encoding UTF8
        Write-Log "AutoUnattend gerado: $target"
        Start-Process explorer.exe $outputDir
    }
}


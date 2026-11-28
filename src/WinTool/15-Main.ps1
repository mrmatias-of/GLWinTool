$script:Catalog = Load-AppCatalog
$script:Tweaks = Load-TweakCatalog
$script:Presets = Load-PresetCatalog
$script:AppxCatalog = Load-AppxCatalog
$script:ValidationRan = $false
$window = Build-Ui
if (-not $window) {
    throw "Nao foi possivel carregar a janela WPF do GL WinTool."
}
$script:MainWindow = $window

$script:SearchBox = $window.FindName("SearchBox")
$script:CategoryBox = $window.FindName("CategoryBox")
$script:PresetBox = $window.FindName("PresetBox")
$script:DnsBox = $window.FindName("DnsBox")
$script:AppsPanel = $window.FindName("AppsPanel")
$script:LogBox = $window.FindName("LogBox")
$script:SelectedCountText = $window.FindName("SelectedCountText")
$script:StatusText = $window.FindName("StatusText")
$script:ProgressBar = $window.FindName("ProgressBar")
$script:LogoImage = $window.FindName("LogoImage")
$script:VersionText = $window.FindName("VersionText")
$script:HeaderBannerImage = $window.FindName("HeaderBannerImage")
$adminText = $window.FindName("AdminText")

if ($script:HeaderBannerImage -and (Test-Path -LiteralPath $script:BannerPath)) {
    $bannerImage = [System.Windows.Media.Imaging.BitmapImage]::new()
    $bannerImage.BeginInit()
    $bannerImage.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
    $bannerImage.UriSource = [Uri]$script:BannerPath
    $bannerImage.EndInit()
    $bannerImage.Freeze()
    $script:HeaderBannerImage.Source = $bannerImage
}
if ($script:LogoImage -and (Test-Path -LiteralPath $script:LogoPath)) {
    $logo = [System.Windows.Media.Imaging.BitmapImage]::new()
    $logo.BeginInit()
    $logo.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
    $logo.UriSource = [Uri]$script:LogoPath
    $logo.EndInit()
    $logo.Freeze()
    $script:LogoImage.Source = $logo
}
if ($script:VersionText) {
    $script:VersionText.Text = "Versao $script:AppVersion"
}
$window.Title = "GL WinTool $script:AppVersion"

$catalogCategories = @($script:Catalog | Select-Object -ExpandProperty category -Unique) + $script:FixedAppCategories
$categories = @([pscustomobject]@{ Label = "Todos"; Value = "All" }) + (($catalogCategories | Sort-Object -Unique) | ForEach-Object {
    [pscustomobject]@{ Label = $_; Value = $_ }
})
foreach ($category in $categories) {
    $item = [System.Windows.Controls.ComboBoxItem]::new()
    $item.Content = $category.Label
    $item.Tag = $category.Value
    $script:CategoryBox.Items.Add($item) | Out-Null
}
$defaultCategory = $script:CategoryBox.Items | Where-Object { $_.Tag -eq "Windows novo" } | Select-Object -First 1
if ($defaultCategory) {
    $script:CategoryBox.SelectedItem = $defaultCategory
} else {
    $script:CategoryBox.SelectedIndex = 0
}

foreach ($preset in $script:Presets.PSObject.Properties) {
    $item = [System.Windows.Controls.ComboBoxItem]::new()
    $item.Content = "$($preset.Name) - $($preset.Value.description)"
    $item.Tag = $preset.Name
    $script:PresetBox.Items.Add($item) | Out-Null
}
if ($script:PresetBox.Items.Count -gt 0) {
    $script:PresetBox.SelectedIndex = 0
}

foreach ($dns in $script:DnsPresets) {
    $item = [System.Windows.Controls.ComboBoxItem]::new()
    $item.Content = $dns.Name
    $item.Tag = $dns
    $script:DnsBox.Items.Add($item) | Out-Null
}
if ($script:DnsBox.Items.Count -gt 0) {
    $script:DnsBox.SelectedIndex = 0
}

$window.FindName("ApplyPresetButton").Add_Click({
    if ($script:PresetBox.SelectedItem) {
        Select-PresetApps -PresetName $script:PresetBox.SelectedItem.Tag
    }
})
$window.FindName("ApplyDnsButton").Add_Click({
    if ($script:DnsBox.SelectedItem) {
        Set-GLabDns -Preset $script:DnsBox.SelectedItem.Tag
    }
})
$window.FindName("RestorePointButton").Add_Click({ New-GLabRestorePoint })
$window.FindName("BackupsButton").Add_Click({ Open-BackupFolder })
$window.FindName("HealthButton").Add_Click({ Show-SystemHealthReport })
$window.FindName("ReloadButton").Add_Click({
    $script:Catalog = Load-AppCatalog
    $script:Tweaks = Load-TweakCatalog
    $script:Presets = Load-PresetCatalog
    $script:AppxCatalog = Load-AppxCatalog
    Test-AssistenteConfig
    Write-Log "Configuracoes recarregadas: $($script:Catalog.Count) apps, $(@((Get-AllTweaks)).Count) tweaks, $(@($script:Presets.PSObject.Properties).Count) presets."
    if ($script:ActiveView -eq "Tweaks") {
        Show-TweaksView
    } elseif ($script:ActiveView -eq "Config") {
        Show-ConfigView
    } elseif ($script:ActiveView -eq "Updates") {
        Show-UpdatesView
    } elseif ($script:ActiveView -eq "Appx") {
        Show-AppxView
    } elseif ($script:ActiveView -eq "Win11") {
        Show-Win11View
    } else {
        Refresh-AppGrid
    }
})
$window.FindName("ClearButton").Add_Click({
    if ($script:ActiveView -eq "Tweaks") {
        Clear-TweakSelection
    } elseif ($script:ActiveView -eq "Appx") {
        $script:SelectedAppxNames.Clear()
        Show-AppxView
    } else {
        Clear-AppSelection
    }
})

$window.FindName("InstallTab").Add_Click({ Refresh-AppGrid })
$window.FindName("TweaksTab").Add_Click({ Show-TweaksView })
$window.FindName("ConfigTab").Add_Click({ Show-ConfigView })
$window.FindName("UpdatesTab").Add_Click({ Show-UpdatesView })
$window.FindName("AppxTab").Add_Click({ Show-AppxView })
$window.FindName("Win11Tab").Add_Click({ Show-Win11View })
$script:SearchBox.Add_TextChanged({
    if ($script:ActiveView -eq "Install") {
        Refresh-AppGrid
    } elseif ($script:ActiveView -eq "Appx") {
        Show-AppxView
    }
})
$script:CategoryBox.Add_SelectionChanged({
    if ($script:ActiveView -eq "Install") { Refresh-AppGrid }
})

if (Test-IsAdmin) {
    $adminText.Text = "Executando como administrador."
} else {
    $adminText.Text = "Sem administrador. Instalar apps pode pedir elevacao."
    $adminText.Foreground = "#B45309"
}

Write-Log "GL WinTool iniciado. Catalogo carregado: $($script:Catalog.Count) apps."
Refresh-AppGrid
if ($ValidateOnly) {
    Test-AssistenteConfig
    $script:ValidationRan = $true
    "ValidateOnly OK: versao $script:AppVersion, $($script:Catalog.Count) apps, $(@((Get-AllTweaks)).Count) tweaks e $(@($script:Presets.PSObject.Properties).Count) presets carregados."
    return
}
if ($SelfTest) {
    Test-AssistenteSelfTest
    return
}
if (-not $script:MainWindow) {
    throw "A janela WPF nao foi inicializada. Execute novamente com powershell.exe -STA."
}

if (Show-StartupUpdateScreen) {
    [void]$script:MainWindow.ShowDialog()
}













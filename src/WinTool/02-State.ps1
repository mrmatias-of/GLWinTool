$script:ConfigPath = Join-Path $script:Root "config\apps.json"
$script:VersionPath = Join-Path $script:Root "VERSION"
$script:TweaksPath = Join-Path $script:Root "config\tweaks.json"
$script:PresetsPath = Join-Path $script:Root "config\presets.json"
$script:AppxPath = Join-Path $script:Root "config\appx.json"
$script:IconRoot = Join-Path $script:Root "assets\icons"
$script:LogoPath = Join-Path $script:Root "assets\readme\glab-mark.png"
$script:SplashLogoPath = Join-Path $script:Root "assets\readme\glab-splash.png"
$script:BannerPath = Join-Path $script:Root "assets\app-header-banner.png"
$script:BackupRoot = Join-Path $script:Root "backups"
$script:ActiveView = "Install"
$script:IsBusy = $false
$script:MainWindow = $null
$script:SelectedAppIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$script:SelectedTweakNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$script:SelectedAppxNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$script:TweakCheckboxes = [System.Collections.ArrayList]::new()
$script:FixedAppCategories = @("Windows novo")
$script:DnsPresets = @(
    [pscustomobject]@{ Name = "Padrao do provedor"; Primary = ""; Secondary = ""; Description = "Volta para DNS automatico por DHCP." },
    [pscustomobject]@{ Name = "Cloudflare"; Primary = "1.1.1.1"; Secondary = "1.0.0.1"; Description = "DNS rapido com foco em privacidade." },
    [pscustomobject]@{ Name = "Google"; Primary = "8.8.8.8"; Secondary = "8.8.4.4"; Description = "DNS publico do Google." },
    [pscustomobject]@{ Name = "Quad9"; Primary = "9.9.9.9"; Secondary = "149.112.112.112"; Description = "DNS com bloqueio de dominios maliciosos." },
    [pscustomobject]@{ Name = "AdGuard"; Primary = "94.140.14.14"; Secondary = "94.140.15.15"; Description = "DNS com bloqueio de anuncios e rastreadores." }
)
$script:AppVersion = if (Test-Path -LiteralPath $script:VersionPath) { (Get-Content -LiteralPath $script:VersionPath -Raw).Trim() } else { $script:BundledVersion }

if (-not $ValidateOnly -and -not $SelfTest -and [System.Threading.Thread]::CurrentThread.GetApartmentState() -ne "STA") {
    if ($MyInvocation.MyCommand.Path) {
        powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File $MyInvocation.MyCommand.Path
    } else {
        Start-Process -FilePath ([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) -ArgumentList @("-STA")
    }
    return
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms


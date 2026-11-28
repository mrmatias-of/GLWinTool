param(
    [Parameter(Mandatory=$true)]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version,

    # Texto curto exibido na tela de atualizacao (campo "notes" do update.json).
    [string]$Notes = ""
)

# Atualiza a versao em todos os lugares que o teste "Versao" confere:
# VERSION, update.json, README.md, src\WinTool\01-Runtime.ps1 e o app nativo C#.
# Depois regenera o WinTool.ps1.

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$utf8NoBom = [Text.UTF8Encoding]::new($false)

function Update-TextFile {
    param([string]$RelativePath, [string]$Pattern, [string]$Replacement)
    $path = Join-Path $root $RelativePath
    $text = [IO.File]::ReadAllText($path)
    if ($text -notmatch $Pattern) {
        throw "Padrao de versao nao encontrado em ${RelativePath}: $Pattern"
    }
    [IO.File]::WriteAllText($path, ([regex]::Replace($text, $Pattern, $Replacement)), $utf8NoBom)
    Write-Host "Atualizado: $RelativePath"
}

[IO.File]::WriteAllText((Join-Path $root "VERSION"), "$Version`r`n", $utf8NoBom)
Write-Host "Atualizado: VERSION"

Update-TextFile "update.json" '"version":\s*"[^"]*"' ('"version": "' + $Version + '"')
if ($Notes) {
    $escapedNotes = $Notes.Replace('\', '\\').Replace('"', '\"')
    Update-TextFile "update.json" '"notes":\s*"(?:[^"\\]|\\.)*"' ('"notes": "' + $escapedNotes + '"')
}
Update-TextFile "README.md" 'Versao atual: <code>[^<]*</code>' ('Versao atual: <code>' + $Version + '</code>')
Update-TextFile "src\WinTool\01-Runtime.ps1" '\$script:BundledVersion = "[^"]*"' ('$script:BundledVersion = "' + $Version + '"')
Update-TextFile "src\native-single\GLWinToolNative.cs" 'AssemblyVersion\("[^"]*"\)' ('AssemblyVersion("' + $Version + '.0")')
Update-TextFile "src\native-single\GLWinToolNative.cs" 'AssemblyFileVersion\("[^"]*"\)' ('AssemblyFileVersion("' + $Version + '.0")')
Update-TextFile "src\native-single\GLWinToolNative.cs" 'AssemblyInformationalVersion\("[^"]*"\)' ('AssemblyInformationalVersion("' + $Version + '")')
Update-TextFile "src\native-single\GLWinToolNative.cs" 'AppVersion = "[^"]*"' ('AppVersion = "' + $Version + '"')

& (Join-Path $root "Build-WinToolScript.ps1")
Write-Host "Versao definida: $Version"

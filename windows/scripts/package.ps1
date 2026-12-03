param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory)][ValidateSet('x64', 'arm64')][string]$Arch,
    [Parameter(Mandatory)][string]$Out
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$runtime = "win-$Arch"
$publish = Join-Path $root "artifacts/publish/$runtime-$Version"
$pack = Join-Path $root "artifacts/pack/$runtime-$Version"

dotnet publish (Join-Path $root 'App/App.csproj') -c Release -r $runtime --self-contained true -p:Version=$Version -o $publish
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
vpk pack --packId Navi --packTitle Navi --packAuthors 'Donovan Hiland' --packVersion $Version `
    --packDir $publish --mainExe Navi.exe --icon (Join-Path $root 'App/Navi.ico') `
    --runtime $runtime --channel $runtime --shortcuts StartMenuRoot --outputDir $pack
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

New-Item -ItemType Directory -Force $Out | Out-Null
Copy-Item (Join-Path $pack "Navi-$runtime-Setup.exe") (Join-Path $Out "Navi-Windows-$Arch-Setup.exe")
Copy-Item (Join-Path $pack "Navi-$Version-$runtime-full.nupkg") $Out
Copy-Item (Join-Path $pack "releases.$runtime.json") $Out
Get-ChildItem $Out | Format-Table Name, Length

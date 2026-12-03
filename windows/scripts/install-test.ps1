param(
    [Parameter(Mandatory)][string]$Old,
    [Parameter(Mandatory)][string]$New,
    [Parameter(Mandatory)][string]$NewVersion,
    [string]$Shots = ''
)

$ErrorActionPreference = 'Stop'
$install = Join-Path $env:LOCALAPPDATA 'Navi'
$exe = Join-Path $install 'current/Navi.exe'

function Version { (Get-Item $exe).VersionInfo.FileVersion }
function WaitFor([scriptblock]$test, [string]$what) {
    foreach ($try in 1..60) {
        if (& $test) { Write-Host "ok: $what"; return }
        Start-Sleep -Seconds 1
    }
    throw "Timed out: $what"
}
function StopNavi { Get-Process Navi -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 1 }

$setup = Join-Path $Old 'Navi-Windows-x64-Setup.exe'
$run = Start-Process $setup -ArgumentList '--silent' -PassThru -Wait
if ($run.ExitCode -ne 0) { throw "Setup failed with code $($run.ExitCode)" }
WaitFor { Test-Path $exe } 'installed'
$before = Version
StopNavi
Start-Process $exe
WaitFor { Get-Process Navi -ErrorAction SilentlyContinue } "Navi $before runs"
Start-Sleep -Seconds 3
if (-not (Get-Process Navi -ErrorAction SilentlyContinue)) { throw 'Navi quit after launch' }
StopNavi

$package = (Get-ChildItem $New -Filter '*-win-x64-full.nupkg').FullName
$run = Start-Process (Join-Path $install 'Update.exe') -ArgumentList "apply --silent --norestart --package `"$package`"" -PassThru -Wait
if ($run.ExitCode -ne 0) { throw "Update failed with code $($run.ExitCode)" }
WaitFor { (Version) -like "$NewVersion*" } "updated from $before to $NewVersion"
Start-Process $exe
Start-Sleep -Seconds 4
if (-not (Get-Process Navi -ErrorAction SilentlyContinue)) { throw 'The updated Navi does not run' }
Write-Host "ok: Navi $NewVersion runs"

if ($Shots) {
    New-Item -ItemType Directory -Force $Shots | Out-Null
    & (Join-Path $PSScriptRoot 'update-shot.ps1') -Out $Shots
}
StopNavi
$run = Start-Process (Join-Path $install 'Update.exe') -ArgumentList 'uninstall --silent' -PassThru -Wait
WaitFor { -not (Test-Path $exe) } 'uninstalled'
$startup = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name Navi -ErrorAction SilentlyContinue
if ($startup) { throw 'Uninstall left Navi in the startup list' }
Write-Host 'ok: no startup entry is left'

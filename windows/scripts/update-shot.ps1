param([Parameter(Mandatory)][string]$Out)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class NaviKeys
{
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int dx, int dy, uint data, UIntPtr extra);
    [DllImport("user32.dll")] public static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);
}
'@
function Shot([string]$name) {
    $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bitmap = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
    $bitmap.Save((Join-Path $Out "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $bitmap.Dispose()
}
(New-Object -ComObject Shell.Application).MinimizeAll()
Start-Sleep -Seconds 1
[NaviKeys]::SetCursorPos(600, 600) | Out-Null
foreach ($k in 0x11, 0x12, 0x10, 0x4E) { [NaviKeys]::keybd_event($k, 0, 0, [UIntPtr]::Zero) }
foreach ($k in 0x4E, 0x10, 0x12, 0x11) { [NaviKeys]::keybd_event($k, 0, 2, [UIntPtr]::Zero) }
Start-Sleep -Seconds 2
Shot 'installed-menu'
function ClickName([string]$name) {
    $condition = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), $name
    $row = $null
    for ($i = 0; $i -lt 20 -and -not $row; $i++) {
        $row = [System.Windows.Automation.AutomationElement]::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condition)
        if (-not $row) { Start-Sleep -Milliseconds 250 }
    }
    if (-not $row) { throw "Could not find $name" }
    $rect = $row.Current.BoundingRectangle
    [NaviKeys]::SetCursorPos([int]($rect.X + $rect.Width / 2), [int]($rect.Y + $rect.Height / 2)) | Out-Null
    Start-Sleep -Milliseconds 300
    [NaviKeys]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); [NaviKeys]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
}
ClickName "Settings$([char]0x2026)"
Start-Sleep -Seconds 1
ClickName 'About'
Start-Sleep -Milliseconds 500
ClickName 'Check Now'
Start-Sleep -Seconds 8
Shot 'check-for-updates'

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, int x, int y, uint d, int e);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rr, B; }
}
"@

$proc = Get-Process SimRacingController.Bridge.Desktop -ErrorAction SilentlyContinue
if (-not $proc) { Write-Output "FATAL: app not running"; exit 1 }
$p = $proc[0]
$beforePid = $p.Id

$rect = New-Object W+R
if (-not [W]::GetWindowRect($p.MainWindowHandle, [ref]$rect)) { Write-Output "FATAL: no window"; exit 1 }
Write-Output "window L=$($rect.L) T=$($rect.T) W=$($rect.Rr - $rect.L) H=$($rect.B - $rect.T)"

$w = $rect.Rr - $rect.L
$h = $rect.B - $rect.T

# Walk a coarse grid over the client area. Every styled RectButton /
# PrimaryActionButton sits somewhere in this space; mouse-over + press is the
# path that ran the IsPressed trigger and previously threw.
# The top 56px is the window chrome (custom minimise/maximise/close), so
# start below it or the sweep closes the app instead of testing it.
$top = $rect.T + 60
$usable = $rect.B - $top
$cols = 8
$rows = 9
$stepX = [int]($w / $cols)
$stepY = [int]($usable / $rows)

for ($r = 1; $r -lt $rows; $r++) {
  for ($c = 1; $c -lt $cols; $c++) {
    $x = $rect.L + ($c * $stepX)
    $y = $rect.T + ($r * $stepY)
    [W]::SetCursorPos($x, $y)
    [W]::mouse_event(0x0001, $x, $y, 0, 0)   # move
    Start-Sleep -Milliseconds 20
    if ($r % 4 -eq 1) {
      [W]::mouse_event(0x0002, $x, $y, 0, 0) # left down -> IsPressed Enter
      Start-Sleep -Milliseconds 30
      [W]::mouse_event(0x0004, $x, $y, 0, 0) # left up   -> IsPressed Exit
      Start-Sleep -Milliseconds 20
    }
  }
}

Start-Sleep -Milliseconds 1000

$still = Get-Process -Id $beforePid -ErrorAction SilentlyContinue
if ($still) {
  Write-Output "RESULT: ALIVE after $($cols * $rows) cursor positions and ~$([int]($cols * $rows / 4)) presses"
  exit 0
}
Write-Output "RESULT: CRASHED - process $beforePid died"
exit 1
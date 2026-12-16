<#
  Called by winarchy.ahk (HoverPlaceWindow) for a window that was just opened
  (openOnHoveredMonitor). There was no drag, so the point says which monitor the
  window belongs on, not where inside the layout it should sit: the window is re-homed
  to the workspace displayed on the monitor at the point, and its place in that
  workspace's layout is left to GlazeWM.
  Super+drag drops are handled by GlazeWM itself (native drag + drop).
  Coordinates are physical pixels (same space GlazeWM uses).
#>
param([Parameter(Mandatory)][string]$Id, [int]$X, [int]$Y, [string]$Cli = (Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\cli\glazewm.exe'))

$g = $Cli
function Query($what) { (& $g query $what | ConvertFrom-Json).data }
function Glaze([string[]]$cmdArgs) { & $g command @cmdArgs | Out-Null }

function Find-Workspace($id) {
    foreach ($ws in (Query workspaces).workspaces) {
        $stack = [System.Collections.Stack]::new(); $stack.Push($ws)
        while ($stack.Count) {
            $c = $stack.Pop()
            if ($c.id -eq $id) { return $ws }
            foreach ($ch in $c.children) { $stack.Push($ch) }
        }
    }
}
function Contains($c, $px, $py) { $px -ge $c.x -and $px -lt $c.x + $c.width -and $py -ge $c.y -and $py -lt $c.y + $c.height }

$monitor = (Query monitors).monitors | Where-Object { Contains $_ $X $Y } | Select-Object -First 1
if (-not $monitor) { Glaze 'wm-redraw'; exit }
$target = $monitor.children | Where-Object isDisplayed | Select-Object -First 1
if (-not $target) { exit }
$current = Find-Workspace $Id

if ($current -and $target.id -ne $current.id) {
    Glaze '--id', $Id, 'move', '--workspace', $target.name
}

# Opens this project in the Godot editor, after bringing in any news written
# from a phone (decisions.md D362; setup: docs/development.md, "Opening the
# project with the launcher").
#
#     powershell -ExecutionPolicy Bypass -File .\tools\open_project.ps1
#
# or double-click tools\open_project.cmd, or a desktop shortcut to it.
#
# 1. Finds the Godot editor. The first time, it asks for the program and keeps
#    the answer in tools\godot_path.local.txt, which is gitignored: where Godot
#    is installed belongs to one computer, not to the project.
# 2. Stops if Godot already has this project open.
# 3. Runs tools\news_inbox\pull.ps1. If that stops, its message stays on
#    screen and this asks whether to open the editor anyway.
# 4. Opens the editor on this folder, and only this folder.
#
# Nothing else depends on it: opening Godot any other way still works, and
# pull.ps1 can still be run by itself.

$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$pathFile = Join-Path $PSScriptRoot 'godot_path.local.txt'
. (Join-Path $root 'tools\news_inbox\godot_processes.ps1')

function Wait-Enter { Read-Host 'Press Enter to close this window' | Out-Null }

# The editor program: not the _console one, which opens a second, empty
# window beside the editor.
function Get-EditorPath([string]$Path) {
    $editor = $Path -replace '_console\.exe$', '.exe'
    if (Test-Path -LiteralPath $editor -PathType Leaf) { return $editor }
    return $Path
}

function Read-GodotPath {
    Write-Host 'Where is Godot 4.7.2? Pick the Godot program in the window that opens.'
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = 'Pick Godot_v4.7.2-stable_win64.exe'
    $dialog.Filter = 'Godot (Godot*.exe)|Godot*.exe|Programs (*.exe)|*.exe'
    # Owned by a topmost form, so the dialog does not open behind this window.
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    $picked = $dialog.ShowDialog($owner)
    $owner.Dispose()
    if ($picked -ne [System.Windows.Forms.DialogResult]::OK) { return $null }
    return Get-EditorPath $dialog.FileName
}

$godot = $null
if (Test-Path -LiteralPath $pathFile) {
    $godot = (Get-Content -LiteralPath $pathFile -TotalCount 1).Trim()
    if (-not (Test-Path -LiteralPath $godot -PathType Leaf)) {
        Write-Host "Godot is no longer at $godot." -ForegroundColor Yellow
        $godot = $null
    }
}
if (-not $godot) {
    $godot = Read-GodotPath
    if (-not $godot) { Write-Host 'No Godot picked; nothing was opened.'; Wait-Enter; exit 1 }
    # The console program prints the version; the editor program prints nothing.
    $console = $godot -replace '\.exe$', '_console.exe'
    if (Test-Path -LiteralPath $console -PathType Leaf) {
        $version = (& $console --version 2>$null | Select-Object -First 1)
        if ($version -notlike '4.7.2.stable*') {
            Write-Host "That Godot is version $version; this project needs 4.7.2 stable (docs/development.md)." -ForegroundColor Yellow
            if ((Read-Host 'Use it anyway? (y/n)') -notmatch '^[yY]') { Wait-Enter; exit 1 }
        }
    }
    Set-Content -LiteralPath $pathFile -Value $godot
    Write-Host "Saved in tools\godot_path.local.txt. Delete that file to pick again."
}

if (@(Get-ProjectGodot $root | Where-Object { $_.Answer -eq 'yes' }).Count -gt 0) {
    Write-Host 'Godot already has this project open.' -ForegroundColor Yellow
    Wait-Enter
    exit 0
}

Write-Host 'Bringing in news from GitHub...'
$before = (git -C $root rev-parse HEAD)
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools\news_inbox\pull.ps1') -Opening
$pulled = $LASTEXITCODE
if ($pulled -ne 0) {
    Write-Host ''
    Write-Host 'pull.ps1 stopped (see above). Opening Godot now means working without those changes.' -ForegroundColor Yellow
    if ((Read-Host 'Open Godot anyway? (y/n)') -notmatch '^[yY]') { exit 1 }
}

Start-Process -FilePath $godot -ArgumentList @('--editor', '--path', "`"$root`"")
Write-Host 'Opening Godot.'
# Keep the list of what arrived on screen until it has been read.
if ((git -C $root rev-parse HEAD) -ne $before) { Wait-Enter } else { Start-Sleep -Seconds 2 }

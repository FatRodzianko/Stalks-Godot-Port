# Pulls news written from a phone (decisions.md D356) into this folder.
#
#     powershell -ExecutionPolicy Bypass -File .\tools\news_inbox\pull.ps1
#
# Why a script and not a plain `git pull`:
# - It refuses while Godot has this project open. The editor reloads a changed
#   news book in place and silently drops unsaved edits to it, and the News
#   Flow tab can save its stale copy over the pulled lines (docs/development.md,
#   "Writing news from a phone"). A Godot with another project open does not
#   stop it (godot_processes.ps1, D362).
# - It stops, changing nothing, when git cannot merge cleanly, and says why.
# - It lists the lines that arrived.
#
# tools/open_project.ps1 runs this before it opens the editor, with -Opening,
# which only leaves out the closing advice to open Godot again.

param([switch]$Opening)

# Not 'Stop': Windows PowerShell 5.1 then stops the script at the first line
# git writes to stderr, before this script can say what went wrong. Every git
# call below checks $LASTEXITCODE instead.
$ErrorActionPreference = 'Continue'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
Set-Location $root

. (Join-Path $PSScriptRoot 'godot_processes.ps1')
$open = @(Get-ProjectGodot $root.Path)
if ($open | Where-Object { $_.Answer -eq 'yes' }) {
    Write-Host 'Godot has this project open. Save your work in the editor, close it, then run this again.' -ForegroundColor Yellow
    exit 1
}
if ($open.Count -gt 0) {
    Write-Host 'A Godot is running, and this cannot tell which project it has open. Close it, then run this again:' -ForegroundColor Yellow
    $open | ForEach-Object { Write-Host "  process $($_.Id): $($_.CommandLine)" }
    exit 1
}

$branch = (git rev-parse --abbrev-ref HEAD).Trim()
if ($branch -ne 'main') {
    Write-Host "This folder is on branch '$branch', not main. Switch to main first." -ForegroundColor Yellow
    exit 1
}

$inboxChanges = git status --porcelain -- src/data/news/news_inbox.tres
if ($inboxChanges) {
    Write-Host 'src/data/news/news_inbox.tres has changes here that are not committed (File away, perhaps).' -ForegroundColor Yellow
    Write-Host 'Commit them first, then run this again.' -ForegroundColor Yellow
    exit 1
}

git fetch --quiet origin
if ($LASTEXITCODE -ne 0) { Write-Host 'Could not reach GitHub.' -ForegroundColor Red; exit 1 }

$incoming = @(git log --format='%s' HEAD..origin/main)
if ($incoming.Count -eq 0) {
    Write-Host 'Already up to date. Nothing new from GitHub.'
    exit 0
}

# The workflow's commits are checked before anything is merged (D358): each
# may change news and chat books only, and add no section but a news block or a script
# from src/data/. Godot loads these files when the project opens, and a
# GDScript section in one would run. Commits of your own are not checked.
$safeHeader = '^\+\[(sub_resource type="Resource" id="[A-Za-z0-9_-]+"|ext_resource type="Script" uid="uid://[a-z0-9]+" path="res://src/data/[a-z_]+\.gd" id="[A-Za-z0-9_]+")\]$'
$suspect = @()
foreach ($sha in @(git log --format='%H' --author='github-actions\[bot\]' HEAD..origin/main)) {
    foreach ($file in @(git diff-tree --no-commit-id --name-only -r $sha)) {
        if ($file -notmatch '^src/data/(news|chat)/[a-z_]+\.tres$') { $suspect += "$($sha.Substring(0, 7)) changes $file" }
    }
    foreach ($line in @(git show --format= -U0 $sha)) {
        if ($line -match '^\+\[' -and $line -notmatch $safeHeader) { $suspect += "$($sha.Substring(0, 7)) adds $line" }
    }
}
if ($suspect.Count -gt 0) {
    Write-Host 'Stopped: a commit from the news workflow holds something that is not news or chat:' -ForegroundColor Red
    $suspect | ForEach-Object { Write-Host "  $_" }
    Write-Host 'Nothing was changed. Do not open the project until this is understood (docs/development.md, "Writing news from a phone").'
    exit 1
}

$before = (git rev-parse HEAD).Trim()
git merge --ff-only --quiet origin/main 2>$null
if ($LASTEXITCODE -ne 0) {
    # Local commits not on GitHub yet: a normal merge.
    $output = git merge --no-edit origin/main 2>&1
    if ($LASTEXITCODE -ne 0) {
        $conflicted = @(git diff --name-only --diff-filter=U)
        if ($conflicted.Count -gt 0) {
            git merge --abort
            Write-Host 'Stopped: these files changed both here and on GitHub, so git cannot merge them by itself:' -ForegroundColor Red
            foreach ($file in $conflicted) {
                Write-Host "  $file"
                # The phone's commits list each line they wrote as "<id> (<book>)" (D360).
                $book = Split-Path $file -Leaf
                $lines = @(git log --format='%b' HEAD..origin/main -- $file | Where-Object { $_ -like "* ($book)" })
                $lines | Sort-Object -Unique | ForEach-Object { Write-Host "    from the phone: $_" }
            }
            Write-Host 'Nothing was changed. See docs/development.md, "When pull.ps1 stops on a clash".'
        } else {
            Write-Host 'Stopped: git would overwrite changes here that are not committed:' -ForegroundColor Red
            $output | Where-Object { $_ -match '^\s+\S' } | ForEach-Object { Write-Host "  $_" }
            Write-Host 'Commit your work on those files, then run this again.'
            Write-Host 'Nothing was changed.'
        }
        exit 1
    }
}

Write-Host 'Pulled from GitHub:' -ForegroundColor Green
foreach ($sha in @(git log --format='%H' "$before..HEAD" --no-merges)) {
    Write-Host "  $(git log -1 --format='%s' $sha)"
    git log -1 --format='%b' $sha | Where-Object { $_ } | ForEach-Object { Write-Host "    $_" }
}
if (-not $Opening) { Write-Host 'Open the project in Godot again.' }
Write-Host 'New news lines are in src/data/news/news_inbox.tres until you File away; chat replies and edited lines are in their own books.'
exit 0

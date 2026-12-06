# Finds the Godot processes that have this project open (decisions.md D362).
# Dot-sourced by pull.ps1 and tools/open_project.ps1; defines functions only.
#
# Windows keeps each process's command line, and a Godot editor always names
# the project it opened there: the project manager starts it as
# `--path "<folder>" --editor`, and a double-clicked project.godot is passed
# as a path. So a Godot running some other project, or the project manager
# itself, can be told apart from one that has this project open, and only the
# last stops pull.ps1.
#
# A command line that gives no folder at all, or a relative one (`--path .`),
# depends on the folder Godot was started in, which Windows does not report.
# Those count as "unknown", and pull.ps1 treats unknown as open: being wrong
# that way costs a closed window, the other way an editor that silently drops
# unsaved news (docs/development.md, "Writing news from a phone").

# 'yes', 'no' or 'unknown': whether a Godot started with $CommandLine has the
# project in $Root open. $Root is a full folder path, with no trailing slash.
function Test-GodotCommandLine([string]$CommandLine, [string]$Root) {
    if ([string]::IsNullOrWhiteSpace($CommandLine)) { return 'unknown' }
    $line = $CommandLine.Replace('/', '\')
    $rootPattern = [regex]::Escape($Root.Replace('/', '\').TrimEnd('\'))
    # The folder itself or its project.godot, ending where the argument ends,
    # so a folder inside it (a worktree, say) is not mistaken for it.
    if ($line -match "(?i)$rootPattern(\\project\.godot)?\\?(?=`"|\s|$)") { return 'yes' }

    # Everything after the program's own path.
    $arguments = ($line -replace '^\s*("[^"]*"|\S+)', '').Trim()
    $paths = @()
    foreach ($match in [regex]::Matches($arguments, '(?i)--path\s+("([^"]*)"|(\S+))')) {
        $paths += $match.Groups[2].Value + $match.Groups[3].Value
    }
    foreach ($match in [regex]::Matches($arguments, '(?i)("([^"]*project\.godot)"|(\S*project\.godot))')) {
        $paths += $match.Groups[2].Value + $match.Groups[3].Value
    }
    if ($paths.Count -gt 0) {
        foreach ($path in $paths) {
            if ($path -notmatch '^([A-Za-z]:\\|\\\\)') { return 'unknown' }
        }
        return 'no'
    }
    # No project named: the project manager, unless started in a project folder.
    if ($arguments -eq '' -or $arguments -match '^(-p|--project-manager)$') { return 'no' }
    return 'unknown'
}

# The running Godot processes that have $Root open, or may have: each with
# Id, Answer ('yes' or 'unknown') and CommandLine.
function Get-ProjectGodot([string]$Root) {
    $found = @()
    foreach ($process in @(Get-CimInstance Win32_Process -Filter "Name LIKE 'Godot%'" -ErrorAction SilentlyContinue)) {
        $answer = Test-GodotCommandLine $process.CommandLine $Root
        if ($answer -ne 'no') {
            $found += [pscustomobject]@{ Id = $process.ProcessId; Answer = $answer; CommandLine = $process.CommandLine }
        }
    }
    return $found
}

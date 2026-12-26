<#
.SYNOPSIS
    Makes a release build of the game and uploads it to Steam, asking before
    it deletes anything and again before it uploads anything.

.DESCRIPTION
    Runs these steps in order. Any failure stops the script.

      1. Checks everything that can be checked without changing anything: the
         arguments, Godot, the export preset, the soundtrack, steamcmd, and
         that no Godot editor has the project open.
      2. Has Godot import the project, which finds broken files early.
      3. If the content root is not empty, lists every file in it and asks
         before emptying it. The files go to the Recycle Bin.
      4. Exports the "Windows Release" preset and checks the result.
      5. Writes steamcmd's two build scripts (.vdf) and shows what is about
         to be uploaded, and where.
      6. Only if you type yes, runs steamcmd.

    THE PASSWORD. There is no password parameter, on purpose: PowerShell keeps
    the commands you type in a history file. steamcmd asks for the password
    and the Steam Guard code itself, in this window. Valve's documentation
    says to log in that way once, and that later runs need only the user name,
    because steamcmd keeps a login token on this computer.

    See docs/publishing.md for the one-time setup and what to do afterwards.

.PARAMETER ContentRoot
    The folder the build is made in and uploaded from. Default: stalks-release,
    beside the project folder.

.PARAMETER SteamUser
    The Steamworks account name steamcmd logs in with. Asked for if left out.
    Never saved by this script.

.PARAMETER Description
    The text shown beside the build on the partner site. Only you see it.
    Default: the version, the git commit and the time.

.PARAMETER AppId
    The Steam App ID to upload to. Default: 1821800. This changes only the
    upload: the game itself always tells Steam it is 1821800.

.PARAMETER DepotId
    The depot to upload into. Default: 1821801, the Windows depot.

.PARAMETER Branch
    The Steam branch that gets the build as soon as it is uploaded.
    Default: testing. "default" is what every owner of the game gets, so it is
    refused unless -AllowDefaultBranch is also given.

.PARAMETER AllowDefaultBranch
    Allows "-Branch default". Valve does not let an upload set the default
    branch live, so the build is uploaded and set live nowhere. You then set
    it live by hand on the partner site.

.PARAMETER BuildOnly
    Stops after the build is made and checked. Needs no Steam account and
    never runs steamcmd.

.PARAMETER UploadOnly
    Uploads the build already in the content root. Deletes and builds nothing.

.PARAMETER GodotPath
    The Godot program to use for this run. Without it, the one remembered in
    tools\godot_path.local.txt is used; if there is none, a window asks once.

.PARAMETER SteamCmdPath
    The steamcmd program to use for this run. Without it, the one remembered
    in tools\steamcmd_path.local.txt is used; if there is none, a window asks
    once. It is in the Steamworks SDK: tools\ContentBuilder\builder.

.EXAMPLE
    .\tools\build_release.ps1 -BuildOnly

    Makes and checks a build. Uploads nothing.

.EXAMPLE
    .\tools\build_release.ps1

    A normal release to the testing branch.

.EXAMPLE
    .\tools\build_release.ps1 -UploadOnly -Description "1.0.2 second try"

    Uploads the build made earlier.
#>
[CmdletBinding()]
param(
    [string] $ContentRoot = "$PSScriptRoot\..\..\stalks-release",
    [string] $SteamUser,
    [string] $Description,
    [ValidateRange(1, 2147483647)] [int] $AppId = 1821800,
    [ValidateRange(1, 2147483647)] [int] $DepotId = 1821801,
    [string] $Branch = 'testing',
    [switch] $AllowDefaultBranch,
    [switch] $BuildOnly,
    [switch] $UploadOnly,
    [string] $GodotPath,
    [string] $SteamCmdPath
)

# Keep this file plain ASCII. Windows PowerShell 5.1 misreads anything else.

$ErrorActionPreference = 'Stop'

$PresetName = 'Windows Release'
$GodotVersion = '4.7.2.stable'
$GameAppId = 1821800   # SteamService.APP_ID
$ExeName = 'StalksStalksStalks.exe'
$PckName = 'StalksStalksStalks.pck'
# Everything a release build holds, and nothing else (docs/publishing.md).
$BuildFiles = @(
    $ExeName,
    $PckName,
    'THIRD_PARTY_LICENSES.txt',
    'libgodotsteam.windows.template_release.x86_64.dll',
    'steam_api64.dll'
)
# Files another build of this game may have left behind.
$OldBuildFiles = $BuildFiles + @(
    'StalksStalksStalks.console.exe',
    'libgodotsteam.windows.template_debug.x86_64.dll',
    'steam_appid.txt'
)
# What the preset must leave out of the game (docs/exporting.md, section 2.2).
$MustExclude = @(
    'tools/*', 'tests/*', 'addons/gut/*', 'addons/news_flow_chart/*',
    'addons/license_export/*', 'audio-auditions/*', 'reference-images/*',
    'steam-store-images/*', '.gutconfig.json', 'steam_appid.txt'
)
# Godot prints these when it closes after a good export. Nothing else that
# says ERROR is accepted.
$HarmlessErrors = 'leaked at exit|resources still in use at exit'

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $PSScriptRoot 'news_inbox\godot_processes.ps1')


# ---- Messages ---------------------------------------------------------------

function Stop-Release([string] $Message) {
    Write-Host ''
    Write-Host "STOPPED: $Message" -ForegroundColor Red
    exit 1
}

function Write-Step([string] $Text) {
    Write-Host ''
    Write-Host "== $Text" -ForegroundColor Cyan
}

function Write-Detail([string] $Label, [string] $Value) {
    Write-Host ('  {0,-14} {1}' -f $Label, $Value)
}

function Write-Caution([string] $Text) {
    Write-Host "  WARNING: $Text" -ForegroundColor Yellow
}

# True only when exactly $Word was typed. Enter alone is a no.
function Confirm-Typed([string] $Question, [string] $Word) {
    Write-Host ''
    $answer = Read-Host "$Question Type $Word to go ahead, or press Enter to stop"
    return ("$answer".Trim() -eq $Word)
}


# ---- Running programs -------------------------------------------------------

# Runs a program and returns its output lines, with $LASTEXITCODE set. Windows
# PowerShell turns a program's error output into a script failure while
# ErrorActionPreference is Stop, so it is relaxed here only.
function Get-ProgramOutput([string] $Program, [string[]] $Arguments) {
    $ErrorActionPreference = 'Continue'
    & $Program @Arguments 2>&1 | ForEach-Object { "$_" }
}

# Runs Godot on this project and stops the script if it failed. Its exit code
# alone does not prove an export worked, so its output is read as well.
function Invoke-Godot([string] $What, [string[]] $Arguments, [string] $LogPath) {
    $output = @(Get-ProgramOutput $godot (@('--headless', '--path', $projectRoot) + $Arguments))
    $exitCode = $LASTEXITCODE
    # Color codes would hide the word ERROR at the start of a line.
    $output = @($output | ForEach-Object { $_ -replace '\x1b\[[0-9;]*m', '' })
    $errors = @($output | Where-Object { $_ -match '^\s*(SCRIPT |USER |SHADER )?ERROR:|Parse Error' -and $_ -notmatch $HarmlessErrors })
    if ($exitCode -eq 0 -and $errors.Count -eq 0) { return }

    [IO.File]::WriteAllLines($LogPath, [string[]] $output)
    $errors | Select-Object -First 15 | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
    Stop-Release "$What failed (Godot's exit code was $exitCode). Everything Godot printed is in $LogPath"
}

function Get-GitText([string[]] $Arguments) {
    $text = @(Get-ProgramOutput 'git' (@('-C', $projectRoot) + $Arguments))
    if ($LASTEXITCODE -ne 0) { return $null }
    return ($text -join "`n")
}


# ---- Finding Godot and steamcmd ---------------------------------------------

# A program's path: the one given, else the one remembered in $MemoryFile,
# else picked in a window and remembered. Where programs are belongs to one
# computer, so both memory files are gitignored (decisions.md D362, D459).
function Find-Program([string] $Name, [string] $Given, [string] $Parameter, [string] $MemoryFile, [string] $Filter, [string] $Hint) {
    if ($Given) {
        if (-not (Test-Path -LiteralPath $Given -PathType Leaf)) { Stop-Release "$Name is not at $Given (given with $Parameter)." }
        return (Resolve-Path -LiteralPath $Given).ProviderPath
    }
    if (Test-Path -LiteralPath $MemoryFile) {
        $remembered = "$(Get-Content -LiteralPath $MemoryFile -TotalCount 1)".Trim()
        if ($remembered -and (Test-Path -LiteralPath $remembered -PathType Leaf)) { return $remembered }
        Write-Host "  $Name is no longer at the place remembered in $MemoryFile." -ForegroundColor Yellow
    }
    if ([Console]::IsInputRedirected) { Stop-Release "$Name was not found. Give its path with $Parameter. $Hint" }

    Write-Host "  Where is $Name? Pick it in the window that opens. $Hint"
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = "Pick $Name"
    $dialog.Filter = $Filter
    # Owned by a topmost form, so the window does not open behind this one.
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    $picked = $dialog.ShowDialog($owner)
    $owner.Dispose()
    if ($picked -ne [System.Windows.Forms.DialogResult]::OK) { Stop-Release "No $Name was picked. $Hint" }
    Set-Content -LiteralPath $MemoryFile -Value $dialog.FileName -Encoding UTF8
    Write-Host "  Remembered in $MemoryFile. Delete that file to pick again."
    return $dialog.FileName
}

# The Godot that prints what it does. The plain program prints nothing.
function Find-Godot {
    $found = Find-Program 'Godot' $GodotPath '-GodotPath' (Join-Path $PSScriptRoot 'godot_path.local.txt') `
        'Godot (Godot*.exe)|Godot*.exe' 'docs/development.md says where to get it.'
    if ($found -match '\.exe$' -and $found -notmatch '_console\.exe$') {
        $found = $found -replace '\.exe$', '_console.exe'
        if (-not (Test-Path -LiteralPath $found -PathType Leaf)) {
            Stop-Release "The Godot program that prints its messages is missing: $found. It comes in the same download as Godot."
        }
    }
    $version = "$(Get-ProgramOutput $found @('--version') | Select-Object -First 1)"
    if ($version -notlike "$GodotVersion*") {
        Stop-Release "$found is Godot '$version'. This project needs $GodotVersion (docs/development.md)."
    }
    return $found
}


# ---- Checks that change nothing ---------------------------------------------

function Test-Inside([string] $Inner, [string] $Outer) {
    $innerPath = $Inner.TrimEnd('\') + '\'
    $outerPath = $Outer.TrimEnd('\') + '\'
    return $innerPath.StartsWith($outerPath, [StringComparison]::OrdinalIgnoreCase)
}

# The content root's full path, or a stop if emptying it could do harm.
function Get-SafeContentRoot([string] $Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { Stop-Release 'The content root is blank.' }
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $full = [IO.Path]::GetFullPath($full).TrimEnd('\')
    if ($full -eq [IO.Path]::GetPathRoot($full).TrimEnd('\')) { Stop-Release "The content root cannot be a whole drive: $full" }

    # The project folder, and the main one when this is a git worktree.
    $projects = @($projectRoot)
    $gitFolder = Get-GitText @('rev-parse', '--path-format=absolute', '--git-common-dir')
    if ($gitFolder) { $projects += (Split-Path -Parent ($gitFolder.Replace('/', '\'))) }
    foreach ($project in $projects) {
        if ((Test-Inside $full $project) -or (Test-Inside $project $full)) {
            Stop-Release "The content root cannot be the project folder, inside it, or a folder that holds it: $full"
        }
    }

    # Folders that must not be emptied, or any folder holding one of them.
    $kept = @($env:USERPROFILE, $env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:APPDATA, $env:LOCALAPPDATA)
    $kept += @('Desktop', 'MyDocuments', 'MyMusic', 'MyPictures', 'MyVideos') | ForEach-Object { [Environment]::GetFolderPath($_) }
    $kept += Join-Path $env:USERPROFILE 'Downloads'
    foreach ($folder in @($kept | Where-Object { $_ })) {
        if (Test-Inside $folder $full) { Stop-Release "The content root cannot be $full, because it is or holds $folder" }
    }
    # Nor anywhere inside Windows or the installed programs.
    foreach ($folder in @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }) {
        if (Test-Inside $full $folder) { Stop-Release "The content root cannot be inside $folder" }
    }

    if (Test-Path -LiteralPath $full) {
        $item = Get-Item -LiteralPath $full -Force
        if (-not $item.PSIsContainer) { Stop-Release "The content root is a file, not a folder: $full" }
        if ($item.LinkType) { Stop-Release "The content root is a link to another folder. Name the real folder instead: $full" }
    }
    elseif ($UploadOnly) { Stop-Release "There is no folder to upload: $full" }
    return $full
}

# These go into a .vdf file between double quotes, where a quote or a
# backslash would end the text early or change what follows.
function Assert-VdfText([string] $Name, [string] $Text) {
    if ($Text -match '["\\\x00-\x1f]') {
        Stop-Release "$Name cannot contain a double quote, a backslash or a line break. Single quotes are fine."
    }
}

function Assert-Preset {
    $file = Join-Path $projectRoot 'export_presets.cfg'
    if (-not (Test-Path -LiteralPath $file)) {
        Stop-Release 'This project folder has no export_presets.cfg. docs/exporting.md, section 2.6, says how to make the preset.'
    }
    $section = [regex]::Split((Get-Content -LiteralPath $file -Raw -Encoding UTF8), '(?m)^(?=\[preset\.\d+\]\s*$)') |
        Where-Object { $_ -match "(?m)^name=`"$([regex]::Escape($PresetName))`"\s*$" } | Select-Object -First 1
    if (-not $section) {
        Stop-Release "There is no export preset named '$PresetName'. docs/exporting.md, section 2.6, says how to make it."
    }
    $excluded = @([regex]::Match($section, '(?m)^exclude_filter="([^"]*)"').Groups[1].Value -split ',' | ForEach-Object { $_.Trim() })
    $missing = @($MustExclude | Where-Object { $excluded -notcontains $_ })
    if ($missing.Count -gt 0) {
        Stop-Release "The '$PresetName' preset would pack files players must not get. Add these to its 'Filters to exclude' (docs/exporting.md, section 2.2): $($missing -join ', ')"
    }
    $template = Join-Path $env:APPDATA "Godot\export_templates\$GodotVersion\windows_release_x86_64.exe"
    if (-not (Test-Path -LiteralPath $template)) {
        Stop-Release "Godot's export templates are not installed: $template. See docs/exporting.md, section 1."
    }
}

# The soundtrack is not in git, and a build without it has no music and says
# nothing about it. Returns the tracks' total size.
function Get-SoundtrackSize {
    $catalog = Get-Content -LiteralPath (Join-Path $projectRoot 'assets\audio\soundtrack_catalog.tres') -Raw -Encoding UTF8
    $list = [regex]::Match($catalog, '(?s)track_ids = Array\[String\]\(\[(.*?)\]\)').Groups[1].Value
    $names = @([regex]::Matches($list, '"((?:[^"\\]|\\.)*)"') | ForEach-Object { $_.Groups[1].Value -replace '\\(.)', '$1' })
    if ($names.Count -eq 0) { Stop-Release 'No track names could be read from assets/audio/soundtrack_catalog.tres.' }

    $folder = Join-Path $projectRoot 'assets\audio\soundtracks'
    $total = [long] 0
    $missing = @()
    foreach ($name in $names) {
        $track = Get-Item -LiteralPath (Join-Path $folder $name) -Force -ErrorAction SilentlyContinue
        if ($null -eq $track -or $track.Length -eq 0) { $missing += $name } else { $total += $track.Length }
    }
    if ($missing.Count -gt 0) {
        $missing | ForEach-Object { Write-Host "  missing: $_" -ForegroundColor Yellow }
        Stop-Release "$($missing.Count) of $($names.Count) soundtrack files are missing or empty in $folder. The build would ship without them."
    }
    Write-Detail 'Soundtrack' "all $($names.Count) tracks present"
    return $total
}

# An open editor holds the Steam plugin's library, and the export then fails.
function Assert-NoEditor {
    $running = @(Get-ProjectGodot $projectRoot)
    if (@($running | Where-Object { $_.Answer -eq 'yes' }).Count -gt 0) {
        Stop-Release 'Godot has this project open. Save your work, close every Godot window for it, and run this again.'
    }
    if ($running.Count -gt 0) {
        Write-Caution 'A Godot is running that may have this project open. If the export fails, close it and try again.'
    }
}


# ---- The content root -------------------------------------------------------

function Write-FileList([object[]] $Files, [string] $Root) {
    foreach ($file in $Files) {
        $name = $file.FullName.Substring($Root.Length + 1)
        Write-Host ('  {0,15:N0} bytes  {1:yyyy-MM-dd HH:mm}  {2}' -f $file.Length, $file.LastWriteTime, $name)
    }
}

# Lists what is in the content root, asks, and sends it to the Recycle Bin.
function Clear-ContentRoot {
    if (-not (Test-Path -LiteralPath $root)) {
        New-Item -ItemType Directory -Path $root | Out-Null
        Write-Host "  Made the folder $root"
        return
    }
    $top = @(Get-ChildItem -LiteralPath $root -Force)
    if ($top.Count -eq 0) { Write-Host "  Already empty: $root"; return }

    $everything = @(Get-ChildItem -LiteralPath $root -Force -Recurse)
    $links = @($everything | Where-Object { $_.LinkType -eq 'Junction' -or $_.LinkType -eq 'SymbolicLink' })
    if ($links.Count -gt 0) { Stop-Release "The content root holds a link to somewhere else, so it was not touched: $($links[0].FullName)" }
    $files = @($everything | Where-Object { -not $_.PSIsContainer })
    $folders = @($everything | Where-Object { $_.PSIsContainer })
    foreach ($file in $files) {
        try { [IO.File]::Open($file.FullName, 'Open', 'ReadWrite', 'None').Dispose() }
        catch [UnauthorizedAccessException] { }   # Read-only, not in use.
        catch { Stop-Release "A file is in use, so nothing was deleted: $($file.FullName). If the game is running from there, close it." }
    }

    Write-Host '  This folder is not empty:'
    Write-Host "  $root" -ForegroundColor Yellow
    Write-Host ''
    Write-FileList $files $root
    $folders | ForEach-Object { Write-Host "  (folder)  $($_.FullName.Substring($root.Length + 1))" }
    Write-Host ''
    Write-Host "  $($files.Count) files and $($folders.Count) folders. They go to the Recycle Bin. Windows deletes"
    Write-Host '  them for good instead if the bin is turned off, too small, or the drive has none.'

    $word = 'yes'
    $strange = @($top | Where-Object { $_.PSIsContainer -or $OldBuildFiles -notcontains $_.Name })
    if ($strange.Count -gt 0) {
        Write-Host ''
        Write-Caution 'THIS FOLDER HOLDS THINGS THAT ARE NOT PART OF A BUILD OF THIS GAME:'
        $strange | ForEach-Object { Write-Host "    $($_.Name)" -ForegroundColor Yellow }
        Write-Host '  Check that this is the right folder.' -ForegroundColor Yellow
        $word = 'delete everything'
    }
    if (-not (Confirm-Typed "Delete everything in $($root)?" $word)) { Stop-Release 'You did not confirm. Nothing was deleted.' }

    Add-Type -AssemblyName Microsoft.VisualBasic
    foreach ($item in $top) {
        try {
            if ($item.PSIsContainer) {
                [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($item.FullName, 'OnlyErrorDialogs', 'SendToRecycleBin')
            }
            else {
                [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($item.FullName, 'OnlyErrorDialogs', 'SendToRecycleBin')
            }
        }
        catch { Stop-Release "Could not delete $($item.FullName): $($_.Exception.Message). Files before it in the list are already in the Recycle Bin." }
    }
    if (@(Get-ChildItem -LiteralPath $root -Force).Count -gt 0) { Stop-Release "The folder is still not empty: $root" }
    Write-Host '  Emptied.'
}

# Stops unless the content root holds exactly one whole release build.
# $NewerThan: when the export started, or nothing for a build made earlier.
function Assert-Build($NewerThan) {
    $found = @(Get-ChildItem -LiteralPath $root -Force -Recurse | Where-Object { -not $_.PSIsContainer })
    foreach ($name in $BuildFiles) {
        $file = $found | Where-Object { $_.FullName -eq (Join-Path $root $name) }
        if (-not $file) { Stop-Release "The build is not complete. $name is missing from $root" }
        if ($file.Length -eq 0) { Stop-Release "The build is not complete. $name is empty in $root" }
        if ($NewerThan -and $file.LastWriteTime -lt $NewerThan) { Stop-Release "$name in $root was not written by this export." }
    }
    $extra = @($found | Where-Object { $BuildFiles -notcontains $_.FullName.Substring($root.Length + 1) })
    if ($extra.Count -gt 0) {
        Stop-Release "The build folder holds files that must not be uploaded: $(($extra | ForEach-Object { $_.Name }) -join ', ')"
    }
}

# The export writes config/version into the .exe, as four numbers.
function Get-BuiltVersion {
    return "$((Get-Item -LiteralPath (Join-Path $root $ExeName)).VersionInfo.FileVersion)" -replace '^(\d+\.\d+\.\d+)\.0$', '$1'
}

function New-Build {
    Write-Step 'Making the release build'
    # Godot keeps converted copies here and can reuse an out-of-date one
    # (decisions.md D257). It makes them again; nothing else uses them.
    $cache = Join-Path $projectRoot '.godot\exported'
    if (Test-Path -LiteralPath $cache) { Remove-Item -LiteralPath $cache -Recurse -Force }

    # Two seconds of slack, because some drives round file times.
    $exportStarted = (Get-Date).AddSeconds(-2)
    # The path is always given: the one saved in the preset may be another folder.
    Invoke-Godot 'The export' @('--export-release', $PresetName, (Join-Path $root $ExeName)) $godotLog
    Assert-Build $exportStarted
    if ((Get-Item -LiteralPath (Join-Path $root $PckName)).Length -lt $soundtrackSize) {
        Stop-Release "$PckName is smaller than the soundtrack alone, so the music is not in it."
    }
    if ((Get-BuiltVersion) -ne $version) {
        Stop-Release "The .exe says it is version '$(Get-BuiltVersion)', but project.godot says '$version'."
    }
    Write-Host "  Built and checked version $version in $root"
    Write-FileList @(Get-ChildItem -LiteralPath $root -Force) $root
}


# ---- Steam ------------------------------------------------------------------

# Written without a byte order mark, which PowerShell 5.1 would add.
function Write-Vdf([string] $Path, [string] $Text) {
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
    Write-Host "  Wrote $Path"
}

# A second depot, for another system, would be one more line under "depots"
# and one more depot script.
function Write-BuildScripts {
    # Valve: "the 'default' branch can not be set live automatically".
    $setLive = if ($Branch -eq 'default') { '' } else { $Branch }
    Write-Vdf $appScript @"
"appbuild"
{
	"appid" "$AppId"
	"desc" "$Description"
	"buildoutput" "$logFolder"
	"contentroot" "$root"
	"setlive" "$setLive"
	"preview" "0"
	"local" ""

	"depots"
	{
		"$DepotId" "$depotScript"
	}
}
"@
    Write-Vdf $depotScript @"
"DepotBuildConfig"
{
	"DepotID" "$DepotId"
	"contentroot" "$root"

	"FileMapping"
	{
		"LocalPath" "*"
		"DepotPath" "."
		"recursive" "1"
	}

	"FileExclusion" "steam_appid.txt"
	"FileExclusion" "*.pdb"
}
"@
}

function Write-GitDetails {
    $commit = Get-GitText @('log', '-1', '--format=%h  %s')
    if (-not $commit) { Write-Detail 'Git commit' 'unknown (git did not answer)'; return }
    Write-Detail 'Git commit' $commit
    $status = @((Get-GitText @('status', '--porcelain')) -split "`n" | Where-Object { $_ })
    $untracked = @($status | Where-Object { $_ -like '`?`?*' }).Count
    if ($status.Count -eq 0) { Write-Detail 'Uncommitted' 'nothing' }
    else { Write-Detail 'Uncommitted' "$($status.Count - $untracked) changed files, $untracked files git does not track" }
    $ahead = Get-GitText @('rev-list', '--count', '@{upstream}..HEAD')
    if ($null -eq $ahead) { Write-Detail 'Unpushed' 'unknown (this branch is not on GitHub)' }
    else { Write-Detail 'Unpushed' "$ahead commits, going by the last time this computer talked to GitHub" }
}

function Write-UploadSummary {
    Write-Step 'About to upload to Steam'
    Write-Detail 'Steam account' $SteamUser
    Write-Detail 'App ID' $AppId
    Write-Detail 'Depot ID' $DepotId
    Write-Detail 'Branch' $Branch
    Write-Detail 'Description' $Description
    Write-Detail 'Content root' $root
    Write-Detail 'Game version' (Get-BuiltVersion)
    Write-GitDetails
    Write-Host ''
    Write-FileList @(Get-ChildItem -LiteralPath $root -Force) $root
    Write-Host ''
    if ($Branch -eq 'default') {
        Write-Caution 'Steam does not let an upload go live on default. This build will be live nowhere until you set it on the partner site.'
    }
    else { Write-Host "  Everybody on the '$Branch' branch gets this build as soon as it is uploaded." }
    if ($AppId -ne $GameAppId) { Write-Caution "The game itself still tells Steam it is app $GameAppId." }
    if ($UploadOnly) {
        Write-Caution 'This build was made earlier. The git lines describe the project now, not what was built.'
        if ((Get-BuiltVersion) -ne $version) { Write-Caution "The build is version $(Get-BuiltVersion), but project.godot now says $version." }
    }
    Write-Host ''
    Write-Host '  The command this will run:'
    Write-Host "  & `"$steamCmd`" +login $SteamUser +run_app_build `"$appScript`" +quit"
}

# steamcmd owns the window while it runs, so it can ask for the password. Its
# output is therefore not captured; what happened is read from its log files.
function Invoke-SteamCmd {
    Write-Step 'Running steamcmd'
    Write-Host '  If it asks for your password or a Steam Guard code, type it here. This script does not see it.'
    Write-Host ''
    $uploadStarted = (Get-Date).AddSeconds(-2)
    $ErrorActionPreference = 'Continue'
    & $steamCmd '+login' $SteamUser '+run_app_build' $appScript '+quit'
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'

    $logs = @(Get-ChildItem -LiteralPath $logFolder -Filter '*.log' -Recurse | Where-Object { $_.LastWriteTime -ge $uploadStarted })
    $lines = @($logs | ForEach-Object { Get-Content -LiteralPath $_.FullName })
    $errors = @($lines | Where-Object { $_ -match 'ERROR!' })
    # "Successfully finished AppID 1821800 build (BuildID 123)."
    $buildId = [regex]::Match(($lines -join "`n"), '(?i)success[^\n]*BuildID\s*:?\s*(\d+)').Groups[1].Value
    $buildsPage = "https://partner.steamgames.com/apps/builds/$AppId"

    Write-Host ''
    Write-Host "  steamcmd's log files: $logFolder"
    if ($exitCode -ne 0 -or $errors.Count -gt 0) {
        $errors | Select-Object -First 15 | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
        Stop-Release "The upload failed (steamcmd's exit code was $exitCode). The build is still in the content root: fix the cause, then run this again with -UploadOnly."
    }
    if (-not $buildId) {
        Stop-Release "steamcmd reported no error, but its logs show no build number, so the upload is NOT confirmed. Look for the build at $buildsPage"
    }
    Write-Host "  UPLOADED. Steam's build number is $buildId." -ForegroundColor Green
    Write-Host "  See it at $buildsPage"
    if ($Branch -eq 'default') { Write-Host '  It is not live yet. Set it live on the default branch on that page.' -ForegroundColor Yellow }
}


# ---- The run ----------------------------------------------------------------

Write-Step 'Checking everything first. Nothing is changed yet'
if ($BuildOnly -and $UploadOnly) { Stop-Release 'Use -BuildOnly or -UploadOnly, not both.' }
$root = Get-SafeContentRoot $ContentRoot
Write-Detail 'Content root' $root

$versionLine = Select-String -LiteralPath (Join-Path $projectRoot 'project.godot') -Pattern '^config/version="(\d+\.\d+\.\d+)"'
if (-not $versionLine) { Stop-Release 'project.godot has no config/version made of three numbers, like 1.0.2.' }
$version = $versionLine.Matches[0].Groups[1].Value
Write-Detail 'Version' "$version (project.godot)"

$outputFolder = Split-Path -Parent $root
$logFolder = Join-Path $outputFolder 'steam_build_output'
$godotLog = Join-Path $logFolder 'godot_output.txt'
$appScript = Join-Path $outputFolder "app_build_$AppId.vdf"
$depotScript = Join-Path $outputFolder "depot_build_$DepotId.vdf"

if (-not $BuildOnly) {
    if ([string]::IsNullOrWhiteSpace($Branch)) { Stop-Release 'The branch is blank.' }
    $Branch = $Branch.Trim()
    if ($Branch -eq 'default' -and -not $AllowDefaultBranch) {
        Stop-Release "Branch 'default' is what every owner of the game gets. Add -AllowDefaultBranch if that is really what you want."
    }
    Assert-VdfText 'The branch' $Branch
    if ([string]::IsNullOrWhiteSpace($Description)) {
        $made = Get-Date -Format 'yyyy-MM-dd HH:mm'
        $commit = Get-GitText @('rev-parse', '--short', 'HEAD')
        # Which commit an earlier build came from is not known.
        if ($UploadOnly -or -not $commit) { $Description = "$version, uploaded $made" }
        else { $Description = "$version, commit $commit, $made" }
    }
    Assert-VdfText 'The description' $Description

    $steamCmd = Find-Program 'steamcmd' $SteamCmdPath '-SteamCmdPath' (Join-Path $PSScriptRoot 'steamcmd_path.local.txt') `
        'steamcmd (steamcmd.exe)|steamcmd.exe' 'It is steamcmd.exe in the Steamworks SDK, in tools\ContentBuilder\builder (docs/publishing.md, section 2).'
    Write-Detail 'steamcmd' $steamCmd
    if (-not $SteamUser) { $SteamUser = "$(Read-Host '  Steamworks account name (not the password)')" }
    $SteamUser = $SteamUser.Trim()
    if ($SteamUser -notmatch '^[A-Za-z0-9_][A-Za-z0-9_.@-]*$') { Stop-Release 'That is not a Steam account name. It has no spaces or quotes in it.' }
}

if (-not $UploadOnly) {
    $godot = Find-Godot
    Write-Detail 'Godot' $godot
    Assert-Preset
    $soundtrackSize = Get-SoundtrackSize
    Assert-NoEditor
}
if (-not (Test-Path -LiteralPath $logFolder)) { New-Item -ItemType Directory -Path $logFolder -Force | Out-Null }

if ($UploadOnly) { Assert-Build $null }
else {
    Write-Step 'Importing the project (this finds broken files before anything is deleted)'
    Invoke-Godot 'The import' @('--import') $godotLog
    Write-Host '  No errors.'
    Write-Step 'Emptying the content root'
    Clear-ContentRoot
    New-Build
}

if ($BuildOnly) {
    Write-Host ''
    Write-Host "DONE. Nothing was uploaded. To upload this build later, use -UploadOnly." -ForegroundColor Green
    exit 0
}

Write-Step 'Writing the steamcmd build scripts'
Write-BuildScripts
Write-UploadSummary
if (-not (Confirm-Typed 'Upload this to Steam?' 'yes')) {
    Stop-Release 'You did not confirm. Nothing was uploaded. The build is kept: run this again with -UploadOnly to upload it.'
}
Invoke-SteamCmd

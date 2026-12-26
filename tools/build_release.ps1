<#
.SYNOPSIS
    Makes the release build and uploads it to Steam.

.DESCRIPTION
    Two jobs, in this order:

      1. Empties the content root (after listing every file and asking), then
         exports the "Windows Release" preset into it.
      2. Writes the two SteamPipe build scripts (.vdf) to a temporary folder
         and runs steamcmd on them (after showing the details and asking).

    It does nothing with Steam branches. Choosing who gets the build is done
    on the partner site.

    DELETES, permanently:
      - everything in the content root, after a typed yes
      - the temporary folder, stalks-steam-upload in Windows' temporary
        folder, without asking, once an upload has succeeded. It holds only
        the .vdf files and steamcmd's logs and cache.

    After a "no" to uploading, or a failure, the temporary folder is kept.
    However the script ends, it lists any temporary files that are left.

    See docs/publishing.md section 3 and docs/decisions.md D459.

.PARAMETER SteamUser
    The Steam account to upload with. There is no password option: steamcmd
    asks for the password and the Steam Guard code itself when it needs them.

.PARAMETER Description
    The note shown beside the build on the partner site. Players do not see
    it. A double quote (") is changed to a single one ('), because a .vdf file
    uses double quotes to mark where the text ends.

.PARAMETER SteamCmd
    The path of steamcmd.exe, in the Steamworks SDK's
    tools\ContentBuilder\builder folder.

.PARAMETER ContentRoot
    The folder the build is made in and uploaded from. Default: the
    stalks-release folder beside the project folder.

.EXAMPLE
    .\tools\build_release.ps1 -SteamUser my_account -Description "1.0.2" -SteamCmd "D:\sdk\tools\ContentBuilder\builder\steamcmd.exe"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string] $SteamUser,

    [Parameter(Mandatory = $true)]
    [string] $Description,

    [Parameter(Mandatory = $true)]
    [string] $SteamCmd,

    [string] $ContentRoot,

    [int] $AppId = 1821800,

    [int] $DepotId = 1821801
)

$ErrorActionPreference = "Stop"

$Project = Split-Path -Parent $PSScriptRoot
$Description = $Description.Replace('"', "'")

# Set here because Windows PowerShell 5.1 can leave $PSScriptRoot empty while
# the param block above is being read.
if ([string]::IsNullOrEmpty($ContentRoot)) {
    $ContentRoot = Join-Path (Split-Path -Parent $Project) "stalks-release"
}

# The .vdf files go in the temporary folder and steamcmd's own files in a
# folder inside it: steamcmd writes a depot_build_<id>.vdf of its own there,
# which would replace ours if they shared a folder.
$tempDir = Join-Path ([IO.Path]::GetTempPath()) "stalks-steam-upload"
$logDir = Join-Path $tempDir "output"
$appScript = Join-Path $tempDir "app_build_$AppId.vdf"
$depotScript = Join-Path $tempDir "depot_build_$DepotId.vdf"

try {
    # ---- Checks, before anything is deleted ----

    $godot = Get-Command "Godot_v4.7.2-stable_win64_console.exe" -ErrorAction SilentlyContinue
    if ($null -eq $godot) {
        throw "Cannot find Godot_v4.7.2-stable_win64_console.exe. Its folder has to be on PATH. Nothing was deleted."
    }

    if (-not (Test-Path -LiteralPath $SteamCmd -PathType Leaf)) {
        throw "No such file: $SteamCmd. -SteamCmd is the path of steamcmd.exe itself. Nothing was deleted."
    }
    $SteamCmd = (Resolve-Path -LiteralPath $SteamCmd).ProviderPath

    # The music is not in git, and a build made without it says nothing about it.
    if (-not (Test-Path -Path "$Project\assets\audio\soundtracks\*.mp3")) {
        throw "There is no music in $Project\assets\audio\soundtracks. The build would be silent. Nothing was deleted."
    }

    # The full path, whether or not the folder exists yet.
    $ContentRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ContentRoot)
    $ContentRoot = [IO.Path]::GetFullPath($ContentRoot)

    # ---- Empty the content root ----

    New-Item -ItemType Directory -Path $ContentRoot -Force | Out-Null

    $items = @(Get-ChildItem -LiteralPath $ContentRoot -Recurse -Force)
    $files = @($items | Where-Object { -not $_.PSIsContainer })
    $folders = @($items | Where-Object { $_.PSIsContainer })

    if ($items.Count -gt 0) {
        Write-Host ""
        Write-Host "The content root is not empty: $ContentRoot"
        Write-Host "These files will be PERMANENTLY deleted (not sent to the Recycle Bin):"
        $files | ForEach-Object { Write-Host "  $($_.FullName)" }
        if ($folders.Count -gt 0) {
            Write-Host "Subfolders, which will also be removed:"
            $folders | ForEach-Object { Write-Host "  $($_.FullName)" }
        }
        $answer = Read-Host "Type yes to delete them. Anything else stops the script"
        if ($answer -ne "yes") {
            Write-Host "Stopped. Nothing was deleted and nothing was built."
            return
        }

        # Only what was listed is deleted. A folder is removed only once it is
        # empty, so a file that turned up after the list stops the script instead.
        $files | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }
        $folders | Sort-Object { $_.FullName.Length } -Descending |
            ForEach-Object { [IO.Directory]::Delete($_.FullName) }
    }

    # ---- Make the release build ----

    Write-Host ""
    Write-Host "Making the release build in $ContentRoot"
    & $godot.Source --headless --path $Project --export-release "Windows Release" (Join-Path $ContentRoot "StalksStalksStalks.exe")
    if ($LASTEXITCODE -ne 0) {
        throw "The release build failed (Godot's exit code was $LASTEXITCODE). Nothing was uploaded."
    }

    # The export writes all of these itself, the license file included (D455).
    $required = @(
        "StalksStalksStalks.exe",
        "StalksStalksStalks.pck",
        "THIRD_PARTY_LICENSES.txt",
        "libgodotsteam.windows.template_release.x86_64.dll",
        "steam_api64.dll"
    )
    foreach ($name in $required) {
        if (-not (Test-Path -LiteralPath (Join-Path $ContentRoot $name) -PathType Leaf)) {
            throw "The release build is missing $name. Nothing was uploaded."
        }
    }

    # ---- Write the SteamPipe build scripts ----

    New-Item -ItemType Directory -Path $logDir -Force | Out-Null

    $appVdf = @"
"AppBuild"
{
	"AppID" "$AppId"
	"Desc" "$Description"
	"ContentRoot" "$($ContentRoot.TrimEnd('\'))\"
	"BuildOutput" "$logDir\"
	"Depots"
	{
		"$DepotId" "$depotScript"
	}
}
"@

    $depotVdf = @"
"DepotBuild"
{
	"DepotID" "$DepotId"
	"ContentRoot" "$($ContentRoot.TrimEnd('\'))\"
	"FileMapping"
	{
		"LocalPath" "*"
		"DepotPath" "."
		"Recursive" "1"
	}
}
"@

    [IO.File]::WriteAllText($appScript, $appVdf)
    [IO.File]::WriteAllText($depotScript, $depotVdf)

    # ---- Upload ----

    Write-Host ""
    Write-Host "Ready to upload to Steam:"
    Write-Host "  Steam account: $SteamUser"
    Write-Host "  App ID:        $AppId"
    Write-Host "  Depot ID:      $DepotId"
    Write-Host "  Description:   $Description"
    Write-Host "  Content root:  $ContentRoot"
    $answer = Read-Host "Type yes to upload. Anything else stops the script"
    if ($answer -ne "yes") {
        Write-Host "Stopped. Nothing was uploaded. To upload this build later, run:"
        Write-Host ""
        Write-Host "  & `"$SteamCmd`" +login $SteamUser +run_app_build `"$appScript`" +quit"
        return
    }

    # Its output is left alone: capturing it could hide the password prompt. So
    # what happened is read from its exit code and from the log it writes.
    $started = Get-Date
    & $SteamCmd +login $SteamUser +run_app_build $appScript +quit
    if ($LASTEXITCODE -ne 0) {
        throw "steamcmd reported a failure (exit code $LASTEXITCODE). Its messages are above."
    }

    $log = Get-Item -LiteralPath (Join-Path $logDir "app_build_$AppId.log") -ErrorAction SilentlyContinue
    if ($null -eq $log -or $log.LastWriteTime -lt $started -or
        -not (Select-String -LiteralPath $log.FullName -SimpleMatch "Successfully finished" -Quiet)) {
        throw "The upload is NOT confirmed: steamcmd gave no error, but its log does not say it finished. Look for the build on the partner site, under SteamPipe > Builds."
    }

    Write-Host ""
    Write-Host "Uploaded:"
    Select-String -LiteralPath $log.FullName -SimpleMatch "Successfully finished" | ForEach-Object { Write-Host "  $($_.Line)" }
    Remove-Item -LiteralPath $tempDir -Recurse -Force
    Write-Host "The temporary files were deleted: $tempDir"
}
finally {
    # Runs however the script ends, Ctrl+C included.
    $left = @(Get-ChildItem -LiteralPath $tempDir -Recurse -Force -File -ErrorAction SilentlyContinue)
    if ($left.Count -gt 0) {
        Write-Host ""
        Write-Host "Temporary files NOT deleted, in ${tempDir}:"
        $left | ForEach-Object { Write-Host "  $($_.FullName)" }
        Write-Host "The next successful upload deletes them, or you can delete that folder yourself."
    }
}

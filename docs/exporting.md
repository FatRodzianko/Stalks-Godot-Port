# Exporting a build

How to produce a runnable `.exe` to copy to a second computer.

**You usually do not need this.** For testing gameplay, two instances on one
machine or two machines over a direct connection are far faster — see
[development.md §6a and §6b](development.md). Export when you want to test the
*shipped artifact*: Steam with a second account, or what a player actually gets.

---

## 1. One-time: install the export templates

**Already done on the author's machine** (2026-11-15, 4.7.2.stable). This
section is for a fresh machine.

Godot cannot export anything until it has the templates for its exact version.
They are a separate **1.28 GB** download and are strictly version-matched —
4.7.2 templates for a 4.7.2 editor, no exceptions.

**From the editor:**

1. Open the project in the Godot editor.
2. Top menu bar — **Editor** — **Manage Export Templates...**
3. If it says "Templates installed: No", click **Download and Install**.
4. Wait. It is a large download and the editor will look frozen.

**From a terminal**, if you would rather see progress:

```
Invoke-WebRequest -Uri "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz" -OutFile "$env:TEMP\godot-templates.tpz"
```

```
Expand-Archive -Path "$env:TEMP\godot-templates.tpz" -DestinationPath "$env:TEMP\godot-templates" -Force
```

```
Copy-Item "$env:TEMP\godot-templates\templates\*" "$env:APPDATA\Godot\export_templates\4.7.2.stable\" -Recurse -Force
```

The `.tpz` is an ordinary zip whose `templates/` folder contents go into
`%APPDATA%\Godot\export_templates\<version>\`. The version must match the
`version.txt` inside the archive exactly, which is where the folder name comes
from. Delete the download afterwards; it is 1.28 GB and the installed copy is
all that matters.


## 2. What an export preset is

**A preset is a saved recipe for making a build.** Which platform, where to put
the file, what to call it, what to leave out. Unity keeps the equivalent in its
Build Settings window; Godot calls each saved recipe a *preset* and lets you
have several — one for Windows, one for Linux, one for a demo version, and so
on.

A project with no presets cannot be built at all. That is what the export
dialog means when it says **"No presets found."**

### Where it lives

All of them are stored in one plain text file in the project folder:

```
Stalks-Godot-Port/export_presets.cfg
```

You never have to edit it by hand — the dialog writes it — but it is readable
if you are curious, and it is how the setting you click in the dialog actually
persists.

⚠️ **It is gitignored.** Presets are per-machine, so a fresh clone of this
project has none and the export dialog will be empty until somebody makes one.
That is normal, and section 2.3 is how.

### 2.1 Opening it

**Project → Export...** from the top menu bar.

The window has three parts:

- **Left:** the list of presets, with **Add...** above it.
- **Right:** every setting for whichever preset is selected.
- **Bottom:** the buttons that actually build — **Export Project...** is the
  one you want.

If the left list is empty, the right side is blank and the bottom buttons are
grayed out. Nothing is broken; there is just no recipe yet.

### 2.2 The presets this project uses

Two: **Windows Desktop** for everyday builds and **Windows Release** for a
build that goes to players. They are identical except for the output folder.

**Neither is in the repository.** `export_presets.cfg` is gitignored, because
it can carry absolute paths and signing details. A fresh clone has no presets
and must recreate them — 2.3 and 2.6 below say how.

The Windows Desktop settings that were deliberately chosen, rather than left
at their defaults:

| Setting | Value | Why |
|---|---|---|
| **Export Path** | `../stalks-build/StalksStalksStalks.exe` | Where the build is written. Relative, and starting `../` means *the folder next to the project*, so builds never land inside the repository where they could be committed by accident. |
| **Resources → Filters to exclude** | `tools/*, tests/*, addons/gut/*, addons/news_flow_chart/*, addons/license_export/*, audio-auditions/*, reference-images/*, steam-store-images/*, .gutconfig.json, steam_appid.txt` | Leaves the developer tools, the test suite, the News Flow Chart and License Export editor tools and the Steam App ID file out of the finished build. `audio-auditions/` and `reference-images/` are gitignored folders of other people's recordings and photos: Godot packs a gitignored folder like any other, so they must be named here (decisions.md D445). `steam-store-images/` holds the Steam store and library art, which players never need inside the game. Set this on **both** presets. Valve's guidance is that the App ID file should not ship. |
| **Binary Format → Architecture** | `x86_64` | Ordinary 64-bit Windows. |
| **Debug → Export Console Wrapper** | on | Produces a second small `.console.exe` that prints output to a terminal. Useful when something goes wrong on another machine. |

Everything else is Godot's default and has not been thought about.

### 2.3 Making one yourself, from nothing

If the list is empty — a fresh clone, or a new platform:

1. **Project → Export...**
2. Click **Add...** at the top of the left-hand list.
3. Choose **Windows Desktop** from the menu that appears.
4. A preset called "Windows Desktop" appears in the list and its settings fill
   the right-hand side.
5. Find **Export Path** near the top right. Click the folder icon and choose
   where the build should go, or type `../stalks-build/StalksStalksStalks.exe`
   to match this project's convention.
6. Close the window. It saves by itself.

That is the whole thing. The other settings in the table above are refinements,
not requirements — a preset with nothing but a path will build.

### 2.4 Changing it later

Open the same dialog, click the preset, change the setting, close the window.
There is no Save button; it writes as you go.

To delete one, select it and click the dustbin icon above the list. To make a
variant — a release preset with different filters, say — select it and click
the copy icon next to the dustbin.

### 2.5 If the dialog is empty when you expect a preset

The dialog reads `export_presets.cfg` when the **project** opens, not when the
dialog opens. A preset file that appeared while the editor was already running
is invisible to it.

**Project → Reload Current Project**, then open the dialog again.

### What about the Steam plugin?

Nothing to do, and nothing to configure. A GDExtension declares its own
libraries per platform in `addons/godotsteam/godotsteam.gdextension`, and the
exporter copies the right ones next to the finished executable — including
`steam_api64.dll`.

### 2.6 The release preset, from nothing

Copied from the everyday one rather than built from scratch. In the Export
dialog:

1. Select the existing **Windows Desktop** preset.
2. Click the **copy** icon above the list (next to the dustbin).
3. Rename the copy to **Windows Release** — the name field is at the top
   right, and `tools/build_release.ps1` and publishing.md both expect that
   exact name.
4. Set its **Export Path** to `../stalks-release/StalksStalksStalks.exe`.
5. Leave the exclude filters as they are; they already cover tests and GUT.

Export it with `--export-release` rather than `--export-debug`.
`tools/build_release.ps1` does that, checks the result, and can upload it. It
always names the output folder itself, so a different **Export Path** here does
not matter to it. See [publishing.md](publishing.md).

---

## 3. Every time: export

Godot's equivalent of Unity's **File → Build Settings** is **Project →
Export...**. Use it.

1. Top menu bar → **Project** → **Export...**
2. In the left-hand list, click **Windows Desktop**.
3. Click **Export Project...** (bottom of the dialog).
4. Check the path in the file dialog. It should already be
   `stalks-build/StalksStalksStalks.exe`, beside the repository.
5. **Mind the "Export With Debug" checkbox** at the bottom of that file
   dialog. This is the one setting that matters:
   - **Ticked** → debug build. `--host`, `--join` and the other development
     flags work. **Use this for testing.**
   - **Unticked** → release build. Those flags are silently ignored,
     because `LaunchArgs` checks `OS.is_debug_build()`. A release build used
     for testing looks exactly like the flags not existing.
6. Click **Save**.

Next time it is three clicks: the dialog remembers the preset.

### The build has content the files do not

If a build reports a content error, or shows old content, that the editor and
the tests do not, the cause is probably Godot's **export cache**. Exporting
turns each `.tres` file into a smaller binary copy and keeps it in
`.godot/exported/`. On the next export it reuses that copy for as long as the
`.tres` file itself is unchanged, **even if the script it uses has changed
since**. A fix to a script's defaults can therefore leave an old, wrong copy in
every later build (decisions.md D257).

To clear it:

1. Close the Godot editor.
2. In File Explorer, open the project folder, then the `.godot` folder inside
   it. It is hidden: if you cannot see it, click **View** in File Explorer's
   top bar and tick **Hidden items**.
3. Delete the `exported` folder. Nothing else in `.godot` needs touching.
4. Open the project in Godot again and export as above. The next export
   rebuilds every copy, so it takes a little longer.

`tools/build_release.ps1` deletes that folder itself before every release build.

### Reload the editor after a pull

If the editor was open while a pull changed project files (scenes, scripts,
`assets/audio/bus_layout.tres`), reload it before exporting:

1. In the editor's menu bar, click **Project**.
2. Click **Reload Current Project**.
3. Export as above.

An editor that had kept its own copy of the audio bus layout once exported a
build with no SFX or Music bus: every volume slider did nothing and read back
100%, and the music played at full volume (decisions.md D294). The game now
rebuilds missing buses itself, so this should not recur, but reloading is the
safe habit.

### "No presets found"

See [section 2.5](#25-if-the-dialog-is-empty-when-you-expect-a-preset) → **Project → Reload Current Project**.

### The command-line equivalent

Only worth knowing if you ever want to build without opening the editor. `<godot>` is the console executable ([development.md](development.md) §2):

```
<godot> --headless --path . --export-debug "Windows Desktop" "..\stalks-build\StalksStalksStalks.exe"
```

`--export-release` instead of `--export-debug` for a release build. The preset
name in quotes has to match the dialog exactly.


## 4. Copying to the second computer

Copy the **whole output folder**, not just the `.exe`. Alongside it Godot puts:

- `StalksStalksStalks.pck` — all the game's content. Without it the exe does
  nothing.
- `steam_api64.dll` — Valve's library, copied in by the GDExtension.

### If you want Steam to work on that machine

Steam needs to be **running and signed in**, and that is all. Do not add a
`steam_appid.txt` — the build does not need one.

**Corrected 2026-11-16**, after this document had said for weeks that a build
launched outside the Steam client could not initialize without that file. It
can. `SteamService.start()` calls `Steam.steamInitEx(APP_ID, ...)` with the
App ID as an argument, and the plugin sets Steam's environment variables from
it, so the game tells Steam which app it is at startup however it was
launched. Verified by copying a release build to a second machine, running the
`.exe` directly with no App ID file anywhere, and joining a lobby from the
first — names and avatars and all.

This is where it differs from the Unity original, whose `SteamAPI_Init()` takes
no App ID and therefore has to read one off disk.

⚠️ **The second Steam account must be able to run the app.** Steam refuses to
initialize for an account that neither owns the game nor is listed as a
developer on it. If `steam_check` reports failure on the second machine and
Steam is definitely running, add that account to the app's developer group in
the Steamworks partner site.

### If you only want direct (non-Steam) play

Nothing else is needed. No `steam_appid.txt`, no Steam client, no accounts.
The build runs, SINGLE PLAYER works, and a debug build's DEV panel hosts and joins (a release build has no DEV panel, so it plays online over Steam only). That is the point of keeping
ENet (decisions.md D56).

---

## 5. What a build actually contains

Confirmed by exporting one on 2026-11-15:

```
StalksStalksStalks.exe                              103 MB   the game
StalksStalksStalks.console.exe                       72 KB   prints to a terminal
StalksStalksStalks.pck                              5.4 MB   all the content
libgodotsteam.windows.template_debug.x86_64.dll     4.3 MB   the GDExtension
steam_api64.dll                                     319 KB   Valve's library
```

Every export also writes `THIRD_PARTY_LICENSES.txt` beside the game (it was
added after that list was taken). The **License Export** editor plugin
(`addons/license_export/`, decisions.md D455) builds it at each export, from
the editor's **Project > Export** window or the command line alike, so there
is no step to remember. The plugin is switched on in `project.godot`; if a
build ever lacks the file, check **Project > Project Settings > Plugins**
lists **License Export** as enabled.

**The version number** is `config/version` in `project.godot`. The title screen
shows it, and the export writes it into the `.exe`'s properties because the
presets leave their own version fields blank. Raise it before each release, as
three numbers (`1.0.1`).

The last two are copied in **automatically** — nothing in the preset mentions
them. The `.gdextension` file declares its libraries and dependencies per
platform, and the exporter follows that.

Run `StalksStalksStalks.console.exe` rather than the plain one when you want to
see output; it is a small wrapper around the same game.

**Verified on the exported debug build:** it runs, hosts, accepts a joining
client, and honors `--host` — the port really does get bound. That last check
matters because a *release* build would silently ignore the flag and show the
menu instead, which looks like the flag not existing rather than being
disabled.

### The executable's icon

The `.exe` shows a **green line graph on a dark rounded square**. That is this
project's own icon, not anything Godot supplies — Godot's default is a blue
robot head, and seeing one of those on a finished game is how you know nobody
set an icon.

It lives at `icon.svg` in the project root and is three elements of hand-written
SVG: a rounded dark panel, a polyline stepping up to a peak, and a dot on the
peak. The stroke is `#6ee7a0`, which is **the theme's bull green** — the color
the board uses for a price that went up. It matches the game by construction
rather than by luck, and anybody changing the palette should change it too.

**How it reaches the executable.** `project.godot` sets
`config/icon="res://icon.svg"`, and both export presets leave
`application/icon` **empty**. An empty preset icon makes the Windows exporter
fall back to the project icon and convert it, so there is no `.ico` file in the
repository and none is needed. Setting `application/icon` would override this
silently, which is worth knowing before anybody "fixes" the blank field.

---

## 6. Checking the build on the far machine

The `tools/` scripts are left out of the build by the exclude filter, so they
are not runnable from an exported build — they are editor-and-source tools. On
the second machine, check by playing, using the **DEV** panel in the top-left
corner (a debug build has it; a release build does not):

1. Launch the build. The menu should appear.
2. Click **HOST** on the DEV panel. The lobby subtitle should name an address.
3. On the first machine, type that address into the DEV panel's **Host** box
   and click **JOIN**.

If the two machines cannot see each other, it is almost always one of:

- **The wrong address.** The host's machine may be on several networks. Run
  `tools/lan_check.gd` on the host (from source, not the build) to see every
  candidate in order.
- **Windows Firewall.** The first time a build listens on a port, Windows asks
  whether to allow it. If that prompt was dismissed, the rule is a "no". Check
  under Windows Defender Firewall → Allow an app.
- **Different ports.** Both ends default to 42420, but the field is editable.

---

## 7. Release builds, and Steam

Everything above describes the **Windows Desktop** preset, which is the
everyday debug build: it carries debug symbols and is what the two-machine
tests use.

There is a second preset, **Windows Release**, for a build that goes to
players. It differs in two ways:

- exported with `--export-release`, so no debug symbols
- writes to `..\stalks-release\` instead of `..\stalks-build\`

Both presets leave out `tests/`, `addons/gut/` and `.gutconfig.json` (the
filters in section 2.2).

Making one with `tools/build_release.ps1`, and uploading it to Steam, is
[publishing.md](publishing.md).

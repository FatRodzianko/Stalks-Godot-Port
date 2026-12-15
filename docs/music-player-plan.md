# MUSIC: a shared soundtrack player for StalkleHeads (plan)

**Status (updated 2026-12-14): built.**

- **Built:** phases M0 to M7, 2026-12-01 to 2026-12-02 (decisions.md
  D287-D297), including both stretch goals, the level meter (M5, D292) and
  the equalizer (M6, D293), plus LO-FI (D296, D297). Later fix: D331. On 2026-12-14 the symbols
  became the owner's sprites (D430-D432; see the notes in §3.3 and §3.4).
  Manual test BB passed 2026-12-02.
- **Open:** nothing in the code. Content ID (§7) is the owner's to check in
  DistroKid before release.
- **Not built:** RESET on the equalizer (Flat is the reset, D293).

Written 2026-12-01; the owner
answered the questions the same day (§7): option A for the files, the music
all rights reserved, every recommendation taken. The owner also redrew the
page (§3.4) and added two stretch goals, a level meter and an equalizer
(§3.9, phases M5 and M6). Decision numbers start at D287.

Read first, if you are new: `docs/architecture.md` §5 (the session and the
authority line) and §5.8 (messages, the other thing that travels beside the
game without being part of it), and decisions D44 and D45 (how RPCs are
declared and why a request carries no sender).

---

## Contents

1. [What exists today](#1-what-exists-today)
2. [The soundtrack files](#2-the-soundtrack-files)
3. [The design](#3-the-design)
4. [How it stays in sync](#4-how-it-stays-in-sync)
5. [Wire messages](#5-wire-messages)
6. [Build plan](#6-build-plan)
7. [Open questions for the owner](#7-open-questions-for-the-owner)
8. [Mockups](#8-mockups)

---

## 1. What exists today

As written on 2026-12-01, before the build. **There was no music.** The only sound was effects.

| Piece | File | Job |
|---|---|---|
| `Audio` autoload (`AudioService`) | `src/audio/audio_service.gd` | Six round-robin `AudioStreamPlayer`s for effects (bull, bear, bankruptcy, yeehaw) and one for the volume preview. One volume, 0 to 100, applied to the `SFX` bus and saved. |
| Bus layout | `assets/audio/bus_layout.tres` | Two buses: `Master` and `SFX` (sends to Master). Its comment already reserves Master "for music, should any ever arrive". |
| `UserSettings` | `src/data/user_settings.gd` | `user://settings.cfg`. `[audio] volume_percent` (default 50, D-ref in the file). |
| `SettingsPanel` | `src/ui/widgets/settings_panel.gd`/`.tscn` | One widget, used by both the title screen's SETTINGS tab and the Esc menu. Its first row is "Sound". |
| `MarketTabs` | `src/ui/screens/stalkleheads/market_tabs.gd` | The tab strip: toggle `Button`s in one `ButtonGroup`, not a `TabContainer`. The MESSAGES button carries a 6 x 6 icon (`StatusDot`), drawn as an `ImageTexture` at the button's right. |

Only a StalkleHeads match builds `MarketTabs`, so only a StalkleHeads match has
a MUSIC tab. The base game is untouched (D180).

---

## 2. The soundtrack files

**Where:** `assets/audio/soundtracks/`, in the main project folder only. They
are **untracked**: not committed, not ignored, not in Git LFS (the repository
has no `.gitattributes` LFS rule; `*.mp3` is marked `binary` only).

**What:** 49 MP3s, **304 MB**, **2 h 38 min**. Each is 2 to 8 MB, so none is
near GitHub's 100 MB per-file limit. Bit rate is roughly 256 kbps.

**Track 46 is missing.** The numbers run 01 to 45, then 47 to 50.

**Renamed** (the owner authorized it, done 2026-12-01 in phase M0): each file
came named `<artist> - <album> (... OST) - 01 Frail Noise.mp3`, and the artist
and album prefix was removed, leaving `01 Frail Noise.mp3`.

**Committing them is a problem**, for three reasons:

- **Size, forever.** 304 MB is about seven times the whole repository today
  (`gh` reports 47 MB). Git never forgets a blob: every clone downloads it, and
  replacing a track later adds its new size on top.
- **The repository is public and GPL.** `NOTICE.md` already says the GPL does
  not cover the sound effects. The OST would need the same line, and it would
  still be published to anybody who clones.
- **Git LFS does not fix it on the free plan**: 1 GB storage and 1 GB of
  download a month. Three clones a month use the download allowance.

**Options** (question Q1):

| | Option | Clone size | A successor has the music? |
|---|---|---|---|
| A | **Gitignore the folder (recommended).** Keep the files in the main folder, list the track names and lengths in a committed catalog (§3.2), and say in `NOTICE.md` and `docs/development.md` where the music comes from. A local export packs whatever is in the folder. | unchanged | No; the game runs without them (empty list, disabled controls) |
| B | Commit as they are | +304 MB | Yes |
| C | Git LFS | +0 in git, 304 MB in LFS | Yes, until the monthly allowance runs out |
| D | Re-encode to Ogg Vorbis ~128 kbps, then commit | about +150 MB | Yes, at lower quality |

**Exports work the same under A and B**: Godot packs what is in `res://` at
export time, whether git tracks it or not. Exports are local (test builds are
local exports), so the main folder is always the one that has the files.

**Worktrees will not have the music under A.** A session working in a worktree
builds and tests against the catalog and a tiny test track (§6), never the real
files.

---

## 3. The design

### 3.1 Layers

The same split as every other system (CLAUDE.md, "Separate the simulation from
the scene tree"):

| Layer | New piece | Knows about |
|---|---|---|
| Data | `SoundtrackCatalog` (`Resource`, `.tres`) | Track ids, file paths, lengths. Nothing else. |
| Rules | `MusicDeck` (`RefCounted`, `src/audio/music_deck.gd`) | The order, the current track, PLAYING/PAUSED/STOPPED, shuffle, the shuffle history. Every request is a method that returns a refusal or a change. Takes an injected `RandomNumberGenerator`. No nodes, no network. |
| Sound | `AudioService` grows a music player | One `AudioStreamPlayer` on a new `Music` bus. Plays a path from a position, pauses, stops, reports its position, says when a track finished. The music volume and mute. |
| Wire | `GameSession`, `HostSession`, `ClientSession`, `NetworkedSession` | Requests and pushes (§5). The host holds the deck; each client holds a mirror. |
| Screen | `MusicTab` (`src/ui/screens/stalkleheads/music_tab.gd`/`.tscn`), `MusicTrackRow`, `MusicIcon` | Draws the deck, sends intent, never decides. |

**Music is not part of the game.** Like messages (D192) it is never in
`GameState`, never travels in a snapshot and **never touches the match's seeded
random stream**. Shuffle has its own `RandomNumberGenerator` on the host.
`tests/unit/test_golden_history.gd` cannot change.

**One autoload, not two.** Music goes into the existing `Audio` autoload rather
than a new `Music` one: CLAUDE.md asks for few, thin autoloads, and both are
"make a sound, at a volume". The deck stays out of the autoload; it lives with
the session, because it is per match.

### 3.2 The catalog: why not just list the folder

Two problems with reading `assets/audio/soundtracks/` at run time:

1. **Lengths.** Showing a track's length means loading it. `AudioStreamMP3`
   holds the whole compressed file in memory, so loading 49 tracks to read 49
   numbers is **304 MB of RAM**.
2. **An exported game has no MP3s in that folder**, only `.import` remaps.
   Listing it works in the editor and differs in a build.

So a developer tool, `tools/build_soundtrack_catalog.gd`, reads the folder once
and writes `assets/audio/soundtrack_catalog.tres`: for each track, its id, its
`res://` path and its length in milliseconds. That file is committed (it is a
few kilobytes). The player loads **one** track at a time, when it plays.

**A track's id is its file name**, `50 It's Hell Downtown.mp3`. It is what the
list shows, so no second name exists to drift. The longest is 56 characters.

A test checks that the catalog and the folder agree, and skips itself (with a
message) when the folder is absent, as it will be in a worktree under option A.

### 3.3 The tab

- **Placement:** MUSIC is the sixth button in the strip, right after MESSAGES.
- **The icon** at the button's right, like MESSAGES' dot. Drawn in code
  (`MusicIcon`, an `ImageTexture` like `StatusDot`), 9 x 9 pixels:

  | State | Icon |
  |---|---|
  | Playing, not muted | ▷ white (`Palette.TEXT`) |
  | Playing, muted | ▷ gray (`Palette.TEXT_FAINT`) |
  | Paused | ‖ white, or gray when muted |
  | Stopped | ■ gray, whether muted or not |

  *As built (D431):* the symbols are not drawn in code any more. They are the
  owner's sprites in `assets/sprites/ui/music-player/` (`play.png`,
  `pause.png`, `stop.png` and the rest), 7 pixels high (`MusicIcon.SIZE`),
  7 wide or 9 for shuffle and the speaker. `MusicIcon` tints each one to the
  colors in the table.

- **Clicking the icon mutes or unmutes**; clicking the caption opens the tab.
  A `Button` has one `pressed` for its whole area, so the button's `gui_input`
  is connected to a handler that, for a left click whose x is inside the
  icon's area (the right edge minus the icon and the theme's padding), toggles
  mute and calls `accept_event()`. Godot runs `gui_input` handlers before the
  button's own handling, so the tab does not open. If that order turns out
  not to hold in 4.7.2, the fallback is a separate flat icon button placed
  hard against the tab button, which looks the same.
- **Tooltip** on the button names the state, as MESSAGES' does.

### 3.4 The page

**The owner's layout** (`owner-layout.webp` in the notes folder, 2026-12-01).
Three columns:

| Left | Middle | Right |
|---|---|---|
| The track list on top; below it, the current track, the transport buttons, Volume | The level meter on top, the equalizer below it (§3.9, stretch goals) | **The side panel, always open**, as on EXCHANGE: HOLDINGS, RANKINGS or THE DESK |

The side panel is open on MUSIC for the same reason it is on EXCHANGE: the
player does not need the width, and a player listening is still trading. The
position readout, Shuffle and MUTE sit at the right of the controls, under the
meter.

**Long names scroll on hover** (the owner, 2026-12-01): a track name too long
for its row, and the current track's name above the controls, are
`MarqueeLabel`s, the board's ticker (`src/ui/widgets/marquee_label.gd`). A name
that fits never moves. The marquee passes clicks through, so double-click and
drag still reach the row.

The rest of this section describes the left column.

**Top half: the track list.** A `ScrollContainer` of `MusicTrackRow`s, one
reusable scene instantiated per track.

- Each row: an icon column (▷ on the current track while playing, ‖ while
  paused, blank otherwise), the full file name, its length right-aligned
  (`m:ss`, from the catalog).
  *As built (D430-D432):* the marks are the owner's sprites
  `play_track-list.png` and `pause_track-list.png`, 7 by 8 pixels, in the
  accent color.
- The current track's name is in the accent color.
- **Default order is reversed**: `50 It's Hell Downtown.mp3` first,
  `01 Frail Noise.mp3` last.
- **Double-click a row** to play it (a `select` request).
- **Drag and drop to reorder**, with Godot's built-in drag
  (`_get_drag_data` / `_can_drop_data` / `_drop_data` on the row): the picked
  row fades, a copy of its name follows the pointer, and a 2 px accent line
  marks where it will land. The list redraws locally at once; the request goes
  to the host when the drop completes (§4.3).

**Bottom half: the controls.**

- The current track's name, and its position as `1:12 / 3:06`, updated a few
  times a second while the tab is open.
- BACK, PLAY, PAUSE, STOP, NEXT, each with its symbol. PLAY or PAUSE is lit
  for the current state.
- A **Shuffle** checkbox. *As built (D295):* a toggle button with two crossed
  arrows, gray off and green on.
- **Volume** slider and a **MUTE** toggle. Both are this machine's only.

### 3.5 Volume, mute and the setting

- A new `Music` bus (sends to Master). The music volume is applied to it the
  same way the effect volume is applied to `SFX`.
- `UserSettings` gains `[audio] music_volume_percent`, default 50 (Q3).
- **One value, three sliders:** the MUSIC tab's Volume, a new "Music" row under
  "Sound" in `SettingsPanel` (which is both the title screen's SETTINGS and the
  Esc menu's). Each reads `Audio.music_volume_percent()` when shown and writes
  through `Audio.set_music_volume_percent()` when let go, so they cannot
  disagree. Saved like the effect volume.
- **Mute is the bus's mute flag**, so the track keeps playing silently and is
  in the right place when unmuted. **Not saved.** Every match starts muted
  (the owner's rule), so a player whose music was started by somebody else
  hears nothing until they unmute.
- The Music slider plays no preview clip. In a match the music itself is the
  preview; on the title screen there is nothing to play (Q4).

### 3.6 Skip back

BACK restarts the current track if it is more than **3 seconds** in, and goes to
the previous track otherwise (the usual player rule). The host decides with its
own position. "Previous" is the one above in the list, or with shuffle on, the
track that played before this one (the deck keeps a short history). From the
first track in the list BACK restarts it.

### 3.7 Shuffle

**Recommendation: shuffle is synced** (Q2). There is one shared player, and the
host picks the next track when one ends (§4.4), so the host's shuffle is the one
that counts. A shuffle switch that only one player could see but that changed
what everybody heard would be confusing; a local one that changed nothing would
be broken.

With shuffle on, NEXT and a track ending pick a random track that has **not
played since shuffle was turned on**, until all have, then start again (a
"bag", so nothing repeats until everything has played). Turning shuffle on does
not change the current track.

### 3.8 When the end of the list is reached

With shuffle off, the track after the last one is the first one: the list loops.
STOP is the only way it stops (Q5).

---

### 3.9 Stretch goals: the level meter and the equalizer

Both are **this machine's only**, like volume. Neither is ever sent.

**The level meter** (top of the middle column): bars that move with what is
playing. Godot's `AudioEffectSpectrumAnalyzer` on the `Music` bus measures it;
`get_magnitude_for_frequency_range` gives each bar its height, a band of
frequencies spaced evenly on a log scale, each frame. The bars fall back slowly
after a peak, and a short line holds at each peak for a moment, as in the
owner's picture. Drawn with `draw_rect` in the palette's colors (no images).
It reads the bus **after** the equalizer and before mute, so it shows what the
equalizer is doing and still moves while muted (Q9). Under the headless test
audio driver it always reads zero, so tests check the drawing from given
magnitudes, not from sound.

**The equalizer** (bottom of the middle column): Godot's `AudioEffectEQ10` on
the `Music` bus. Ten bands, at 31, 62, 125, 250, 500 Hz and 1, 2, 4, 8, 16 kHz,
each a vertical slider from -12 to +12 dB. An **ON** toggle (off = the effect
is disabled, so it costs nothing) and a **RESET** button that sets every band
to 0. Saved in `UserSettings` like the volume.

**Presets** (the owner: "not needed, but nice if easy"). It is easy: a list of
named sets of ten numbers in a `.tres`, and an `OptionButton`. Names describe
the curve and are not flavor text: Flat, Bass boost, Treble boost, Bass and
treble, Vocal. **Built only if M6 goes smoothly.**

## 4. How it stays in sync

### 4.1 Who holds what

| | Host | Client |
|---|---|---|
| Order (list of ids) | **Authoritative** | Mirror |
| Current track, state, shuffle | **Authoritative** | Mirror |
| Shuffle bag and history, the shuffle RNG | Host only | Never sent |
| Volume, mute | Its own | Its own |

Every control on a client is a **request**. The host checks it, changes its
deck, and **pushes the result to everybody, the requester included**. A client
never changes its own mirror from its own click, except the drag (§4.3), so
nothing has to be undone when the host says no. The host's own clicks call the
same deck method directly.

### 4.2 Starting

A new match is **STOPPED, on the first track of the list, and every machine is
muted**. The first player to press PLAY
(or double-click a track) starts it for everybody. Nobody needs to be "the DJ".

### 4.3 Reordering

The request is **a move, not a list**: "put track X at position N". The host
applies the move to its own current list, so two players dragging at once
cannot conflict; both moves land, in the order the host received them. The
host then pushes the whole order (49 ids, under 2 KB) to everybody.

The dragging player sees their move at once. If the host refuses (unknown id,
index out of range, rate limit), the host sends that player its order and the
list **snaps back**. If another move landed first, the pushed order is the
host's, and every client simply takes it.

### 4.4 Playback position (roughly aligned)

- **Every push of the state carries the host's position in milliseconds**
  (`AudioStreamPlayer.get_playback_position()` on the host), taken when the
  push is sent. A client receiving PLAYING loads the track if it is a new one
  and plays from that position; receiving PAUSED, it pauses at that position.
- **Nothing corrects drift while a track plays.** Two machines decoding the
  same file from the same point drift by milliseconds over a few minutes. The
  error is one-way network delay plus the time to load the file: typically
  well under half a second. Each track starts aligned again (Q6).
- **When a track ends, the host advances it.** The host's player emits
  `finished`; the host picks the next track (the list or the shuffle bag) and
  pushes the new state with position 0. A client whose copy ends first goes
  quiet until that push arrives. A client's own `finished` is ignored.
- **The host's player keeps running while the host is muted**, so a muted host
  still ends tracks on time.

### 4.5 Late joiners and REJOIN GAME

Straight after the welcome (where rooms are sent today), the host sends the
order and then the state, with its current position. The arriving player
starts the track at that point, **muted**, like everybody at match start.

### 4.6 Host migration

Every client already has the whole order, track, state and shuffle flag, so the
new host **adopts its own mirror** and carries on from its own position; its
first pushes to the reconnected players realign them. The shuffle bag and
history are lost (the new host starts a fresh bag). This is the same pattern
as `adopt_messages` in `Main`.

### 4.7 A rematch and the end of the match

- **Rematch:** the order and shuffle stay; the music keeps playing; everybody's
  mute is reset to muted, because a rematch is a new game (Q7).
- **Results screen:** the music keeps playing; there is no MUSIC tab there.
- **Leaving the match** to the title screen stops it.

### 4.8 Abuse limits

Music requests share one rate limit per player on the host: **10 in 10 seconds**,
using the existing `MessageLimiter`. Above it, the request is dropped (a
refused move also sends the order back, §4.3).

### 4.9 Offline

A single-player match works the same with no wire: `LocalSession` holds the
deck and acts as its own host.

---

## 5. Wire messages

**As built (D290): one request RPC for every control**,
`_rpc_music_request(kind: int, track_id: String, value: int)`, where `kind` is
a `GameSession.MusicRequest` (PLAY, PAUSE, STOP, NEXT, BACK, SELECT, SHUFFLE,
MOVE) and `value` is MOVE's index or SHUFFLE's 1/0. The seven separate
requests below were the first draft; the checks are the same. The two pushes
are as listed.

All declared in `NetworkedSession` (D44), `reliable`, mode stated explicitly.
Client-to-host requests carry **no player id** (D45) and check they are on the
host first.

**Client to host** — `@rpc("any_peer", "call_remote", "reliable")`

| RPC | Arguments | Host checks |
|---|---|---|
| `_rpc_music_play` | — | Sender is a seated player; rate limit |
| `_rpc_music_pause` | — | same |
| `_rpc_music_stop` | — | same |
| `_rpc_music_skip` | `forward: bool` | same |
| `_rpc_music_select` | `track_id: String` | same; id length ≤ 64; id is in the catalog |
| `_rpc_music_shuffle` | `on: bool` | same |
| `_rpc_music_move` | `track_id: String, to_index: int` | same; id in the catalog; `0 ≤ to_index < count` |

**Host to client** — `@rpc("authority", "call_remote", "reliable")`

| RPC | Arguments | Sent |
|---|---|---|
| `_rpc_music_state` | `track_id: String, status: int, position_msec: int, shuffle: bool` | To everybody on any change; to one player after a welcome |
| `_rpc_music_order` | `track_ids: PackedStringArray` | To everybody after a move; to one player after a welcome or a refused move |

A client drops any pushed id that is not in its own catalog (a build with a
different soundtrack) and keeps going with what it has.

**Not sent:** volume, mute, the shuffle bag, the shuffle seed.

---

## 6. Build plan

Each phase is merged to `main`, pushed, and the main folder fast-forwarded,
before its manual test steps are handed over.

### M0 — The files and the catalog

- Rename the 49 files (main folder); apply the owner's git answer (Q1).
- `--headless --import` in the main folder.
- `SoundtrackCatalog` resource; `tools/build_soundtrack_catalog.gd`; the
  committed `assets/audio/soundtrack_catalog.tres`.
- A two-second silent test track under `tests/fixtures/` for the tests.
- **Tests:** the catalog lists 49 tracks with lengths > 0; every id equals its
  path's file name; the catalog matches the folder (skipped when absent);
  ids are unique.

### M1 — Sound, volume and the setting

- `Music` bus; `AudioService`: `play_track(path, from_msec)`, `pause_track`,
  `stop_track`, `track_position_msec`, `track_finished` signal,
  `music_volume_percent` / `set_music_volume_percent`, `set_music_muted` /
  `is_music_muted`.
  *As built:* the player calls are `follow_music(path, status, position_msec, gain_db)`,
  `stop_music` and `music_position_sec` in `src/audio/audio_service.gd`;
  there is no `track_finished` signal.
- `UserSettings.music_volume_percent`.
- "Music" row in `SettingsPanel`.
- **Tests:** the setting saves, loads and clamps, and saving it does not reset
  other settings; the bus volume follows it, 0 is silence; mute does not stop
  the player; the settings row reads and writes the same value in both copies
  of the panel. (Headless audio cannot hear anything; tests check what the
  player holds, as `test_audio_service.gd` does.)
- **Manual:** move the Music slider on the title screen; reopen; it stuck.

### M2 — The deck (pure rules)

- `MusicDeck`: default reversed order; play, pause, stop, select, skip forward
  and back (the 3-second rule), shuffle with bag and history, loop at the end,
  move.
- **Tests (seeded RNG):** default order is 50 → 01; play from STOPPED starts the
  first in the list; NEXT at the end wraps; BACK at 3.1 s restarts, at 2.9 s
  goes back, at the first track restarts; shuffle never repeats until the bag
  is empty, and the same seed gives the same sequence; moves to the top, the
  bottom, onto itself, and out of range (refused); an unknown id is refused;
  the deck never touches anything but its own RNG.

### M3 — The wire

- The RPCs (§5; built as three, not nine, D290), the host's checks and rate limit, pushes on change, the
  host advancing on `finished`, the welcome sends, migration adoption,
  rematch behaviour.
- **Tests (two peers in one process, as §5.2 of architecture.md):** a client's
  PLAY reaches the host and comes back to both; a client cannot act before it
  is seated; a bad id and a bad index are refused and the order is re-sent to
  the requester only; two moves in a row from two clients both land; the
  rate limit drops the eleventh request; a late joiner receives order and
  state with a position; the host's `finished` advances everybody;
  a client's `finished` changes nothing; after migration the new host's
  state equals what the client had; the golden history is unchanged.

### M4 — The tab

- `MusicIcon`, `MusicTrackRow`, `MusicTab`, the sixth button with its icon and
  the icon-click mute; double-click; drag and drop; the controls; the
  position readout.
- **Tests (scene-tree):** the button sits after MESSAGES; each of the four icon
  states; a click on the icon mutes and does not change tab; a click on the
  caption opens the tab and does not mute; double-click sends select; a drop
  sends a move and redraws; a pushed order replaces a local drag; MUTE and the
  tab icon are the same state; every match starts muted.
- **Manual (two local exports, host and client):** numbered steps in
  `docs/manual-testing.md`, covering start-for-everybody, muted start,
  pause/stop/skip from each side, a reorder from each side, shuffle, a track
  ending, REJOIN GAME mid-track, and the Esc menu's Music row.

**As built (D291):** as listed. A pushed order replacing a local drag is
covered by `test_music_wire.gd`; every match starting muted by
`test_music_wire.gd` and Main. Added after the owner's layout: long names
scroll on hover, and the list scrolls to a new current track. The manual
steps are written once for M4 to M6, in M7.

### M5 — The level meter (stretch)

- `AudioEffectSpectrumAnalyzer` on the `Music` bus; `MusicMeter` widget.
- **Tests:** bar heights from given magnitudes (pure function); a peak holds
  then falls; the effect is on the bus; nothing is sent.
- **Manual:** the bars move with the music, are flat when stopped.

**As built (D292):** sixteen bars, 40 Hz to 16 kHz; flat when this machine
hears nothing, not only when stopped.

### M6 — The equalizer (stretch)

- `AudioEffectEQ10` on the `Music` bus; `MusicEqualizer` widget; ON, RESET,
  the ten sliders; saved in `UserSettings`; presets if easy.
- **Tests:** the bands save and load and clamp; ON enables the effect; RESET
  flattens; a slider sets its band's gain.
- **Manual:** turning the bass up is audible; the setting survives a restart.

**As built (D293):** ON, a preset list (Flat, Bass, Treble, Bass+treble,
Vocal) and ten drawn bands; no RESET button, because Flat is the reset. A
drag is saved when let go.

**After the first play (D294):** the buses are rebuilt in code if the layout
fails to load, and every track is levelled to the preview sound.

**The second look (D295, D296):** symbol buttons, a shuffle button, a speaker
for mute, a progress bar, green sliders, a meter in four colors scaled to the
soundtrack, and LO-FI, a bitcrusher, below the equalizer. LO-FI was rebuilt
as a real crusher in GDScript (D297) after the first, built from Godot's
effects, only sounded filtered.

### M7 — Documentation

The per-phase gate in CLAUDE.md: `architecture.md` (a §5.9 for music),
`decisions.md`, `testing.md`, `glossary.md` (catalog, deck), `README.md`,
`NOTICE.md` and `development.md` (where the music comes from). Each phase
updates its own part; M7 is the final pass.

---

## 7. The owner's answers (2026-12-01)

| # | Question | Answer |
|---|---|---|
| Q1 | The 304 MB of MP3s | **A**: gitignored; only the catalog is committed. |
| — | The music's license | **All rights reserved**, the owner's own songs, released through DistroKid. Listed in `NOTICE.md` beside the sound effects. |
| Q2 | Shuffle shared? | **Shared.** |
| Q3 | Default music volume | **50%.** |
| Q4 | A sample when the Music slider is let go | **No.** |
| Q5 | End of the list | **Loop.** |
| Q6 | Aligned at each track start, no correction while playing | **Close enough.** |
| Q7 | Rematch | **Keep playing and keep the order**, everybody muted again. |
| Q8 | Track 46 | Not answered; the catalog lists what is in the folder, so a track 46 added later appears after rebuilding the catalog. |
| Q9 | Does the meter move while muted? | Not asked; built as **yes** (it shows the music is playing). Easy to change. |

**Content ID** (raised while answering Q1, not a question): if DistroKid has
YouTube Content ID on for these tracks, people recording the game may get
claims. Something for the owner to check in DistroKid before release; nothing
in the code depends on it.

---

## 8. Mockups

Rendered from the real game and theme (a throwaway scene, `tools/music_shot.gd`,
not committed). The MUSIC tab in them is plain theme controls, not the real
widget. The copies the owner reviews are in the session notes folder, under
`music\`.

| File | Shows |
|---|---|
| `00-tab-all-four-states.png` | The strip four times: playing, playing muted, stopped, paused |
| `01-tab-playing-unmuted.png` to `04-tab-paused.png` | Each state alone, enlarged 2x |
| `05-music-tab-full.png` | The whole tab, playing `50 It's Hell Downtown.mp3` |
| `06-drag-in-progress.png` | Track 47 picked up, about to land between 49 and 48 |
| `07-settings-pause-menu.png` | The Esc menu with the new Music row |
| `08-settings-title-screen.png` | The title screen's SETTINGS with the new Music row |
| `owner-layout.webp` | **The owner's redraw**: three columns, the side panel open, the meter and the equalizer. The two white boxes are editing leftovers. This is the layout that was built. |

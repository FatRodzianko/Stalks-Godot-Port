# Stalks Stalks Stalks — Godot Port

A 2D, UI-only multiplayer stock-trading game. Players buy and sell "stalks" whose
prices move each in-game year via bull/bear modifiers and random special events.
Highest net worth after the final year wins. 1–10 players over Steam.

This is a **port**, not a translation. The original Unity project is **read-only
reference for game rules and feel only**, it is not part of this repository, and a
successor will not have a copy of it. Its code structure is explicitly not a model
to follow — it has 900-line god objects and heavy coupling. Reimplement behavior,
not architecture.

Everything taken from the original is written down here instead: the rules in
`docs/game-rules.md`, the feature-by-feature comparison in
`docs/original-game-audit.md`. Keep it that way, so this repository stands alone.

The authoritative rules reference is `docs/game-rules.md` (keep it current as rules
are confirmed).

**This file holds conventions of the codebase.** Anything about one machine or one
person — where Godot is installed, how somebody prefers to be talked to — belongs
in `CLAUDE.local.md`, which sits beside this file, is loaded with it, and is
deliberately not committed. If a rule written here would read as strange to a
stranger who had just cloned the repository, it is in the wrong file.

---

## Engine & Commands

Godot **4.7.2 stable** (`4.7.2.stable.official.ed1daf0bf`). Pin this exact version;
do not assume a newer or older minor release behaves the same.

`godot` is **not on PATH** and this project does not assume where it is. Godot ships
as a plain extracted folder, so the executable lives wherever the person working on
the project put it. `docs/development.md` is how a fresh clone finds or installs the
right version; where it is on one particular machine belongs in `CLAUDE.local.md`.

Two executables matter on Windows and the difference is easy to miss: the plain
`.exe` opens the editor and writes nothing to the terminal, while the one whose name
ends `_console.exe` prints to stdout. **Every command below means the console one** —
without it a headless run appears to do nothing at all.

Project root is this directory (`project.godot` sits next to this file), so the git
repo root and the Godot project root are the same path.

Common commands, run from the project root with the console executable as `<godot>`:

| Purpose | Command |
|---|---|
| Import assets (always first in a fresh checkout — no `.godot/` cache exists yet) | `<godot> --headless --import` |
| Parse/typecheck one script without running it | `<godot> --headless --check-only --script res://path/to/script.gd` |
| Run a headless script (one-off logic probes) | `<godot> --headless --script res://path/to/script.gd` |
| Run the game | `<godot> .` |
| Run a single scene | `<godot> res://path/to/scene.tscn` |
| Run tests | see **Testing** below |

Prefer `--headless` for anything that does not need a window. Re-run
`--headless --import` after adding new asset files.

---

## Working Agreement (read this first)

**Write for a reader with little or no Godot experience.** Instructions that require
clicking in the editor must be explicit, numbered, click-by-click steps naming the
exact panel, menu, and button — never "just add a MultiplayerSpawner" or "set it up
in the Inspector". `docs/godot-editor-guide.md` exists for the same reason, and the
documentation bar further down this file says the same thing about `docs/`.

**Prefer code and text files over editor actions.** Godot's project files are plain
text, so anything expressed as a script or a hand-written `.tscn`/`.tres` is
something an assistant can author, diff, and verify directly. Anything done by
clicking in the editor is invisible in diffs and can only be done by a person at the
keyboard. Therefore:

- Build scenes as text (`.tscn`) where the node tree is simple and regular.
- Connect signals **in code** (`emitter.signal_name.connect(_on_thing_happened)`),
  not via the editor's Node → Signals panel, so connections show up in diffs.
- Configure autoloads, input maps, and display settings by editing `project.godot`
  directly, then say that the project needs reopening for them to take effect.
- Reserve editor hand-holding for genuinely visual work: theme authoring, fiddly
  container layout, and importing art/audio.

When an editor step is unavoidable, state **why** code could not do it.

After any change, say explicitly what was verified and how (which command ran, what
it output) and what was *not* verified. Do not report a scene as "working" on the
strength of a successful parse.

---

## Conventions are checked, not trusted

This file contains two kinds of rule, and only one kind has ever held.

**Static typing** is enforced in `project.godot` (`untyped_declaration=2` makes
untyped code a hard parse error). It has never drifted once.

**Everything written here and nowhere else** drifted. Eighteen signal
connections were written in a style this document forbids, over several weeks,
without anybody noticing — by the same author who wrote the rule.

So the readability rules that matter are now checked by
`tests/unit/test_conventions.gd`, which scans `src/` (and the project's own addon,
`addons/news_flow_chart/`) as text and fails with the
file and line. It scans `docs/` for leftover substitution placeholders too —
added on 2026-11-15, and it found five the moment it was written. A new check has to pass
the same bar as any other test (see **Testing**): style on its own is not worth one.
See decisions.md D60 and D461.

---

## Static Typing (enforced)

This is **mechanically enforced**, not just a convention:
`debug/gdscript/warnings/untyped_declaration=2` in `project.godot` turns an untyped
`var` or an untyped function signature into a hard **parse error**. A script that
breaks the rule will not load, and `--check-only` will fail on it.

Note the asymmetry when verifying work: `--check-only` reports warnings set to
level `2` and stays **silent** about level `1`. So anything that must actually be
enforced has to be set to `2`; level-1 warnings only ever show up in the editor.

Inferred types (`var price := 100`) satisfy the gate. Bare `var price = 100` does not.

- Every `var`, parameter, and return type is typed, explicitly
  (`var price: int = 100`) or inferred (`var price := 100`).
- Every function declares parameter and return types:
  `func apply_dividend(stalk: StalkDefinition, is_bull: bool) -> int:`
- `@export` always carries an explicit type: `@export var max_years: int = 10`
- Use `class_name` on anything referenced as a type from another script.
- Prefer typed collections (`Array[StalkState]`) over bare `Array`/`Dictionary`.

---

## Naming Conventions (official GDScript style guide)

- Files and functions: `snake_case` (`stalk_market.gd`, `func start_year():`)
- Classes and node names: `PascalCase` (`class_name StalkMarket`, node `StalkList`)
- Constants: `CONSTANT_CASE` (`const MIN_LOAN: int = 100`)
- Enums: `PascalCase` type, `CONSTANT_CASE` members (`enum MarketMood { BULL, BEAR }`)
- Signals: `snake_case`, **past tense**, named for what happened
  (`signal year_advanced`, not `signal advance_year`)
- Private members: single leading underscore (`_cash_on_hand`, `func _recalculate():`)
- Script order: `@tool`/`@icon` → `class_name` → `extends` → docstring → signals →
  enums → constants → `@export` vars → regular vars → `@onready` vars →
  `_init`/`_ready`/`_process` → public methods → private methods

---

## Architecture

### Separate the simulation from the scene tree

The economy is the heart of this game and must be testable without a window, a
scene, or a network peer.

- **Pure logic** (price movement, dividends, splits, bankruptcy, loan interest and
  penalties, net worth, win/tie resolution) lives in classes extending `RefCounted`
  or `Resource` with **zero** node dependencies: no `get_node`, no `$Path`, no
  autoload access, no signals to UI, no `await get_tree()`.
- **Nodes** (`Control`, `Node`) own presentation and input only. They read state
  from the simulation and push intent back into it.
- A node must never compute a game rule inline. If a number is derived, it is
  derived in the simulation layer.

This is the single most important rule in this file. If a change makes the economy
depend on a node, the change is wrong.

### Data as Resources

Stalk definitions (name, bull dividend, bear dividend, volatility) and special-event
definitions are `Resource` subclasses saved as `.tres`, not hardcoded arrays. New
content should be addable by creating a resource file, with no code change.

### Autoloads

There is one autoload, `Audio` (`src/audio/audio_service.gd`), registered in
`project.godot` under `[autoload]` and referenced by its singleton name. The network
session and Steam are not autoloads: `Main` (`src/ui/screens/main/main.gd`) owns
them. Never `get_node("/root/SomeManager")`.

Keep autoloads few and thin. An autoload is a service locator, not a place to put
game rules — rules belong in the simulation layer above.

### Node references

One `@onready` per referenced node, at the top of the script:

```gdscript
@onready var _price_label: Label = %PriceLabel
```

Use **scene-unique names** (`%Name`) in preference to `$Deep/Path/Chains`, so layout
changes don't break scripts. Never call `get_node()` inside `_process()` or a loop.

### One responsibility per scene

A scene either defines a reusable widget (a stalk row, a player ranking row) or
assembles a screen. Not both. Reusable widgets expose signals outward and know
nothing about the screen that holds them.

---

## Signals for Decoupling

- A node never reaches up to its parent or sideways to a sibling to call a method.
  It emits a signal; the listener decides what to do.
- Connect in code (see **Working Agreement**). Connect in `_ready()`, and prefer
  connecting from the parent that owns both ends.
- **Whatever is connected to a signal must have a name.** No inline `func`,
  no passing another signal's `.emit`. A reader must be able to search for the
  name and find the behavior.
- Callback naming: `_on_<emitter>_<signal>` (`_on_stalk_row_buy_requested`) for
  a handler that exists only to serve that signal. Connecting to an existing
  descriptive method (`show_menu`, `hide_panel`) is fine when the signal simply
  triggers it.
- **No conditional expression split across lines.** `a if cond else b` on one
  short line is fine; spread over three it puts the condition after the answer.
  Use an if/else block.
- Signals carry data, not node references, wherever possible — pass a stalk id, not
  the `StalkRow` that was clicked.
- Pure-logic classes may emit signals, but only about state changes, and must not
  know who listens.

---

## Money and Determinism

- **All currency is `int`.** Never `float` for cash, prices, dividends, loan
  balances, or net worth. The original game's rounding behavior (minimum loan
  payments drifting by about ±1 per year) comes from integer math and must be
  reproducible.
- **Money is dollars.** The game shows a dollar sign; never call a unit of
  money a "coin", in player text, comments or docs (decisions.md D388).
  Checked in the code of scripts (`src/` and the project's own addon) by
  `tests/unit/test_conventions.gd`; comments, docs and scenes are not scanned.
- Prices are whole numbers. Splits halve with integer division; document the
  rounding direction wherever it matters.
- **All randomness goes through an injected `RandomNumberGenerator`**, never global
  `randi()`/`randf()`. The simulation receives its RNG; it does not create one. This
  makes every market outcome reproducible from a seed, and is required for
  multiplayer.
- Seed the RNG once per match on the host and treat the seed as part of match state.

---

## Multiplayer

Host-authoritative. One peer (the host) owns the simulation; clients own only their
own input and their own view.

- The **host is authoritative over all economy state.** Clients never compute a
  price, dividend, or net worth and send it; they request actions ("buy 5 shares of
  X") and receive results.
- Validate every client request on the host (sufficient cash, loan eligibility,
  whether buying is allowed this phase). Never trust a client-supplied amount or
  price.
- Keep networking behind a thin interface so the simulation has no knowledge of
  transport. The economy layer must run in a single-player test with no peer at all.
- Build and test against Godot's built-in `ENetMultiplayerPeer` first. Steam is a
  transport swap, not a rewrite — see `docs/steam-integration.md`.
- Use `@rpc` with explicit modes (`@rpc("any_peer", "call_remote", "reliable")`) —
  always state the mode, never rely on defaults. Economy RPCs are `reliable`.
- Authority checks go at the top of every `any_peer` RPC.

---

## UI

The entire game is `Control` nodes. Layout correctness matters more than anything
visual here.

- Lay out with containers (`VBoxContainer`, `GridContainer`, `MarginContainer`,
  `ScrollContainer`), anchors and size flags. Never position UI by hardcoded pixel
  coordinates.
- Repeated rows (stalk listings, owned holdings, player rankings, lobby members) are
  one reusable scene instantiated into a container — not duplicated nodes.
- All colors, fonts and styleboxes come from a shared `Theme` resource. No per-node
  color overrides in scene files.
- Format currency and numbers in one shared helper, not ad hoc per label.

### Before touching any UI, however small

The interface was standardized in decisions.md D371 to D382, after small edits
had pulled every table a different way. A one-line change (text moved to a new
line, a caption reworded) has broken it before. Do these in order, every time.

1. **Read `docs/ui-reference.md`, "Tables" and "The bars",** before editing
   anything under `src/ui` or the Theme. That is the standard: the table kit
   (`src/ui/widgets/cell_row.gd`), widths counted in characters, one heading
   style, two dividers.
2. **Render the screen before the change** with its shot tool (`tools/`, see
   "Render with the existing shot tools" below) and keep the pictures.
3. **Make the change, and nothing else.** Do not change a
   `theme_type_variation`, a color, a font size, a width, a gap or a caption
   that the request did not name. A header's style is not yours to pick: copy
   the style of the header beside it.
4. **Never restyle one node.** A look is a Theme type variation
   (`assets/themes/stalks_theme.tres`) used by name. If the look you need does
   not exist, say so and ask; do not override it on the node.
5. **Render again and compare with the first pictures, at full zoom.** Anything
   that moved or changed color and was not asked for is a fault in the change.
   Fix it before reporting.
6. **Run `tests/unit/test_conventions.gd`, `tests/unit/test_table_layout.gd`
   and `tests/unit/test_look_lock.gd`.** If one of the first two fails, the
   change broke a rule; do not edit the test to make it pass. The third is the
   **look lock**: it compares every tab with a record of how it looks
   (`tests/fixtures/look_lock.txt`) and lists what differs. A difference the
   request did not name is a fault in the change. Only when every difference
   was asked for, rewrite the record as the test's header says and commit it
   with the change.
7. **Say in the report** what was rendered, and list every visible difference,
   including the ones that were asked for.

### Extend what exists; do not invent

Before building any UI, find where the game already does the same thing and copy
it. Search `src/ui` for the behavior (`sort`, `header`, `row`, `tooltip`, …) and
read the matches first. A new table follows the existing tables. A new sortable
header follows the existing sortable headers (`src/ui/widgets/company_row.gd`,
`src/ui/screens/stalkleheads/company_picker.gd`). A design brief that does not
name the pattern does not mean there is none.

- **Every column follows the same rule.** If a fix needs a special case that only
  one column has, such as its own column for an arrow, stop. Go back to the
  existing standard instead.
- **This is a pixel-art game.** Icons and marks are sprites, or rects on whole
  pixels. Never draw antialiased polygons, and never use fractional coordinates.
- **Use the owner's art as drawn.** Sprites under `assets/sprites/` are used
  unedited. Never resize, redraw or "improve" them.
- **Mockups are rendered in the real game,** with each column outlined. Do not
  use HTML or SVG imitations. Inspect every render at full zoom before calling
  it correct.
- **Render with the existing shot tools.** `tools/*_shot.tscn` already render
  each screen of the real game from a seeded match. For example,
  `tools/stalkleheads_shot.tscn` covers every StalkleHeads tab, holdings
  included. Each script's header gives the exact PowerShell command and which
  frame shows what. For a mockup, use the matching tool, or add a frame to it.
  Never build a throwaway render scene. Add a new `*_shot` tool only for a
  screen none of them reaches.
- **Change only what was asked.** A request to move something is not a request to
  restyle it.

---

## Testing

Framework: **GUT 9.7.1**, installed at `addons/gut/`. Do not also install gdUnit4 —
one framework only. Full detail in `docs/testing.md`.

Run the suite (config is in `.gutconfig.json`, so no flags needed):

```
<godot> --headless --path "$PWD" -s res://addons/gut/gut_cmdln.gd
```

GUT version compatibility is strict: **9.7.1 is the Godot 4.7.x release**, while
GUT's `main` branch targets 4.6.x. Do not "upgrade to latest" without checking the
table in GUT's README.

`"$PWD"` is the full path of the folder the command is run in. **Never run the
suite with `--path .`:** `tools/news_inbox/pull.ps1` cannot tell which project
such a Godot has open, so it refuses to bring phone news to the PC until it ends.

Tests live in `tests/unit/` (scanned by GUT) with shared helpers in
`tests/fixtures/` (not scanned). `tests/on_demand/` holds the one check that
starts a whole Godot editor; run it only after changing the News Flow tool
(`docs/testing.md`).

- **A test must name the fault a player or the owner would notice. It never
  depends on shipped content, exact wording or counts. If no such fault exists,
  do not write it.** (decisions.md D461.)
- A test that plays a match gets its content from `FixedContent`
  (`tests/fixtures/fixed_content.gd`), never from `src/data/`, so writing news or
  adding a company cannot fail it. Only the few tests of the shipped content
  itself read `src/data/`, and they fail only for a real mistake in it.

- Pure simulation logic gets real unit tests: price movement, splits above 150,
  bankruptcy at 0, dividend payout per mood, loan interest, missed-payment penalties
  (10% / 15% / seizure), the max-loan 25% rule, net worth, tie-breaking.
- Seed the RNG explicitly in every test involving randomness. A test that depends on
  unseeded randomness is a bug.
- Scene-dependent behavior is tested through GUT's scene-tree tests, not asserted
  from a script running outside the tree.
- Cold checkout order: `--headless --import` first, then the GUT CLI runner.
- Add a regression test for a rule bug a player would have noticed.

---

## Documentation (a release gate, not an afterthought)

**The bar: this project must survive losing everyone who worked on it.** Someone who
has never seen the codebase, has no access to the original Unity source, and is
working **without any AI assistance** must be able to read `docs/`, understand both
the game and the code, and continue the work. Documentation that only makes sense to
someone who can ask follow-up questions does not meet the bar.

Practical consequences:

- **Write down the "why", not just the "what".** A successor who does not know why a
  decision was made will undo it. Every non-obvious choice goes in
  `docs/decisions.md` with its reasoning and what it rules out.
- **No machine-specific paths** in documentation meant for a reader, except in
  `docs/development.md`, where they are clearly labeled as one machine's setup.
  Anything else must work on a fresh clone on an unfamiliar computer.
- **No external dependency for understanding.** The original Unity project is *not*
  in this repository and a successor will not have it. Every value extracted from it
  is already written into `docs/game-rules.md`; keep it that way, so the docs stand
  alone.
- **Explain domain terms.** "Stalk", "mood", "the bag", "a static stalk", "yeehaw"
  mean nothing to a newcomer. They belong in `docs/glossary.md`.
- **Prefer prose that explains to comments that label.** A file header saying what a
  file is *for* and pointing at the relevant rules section is worth more than a
  comment on every line.

### The per-phase gate

**A phase in `docs/porting-plan.md` is not complete until its documentation is
updated.** Treat this as part of the phase, in the same way tests are. At minimum,
each phase completion updates:

1. `docs/porting-plan.md` — mark the phase done, record what was actually delivered,
   and note anything that changed scope.
2. `docs/architecture.md` — any new layer, system, or seam, and how it connects.
3. `docs/decisions.md` — every decision taken during the phase, with reasoning.
4. `docs/game-rules.md` — any rule confirmed, changed, or still open.
5. `docs/testing.md` — the new coverage, and what is still untested.
6. `docs/glossary.md` — any new term.
7. `docs/README.md` — the index, if documents were added or reorganized.

A visual code map (the kind published as a shareable page) is also worth refreshing
at each phase boundary, but the markdown in `docs/` is the authoritative copy — it is
what lives and versions with the code.

## Git Hygiene

- `.godot/` is generated import cache — never committed.
- The Steamworks SDK is **not redistributable**; it stays gitignored and is never
  committed, even to a private repo.
- Build output and export artifacts are gitignored.
- `export_presets.cfg` may contain local paths and signing details — review before
  committing.
- Do not commit or push unless asked.

---

## Out of Scope

This project has **no tilemaps, no physics, no 3D, no character movement, and no
sprite animation beyond simple UI feedback.** Guidance about `TileMapLayer`,
`CharacterBody2D`, navigation, or collision layers does not apply here. If a
proposed solution reaches for those, it is the wrong solution.

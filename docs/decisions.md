# Decision Log

Every significant decision, why it was made, and what it rules out.

**Read this before changing anything structural.** The purpose of this file is to
stop a future maintainer — possibly you, in a year — from quietly undoing a
deliberate choice because the reason for it was never written down.

If you reverse a decision here, do not delete the entry. Mark it **Superseded**, say
what replaced it, and add a new entry. The history of why something changed is as
useful as the decision itself.

Format: each entry states the decision, the reasoning, what it forecloses, where it
lives in the code, and what would justify revisiting it.

---

## Foundation

### D1 — GDScript, not C#
**2026-11-14 · Accepted**

Write the project in GDScript rather than Godot's C# support.

**Why.** The author had prior Unity/C# experience, so C# was the intuitive choice, but
the language is not the hard part of learning Godot — the engine model is (nodes,
scenes, `Control` layout, autoloads, resources), and that is identical in both
languages. Choosing C# would have skipped the easy learning and left all the hard
learning in place. Beyond that: C# requires a *separate* .NET build of the Godot
editor plus the .NET SDK; virtually all Godot documentation, tutorials and forum
answers are GDScript, which matters enormously for a first engine; the addon
ecosystem including GUT is GDScript-first; and GDScript hot-reloads while C# needs a
build step on every change, which compounds badly for a UI-heavy game.

**Rules out.** Reusing the original C# source directly (explicitly not wanted — this
is a clean reimplementation). Also rules out C# libraries, and the stronger
compile-time guarantees and refactoring tools that Rider or Visual Studio give C#.
That last cost is real and partly bought back by D18.

**Revisit if.** The project grows large enough that GDScript's weaker cross-file
safety becomes a genuine maintenance drag, or a needed library exists only for .NET.
Performance will never be the reason: the game does integer arithmetic on ten stalks
and ten players, once a year.

### D2 — Pin Godot 4.7.2 exactly
**2026-11-14 · Accepted**

Target `4.7.2.stable.official`, not "4.x" or "latest".

**Why.** Godot minor releases change behavior and break addon compatibility. GUT's
compatibility is pinned to a specific Godot minor (see D17), and Godot 4.7 renamed an
internal header that broke existing GodotSteam builds. "4.3+" in a style guide is not
specific enough to reproduce a working environment.

**Rules out.** Casually upgrading the engine. An upgrade is a deliberate task: check
GUT compatibility, check GodotSteam compatibility, re-run the suite.

**Lives in.** `project.godot` (`config/features`), `CLAUDE.md`, `docs/development.md`.

### D3 — Separate the simulation from the scene tree
**2026-11-14 · Accepted**

All game rules live in `src/sim/` as plain `RefCounted`/`Resource` classes with zero
node dependencies: no `get_node`, no `$Path`, no autoload access, no `await
get_tree()`.

**Why.** This is the single most important decision in the project, and everything
else follows from it. The game *is* its arithmetic — it is a random number generator
with a scoreboard. If the economy can only be exercised by clicking buttons in a
window with two Steam clients running, it will never be properly tested, and subtle
rule bugs will survive the port. The original shipped with six such bugs (see
game-rules.md §14) precisely because nothing could be checked in isolation. It also
directly serves the stated goal of avoiding the original's tight coupling.

**Rules out.** Any convenience that makes a rule depend on a node. If a change makes
`src/sim` reference a node, the change is wrong, however small.

**Lives in.** The whole of `src/sim/`. Enforced by convention and by the tests, which
load no scenes at all.

### D4 — All money is `int`, never `float`
**2026-11-14 · Accepted**

Cash, prices, dividends, loan balances and net worth are integers throughout.

**Why.** The original's observable behavior depends on integer truncation — minimum
loan payments drift by about ±1 a year purely because of it, and the split rounding
rule is an integer operation. Floats would make those outcomes irreproducible and
introduce accumulating error over a 99-year match. Reproducibility is required by D5.

**Rules out.** Fractional currency, percentage-based money arithmetic that is not
explicitly truncated, and any "just use a float for now" shortcut.

**Lives in.** Every money field in `src/sim/` and `src/data/`. Rounding directions are
specified per rule in game-rules.md, not left incidental.

### D5 — All randomness comes from an injected generator
**2026-11-14 · Accepted**

The simulation receives a `RandomNumberGenerator` as an argument. Nothing in
`src/sim/` ever calls global `randi()`/`randf()` or `Array.shuffle()`.

**Why.** For a game built entirely on randomness, this is what makes testing possible
at all. The same settings, seed and player actions must produce an identical match, so
a bug can be reproduced and a rule can be asserted. It is also required for
multiplayer: the host seeds once and that seed is part of match state.

**Rules out.** Convenience calls to global random functions anywhere in the
simulation, including in helpers. `Array.shuffle()` is specifically banned — the event
bag implements Fisher-Yates against the injected generator for this reason.

**Lives in.** `YearResolver.advance_year(state, rng)`, `PriceModel.next_change(...,
rng)`, `EventPool._shuffle(items, rng)`, `GameSettings.rng_seed`.

---

## Architecture

### D6 — Price movement is a swappable strategy
**2026-11-14 · Accepted**

`PriceModel` is an abstract class; `RandomRangePriceModel` is the faithful port.

**Why.** The author's plans include a "StalkleHeads" mode where prices come from
simulated earnings reports, company statistics, industry performance and momentum
across years, rather than a random range. Introducing the interface while there is
only one implementation costs almost nothing; retrofitting it after prices are
threaded through the UI and the network layer would mean pulling the project apart.

**Rules out.** Putting price arithmetic inline in the year pipeline, and any price
rule that cannot be expressed as "given a stalk and the market, return a delta".

**Lives in.** `src/sim/price_model.gd`, `src/sim/random_range_price_model.gd`.

### D7 — The price model receives the whole market
**2026-11-14 · Accepted**

`next_change()` takes the entire `GameState`, not just the one stalk being priced.

**Why.** A planned feature makes *My Mutuals and Me Inc.* behave as a genuine index of
the other stalks, which is impossible for a model that can only see its own stalk. The
signature costs nothing now and enables that later.

**Rules out.** Nothing practical. The current model simply ignores most of what it is
given.

### D8 — Record the year history from Year 0
**2026-11-14 · Accepted**

`GameState.history` accumulates every `YearResult`.

**Why.** This information cannot be reconstructed after the fact — a finished match's
final state says nothing about what a stalk cost in year 3. Planned features (price
charts, year-over-year figures, P/E history, replays) all need it. The cost is one
array append per year.

**Rules out.** Nothing. Note the implication: never "optimise" this away.

### D9 — Content is keyed by `id`, not display name
**2026-11-14 · Accepted**

`StalkDefinition.id` is a `StringName` key; the display name is separate.

**Why.** The original matched stalks by comparing display strings. That is why it
needed a hardcoded `stalkName != "BERRY BONDS FROM DIE HARD"` check, and why an event
could silently fail to find its target. Ids make renaming safe, make validation
possible, and are a precondition for the planned JSON-authored custom stalks.

**Rules out.** Any logic branching on a display name. Behavior that varies per stalk
is a flag on the definition (see `is_price_static`).

### D10 — Behavior comes from data flags, not special cases
**2026-11-14 · Accepted**

`is_price_static` marks BERRY BONDS as immovable, rather than a name check.

**Why.** Same reasoning as D9, and it makes the rule authorable: a second bond could be
added as content with no code change.

### D11 — `YearResult` as an immutable record
**2026-11-14 · Accepted**

A year advance returns a complete record of what it did.

**Why.** It serves four consumers at once, which is why it earns its weight: the UI
animates from it without re-deriving anything; the host broadcasts one object instead
of a stream of deltas; a test can assert a whole year's outcome as a single value; and
the list of them is the match history (D8). Without it, each of those four would
reinvent the same bookkeeping.

**Lives in.** `src/sim/year_result.gd`, `src/sim/stalk_year_change.gd`.

### D12 — Host-authoritative, with transport kept separate
**2026-11-14 · Accepted**

One peer owns the simulation and decides every number. What carries the messages
(ENet now, Steam later) is a separate concern behind `MultiplayerPeer`.

**Why.** Authority on the host is the only defensible model for a game with money in
it — a client must never be able to assert its own cash. Keeping transport separate
means Steam integration is a swap plus a lobby UI rather than a rewrite, which is what
allows it to be deferred to a late phase (D15).

**Rules out.** Trusting any client-supplied amount or price. Every `any_peer` RPC
re-validates server-side, including that the caller owns the player it claims to act
as.

### D13 — Responsiveness without prediction
**2026-11-14 · Accepted**

Buy and sell feel instant through immediate *input acknowledgement* and a local
pre-check — not through optimistic state mutation with server reconciliation.

**Why.** The requirement was that a player clicking Buy never feels ignored. That is a
UI-feedback problem, not a netcode problem. This game is turn-based with no latency
pressure, so full prediction would buy nothing while adding a rollback path,
reconciliation code, and a class of bug where a client briefly believes it owns shares
it does not. An earlier draft of the architecture specified full prediction and was
deliberately simplified.

**Rules out.** The client ever being a second source of truth. The local pre-check is
presentation that happens to be eager; it calls the *same* `TradeRules` function the
host calls for enforcement, so the two cannot disagree.

**Revisit if.** A future mode introduces real-time pressure, which nothing planned
does.

### D14 — A true single-player mode with no Steam dependency
**2026-11-14 · Accepted**

`LocalSession` runs a complete game in-process with no peer and no Steam.

**Why.** The original could only run through a Steam lobby, so it could not be played
or tested without Steam running. Offline play is a genuine new feature, and it makes
the whole game testable without network variables.

---

## Process and phasing

### D15 — Economy first, UI second, Steam last
**2026-11-14 · Accepted**

Phase order: simulation → loans → content → single-player UI → ENet multiplayer →
Steam → polish. See porting-plan.md.

**Why.** Each boundary is chosen, not incidental. The economy comes first because its
bugs are the invisible kind and headless tests catch them cheaply. Content comes after
the logic because authoring 90 events is only safe once a validator exists to catch
typos. Single-player UI precedes multiplayer so the screens can be shaped without
network variables. ENet precedes Steam because it proves the authority model with no
external dependencies, no accounts and two windows on one machine. Steam is last
because it is the most environment-dependent and least automatable part, and by D12 it
is a transport swap.

**Rules out.** Building screens early to have something to look at. This is a real
cost — there is nothing to play for several phases — and it was accepted knowingly.

### D16 — GUT 9.7.1, pinned to the Godot minor
**2026-11-14 · Accepted**

Use GUT, installed from the release zip at version 9.7.1. Do not also install
gdUnit4.

**Why.** GUT is GDScript-native and the de facto standard for Godot 4. Version 9.7.1
is specifically the `godot_4_7` branch release; GUT's `main` branch targets 4.6.x, so
"install the latest" would have produced a version built for the wrong engine. Two
frameworks in one project means two conventions and two runners for no benefit.

**Rules out.** gdUnit4. Also rules out upgrading GUT without checking its
compatibility table.

### D17 — Commit the GUT addon to the repository
**2026-11-14 · Accepted**

`addons/gut/` (259 files, ~3 MB) is committed rather than gitignored.

**Why.** Standard practice for Godot addons, and it makes a fresh clone immediately
runnable with no install step — which directly serves the "someone else can pick this
up" requirement. The size cost is modest and one-off.

### D18 — Untyped declarations are a hard error
**2026-11-14 · Accepted**

`debug/gdscript/warnings/untyped_declaration=2` in `project.godot`, so an untyped
`var` or function signature fails to parse.

**Why.** GDScript's typing is optional, so a style rule in a document drifts. Making
it a parse error means it cannot. This partly buys back the compile-time safety given
up in D1. Inferred types (`var x := 5`) satisfy it.

**Note the asymmetry that motivated the level:** `--check-only` reports warnings set
to level `2` and stays *silent* about level `1`, so anything meant to be enforced must
be level 2. The `unsafe_*` warnings are left at level 1 deliberately — useful in the
editor, too noisy as errors because many engine APIs legitimately return `Variant`.

### D19 — Prefer code and text files over editor actions
**2026-11-14 · Accepted**

Scenes are hand-written as `.tscn` where the node tree is regular; signals are
connected in code; autoloads and settings are edited directly in `project.godot`.

**Why.** Godot's project files are plain text, so anything expressed as a file can be
diffed and reviewed. Work done by clicking in the editor is invisible in a diff and
reproducible only by whoever clicked. This also substantially reduces how much Godot
UI the author has to learn. Editor work is reserved for genuinely visual tasks: theme
authoring, fiddly container layout, importing art and audio.

**Rules out.** Using the editor's Signal panel for anything dynamic.

### D20 — Documentation is a release gate
**2026-11-14 · Accepted**

A phase is not complete until its documentation is updated. The docs must be usable
by someone with no access to the original authors, no copy of the Unity source, and
no AI assistance.

**Why.** Explicit project requirement. It changes what has to be written down: not
just *what* the code does but *why* (hence this file), domain vocabulary (hence the
glossary), machine-independent setup (hence development.md), and a routing entry point
(hence docs/README.md). Documentation that assumes a reader who can ask follow-up
questions does not meet the bar.

**Lives in.** `CLAUDE.md` under "Documentation", repeated as a gate in
porting-plan.md.

---

## Rule divergences from the original

These are places where the port deliberately does *not* match the original game.
Full detail in game-rules.md §14.

### D21 — Range endpoints are inclusive
**2026-11-14 · Accepted**

A stalk's stated price range includes both ends.

**Why.** The original used C# `Random.Next(min, max)`, which excludes `max`, so its
own stat blocks were wrong: *strYker!!!* could never actually gain 42 in a bull year
despite the board saying 42. Godot's `randi_range()` is inclusive, so a naive port
would have changed the math silently in one direction or the other. The displayed
numbers clearly *intend* inclusive ranges, so the port is inclusive — but as a
documented, tested choice rather than an accident.

**Lives in.** `RandomRangePriceModel.next_change()`, with endpoint-reachability tests.

### D22 — Splits round up
**2026-11-14 · Accepted**

An odd price halves upward: 153 becomes 77.

**Why.** This is what the original's *live* code path does. A second, dead
`SplitStalks()` function in the original rounds down; it is commented out of the call
chain. The live behavior is what players experienced, and it matches the author's
stated preference.

### D23 — Special events do not repeat
**2026-11-14 · Accepted**

Events are drawn without replacement from a shuffled bag per mood, refilled and
reshuffled only once empty.

**Why.** The original never removed a drawn event from its pool, so events could fire
in consecutive years. A defined exhaustion policy is genuinely needed: a 99-year match
has roughly 58 bull years against only 45 bull events.

### D24 — Events targeting a bankrupt stalk are skipped, not consumed
**2026-11-14 · Accepted**

A drawn event whose target has already failed is passed over and left in the bag; if
no candidate is viable, the year simply has no event.

**Why.** In the current model an event affects exactly one stalk, so a dead target
makes it a no-op — announcing a price change that does not happen is worse than
announcing nothing.

**Important forward note.** This decision lives inside the event-selection strategy
(`EventPool`), *not* in the year pipeline, specifically so that StalkleHeads mode can
choose differently. Once an event also moves an industry or the wider market, firing
it despite a dead target may be the right call. Keep that boundary.

### D25 — Fix the original's event off-by-one
**2026-11-14 · Accepted**

The original drew with `rng.Next(Count - 1)`, making the last event in each pool
unreachable. Two of its ninety events could never fire. The port draws from the whole
pool.

### D26 — Failed purchases must say why
**2026-11-14 · Accepted**

Validation returns a player-facing reason; the UI must show it.

**Why.** The original failed silently when a purchase exceeded available cash, showing
only the maximum affordable as placeholder text in the input field. Silent failure is
the single most confusing thing a UI can do.

**Lives in.** `TradeRules.validate_buy()` / `validate_sell()`, which return an empty
string for "allowed" or a reason string.

---

## Phase 2 — loans

These reproduce surprising original behavior rather than diverging from it. They are
recorded because each one looks like a bug and a future maintainer would otherwise
"fix" it.

### D27 — One loan per player for the whole game
**2026-11-14 · Accepted**

A player who has taken a loan can never take another, even after paying it off in
full.

**Why.** This is what the original does. `doesPlayerHaveLoan` is set `true` when a
loan is issued and is **never** set back to `false` — the only line that would reset
it is commented out, and the UI gates the borrow button on `!doesPlayerHaveLoan`.
Verified across every assignment to that flag.

It looks like an oversight rather than a design choice. It is reproduced anyway,
because the port's job is to ship the game that existed, and changing it would alter
the strategy of a long match substantially: a player could otherwise borrow, repay,
and borrow again at a higher net worth, compounding leverage.

**Rules out.** Treating a settled loan as freeing the slot. In the port the presence
of a `LoanState` on a player means "has ever borrowed", so `PlayerState.owes()`
exists separately to answer "currently owes money".

**Status: kept for the faithful port, with the review deferred.** The owner's
decision (2026-11-14) is to keep this behavior as it shipped and to decide whether
to change it **when the advanced "StalkleHeads" mode is designed** — not before. So
this is not an open question for the port; it is a settled choice with a scheduled
review point.

When that review happens, the things to weigh:

- Allowing repeat borrowing lets a player borrow, repay, and borrow again against a
  higher net worth, compounding leverage across a long match. That is a real strategic
  change, not a tidy-up.
- The advanced mode already intends more financial depth (earnings, industries,
  indices), so repeat borrowing may fit it better than it fits the faithful port.
- If both behaviors are wanted, it belongs in `GameSettings` as a toggle rather than
  a code change, so the original mode stays faithful.

The change itself is one condition in `LoanRules.validate_take_loan` — the
`player.loan != null` check. Everything else already distinguishes "has borrowed"
from "owes money", so nothing downstream assumes a single loan.

### D28 — Term counter starts at 11, and the first year is interest-only
**2026-11-14 · Accepted**

A new loan is created with `years_remaining = 11` while its opening minimum payment
is amortized over **10** years, and with `paid_this_year = true`.

**Why.** Both are the original's values. The year-end pass decrements the counter
before assessing anything, so the extra year is consumed immediately; and the
already-paid flag is how "your first payment is next year" avoids counting an instant
miss. Together they produce the clean result that the advertised ten-year term really
is ten payments, landing exactly on zero — see game-rules.md §9.2.1.

**Why it is recorded.** Starting the counter at 10 looks obviously correct and is
wrong: every payment figure comes out different, and the schedule stops landing on
zero. An earlier draft of game-rules.md documented a trace built that way, and the
error was only caught when the implementation was traced against the real source.

**Rules out.** Any "tidying" of these two initial values without re-deriving the whole
schedule and updating the test fixture.

---

## Phase 3 — content

### D29 — A stalk and its events are one authorable unit
**2026-11-14 · Accepted**

`StalkDefinition` carries `bull_events` and `bear_events` directly, so one `.tres`
per stalk holds the stalk and all ten of its special events. There are no separate
event-pool files.

**Why.** The planned custom-stalk feature is explicitly described as "a template for
a new stalk… would also contain the special events related to the stalk, if the user
wants any", loaded from JSON. Bundling matches that shape exactly: adding a stalk is
adding one file, and nothing else needs editing. It also keeps the file count at ten
instead of ninety-plus, and makes a stalk removable without leaving orphaned events
behind.

The alternative — separate `bull_events.tres` / `bear_events.tres` collections —
would have scattered a stalk's definition across three files and made the future JSON
importer awkward.

**Rules out.** Events that are not attached to a stalk. An event always names a target
(`target_stalk_id`), which is now redundant with where it lives — deliberately, so
the validator can catch a mismatch rather than the game silently firing an event that
can never apply. See D31.

**Lives in.** `src/data/stalk_definition.gd`, `src/data/stalks/*.tres`.

### D30 — Content load order is sorted, not directory order
**2026-11-14 · Accepted**

`ContentLibrary` sorts loaded stalks by `id`.

**Why.** `DirAccess.get_files()` order is not guaranteed across platforms or
filesystems, and stalk order affects iteration inside the simulation. The determinism
contract (D5, architecture.md §8) requires that the same seed produce the same match
on any machine, which it would not if content loaded in a different order on Linux
than on Windows.

**Note.** This is load order, not display order. How the board is arranged on screen
is a UI concern for Phase 4, and will likely want an explicit field rather than
alphabetical ids.

### D31 — The content validator refuses to vouch for bad content
**2026-11-14 · Accepted**

`ContentLibrary.load_from()` always returns a library; callers check `is_valid()`.
Validation collects *every* problem rather than stopping at the first.

**Why.** Content is the easiest part of this project to get quietly wrong: ninety
events referencing ten stalks by id, where a single typo in a target id produces an
event that can never fire and reports nothing. The original had exactly that class of
bug — its event draw silently excluded the last event of each pool. Validation at
load turns a silent content bug into a loud one.

Collecting all errors rather than failing fast is for the author's benefit: someone
adding a stalk sees everything wrong with it in one run.

**What it checks.** Duplicate stalk and event ids, missing ids, missing display names,
non-positive starting prices, inverted or negative ranges, events whose target does
not match the stalk they live on, events in the wrong mood list, zero-change events,
missing flavor text, and events attached to a static-price stalk.

---

## Phase 4 — the user interface

### D32 — `GameSession` is a Node, not a RefCounted
**2026-11-14 · Accepted** (supersedes the shape sketched in architecture.md §5)

The session base class extends `Node` and lives in the scene tree.

**Why.** The later `HostSession` and `ClientSession` must issue `@rpc` calls, which
requires being a Node with a `MultiplayerAPI`. An earlier draft of architecture.md
described `GameSession` as a `RefCounted`, which would have forced a change to the
UI's contract the moment multiplayer arrived. Making it a Node now costs nothing —
`LocalSession` simply ignores the tree — and means the screens do not change in
Phase 5.

**Rules out.** Nothing practical. Note that `src/sim` is still node-free; this is the
layer above, where nodes are allowed.

### D33 — Loans stay off until the loan panel exists
**2026-11-14 · Accepted**

The default solo game sets `loans_enabled = false`.

**Why.** Loans are fully implemented and tested, but there is no UI to take one,
make a payment, or see the minimum due. A player given a game with loans enabled and
no way to interact with them would simply accumulate missed payments and be
bankrupted by a mechanic they never saw — the exact kind of thing the owner called
out in the rules: the game must never penalize a player for something it hid from
them (game-rules.md §9.5).

Better absent than present and unreachable. Flipping the flag is a one-line change
once the panel exists.

### D34 — The playing screen is the main scene, for now
**2026-11-14 · Accepted · superseded in part by D35, the same day**

`run/main_scene` points at `gameplay_screen.tscn`, which builds a default solo game
if nothing injects a session.

**Why.** It makes the game runnable and playable at the end of increment 1 rather
than waiting for a menu. The screen taking an injected session *or* building its own
is also what lets the scene tests drive it with a fixed seed.

**Revisit when.** The main menu lands in increment 2 and becomes the main scene.
`GameplayScreen.setup()` already exists for the menu to call.

### D35 — Screens are container-rooted, with no anchors anywhere
**2026-11-14 · Accepted** (supersedes part of D34)

Every screen's root node is a `MarginContainer`, not an anchored `Control`. The only
anchored nodes left in the project are inside the loan panel's full-screen overlay.

**Why.** The first version of the playing screen anchored a `Control` and nested an
anchored `MarginContainer` inside it, and produced dead space at the top and bottom of
the window. A container root is laid out by Godot against the viewport automatically,
so there are no anchors, offsets or `layout_mode` values to get wrong. Verified by
measuring the computed layout at 1024×600, 1280×720 and 1920×1080 — all three now fill
exactly.

**Rules out.** Free-positioned UI. Everything on screen is placed by a container,
which is also what makes the layout survive window resizing.

### D36 — A board's column header IS the row widget
**2026-11-14 · Accepted**

`StalkRow.configure_as_header()` and `HoldingRow.configure_as_header()` turn a row
into the header above its list, instead of a separately built header.

**Why.** The hand-built header had six children where the row had seven, so the row
lost 10px more to separations and **every column sat 20px out of alignment**. Sharing
the scene makes that class of bug impossible: the columns cannot drift because they
are literally the same columns.

A second cause had to be handled too. The header sits *outside* the scroll container
so it stays put while the list scrolls, which means it is not narrowed by the
scrollbar the list reserves — producing an 8px offset whenever a scrollbar was
present, and none when it was not. Both scrolls therefore show their vertical bar
permanently and each header is inset by exactly that width.

*Amended by D174:* the bar now shows only when the list overflows; its width is
still reserved, so the inset is unchanged.

**Lives in.** `src/ui/widgets/stalk_row.gd`, `holding_row.gd`,
`gameplay_screen.gd::_inset_header_for_scrollbar()`. A scene test asserts the
alignment so neither cause can regress.

### D37 — The year panel always holds its space
**2026-11-14 · Accepted**

The special-event panel is always visible, with a placeholder when no event fired.

**Why.** Showing and hiding it reflowed the whole screen, so everything below jumped
down whenever an event occurred. Reserving the space costs one line of text and the
layout becomes stable. It also gave somewhere to put the year summary — dividends,
splits and bankruptcies — which previously happened invisibly and made a doubled
share count look like a bug.

### D38 — "Play again" is a new market, not a replay
**2026-11-14 · Accepted**

The result screen's *Play again* reuses the chosen settings but clears the seed.

**Why.** Replaying an identical market is a debugging feature, not a game. Someone who
typed a seed to reproduce something can type it again from the menu; someone pressing
*Play again* wants another go. The finished seed stays on the result screen so it can
be noted first.

### D39 — Follow the original's layout, not its construction
**2026-11-14 · Accepted**

The port copies the original's *layout decisions* — what information exists, how it
is grouped, what sits next to what — and rebuilds *how* it is made.

**Why.** Those two were conflated for several rounds, at real cost. Where things go
came from designing and playing the game, and reinventing it solved a problem that
did not exist. How it was built — managers reaching into text fields, prefabs wired
by dragging, UI state duplicated from game state — is exactly what the port exists to
avoid.

`docs/ui-reference.md` records the original's structure, read out of its scenes and
prefabs, and is the answer to "what goes where". Consult it instead of guessing.

Three places deliberately diverge: the layout is container-driven so it survives
resizing, rejected actions always say why, and the UI holds no state of its own.

### D40 — A 640×360 pixel grid with Terminus
**2026-11-14 · Accepted · superseded in part by D77 and D78, 2026-11-16**

> The window size is now chosen from a resolution list (D77) and the window is fixed, not resizable (D78).

Reference resolution **640×360**, `stretch/mode = viewport`, `scale_mode = integer`,
and **Terminus TTF** at size 12 giving an exact 6×12 cell.

**Why 640×360.** It scales by whole numbers to every common 16:9 resolution (×2 to
720p, ×3 to 1080p, ×4 to 1440p, ×6 to 4K), so pixels are never resampled. The
previously used 768×432 only lands cleanly on 4K — at 1080p it needs ×2.5.

**Why Terminus.** It is monospace, it is OFL 1.1 so it can live in the repository, it
is pixel-exact at size 12 (6×12) and 24 (12×24), and it ships box-drawing glyphs and
arrows, which a terminal UI wants for panel rules and direction indicators.

**Why a grid at all.** The target is a pixel-art Bloomberg terminal. A character grid
turns every layout question into "how many characters", which is what makes the thing
buildable; a proportional layout at arbitrary pixel widths is what made the earlier
attempts churn.

**Rules out.** Fractional sizes anywhere in the UI, and proportional fonts. Godot
needs no addon for any of this — `scale_mode = integer` plus nearest-neighbor
filtering and the font import settings (antialiasing, hinting and subpixel
positioning all off) is the whole setup.

**Note on the earlier font.** Quadlet was considered and rejected on license grounds:
it forbids placing the font files in a public repository. Terminus has no such
restriction.

---

## Still open

Not yet decided. Resolve one by replacing it with an entry above.

- **Long-game softening tunability** — currently exposed in `GameSettings`; whether
  those thresholds should be player-visible options is undecided.

---

### D41 — Nothing but built-in types crosses the wire
**2026-11-14 · Accepted**

Every network payload is a `Dictionary` of ints, bools, strings and arrays,
encoded field by field in `StateSync`. No `Resource`, no `RefCounted`, no
`StalkState`.

**Why.** Godot *can* send script objects over RPC, but only with object decoding
enabled on the `MultiplayerAPI` — and that lets a remote peer instantiate
arbitrary classes in this process, which is a remote code execution primitive. It
stays off. Hand-written encoding is the price.

**What it rules out.** Adding a field to `PlayerState` or `YearResult` no longer
replicates it automatically; `StateSync` has to list it. That is a real
maintenance cost, paid deliberately. `test_state_sync.gd` walks the whole payload
asserting nothing in it is an `Object`, so a forgotten object field fails a test
rather than being silently dropped at runtime.

---

### D42 — Replicate whole snapshots, not deltas
**2026-11-14 · Accepted**

After any authoritative change, each client is sent a complete (redacted)
snapshot of the match, rather than a description of what changed.

**Why.** Ten players, ten stalks, and state that changes when somebody clicks a
button: a snapshot is well under a kilobyte and arrives a handful of times per
year of play. Delta encoding would save nothing measurable and introduces the one
failure mode this design most wants to avoid — a client whose state has silently
drifted from the host's, which is invisible until it affects a decision.

**What it rules out.** This would be the wrong choice for anything real-time or
with large state. If the game ever grows a per-tick element, revisit it. Note the
snapshot deliberately excludes match history: each `YearResult` is broadcast once
as it happens and clients accumulate their own, so history costs nothing per
snapshot. The cost is that **joining a match in progress is not supported** — a
late joiner would have no history. The original did not support it either.

---

### D43 — The rules moved out of the session into `MatchAuthority`
**2026-11-14 · Accepted**

`LocalSession` used to validate and apply actions itself. That logic now lives in
`MatchAuthority` (`src/sim`, a `RefCounted`), and both `LocalSession` and
`HostSession` own one.

**Why two reasons, either sufficient.** First, `LocalSession` is a `Node`, so the
old arrangement broke the rule in `CLAUDE.md` that the economy must not depend on
the scene tree. Second, and more practically: the host needs exactly the same
validate-and-apply logic. Duplicating it would mean offline and hosted play could
drift apart, and such a drift would be invisible in single-player testing —
precisely the bug class that is worst to find late.

**What it rules out.** `MatchAuthority` may never emit a signal or touch a node;
it returns a rejection reason and the session decides how to say it. The
refactor was verified by the existing `LocalSession` tests passing unchanged,
since the public interface did not move.

---

### D44 — Both networked sides share one script for every `@rpc`
**2026-11-14 · Accepted**

`NetworkedSession` declares every remote method once. `HostSession` and
`ClientSession` override ordinary, non-`@rpc` handler methods instead.

**Why.** Godot routes an RPC by node path and method name: a call on the host's
`Session` node invokes the method of that name on the client's `Session` node. The
two ends must therefore agree exactly on the set of remote methods and their
modes. Declaring them in one place makes that agreement structural. Declaring them
separately on each side would make a typo or a mismatched transfer mode into a
silent "the call just never arrives", which is miserable to debug.

It also side-steps the question of whether `@rpc` configuration survives being
overridden in a subclass — nothing is overridden.

**What it rules out.** The handler indirection (`_rpc_buy` calls
`_on_buy_requested`) is one extra hop per call, and every RPC exists as a method
on both sides even though only one ever receives it. The unused side is a no-op
rather than an error, so a stray packet arriving during shutdown is harmless.

---

### D45 — A client-to-host RPC carries no player id
**2026-11-14 · Accepted**

Requests from a client name the stalk, the amount, the receiver of a yeehaw —
never who is acting. The host derives that from
`multiplayer.get_remote_sender_id()`.

**Why.** The usual advice is "validate that the caller owns the player they claim
to be". Not sending the claim at all is strictly better: there is no field to
forge, so the check cannot be forgotten at a new entry point added later. The
authority property holds by construction rather than by review.

**What it rules out.** The host cannot act on behalf of a client (there is no way
to express it), which is fine — nothing in the game needs that. It also means the
peer-to-player map on the host is load-bearing: a peer with no slot has its
packets dropped rather than being treated as some default player.

---

### D46 — A disconnected player keeps their slot in the match
**2026-11-14 · Superseded by D47, the same day**

When a peer drops, its `PlayerState` stays in the match with its cash and
holdings, and the slot becomes reclaimable.

**Why it was chosen.** Removing the player would change the economy for everyone
still playing: net worth comparisons, dividend payouts and the all-players-ready
gate all count players, so a disconnect would silently rewrite the match. Leaving
the slot looked like the conservative option.

**Why it was wrong.** It was conservative about the wrong thing. The ready gate
counts every player, so a dropped player **deadlocked the year** — the remaining
players could ready up forever and nothing would happen. Protecting the standings
at the cost of the match being unplayable is the wrong trade, and the owner called
it straight away. Kept here because the reasoning is still the reasoning behind
*retaining the portfolio* in D47; only the roster part was mistaken.

---

### D47 — A dropped player leaves the roster but keeps their portfolio
**2026-11-14 · Accepted, and amended by D110 on 2026-11-18** (supersedes D46)

**Read D110 first if you are looking at this code today.** The *question* D47
answers is still the right question and its two-part answer is still the
reasoning the code runs on: a dropout must not deadlock the year, and their
position must not be destroyed. What changed is the mechanism. D47 achieved the
first by removing the player from `state.players`, which was the cheap way to
stop the gate waiting on them and took them out of the economy as a side
effect. D110 keeps them in `state.players` and makes the gate skip them
instead, so the position is not merely retained but still live. Everything
below stands as written except where it says a dropped player is removed from
the active roster.

When a peer drops, its player is removed from `state.players` — out of the ready
gate, the rankings, dividends and net worth comparisons. The `PlayerState` object
itself stays alive in the host's `_roster`, holding its cash and holdings, and the
slot can be reclaimed to resume it.

**Why.** Two separate questions were conflated in D46, and they have different
answers:

- *Should they still block the year?* No. A match that cannot continue is worse
  than a match whose standings changed. This is what fixes the deadlock.
- *Should their position be destroyed?* No. Removal from the roster and
  destruction of the portfolio are not the same act, and keeping the position
  costs one array.

So the player is set aside rather than deleted. That distinction is what makes
both planned successors cheap: a bot taking over a vacant slot, and a
disconnected player rejoining to resume their own position (porting-plan Phase 8).

**Rejoining is not implemented, and the retained position is inert.** An earlier
revision of this entry claimed a vacated slot could be reclaimed and the
portfolio resumed. That was wrong twice over: nothing could reach it, because a
latecomer is turned away once the match starts (D48), and handing a vacated slot
to *whoever turns up next* would let any arrival claim a dropped player's
portfolio, since the host has no way to tell a reconnecting player from a
stranger. The slot-reclaim path has been removed rather than left as a trap.

So nothing reads the retained position today. It is kept because discarding it is
irreversible while keeping it costs one array, and because both planned
successors need it — see porting-plan Phase 8. The owner's call on 2026-11-14
was to defer rejoining until Steam, which is the right point: Steam IDs are what
make "is this the same person" answerable.

**What it ruled out, and no longer does.** A player who dropped lost their
place in the standings for any year that resolved while they were away,
including dividends they would have been paid. That was accepted here as the
price of a match that keeps running — "there is no way around that without
pausing the match for everybody, which is the thing D46 got wrong". The claim
was wrong: there was a third way, which is to leave them in the economy and
take them out of the gate. See D110. A departure is now also a trigger for the year
to resolve — `_advance_if_everybody_is_ready()` is called from the disconnect path
as well as the ready path, because a drop can be the last thing a year was waiting
on.

**Where it lives.** `HostSession._on_peer_disconnected` and `_forget_player`.
`_rebuild_active_players` and the second roster list it maintained are gone;
see D110. Tests in `test_networked_session.gd` cover it, including the deadlock
itself.

---

### D48 — The roster is whoever is in the lobby at Start
**2026-11-14 · Accepted**

A host opens a lobby as the only player. Players are created as they arrive, and
the roster is fixed when the host presses Start. Latecomers are turned away with
a reason.

**Why.** The first version sized the match up front from a list of names, leaving
unclaimed slots waiting. That reproduced the D46 deadlock by a second route: the
ready gate counts every player, so a match set up for four with two people
present could never advance a year. Creating players on arrival removes the
possibility rather than guarding against it — there is no such thing as an
unclaimed slot.

It also means the menu has no "number of players" control to get wrong, and that
a solo host can simply press Start.

**The handshake.** A slot is created when a peer *introduces itself*, not when
the socket connects, because the player's chosen name arrives with the
introduction. Creating it on connection would show a placeholder name for a frame
and then rename it.

**What it rules out.** Joining a match in progress, which was already ruled out
by D42 — clients accumulate their own history and a latecomer would have none.
Also any pre-arranged seating: player ids are assigned in arrival order, so `p1`
means "second to arrive", not a particular person.

**Readiness means two things**, either side of Start: "ready to begin" in the
lobby and "advance the year" in the match. They share `PlayerState.is_ready`, so
the year gate is disabled while the lobby is open and Start clears the flags.
Without that, a lobby of ready players would resolve year 1 before anybody saw
the board.

---

> D49 to D75 appear here in reverse order, newest first. D76 resumes ascending order.

### D75 — A separate release preset, and an upload script that does not upload
**2026-11-16 · Accepted**

**A second export preset, `Windows Release`.** The everyday build and the build
a player installs are not the same artifact and should not overwrite each
other in the same folder. The release preset writes to `..\stalks-release\`
and excludes `tests/`, `addons/gut/` and `.gutconfig.json`.

Measured, not assumed: the debug pack holds 556 resource paths, 248 of them
GUT and 56 of them tests. The release pack holds 209 and none — 4.1 MB
against 5.7 MB. Shipping a test framework to players is not a crime, but it is
a third of the pack and it tells anybody who opens it where the seams are.

**`tools/steam_upload.ps1` writes SteamPipe's two build scripts and stops.**
It does not upload. Uploading needs a Steam password and a two-factor code
that only the owner can type, and a failed upload is far easier to read when
the command that caused it is on screen. `-Run` is there for when that stops
being interesting.

**The build scripts are generated, not committed.** They carry a depot id read
off the partner site and an absolute path to one machine's build folder.
Neither belongs in a repository that is meant to make sense on a fresh clone.

**Three refusals, because each one is a mistake that is silent otherwise:**

- a content folder without an `.exe` and a `.pck` uploads happily and breaks
  on install
- `steam_appid.txt` in the build folder ships a development-only file, against
  Valve's own guidance; the preset excludes it, this catches a hand-copied one
- `-Branch default` publishes to everybody who already owns the published
  game. It needs `-AllowDefaultBranch` as well, so it cannot be a typo

**The depot id is not guessed.** It is conventionally the App ID plus one, and
that convention is not a guarantee. `publishing.md` says where to read it.

**What it rules out.** An upload from CI, or from here. Publishing the port
over the published Unity build is a decision about a store page, existing
owners and their achievements — not a build step, and nothing in this
repository should be able to do it by accident.

---

### D74 — Settings is a third tab, and failures say what went wrong
**2026-11-15 · Accepted**

Two things, both about what the title screen tells you.

**Settings sits beside Create Game and Join Game**, as a third tab rather than
behind a cog. That is the owner's own description of this screen: make a game,
join a game, settings. It holds the effect volume and nothing else — display
options can join it when somebody wants them.

The volume had existed, persisted and applied itself at startup since D71,
with nothing on screen able to change it. This is the control that was
missing.

**Moving the slider plays a clip**, which is the original's behavior: its
settings screen played `bull2` on every change. Bearable here because the
slider steps in fives, so a full drag is twenty sounds rather than one per
frame — the same step is why saving on every change is a handful of writes
and not hundreds.

**The name field is hidden under Settings.** Nothing there is done under a
name, and a field with no purpose invites a player to wonder what it is for.

---

**Failures say what went wrong.** Every error from the network layer used to
reach the screen as a bare number: *"Could not listen on port 42420 (24)"*.
That helps nobody — not the player, and barely the person receiving the
screenshot, since nobody knows which enum 24 belongs to either.
`Transport.describe_error` turns the codes this layer can produce into a
clause, and unknown codes keep their number rather than being given an
invented sentence.

**A taken port is `ERR_CANT_CREATE`, not `ERR_ALREADY_IN_USE`.** Found by
writing the obvious mapping and watching the end-to-end test fail with "the
connection could not be opened" — which is true, useless, and exactly what a
player hitting the commonest networking failure would have been told. The
generic description cannot name the cause, because on the client side the same
code means something else, so `EnetTransport` decides that one itself.

**"See the log" is gone.** A broken install used to be reported as *"The
game's content is broken — see the log"*, which is advice a player cannot
take: there is no log window and the file is somewhere nobody has told them
about. It now names the thing they can actually do, and the detail still goes
to the log for whoever is debugging.

**Amended the same day, from play.** Two things in here were wrong.

**The preview must not play on every step of a drag.** Reported: "the previous
sound clip keeps playing when the new one starts — this creates a delay or
echo effect, and makes it difficult to tell what the actual volume you are
setting will be". Exactly right, and the cause is that the clip is longer than
the gap between steps, so a drag stacks previews and the only part at the
volume you chose is the tail. Two changes: the clip is played when the slider
is **let go** (`drag_ended`), and the preview has a **player of its own** so a
new one stops the last rather than sounding over it. A change made without a
drag — the arrow keys, a click on the track — has no release to wait for and
previews immediately, which is why the dedicated player is needed as well as
the deferral and not instead of it.

A third fix followed from testing the first two: a clip still sounding when a
drag *began* rode the volume up and down with the slider, because moving the
bus moves everything on it. That is right for a mixer and wrong for feedback,
so grabbing the slider now silences the last preview. A drag is quiet
whatever was happening before it.

The original played a clip on every change, so this is a place where copying
the original was the wrong instinct: its slider and this one do not have the
same step size or the same clip length.

**A client cannot be told "nothing was listening".** The A9a test step written
above asked for a sentence naming an address after joining one with nothing on
it, and that is not what happens — reported as "I don't understand what this
is saying". ENet is UDP: `create_client` on a valid but dead address returns
`OK`, because there is nobody at the far end to refuse it. Probed rather than
assumed: a dead `127.0.0.1` opens fine, while `nope`, `1.2.3` and
`999.999.999.999` all fail with `ERR_CANT_CREATE`.

So the only failure `open_client` can report is an address that could not be
resolved, and it now says so by name: *"Could not find nope. Check the address
for a typo."* A valid address with nothing on it is reported by the join
timeout instead, twelve seconds later, which is why that message is about the
host and not the address.

**What it rules out.** A settings screen of its own, for now. One tab holding
one row does not need to be a whole screen, and making it one would be
building the thing the owner declined twice.

---

### D73 — The year history shares the result screen rather than the board
**2026-11-15 · Accepted**

The result screen has two tabs over one list: **FINAL STANDINGS** and **YEAR
BY YEAR**. The second is one row per year — the year, its mood, what you were
worth at the end of it, and what the market did.

**The original had no such view.** This is a port addition, so the shape was
chosen rather than copied, and the plan's note that the groundwork was "laid
for charts" is what it answers.

**Nothing new crosses the wire.** Every machine already keeps the history: a
client appends each year's result as it arrives and the host keeps its own.
The feature is entirely presentation over data that was already there, which
is why it needed no RPC and no change to `StateSync`.

**On the result screen, not the board.** The board is dense already and its
bottom bar is full; adding a control there is the kind of unasked-for change
that has gone badly in this project before. The result screen is also where
the question actually gets asked — "how did that happen?" is a thing you
wonder when it is over.

**Tabbed over the standings, not added below them.** The card is 520x310
inside a 640x360 window and there was no room for a second list. A tab costs
one row.

**What it rules out, for now.** Looking at the history *during* a match. If
that is wanted it needs somewhere on the board to live, which is a layout
question rather than a data one.

**A quiet year says "A quiet year..."** (the owner's words, 2026-12-04; it
first read "a quiet year") rather than leaving the column blank, because a
blank cell reads as missing data.

**Two faults the rendering caught that the assertions could not.** The verdict
read "**You wins**" — the solo player is literally called "You", and that is
the first line of the screen every single-player game ends on. And the column
headings ran together as "NET WORTHWHAT HAPPENED": the gap was real but six
pixels, which at this font is narrower than a space. Both were found by
photographing the screen, not by testing it, which is the argument for
`tools/history_shot.gd` existing at all.

---

### D72 — Sound is an autoload, and plays what the original played
**2026-11-15 · Accepted**

`AudioService`, registered as the `Audio` autoload, owns six players on an
`SFX` bus and the effect volume. The board asks it for a mood when a year
resolves, for breaking glass when anything goes under, and for a yeehaw when
one is given.

**An autoload, which this project is otherwise sparing with.** CLAUDE.md names
audio as a service that earns one, and it does: sound is triggered from more
than one screen and belongs to none of them. It stays thin — players, clips
and a volume, no game rules.

Both the autoload and the bus layout were registered by editing
`project.godot` directly, as CLAUDE.md asks. Two things follow that are easy
to trip over. **The editor needs the project closed and reopened** before a
hand-added autoload appears under Project > Project Settings > Globals.
And **Godot strips comments out of `project.godot`** the next time the editor
saves it, so the reasoning for anything registered there has to live in a
docstring or here, not in the file itself — the comments originally written
beside these two entries were gone by the following day.

**Two details from the original that a reimplementation loses by default**,
both read out of `GameplayManager.RpcPlayBearOrBullSounds`:

- A mood plays **two clips at once**. `bull1` and `bull2` together, `bear1`
  and `bear2` together. Layered, not alternated, and not one of them.
- A bankruptcy plays breaking glass **and** a scream, together, and **once per
  year** however many stalks went under. The original used a
  `bankruptThisTurn` flag; here the year's result arrives once, so the guard
  is structural rather than a variable.

Nothing plays for a split, or for buying and selling. That is the original's
choice and not an omission.

**Six voices**, because a yeehaw can land in the same frame a year resolves:
two mood clips, two bankruptcy clips and a yeehaw is five. Players are reused
round-robin rather than searched for a free one, which with clips this short
is both simpler and less likely to find none.

**Zero means silence, not quiet.** Godot's bus volume is in decibels, so a
naive percent-to-dB conversion leaves 0% faintly audible. It is special-cased
to the bottom of the mixer.

**The files are the original's, copied on the owner's instruction.** They were
left out until asked for, because this repository is public and at least two
of the seven are recognisable stock sounds of unknown licensing — the same
reason `reference-images/` is gitignored. That is the owner's call to make and
they made it.

**Tested without listening.** A headless run uses a dummy audio driver, so
"did it make a noise" is not a question a test can ask; which clip each player
was handed is. That is where both inherited details live, and both are the
kind a later change would quietly reduce to one clip. The board's end is
tested separately, because a correct service nobody calls sounds exactly like
no service at all — confirmed by removing the call and watching it fail.

**What it rules out.** Positional audio, music, and per-sound volumes. There
is one bus and one slider's worth of state, and Master is left free in case
music ever arrives.

---

### D71 — Preferences are kept on disk, and the game leaves cleanly when closed
**2026-11-15 · Accepted · amended the same day**

`UserSettings` keeps preferences in `user://settings.cfg` — Godot's
equivalent of Unity's PlayerPrefs, written as a named file rather than hidden
in the registry. Closing the window discards the session properly instead of
vanishing.

**Amended within hours.** The first version also remembered the Create Game
fields: years, starting cash, loans, invite-only and the game's name came back
next session. The owner asked why, and there was no good answer — defaults
plus editable controls already did the job, and a remembered year limit means
the title screen stops *showing* the game's actual defaults, permanently, with
nothing on screen to say so. That is the same objection that had already got
the seed excluded, and I failed to apply it to the other five fields. Removed;
`test_the_title_screen_remembers_nothing` keeps it out.

What survives is the mechanism, which the phase genuinely needed: nothing in
this game had ever been written to disk, so "mixer and volume settings" had
nowhere to live. The volume is now the only thing in the file, and the bar for
adding anything else is high.

**The first piece of Phase 7, and a prerequisite for the rest of it.** The
phase asks for "mixer and volume settings", and there was nowhere to keep a
volume: nothing in this game had ever been written to disk.

**Closing the window does not ask.** Clicking the X is not a keystroke
somebody hits by accident, and a confirmation in front of a window that is
already going away is an argument with somebody who has finished. Escape asks
because it is reversible; this is not.

**What it does do is leave properly.** Before this, closing the window skipped
`_discard_session` entirely: a host's Steam lobby was never marked shut and
its peer was never closed, so the lobby survived until Steam noticed it was
empty. `auto_accept_quit` is off and `NOTIFICATION_WM_CLOSE_REQUEST` does the
tidying before quitting.

**What it rules out.** A settings screen. There is nothing in here a player
chooses twice, and the owner has not asked for one; when volume arrives it
will need one, and this is the store it will use.

---

### D70 — Achievements are decided by pure rules and reported by a thin node
**2026-11-15 · Accepted**

`AchievementRules` (`src/sim/`) takes a match and returns the ids earned. It
has never heard of Steam. `AchievementReporter` (`src/net/`) watches a session
and hands whatever it returns to `SteamService`, which does nothing at all
when Steam is not running.

**Why the split is sharper here than elsewhere.** Every rule in `src/sim/` is
pure so it can be tested without a window; this one has a second reason. The
only other way to check an achievement is to unlock it for real on somebody's
Steam account, and because the App ID is the published game's (D57), that is
permanent and public. An achievement cannot be un-earned one test at a time
— `resetAllStats(true)` wipes the lot or nothing. So the thresholds have to
be right *before* anything is ever sent, which means they have to be provable
without sending anything.

**Per-player and local.** Each machine judges its own player from the replica
it already has. Nothing crosses the wire, no RPC was added, and a client does
not wait on the host to be given anything. The host is authoritative over the
economy; it is not authoritative over somebody else's Steam account.

**Holdings are remembered from before each year**, because `YearResolver` sets
a bankrupt stalk's shares to zero. Asking the current state whether you held
the stalk that just went under would answer no, every time, and
`SSS_BANKRUPT` would never unlock — silently, since Steam does not complain
about an achievement you simply never set. The reporter keeps the previous
holdings and `AchievementRules.for_year` takes them as an argument rather than
reaching for live state.

**Everything reached, not only what was just crossed.** A returning player
whose Steam stats are already past a threshold from the original game is given
those achievements the first time they finish a match here. Setting one that
is already set is harmless, which is what makes this safe.

**Deliberately untested.** The owner declined to test them, and was right to:
testing would unlock achievements on their own account for the published game.
28 tests cover the thresholds instead. What is unproven is the wiring — that
Steam receives what the rules decide — and that is one `setAchievement` call
behind a `_initialised` check.

**What it rules out.** Achievements awarded by the host on a client's behalf,
and any achievement that depends on something only the host can see. Every one
of the 25 is decidable from what a player's own machine already knows, which
is not a coincidence — the original worked the same way.

---

### D69 — Getting into a lobby belongs to the screen host, not to a screen
**2026-11-15 · Accepted**

`Main.join_online_game(lobby_id)` owns the whole business of getting into a
Steam lobby and then into the match inside it. The online games list only
emits which lobby was picked.

**Because there are three ways in and only one has a screen attached.** You
can pick a game from the list; you can accept an invite while the game is
running, with the list nowhere in sight; and you can accept an invite while
the game is **closed**, in which case Steam launches it for you. The list
screen used to call `join_lobby` and wait for `lobby_joined` itself, which
works for exactly the first of those.

**An invite from cold is a command-line argument.** Steam starts the game with
`+connect_lobby <id>`. That is parsed by `SteamService.lobby_from_command_line`
and acted on in `Main._ready` before anything else happens — deliberately not
through `LaunchArgs`, which ignores everything in a release build so that a
shipped game cannot be made to auto-host by a stray argument. An invite has to
work in precisely the build `LaunchArgs` refuses to read.

**Sending an invite opens Steam's own dialog**
(`activateGameOverlayInviteDialog`), rather than building a friend list.
Steam's picker already knows who is online, who owns the game and how to word
an invitation; `inviteUserToLobby` would need a Steam id we have no screen to
collect. The lobby's INVITE button emits `invite_requested` and knows nothing
about how inviting works, like every other control on it.

**Any member may invite, not just the host**, so the button is shown for an
online match rather than for a hosted one.

**Invite-only lobbies** are `k_ELobbyTypePrivate` at creation. A private lobby
is never returned by a lobby list search, so "invite only" and "not listed"
are the same switch rather than two. The setting has been in
`game-rules.md` §2 since the port began and was the only one there with no
implementation.

**What it rules out.** Inviting somebody to a match already under way. The
host shuts the lobby on Start (D68), so an invite sent afterwards leads to a
lobby that refuses the join — reported now as "That game is not open to new
players" rather than a bare code.

---

### D68 — A Steam lobby cannot be destroyed, so the host shuts it instead
**2026-11-15 · Accepted · extends D67 · amended by D104, D105 and D106**

**Amended 2026-11-18.** The fact below is unchanged and is the foundation of
host migration: a Steam lobby outlives its owner, and Steam promotes another
member by itself. What changed is the conclusion drawn from it. The sentence
below saying this game has no host migration and is not getting any was
reversed by the owner on 2026-11-18 - see D104 - and shutting the lobby down on
the way out now happens only when the host is the last member in it (D106).

When the host leaves, they call `setLobbyJoinable(false)` and set the lobby's
`state` to `playing` **before** calling `leaveLobby`. Members are told the host
has gone by `lobby_chat_update`, and leave too, at which point Steam disposes
of the lobby itself. This game has no host migration and is not getting any:
the host leaving ends the match.

**This replaces a guess.** D67 was written without reading Steamworks'
documentation — the twelve-second join timeout in it was a number I chose,
and the comment justifying it was written after the fact. The owner asked
where it came from, and whether a host could simply tell Steam to destroy the
lobby. Both were fair questions and I had not looked.

**What the documentation actually says**, from
`partner.steamgames.com/doc/api/ISteamMatchmaking` and the matchmaking feature
page:

- **There is no destroy or delete call.** "Once all users have left a lobby,
  it is automatically destroyed." So a host cannot end a lobby; it can only
  stop being in it.
- **Ownership migrates automatically and cannot be prevented.** "There always
  one lobby owner — if the current owner leaves, another user in the lobby
  will become the owner automatically."
- **`setLobbyJoinable(false)`** stops new members, including invited ones, and
  per the documentation takes the lobby out of search results.
- **`lobby_chat_update`** reports a member entering, leaving, disconnecting,
  being kicked or being banned, as a bitfield.

**So "the host leaving kills the lobby" is a thing the game does, not a thing
Steam does.** The sequence above is as close as the platform allows, and the
lobby's last moments belong to clients who are already on their way out.

**Steam lobby ownership is not this game's host.** When the host leaves, Steam
hands the lobby to somebody else within milliseconds. A client therefore
cannot ask `getLobbyOwner` who the host was — by the time it asks, the answer
has changed. `Main` records the owner's Steam id when it joins and compares
departures against that.

**The timeout stays, demoted.** `lobby_chat_update` covers the case that was
actually reported, and joining a lobby that no longer exists was already
covered by `lobby_joined`'s response code. The clock now catches only what
neither of those does — a host who stops responding without leaving. Twelve
seconds is still an arbitrary number, and it is now in a place where being
arbitrary costs little.

**Both shutting mechanisms are used**, which is not redundancy: they stop
different things. `setLobbyJoinable` blocks somebody holding an invite or a
stale lobby id; the `state` key is what the browser's own string filter reads.
One caveat recorded honestly: the sentence about non-joinable lobbies being
excluded from search came from a summary of the page rather than text I could
read verbatim, whereas string filters on lobby data are plainly documented.
Keeping both means the part I verified carries the result either way.

**What it rules out.** Host migration. If it is ever wanted, the lobby is the
wrong place to build it — Steam has already moved the lobby on by then. It
would need the game to nominate a successor and the clients to reconnect to
them, which is Phase 8 work and much larger than it sounds.

---

### D67 — A join gives up on a clock, and a started game leaves the list
**2026-11-15 · Accepted**

A client that has opened a socket but not been welcomed gives up after
`ClientSession.JOIN_TIMEOUT_SECONDS` (twelve). While it waits, the lobby says
"Connecting to the host..." and its Ready button is disabled. Separately, a
host marks its Steam lobby `state=playing` when the match starts, and the
browser lists only lobbies still reading `state=open`.

**Two faults from the same session, both about a player being offered
something that is not there.**

**1. A host leaving mid-join left the client stuck for ever.** It showed the
ordinary "Waiting for the host to start" and a Ready button that answered
"Not connected." to every press. Nothing said anything was wrong; LEAVE was
the only way out.

Over ENet this could not happen: a host that goes away produces
`connection_failed` or `server_disconnected`, and the lobby already acts on
both. **Over Steam it does not.** The peer-to-peer session simply stops
carrying traffic, and nothing tells the client. So a signal-based fix would
have worked on the transport that was not broken and not on the one that was.

A clock catches every way of not arriving, including ones neither transport
has thought of yet. Twelve seconds because Steam's relay can take several to
negotiate a route, and a false failure is worse than a slow one.

**The Ready button is disabled while waiting**, which is the smaller half of
the fix and the half a player notices first. A control that refuses every
press reads as a broken game; a disabled one with "Connecting..." beside it
reads as a game that is working.

**2. Games already under way were still listed as joinable.** Joining one put
the player through a lobby and back to the title screen a few seconds later,
when the host refused them. The refusal was right — `HostSession` has always
turned away a latecomer, because a client accumulates its own history (D42)
and somebody arriving at year 5 has none. Offering the game at all was the
fault.

**Marked with lobby data rather than `setLobbyJoinable`,** because the browser
already filters on lobby data for the game tag, so this is one more string
filter on a request that was being made anyway, and it is visible to anybody
debugging a lobby from Steam's own tools.

**What it rules out.** Joining a match in progress, which was already ruled
out, and is now ruled out one step earlier. If a rejoin ever arrives (see
porting-plan Phase 8) this filter is what it has to change: a lobby would need
a third state, open to the player who dropped out of it and closed to
everybody else.

---

### D66 — Steam names the players; the host names the game
**2026-11-15 · Accepted**

In an online game every player is named by their Steam account. The title
screen's **Your name** field applies to local games only, where there is no
account to ask. Separately, the host names the **match**, and that name heads
the lobby on every machine in it and labels the row in the online games list.

**Three faults, found in the first game after the title screen was rebuilt,
and all three are mine from that rebuild or older than it.**

**1. Steam players showed as "Player".** The old menu asked
`SteamService.persona_name()` when hosting or joining a Steam match. The
rebuild replaced that with the name typed on the title screen, which defaults
to the stand-in "Player". Worse, a name typed for an unrelated local game
earlier in the session was still in the field, so it became your name in a
Steam lobby — which does not read as a bug, it reads as a deliberate choice
somebody made for you.

The fix is not a better fallback. It is that **the field has no say at all**
in an online game, so `host_online_requested` no longer carries a name and
`browse_online_requested` carries nothing. A value that is only sometimes
honored is worse than one that is never sent: the first is confusing, the
second is explainable. The field's placeholder now says where it applies.

**2. There was no way to name a game.** A lobby was always
`"<persona>'s game"`, hardcoded at the point Steam created it. A player could
name themselves but not the thing they were making, which is backwards — your
name is already on your Steam account, and the match is the thing other people
are choosing between in a list.

`game_name` is a **`GameSettings` field**, not Steam lobby data, because it has
to reach the clients and the settings already do: they travel in the opening
snapshot. Steam lobby data only reaches somebody browsing, not somebody
already in the lobby, so a heading built from it would be blank for everyone
who had joined. It also means a local game has a name, which Steam metadata
could never give it.

Blank is allowed, and `Main._name_the_match` fills it in from whoever is
hosting — for an online game, that is the Steam account, which the title
screen has not asked about and should not have to.

**3. The lobby was headed "LOBBY" or "JOINED".** A word for which end of the
connection you were on. You know which end you are on; you pressed the button.
It now reads the name of the match, which is the thing a heading is for and is
the same on both machines.

**And the host is marked**, as "(Host)" after their name in the rankings and
on the result screen, on every machine. It rests on one rule — the host is
always the first player — which is now written once as
`GameState.host_player_id()` rather than spelled `players[0]` by each screen
that wants it.

The first attempt used a leading `*` and put the explanation in a tooltip, on
the grounds that the column is only a few characters wide. The owner's answer
was that a symbol nobody can read without hovering is not a marker, and that
the width was my problem to solve rather than theirs to decode. Both tags go
in one bracket — "(Host, you)" rather than "(Host) (you)" — which is where
the width saving actually comes from.

**What it rules out.** Playing online under a name of your choosing. That is a
real thing some games offer, and if it is ever wanted it belongs next to the
online controls and labeled as an alias — not as a field that silently
overrides your Steam identity, which is what it had become.

---

### D65 — Create Game owns the settings; the kind of game is a choice on it
**2026-11-15 · Accepted · replaces D62**

One **Create Game** panel holds every match setting — years, starting cash,
loans, seed — and three ways to begin with them: single player, host online
through Steam, host on the local network. **Join Game** holds the list of
online games and a direct address for a local one, and no settings at all.
There is no Steam screen.

**What was wrong.** The title screen had SOLO / HOST / JOIN tabs with the
settings on the first two, and a separate "Play on Steam" screen with a HOST
button and no settings. Steam is how this game is actually played; hosting
locally exists so two windows can be tested without Steam running. So the
configuration lived on the development path and was absent from the real one,
and a Steam match was hosted with a default `GameSettings` — ten years, loans
**off** — whatever the player had chosen.

**D62 did not fix that.** It carried the settings across and put a read-only
summary on the Steam screen. That made loans work and left the shape wrong: a
game was still being created on a screen whose job is finding games, by a
player looking at numbers they could not change, chosen on a screen they had
left. The summary was an admission that the player could not see where they
were. The owner's objection, which is the right one: *when you make a game,
the settings should be there.* I could not name a single game that splits them
this way, and did not look for one before shipping it.

**The original did it the other way**, and this project's own
`game-rules.md` §2 records it: these were "lobby settings", chosen where the
game was made. The reference material said so and I departed from it without
noticing.

**Steam is a transport, not a menu item.** "Play on Steam" was a category
invented to hold the Steam code, not something a player wants to do. A player
wants to make a game or find one. Which transport carries it is a detail of
*how*, so it is a button on Create Game, and the list of games to join does
not care at all.

**Settings are read once and used three ways.** `chosen_settings()` serves all
three buttons, so they cannot drift apart. The failure mode this replaces was
exactly a second path with its own idea of the settings.

**What it rules out.** Changing the settings after a game exists. A lobby is
created from settings, so by the time anyone is in it they are fixed; to
change them, leave and make another. If in-lobby editing is ever wanted it is
a real feature — host-only controls plus a push to every client — not a
tweak to this.

**Also fixed by the same change.** Hosting and joining locally are now plain
options rather than the only visible way to play, and `src/ui/screens/
steam_browser/` became `online_games/`, because a folder named after the
transport is the same mistake in the file tree.

---

### D64 — Escape backs out, and the screen host decides what that means
**2026-11-15 · Accepted**

Escape on the playing screen or in a lobby asks "leave the game and go back to
the title screen?" and, on a yes, does. Escape on the Steam browser or the
result screen goes straight back — there is nothing to lose. Escape on the
title screen does nothing.

**Why it exists at all.** There was no way out of a match. The owner found this
the obvious way: "You need to add a way to exit to the title screen so I don't
need to restart the game every time." Every repeat of a test meant killing the
process and starting the game again.

**Why it lives on `Main` rather than on each screen.** What to back out *to* is
the screen host's business. The screens are deliberately ignorant of one
another (architecture.md §6), so a screen cannot know what is behind it. `Main`
does.

**How the overlays get out of the way.** Godot delivers unhandled input from
the deepest node upwards, so the loan panel and the confirmation overlay —
both descendants of the current screen — see Escape before `Main` does and
mark it handled. Shutting a panel therefore closes the panel, rather than
asking whether you want to abandon the game. The loan panel gained its own
Escape handler for exactly this reason.

**Why it asks.** Leaving a match cannot be undone: there is no rejoin yet
(porting-plan.md), so a host who leaves ends the game for everybody and a guest
who leaves forfeits a portfolio. A single keystroke should not do that silently.

**What it rules out.** A pause menu. There is nothing else a player would want
from one — no settings to change mid-match, nothing to save — so a menu
with one item on it would be ceremony. If settings or a save ever appear, this
becomes that menu.

---

### D63 — The bottom bar reserves its tallest shape and never changes height
**2026-11-15 · Accepted**

The message column keeps room for its worst case at all times: one line for the
loan reminder, two for the news line, one for the refusal line. Labels with
nothing to say are blanked rather than hidden.

**Why.** The owner, after a two-machine game: "The bottom bar is larger for
Year 0 than subsequent years due to amount of text. It should be static." The
year-0 explanation wraps onto a second line where later messages fit on one, so
the bar was 57px at year 0 and 42px afterwards — and the boards above it
jumped down fifteen pixels to fill the gap, once per game plus every time a
loan reminder came or went.

**The number comes from the theme**, not from a pixel count written into the
scene: `_reserve_bottom_bar_height` multiplies the font's line height by the
label's `max_lines_visible`. A pixel count would be correct until somebody
changed the font, and then wrong in a way nothing would catch.

**The cost is honest.** The bar is now permanently as tall as its year-0 shape,
which is about a sixth of a 360px-high screen. That is the price of a layout
that does not move, and it is the shape the player already saw at year 0.

**What it rules out.** Letting the bar grow for an unusually long message. A
third line of news would be clipped rather than shown, because the alternative
is the thing this decision exists to prevent. If a message ever genuinely needs
three lines, raise the reserve — do not make it conditional.

**Checked.** `test_the_bottom_bar_holds_one_height_for_a_whole_match` walks a
match through year 0, two ordinary years, borrowing, a payment falling due, a
refusal on screen, settling the loan and the final year, and insists on one
height throughout. Both halves of the fix were confirmed to be load-bearing by
removing them one at a time and watching it fail.

---

### D62 — The title screen's settings travel to a Steam match
**2026-11-15 · Superseded by D65 the same day**

> Kept for the reasoning about what was broken, which is still accurate. The fix was not: it carried the settings to a screen that should not have been creating games at all. See D65.

`MainMenu.steam_requested` carries a `GameSettings`. `Main` keeps it and hosts
the Steam match with it. The Steam browser shows a one-line summary of what
HOST would start, and says where to change it.

**The bug this fixes.** From the owner's first Steam game: "as far as I could
tell, there was no way to enable loans for a steam lobby... setting the game
settings on the non-steam page, then clicking join steam, did not carry over
the game settings."

They did not carry over. The browser had no settings of its own, and
`_last_settings` was only ever filled in by starting a solo game or hosting a
direct one — so arriving at the browser from the title screen left it null,
and hosting fell back to `GameSettings.new()`. That default has
`loans_enabled = false`, so **every Steam match ever played had loans off**, no
matter what the title screen said.

**Why the browser does not get its own settings controls.** A match is
configured in one place. Two sets of controls for the same settings is two
places for them to disagree, and the title screen's are the ones the player has
already filled in. The browser states what it would use instead, which is the
part that was actually missing: the old screen was silent, so there was nothing
to notice.

**Why a summary and not just the carry-over.** The carry-over alone would have
fixed the behavior and left the screen just as opaque. The owner's words were
"there was no way to enable loans" — the complaint is as much about not being
able to see the settings as about their not being applied.

**What it rules out.** Changing the settings after a Steam lobby exists. The
lobby is created before the session, so the settings are already fixed by then;
to change them, back out and start again.

---

### D61 — Every screen that can lose a connection says so
**2026-11-15 · Accepted**

`GameplayScreen` listens for `ClientSession.connection_lost` and emits
`connection_ended`, which `Main` turns into a return to the title screen
carrying the reason. It also listens for `HostSession.player_left` and says who
has gone.

**The bug.** From a two-machine game: "if host leaves, client just gets 'Not
connected' message in the game. They should be told the host left and that they
will return to the main menu."

"Not connected." is what `ClientSession._may_act` says when a client tries to
act with no seat. The board itself never noticed anything: it stayed up, fully
drawn, looking live, and answered every click with a refusal. The only way out
was to kill the process.

**Why it had been missed.** The lobby screen has handled this since the kick
was added (D49), and the lobby is where a connection was expected to fail. The
playing screen had the identical exposure and nothing connected the signal.
This is the third variation on the same theme — see D50, where a swapped-out
screen kept listening, and D51, where the board never connected
`ready_state_changed` at all. **A screen that does not connect a signal fails
silently and looks exactly like a screen with nothing to report.**

**So both ends of the chain are now tested separately**: that the board emits
when the host's peer closes, and that `Main` has something connected to it. A
screen emitting into nothing passes the first test on its own.

**No reconnection**, so there is nothing to offer and nothing to decide: say
what happened and hand back to the title screen. A rejoin is still future work
(porting-plan.md), and when it arrives this is where the offer belongs.

**The host side is informational only.** The host keeps playing — that
already worked — but a player who leaves simply vanished from the standings,
which reads as a fault. `HostSession.display_name_of` exists because a departed
player is off `state().players` by the time the signal arrives, while still in
`_roster` with their portfolio (D47).

---

### D60 — Readability rules are checked by a test, not by memory
**2026-11-15 · Accepted**

`tests/unit/test_conventions.gd` scans `src/` as text and fails on patterns
`CLAUDE.md` forbids: an inline `func` connected to a signal, a signal connected
to another signal's `.emit`, a conditional expression split across lines, a
leftover substitution placeholder, a stray `print`.

**Why.** The project had two kinds of rule and only one kind held. Static
typing is enforced in `project.godot` and has never drifted. The naming and
readability rules lived only in `CLAUDE.md` and drifted badly: eighteen signal
connections written in the forbidden style, over weeks, by the author of the
rule, without being noticed until the owner read the code and said it looked
like nonsense.

Same project, same author, opposite outcomes. The only difference was whether a
machine checked. That is strong enough evidence to stop relying on intent.

**The specific code that prompted it:**

```gdscript
_kick_button.pressed.connect(func() -> void: kick_requested.emit(_player_id))
```

Three things wrong at once, and all of them invisible to someone learning the
engine: the behavior is buried inside the wiring, the function has no name to
search for, and `_ready()` — Godot's "this node now exists" callback — sits
right above it, colliding with the game's own idea of a player "readying up".

**What it rules out.** The checks are crude text scans and will occasionally be
wrong about something legitimate. When that happens the answer is to look hard
at whether the rule is right, and change the rule and the check together — not
to add an exception so the scan goes quiet.

**It is also a documentation gate.** A rule added to `CLAUDE.md` without a
check is a rule that will be broken. Add both or neither.

---

### D59 — Steam's waiting happens in the UI, not in the Transport interface
**2026-11-15 · Accepted**

`SteamService` (a Node) does everything asynchronous: initializing Steam,
creating a lobby, joining one, listing them. `SteamTransport` is constructed
only once a lobby exists, and turning that lobby into a `MultiplayerPeer` is
immediate. The `Transport` interface did not change.

**Why.** Steam lobbies are asynchronous — `createLobby` returns nothing and the
answer arrives on a signal — while `EnetTransport.open_server()` answers on the
spot. The obvious move was to make `Transport` asynchronous for everybody, with
a signal or an `await`. That would have rewritten the interface, both
implementations, `Main`, the harness and every networked test, to accommodate
one implementation.

The alternative is better and smaller: the waiting is a *UI flow*, not a
transport concern. A human clicks "Host", watches a lobby get made, and then
there is something to play on. So the lobby browser owns the waiting, and the
transport is handed a lobby id that already exists.

What makes this fit rather than dodge: `SteamMultiplayerPeer.host_with_lobby()`
and `create_client()` are both synchronous. The asynchronous part really does
belong before the transport, not inside it.

**Why `SteamService` is created on demand and is not an autoload.** An autoload
would initialize Steam for every run, including offline play and every test.
The port's whole point is that it works with Steam closed (D14), and the suite
must pass on a machine with no Steam client and no plugin.

**Amended 2026-11-16: it is now started at launch, and still is not an
autoload.** Initializing Steam takes long enough to see, and it was happening
on the click that opens the lobby list, so Join Game visibly stalled the first
time it was opened in a session. Reported from play. `Main.warm_up_steam()`
does it in `_ready` instead, where the pause hides inside the time the window
takes to appear, and skips it entirely under the headless display server so the
suite still never touches Steam. The paragraph above ruled out one line more
than it had to: not being an autoload is what keeps Steam out of the tests, not
being started late.

**What it rules out.** A transport that has to negotiate before it can produce
a peer does not fit this interface — it would have to do that negotiation in
its constructor's caller, as Steam now does. If a future transport cannot, the
interface has to change then, deliberately, rather than being made
asynchronous now on speculation.

---

### D58 — The GodotSteam plugin is committed, the SDK never is
**2026-11-15 · Accepted**

`addons/godotsteam/` is committed in full, including the Valve redistributable
libraries it bundles. The Steamworks SDK stays ignored, as does
`steam_appid.txt`.

**Why these are different things.** The earlier `.gitignore` treated anything
matching `steam_api*` as SDK material and blocked it. That conflated two
unrelated things:

- The **Steamworks SDK** — headers, tools and docs from the partner site — is
  not redistributable and must never be committed anywhere.
- The **redistributable libraries** (`steam_api64.dll` and friends) are
  designed to ship with a game. GodotSteam bundles them in its own public
  release zip, and its `.gdextension` file lists them as hard dependencies.

**The state it was in was the worst of both.** The blanket rules would have
committed 24 of the plugin's 31 files and silently dropped the 7 it depends
on, so a fresh clone would get a plugin that fails to load in a way that looks
like a build problem rather than a missing file. Two negation rules fix it, and
they sit directly under the rules they modify with the reasoning attached.

**Why commit rather than ignore.** The alternative puts a manual download
between a stranger and a working checkout, which is exactly what the
documentation bar for this project exists to prevent. The cost is a few MB of
binaries that are already public.

**What it rules out.** The plugin is now pinned at the committed version
(4.24). Upgrading means replacing the folder deliberately rather than each
machine drifting to whatever it last downloaded — which is the better failure
mode, since a GDExtension mismatch shows up as a crash on load.

**Also learned here:** the SDK download is not needed to develop or run at all,
only to upload a build. The setup instructions said otherwise and sent the
owner to the partner site for nothing; corrected in steam-integration.md 3.3.

---

### D57 — Reuse the original's Steam App ID, 1821800
**2026-11-14 · Accepted**

The port ships under the existing App ID rather than a new one. Owner's call,
confirmed against `steam_appid.txt` in the original project.

**Why.** The store page, its reviews, and every achievement players have already
unlocked carry over. A new App ID would mean a fresh store page with no reviews
and the Steam Direct fee again, for a game that is the same game.

**It also makes accepting an invite untestable until the port is uploaded.**
Found on 2026-11-15, when invites were first tried. Steam's "Join game" and
`+connect_lobby` launch **the build Steam has installed for 1821800**, which
is the published Unity original — so an invite accepted on a development
machine starts the old game, whatever is running locally. *Sending* an invite
works and was confirmed; accepting one cannot be tried until the port is what
that App ID installs, which means a Steam branch upload. Nothing can be done
in code about this. A new App ID would not have had this problem, which is a
cost of this decision nobody foresaw when it was taken.

**Achievements are the opposite case**, and the difference is worth knowing.
They do not go through Steam's launcher: a locally run build that initializes
as 1821800 *is* that app as far as the API is concerned, so `setAchievement`
would unlock on the real account, for the published game, permanently. That
makes them testable here and unpleasant to test here. See D70.

**What it rules out, and this is the important part.** The achievement ids are
no longer ours to choose. Whatever the partner backend holds is correct, and a
name that disagrees with it does not error — it silently never unlocks. The
same goes for the stat names the counters use.

That turns the original's casing bug from a wart into a live hazard. It sets
both `SSS_WIN_ONE_GAME` and `SSS_Win_One_Game`, and both `SSS_LOSE_ONE_GAME` and
`SSS_Lose_One_Game`, because Steam's names are case-sensitive and the author was
hedging.

The win pair is settled by reading the original more closely: its only live call
is `SetAchievement("SSS_Win_One_Game")` — the shouting version is commented out
— so that is the spelling real players have actually unlocked, and therefore
what the backend holds. The lose pair sets **both** on consecutive lines, so one
is a no-op and the source cannot say which. That is the single remaining
unknown, recorded in `Achievements.UNCONFIRMED_CASING`.

**Where it lives.** `src/data/achievements.gd` is the catalog, with every
trigger condition written down; `tests/unit/test_achievements.gd` fails if two
ids ever differ only by case again.

---

### D56 — A session is handed a transport; it never builds one
**2026-11-14 · Accepted**

`HostSession.host()` and `ClientSession.join()` take a `Transport` and ask it
for a `MultiplayerPeer`. `EnetTransport` is the only implementation today;
`SteamTransport` is Phase 6.

**Why.** "Steam is a transport swap, not a rewrite" was the reason Steam was
deferred to a late phase, but the sessions built an `ENetMultiplayerPeer`
themselves, so it was a claim rather than a property of the code. It is now
structural: nothing above the transport knows what carries the match, down to
the lobby, which asks for a `joining_hint()` rather than branching on whether
to print a port or an invite.

`tests/unit/test_transport.gd` stands a host and a client up on a transport that
is deliberately **not** ENet, using a real `OfflineMultiplayerPeer`, so the
property is tested rather than asserted in a comment.

**ENet stays after Steam arrives.** Direct connection is how the automated tests
run — they cannot depend on a Steam client being installed — and it serves LAN
play and anyone outside Steam. A transport is a choice, not a migration.

**What it rules out.** A transport cannot need arguments at connect time: each
is constructed with what *it* needs (a port, later a lobby id), because ENet and
Steam disagree about what "where" even means. It also means a transport that
connects asynchronously, as Steam lobbies do, must report that through the
peer's own signals rather than by blocking in `open_server`.

---

### D55 — An overlay closes when its errand is done
**2026-11-14 · Accepted**

The loan panel closes itself after a successful borrow or payment, reporting
what happened on the board behind it. A *refused* attempt keeps it open and
shows the reason inside the panel.

**Why.** Borrowing left the panel open, where it switched to its pay controls —
so the moment you took a loan you appeared to be asked for money you had just
received. The panel is somewhere you go to do a thing, not a screen you inhabit;
when the thing is done it should hand you back to the game.

**The refusal half was a real bug, not a nicety.** `action_rejected` wrote to the
board's message line, which the open panel covers. A borrow refused for being
over the 25% limit reported its reason somewhere the player could not see it.
Refusals now go to whichever surface the player is actually looking at.

**What it rules out.** Paying twice in a row now takes two trips through the
panel. That is the right trade against the confusion of it staying open, and
the second trip is one click.

**Note for any future overlay**: a panel that covers the message line owns its
own error reporting. This is the second time a message has been delivered where
it could not be read — see D54 for the first.

---

### D54 — Only a refusal is cleared by a state change, and only your own
**2026-11-14 · Accepted**

The board's message line keeps an informational message when state arrives; only
a rejection is swept away, and only when the change was the local player's. The
same rule governs clearing a half-typed quantity.

**Why.** Reported from play: a client never saw "Host wants a yeehaw!", though
it saw its own dividend messages. The board cleared its message on *any* state
change, and the host follows every broadcast with a state push — so on a client
the message was wiped in the same frame it appeared. Hosting hid it entirely,
because the host never pushes state to itself.

The second half was found while fixing the first: the amount fields were also
reset on every state change, so a half-typed quantity vanished whenever anybody
else traded.

**What it rules out.** A rejection shown to one player now outlives another
player's action, expiring on its own timer instead. That is the right trade: a
message that disappears before it is read is worse than one that lingers.

**The pattern, for the third time.** Host and client differ in *what arrives and
in what order*, not in what the code says. Anything driven by a signal needs
checking on the side that receives the most of them.

---

### D53 — Ending a year with a loan payment due asks first
**2026-11-14 · Accepted**

Pressing Ready with an outstanding payment opens a confirmation naming the
penalty. Saying yes goes ahead.

**Why.** The payment stays *advisory* — game-rules 9.5, and the game must never
take the choice away. What was wrong was that the cost was invisible at the
moment of choosing: the nag sat in the bottom bar, easy to miss, so a player
could lose 10% of a loan balance without ever registering that there was a
decision. Asking is not blocking; it is making the choice visible at the point
it is made.

The message names the actual consequence — 10%, 15%, or seizure on the third
miss — because "are you sure?" without a consequence is noise. The percentages
are derived from `LoanRules`' multipliers rather than written out again, so what
the player is shown cannot drift from what they are charged.

**Built as a widget, not `ConfirmationDialog`.** Godot's dialog opens a real OS
popup window, which escapes the 640x360 viewport and breaks the pixel grid
(D40). `ConfirmPanel` is an ordinary `Control` inside the game's own resolution,
styled by the shared theme, following the overlay pattern the loan panel already
uses.

The safe button takes focus, so a stray Enter cannot commit to the costly
option, and Escape dismisses.

---

### D52 — An unanswered yeehaw does not outlive the year
**2026-11-14 · Accepted**

A pending yeehaw request is cleared when the year advances.

**Why.** The original never cleared it — the flag was set on request and
unset only on give. So one ask that nobody answered left every player's button
reading "Give Yeehaw" for the rest of the match, and nobody could ask again.
That is a wart rather than a design, and a new year is the natural place to let
a social gesture lapse.

**What it rules out.** A request cannot span a year boundary, so "ask now,
answer after the year resolves" does not work. Nobody wants that.

---

### D51 — Readying up is reversible, and always visibly acknowledged
**2026-11-14 · Accepted**

Pressing Ready on the playing screen toggles rather than latching, and the board
reacts to `ready_state_changed` — the button becomes "Waiting...", the other
players' dots update, and the status line names who is being waited for.

**Why.** Reported from a real two-window game as "couldn't interact with the game
at all". The board never connected `ready_state_changed`, so pressing Ready
changed nothing whatsoever on screen. In a solo game the year advances the
instant you press it, so the gap never showed; in a networked one the screen
simply stopped responding, which reads as broken rather than as waiting.

Two separate faults, which is why the symptom was so total: no acknowledgement
that the press registered, and no way to undo it. `_on_ready_pressed` hard-set
`true`, so a player who readied by accident was stuck waiting for a year they
did not want to start.

**What it rules out.** Readiness can no longer be treated as a one-way latch, so
anything that assumes "ready means ready for good" is wrong. That is the right
way round: the lobby already toggles, and the two screens disagreeing about what
the same button means would be worse.

**The general lesson, which is the valuable part.** Solo play hides every bug of
this shape, because in solo the local player is the only one and every action
resolves immediately. Any control whose effect depends on *another* player needs
its own test with a real second peer. Four tests in `test_client_board.gd` now
cover this one, and all four were confirmed to fail without the fix.

---

### D50 — A screen stops listening the moment it leaves the tree
**2026-11-14 · Accepted**

`LobbyScreen` and `GameplayScreen` disconnect from the session in `_exit_tree()`,
and refuse to rebuild their rows when not inside the tree.

**Why — this is a crash fix, not tidiness.** `Main` swaps screens with
`remove_child` followed by `queue_free`, and `queue_free` is deferred to the end
of the frame. A replaced screen is therefore still alive, and still connected to
the session, when the next signal arrives.

That is not theoretical. `HostSession.start_match` sends `match_started` and then
a state broadcast. On a client the first swapped in the playing screen and the
second reached the lobby already on its way out; it rebuilt its player rows while
detached from the tree, where `_ready` never runs on a newly added node, so every
`@onready` in those rows was null and the client died mid-swap. From the outside
it looked like "the client didn't load anything".

**This is the third appearance of deferred `queue_free`** in this project — after
sold-out holdings rows lingering, and `Main._swap` needing `remove_child` rather
than only queueing. It is the single most reliable way to be wrong in this
codebase, and the pattern is always the same: the object is gone logically and
present actually.

**What it rules out.** A screen cannot keep a session subscription across being
detached and re-attached; `_attach` and `_detach` have to stay symmetrical, and
adding a signal to one means adding it to the other. That is a real maintenance
cost and worth it.

**Verified by removing the fix.** The first regression tests written for this
passed *with the fix removed*, because they poked the session with a buy at year
0 — which is rejected, and a rejection broadcasts no state. They were rewritten
to reproduce the real sequence and confirmed to fail without the fix. A
regression test that has not been seen to fail is not evidence.

---

### D49 — Start waits for everybody; the host removes anyone holding it up
**2026-11-14 · Accepted**

The host's Start button is disabled until every other player has readied up. The
host does not ready up themselves — pressing Start is their readiness. To get out
of a lobby held up by somebody who has wandered off, the host **removes** them.

**How this arrived.** The first version gave the host a READY button that did
nothing: they could press Start regardless, and Start clears every flag anyway.
The owner found that in the first real two-window test. The fix for the dead
button was easy; what it exposed was the real question, which is whether a
not-ready player should be able to hold the match shut.

I argued no, and made Start always available, on the grounds that one idle player
would otherwise deadlock the lobby — this project having walked into that exact
failure three times already (D46, D47, D48). The owner's answer was better: gate
the start properly, and give the host a kick. That removes the deadlock without
making readiness meaningless, which is what an always-available Start does.

**Why the kick is the right escape.** A rule cannot tell the difference between
somebody reading the rules and somebody who has left the room. A person can. The
deadlock is real, but the answer is to give the host a decision rather than to
guess on their behalf or to let them steamroll a player who is simply slow.

**Lobby only.** `kick_player` refuses once the match has started. Removing
somebody from a running match changes the economy for everybody still playing,
which is the whole subject of D47, and nothing asks for it yet.

**Where it lives.** `HostSession.why_not_start`, `waiting_on` and `kick_player`;
the button on `LobbyRow`. The rule is on the session rather than only on the
button so that it has one home — the host is the authority, so this is not a
security boundary, but a second caller should not be able to skip it.

**What it rules out.** A host cannot start a match while somebody is connected
and not ready; the only way past is to remove them. If that ever proves annoying
in practice — a friend who readies slowly every single time — the thing to add is
a countdown, not an override.

**Still named, not counted.** The status line says "Waiting on Ann and Bob"
rather than "2 of 4 ready", because the host is deciding whether to wait for a
particular person.

---

### D76 — Pixel-perfect rendering is a hard requirement
**2026-11-16 · Accepted**

**The game's art and UI must be pixel-perfect.** This is a requirement of the
product, stated by the owner, not a consequence of any other choice. It outranks
filling the screen, matching a monitor's native resolution, and convenience.

It had never been written down. Before this entry the phrase appeared nowhere in
`docs/`; D40 chose a reference resolution and integer scaling, and
`ui-reference.md` noted as an aside that "the art is never resampled" — a
description of what D40 happened to produce, not a constraint anybody had to
respect. An audit on 2026-11-16 found the gap.

**What it forbids.**

- Any rendering path that resamples the game image unevenly — a nearest-neighbor
  upscale at a non-integer factor, where one source pixel becomes two columns and
  the next becomes three.
- Fonts with antialiasing, hinting or subpixel positioning on; texture filtering
  other than nearest. These are already set correctly in `project.godot` and must
  stay that way.

**Struck on 2026-11-16: this entry also forbade `stretch/mode = canvas_items`,
and that was wrong.** The reasoning given was that it draws each element at the
window's true resolution rather than upscaling a 640×360 image. That is true,
and it is the thing that *delivers* this requirement rather than breaking it —
there is no resampling step to come out uneven. See D83.

**The constraint, restated correctly.** What cannot be made even at a fractional
multiple is an **upscale of the game image**: at 2.5×, one source pixel has to
cover two output pixels and then three, and no engine escapes that. That is a
reason not to upscale the image, not a reason to shorten the resolution list.
Drawing at native resolution has no such limit and works at any multiple, whole
or not. **Shortening the resolution list is not an acceptable answer to this**
— that was proposed during the audit and rejected by the owner.

**What it rules out.** Treating "looks fine" as sufficient. If a change makes the
game image non-uniform at any offered resolution, the change is wrong.

---

### D77 — A resolution dropdown, populated from the system
**2026-11-16 · Accepted · supersedes part of D40**

The settings screen offers a resolution dropdown listing **the resolutions the
system supports**, as the original did. Restores audit §17.3.

**Why, when the window was resizable.** The original had this and the port
dropped it. "Resize the window instead" was the port's implicit answer, and D78
removes that answer entirely, so the dropdown is now the only way a player
chooses a size.

**What the dropdown actually sets: the window's size.** Decided 2026-11-16. The
game never changes the monitor's video mode — the window is fixed (D78) and
fullscreen is borderless at the desktop mode — so the list is of window sizes
that fit the current monitor, read from
`DisplayServer.screen_get_usable_rect()`.

**No GDExtension.** An earlier version of this entry called the real mode list a
blocker: Godot's `DisplayServer` genuinely cannot enumerate display modes (no
equivalent of Unity's `Screen.resolutions`), so reading them would mean
`EnumDisplaySettings` through a native extension on Windows and a platform
equivalent elsewhere. That cost buys nothing here, because only exclusive
fullscreen needs a mode list and this game does not use it. Owner's decision,
2026-11-16.

**Which stretch mode ships** is settled by D83: `canvas_items` with
`aspect = keep`. Every offered size draws at native resolution, so no size on
the list has to be dropped for scaling reasons.

**What it rules out.** Hardcoding a list of resolutions. Shortening the list to
those that happen to scale exactly. A native extension for display enumeration.

---

### D78 — The window is fixed, not resizable
**2026-11-16 · Accepted · supersedes part of D40**

`window/size/resizable = false`, as the original had it
(`resizableWindow: 0` in its Unity player settings).

**This was never previously decided.** The port's window resized because `true`
is Godot's default and nothing set it. An earlier version of `ui-reference.md`
listed resizability under "where the port deliberately differs", which was wrong:
no decision existed.

**The reason is a reported bug, not a preference.** Dragging a window by its
title bar in Windows means passing close to the resize handle. Catch it, shrink
the window one pixel below a whole multiple of 640×360, and integer scaling has
no choice but to drop a whole step — ×3 becomes ×2 — so the game abruptly renders
at two thirds the size inside a large border. A one-pixel slip produces a
drastic, visible jump. The owner hit this in play.

That interaction is inherent to integer-scaling a resizable window: there is no
setting that makes the step smaller, because the steps *are* whole numbers.
Removing the drag removes the trigger, which is why this is the fix and not a
workaround.

**What it rules out.** Relying on window resizing as the way a player picks a
size — hence D77. Fullscreen is unaffected: a fixed window can still go
fullscreen, since `resizable` only governs dragging the frame.

---

### D79 — The host sets the player limit
**2026-11-16 · Accepted**

The Create Game screen carries a **1–10 player limit**, applied as the Steam
lobby's member limit, as the original did. Restores audit §17.4.

The port created every lobby with ten slots, so a host who wanted a three-player
game could not stop a fourth joining. `GameSettings.player_count` already exists
and is hardcoded to 1 at both call sites.

**What it rules out.** A fixed ten-slot lobby, and deciding the cap anywhere but
the host's own screen.

---

### D80 — The lobby browser row shows years, loans and starting cash
**2026-11-16 · Accepted**

A row in the online games browser shows the game's name, players, **year limit,
whether loans are enabled, and starting cash**. Restores audit §17.5 and goes one
field further than the original.

The original published years and loans as Steam lobby metadata for exactly this
purpose, and the port publishes neither. Starting cash the original never
published at all, so a joiner could not tell a 10,000 game from a 150 one until
they were already in the lobby. All three change how a game plays, so all three
are visible before committing.

**What it rules out.** Choosing a game on its name and player count alone.

---

### D81 — The result screen can stand aside to show the final board
**2026-11-16 · Accepted**

The result screen gains a control that hides it to reveal the finished board —
prices, holdings and rankings as they ended — and a way back. Restores audit
§17.9.

The original did this with an X on the winner panel and a second Quit button
underneath. The port replaced the panel with a dedicated screen carrying final
standings and a year-by-year history, which is more information but not the board
itself. The history does not substitute for it.

**What it rules out.** Treating the history view as a complete replacement for
inspecting the final state.

---

### D82 — The supporter message is gated on Steam DLC ownership
**2026-11-16 · Accepted**

The title screen shows **"Thanks for Supporting the Devs!"** when the player owns
the supporter DLC. Restores audit §17.8 and §3.7.

The original checked for a file named `support-dlc.txt` sitting next to the
executable. That was a stand-in; ownership is the real test, and GodotSteam
exposes it directly as `Steam.isDlcInstalled(dlc_app_id)`. The DLC's own App ID
is read off the Steam partner backend, the same place the achievement names came
from.

**What it rules out.** The file check, and any mechanism a player can satisfy by
creating a file.

---

### D83 — Render at native resolution, in a fixed window
**2026-11-16 · Partly superseded by D85 · supersedes the scaling half of D40 and D77**

**The stretch settings below were replaced the same day by D85**, which
makes the chosen resolution the size of the rendered image rather than
the size of the window. What stands here is the fixed window, the bars
rather than extra content, and that D76 was never superseded.

**D76 stands. Pixel-perfect rendering is still a hard requirement**, and this
entry does not relax it. An earlier version of D83 claimed to supersede D76 on
the grounds that the game would never have pixel art; that claim was wrong and
was removed on 2026-11-16 at the owner's instruction. Nothing below depends on
it.

Display settings as this entry left them, since replaced by D85:

```
window/stretch/mode="canvas_items"
window/stretch/aspect="keep"
window/size/resizable=false
```

`scale_mode` is gone; it only applies to `viewport` stretching.

**Why `canvas_items`.** It lays the UI out in 640×360 coordinates but renders
every glyph and panel at the window's **real** resolution. Text is therefore
sharp at 1080p, 1440p, 4K and everything between, instead of being a 640×360
image enlarged.

This is how pixel-perfect survives an uneven multiple. The uneven-multiple
problem belongs to *upscaling an image* — at 2.5×, one source pixel has to
cover two output pixels and then three. Nothing is upscaled here: every glyph
and every panel edge is drawn straight onto real screen pixels at whatever size
the window implies, so there is no resampling to be uneven. D76's claim that
`canvas_items` is forbidden for this project was written about the image path
and does not apply to drawing at native resolution.

**Why `aspect = keep`.** The owner's requirement: *the same information on every
resolution.* `keep` preserves the 640×360 coordinate space and fills any aspect
mismatch with bars, so a 16:10 Steam Deck and a 16:9 monitor show identical
content. `expand` would grow the coordinate space and reveal extra rows on taller
or wider displays, which is explicitly unwanted. Bars are acceptable; varying
content is not.

**Why `resizable = false`.** See D78. It also stops mattering less: without
integer scaling there is no scale-step jump, but a fixed window remains what the
original had and what the owner wants.

**Supersedes the scaling half of D40.** D40's reference resolution of 640×360,
its character grid and Terminus remain in force — they are what make the layout
tractable, and that reasoning is untouched. What is superseded is
`stretch/mode = viewport` and `scale_mode = integer`.

**Ultrawide needs no special handling.** `keep` pillarboxes it by the same rule
as everything else. Nothing to test, which is what the owner asked for.

**Font settings are unchanged and stay that way.** `project.godot` sets font
antialiasing, hinting and subpixel positioning off, and 2D pixel snapping on.
D76 requires all four. Drawing at native resolution does not change that: a
glyph rasterised with antialiasing off is still a glyph made of whole pixels,
which is the point.

**What it rules out.** Upscaling the game image by any factor, integer or not.
The old argument about integer multipliers and black-bar arithmetic is gone
because nothing is scaled, not because the requirement behind it went away.

---

### D84 — A fullscreen toggle, borderless, with bars where the monitor is not 16:9
**2026-11-16 · Accepted**

The settings screen gets a fullscreen toggle, as the original had (audit §17.3).
It uses Godot's **borderless** fullscreen at the desktop resolution, never
exclusive fullscreen.

**Why borderless.** Exclusive fullscreen is the only mode that would need the
monitor's list of video modes, which Godot cannot supply without a native
extension (D77). Borderless needs none of that: it takes the desktop resolution
as it finds it, alt-tabs cleanly, and is what a UI-only game wants.

**Bars, not more content.** `aspect = keep` (D83) holds the 640×360 coordinate
space, so a 16:10 laptop or an ultrawide gets letterbox or pillarbox rather than
extra rows. That is the owner's standing requirement — the same information on
every display — and fullscreen is not an exception to it.

**What it rules out.** Exclusive fullscreen. Any fullscreen path that changes
how much of the game is visible.

---

### D85 — The dropdown picks the render resolution, and that image is stretched
**2026-11-16 · Accepted · supersedes the stretch settings in D83**

The settings screen offers a resolution dropdown and a fullscreen toggle. The
resolution a player picks is **the size of the image the game is drawn into**,
and that image is then stretched to fill the window or the screen.

```
window/stretch/mode="viewport"
window/stretch/aspect="keep"
window/stretch/scale_mode="fractional"
window/size/resizable=false
```

**Two of those four are not in `project.godot`.** `aspect = "keep"` and
`scale_mode = "fractional"` are Godot's own defaults, and the engine omits any
setting left at its default when it rewrites the file — which it does whenever
the project is opened or run. They are listed here because they are part of the
decision; do not re-add them to the file expecting them to stay. Same class of
thing as the comments Godot strips (D72).

**This entry describes an intent the build does not achieve.** Corrected
2026-11-16 after it was played. `DisplayMode` sets `content_scale_size` to the
chosen resolution and `content_scale_factor` to that resolution divided by 640,
in the belief that the first sets the image size and the second keeps the
layout on the 640×360 grid. They cancel: in Godot's `viewport` stretch mode the
render target is `content_scale_size ÷ content_scale_factor`, so the game always
renders at 640×360 whatever is picked.

**What that means in practice.** In fullscreen the dropdown changes nothing at
all. In a window it appears to work, but only because the window itself is
resized — the image inside is still 640×360 stretched to fit.

**Why it was not then fixed.** Godot's built-in stretch has one knob: the
logical layout size *is* the render size. "Lay out on 640×360, render at
2560×1440" needs a `SubViewport` at the chosen size displayed by a `TextureRect`
filling the window, with the filter set explicitly. The owner chose on
2026-11-16 to leave the built-in behavior in place rather than have that
rebuilt here. **Anyone picking this up should start from that paragraph, not
from the three steps below**, which describe the intended design rather than the
shipped one.

**Three steps, and the whole of every scaling argument on this project has been
about the difference between them:**

1. The interface lays out on the 640×360 grid. Never changes. Every player sees
   the same rows and columns at every resolution.
2. That layout is drawn into an image of the chosen resolution.
3. The image is stretched to fill the screen, shape preserved, black bars in
   any leftover space.

**Why this and not `canvas_items`.** `canvas_items` has no step 2 — it draws
straight onto the screen at whatever size the window is, so a resolution
setting has nothing to control and would do nothing in fullscreen. The owner
asked for the resolution to be the render size, explicitly and more than once,
including the case of 720p stretched over a 1080p display and 720p with bars on
a 1920×1200 one. That requires a real image of that size. D83 chose
`canvas_items` before that requirement was stated.

**What this means for D76.** At the default — the monitor's own largest 16:9
size, fullscreen — step 3 is a one-to-one copy and nothing is resampled at all.
Pixel-perfect, with no caveat. A player who deliberately chooses a smaller
render resolution has opted into a stretch, and at a fractional one (720p on a
1080p screen is 1.5×) the pixels of that image cannot all be the same size on
screen. That is the ordinary cost of a lower render resolution in any game, it
is the player's choice to pay it, and it is not a reason to shorten the list.
**The resolution dropdown is grayed out in fullscreen** (added 2026-11-16).
It does nothing there, and a live control that does nothing invites a player to
pick a size, watch the screen not change, and conclude the game is broken. The
graying is a true statement about what the setting currently does, so **it
should be removed the day the resolution works in fullscreen and not before.**

**The filter on that stretch has never been established.**
`rendering/textures/canvas_textures/default_texture_filter=0` is set, and this
entry originally claimed it governs the final blit. That was an assumption, not
a finding, and Godot 4.7.2 exposes no setting for the blit filter. A non-integer
stretch should be filtered linearly; whether it currently is, nobody has looked.

**Only exact 16:9 sizes are offered**, from a fixed ladder capped at what the
monitor can show: 640×360, 960×540, 1280×720, 1600×900, 1920×1080, 2560×1440,
3840×2160. Not 854×480, which is the usual approximation and is 16:9.0075 — one
near-miss in the list gives one resolution whose bars are a different size from
everybody else's.

**First run is the monitor's own size, fullscreen.** As every other game does.
A player who launches into a small window in the corner of a large screen
assumes something is broken. Stored as a zero in `settings.cfg`, meaning "ask
the monitor", so moving the file to another machine still does the right thing.

**A change is applied, then asked about, and undone if nobody answers.** The
question is whether the monitor can show it, and the only way to answer that is
to try it; a player reading "are you sure?" over an unchanged screen has nothing
to go on. `ConfirmPanel.ask_with_countdown` reverts after fifteen seconds, so
doing nothing is the safe outcome when the screen has gone black.

**What it rules out.** A resolution setting that does nothing in fullscreen.
Shortening the list to sizes that happen to scale exactly. Stretching the image
to a monitor's own shape when that is not 16:9.

---

### D86 — The title screen is four things across the top, in one fixed panel
**2026-11-16 · Accepted · replaces the shape chosen in D65**

The tab bar reads **SINGLE PLAYER · HOST ONLINE · JOIN GAME · SETTINGS**, and
every one of them draws into a card of one fixed size.

**Why the panel size is fixed.** It was not, and each tab sized the card to its
own contents, so the heading, the tab bar and the quit button all jumped as you
clicked between them. Reported from play. `test_title_screen_shape.gd` asserts
the card size and the position of the title and the quit button are the same on
every tab, because this is the kind of thing that comes back the next time
somebody adds a field.

**Why Single Player and Host Online are two buttons.** D65 put both behind one
**Create Game** tab with the kind of game chosen underneath. "What do you want
to do" is the question a title screen exists to ask, and half the answer was a
level down. They are still **one panel**: years, starting cash, loans and seed
are settings of the *match* and identical either way, so there is one set of
controls and `_show_fields_for` hides what does not apply.

- Single player hides the game name, the player limit and the privacy toggle,
  and shows the name field.
- Host Online does the reverse: an online game is named from the Steam account
  (D66), so a name field there would silently do nothing.

**Single player forces `player_count = 1` and `invite_only = false`** rather
than reading hidden controls, so whatever the online fields were left holding
cannot leak into a solo match.

**Join Game loads the list when it is opened**, rather than showing a BROWSE
ONLINE GAMES button whose only job was to ask for the thing the player had just
asked for. The browser moved from a screen of its own to a widget inside the
panel (`lobby_browser.gd`) and gained a search box. It asks for the list once
per visit to the title screen; REFRESH is how a player asks again.

**The direct-connection form is gone from the title screen.** Hosting and
joining by address and port is a development tool: it means nothing to somebody
who bought the game on Steam, and it was taking up a third of the Join panel.
It is now `dev_overlay.gd`, a small panel pinned to the top-left corner that
`Main` adds only when `OS.is_debug_build()` — false in anything the
`Windows Release` preset produces. The shape is borrowed from the
network-manager overlays Unity networking libraries ship for the same job.

**Layout corrections from the first look at it running**, all reported the same
day and all now asserted in `test_title_screen_shape.gd`:

- **START and HOST ONLINE are narrow and over to the right**, not the width of
  the panel. A full-width action button directly above a full-width QUIT TO
  DESKTOP is an accidental click waiting to happen.
- **QUIT TO DESKTOP is detached from the panel**, in a row of its own with a
  gap above it, narrow, and over to the left — the opposite corner from the
  button that starts a game.
- **The lobby search box is below the list**, not above it.
- **`ConfirmPanel` carries the theme on its own scene root.** `SettingsPanel`
  parents the revert prompt to the window so it can dim the whole screen, which
  put it outside the themed tree and drew it in Godot's default font. A
  confirmation must not depend on who happens to be its parent.
- **F1 hides the development overlay**, which sits exactly where the heading is.
- **The development overlay lives on a `CanvasLayer` of its own, layer 128, and
  only on the title screen.** The first version was an ordinary child of `Main`
  and could not be used at all: `Main` is a `MarginContainer`, so it stretched
  the panel to fill the screen instead of honoring its offsets, and every
  screen swap added the new screen *after* it, so the screen drew on top and
  took the clicks. A `CanvasLayer` is not a `Control`, so no container lays it
  out, and a high layer number draws above everything whatever the child order.
  This is the same arrangement as the separate canvas such overlays get in
  Unity, which is where the shape came from.

  **It cannot be a fixed number of screen pixels**, unlike the Unity one. The
  whole game renders into a 640x360 image which is then scaled to the window
  (D85), so nothing drawn can escape that scaling — a canvas layer included.
  It is small in game pixels instead.

**What it rules out.** A tab that resizes the panel. A second copy of the match
settings for a second kind of game. A button that loads a list the player has
already asked to see. Direct-connection controls in a shipped build.

---

### D87 — The host chooses the player limit, and the data default is ten
**2026-11-16 · Accepted**

The original's `Max. Number of Players` field is restored: 1 to 10, default 4,
on the Host Online panel (audit 17.4). It sets the Steam lobby's member limit at
creation, exactly as the original did, and `HostSession.seat_count()` enforces
the same number for a direct connection, where Steam is not there to turn
anybody away.

**`GameSettings.player_count` defaults to 10, not to 4.** The form's default is
4, which is what a player sees; the *data* default is the maximum, because
anything that builds settings without going through the form — a test, a launch
flag, a single-player match — means "do not get in my way". It was 1, which was
harmless only while nothing read it: the moment `seat_count()` did, 79 tests
failed because every host session would seat one player and refuse the rest.

**What it rules out.** Creating every lobby with ten slots. Trusting a number
that came from a screen without clamping it.

---

### D88 — A browser row says what kind of match it is
**2026-11-16 · Accepted**

A row in the lobby browser carries the game's name and `n/max`, and underneath
them the year limit, the starting cash and whether loans are on. The three are
written into Steam lobby data when the lobby is created.

**The original did this**, with `NumberOfYears` and `LoansEnabled` lobby keys
written for no other purpose than the browser row (audit 17.5). The port had
dropped both.

**Starting cash is published although the original never published it.** Its
absence left a joiner unable to tell a 10,000 game from a 150 one until they
were already in the lobby — and the lobby shows no settings either, so the
first they would know of it is the opening board. It changes how a game plays
and it belongs on the row.

**A lobby that did not publish something has that part left out.** Steam lobby
data is strings, read back with `to_int()`, which answers 0 for an absent or
unparseable value — which is exactly what a lobby from an older build looks
like. The row omits whatever came back empty. Guessing a default would put a
number on screen that nothing stands behind, and "25 years" written under a
game that is actually ten is worse than nothing written at all.

**`create_lobby` takes the settings as an optional argument**, and publishes
nothing when it is not given one. The alternative was a second call for the
host to remember to make.

**What it rules out.** Filling a gap in lobby data with a default. A joiner
having to enter a lobby to find out what the match is.

---

### D89 — The original's starting-cash bounds, restored
**2026-11-16 · Accepted**

Starting cash is **150 to 69,420**, as the original's create-game form had it
(`wealth > 149 && wealth < 69421`). 150 and 69,420 are both legal, 69,421 is
not, and 69,420 is a joke that was the ceiling on purpose.

**What it replaces.** The port's field was 100 to 1,000,000. Nobody chose those
either: they were a guess made while building the form, at a time when nothing
in `docs/` recorded what the original allowed — `game-rules.md` had the range
as an em dash until the 2026-11-16 audit read it out of the source. The audit
marked the field **Ported**, which was generous.

**The bounds live on `GameSettings`**, as `MIN_STARTING_CASH` and
`MAX_STARTING_CASH`, with `@export_range` on the property. The title screen's
spin box uses them and `chosen_settings()` clamps again. Belt and braces on
purpose: a match can be built without going through the form — a launch flag, a
test, a lobby setting somebody adds later — and the bounds are a rule of the
game, not a property of one control.

**This is a port decision, not a design one.** If the ceiling ever wants
raising, that is a change to the game and belongs in its own entry.

**What it rules out.** Bounds that live only on a `SpinBox`. Starting a match
outside the original's range by any route.

---

### D90 - The finished board is rebuilt, not uncovered
**2026-11-16 - Accepted - implements D81**

**View board** on the result screen shows the board as the match ended;
the bottom bar's button, which otherwise reads "Game Over" and does nothing,
becomes **BACK TO RESULTS**.

**Why rebuilt.** The original's winner panel sat *over* the board, so dismissing
it revealed what was already there. The port's result screen replaced the board,
and it earns that: it carries final standings and a year-by-year history the
original never kept (D73). Making it an overlay instead would mean giving up the
screen it has become. So the board is built again from the finished state.

**What makes that honest.** `Main` owns the session, not the playing screen, and
always has - the result screen reads the same state. Rebuilding the board from it
shows the match as it ended rather than a new one, which a test asserts by
comparing the session identity and the year.

**Nothing is switched off for it.** Trading is already refused once the year
counter passes the limit, and the loan panels hide themselves at game over, so a
finished board is inert on its own. The only change is the one button.

**Why that button rather than a new one.** The bottom bar already had a control
sitting there saying "Game Over" at the player, and the original used that same
space for the second Quit Game button it added when the panel was dismissed. A
second button would be a second thing to lay out for no gain.

**What it rules out.** A result screen that is an overlay. Disabling controls on
the finished board that the rules already refuse.

---

### D91 - The supporter message asks Steam, and the DLC has its own App ID
**2026-11-16 - Accepted**

**Thanks for Supporting the Devs!** shows on the title screen when
`Steam.isDLCInstalled(1856290)` says this player owns the supporter DLC.

**1856290 is the DLC, 1821800 is the game.** Steam issues a separate App ID per
DLC and owning the game says nothing about owning this one. The owner supplied
the number on 2026-11-16, after first giving the game's by mistake, which is
exactly the confusion worth recording.

**Not a file check.** The original showed the label if a file called
`support-dlc.txt` sat next to the executable - a stand-in anybody could satisfy
by making a file. Ownership is the real test.

**`isDLCInstalled`, not `isDlcInstalled`.** GodotSteam capitalizes the acronym,
and the wrong spelling is a **parse** error rather than a runtime one, so it
takes the whole script down and 86 tests with it. The correct name was read out
of the plugin binary rather than guessed; do the same for any other Steam call
whose casing is not obvious.

**False whenever Steam is not running**, which is every offline game and every
test run. A thank-you that appeared because the question could not be asked
would be worse than no thank-you.

**The title screen is told, not asked.** `Main` owns Steam and passes the answer
in, because the title screen has to come up identically with Steam closed and a
screen that reaches for Steam on its own cannot promise that.

**What it rules out.** A file, or anything else a player can satisfy themselves.
Using the game's App ID for a DLC question.

---

### D92 - A player carries a Steam id, beside their display name
**2026-11-16 - Accepted**

`PlayerState.steam_id` holds the Steam account a player is playing as, or 0 for
anybody not playing through Steam. It exists so the lobby can show a portrait
(audit 17.7), and nothing else reads it.

**Why it is allowed in the simulation layer.** It looks like transport-specific
data in a place that forbids it. It is the same kind of thing as
`display_name`, which has always lived there and is equally transport-shaped -
an online game reads the name from Steam, a local one from a text field. Both
are *identity for display*. The rule that matters is that no game rule may
branch on either, and none does: `src/sim` never reads `steam_id`.

**Why not keep it out and map it in the lobby screen.** Two routes were
possible. The host could ask the Steam peer for each connection's account, but
only when the transport happens to be Steam, which puts a transport check in
`HostSession`; and a *client* has no such mapping at all, so no client could
draw anybody's portrait but its own. Matching by persona name instead breaks on
two players with the same name. Carrying it with the player is the only one of
the three that works for everybody in the lobby.

**The client states its own.** It travels with the introduction, defaulting to
0, so a direct connection needs no special case. A client could lie; the worst
that buys is somebody else's face beside their name, which is not worth
validating.

**Not redacted.** Every account in a Steam lobby is already visible to everyone
in it through Steam itself, so hiding it from the snapshot would protect nothing
and would stop the portraits working.

**Portraits are cached by the lobby screen**, because the player list is rebuilt
from scratch whenever anything changes - somebody readying up throws away every
row - and asking Steam again each time would be a request per player per event.
An arriving portrait is offered to every row and each decides whether it is
theirs, which is cheaper than tracking requests for a list of at most ten.

**What it rules out.** A rule that reads `steam_id`. A transport check inside
`HostSession`. Matching players to accounts by name.

---

### D93 - A studio splash, skippable, and not pixel-perfect
**2026-11-16 - Accepted**

The game opens on the Glacial Lake Studios logo: it fades in, holds, and fades
out, **four and a half seconds** end to end - 1.4 in, 2.0 held, 1.1 out.
**Nothing moves.** It sits at an exact **2x** - 512x288 of the 256x144
original - centered on a black screen.

It ran for two and a half seconds at first, with a 0.7 fade in, which read as
the logo being flashed at you rather than presented. The opening fade is now
the slowest part of it, at the owner's asking.

**The slow push towards the viewer was built first, and dropped after looking
at it.** It is the shape an engine's own logo splash usually takes and it is
what the owner asked for, but scaling pixel art by a fraction that changes
every frame makes its pixels crawl, and at this size the crawling was the only
thing you could see. Reported from play the same day it was built.

**Standing still buys back pixel-perfection.** A fixed logo can sit at a whole
multiple, so every source pixel is a clean square of four and nothing is
resampled at all. The linear-filtering exception the moving version needed is
gone with it, and D76 governs the splash like everything else.

**Skippable by anything** - a key, a mouse button, a controller face button.
A splash that cannot be skipped is a tax on everybody who launches the game
more than once, and during development that is many times a day. A key
*release* does not count, so letting go of whatever launched the game cannot
skip it before a frame of it has been seen.

**Not shown when the game was launched into something.** An accepted Steam
invite is a player asking for one particular lobby, and `--host` / `--join` are
the development flags that put two windows up in a hurry. Neither wants a logo
in front of it. Nor does a headless run, which is the whole test suite.

**The source art is the 256x144 original**, not the 1792x1008 version of it,
which is the same image at seven times the size. Scaling the small one up is
what makes the movement smooth; scaling the big one down would throw away most
of what was in it.

**What it rules out.** An unskippable splash. Making a development launch wait
for it. Animating pixel art by a fraction - which is what this entry exists to
record, because it was tried here and looked wrong.

### D94 - A CRT effect, optional and off by default, drawn over the whole game

**Decision.** The game can be drawn through a CRT shader: barrel-warped,
scanlined, with color bleeding rightwards and bright areas glowing. It is a
tick box in Settings, it is off until a player turns it on, and it is kept
between sessions like the volume and the resolution.

It is one `CanvasLayer` (`src/ui/widgets/crt_overlay.tscn`) holding one
`ColorRect` that fills the screen and carries `src/ui/crt_screen.gdshader`.
The shader reads the picture already drawn underneath it through
`hint_screen_texture` and replaces it. Nothing else in the game knows it
exists.

**It is ported from a Unity URP shader** used on another of the owner's
projects (`RetroCRT/CRT Screen`). The physics transferred almost line for
line - the gamma handling, the one-sided exponential bleed kernel, the
bright-pass glow, the normalized sin-squared scanline weight, the barrel warp
where each axis is bent by the other's distance from the center. What follows
is only what had to change.

**No phosphor mask, and this is the one real loss.** The original anchors its
R/G/B triad to output pixels, deliberately, because a real shadow mask sits on
the glass and does not move with the picture. This game renders at 640x360 and
Godot stretches that to the window afterwards (`window/stretch/mode="viewport"`
in `project.godot`), so a fragment shader here is shaded in 640x360 space and
`FRAGCOORD` counts game pixels, not monitor pixels. A three-pixel triad would
come out three *game* pixels wide and then be stretched two or four times
larger: colored stripes across the picture, not a mask. Left out rather than
left in badly.

Getting it would mean rendering the game into a `SubViewport` and displaying
that through a `TextureRect` at window size, with the project's stretch mode
off - which moves fixed-size-and-letterbox out of Godot's own stretch system
and into this project's code, taking input routing, mouse coordinates,
`DisplayMode` and every scene test with it. That is a bigger change than the
effect is worth on its own. It is worth knowing that the same restructure is
what D85's unfinished business needs: it would put the final blit filter under
our control and make the resolution dropdown mean something in fullscreen.
If those are ever done, they should be done together.

**Three rows per scanline, not two, and this was measured.** The original
clamps the line count to half the rows, reasoning that a line needs one dark
row and one light row. That is right about the pixels and wrong about where
they are sampled. A fragment is shaded at the center of its row, so at exactly
two rows per line the samples land on phases 0.25 and 0.75 of the sine, and
sin squared is equal at both - every row comes out at exactly the mean and the
pattern is invisible. The first build had 180 lines over 360 rows and rendered
a picture identical, row for row, to the one with the effect switched off. At
three rows per line the phases are a sixth, a half and five sixths, which are
not equal, and the comb appears. 120 lines over 360 rows.

This was found by rendering the title screen twice, with the effect on and
off, and comparing the two images pixel by pixel - not by looking, because at
that strength the difference between "working" and "doing nothing at all" is
not something an eye can be sure about on a dark screen.

**The distances are in game pixels.** Every default the original expressed in
output pixels - vignette width, bleed falloff, glow radius - is divided by
roughly the window scale, because this shader's pixels are the game's, not the
monitor's.

**It sits above the game and below the development overlay.** Everything the
game draws is on layer 0, including the pause menu and the confirmation panels
parented to the window, so one layer above that covers all of it. The
development overlay stays above at 128 on purpose: debugging text read through
a barrel warp and a scanline comb is worse debugging text, and it is not part
of what a player sees.

**Off by default.** It is a taste, not an improvement. It warps the picture,
softens the text and costs a little every frame, and a player who has never
heard of it should see the game as it was drawn.

**No revert countdown, unlike the resolution.** The countdown exists because a
resolution a monitor cannot show leaves a player looking at nothing with no
way back. This cannot do that: the picture is still there underneath, the tick
box is still on screen and readable through the effect, and turning it off is
the same click again.

**The one surface in the game sampled linearly.** The warp moves pixels by
fractions of a pixel and the whole job of the shader is to stop the picture
looking like a grid; nearest sampling puts stair-steps along the curve. D76
still governs everything else, and when the effect is off nothing samples
anything.

**Tuning lives in the shader file.** The scene sets no shader parameters at
all, so the `uniform` defaults are the only statement of how the effect looks
and a change to it shows up in a diff.

**What it rules out.** A phosphor mask, until the `SubViewport` restructure
happens. Any other code knowing about the effect - it is reached through a
group, not a signal chain, so neither the title screen nor the pause menu has
to carry it. And a full-screen overlay that takes mouse input: the glass is
`MOUSE_FILTER_IGNORE` and a test holds it there, because a rect in front of
the whole game that swallows clicks would swallow the one that turns it off.

**Softened on 2026-11-17, after the effect was played with.** Reported as
"a little harder to read, which is expected to a certain extent", with a
question about whether a brightness control would help. It would not, and
measuring said why.

The effect was not darkening anything: **99.4%** of the picture's light
survived it, and 100.2% in the middle half where the vignette has no say.
Block contrast was at 97.7%. Both of the obvious measurements said nothing was
wrong. What had fallen was **horizontal stroke definition - 87.9%** - measured
as the mean absolute difference between neighboring pixels, which is almost
the definition of a stroke one pixel wide. This game's text has strokes one and
two pixels wide, so that is the number readability lives on.

Knocking out one component at a time, against the same effect-off render:

| Variant | Detail across | Detail down |
|---|---|---|
| As built | 87.9% | 128.8% |
| No glow | 87.2% | 128.2% |
| **No bleed** | **92.9%** | 129.4% |
| No scanlines | 87.9% | 94.6% |

So of the twelve points lost, five were the colour bleed and the rest was the
warp's own resampling, which cannot be given back without giving up the warp.
The glow costs nothing horizontally. The scanlines cost nothing horizontally
either, but add 29% more vertical edge energy, which is the comb cutting across
letters eight rows tall.

`bleed_amount` went 0.55 to 0.30 and `scanline_strength` 0.30 to 0.22. Measured
after: detail across **90.0%**, detail down **118.0%**, block contrast 99.0%,
brightness unchanged. It still reads as a CRT.

**A brightness control was considered and not built.** It works mechanically -
it is a multiply, and a game being nothing but UI does not change that - but
brightness was never what was lost, so it would raise the text and the
background together and wash the picture out while leaving legibility exactly
where it was. A "CRT strength" slider scaling the three knobs together is the
control to add if taste still varies; a slider whose job is to undo an untuned
default is the wrong shape.

**How to look at it.** `tools/crt_shot.gd` renders the title screen with the
effect on and writes a PNG; the command is in the file. No test can judge the
picture, and a shader that will not compile passes every test in this
repository, so this is how it is checked. `tools/crt_compare.gd` is the
other half: it differences two renders and prints the figures above. See
testing.md for what each one answers.

### D94a - What the SubViewport option was measured to cost

An appendix to D94 rather than a decision: **nothing has been decided and
nothing has been built.** This is what was measured on 2026-11-17 so that
whoever picks it up does not have to find it again, and so that the reasons it
looked expensive are not quoted back as fact when two of the three turned out
to be wrong.

**The fault that prompted it.** Reported from play: some rows of text in the
stalk list are noticeably blurrier than the rows right next to them. Measured
by rendering the board twice, effect on and off, and comparing stroke
definition one row at a time:

| Variant | Best-to-worst spread across text rows |
|---|---|
| As shipped | 41.6% to 100.3% - 58.7 points |
| Scanlines off | 41.6% to 100.3% - 58.7 points, identical |
| Warp off | 80.6% to 102.6% - 22.0 points |

**The barrel warp is the whole of it and the scanlines contribute nothing.** A
barrel bends each axis by the other axis's distance from the center, so every
row gets its own fractional shift. A row displaced by a whole pixel stays
sharp; a row displaced by half a pixel is blended with its neighbor by the
linear filter. Sharpness also peaks in the middle of the screen, where the
displacement is zero.

**This is the one thing the 640x360 shader genuinely cannot fix.** A stroke in
this game is one pixel wide, so a half-pixel error halves it. Flattening the
curve trades the two off smoothly and never removes the variation - at
curvature 30, flat enough to barely read as a curve, the spread is still 34
points. Snapping the sampled pixel to a whole pixel gives 96.6% definition but
stair-steps, and at roughly 1.5 pixels of total displacement the curve nearly
disappears anyway. **At this resolution you can have a visible curve or
uniformly sharp text, not both.** Run the warp at monitor resolution and the
same half-pixel error is half a *monitor* pixel - about an eighth of a game
pixel, invisible.

**Two of the three costs feared for the restructure are not real.** Both were
checked by running them rather than by reasoning, and the tools are kept:

- **Input routing is free.** `tools/subviewport_spike.gd`. A button inside a
  `SubViewport` shown at twice its size reported a click at its own middle in
  its own coordinates. Godot transforms through both spaces by itself. The
  project also has **no** direct pointer reads anywhere in `src/`, so there is
  nothing else to convert. The Unity notes that prompted this worry list nine
  such reads, but that is a Unity-shaped problem: its UI is camera-coupled.
- **Popups are one property.** `tools/popup_spike.gd`. With
  `gui_embed_subwindows = true` on the `SubViewport`, the resolution dropdown
  is at the same position and the same size as it is today, to the pixel.
  Without it the popup lives in the root viewport at the container's scale -
  which still lands beside its button, but is drawn outside the SubViewport, so
  at window resolution and outside any effect.
- **Tooltips: checked by hand and correct.** Confirmed by the owner in a real
  session over Steam on 2026-11-17, along with the dropdown and the finished
  board. The spike could not establish them - a synthetic hover produced none -
  so this one was always going to need eyes.

**No screen, widget, theme or layout file would change, and neither would the
simulation.** This is where Godot and the Unity experience diverge: that
project needed a sweep over twenty-seven canvases because its UI is bound to a
camera, while a Godot `Control` neither knows nor cares which viewport draws
it.

**The real cost is integer scaling.** `SubViewportContainer.stretch_shrink` is
a whole number, so only a window that is a whole multiple of 640x360 can
produce a 640x360 viewport. Today the game fills any 16:9 window by scaling
fractionally; that would become black bars on the sizes that do not divide.
Against the game's own ladder in `DisplaySettings.LADDER`:

| Resolution | Multiple | Result |
|---|---|---|
| 640x360 | 1x | exact |
| **960x540** | **1.5x** | shows 640x360, bars 160 / 90 |
| 1280x720 | 2x | exact |
| **1600x900** | **2.5x** | shows 1280x720, bars 160 / 90 |
| 1920x1080 | 3x | exact |
| 2560x1440 | 4x | exact |
| 3840x2160 | 6x | exact |

Five of the seven lose nothing. The two that do are precisely the two that
scale fractionally today, so what is lost in screen area is gained in square
pixels - and the ladder is ours, so dropping those two rungs would retire the
question. Outside the ladder, a 1366x768 laptop would show 1280x720.

The alternative is a plain `TextureRect`, which fills fractionally but gives up
the free input routing: then the coordinate transform really would have to be
written and maintained. **Integer scaling is what buys the free input.**

**What this appendix rules out:** repeating the claim that the restructure
needs hand-written input math, or that it would mean reworking the UI. It
rules in one open question of taste - bars or fill. The one unchecked detail it
left, the tooltips, was confirmed correct by hand on 2026-11-17.

### D95 - Personal notes live in an uncommitted file beside CLAUDE.md

**Decision.** `CLAUDE.md` is committed and holds conventions of the codebase.
A `CLAUDE.local.md` sits beside it, is loaded with it, and is in `.gitignore`.
Anything about one machine or one person goes in the local file: where Godot is
installed, where the original Unity project sits, and working preferences that
would read as strange to a stranger who had just cloned the repository.

**Why.** This repository is meant to be published, and `CLAUDE.md` had grown
three kinds of content that do not belong in a public file: absolute paths
containing a Windows username, a statement of one person's experience level,
and instructions about how to talk to that person. None of it is a rule about
the code, and all of it would be noise - or worse, confusing - to anyone else
reading the repository.

**Why not simply delete it.** Those instructions are load-bearing. They were
each written after something went wrong, and the reasoning behind them is the
part that stops it going wrong again. Moving them keeps them working while
taking them out of the public file.

**Why not put all of `CLAUDE.md` in `.gitignore` instead.** That was considered
and rejected. `CLAUDE.md` carries the static typing rule, the naming
conventions, the rule that the simulation must not depend on the scene tree,
the money-is-always-an-int rule and the documentation gate. Removing it from
the repository would take all of that out of a public clone, which is directly
against the documentation bar this project holds itself to - a successor with
no access to anyone who worked on this has to be able to continue. It would
also stop the file being versioned and reviewable in a diff, which is how the
rest of this project's rules are kept honest.

**Why not a separate style guide document either.** The same content in two
places drifts, and D60 is this project's own record of exactly that happening.
`CLAUDE.md` is the file an assistant loads every session, so it is where the
conventions have to live to be followed; a `docs/code-style.md` restating them
would be a second copy with nothing checking the two agree.

**The test of which file something belongs in**, written into `CLAUDE.md`
itself: would the rule read as strange to a stranger who had just cloned the
repository? If so it is personal. If not it is a convention and it is public,
even when it came from one person's preference originally.

**One thing deliberately stayed public in depersonalised form.** "Write for a
reader with little or no Godot experience" is a real documentation standard
here - it is why `docs/godot-editor-guide.md` exists and why editor steps are
numbered click by click. The standard is public; who it was written for is not.

**What it rules out.** Personal notes in `CLAUDE.md`. Absolute paths in any
committed file except `docs/development.md`, which is the one place the project
has always allowed them and labels them as one machine's layout. And a second
copy of the conventions anywhere.

**Still exposed, and a separate decision if it ever matters:** the machine
paths in `docs/development.md`, which are there on purpose, and the author's
name and email in the commit history.

### D96 - The game is drawn into a SubViewport and enlarged by a whole number

**Decision.** Godot's own stretch setting is switched off. The game renders
into a `SubViewport` of exactly 640x360, and `Stage` - the new root scene -
shows that picture through a `SubViewportContainer` enlarged by **the largest
whole number that fits the window**, centered, with black around whatever is
left. `Main` and every screen under it are unchanged and know nothing about any
of it.

**Why.** Two problems with one cause.

The first was reported from play: under the CRT effect, some rows of text were
noticeably blurrier than the rows right next to them. D94a has the measurement
- the barrel warp is the whole of it, the scanlines contribute nothing, and a
row displaced by half a pixel is blended with its neighbor. At 640x360 a
stroke is one pixel wide, so a half-pixel error halves it.

The second is older. D85 recorded that the resolution dropdown did nothing,
because `content_scale_size` and `content_scale_factor` canceled out exactly.
Both faults come from the same place: **a stretch happens after everything is
drawn, where nothing can reach it.** Put the picture in a viewport and it is an
ordinary texture, which an effect can read.

**What it fixed, measured.** Stroke definition across the playing screen, the
effect on against the effect off:

| | Detail across |
|---|---|
| Before, shader at 640x360 | 90.0% |
| **After, shader at the monitor's resolution** | **102.1%** |

Over a hundred per cent because the effect's own glow adds edge energy. The
point is that the warp no longer costs any: the fault is gone, not reduced.

**Enlarged by a whole number, which is the real cost.** Enlarging 640x360 by
2.5 makes some source pixels three screen pixels wide and others two, so a
letter's strokes come out uneven. Whole multiples keep every source pixel the
same square, and `SubViewportContainer.stretch_shrink` is a whole number
anyway. It is the **width** that decides: 1280, 1920, 2560 and 3840 take no
side bars at any height, so every 16:10 and 3:2 device, Steam Deck included,
gets bars above and below only. Odd widths - 1366, 1440, 1600, 1680 - get a
border all round.

**So the resolution ladder was trimmed.** 960x540 and 1600x900 were the only
two rungs that are not whole multiples of 640x360; a window at either would
have shown a smaller picture with a wasted border. Dropped on the owner's
instruction, and `test_every_rung_of_the_ladder_is_a_whole_multiple` now stops
another one being added.

**Input needed nothing**, which is the opposite of what was feared.
`SubViewportContainer` transforms mouse coordinates into its viewport itself -
measured in `tools/subviewport_spike.gd` - and the game has no code anywhere
that reads the pointer directly. **Popups needed one property**:
`gui_embed_subwindows` on the `SubViewport`, without which the resolution
dropdown is drawn in the window around the picture rather than in it
(`tools/popup_spike.gd`). Both are asserted in `test_stage.gd`, because a
silent change to either would be found by a player rather than by a test.

**No screen, widget, theme or layout file changed.** Not one, and neither did
the simulation. This is where Godot and the Unity notes that prompted the
worry diverge: that project needed a sweep over twenty-seven canvases because
its UI is bound to a camera, while a Godot `Control` neither knows nor cares
which viewport draws it.

**Four things broke on the way, and each is worth knowing.**

1. **The splash screen stopped being skippable by mouse.** Its nodes took mouse
   input, so a click was swallowed by the interface and never reached
   `_unhandled_input`. Every node in that scene is `MOUSE_FILTER_IGNORE` now,
   which is correct regardless - a logo is not a control.
2. **A new test resized the root viewport and did not put it back**, which
   broke the next test that pushed input. `Stage.fit_to` takes the window size
   as an argument so the layout can be tested without touching anything
   shared.
3. **The shader could not take the picture as a function argument.** Godot's
   built-ins exist only inside `fragment()` and `vertex()`, and handing
   `TEXTURE` to a function of your own makes the compiler complain on every
   compile. The picture is a plain `uniform sampler2D` that `CrtOverlay` sets.
4. **The CRT effect stopped being a node in front of the game** and became the
   material on the control that draws it. Reading the *screen* would have
   framed the window rather than the picture, so on a letterboxed monitor the
   tube's edge would have been out in the black.

**Three ways to sample a warped pixel-art picture, and the third is the one.**
This shipped each of the first two and each was reported from play, which is
worth recording because the choice looks like a detail and is not:

| Sampling | What it does |
|---|---|
| Plain linear | Every sample blends with its neighbors by whatever fraction the warp lands on, so rows of text get different amounts of blur. The original fault. |
| Nearest | Whole source pixels, so no blur at all - and a stair-step in every straight line, because a row jumps a whole pixel at once. Reported the day it shipped. |
| **Sharpened** | A source pixel is flat across its whole area, and the interpolation is squeezed into a band at its edge. Flat inside, so no blur; a ramp at the boundary, so no step. |

How wide that band is matters and is a uniform, `edge_softness`, in screen
pixels. At 0 it is nearest and every bent line stair-steps. At 1 the step's
corner is softened but the step is still a whole source pixel tall and still
reads as one - which is what shipped first, and was reported as still stepped.
At the enlargement factor and above it is plain bilinear and the text goes soft
in patches again. **2 is the default**: the step is spread over most of its own
height and stops reading as a step, while the inside of each source pixel stays
flat.

The third is a handful of lines (`sharpened` in `crt_screen.gdshader`): measure
how far the sample is from the nearest **seam between** two source pixels,
divide by how many source pixels a screen pixel covers - `fwidth` of the warped
coordinate, so it follows the curve - and clamp to half a pixel.

**Two engine traps sat underneath all of this, and both made the filter inert
while leaving a plausible picture on screen.** They are the reason this took
three attempts rather than one.

1. **`fwidth` returns zero under the Compatibility renderer.** The filter needs
   to know how many source pixels one screen pixel covers, and a screen-space
   derivative is the obvious way to ask. Getting zero collapses the ramp to
   nothing, so the shader samples each source pixel's exact center - plain
   nearest-neighbor, steps and all - while appearing to do something clever.
   The enlargement is handed in from `Stage` instead, which it already knows.
2. **A `CanvasItem`'s `texture_filter` overrides the `filter_linear` hint on a
   shader's own sampler.** With the container left on nearest, the shader
   samples nearest whatever it declares, and a filter that works by nudging
   *where* it reads from can have no effect at all. `CrtOverlay` now switches
   the target to linear with the effect and back to nearest without it.

**Neither announced itself.** Both produce a crisp, reasonable-looking picture
that merely has a stair-step in every bent line, and the measurement being used
at the time - how much edge energy survives - reads that as a *good* result.
What caught them was rendering the same screen at two settings of the softness
control and differencing the images: 147 pixels out of 921,600, all of it
scanline noise. A control that does nothing is the cheapest possible test that
a shader is actually running, and it should have been the first thing checked.

**The seam is the whole trick, and the first version anchored on the pixel's
center instead.** One term, and it inverts the filter: it then ramps across the
middle of every source pixel and snaps at the edges, so nothing is ever flat.
The result looks precisely like pixel art scaled by a fraction - letters with
strokes of different weights, pixels of different apparent sizes - and that is
how it was reported. `floor(x + 0.5)` is the seam; `floor(x) + 0.5` is the
center. Anyone changing this should render a screen of text and look at it
before believing the arithmetic. It degrades gracefully: enlarged many times the
ramp is a sliver and the picture is crisp, and as the enlargement approaches 1
it widens into ordinary bilinear rather than into aliasing.

**The Unity original does not need this**, and the reason is worth knowing
before anyone copies it back. There, each camera renders into a *window-sized*
texture, so by the time its shader warps anything the picture has already been
enlarged. Half a pixel of warp is half a *monitor* pixel. Here the shader reads
the 640x360 picture directly, so half a pixel of warp is half a *source* pixel
- large enough to see whichever way it is resolved. Sampling it this way is
what buys back what the two-texture arrangement gives Unity for free, without a
second viewport.

**Nearest is still right with the effect off.** The container draws the picture
at a whole multiple with `TEXTURE_FILTER_NEAREST`, where there is nothing to
interpolate. The reconstruction above lives in the shader and applies only when
the picture is being bent.

**The settings panel parents its confirmation to the viewport, not the
window.** Those were the same thing before. Now the window is the monitor and
the viewport is the picture, and a prompt parented to the window would be laid
out at 2560x1440 with text a few pixels tall.

**The development overlay is now inside the picture.** It used to sit above the
effect on its own layer; it is inside the `SubViewport` with everything else,
so with the effect on it is warped and scanlined like the rest. It is a
debug-only tool in a debug-only build and this was not worth a second viewport.

**What has NOT changed, and is worth saying plainly:** the resolution setting
still does nothing in fullscreen, because the monitor's size is the window.
D85's graying-out of the control stays. The honest position is that a
pixel-art game drawn at 640x360 has one picture size, and the only question
was ever how many times it is enlarged.

**What it rules out.** Godot's `stretch` settings, and any `content_scale_*`
call - a second resize on top of `Stage`'s would fight it, which is exactly
what D85 was. Filling a window fractionally: that needs a plain `TextureRect`
instead of a `SubViewportContainer`, and with it a hand-written coordinate
transform for every pointer position, which is the one thing this design gets
for free. And resolution rungs that are not whole multiples of 640x360.


### D97 - Readying up closes your own trading

**Decision.** Once a player presses Ready for New Year, their own buying and
selling is refused until they un-ready. Other players readying has no effect on
them.

**Why.** The year ends the instant the *last* player readies, and everybody
else is still trading until then. So a player who has already said they are
done can be one stray click away from selling everything a heartbeat before the
prices move - and Sell All sits directly beside the list of holdings. Reported
from play on 2026-11-17 after exactly that near miss.

**It costs the player nothing**, which is what makes it safe to do. Readying is
a toggle and always has been: press it again and the board is live. The refusal
says so rather than leaving somebody looking at a screen that has stopped
responding, and `test_the_refusal_says_how_to_undo_it` is what keeps that true.

**The original allowed it** (audit 7, step 1: "players buy and sell freely, in
any order, at the same time"), so this is a deliberate divergence and is listed
as one in audit 19. It is the kind of divergence this project accepts: the
original's behavior is not a rule anybody chose, it is what falls out of not
having thought about the case.

**Confirmed in a two-player game on 2026-11-17**, by the owner, the day it was
built. Worth recording because the rule only works if un-readying really does
open the board again, and nothing in the suite can play two peers against each
other through the real screen.

**Enforced in `TradeRules`, not in the screen.** The validators are the single
implementation behind the host's enforcement and a client's instant pre-check,
so one edit covers a client being refused, a host refusing a forged request,
and an offline game. The screen grays the controls out as well, which is a
courtesy rather than the rule - a player should not be invited to press
something that will be refused.

**Buying is closed too, not only selling.** The near miss was a sale, but a
purchase made in the last moment of a year is just as much an accident and
cheaper to leave out than to explain.

**Loans were deliberately left alone.** Taking or paying a loan while ready is
still allowed. It is not the reported fault, the buttons are not adjacent to
anything dangerous, and game-rules.md §9.5 is explicit that the game must never
withhold a player's choice about an unpaid loan. If that should change it is a
separate decision.

**What it rules out.** Enforcing this only in the UI, where a client could
ignore it. And any future "ready" that is not a toggle - the rule is only
reasonable because taking it back is one press.

### D98 - Two corners of the playing screen keep their size

**Decision.** The yeehaw panel has a fixed width, and the LOANS button is
centered in the bottom bar when nothing is under it. Both were reported from
play on 2026-11-17 as looking wrong, and both were measured before and after
rather than eyeballed.

**The yeehaw corner used to grow when somebody asked.** Its note changes from
"needs other players" to "<name> wants a yeehaw!", which is wider, and the top
bar is a row - so the corner expanded and the event text beside it re-flowed
mid-sentence. Measured at 128px becoming 150px, with the event panel dropping
from 372 to 350.

It is pinned at **128**, its narrower state. **Revised 2026-11-17, the same
day:** the note first wrapped to a second line to fit the sentence, and then
stopped carrying the sentence at all. It shows only the asker's name now - or
"you" when it is you - because the bottom bar already announces "<name> wants a
yeehaw!" and the corner only has to be the part that persists after that
message fades. One short line, one reserved line, no wrapping.

**The first attempt pinned it at 150 instead** - the wider state - and clipped
the note. That removed the jump but cost the event text 22 pixels permanently,
and the owner reported within the hour that event descriptions were being cut
off because of it. 128 with a shorter note is strictly better: the event area
keeps its full 372 and nothing moves.

**Two lines are reserved under the button whether or not both are used**
(`_reserve_yeehaw_note_height`), or the top bar grows by two pixels the moment
somebody asks - the same fault in the other axis.

**The LOANS button rode half a line high.** Its box is centered in the bar, but
the blank minimum-payment label underneath still took a line, so the button sat
seven pixels above the middle. The label is now hidden rather than blank when
nothing is owed.

**That does not change the bar's height**, which is what the blank-rather-than-
hidden rule in `_refresh_loan_controls` exists to protect. The height comes
from the two reserved lines of the info label in the message column, which is
taller than the loan box either way. The docstring there now says so, because
the rule as written would otherwise forbid this.

**Superseded on 2026-11-17 by D101, which put the description in a panel of
its own.** The strip went back to two lines once it stopped being the only
place the news appeared. The counting below is kept because it is what proved
two lines was never enough *on its own*, which is the finding D101 acts on.

**The event description got three lines, not two.** Raising the yeehaw
fix was not enough on its own: counted across all ninety events in the content,
twenty-one need one line, forty-nine need two, **seventeen need three, two need
four and one needs five**. At a two-line reserve the longest fifth of the
game's writing was cut off mid-sentence. Three lines covers eighty-seven of the
ninety; the last three are 170 characters and up, which is a content question
rather than a layout one.

**The top bar was permanently taller for it** - 49 pixels to 62 - and held that
height whether the year's event was one line or three. It is back to two lines
and its original height under D101. That is D63's rule for
the bottom bar applied to the top one, and D63 also says what to do when a
message genuinely needs another line: raise the reserve, do not make it
conditional. This is that.

**Both corners are pinned by tests that measure**, not by looking:
`test_asking_for_a_yeehaw_does_not_move_the_event_text` and
`test_the_loans_button_is_centred_when_it_stands_alone`. Both were written
first, failed with the numbers above, and only then passed - which is the only
way to know a layout test is testing anything. The top bar has two more:
`test_the_top_bar_holds_one_height_for_every_event` walks all ninety, and
`test_almost_every_event_fits_the_space_reserved_for_it` fails if somebody adds
writing far longer than the rest.

**What it rules out.** Letting any of the three size itself from its contents.
And reclaiming the empty space under a short event description - that space is
the reserve, and the years with a long one are what it is for.

### D99 - A bankrupt stalk keeps its name and loses the rest of its row

**Decision.** When a stalk goes bankrupt its row shows the name and
`BANKRUPT!!!` across the space the detail used to occupy. The dividends, the
yearly change, the amount box and the buy button are hidden rather than
disabled.

**This is the original's shape**, and the audit had already described it -
"the whole detail area is replaced by a BANKRUPT!!! overlay" (section 3.1) -
and then marked it **Ported** when it was not. The port abbreviated it to
`BNKRT` in the price column and left everything else sitting there as though
it still meant something.

**The fault that prompted it.** Reported from play on 2026-11-17: a dead stalk
was still showing how many shares you could afford. The amount box had been
given the affordable maximum as its *placeholder* while the stalk was alive,
and going bankrupt cleared the box's `text` but not its `placeholder_text` - so
the row went on offering five thousand shares of a company that no longer
existed. `set_affordable_hint` already declined to run on a bankrupt row, which
is why it looked right in code and wrong on screen.

**Hidden, not disabled.** A grayed-out buy button still says there is something
here to buy. The original made the row inert and unmistakable, which is the
better answer for a thing that will sit on the board for the rest of the match.

**The row keeps its height**, so the board does not shift when a stalk dies
mid-match. The price label expands to take the freed space rather than anything
changing size.

**Checked by `test_a_bankrupt_row_shows_nothing_but_its_name`**, which sets the
affordable hint first and then kills the stalk - because the stale placeholder,
not the live one, was the actual bug.

**What it rules out.** Abbreviating the word to fit a column. Leaving any part
of the buy controls visible on a dead stalk.

### D100 - A description too long for its panel scrolls, because shrinking it does not work

**Amended 2026-11-18.** Two parts of this were reported as not working and are
gone. The **tooltip** repeated the whole description on one unwrapped line, so
it was redundant for anything short enough to fit and cut off for anything long
enough to want - "redundant and incomplete", which is exactly right. And the
**pause before the first step** was two idle ticks, nearly five seconds, which
is indistinguishable from hovering doing nothing; it is kept for the
wrap-around and dropped on the way in. The scrolling itself stands, and is now
tested by stepping it rather than by waiting on a timer.


**Decision.** A special event description that needs more than the three lines
reserved for it scrolls a line at a time on hover, and pins on click - the same
gesture a stalk's name already uses. `ScrollingLabel` is the vertical cousin of
`MarqueeLabel`.

**Three of the ninety need it.** Measured with the real label at the real
width: twenty-one descriptions fit one line, forty-nine fit two, seventeen fit
three, two need four and one needs five. Eighty-seven never move.

**Shrinking the font was tried first and was the owner's preference.** It does
not work, and the reason is worth keeping because the arithmetic says it should.

Terminus advances by whole pixels at every *even* size - 8 gives a 4x9 cell, 10
a 5x11, 12 a 6x12 - so by the character-grid rule in D40 those look like legal
sizes. They are not. The font has no designed shape below 12, so a smaller size
is rasterised from outlines with hinting off and comes out mangled: at 10 the
letter `m` collapses into a solid block and `i` loses its dot into the stem; at
8 apostrophes disappear entirely, turning "day's" into "day s". Rendered and
looked at, not inferred - a whole-number *advance* is not the same thing as a
whole-number *glyph*, and that is the trap.

**Size 10 would not have been enough anyway.** It fixes one of the three. Only
size 8 fits all ninety, and 8 is the unreadable one. So the font route could
not solve the problem even if the quality were acceptable.

**Why not simply reserve more lines.** Four lines still leaves one clipped and
five would take the top bar to about a quarter of a 360-pixel screen. The three
outliers are 170 characters and more where the rest are far shorter; sizing the
whole interface around them is the wrong trade.

**The whole text is in the tooltip too**, for a player who would rather read it
at once than wait for it.

**What it rules out.** Font sizes below 12 anywhere in this interface, for
anything. And rewriting the three long descriptions to fit, which was the other
way out and is the author's call rather than a layout fix.

### D101 - The year's news is a panel, not a strip along the top

**Decision.** When a year turns, a panel comes up in the middle of the screen
headed **Breaking Market News!** carrying the event's description and what it
did to which stalk. It dims the board and blocks it until the player closes it,
by the Close button, a click anywhere, or Escape. It appears **every** year,
including the ones with no event, where it says so.

**Why.** The event is the one thing each year that moves the market under you,
and it was living in a strip along the top of the board where it is easy to
miss entirely. Reported from play on 2026-11-17. Putting it in front of the
player once a year makes it news rather than furniture.

**This is new, not a port.** The original had nothing like it - the event only
ever appeared in its top strip. Recorded in original-game-audit.md section 18
with the rest of what this port added.

**Every year, which the owner chose over showing it only when something
happened.** In practice that is every year full stop: there is one event a
year, drawn from 45 per mood, and the bag refills when it empties. A year with
no event needs **every one of the nine targetable stalks to be bankrupt at
once** - `EventPool.draw` returns null only when no candidate has a living
target - so it is a wipeout, not a lull. BERRY BONDS is static and is never
targeted.

That case still gets a panel, saying "No special event this year." - the same
sentence the strip uses, so the two can never disagree - rather than being
silently skipped, which would read as the panel being broken in the one game
where everything has already gone wrong.

**It blocks on purpose.** A panel the board can be used around is a panel that
gets ignored, which is the fault this exists to fix. The cost is honest: in a
multiplayer game the others are still trading while you read, so reading
carefully is a small disadvantage. That is the same trade every player makes
and nobody is forced to read slowly.

**Closed three ways.** The button is there to be obvious the first time; a
click anywhere is for the ninth year of the fourth game, when hunting a small
target every year would be a toll; Escape because every other panel in the game
takes it.

**What it lets go of.** Two things built earlier the same day, both of which
were trying to make the strip carry the whole description on its own:

- The strip is back to **two lines** and its original height (D98, D100). It is
  a reminder of news already delivered now, so clipping there is correct -
  twenty of the ninety descriptions do - and the scrolling from D100 stays as
  the way to read a clipped one in place.
- The yeehaw corner keeps its narrow width and shows only the **asker's name**
  under the button rather than a sentence. The bottom bar already announces who
  asked; the corner is the part that has to persist after that message fades.

**What it rules out.** Making the panel optional or skippable-by-default - the
point is that it is in the way. And ever making the top strip the only place
the description appears again.

### D102 - The news panel can be switched off, and a clipped description offers the rest

**Superseded in part by D183, 2026-11-22.** The "Don't show again" box now
shows the setting rather than being clear every time the panel opens. The rest
stands.

**Decision.** The news panel carries a **Don't show again** tick box. Ticking
it is saved immediately and lasts beyond the match and beyond the session. The
Settings panel carries the same setting the other way up, as **Show the year's
news**, which is how it is turned back on.

**And the top strip now says when it has cut something short.** Twenty of the
ninety descriptions do not fit its two lines, and until now the text simply
stopped - nothing said there was more. A **... MORE** button appears at the end
of the strip when the description overflows, and pressing it brings the panel
back. Hovering still scrolls the strip in place (D100); the button is the
discoverable version of the same thing.

**Saved on the tick, not on the close.** A player who ticks the box and then
quits another way - Alt+F4 on a fullscreen window - still gets what they asked
for next time.

**The box is clear every time the panel opens.** It is a statement about the
future rather than a control that stays pressed, and a ticked box on a panel
that is nevertheless showing would read as broken.

**Settings is the way back, and it is not optional.** Without it the tick box
is a one-way door: a player who ticked it by accident could never see the
year's news again without hand-editing `user://settings.cfg`. That is the kind
of trap that is obvious once somebody falls into it and invisible before.

**The setting lives in a new `[game]` section** of the settings file rather than
`[display]`, because it is about how the game is played rather than how it
looks. The first thing in there.

**What it rules out.** A dismissal that only lasts the session - the ask was
explicitly for the rest of the game and future games. And making the panel the
only place a long description can be read: the strip scrolls, the tooltip
carries the whole thing, and MORE reopens the panel, so switching the panel off
costs nothing.

### D103 - Who is in a stalk is public; how much they hold is not

**Superseded in part by D105, 2026-11-18.** The investor list below stands, and
so does BERRY BONDS keeping its investors to itself. What no longer holds is
the redaction it was carved out of: position sizes, cash and the loan schedule
all travel now, because host migration needs every client to hold a whole
match. Read this for the Investors panel and D105 for what the wire carries.

**Decision.** Clicking a row on the board opens a panel with the company's
name, a paragraph about it, and **Investors** - the players holding it, by
name. The host sends every player the list of companies each other player is
in, and keeps the sizes of those positions back. Cash and the loan schedule
stay private as they were.

**This moves the line drawn in architecture.md section 5.3**, which had
holdings entirely redacted. The first ask was for amounts as well; the owner
narrowed it within the hour to membership only, which is a better line than
either end. Knowing somebody is in a company is enough to make the board a
place where players watch each other. Knowing *how much* would let you work out
their cash and their next move from the rankings.

**`PlayerState.invests_in` is the only question anything asks**, and it answers
from the amounts when it has them - your own player, and every player in an
offline game - and from the public list otherwise. So nothing in the UI has to
know which side of the wire it is on, and an offline game shows the same panel
as a networked one without a second code path.

**The membership is decoded before the private half is given up on.** The
player decoder returns early for anybody who is not you, and the first version
put the new field after that line, so rivals arrived with an empty list and the
Investors panel was silently always empty in multiplayer. Caught by a test that
applies an encoded state and asks about the other player.

**Descriptions are placeholder text.** Every stalk resource now has a
`description`, and all ten are lorem ipsum. The field exists so the panel has
something to lay out and so there is somewhere for the real ones to go; writing
them is the owner's, like every other line of the game's voice. A stalk with no
description shows "No description." rather than an invented one.

**BERRY BONDS never names its investors.** Added 2026-11-18 on the owner's
instruction: it is the risk-free instrument everybody parks money in, and who
is sitting in the safe haven is nobody's business - that is what a safe haven
is. Who has bet on a *company* is exactly what the rest of the board is for.

**Driven by a flag on the resource, not a check against the id in code.** The
original matched stalks by comparing display strings and needed a hardcoded
BERRY BONDS case for it, which is the mistake this port avoids everywhere
else. `investors_are_anonymous` sits beside the dividends, so a future
instrument that wants the same treatment sets it and needs no code change.

**It says the same whether or not anybody holds it.** "Nobody owns any yet"
where the truth is "we are not telling you" would be a lie, and a player could
read the difference between the two messages to work out the very thing being
withheld.

**Clicking the name opens the panel, and that cost the name's old trick.**
Reported from play straight after this shipped: the name is the most obvious
part of a row to click and it did nothing, because `MarqueeLabel` consumed the
click to pin its scrolling. Pinning is gone - the name scrolls on hover only -
and the label passes clicks through to the row. Pinning existed so a long name
could be read without holding the mouse still, which is exactly what this panel
does better.

**What it rules out.** Showing position sizes anywhere, to anyone but their
owner. And a per-match toggle for this: the owner chose it plainly over the
"open book versus hidden holdings" option the porting plan had recommended, so
that recommendation is settled rather than outstanding.


### D104 - Steam picks the new host; every client only asks who it is

When the host left a Steam game, everybody else was sent back to the title
screen. That is the behavior `_on_steam_lobby_member_left` was written for and
its own comment admitted it: "this game has no host migration, so their
departure ends the match for everybody."

**Steam already solves the hard half.** A Steam lobby outlives its owner -
there is no way to destroy one, as D68 records - and when the owner leaves,
Steam hands ownership to another member by itself. So there is no election to
run and nothing for the remaining players to agree on. Each one asks Steam the
same question, gets the same answer, and acts on it: *am I the owner now?*

The owner's Unity game does exactly this (`LobbyHostMigration.SteamMoveRoutine`
polls once a second for up to twenty seconds, then either starts hosting or
connects to whoever Steam named), and it is the right shape for the reason
above rather than because it was there first.

**The decision is a class with no Steam in it.** `LobbyMigration` is told who
this player is, who left, and who Steam currently says owns the lobby; it
answers `WAITING`, `BECOME_HOST`, `JOIN_NEW_HOST` or `GAVE_UP`. That split
exists because **none of the plumbing can be tested here** - it needs two Steam
accounts on two machines - so everything that can be got wrong without a second
machine is put where a test can reach it. `test_lobby_migration.gd` covers it.

Two details that are easy to get wrong and are therefore tested:

- **The departed host counts as "not decided yet".** Steam goes on reporting
  the leaver as the owner for a moment after they have gone, and taking that at
  face value means trying to reconnect to the player who just left.
- **An answer after the deadline is still an answer.** The twenty seconds are
  for a lobby that never replies, not a slow one.

`Main` polls every half second rather than every frame, and ignores the
session's own `connection_ended` while a migration is running - the same
departure arrives twice, once from Steam and once from the dying connection,
and acting on the second would drop the player onto the title screen while a
new host was being found for them. **Corrected by D449:** this assumed Steam's
report always arrives first. It need not, and either one now starts the
migration.

**What it rules out.** Electing a host among the peers, and any notion of a
dedicated server. Also direct (non-Steam) play: ENet has no lobby to hand on,
so a direct match still ends when its host leaves, and says so.


### D105 - Every client holds the whole match, so any of them can host it

Reverses the redaction half of D103. Decided 2026-11-18, by the owner, in these
terms: this is "a very simple and casual game that is just betting on a random
number generator", so secrecy is not important - but "a player shouldn't be able
to change data for another player", so **integrity is**.

Those two sentences settle the design, because the two things had been
conflated. The host sends every client a complete snapshot now: everybody's
cash, share counts and loan schedule, not only their own.

**Why it had to change for migration.** A new host carries the match on from a
copy it already holds. A redacted copy is not a match - it is missing every
other player's position - so a client promoted to host would have had to ask
the remaining players what they owned.

That was buildable and was half-built before being thrown away. Net worth is
public and exactly derivable from cash, prices, shares and debt, all integers,
so a new host could have checked each claim against the figure already on the
board and caught a liar. It was dropped because:

- **The departed host's own half is unrecoverable** however clever the checking
  is. Nobody was ever told it. So that player's position had to be frozen or
  written off regardless, which is a rule invented to serve a mechanism.
- **It is a protocol, a round of waiting, and a failure mode** for every
  player, every migration, to reconstruct something that could simply have
  been sent in the first place.
- Keeping cash secret was buying nothing anybody wanted. The game's own board
  publishes net worth, which is the number players actually watch.

**What integrity means here, and what it does not.** The host still owns every
rule. A client sends requests - "buy 5 of X" - and the host validates them
against its own state; nothing a client says about a position is believed, its
own included. Seeing a number and being able to change it are different powers
and only the first was given away. `test_networked_session.gd` asserts both
halves: a client ends up holding a rival's real cash, and cannot spend it.

**What changed in the code.** `StateSync.encode_state` no longer takes a
recipient and the host builds one snapshot for everybody instead of one each.
`PlayerState.invested_in` and the wire's `has_loan` are gone - both were the
public shadow of a field that now travels in full - and `invests_in` is simply
"do they hold any". `apply_player` overwrites rather than tiptoeing round
absent keys.

**The random stream's position travels too.** A match is reproducible from its
seed *plus the number of draws taken off it*. Seeded afresh from `rng_seed`, a
new host would deal year one's rolls out again in year six. So `rng_state`
rides in every snapshot and `MatchAuthority.adopt_rng_state` picks the stream
up where the departed host left it. Zero is not a reserved value - a freshly
seeded generator sits somewhere arbitrary - so a new host adopts whatever it is
given rather than testing for "unset".

**A lobby is re-hosted; a match is taken over.** Nobody in a lobby has a
position yet, so there is nothing to preserve and the simplest correct thing is
a fresh lobby with the same settings, which the others rejoin as they would any
new game. A match in progress goes through `HostSession.take_over`, which wraps
the client's own `GameState` in a `MatchAuthority` and closes the lobby.

**Returning players are recognized by Steam, not by what they say.** This is
the rejoin D47 deferred, and it was deferred for exactly the reason it is now
possible: handing a slot back hands over its cash, holdings and loan, so "is
this the same person" must be answered by something the arriving client does
not get to choose. A Steam ID comes with the connection; a display name is
typed in by whoever is connecting. A connection with no Steam reclaims nothing,
because matching 0 against 0 would let any arrival walk into the richest vacant
slot. This also fixes an ordinary mid-match dropout, which previously could not
come back at all.

Everybody except the new host starts vacated and reclaims their slot as they
arrive. That is not tidiness: the year gate counts every active player, so
leaving them in would hang the match on people who have not yet had a chance to
reconnect - the deadlock D47 is about.

**Two things this does not do, stated rather than implied.**

- **Whoever Steam promotes is trusted.** They could have tampered with their
  own copy before promoting it. Steam chooses who that is, not this game. There
  is a cheap check available and not built: every client now holds an identical
  snapshot, so each could compare the new host's first one against what it
  already had and object. It is not built because a false positive would
  disconnect an honest player, and nothing has been seen to justify it yet.
- **A migrating player sees a frozen screen for up to twenty seconds** with
  nothing on it saying why. Telling them needs a new piece of UI and its words
  are the owner's to write, so an empty wait was chosen over an invented
  message. **Closed by D337** (2026-12-04): the owner supplied the words.

**What it rules out.** Per-recipient redaction, and the `GameSettings`
open-book toggle Phase 8 recommended - there is no toggle, and the book is
open.


### D106 - A lobby that is changing hands must not be shut down on the way out

The first fault reported from playing D104/D105 over two accounts: the lobby
migrated correctly and the new host could start the match, but **the migrated
lobby was not listed in the browser and nobody could join it.**

**The departing host had killed it on the way out.** D68 established that Steam
offers no way to destroy a lobby - one exists until its last member leaves -
so a host leaving shut theirs down as far as Steam allows, by both available
means: the `state` key the browser's filter reads, and `setLobbyJoinable`.
That was right when a host leaving ended the game. It is sabotage when the
lobby is about to change hands.

So `leave_lobby_as_host` now asks how many members are left. One (just the
host) is a lobby dying, and is shut down as before. More than one is a lobby
changing hands, and is left exactly as it is for them to migrate into.

**And the new host advertises it again anyway.** Belt and braces, because the
departing player may have shut it down before this fix, or crashed, or raced
the member count. A new host taking over a *lobby* rewrites `game`, `state` and
the settings and sets it joinable; that is `reopen_lobby_to_the_browser`.
Rewriting all of it rather than only the one key that was wrong is deliberate -
the lobby is being advertised from scratch, and a key the previous owner
cleared would otherwise leave a row the browser filters out or cannot label.

**The second finding, which the report did not name but follows from it.**
Closing a lobby by *both* means also blocks a returning player, because
`setLobbyJoinable(false)` stops anybody getting in at all - invite or stale
lobby id included. The mid-match reclaim D105 built was therefore unreachable:
a dropped player comes back through the same lobby, and Steam's door was
bolted. The two mechanisms are now used separately:

| | Listed in the browser | Joinable |
|---|---|---|
| Lobby, waiting to start | yes | yes |
| Match under way | no | **yes** |
| Host left, nobody else there | no | no |

A match under way staying joinable is the point: **the host is the gatekeeper,
not Steam.** An arrival is matched against the roster by Steam ID and either
reclaims their seat or is turned away with a reason (`_slot_to_reclaim`), which
is a better answer than a silent Steam-level refusal and is the only way back
in for somebody whose connection dropped.

**What it rules out.** Treating "the host left" as one event. It is two, and
which one it is depends on whether anybody else is still in the lobby.

**Not covered by the suite.** All three calls are Steam calls, and the suite
must not reach for Steam (testing.md). Only the guards in front of them are
tested - that a local game or a client with no lobby calls them harmlessly.
The behavior is manual-testing.md A9.


### D107 - Migration needs two waits, and the Unity game already knew both

The second fault from playing D104: after the lobby migrated, **the new host
could not be connected to.** It hosted without error and played perfectly well
by itself, and every attempt to join it sat on "connecting" until it gave up.

Two causes, and the owner's Unity game carries a named constant for each. That
implementation was read for its *decision* logic when D104 was written - who
takes over, and the twenty-second deadline - and these two numbers were not
carried across with it. They should have been: a constant with a name like
`NewHostStartDelaySeconds` is somebody recording a fault.

**1. A listen socket opened in the same frame as the old peer closed comes up
dead.** The new host tore its client connection down and called
`host_with_lobby` immediately afterwards. Steam had not finished letting go of
the virtual port, and what came back was a peer that reported no error, served
its own process correctly, and accepted nobody. `NEW_HOST_START_SECONDS` is
half a second between the two, matching `NewHostStartDelaySeconds`.

That symptom is worth remembering because it is so misleading: **the new host
sees a working game.** Nothing on that machine is wrong. The fault is only
visible from another one.

**2. One attempt to reach the new host is not enough.** Steam needs a moment to
route to a host that has only just started listening, so an attempt that lands
too early fails for good - the client waits out its own join timeout and gives
up. The port made exactly one attempt and then stopped. It now makes another
on every poll, once a second until one connects or the twenty seconds run out,
which is what `SteamMoveRoutine` does by calling `JoinSteamHost` on every turn
of its loop.

Making this work needed two smaller corrections. An attempt during a migration
**keeps the Steam lobby** rather than leaving it, because the lobby is where
the new host is rather than something being left behind; it used to leave,
which is nonsense on an attempt that is about to be retried. And it **swaps no
screen**, because a half-built session would otherwise put an empty lobby or an
empty market up once per attempt. `Main` watches for the welcome instead and
shows the right screen when one actually arrives.

**What it rules out.** Treating a transport as available the instant it reports
no error. Both of these are the same lesson: over Steam, "no error" and "ready"
are different things, and only time tells them apart.

**Still not covered by the suite**, for the usual reason - it is all Steam. The
decision core and the takeover are unit-tested; the waiting is not.


### D107a - "... MORE" sits in a box of its own, which is a fallback, not the ask

**What was asked for: a button that reads as part of the description**, at the
very end of it, the way "...more" ends a truncated paragraph on a web page.
The owner's words: it "should be a part of the special event text at the very
end, not its own separate section blocking all text from its large block."
What is built is not that. It is what the owner specified *after* two failed
attempts, prefaced with "since you cannot do this". Recording that honestly
matters, because a successor reading only the result would think the result
was the requirement.

**Attempt one: a column in the row.** The button was a second child of an
`HBoxContainer` beside the description. An HBoxContainer gives a sibling its
width for the full height of the row, so a button one line tall took a column
out of *every* line: the first line ended in mid-air with an empty block
beside it. Moving it between rows changed which text it spoiled rather than
stopping it.

**Attempt two: an overlay inside the label.** Anchored to the label's bottom
right corner it took no width, but it sat on top of the text - a few pixels
low, covering the end of the second line. Snapping its left edge to the
character grid stopped it bisecting a letter; it did not stop it covering
them.

**What is built now**, to the owner's drawing: the button keeps a box of its
own in the row and sits at the *foot* of that box, so it lines up with the
second line of the description rather than the first. Nothing is covered and
the description is one column narrower than it would be with no button.

**Why the real thing was not built, for whoever picks this up.** A `Label`
cannot do it. The button has to occupy space on the *last visible line only*,
and a Label offers no way to say that - it wraps all lines to one width. The
tool that can is `RichTextLabel`, where the button becomes an inline
`[url=more]` at the end of the text and `meta_clicked` replaces `pressed`.

The catch, and the reason it was dodged twice: **the inline marker has to go
at the end of the *visible* text, not the end of the description**, so the
text must be truncated by hand. That means laying it out, asking
`get_line_range(1)` where the second line ends, cutting there and appending
the marker - a two-pass measure-then-set, redone on every resize. And it
fights the hover-scrolling from D100, which needs the whole description in the
label: scrolling and truncation cannot both be true at once, so hovering would
have to restore the full text and leaving would have to re-truncate it.

That is a real piece of work rather than an impossibility, and the fallback
above is what is in the game until somebody does it.

Two tests in `test_gameplay_screen.gd` pin the fallback: the button having a
box of its own beside the description, and its bottom lining up with the
description's. `tools/more_shot.gd` renders the strip with a description too
long for it - this was a fault nobody could see in a passing test and anybody
could see in a picture, which is the whole argument for that tool existing.


### D108 - The orchestration is where the faults were, so that is what is tested now

Three host-migration faults were reported from play in a row - D106, D107, and
the one below - and **the suite caught none of them.** It had 759 tests at the
time, including fifteen on migration. Worth writing down properly, because the
lesson is not "write more tests".

**Every one of the three was in `Main`.** Not in `LobbyMigration`, which
decides who takes over and is tested thoroughly, and not in
`HostSession.take_over`, which continues a match and is tested thoroughly.
They were in the orchestration between those two: noticing the host had left,
waiting the right amount, tearing down in the right order, retrying, and
choosing what to tell Steam about the lobby. That code does not call the Steam
API. **It only acts on answers that come from it** - who owns the lobby, which
member left - and that is precisely why it was testable all along and was not
being tested.

The third fault is the clearest example. The reconnect check asked "is the
client connected?", and the session still mounted when the host leaves is a
client that has joined - it joined the host who just left. So the migration
declared success on its first poll, before attempting anything, and stopped.
In play that looked like no migration at all: the lobby kept showing the
departed player as host, anybody trying to rejoin sat on "connecting" because
nobody had taken over, and eventually the dead connection timed out. One
boolean - "has *this migration* tried yet" - is the whole fix.

**What changed, beyond the fix.** Two seams, both of which exist only so the
orchestration can be driven without Steam:

- `StubSteamService` answers `is_running`, `current_lobby`, `lobby_owner` and
  the rest, and *records* the lobby-visibility calls rather than making them.
  What `Main` chose is the testable part; what Steam would do with it is not.
- `SteamTransportSource` is where `Main` gets a `SteamTransport` from. It
  exists because calling the real Steam API uninitialised does not return an
  error - **it takes the process down with a signal 11**, which is what
  happened the first time a test reached that line. The stub hands back an
  ordinary engine peer, so everything above the transport runs for real.

`test_main_migration.gd` then drives the whole sequence: the host leaving,
Steam not having decided, Steam still naming the leaver, being made the owner,
standing down and hosting a turn later, following somebody else and retrying,
giving up after twenty seconds, and the dying connection not canceling any of
it. **It was checked by reinstating the fault**: six of its thirteen tests
failed, including the one named for it. A test that has never failed is not
evidence (testing.md says this already).

It also covers D106 and D107 in passing - that a migrated lobby is advertised
again, that a match taken over is hidden instead, and that standing down and
hosting happen a turn apart rather than together.

**What it rules out.** "It needs Steam, so it cannot be tested." That was true
of about four lines and was being used to excuse several hundred. What still
genuinely cannot be tested is what Steam does with a lobby and whether a peer
is reachable; that remains manual-testing.md A9.


### D108a - Migration gets a log, and the no-print rule gets one exemption

**Host migration is the one thing in this game that cannot be watched.** It
happens on somebody else's machine, in the seconds after a host walks out, and
every way it fails looks like something else failing: a board that stops
updating, a player stuck on "connecting", a game that carries on single-handed.
Three faults (D106, D107, D108) were diagnosed by reasoning from symptoms,
twice wrongly, because nothing recorded what the code actually did.

So the migration path now prints what it is doing - the host leaving, who Steam
named, standing down, hosting, reconnecting, giving up - and those lines land in
the log file (development.md S10), which is the only account anybody has of a
handover that has already happened.

**This breaks a rule that is checked, so the check was amended rather than
dodged.** `test_conventions.gd` forbids `print()` in `src/`, on the grounds
that it is either a leftover trace or output that belongs on screen. This is
neither. The exemption is keyed to the `MIGRATION_LOG` constant, so it covers
these lines and cannot be widened by accident - any other `print` still fails
the suite.

**What it rules out.** Diagnosing a migration from what the player saw. The
question "did it migrate, or did it quietly become a single-player game?" is
answerable from the log and was not answerable from the screen.


### D109 - The host marker follows the host, instead of meaning "first in the list"

Found while answering a question about what the board shows after a host
leaves, and worth recording because it was wrong for a reason that only
migration could expose.

`GameState.host_player_id()` returned `players[0].id`. That was correct for as
long as the host never changed: the host made the match, so they were slot
zero, so first-in-the-list was the host.

Migration breaks both halves of that. The new host can be any slot, and the
player who left is taken out of `players` entirely (D47) - so the first player
still in the match is just whoever is left, and the board hangs "(Host)" on
them.

**It is invisible with two players**, which is how it survived: when one of two
leaves, the survivor is both the new host and the only entry, so the label is
right by accident. From three players up it names a bystander.

So `GameState.hosted_by` is set by whoever is actually hosting - in
`HostSession.host` and again in `take_over` - and travels in the snapshot, with
the old first-player rule kept as the fallback for a local game, where it is
right by definition.

**What it rules out.** Deriving anything about *roles* from the order of
`players`. That list is the active roster and migration makes it change shape;
it answers "who is playing", not "whose machine this is".

---

### D110 - An absent player stays in the match and leaves the ready gate
**2026-11-18 · Accepted** (amends D47)

A player whose peer has gone is marked `PlayerState.is_away` and stays in
`state.players`. `GameState.all_players_ready()` skips away players; everything
else - dividends, splits, bankruptcies, loan interest, missed-payment
penalties, net worth, the rankings and the winner - treats them exactly as it
treats a player sitting at the keyboard.

**Why.** The owner asked for rejoining, and specified that while you are away
"the game goes on without you and your position is still affected". Under D47
that was impossible: a dropped player was removed from `state.players`, which
is the list `YearResolver` walks, so they earned nothing, were charged nothing
and ranked nowhere. Coming back would have returned the position they left
rather than the one the match had been building for them, which is a save file,
not a rejoin.

D47 removed them for one reason only - the all-ready gate counted every player,
so a dropout deadlocked the year (D46). That is a problem with the **gate**, and
fixing it in the gate costs one flag and one loop. Removing the player fixed the
gate by taking a sledgehammer to the economy.

**What it buys beyond the rejoin.** Three things that were simply wrong before
and are now right by construction:

- **A migration no longer costs everybody a year.** `take_over` marks every
  player except the new host as away, and they keep being paid while they
  reconnect.
- **`HostSession` keeps one list instead of two.** `_roster` held every slot and
  `state.players` held that list minus the dropouts, rebuilt on every arrival
  and departure by `_rebuild_active_players`. The difference between them *was*
  this flag. Both are gone, and `state.players` is the roster.
- **`display_name_of` stopped needing its own lookup.** It existed because
  `state.player_by_id` stopped finding a player at exactly the moment a screen
  wanted to name them.

**The missed loan payments needed no new rule.** `LoanRules.process_year_end`
records a miss whenever `paid_this_year` is false, and an absent player never
pays, so the existing 10% / 15% / seizure schedule applies the moment they stay
in the pipeline. Three years away with a loan outstanding wipes a player out.
The owner was told this and called it "tough but fair". It is pinned down in
`test_away_players.gd` because it is a load-bearing accident rather than
something anybody wrote.

**What it rules out, and the hazard it introduces.**

- **An away player can win a match they were absent for half of.** The owner was
  told and asked for it anyway. It cuts both ways: they can also be overtaken
  while they are gone.
- **A match everybody has left must not resolve years.** With the gate skipping
  away players, a deserted match satisfies it vacuously - nobody present, so
  nobody unready - and would run itself to the end before anybody could rejoin.
  `all_players_ready()` returns false when nobody is present, which is the
  guard, and `test_a_match_everybody_has_left_does_not_resolve_years` is why it
  will stay.
- **Reading a role off the order of `players` is now wronger than it was.** The
  host who walked out is still first in the list. D109 already said not to; this
  makes the mistake invisible in two-player play and wrong from three up.

**Where it lives.** `PlayerState.is_away`, `GameState.players_present()` and
`all_players_ready()`, `HostSession._on_peer_disconnected`, `_reclaim_slot`,
`take_over` and `waiting_on()`, `StateSync.encode_player`/`apply_player`,
`YeehawRules.validate_request`, and the `(away)` tag and gray dot in
`RankingRow`. Tested in `test_away_players.gd` (20 tests),
`test_networked_session.gd` and `test_host_migration.gd`.

---

### D111 - Rejoining is a remembered lobby id, and nothing more than that
**2026-11-18 · Accepted, and amended by D115 the same day**

**Two entries amend this one.** D115 is the half it was missing: the button is
now offered only once Steam has confirmed the lobby is still a game worth going
back to, rather than offered on trust and allowed to fail. D116 corrects the
bullet below about the welcome landing on the playing screen, which was true of
REJOIN GAME and false of every other way back in.

REJOIN GAME sits at the right-hand end of the title screen's bottom row,
opposite QUIT TO DESKTOP, and appears only when this machine has an online
match to go back to. Pressing it joins the remembered Steam lobby and the
existing reclaim path does the rest.

**Why there was nothing to build.** Every piece already existed, for host
migration:

- The lobby of a match in progress is unlisted but **still joinable**. The
  `state` metadata key is what the browser filters on and `setLobbyJoinable` is
  Steam's own door; D106 separated them precisely so somebody could come back.
  So `Steam.joinLobby(id)` works on a running match and needs no new API.
- `HostSession._slot_to_reclaim` matches an arriving Steam ID against the roster
  and `_reclaim_slot` seats them on it (D105). Steam ID is the identity check
  and must stay that way: a display name is typed in by whoever is connecting.
- The lobby owner is read at rejoin time, so a match that changed hands while
  this player was away is rejoined through whoever hosts it now (D104).

What was missing was a **route**, and the route is a lobby id written down.

**Where the record lives: `user://last_match.cfg`, not `UserSettings`.** D71
kept match state out of the settings file deliberately, and this is the
opposite kind of thing from a preference: written when a match reaches the
playing screen, forgotten when it ends, meaningless a week later. Its own file
also means a stale rejoin record and somebody's volume setting cannot damage
each other. It holds a lobby id and the game's name, and nothing worth forging -
the position comes from the host, and the seat from Steam.

**Written in `Main._show_gameplay`**, because every route into the playing
screen passes through it: hosting, joining, a migrated host, a migrated client,
and a rejoin. One call instead of five.

**Decisions inside it, each put to the owner on 2026-11-18 and accepted:**

- **A deliberate "quit to menu" is rejoinable, like a crash.** The host cannot
  tell the two apart - a peer simply stops answering - so a distinction would
  mean inventing one, and "I had to go, let me back in" is the ordinary case.
- **A failed rejoin does not forget the match.** A Steam relay having a bad
  minute would otherwise destroy the only route back into a game that is still
  being played. The record is forgotten when the match *ends*, which is the one
  thing the game knows first-hand, and overwritten by the next match.
  *(Amended by D115: still true of a failure or a silence, but the button is no
  longer offered on trust and then allowed to fail — Steam is asked first, and
  a definite "that game is not there" does forget it.)*
- **The welcome lands on the playing screen, unconditionally.** A match is only
  remembered once it has reached the board, so there is no lobby for a rejoin to
  arrive in. This is why no "has the match started" flag had to be added to the
  snapshot.
  *(Amended by D116: true of this route and of no other. Steam's friends list
  and an accepted invite come in through the ordinary join path, which shows
  the lobby and waits to be told the match has begun — so the host now tells a
  reclaiming peer, rather than `Main` knowing it by arrangement.)*
- **A finished match refuses the returning player, with its own sentence.** This
  refusal only became reachable with this feature: the title screen offers a
  match it has no way of knowing has ended, because the player was not there to
  see it finish. Without it they would be welcomed onto a final board and left
  looking at a result as though it were a turn. `HostSession.why_not_rejoin` is
  the one place both refusals are decided, kept pure so the rule is testable
  without peers.
- **No confirmation on the button.** Rejoining a game you were already in takes
  nothing away from you.

**What it rules out.** An invite from the host into a running match. The owner
was explicit that a player who was *not* in the match must not be let in, and
the two were briefly conflated. Nothing here lets a host add anybody: the only
way past `_on_introduced` is a Steam ID already on the roster.

**Not verified in play.** Everything that talks to Steam needs two accounts on
two machines; see manual-testing.md B6. What the code establishes is that
nothing in this project closes the door - `hide_lobby_from_the_browser` writes
metadata only, and the single `setLobbyJoinable(false)` is guarded by the host
being the last member out. Whether Steam itself admits a client to an unlisted
lobby is unverified, as is whether the friends list offers "Join Game" for one
(which, if it does, already works: `join_requested` is wired to
`Main.join_online_game`).

**Where it lives.** `src/data/last_match.gd`, `Main._on_rejoin_requested`,
`_rejoin_the_match`, `_on_rejoin_landed`, `_give_up_on_rejoin`,
`_remember_this_match`, `MainMenu.offer_rejoin`, and
`HostSession.why_not_rejoin`. Tested in `test_main_rejoin.gd` (21 tests) and
`test_host_migration.gd`.

---

### D112 - A refused join reports itself, instead of failing in silence
**2026-11-18 · Accepted**

`SteamService.lobby_failed` is connected in `Main._watch_the_service`, which
every path that touches Steam goes through, rather than only in
`_on_host_online_requested`.

**The fault.** It was connected only when *hosting*. A join Steam refused - a
lobby that no longer exists, one that is full, one not open to new players -
emitted its reason to nobody at all. `SteamService._why_refused` words those
three with some care, and D67 records the owner meeting the proof that code 3
deserves its own sentence. None of it reached the screen: picking a stale game
out of the browser reported nothing and looked like a button that did not work.

**Why it surfaced now.** REJOIN GAME must fail with a sentence rather than hang,
and writing the test for that found the gap in the path it shares with the
browser. Found by reading rather than from play, which is the one kind of bug
this project has had trouble finding - see D108.

**Where it lives.** `Main._watch_the_service`, and `_on_steam_lobby_failed`,
which now also clears `_pending_join_lobby` and `_rejoining`. Tested by
`test_main_rejoin.gd::test_steam_refusing_the_lobby_says_so_on_the_title_screen`.

---

### D113 - A one-line conditional hid a typed-array fault on the branch that mattered
**2026-11-18 · Accepted**

`GameOverScreen._render` read

    var winners: Array[StringName] = result.winners if result != null else []

which is wrong in a way that only fires when `result` is null: a bare `[]` is an
untyped `Array`, and assigning one to an `Array[StringName]` is a **run-time**
error, not a parse error. So the defensive branch - the one written to keep the
screen up when a match has no result yet - was the branch that took the screen
down. It is now an if/else block.

**Why it sat there.** Nothing in play reaches it. A match that is over has a
result, so `latest_result()` is never null by the time this screen is built. It
was found by a test that drove `Main._on_match_finished` on a state with no
history.

**Worth recording because the shape recurs.** Static typing is enforced here as
a parse error (`untyped_declaration=2`), and that has made it easy to assume the
parser catches typed-collection mistakes. It does not catch this one. The
project already bans conditional expressions split across lines for readability
(`test_conventions.gd`); this is a second reason to prefer the block, and the
one-line form was inside the rule.

**Where it lives.** `src/ui/screens/game_over/game_over_screen.gd`.

---

### D114 - A session that fails to open its socket frees itself
**2026-11-18 · Accepted**

`HostSession.host`, `HostSession.take_over` and `ClientSession.join` build the
session Node *before* asking the transport for a socket, and on failure they
returned `{session: null, error: ...}` while leaving that Node unparented and
unfreed - an orphan for the rest of the process. They now free it.

Harmless in a real game, which gives up after one such failure, and the reason
the suite reported orphans it was not responsible for. Worth a line because the
"build, then try, then report" shape is the right one and will be copied: the
free is the part that is easy to leave out.

**Where it lives.** `src/net/host_session.gd`, `src/net/client_session.gd`. The
suite's orphan count went from 10 to 3.

---

### D115 - A remembered lobby is a candidate, and Steam is the authority
**2026-11-18 · Accepted** (amends D111)

Before REJOIN GAME is offered, `Main` asks Steam whether the remembered lobby
still exists and whether the match in it is still being played
(`SteamService.request_lobby_details`, which wraps `requestLobbyData`). The
button is hidden until that answer comes back good, re-asked every five seconds
while the title screen is up, and the record is thrown away when the answer is
a definite no.

**The fault, reported from play on 2026-11-18** - after the feature itself
worked over Steam, which it did first time. A player who left a game they were
the last one in came back to a title screen still offering it. Pressing it said
"That game no longer exists." Playing a single-player game in between changed
nothing, because nothing in that path touches the record. The owner's words:
"this seems like it will be very confusing to the player."

**D111 got one half right and the other half wrong.** The half it got right is
that a *failed attempt* must not forget the match: a Steam relay having a bad
minute would otherwise destroy the only route back into a game still being
played. That reasoning stands. The half it got wrong is that it left the
failed attempt as the **only** way to find out, so the player did the
discovering, by pressing a button. Remembering a lobby was treated as knowing
it was alive, and those are different things.

**Steam can be asked, and this is what it is for.** `requestLobbyData` refreshes
the metadata of a lobby this process is **not** in and answers on
`lobby_data_update`. It is the only way to tell a match still being played from
one that ended, because neither is in the lobby browser - a match in progress is
deliberately unlisted (D106). Verified against the installed plugin with
`tools/steam_signals.gd` rather than against documentation for some other
version.

**Three answers, one of which offers the button:**

| Answer | Button | Record |
|---|---|---|
| The lobby exists and its state is not `over` | shown | kept |
| The lobby is gone, or its state is `over` | hidden | **forgotten** |
| Steam did not answer | hidden | kept, asked again in five seconds |

**Failing closed is the change in posture.** D111 offered the button and let the
attempt fail; this hides it and lets the next tick put it back. A player never
presses a button that cannot work, and a flicker of a bad connection costs five
seconds rather than a seat. The distinction D111 drew is kept exactly where it
belongs: a *silence* still does not forget, and only a definite "that game is
not there" does.

**`STATE_OVER` is new, and is for somebody who was not there.** A match that
ends does not take its lobby with it - everybody is still in it, reading the
result screen - so the lobby is alive and reachable and a returning player
would be let in and put on a dead board. The host writes `state = over` when
the match finishes, which is the only way a player who was away can learn that
it did. The host's own refusal ("That game has finished.", D111) is still there
as the backstop; this is what stops it being reached.

**One case is answered without asking Steam anything.** When this process
leaves a lobby it was the last member of, the game is definitively over and it
watched that happen, so `leave_lobby_as_host` now reports it and the record is
dropped on the spot. That is exactly the case that was reported, and it is
fixed whether or not Steam's answer for a destroyed lobby turns out to be the
one assumed.

**What it rules out, and what is still unverified.**

- **The button can appear a moment after the title screen does.** It is hidden,
  then shown when Steam answers. Offering it immediately and retracting it would
  be worse: a button that moves under the cursor.
- **With Steam closed the button never appears.** Correct rather than
  unfortunate - there is nothing it could do - and the record is kept, so it
  comes back when Steam does.
- **Whether Steam reports `success = 0` for a lobby that no longer exists** is
  assumed, not verified. If instead it simply never answers, the behavior is
  still right: no button, and the record lingers harmlessly on disk. The design
  is correct under either, which is why it was built this way rather than
  waiting for a two-machine run to settle it.

**Where it lives.** `SteamService.STATE_OVER`, `mark_lobby_finished`,
`request_lobby_details`, `lobby_details`, `_on_lobby_data_update` and
`leave_lobby_as_host`'s return value; `Main._ask_whether_the_remembered_match_is_still_there`,
`_on_steam_lobby_details`, `_offer_rejoin_on_the_menu`, `_tick_the_rejoin_check`
and `REJOIN_CHECK_SECONDS`. Seventeen tests in `test_main_rejoin.gd`.

**Standing with the field.** The shape - remember a handle, ask the service
whether it is still live, offer the action only then, treat an empty answer as
ordinary rather than as an error - is the one Epic's EOS documents for
reconnecting to a session, and matches the general advice to decide what to
show from a health signal rather than from a stored id. Nothing here is novel;
the first version simply skipped the middle step.

---

### D116 - The welcome says who you are; something has to say the game is on
**2026-11-19 · Accepted** (amends D111)

`HostSession._on_introduced` sends `_rpc_match_started` to a reclaiming peer,
right after the welcome.

**What was wrong.** The welcome carries a player id and a snapshot, and neither
of them says whether the match has *started*. A client cannot work it out
either: year 0 is a real year, and a lobby that has not begun and a match on
its opening position produce the same snapshot. The lobby screen swaps itself
for the board on the client's `match_started` signal, and that signal was only
ever sent by `start_match()` - which, for somebody coming back, ran long ago.

So a reclaiming client was **seated correctly and then stranded**: put back on
its own slot with its own cash and holdings, and left looking at a lobby
screen while the match ran on without it. With a Ready button that was
enabled, and that reached `_apply_ready` on the host, where readiness means
"advance the year".

**Why REJOIN GAME never showed it.** That route suppresses the lobby screen
entirely (`join_steam_match` with `reconnecting`) and `Main._on_rejoin_landed`
puts the board up itself when the welcome arrives. D111 recorded that as a
decision - "the welcome lands on the playing screen, unconditionally" - and
justified it by noting a match is only remembered once it has reached the
board, so there is no lobby to arrive in. That was true of REJOIN GAME and
false of everything else.

**Everything else** is Steam's friends-list "Join Game" and an accepted invite,
both of which arrive through `Main.join_online_game` - the ordinary join path,
which shows the lobby and waits to be told. The owner asked on 2026-11-19
whether that route would work. The seat reclaim half of it did; the screen half
did not.

**Why the host tells the client, rather than the client working it out.**
`join_online_game` could have guessed, by checking whether the arriving lobby
matches the remembered one. That fails exactly where it matters most: a player
on a fresh install, a different PC, or one who cleared their record has no
remembered lobby and is precisely the person using the friends list. The host
is the only party that knows, it already has a signal that means this, and
saying it costs one line. One fix for every route in, including routes nobody
has thought of yet.

**Ordering is not luck.** `_rpc_welcome` and `_rpc_match_started` are both
`("authority", "call_remote", "reliable")`, so they arrive in the order sent:
the state is applied and `has_joined` is true before anything acts on the
second.

**What it rules out.** Nothing. The paths that already worked have no listener
for the extra signal - REJOIN GAME and host migration both suppress the lobby
screen - so it is received and dropped. A lobby migration never reaches this
branch at all, because the new host re-hosts with the lobby open.

**Where it lives.** `HostSession._on_introduced`. Tested in
`test_networked_session.gd`, which now exercises the whole reclaim over a real
socket: `NetHarness.start` takes Steam ids, and `_slot_to_reclaim` only ever
asks for an integer, so ENet carries a reclaim end to end with no Steam
anywhere. That is four tests covering something that previously had none below
the `Main` level.

---

### D117 - Quitting to desktop mid-match asks; the window's X still does not
**2026-11-19 · Accepted**

The pause menu's **Exit to Desktop** raises a confirmation before closing the
game. Clicking the window's X, and the title screen's QUIT TO DESKTOP, still do
not ask.

**The fault, reported from play.** Exit to Desktop sat two buttons under Leave
Game, which asks, and closed the game on the press. A misclick ended the
session. There was no argument for the asymmetry: both buttons end the match
you are in, and one of them also ends the program.

**Why the X is different, and why that is not an inconsistency.** D71 decided
that `_notification` must not ask, on the grounds that a confirmation in front
of a window that is already going away is an argument with somebody who has
finished. That reasoning is about the *X*, and it holds. What it never covered
is a button inside a menu, sitting beside one that asks, reachable by accident.
The title screen's button is a third case and also stays silent: there is no
match to lose from there, and D111's wording for it says so.

So the rule is not "quitting asks". It is **"a press that can end a match you
are in the middle of asks"**, which is true of this button, false of the X,
and false of the title screen.

**Its own `ConfirmPanel`, not the leave prompt's.** `confirmed` is connected
once, when the panel is built, and a shared panel would need its handler
swapped on every ask. That is precisely how a yes ends up doing the other
thing. Two questions, two panels, two yeses that cannot be confused;
`test_leaving_and_quitting_do_not_share_a_confirmation` is there to keep it
that way.

**The pause menu now closes on the press**, which reverses a smaller decision
recorded in `test_quitting_stays_open_until_the_host_acts`: it used to stay
open because "closing first would flash the board for a frame on the way out".
True while the press was final; false now that the player may say no, and a
menu left standing is a menu the question is being asked from behind.

**The wording does not say the game is over**, because it is not. Rejoining
exists (D111): a player who quits to desktop mid-match keeps their seat, the
match goes on without them (D110), and the title screen offers REJOIN GAME when
they come back. The question is "Leave the game and quit to desktop?", which is
the leave prompt's shape and claims nothing further. It does not promise a
rejoin either - that would be false in a single-player match, and varying the
sentence by match type is a branch for no gain.

**Testing it needed care.** Saying yes calls `get_tree().quit()`, which in a
headless run takes the whole suite down, so the yes is asserted as a connection
rather than pressed. The check that the fix works at all is unusual and worth
recording: reinstating the old wiring and running
`test_pause_menu.gd` **ends the run mid-suite with no summary at all**, which
is the strongest available evidence that the press no longer closes the game.
A green run of that file is part of the assertion.

**Where it lives.** `Main._ask_about_quitting`, `_quit_prompt`,
`quit_prompt()`, and `PauseMenu._on_quit_pressed`. Seven tests in
`test_pause_menu.gd`.


### D118 - The year-by-year record travels with the welcome

Reported from play, 2026-11-19: a player who rejoined a match and played it to
the end saw a **year-by-year page that began at their rejoin**. The screenshot
showed one row, Y11, on a match that had run eleven years.

**Why.** `GameState.history` is filled in two different places. The host's
grows inside `YearResolver.advance_year`, which appends the `YearResult` it has
just produced. A client's grows in `ClientSession._on_year_pushed`, one entry
per year broadcast it is **present for**. A snapshot carries the year number
and the prices but has never carried the history, so a client that arrives
mid-match starts with none and accumulates only from its arrival.

**It was worse than reported.** The same thing happens on every host migration:
each surviving client reconnects to the new host, is welcomed into a fresh
`GameState`, and loses the record of the match it has been playing all along.
The new host keeps its own, because `take_over` promotes the copy it already
held. So the only player with a full record after a migration was whoever
happened to take over.

**The fix is the welcome, not the snapshot.** `_rpc_welcome` gained a third
argument carrying every year so far. It is deliberately not part of
`encode_state`: a snapshot goes out on every trade, and the history changes
only when a year resolves and matters only to somebody who was not there. One
welcome of a long match costs a few tens of kilobytes on a reliable channel,
once; the alternative would have sent the whole past every time anybody bought
a share.

**Applied wholesale rather than appended.** A reconnecting client may already
hold the years it was present for. The host's record is the authoritative one
and merging the two would print some years twice.

Nothing new crosses the wire in kind: `encode_year_result` already existed for
the live broadcast and is built-in types only, so D41 is untouched.

**What it rules out.** A client's history being something it assembles for
itself. It is now told to it, like everything else about the match.

---

## Phase 12 - considered and removed

### D119 - Custom stalks were built, hardened, and taken back out
**2026-11-20 · Accepted**

Players writing their own companies as JSON files, choosing which companies a
match uses, and hosting a match on them, was built on 2026-11-19, hardened on
2026-11-20, and removed the same day. The decision is the owner's and it is
not a verdict on the implementation: the suite was green, the receive path had
been attacked deliberately and the two things that gave way were fixed.

**Why it was removed.** The feature widened what one machine accepts from
another, and the owner had not settled on wanting it. A permanent widening of
that surface in exchange for a feature nobody is sure about is a poor trade,
and the cheapest moment to decide that is before anything is built on top.

**What it would cost to bring back**, which is the part worth having written
down:

The port's network rule was that **definitions are not sent**. Both machines
load the same `.tres` content, so only ids travel and each receiver looks the
definition up locally; `apply_state` refuses a snapshot naming a stalk it
cannot resolve, on the grounds that a client running different content from
the host is worth failing loudly over. Custom stalks cannot work under that
rule - a host may be playing companies no other machine has ever seen - so the
definitions had to travel, once, with the welcome. That is the whole of the
design and everything else followed from it:

- Content stopped being a property of an installation and became part of a
  match, because a client that takes the match over after a migration has to
  serve the content it received rather than re-reading its own disk. The board
  survives either way, since the promoted `GameState` already holds its
  definitions - but the **event pool comes from the library**, so a new host
  reading its own files runs a match whose board shows the departed host's
  companies while nothing can ever happen to them again.
- A definition became hostile input, since it arrives from another player. It
  needed the same posture D41 takes for the wire: built-in types only, every
  field listed by hand off a whitelist, object decoding never enabled.
- Player-written content had to be JSON rather than `.tres`, because loading a
  `.tres` instantiates whatever script it names.

**Two faults found by attacking that path**, worth knowing before writing
anything like it again:

- `NAN` defeats a magnitude guard, because every comparison against NAN is
  false. It reached `int(NAN)` - the most negative integer there is - and was
  caught only by a range check that happened to follow. Check `is_nan` first.
- Refusing can be made expensive. A stalk carrying two hundred thousand bad
  events took 1490ms to refuse, building an error string for each; ten such
  stalks would have held a joining client for fifteen seconds. Refuse a list
  by its size before walking it, and cap the error list.

**Where it is.** Commits `042a40a` (the feature) and `15d5ab6` (the attack and
its fixes), reverted together by `bbc58a5`. Reverting that commit restores
both, hardened, in one step. Everything else - the shipped companies and their
descriptions, host migration, rejoining, and the year history traveling with
the welcome (D118) - was untouched, and the tree after the revert is
byte-identical to the commit before the feature.

**What it rules out.** Nothing permanently. If this is picked up again, start
from the rule it has to break - definitions are not sent - rather than from
the file format, which was the easy half.


### D120 - A broadcast does not reach the host, so the host has to be told separately

Reported from play, 2026-11-20. A player drops out mid-match and their rankings
dot goes gray, which is right. They rejoin, and **on the host's screen they stay
gray** - with nothing to say they are back - until something unrelated redraws
the board, in practice another player pressing Ready.

**The state was never wrong; the view was.** `_reclaim_slot` clears `is_away`
and `_broadcast_state` sends the corrected snapshot to every peer. But
`_broadcast_state` skips `HOST_PEER_ID` - the host is not a peer it sends to,
because the host already holds the authoritative state. So on the host's own
machine nothing happened that the board could react to.

The host *was* told, by `player_joined`, which the reclaim path emits. **Only
the lobby screen was listening.** The playing screen connected `player_left`
and not its opposite, so it heard about people going and not about people
coming back. Adding the other half is the whole fix.

The board now says "so-and-so rejoined the game." on the same transient line
that already says "so-and-so left the game.", and refreshes.

**A limitation, stated rather than hidden.** Both messages are host-only,
because both ride a `HostSession` signal and a client's `_host` is null. A
non-host client sees the dot correct itself through the ordinary state
broadcast but gets no sentence. That asymmetry is not new - "left the game" has
always behaved this way - and it is not fixed here, because a client cannot
currently tell a rejoin from any other state change: `player_changed` fires for
a share purchase too. Telling clients would mean a signal that says what
happened, which is a bigger change than the fault warranted.

**What it rules out.** Assuming that broadcasting state informs everybody. It
informs everybody *else*. Anything the host's own screen must notice has to
reach it by a signal, and the two halves of a pair - joined and left, opened
and closed - should be wired together or neither.


### D121 - The event strip is derived from state, not written once by a signal

Reported from play, 2026-11-20, in two shapes that turned out to be one fault:
a player who rejoined a match saw **no special event text at all**, and so did
a **new host after a migration**. Both held whether the rejoin happened in the
same year as the disconnect or years later.

**The strip was only ever written by the year turning.** `_show_event` had one
caller, `_on_year_resolved`, so the text was set at the moment a year resolved
and never again. `refresh()` - which rebuilds every other part of the board
from `GameState` - did not touch it.

So any board built *after* a year had turned started blank and stayed blank
until the next year. That is every board built on a match in progress:
rejoining shows the playing screen fresh, and a migration rebuilds it for the
player taking over. The mood label survived, because `_refresh_year` already
reads `game.latest_result()` - which is precisely the value the strip needed
and was not using.

**The fix is to derive it like everything else.** `refresh()` now fills the
strip from `state.latest_result()`. That is only possible because the history
travels (D118); before that a rejoining client had nothing to derive it from,
which is why these two faults arrived together.

**Guarded on the year, deliberately.** `refresh()` runs on every state
broadcast - every trade anybody makes - and `set_full_text` returns a long
description to its first line (D100). Re-setting it each time would snatch the
text back under a player in the middle of reading it, so the strip is rewritten
only when the year it is showing changes. There is a test for the scroll
position holding, because that regression would be subtle and annoying rather
than obvious.

**What it rules out.** Treating a signal as the only way a piece of the board
gets its value. A signal says *when* something changed; the state says *what it
is*, and a screen that can be rebuilt at any moment - which every screen in
this game now can, after migration and rejoining - has to be able to ask.

### D122 - A finished match is still a match, and which screen is read off the state

Reported from play, 2026-11-20. A match ended, everybody was on the result
screen, and the host left. The host reached the title screen, which is right.
The remaining client did **not** stay on the result screen: it was put into a
**lobby** for the match that had just finished - carrying that game's name, and
offering to start it again.

**One line decided all of it.** `Main._begin_migration` asked

    _migrating_in_match = _screen is GameplayScreen

and a player reading the standings is on a `GameOverScreen`, so the answer was
false and the whole handover went down the re-host-a-lobby branch: a brand new
`HostSession.host` rather than `take_over`, the Steam lobby advertised again,
and `_show_lobby()`.

Two consequences followed from that branch rather than from the flag, and both
were reported as separate complaints. The lobby kept the finished game's name,
because `_name_the_match` leaves a name that is already set. And it kept the
finished game's **seed**: `build_authority` writes the chosen seed back into
the settings, so by the end of a match `settings.rng_seed` is a concrete
number, and re-hosting with those settings reuses it. Pressing Play in that
lobby would have replayed the exact market everybody had just finished.

**A finished match is a match to be carried over.** The flag now includes the
result screen, so `take_over` runs and the match is preserved. That is safe
without further guards: `_advance_if_everybody_is_ready` and the yeehaw rules
are already gated on `state.is_over`, so a finished match that changes hands
cannot resolve another year.

**Which screen is a separate question, and it is now read off the state.**
`_show_the_screen_for` is the one place that answers it, as a three-way:

1. `state.is_over` - the result screen
2. otherwise, the host has said the match is on - the board
3. otherwise - the lobby

`is_over` ranks first because a reconnecting seat-holder is told *both* that
they are in a finished match and, by `_rpc_match_started`, that the match is on
(D116); the result screen is the right answer to that pair.

**Case 2 reads the host's own word for it, and that had to start being
remembered.** Year 0 is a real year, so a lobby and a match that has just begun
are indistinguishable in the state - which is exactly why D116 made the host
say so outright. `ClientSession` re-emitted that and forgot it, because the
only listener was the lobby screen, which acts the instant it hears. A
migration has to answer the same question long afterwards, so `_match_is_on` is
recorded now, set by `_rpc_match_started` and cleared by every welcome.

**Case 3 is unreachable in play today, and is written anyway.** Nothing can
currently produce a client holding a *lobby* while another client holds a
*finished match* - it needs somebody to join a new lobby after a match has
ended, which is what a rematch would be. A two-way answer is correct only
because that case cannot happen; the moment it can, it sends somebody to a
board for a game that has not started. Writing the rule out in full costs three
lines and a test, and means whatever reaches it finds the rule already right.
`test_main_migration.gd` drives all three branches directly, the third by
setting the state rather than by playing, and says so.

**This also absorbed a second fault.** A migration while a player was looking
at the *final board* - which is a `GameplayScreen`, so the old flag was right -
rebuilt that screen without `_viewing_final_board`, giving a disabled "Game
Over" button and no route back to the standings. Under the three-way such a
player goes to the result screen instead, because their state is over. Nothing
is lost: View board is still there.

**And it amends D111.** `why_not_rejoin` refused any arrival into a finished
match with "That game has finished." - including somebody whose own seat was
still on the roster. That was decided when the only way to reach it was REJOIN
GAME from the title screen, and the objection was real: being welcomed onto a
final board read as a turn you could take. But the answer to that is the result
screen, which now exists on every route in, and seeing how the match you were
in ended is worth coming back for. A seat-holder is let in and lands on the
standings. Strangers still get a sentence, and the right one of the two.

The migration above forces it as well as improving it: a handover during the
results leaves *every* remaining player holding a finished match, and whoever
Steam does not pick has to reconnect into one. With three players, refusing
them dropped somebody to the title screen for no reason but having read the
standings on the wrong machine. Two accounts cannot see it - the only client
left becomes the host - which is why it was found by reading rather than in
play.

**Play again is hidden in a networked match.** `_on_play_again` duplicates the
finished settings, clears the seed and calls `start_match`, which is the *solo*
path: `LocalSession.create`. In a networked game that walked out on everybody
still reading the result, and on the host it discarded the session - closing
the peer and leaving the Steam lobby - which is what made the client see the
host leave and start the migration above. So the second reported fault had the
same cause as the first.

It is hidden rather than disabled, and rather than rewired, because **the
original has no rematch at all**: its result panel has `Quit Game` and a close
box (original-game-audit.md 12). A result screen offering Main menu and View
board is what the port is meant to be, and a button that drops a networked
player into a single-player game is worse than no button. A multiplayer rematch
is a feature in its own right; when it is built, this is the button it takes
over.

**What it rules out.** Deciding anything about a match from the class of the
screen the player happens to be looking at. The screen is a consequence of the
state, and this is the second time that got the wrong way round - the first was
D121, where a piece of the board was written by a signal instead of derived.

### D123 - A screen swap takes any open question with it

Found by the session that built REJOIN GAME and deliberately left, because
nothing could reach it then. Fixed here because D122 made it reachable.

`Main._swap` closed the pause menu and nothing else. Both confirmation prompts
- "leave the game?" and "quit to desktop?" - are children of `Main` rather than
of the screen that asked, so one left open across a swap stayed on screen,
sitting over the next screen with its **yes still wired to the old one**.

Unreachable before, for a reason worth writing down: a screen changed only when
the player pressed something, and a prompt takes the keyboard while it is up.
Host migration broke that assumption - the host can walk out while somebody is
deciding whether to leave - and D122 adds another swap to that same path, to
the result screen.

Both prompts are hidden on every swap. `hide_panel` rather than a signal,
because the question is not being answered, it is being withdrawn: nothing
should act on a prompt the player never finished.

**What it rules out.** Assuming the player caused the screen change. Anything
`Main` owns on behalf of a screen has to be put away when that screen goes,
whoever ended it.

### D124 - A rematch is the host reopening the lobby, and nobody is waited on

Asked for on 2026-11-20, after the result screen's *Play again* turned out to do
nothing useful in a networked match (D122). The want is ordinary: a group of
friends who have just finished want another game without going back to the
title screen and finding each other again.

**The host offers; the others opt in; whoever does not is simply not in the
next match.** That shape was the owner's, and it is what makes the feature
safe. Two earlier designs were costed and rejected, and both failed on the same
thing - shared state about who wants a rematch:

- *Everybody must agree, then it starts.* The agreement is state, and it has to
  survive a player dropping and a host migrating. Worse, the natural gate -
  every player who is not away - starts the rematch the instant the last
  undecided player's connection drops, enrolling them in a match they never
  agreed to and throwing away the result they were reading. Avoiding that meant
  dropping away players from the rematch roster, which contradicts D110's
  "being away never costs you anything".
- *Any player can return to the lobby.* A client cannot: the host holds one
  authoritative state, and until the host resets it that state is the finished
  match, which is what every result screen is reading. A lobby does not exist
  until the host makes one, so a client's press can only ever be a request.

**Nobody can hold a rematch up, and there is no timer.** The new lobby's roster
is built from arrivals, not inherited from the finished match, so a player who
walks away from the keyboard is not in it - `why_not_start` has nothing to wait
on. That is D48 doing the work: *creating players on arrival removes the
possibility rather than guarding against it; there is no such thing as an
unclaimed slot*. It is also why no timeout was needed, and why there is no way
to kick somebody from the result screen. `kick_player` still covers the person
who joins the rematch lobby and then wanders off, which is the case D49 is for.

**It returns to the lobby rather than restarting the match in place.** Same
number of presses - the host's second press is Play in the lobby instead of
Start on the result screen - and it reuses paths that have been played:
`_seat_new_player` already records the Steam ID, `LobbyScreen` already relays
`match_started`, `_on_play_requested` already unlists the lobby, and
`_show_gameplay` already writes the rejoin record. Restarting in place would
have reimplemented all four. The lobby also shows who is coming, so the result
screen needs no roster of its own.

It is the shape the research pointed at: the lobby is the long-lived object and
a match is a thing that happens inside it. Steamworks has no rematch concept at
all - no such call, no documented flow - and a Steam lobby is destroyed only
when its last member leaves, so a rematch was always going to be the game's own
business conducted over its existing RPCs.

**Four RPCs, all carrying nothing.** `_rpc_ask_for_rematch` and
`_rpc_want_rematch` from a client, `_rpc_rematch_offered` and
`_rpc_rematch_joined` from the host. No arguments anywhere, so the sender's peer
id is the only statement of who is acting (D45).

`_rpc_want_rematch` is deliberately **not** a second `_rpc_introduce`. Reusing
that would have got the seating and the Steam ID for free, but it carries a
name, and `_on_introduced`'s duplicate guard - which exists because the lobby is
not a place to change your name - no longer applies once the reset has cleared
the peer map. A packet that says nothing cannot be used to say something else.
The host already knows who each peer is, from `_rematch_identities`.

`_rpc_rematch_joined` exists rather than inferring from `joined`, for the same
reason D116 added `_rpc_match_started`: a welcome cannot say which situation it
is. Clients are welcomed on a first join, on a rejoin and on every migration
reconnect, so inferring would mean `Main` guessing from which screen is up and
whether a migration is in flight - the exact shape of the fault D108 was.

**Asking decides nothing.** A client can tell the host it would like another
game; the host's result screen names whoever asked, and no gate anywhere reads
it. It exists because without it a client's result screen has no rematch
control at all until the host offers, which reads as a missing feature rather
than as waiting. If it ever gates anything it has become the first rejected
design again.

**The peer maps are rebuilt, not amended.** `HostSession.local_player_id()` *is*
`_player_by_peer[HOST_PEER_ID]`, and every request resolves through
`_require_player`, so a map left pointing at the finished match's slots does not
fail loudly - it makes every button answer nothing. `test_rematch.gd` drives a
whole year and a buy after a rematch for exactly this reason.

**Identities are captured before the reset, and only two fields are read.** A
seat built without its Steam ID cannot be reclaimed, so a rematch that lost them
would silently take reconnecting, REJOIN GAME and the seat-matching half of host
migration with it - all at once, and only inside a rematch. There is a named
test.

**A new seed every time**, for the reason D38 gives: `build_authority` writes the
chosen seed back into the settings, so a finished match's settings carry a
concrete number and reusing them would deal the same years out again. A typed
seed is not distinguishable from a generated one in `GameSettings`, so honoring
one is not an option the data supports.

**The result screen reacts to `match_started` by putting its own controls away,
never by changing screen.** `start_match` broadcasts to every peer rather than
to the seated ones, so a player who declined the rematch is told it went ahead.
That is wanted - their way in has to stop looking open, or it fails when pressed
- but swapping them onto a board would put them in a match they chose not to
join. Scoping the broadcast instead would have left them with a live button and
no way to know.

**The achievement reporter is kept, and its memory of the last match is not.**
It is created once per session (`Main._watch_for_achievements`) and a rematch
reuses the session, which is right: a rematch is a real match and its wins,
losses and net worth should count. But `_held_before` would still hold the
finished match's final position when the new match's first year resolved, and
`AchievementRules.for_year` reads it to decide whether a stalk that split or
went bankrupt was one you owned. `forget_holdings` closes that one-year window.

**An offer is said in words, not shown as a changed button.** Reported from
play the same day, once the rest of it worked: a client learned that the host
had gone back to the lobby only because its own button changed label, and a
player reading the final standings is not watching the buttons. The result
screen has one line for this, used by both sides — naming whoever asked, on the
host, and saying the host has restarted the lobby, on a client.

No sound goes with it. The only cues this game owns are the bull, bear,
bankruptcy and yeehaw ones, each of which already means something specific, and
inventing a new one is not a decision this change gets to make.

**The final board carries the same line**, on the row that already says the game
is over. A player who pressed View board to look the market over is still in the
finished match and would otherwise be the one person never told. The sentence
itself lives in `RematchNotice` rather than in either screen, because two copies
of it would mean two places to keep in step - and the board falling quietly
behind the result screen is exactly what D120 and D121 both were.

**What it rules out.** Any shared, synchronized record of who wants a rematch.
The moment such a thing exists it has to survive a disconnect and a migration,
and it has to decide what an away player's silence means - which is the question
that sank both rejected designs. Here the asks are host-local and advisory, the
offer is a single broadcast, and the only durable state a rematch creates is an
ordinary open lobby.

### D125 - A panel's size is decided up front, not by what is in it

Reported from play on 2026-11-20. The result card grew and shrank as you
switched between FINAL STANDINGS and YEAR BY YEAR, and the lobby card jumped
downwards when somebody joined. Neither showed a wrong number; both simply
would not hold still.

**Measured rather than eyeballed.** `tools/measure_panels.gd` lays both screens
out headless at 1280x720 and prints the card heights, which is how the real
causes were found - guessing from a screenshot would have produced a plausible
fix for the wrong thing. The result card was 285 tall on one tab and 279 on the
other. The lobby card was the same height for one player as for ten, because
the list already scrolls; what moved it was the **status line**, which wraps to
a second line as soon as it has a name in it.

**The result card now holds both tabs in one fixed-height wrapper.** They were
siblings, each with its own minimum height, so whichever was visible decided the
card. A `Pages` container with the height written once makes them two views of
one space, and each scrolls inside it. The height is 120 - what the standings
tab already used - so the card looks exactly as it did, it just stops moving.

**The lobby panel is sized to the title screen**, which was the second half of
the report: the lobby is the screen you arrive at from the title screen and the
two sat at noticeably different sizes. The marks are the top of the heading text
and the bottom of the panel against the bottom of QUIT TO DESKTOP. The title
screen runs 213 to 507 at 1280x720, so the lobby card is 296 tall, which lands
its heading at 214 and its bottom at 508.

One pixel out on each, and it cannot be better: the card is centered vertically,
the panel draws two pixels of padding above its heading, and that puts the two
marks a pixel either side of center. One pixel is a sixth of a character here.

**That leaves a window on the roster rather than room for everybody.** How many
players fit is not a fixed number - a row grows once its Steam avatar arrives -
so the guarantee is the window, and the scrollbar shows the rest. A panel that
holds all ten at any row height would have to be taller than anything else the
game draws, which is the trade the owner chose against.

**A wrapping label is a panel that changes size.** `autowrap_mode` with
`max_lines_visible` gives a label the height of however many lines it needs
right now, so a sentence growing from one line to two pushes everything below it
down. The playing screen already knew this and reserved the space for two of its
labels by measuring the theme font - and the measuring was written out twice in
that one file. It is `ReservedLines` now, used three times: both of those and
the lobby's status.

The height has to be measured rather than written into the scene, because it
depends on the theme's font and size and would be silently wrong the moment
either changed.

**Checked, not trusted.** `tests/unit/test_panel_sizes.gd` asserts both cards
are the same height across a tab switch, across one player and ten, and across a
one-line and a two-line status, and that both still fit in a 720-tall window. A
layout that sizes to its contents is Godot's default, so this is exactly the
kind of rule that drifts back the moment somebody adds a row - which is what
`test_conventions.gd` exists for and the same argument applies here. See D60.

**What it rules out.** Letting a container decide a panel's size from what
happens to be inside it, anywhere the player can change what is inside it.

### D126 - The title screen says things at the foot of the window

Reported from play on 2026-11-20, immediately after D125 and from the same
complaint: pressing HOST ONLINE made the title screen jump. The panel rose and
QUIT TO DESKTOP sank, and the lobby arrived too quickly to read whatever had
appeared.

**The message was not Steam's.** It is ours: `Main` calls
`MainMenu.show_status("Creating a lobby...")` while the lobby is being made
(`src/ui/screens/main/main.gd`). Hosting online is the one path that is
guaranteed to say something, which is why that is the press that showed it.

**The cause is the same one as D125, one level up.** The message label was the
last row of `Centre/Shell`, between the panel and the quit button. `Shell` is
what `CenterContainer` centers, so a row appearing made the column taller and
the centering pushed everything outwards from the middle - the title and the
panel up, the quit button down. Clearing the message moved it all back. Nothing
was the wrong size; the column was simply a different size with a message in it.

**So the message is no longer part of the column.** It is a sibling of `Centre`
inside the root `MarginContainer`, shrunk to the bottom with
`size_flags_vertical = SIZE_SHRINK_END`. A `MarginContainer` gives each child
the same rectangle rather than a share of it, so the label overlays the bottom
of that rectangle and takes nothing from the column. However long the text is,
the column cannot move.

This is the owner's second suggestion, taken over the first. Fixing the label's
height would have stopped it *growing*, but not stopped it *existing*: a
reserved row inside the column still moves everything the first time, because
the column is taller than it was before the row was added. The only version
where nothing moves is one where the message is not in the column.

**The first version of this landed on top of the quit button**, and why is
worth more than the fix. It was measured at 1280x720, because that is what
`project.godot` says the window is - but **the interface is not laid out at the
window size**. The whole game is drawn into a 640x360 `SubViewport` and that
picture is enlarged by a whole number to fill whatever window the player has
(`src/ui/stage.gd`, D40 and D96). A screen is 640x360 and nothing else. So the
first attempt put the message at the foot of a screen with twice the room the
game really has, the tests agreed with it, and in play it sat across QUIT TO
DESKTOP. Reported from play the same day, with a screenshot.

The real numbers: the centered column runs 33 to 327 of 360, so the gap below
the quit button is **33 pixels**. That is the whole budget.

**So the message is not held to two lines by `ReservedLines`** (D125), which is
what the first version did. A reserved second line spends most of those 33
pixels on nothing. Left to find its own height and pinned to the bottom, a one-line
message - which is all but the longest of them at this width, around 105
characters - sits 15 pixels below the button at 342, and a two-line one grows
upwards into the gap and exactly fills it: 27 pixels of text plus the screen's
6-pixel bottom margin is the 33 there are, so a long message ends up adjacent
to the button rather than clear of it. That is the most the space allows without
either clipping the text or shrinking the column, and losing the end of a long
error message is worse than a tight fit on a rare one.

**Everything in `test_panel_sizes.gd` is laid out at 640x360 now**, which also
corrects the numbers D125 quoted: the lobby card is 296 tall from 32 to 328,
and the title screen's column runs 33 to 327. The alignment D125 describes was
right - both cards are centered in the same rectangle, so matching them holds
whatever that rectangle is - but it was measured in a space the game never
uses, and a test that measures in the wrong space will agree with a layout the
player cannot live with.

**`tools/measure_panels.gd` cannot measure this screen, and said so in
numbers.** It printed the title text at y=6 and the quit button at y=300 - a
span of 294, which is the right answer from the wrong place, so it looked
plausible. Two reasons, both worth knowing before trusting a `--script` run:
autoload names are resolved when a script is *compiled* and a `--script` run
has registered none, so the settings panel's `Audio` reference fails to compile
and takes the whole menu scene with it; and a screen added to the root keeps
its own minimum size rather than the window's, so positions come out measured
from the wrong origin. Standing an `Audio` node up by hand does not help - the
failure is at compile time, before any node exists.

So the title screen is measured from a GUT test, which starts the project
properly, and the tool now says in its header that it cannot do it. The tool
also sizes its screens, to 640x360, and with that its lobby numbers agree with
the test's: heading 34, card 32 to 328.

**Checked, not trusted.** `tests/unit/test_panel_sizes.gd` asserts that showing
a status, showing a message long enough to wrap, and clearing one again all
leave the heading and the quit button exactly where they were, that changing
tab does not move them either, and that neither a short message nor a wrapping
one lands on the column or runs off the bottom of the screen.

**`SupporterNote` is the tight case, and it is still a row in the column.**
The thank-you line for owning the supporter DLC makes a supporter's column 307
tall instead of 294, so it ends at 333 and the gap below it is 20 pixels rather
than 33. It is set once, from Steam ownership, before the screen is ever drawn,
so it never moves under a player - but it is why the screenshot that reported
this showed an overlap rather than the near-miss a non-supporter would have
seen, and it means **a message long enough to wrap overlaps the quit button by
six pixels on a supporter's screen**. One line always clears it, on both
screens, and that is asserted.

Nothing here fixes that, because every fix is a decision about how the screen
looks rather than about geometry: give everybody a blank line so the two agree
and the lobby in D125 needs re-matching; move the thank-you out of the column
and it is no longer part of the title block; clip the message to one line and
the end of a long error is lost, which is the one time it is worth reading.
The exposure is a single message - `Content problem: ...`, with an authoring
error in it - so it is recorded rather than traded away blind.

**What this does not fix either.** The message is still only up for as long as
the title screen is - hosting succeeds and the lobby replaces it, so "Creating
a lobby..." is still too brief to read. That is a different complaint about a
different thing (how long a transient message lives) and it is not what this
decision is about.

**What it rules out.** Putting anything in the centered column that appears and
disappears while the player is looking at it.

## StalkleHeads

### D127 - The base game is guarded by a hash of one recorded match
**2026-11-21 · Accepted**

Build phase S0 of [stalkleheads-design.md](stalkleheads-design.md) (§11), property
P5. `tests/unit/test_golden_history.gd` plays a seeded 99-year base-game match,
writes down everything the year pipeline decided as one block of text, and
compares the text's sha256 with a hash written into the test. It was recorded
before any StalkleHeads code existed, because S3 moves the back half of
`YearResolver` into a shared `YearSettlement`, and a guard written after that move
could only prove the base game matches itself as it then is.

**What goes into the record, and why each part is there.**

- **Every year, every stalk:** price before and after, base delta, event delta,
  split, bankruptcy. This is the front half of the year, which S3 does not move,
  but which StalkleHeads must not disturb either.
- **The mood and the event** (id, target and price change). These are the two
  draws the rest of the year reads, so a change in the order of random draws
  shows here first.
- **Per player, every year:** dividend, the loan assessment (balance before and
  after, paid, misses, penalty, interest, the new minimum, default), cash, net
  worth as stored on the player and as reported in the `YearResult`, bankruptcy,
  the whole loan state and the holdings. Loans, net worth, standings and the
  game end are exactly what S3 moves, so they are recorded in full rather than
  summarized.
- **Standings and the end:** the ranking order, whether the match is over, whether
  this was the final year, and the winners.
- **The scripted players' own actions**, and whether each was allowed. Legality
  is a rule too (`TradeRules`, `LoanRules`), and recording it means a change in
  what is allowed cannot hide behind the script quietly skipping an action.

**The players are scripted to reach the back half.** Prices alone would guard the
part S3 does not touch. So there are three players: one who rotates through the
board every fourth year, one who borrows the maximum in year 2 and never pays
(10% penalty, 15% penalty, then seizure in year 5), and one who borrows, misses
year 6 once, and overpays in year 10 so the clamp in `apply_payment` runs. Every
action goes through the sim-layer validation first. The test also asserts that the
match really contained a split, a bankruptcy, penalties, exactly one default and a
paid-off loan, so an edit to the script that stopped reaching one of them fails
loudly rather than leaving the hash guarding less.

**What is deliberately left out.**

- **Display text.** The mood is written as the fixed word `BULL` or `BEAR`, not
  `MarketMood.label()`; event flavor text and stalk names are not recorded.
  Rewording what a player reads is not a rule change and must not break this.
- **Floats.** None are written. The loan math uses floats internally but every
  value that leaves it is an `int`, and only those are recorded.
- **Dictionary order.** Stalks, players and holdings are all written in sorted-id
  order, never in the order a `Dictionary` happens to iterate.

**Shipped content is part of the record.** The match runs on `ContentLibrary.load_from()`
and its real event pool, the way `LocalSession.build_authority` builds a match,
rather than on the synthetic events in `StalksFixture`. The guard is about the base
game as players get it, and a stalk's ranges or an event's price change are rules
of that game. The cost is that a deliberate content edit also breaks the hash; that
is intended, and is handled the same way as any other deliberate change.

**When it breaks.** The header of the test says what to do: find what moved first
(the failure message names a file, `user://golden_history_record.txt`, holding the
full record, which can be diffed against the same file from the last passing
commit); fix the code if the change was not meant; and only if it was meant,
update `GOLDEN_HASH` and add an entry here saying which rule changed and why.

**Proved to bite** when it was written: the hash changed when split rounding was
switched from up to down, and again when one player's net worth was nudged by 1 in
year 50 alone. Both perturbations were reverted.

**Rules out:** treating a failure of this test as a number to refresh. A new hash
with no entry here is the drift CLAUDE.md warns about.

### D128 - StalkleHeads content sits beside the base game's, and the validator guards it
**2026-11-21 · Accepted**

Build phase S1 of [stalkleheads-design.md](stalkleheads-design.md). Company
fundamentals are a new resource, `CompanyProfile` (`src/data/company_profile.gd`,
one `.tres` per company in `src/data/companies/`), and industries are another,
`IndustryDefinition` (`src/data/industries/`). Neither touches `StalkDefinition`.

**Why beside, not inside.** §3.2 leaves the choice to the code and §10 recommends
it: adding fields to `StalkDefinition` would edit the ten shipped `.tres` files,
which are part of the record `test_golden_history.gd` (D127) guards. Separate files
mean the base game cannot read StalkleHeads content even by accident, and
`ContentLibrary.load_from()` still loads exactly what it did.

**`CompanyProfile.industry`, not `StalkDefinition.industry`.** The stalk field was
reserved for this mode, but using it would mean editing base-game content to fill
it in, and eight of the eighteen companies have no `StalkDefinition` at all. So the
reserved field stays unused, and S3 or S8 may remove it. A profile for a company the
base game ships has the stalk's `id`, `display_name` and `ticker`; a test checks
they agree, so the duplication cannot drift silently. How the eight new companies
get board rows is S3's to decide.

**The validator.** `ContentLibrary.load_fundamentals()` loads both directories and
re-runs `validate()`, which now also refuses: an industry id that does not resolve
(the typo §3.2.1 is about), an industry with fewer than two members, a missing or
duplicated ticker, duplicate ids, and out-of-range fundamentals. An industry with
two members is **reported** in a new `warnings` list and allowed, because §3.2.3
makes three the target and two the floor. The checks run only when there is
StalkleHeads content loaded, so base-game validation is unchanged.

**Tickers for the five new named companies** (Landlords United, Video Chrome,
Meowly, Chichen Pizza, Farms+) are not in the design. The validator needs one, and
choosing a real symbol is the owner's to do. So they use the same obviously
temporary pattern §3.2.3 gives the placeholders, continuing the letters within each
industry: `FINA`, `TECB`, `TECC`, `FODB`, `FODC`. They are to be replaced, exactly as
`TRNA` and the rest are.

**Industry ids** are the short ones the §3.2.4 table uses: `energy`, `transport`,
`financial`, `consumer`, `tech`, `food`. The display names are the owner's (§14).

**Rules out:** filling in `StalkDefinition.industry` for this mode; an industry
check that pushes an error at runtime instead of refusing the content at load.

### D129 - A company's year 0: STEADY, a 12% margin, 1,000 shares
**2026-11-21 · Accepted**

The design gives each company's opening EPS but not the rest of its year-0 state.
Taken from the balance probe (Appendix A), which every measured figure in the design
came from, and recorded so S2 can reproduce it:

- **Regime STEADY, in its first year** (`years_in_regime` 0). STEADY's premium is 0,
  so with no sentiment and no industry standing the multiple is exactly the base
  12.5 and the opening price is `EPS x 12.5`, as §3.2.4 says it is.
- **Margin 12.0%** for every company, STEADY's target, so the margin does not drift
  in a company's first steady year. Authored per company in the `.tres` as
  `starting_margin_percent`, so a company can be given its own later.
- **1,000 shares outstanding**, also authored per company. Revenue at year 0 is
  derived: `profit x 100 / margin`, where `profit = EPS x shares`.
- **No event carry and no flow.**

The opening price is computed from the authored EPS directly, not from
`profit / shares`, so that a float round trip cannot cost a company a dollar of its
opening price; `test_company_content.gd` checks all eighteen against the table.

**Rules out:** a separately authored starting price.

### D130 - Revenue, profit and margin are floats inside the sim
**2026-11-21 · Accepted**

The design contradicts itself here. §3.7's table lists revenue, expenses and profit as
`int`. The same section's rule, in bold, is that a float becomes money in **exactly
two places** per company per year, the price and the dividend. An `int` revenue
compounding by a float growth rate needs a third truncation every year, and so does
an `int` profit. §3.3 also says the margin moves a third of the way "truncating",
which is left over from the first draft's fixed-point scheme (§3.7 says that scheme
was dropped).

**Decided:** the two-truncation rule wins. `CompanyState.revenue`, `profit` and
`margin_percent` are `float`, and the margin step is not truncated. That is also
what the probe does, so S2 can reproduce its numbers. Revenue and profit are
accounting figures that are never paid to anybody; when S7 shows them as `$86,142`,
that is a display rounding in the shared formatter, not a rule.

**Rules out:** adding a truncation anywhere in the price path beyond
`PriceIdentity.price_of` and `DividendRules.dividend_per_share`.

### D131 - How the regime roll counts years and draws
**2026-11-21 · Accepted**

§3.3 states the matrix and its modifiers but not three details, taken here from the
probe:

- **The roll is `randi_range(1, 100)`**, one call, every time. The adjusted roll is
  `roll - (quality - 50) / 5 + ageing`, in float, then walked along the row's
  cumulative weights. It is clamped to 1-100 first; with rows that sum to 100 the
  clamp changes no outcome.
- **`years_in_regime` counts the years beyond the year a regime was entered.** A
  company in its first year of GROWTH has 0 and is not aged; in its second it has
  1 and the roll gets +10. So the stay chance in GROWTH runs 58, 48, 38, 28 - the
  fourth straight year is below even odds, which is §3.3's "four straight growth
  years and the odds have turned over". Recovery counts the same way at 12 points.
  (Since D151 GROWTH's row starts at 42, so the run is 42, 32, 22, 12; the counting
  is unchanged.)
- **The roll uses the regime the company is leaving**, and the growth band uses the
  regime it lands in.

`RegimeRules.regime_for_roll` is a plain function of the roll so the odds can be
enumerated exactly (`RegimeRules.odds`), which is what the tests assert and what
the Company tab can later publish.

**Draws are fixed per call**: a regime roll is one call, earnings season is two (the
regime, then the growth roll), an industry is one. So the stream never depends on
what happened. One `randi_range` call is not always one step of the generator's
state (Godot's bounded draw can reject and redraw), which is why the tests compare
against a twin RNG making the same calls rather than counting steps.

### D132 - Event carry and flow, where the probe and the design disagree
**2026-11-21 · Accepted**

**Event carry follows the design, not the probe.** §3.5 writes
`event_carry = previous * 0.50 + this_year_event_delta`: last year's halves and this
year's lands in full. The probe adds the event first and then halves the sum, so a
new event counts at half strength in its own year. The design is the specification,
and it is the reading the §3.5 ledger example assumes ("last year's event, faded:
half of year 6's -12"). **S2 should expect its numbers to differ from the probe's
because of this**, and should not change the code to match the probe.

**The flow clamp uses the magnitude of fair value.** §3.5 writes
`clamp(flow, -0.05 * fair_value, +0.05 * fair_value)`, which inverts if fair value
goes negative (it can, down to -40). `PriceIdentity.flow_limit` uses
`abs(fair_value) * 0.05`, as the probe does.

**Flow's input** is `net_shares_traded / shares_outstanding * 100 * 0.55`, with the
current shares outstanding. S1 takes the net figure as a plain `int`; S4's desk is
what will supply it, summed with the players' own, which count identically (§3.10).

### D133 - The ledger in whole dollars, with two lines the design's example lacks
**2026-11-21 · Accepted**

`PriceLedger.between(before, after)` explains a price move in integer lines that sum
**exactly** to the move, which is P1.

**How float terms become whole dollars.** Each line is the change in
`int(running total)` as the float terms are added one at a time, starting from last
year's posted price and ending at this year's. That telescopes, so the lines sum to
the delta by construction, with no rounding step of its own and no remainder parked
on one line. The `int()` calls are a readout, not money; they do not add to D130's
two truncations. A split between the two years is already in last year's posted
price, so it needs no line.

**The fair-value change is split** as `(eps1 - eps0) * m0` for earnings, then
`eps1 x` the change in each of the multiple's three moving terms: sentiment,
industry standing, regime premium. That is exact algebra while no clamp is hit.

**Two lines the §3.5 example does not show:**

- **Regime premium.** The example lists earnings, sentiment, standing, the two event
  lines and flow, but the multiple also moves when the regime changes, so it needs a
  line or the example would not balance. S7 may print it merged into "earnings".
- **Valuation limits.** What the 4-30 multiple clamp or the -40/1,200 fair-value
  clamp took off. It is zero unless a clamp was hit in either year, so float noise
  cannot print a stray dollar on it.

**Rules out:** a ledger that balances by adjusting whichever line is largest.

### D134 - After a split the price may sit one dollar above the identity
**2026-11-21 · Accepted**

§3.6 says a split halves the price **rounding up** (D22's rule, kept) and that the
identity still holds. Both cannot be exactly true for an odd price: 333 halves to
167, while `int(fair_value/2 + event_carry/2 + flow/2)` is 166. The design's worked
example uses 320, which is even.

**Decided:** keep rounding up, as §3.6 says explicitly. The posted price may then sit
at most one dollar above the identity until the next `reprice`, which sets it from the
identity again. The split is value-neutral to within that dollar per share (a holder's
shares double too, which S3 does), and the next year's ledger absorbs the dollar in
its first line. Tested in `test_company_fundamentals.gd`.

### D135 - The dividend scales are the published ones, and policy 35 matches the old table to a hundredth
**2026-11-21 · Accepted**

§3.10a says a company with the neutral policy of 35 "pays exactly what the previous
draft's single table paid in every regime". It does not: the previous table was
GROWTH 0.10, STEADY 0.35, SLOWING 0.30, DECLINE 0.20, DISTRESS 0, while 35% times
the published scales (0.30, 1.00, 0.85, 0.55, 0.00) is 0.105, 0.35, 0.2975,
0.1925, 0. So it reproduces STEADY and DISTRESS exactly and the other three to
within a hundredth, which can differ by a dollar per share after the truncation.

**Decided:** keep the published scales. They are the table §3.10a specifies and
the ones the v3 probe measured §2.6 with; changing them to make the sentence true
would change the measured balance. The test asserts what is true: the ratio is the
policy times the published scale, STEADY pays the policy exactly, and each regime is
within 0.01 of the old table.

**Also decided here, from the probe:** the long-match damping multiplies the
regime's **own** growth roll, of either sign, before the retention factor; neither
applies to the industry's share. So `growth = roll x damping (x retention if
positive) + industry_performance x beta / 100`.

**The design decisions S1 builds.** The entries below record them.

[stalkleheads-design.md §15](stalkleheads-design.md) lists the decisions the owner
accepted on 2026-11-21 and says each goes in here in the phase that builds it. These
are the ones phase S1 built. Each is short because the full reasoning, with the
measurements, is in the section named; that section is the source if the two ever
disagree.

### D136 - The price is an identity, not a convergence (§15 A, A2)
**2026-11-21 · Accepted**

`price = int(fair_value + event_carry + flow)`, and nothing else: no term pulling
the price toward fair value and no hidden noise. A player who can compute fair
value would otherwise have a mechanical arbitrage - buy below it, wait for the pull
(§2.2). The general form (A2): **any bounded, mean-reverting quantity in the price is
an arbitrage**; three were found (convergence, mean-zero noise, the valuation
premium). Check any future price term against this. Code: `PriceIdentity`,
`CompanyState.reprice`.

### D137 - Earnings are the input; P/E is a readout and is never stored (§15 B)
**2026-11-21 · Accepted**

A company's earnings per share is what the model moves; the multiple is computed
from published inputs; P/E and earnings yield are derived wherever they are shown
and exist nowhere in state (§2.5, §3.7). `CompanyState.earnings_per_share()` is
itself derived from profit and shares, so a split cannot leave it stale.

### D138 - Money is `int`, ratios are `float`, with two truncations (§15 B2)
**2026-11-21 · Accepted**

The first draft's fixed-point scheme is dropped. A float becomes money in exactly two
places: `PriceIdentity.price_of` and `DividendRules.dividend_per_share`, both
`int()` toward zero. This is the pattern `LoanRules` already uses (§3.7). The price
path uses only `+ - * /` and clamps, never a transcendental function, because only
those are guaranteed identical across machines. D130 is where this rule met a
contradiction in the design and won.

### D139 - Five earnings regimes with a published transition matrix (§15 D, D2)
**2026-11-21 · Accepted**

GROWTH, STEADY, SLOWING, DECLINE and DISTRESS, an enum (`EarningsRegime`) because
code branches on each. The matrix, the growth bands and margin targets, the quality
bias, aging on GROWTH and SLOWING, recovery from DISTRESS and the long-match damping
ladder are in `RegimeRules`, all copied from §3.3. The model is Animal Crossing's
turnip market: named patterns and a published table of which follows which
(Appendix B). **D2:** the regime premiums are 40% of the first draft's spread
(+0.6 / 0 / +0.24 / -0.6 / -1.4); at the wider spread a low-P/E rule took 63.7% of
25-year matches, at this one 27.0% (§2.2). D131 records the roll's details.
**Amended by D151:** GROWTH's row and GROWTH's premium changed; the other four rows
and premiums are as written here.

### D140 - A split needs no new rule, and splits above 300 (§15 E, E2)
**2026-11-21 · Accepted**

Doubling shares outstanding halves earnings per share and so halves fair value;
halving event carry and flow with it keeps the identity. The split is value-neutral
by construction (§3.6). **E2:** StalkleHeads sets its own scale - the threshold is
300, not the base game's 150, because at 150 a market whose earnings mostly grow
split 5.7 times a ten-year match; at 300, 1.8. Rounding stays **up** (D22), which
D134 reconciles with the identity. Companies start at different prices (30 to 150)
rather than all at 100. Code: `CompanyState.split_if_above`.

### D141 - An industry needs three members, two is the floor, and it is content (§15 P, P2)
**2026-11-21 · Accepted**

An industry of one is the company in it wearing a hat; three survives one bankruptcy
without falling below two mid-match (§3.2.3). Six industries of three, decided by
the owner. **P2:** `industry` is a `StringName` resolved against `IndustryDefinition`
resources, not an enum, because the code treats every industry identically and only
its data differs - so adding one is adding a file (§3.2.1). The content validator
catches the typo that choice risks (D128).

### D142 - Order flow is in the price, clamped at 5% of fair value, persistent (§15 Q)
**2026-11-21 · Accepted**

`flow = previous * 0.70 + net_shares / shares * 100 * 0.55`, clamped to +/-5% of fair
value. Persistent rather than reverting, so a price below fair value is not a
reliable dip to buy (it may be a crowd still leaving). The clamp is a constant a test
asserts: at 18% the leading strategy wins 61.3% of matches, at 5% 23.2% (§2.4,
§3.10). The cost in long matches is unsolved and is S9's (§13.2). S1 takes the net
shares as an input; S4's desk supplies them.

### D143 - Dividends are a payout ratio of earnings, by company policy (§15 R, R2)
**2026-11-21 · Accepted**

`dividend = int(eps x policy / 100 x regime scale)`, with each company's
`payout_policy_percent` authored on its profile and the scales GROWTH 0.30, STEADY
1.00, SLOWING 0.85, DECLINE 0.55, DISTRESS 0 (§3.10a). Decided by the owner. **R2:**
paying out costs growth - `retention = 1 + (35 - policy) / 100` multiplies positive
revenue growth only - or the highest payer would simply be the best stock, since a
dividend paid does not lower the price in this model. D135 records the one
inconsistency in the section.

**Phase S2, the balance tool.** The entries below are the choices it made.

### D144 - The balance tool plays the real sim through a stand-in year kept in `tools/`
**2026-11-21 · Accepted**

`tools/balance_report.gd` (phase S2, [stalkleheads-design.md](stalkleheads-design.md)
§11) has to play whole StalkleHeads matches, but the year pipeline is S3's and does
not exist. So `tools/balance/stand_in_year.gd` strings the S1 classes together in §4's
order: industry year, earnings season, valuation, the event, prices, index and mood,
bankruptcy, splits, dividends. Every price, earnings figure and dividend comes from a
call into `src/sim/`. The file adds only three things the sim does not have yet (the
event, the index, a bankruptcy flag), and each is marked as stand-in.

**Why `tools/` and not `src/`.** Anything in `src/` is something the game may call.
A half-pipeline there is what S3 would have to work around or delete, and it would be
tempting to grow it into the real one without the `YearSettlement` split §10.2 asks
for. In `tools/` nothing in the game can reach it. `YearResolver` is untouched.

**No sim helper was needed.** Everything the driver calls already existed in S1, so
nothing was added to `src/sim/`.

**When S3 lands:** point `tools/balance/balance_match.gd` at `EarningsYearResolver`,
delete `stand_in_year.gd`, and re-run the tool. A gap between the two runs is then a
difference between the stand-in and the real pipeline, and worth explaining before
anything is tuned.

**Rules out:** a year driver in `src/`; changing `YearResolver` for the tool.

### D145 - The balance tool draws the market and the players from two streams
**2026-11-21 · Accepted**

The probe drew everything from one generator, so the market a strategy was measured
on depended on which other strategies were playing: RANDOM draws, and its draws shift
everything after them. The tool lets you pick strategies on the command line, which
would then change the market under the ones you kept.

**Decided:** the market's generator is seeded with the match seed; RANDOM draws from a
second one seeded with `hash("balance players <seed>")`. No other strategy draws.
Running a subset leaves every price unchanged, and `test_balance_smoke.gd` checks it.

Consequence: no seed reproduces a probe match (the probe uses Python's generator in
any case). The tool and the probe can only agree in distribution, which is how they
are compared (Appendix A).

### D146 - TREND reads last year's earnings growth, split-adjusted; the probe's did not
**2026-11-21 · Accepted**

§2.1 defines `TREND` as "hold the three whose published earnings per share grew
fastest". The tool measures last year's growth of **profit**, which is the growth of
earnings per share restated for any split (profit does not change when shares
double). A company with no previous report has no growth figure, so in year 1 TREND
takes the first three companies by id.

**The probe measured something else, by accident.** It appends each year's earnings
per share to a history *before* updating profit, then compares the current figure
with the second-to-last entry. From year 3 on that is growth over **two** years, and
the stored entry predates the most recent split, so a company that split looks as if
its earnings halved. TREND in the probe was a weaker, noisier signal than the rule it
was named for.

**What it changes, measured.** In a copy of the probe with only this corrected
(outside the repository, like the probe), TREND's ten-year win share goes from 23% to
51% with no flow; in the §2.6 configuration (flow at 5%, the desk, FOLLOW) from about
22% to 46%. The tool measures 48.5%. See D149.

**Rules out:** reproducing the probe's two-year comparison to match its numbers.

### D147 - Where the stand-in year and the probe differ, the design wins
**2026-11-21 · Accepted**

Four places the probe and the design disagree, all decided for the design:

- **Event carry** lands in full in its own year (D132, decided in S1).
- **A constituent that goes bankrupt counts -100 in the index** (§3.9). The probe used
  its raw move, which is below -100 when the price goes negative.
- **The event's sign follows last year's mood** (§10.2), the bull bag in year 1. The
  probe used `sentiment >= 0`, which differs only when last year's index move was
  exactly zero.
- **No zeroing of tiny event carry.** The probe set carry under 0.01 to zero;
  `PriceIdentity` has no such rule and the tool adds none.

**Kept from the probe, because the design has nothing yet:** the event's shape (one a
year, on a living company chosen uniformly, +5 to +20 after a bull year, -5 to -25
after a bear one) stands in for `EventPool`, which S3 wires to StalkleHeads.

### D148 - Strategy details the design leaves open
**2026-11-21 · Accepted**

§2.1 gives each strategy one line. The tool needed more, and took the probe's choice
where it had one:

- **Trading:** at the start of each year a player sells everything and splits its cash
  equally across its targets at last year's closing price, whole shares only. HOLD
  buys every living company in year 1 and never trades again. BOND buys BERRY BONDS,
  whose price and coupon are read from the shipped `berry_bonds.tres`. Starting cash
  is `GameSettings`' default, 10,000.
- **MOMENTUM and CONTRARIAN** rank by last year's move in **dollars**, before splits:
  the board's Yearly Change column, which is what a player sees.
- **INCOME** ranks by last year's dividend per share over price. Nothing is paid
  before year 1, so year 1 picks the first three by id.
- **LOWPE and HIGHPE** skip a company with earnings at or below zero. If none is left,
  LOWPE takes the first three by id and HIGHPE does not trade that year.
- **Ties break by company id**, everywhere.
- **FOLLOW is absent.** It copies the best NPC trader, and there is no desk until S4.
- **Flow is off by default**, because without the desk the comparison target is the
  probe's no-flow run. `--player-flow` passes the players' own net buying into the
  flow term, as §3.10 says it will count once the desk exists.

### D149 - P4 does not hold at ten years once TREND is measured correctly
**2026-11-21 · Resolved by D151 on 2026-11-22**

The tool's first job was to reproduce the probe. It does, once the probe is given the
same corrections (D132, D146, D147, and FOLLOW removed): the two implementations then
agree to within sampling noise on every figure. Appendix A of
[stalkleheads-design.md](stalkleheads-design.md) has the table. That agreement is the
evidence that neither S1 nor the tool has a bug of its own in what was compared.

What it shows is that **§2.6's headline was wrong**. With TREND as §2.1 defines it, the
leading strategy wins 48.5% of ten-year matches with no flow (47.3% over 4,000 seeds),
against the 30% P4 ceiling. Every configuration measured fails:

| Configuration | Leader, 10 years |
|---|---|
| The tool, no flow | TREND 48.5% |
| The tool, flow from player trades only | TREND 45.0% |
| Probe, §2.6 setup (flow, desk, FOLLOW), TREND corrected | TREND 46.2% |
| The same, also with D132's carry | TREND 40.0% |

At 25 years TREND wins 58.8%. The likely reason: a company whose earnings grew fastest
last year is usually in GROWTH, GROWTH is the stickiest good regime (58% stay in its
first year), and next year's revenue grows 15-35% again. The regime persists, it shows
in published earnings, and TREND reads it directly. That is an explanation, not a
measurement; S9 should confirm it before acting on it.

**Not tuned.** S2's brief forbids closing a gap by tuning, and the levers (GROWTH's
stay chance, aging, the growth premium, the band widths) are balance decisions for S9
and the owner. Recorded so nobody quotes §2.6's 22% again; §1, §2.6 and Appendix A of
the design carry a note pointing here.

**Swept, 2026-11-22 (still open).** At the owner's request two levers were swept with
the tool's overrides (D150): pricing expected growth into the multiple (a wider
regime premium) and making GROWTH runs less predictable (a lower stay chance, and
stronger aging as a variant). The full table is in the design's Appendix A, "The
sweep of candidate fixes". In short:

- **No single lever passes P4 over 4,000 seeds.** Widening the whole premium spread
  brings the LOWPE exploit back: 71% of 25-year matches at twice today's spread, and
  LOWPE leads even at ten years at the first draft's spread. Stay 34 alone measured
  30.8%.
- **Three combinations pass at ten years**, with no other strategy over 30%: stay 34
  with GROWTH premium 0.9 (27.3%), stay 42 with GROWTH premium 1.2 (27.9%), and stay 26
  (LOWPE 27.1%). Each passes by two to three points.
- **Every one is partly a design change.** A lower stay chance edits §3.3's matrix and
  its stated stationary mix, which `test_regime_rules.gd` asserts. A higher GROWTH
  premium partly reverses design §15 D2 (see D139). Stay 26 changes what GROWTH is.

**Recommendation: GROWTH row `[42, 19, 28, 8, 3]` and GROWTH premium 1.2, other
premiums unchanged.** It is the passing setting closest to the design's other
figures: bull rate 54.4%, 1.63 splits per match, ten-year bankruptcies unchanged, and
RANDOM ending above its starting cash. It must be re-measured with the desk and flow
(S4) before it is called settled, because its margin is about two points. The owner
decides. Nothing in `src/` has changed.

### D150 - Balance levers are overridden in the tool, never in `src/`, for a sweep
**2026-11-22 · Accepted**

The owner asked for D149 to be answered by measurement first: sweep candidate fixes,
then decide. A sweep needs to change numbers that are constants in `src/sim/`
(`RegimeRules.PREMIUM`, `TRANSITION`, `AGEING_POINTS`), and the owner has not chosen
one yet, so the constants must not move.

**Decided:** `tools/balance/levers.gd` holds the overrides, set from the tool's
arguments (`--premium`, `--premium-scale`, `--growth-stay`, `--ageing`). They reach
the real code in two ways:

- **The premium** goes in through `CompanyState.reprice`'s industry-performance
  argument, shifted by `(override - published) / STANDING_GAIN`. Standing is
  performance times that gain, so the multiple comes out exactly as if the premium
  table held the override, and its clamp sees the same sum. Only the company's
  `industry_standing` readout is wrong, and the tool never reads it.
- **The regime roll** is done in the tool with the overridden matrix and aging,
  using `RegimeRules.quality_bias` and `age_shift` for everything not overridden;
  the accounts then move by the real `CompanyState.move_accounts`. The draws are the
  real ones in the real order.

The roll is the one piece re-implemented, which is the risk a parallel
implementation always carries (Appendix A). So with every lever **set** to its
published value the override path runs, and `test_balance_smoke.gd` asserts it gives
exactly the same matches as the real path.

**How a new GROWTH stay chance is spread.** The weight removed from (or added to)
the stay column goes to the other four in proportion to the published row's
14 : 20 : 6 : 2 (the row at the time of the sweep; since D151 the published row is
`[42, 19, 28, 8, 3]` and the override respreads in its proportions), in whole points
by largest remainder, ties to the better regime.
So 50 gives `[50, 17, 24, 7, 2]`, 42 `[42, 19, 28, 8, 3]`, 34 `[34, 22, 32, 9, 3]`:
the row keeps the published lean toward SLOWING and STEADY. Aging overrides apply
to GROWTH and SLOWING together, as §3.3's aging does.

**When the owner picks a fix**, it is made in `src/sim/` as an ordinary change with
its tests, and these overrides stay for the next sweep.

**Rules out:** mutable statics or a tuning object threaded through `src/sim/` for a
measurement the game itself never needs.

### D151 - GROWTH stays GROWTH 42% of the time, and its premium is 1.2
**2026-11-22 · Accepted (decided by the owner)**

The fix for D149, chosen from the balance sweep in Appendix A of
[stalkleheads-design.md](stalkleheads-design.md) and adopted by the owner.

- **`RegimeRules.TRANSITION`, GROWTH's row:** `[58, 14, 20, 6, 2]` becomes
  `[42, 19, 28, 8, 3]`. The 16 points taken off the stay column are respread across
  the other four in the published row's proportions (D150). With aging, GROWTH's stay
  chance over a four-year run is 42, 32, 22, 12. The stationary mix moves from
  19.8 / 27.3 / 21.5 / 21.7 / 9.8 to 15.1 / 28.8 / 22.8 / 22.9 / 10.4.
- **`RegimeRules.PREMIUM`, GROWTH:** 0.6 becomes 1.2. The other four premiums are D2's,
  unchanged.

**Why.** A GROWTH run that sticky let a player who buys last year's fastest earnings
growers win 47% of ten-year matches. Shortening the runs makes "it grew last year"
a weaker promise about next year. Paying more for a growth year then prices in the
growth that does persist, so a TREND buyer is not getting it for free. Neither lever
passed alone. Widening the whole premium spread instead brought back the LOWPE
exploit D2 was made to remove.

**Measured with the published values, 4,000 seeds, no flow:**

| | 10 years | 25 years |
|---|---|---|
| Leader | TREND 27.9% (was 47.3%) | LOWPE 49.0% (was TREND 58.2%) |
| TREND / LOWPE | 27.9% / 25.4% | 33.5% / 49.0% |
| Strategies winning at least 4% | 6 | 4 |
| Bull-year rate | 54.4% (was 56.1%) | 59.6% |
| Splits / bankruptcies per match | 1.63 / 0.64 (was 2.10 / 0.61) | 3.95 / 2.01 |
| RANDOM's median over the leader's (P3) | 0.62 (was 0.46) | 0.23 |

These are the sweep's `stay 42 + G1.2` figures exactly. Run through the real code,
the tool reproduced them to the last digit, which also confirms the sweep's override
path (D150).

**What it costs.** It is a design change, not only a parameter: §3.3's matrix and
its stationary mix change, and GROWTH's stay chance is now below STEADY's 50, so a
growth year is more often a spell than a state. It partly reverses design §15 D2
(see D139), for GROWTH only. The market is a little flatter: fewer splits and a
slightly lower bull rate.

**Still to confirm.** The margin under P4's 30% ceiling is about two points, and the
measurement has no NPC desk and no flow. §2.6 measured flow as costing about a point.
**S4 must re-run the tool with the desk before this is called settled.** At 25 years
LOWPE leads at 49%, which §1 records rather than asserts.

**Code:** `src/sim/regime_rules.gd`. Tests updated to the new values:
`test_regime_rules.gd` (the row, the stationary mix, the aging run, the premium),
`test_company_fundamentals.gd` (the multiple's four terms), `test_price_ledger.gd`
(the regime-premium line). The base game is untouched; `test_golden_history.gd` passes
unchanged.


### D152 - StalkleHeads has its own year pipeline, sharing the back half (§15 I)
**2026-11-22 · Accepted**

The year is two pipelines that share one class:

| Class | What it is |
|---|---|
| `YearResolver` | The base game's year, unchanged in behavior |
| `EarningsYearResolver` | StalkleHeads' year: [stalkleheads-design.md](stalkleheads-design.md) §4 steps 1-10 |
| `YearSettlement` | What both share: loans, net worth and standings, game end, then closing the year (ready flags, history) |

**Why.** StalkleHeads reorders the year: the mood moves from first to last, the event
moves before prices, there is one bankruptcy pass instead of two, and splits and
dividends follow different rules. Doing any of that inside `YearResolver` needs
`if mode ==`, which §13.3 of the design names as the sign that the modes have stopped
being additive. The back half does not differ, so it is shared rather than copied.

**How the extraction was done.** A pure move: steps 8-10 of
`YearResolver.advance_year` and `_process_loans`, moved into `YearSettlement` with the
same statements in the same order, no new draws from any RNG. `YearResolver` now ends
with `YearSettlement.settle(state, result)`. `tests/unit/test_golden_history.gd`
passed with `GOLDEN_HASH` unchanged, which is the proof (D127).

**Rules out.** Hooks or mode checks in `YearResolver`, `YearSettlement`, `TradeRules`,
`LoanRules` or `EventPool`. `test_earnings_year_resolver.gd` scans those files for
`settings.mode` and `market != null` and fails if either appears.

**Code:** `src/sim/year_settlement.gd`, `src/sim/year_resolver.gd`,
`src/sim/earnings_year_resolver.gd`.

### D153 - The mood is derived from the index, and read only a year late (§15 C)
**2026-11-22 · Accepted**

`EarningsYearResolver` sets the year's mood at step 7, after every price is final:
BULL exactly when the index move is above 0, so a flat year is BEAR. The same step
sets next year's sentiment, the index move clamped to ±20. This year's prices are
valued on the sentiment carried in from last year.

**Why.** Design §3.1 and the owner's note: the mood should be what the market did.
Reading last year's figure is what stops this being circular, because this year's
figure does not exist until prices do.

**Rules out.** Anything before step 7 reading this year's mood or index move. Two
tests guard it: every company's `sentiment` this year equals the figure carried in,
and flipping last year's mood label (with no events to draw) changes no price.

**Also pinned:** the derived bull rate over 200 ten-year seeds sits between 45% and 65%.
It measures 54.5% over 4,000 seeds (D161).

### D154 - The event comes from last year's mood bag, and the index carries none (§15 I2)
**2026-11-22 · Accepted**

The event is drawn at step 4, before prices, from the bag of **last year's** reported
mood. Year 1 has no last year, so it draws from the bull bag (design §14 q14). The pool
is the shipped `EventPool`, holding every authored event aimed at a company.

**Events aimed at My Mutuals and Me Inc. are left out of the pool** in this mode
(`EarningsMarket.build_event_pool`). The index's price is the mean move of its
constituents (§3.9), so an event on it would be a second way to move it that no
constituent explains, and the ledger could not show it.

**An event whose target is already bankrupt is skipped and left in the bag**, as the
base game does (D24). §4 of the design says to fire such an event when it carries an
industry or market effect. No shipped event does yet, so the base rule holds. When
events gain those effects (S8), the decision belongs inside `EventPool`.

**Rules out.** An event on the index, and drawing from this year's mood, which does
not exist yet at step 4.

### D155 - One bankruptcy pass (§15 F)
**2026-11-22 · Accepted**

StalkleHeads sets each price once, from an identity that already contains the event,
so it checks for bankruptcy once, at step 8. A company priced at or below 0 fails, its
price is pinned to 0, and every holder's shares are wiped out with no compensation. The
consequences are the base game's. A bankrupt company is never advanced again; its
fundamentals freeze where they were.

The two orderings the base game must keep still hold: splits are checked once, after
the event, and dividends are paid after splits.

### D156 - BERRY BONDS is unchanged, and is the yardstick (§15 G)
**2026-11-22 · Accepted**

In this mode the bond is mechanically the base game's: price 100, no moves, no splits,
no bankruptcy, no events. It pays its 3 coupon every year, whichever mood the year
reports. `EarningsYearResolver` pays a static-price row `EarningsMarket.bond_coupon`
rather than looking the dividend up by mood. The two are the same number on shipped
content, and a test pins that.

**What is new is a set of readouts**, which nothing in the price path reads:
`risk_free_yield_percent` (3.0), `earnings_yield_percent(12.5)` (8.0) and
`equity_premium_percent` (5.0). They are the arithmetic behind §3.4's base multiple,
which S7's Company tab will print.

### D157 - My Mutuals and Me Inc. is an index of pre-split moves (§15 H, §14 q4)
**2026-11-22 · Accepted · superseded in part by D410, 2026-12-12**

> The market index and the fund are now two things: the index never splits, and only the fund does. See D410.

- **Constituents:** every company alive at the start of the year (eighteen on the
  shipped roster).
- **The move:** the mean of their percentage moves, measured **before splits**. A
  company that went bankrupt this year counts -100 that year only; after that it is
  not a constituent.
- **The level:** `index_level = index_level * (100 + move) / 100`, kept as a `float`
  on `EarningsMarket`. The row posts `int(index_level)`.
- **Splits:** above 300, like a company. The posted price halves, rounding up (D22),
  and the level halves.
- **Bankruptcy:** only when every constituent fails in the same year, or the posted
  price otherwise reaches 0.
- **Dividend:** the mean of its living constituents' dividends per share, truncated.

**Why.** Measuring moves rather than levels is how an index avoids the divisor
problem: a constituent's split does not halve the index. The dividend is the owner's
answer to §14 q4.

**Two more places a ratio becomes money.** §3.7 promises two truncations per company
(price and dividend). The index is not a company, and it adds two of its own: its
posted price and its averaged dividend. Both are `int()` toward zero, like everything
else. Like a company's (D134), the posted price can sit a dollar above `int(index_level)`
after a split, until the next move.

### D158 - Yearly Change includes the event in this mode (§14 q7)
**2026-11-22 · Accepted (decided by the owner in §14)**

In StalkleHeads a row's `last_yearly_change` is its whole pre-split move, the event
included. The base game's excludes the event (game-rules.md §5). The ledger is what
breaks the move down. `StalkYearChange` keeps both halves: `event_delta` is the
ledger's this-year's-event line in whole dollars, and `base_delta` is everything else,
so `total_delta()` is the move.

**Why the ledger's line and not the authored figure.** The ledger telescopes in whole
dollars (D133). The event line is the change in the truncated running total when the
event is added, which can be the authored figure or one dollar either side. Using it
keeps `base_delta + event_delta` equal to the move exactly.

### D159 - More than one loan is a `GameSettings` toggle, one at a time (§14 q2)
**2026-11-22 · Accepted**

`GameSettings.multiple_loans_enabled`, off by default. Off is the base game: one loan
per player for the whole match (D27). On, a loan that is **settled** frees the slot,
so a player can borrow again. It is still one loan at a time. A second request while
one is outstanding is refused with "You must pay off your loan before taking another."

**Why one at a time.** The deferred question in porting-plan.md was "borrow, repay, and
borrow again". Concurrent loans would change `PlayerState.loan` into a list and touch
every loan screen, for a choice nobody asked for. A defaulted player is bankrupt, so
can never borrow again whatever the toggle says.

**Where it travels.** The setting goes in the snapshot (`StateSync`), so a client's
instant pre-check applies the host's rule.

**Not done here.** Nothing turns the toggle on yet: that is S5's mode selection.
Nothing on screen offers a second loan either: that is S7.

### D160 - A StalkleHeads match is a `GameState` with a market beside the board
**2026-11-22 · Accepted**

The fundamentals live on `GameState.market`, an `EarningsMarket`. It is null in a
base-game match. The board is still `GameState.stalks`, one `StalkState` per row, so
trading, net worth, standings and loans read prices exactly as they do in the base
game. `EarningsYearResolver` copies each company's price onto its row every time it
changes.

- **The board** (`EarningsMarket.new_game_state`): every company in id order, then
  BERRY BONDS, then My Mutuals and Me Inc. That is twenty rows on the shipped roster.
- **A company the base game ships** reuses that stalk's definition, so its name and
  description are the shared ones (design §3.2.2). Its row opens at the company's own
  price, not at the definition's 100.
- **A company the base game does not ship** (ten of them, five still placeholders) gets
  a definition built in memory from its profile: id, name, ticker, industry, no
  description, no events. It is never saved. S8 may replace these with authored files.
- **The flow input** is `EarningsMarket.net_shares_traded`: per company, net shares
  traded in the year being played. The next year advance reads it and clears it. It
  stays a plain input until S4's desk fills it.

**Why.** Every existing system that touches money (`TradeRules`, `LoanRules`,
`YearSettlement`) already works on `StalkState` prices. Mirroring the price onto the
row lets all of them work unchanged, rather than teaching each one about companies.
Putting the market on `GameState` rather than inside the resolver means S6 can
snapshot it, as it does the rest of the match.

**Rules out.** An autoload for the market (design §10.3), and a second copy of a
company's price that the board does not show.

### D161 - The balance tool plays the real pipeline; P4 holds at 29.6%
**2026-11-22 · Accepted**

`tools/balance/stand_in_year.gd` is deleted, as D144 planned. The tool now builds a
real `GameState` with `EarningsMarket.new_game_state`, seats each strategy as a real
`PlayerState`, and advances the year with `EarningsYearResolver`. Dividends, splits,
bankruptcies and net worth are the pipeline's own.

**The levers (D150) reach the pipeline through two seams.**
`EarningsYearResolver.advance_company_earnings` and `valuation_performance` are public
methods that `tools/balance/lever_year.gd` overrides. The game never overrides them.
With every lever at its default they call straight through, and
`test_balance_smoke.gd` checks the override path reproduces that exactly.

**What changed in the market the tool measures.** One thing only: the event. The
stand-in drew the probe's event, `+5..+20` or `-5..-25` on any living company. The
pipeline draws a real authored event from `EventPool`, which can only land on the eight
companies the base game ships. Its magnitudes are 5 to 25.

**Measured, 4,000 ten-year seeds, no flow, published values:**

| | Stand-in (D151) | Pipeline |
|---|---|---|
| Leader | TREND 27.9% | TREND **29.6%** |
| LOWPE | 25.4% | 23.9% |
| INCOME | 15.5% | 14.9% |
| Strategies winning at least 4% | 6 | 6 |
| Bull-year rate | 54.4% | 54.5% |
| Splits / bankruptcies per match | 1.63 / 0.64 | 1.69 / 0.69 |
| RANDOM's median over the leader's (P3) | 0.62 | 0.63 |

The stand-in column was re-run on the same 4,000 seeds just before the stand-in was
deleted, and matched D151 to the digit.

**P4 holds, by 0.4 points.** Nothing was retuned. The margin is now thinner than D151
recorded, and S4's desk adds flow, which §2.6 measured as costing about a point. **S4's
re-run is the one that decides whether D151 is enough.**

**Cost.** The real pipeline is slower: 4,000 matches take about 130 s against the
stand-in's 47 s. Most of that is `GameState.stalk_by_id`, a linear search, called per
company per step. Fine for a tool. Worth an index if the game ever runs many years at
once.

### D162 - The NPC desk is twenty-four traders as content, trading one target each
**2026-11-22 · Accepted**

Phase S4 builds design §5. The desk is `EarningsMarket.desk`, an `NpcDesk`, built at
match start from `ContentLibrary.traders`: twenty-four `NpcTraderDefinition` files in
`src/data/traders/`, three per strategy across the eight strategies of design §5.1
(§14 q11). A trader is not a player. It is never in `GameState.players`, never
ranked, never in the ready gate, and cannot win.

**Each file holds** an id, a display name, a strategy (`NpcStrategy.Value`), its
starting cash, its conviction (0-100), and five chatter lines, one per
`NpcTraderDefinition.Situation`: BOUGHT, SOLD, SHORTED, COVERED, HELD. Names and
chatter are the owner's to write. **Until then every one is a placeholder that says
which slot it fills**, in the style design §8.3 set for the news:
`NPC NAME: value trader 1`, `NPC CHATTER: value trader 1, bought`. Nothing reads the
chatter yet; the news selector is S8. Chatter lives on the trader rather than in a
separate table, following D29's rule that content about one thing is authored in
that thing's file. The owner can write the same line for all three of a strategy.

**The numbers are the probe's** (design Appendix A, `model_probe_v3.py`): 8,000
starting cash and conviction 45 for every trader. That is the desk §2.6 measured.
They are content, so a trader can be given its own.

**How a trader trades.** Every strategy except SHORT holds one target at a time. Each
year it sells everything that is not its target at the posted price, then spends
`cash * conviction * appetite / 10000` on the target, rounded down to whole dollars
and then to whole shares. A target it already holds is added to, not traded. This is
the probe's trading rule. The strategies' picks are in `NpcDesk.target_for`, which
breaks ties to the lowest id:

| Strategy | Picks |
|---|---|
| VALUE | Lowest P/E (price over earnings per share), positive earnings only |
| MOMENTUM | Highest Yearly Change |
| CONTRARIAN | Lowest Yearly Change |
| INCOME | Highest dividend yield, from this year's dividend per share |
| INDEXER | My Mutuals and Me Inc. while it is not bankrupt, else nothing |
| PANIC | BERRY BONDS in a bear year; in a bull year a living company chosen by its pick draw |
| GROWTH | Highest profit growth over the latest earnings season, from a positive base |
| SHORT | Highest P/E, positive earnings only (D169; first built as lowest profit growth, D164) |

**Two changes from the probe.** The probe's PANIC chose its bull-year company with an
extra RNG call made only in bull years; here it uses the pick that every trader
draws every year (D163). The probe's SHORT bet against the highest P/E; S4 first bet
against the slowest earnings growth (D164), and D169 returned it to the highest P/E.
`CompanyState` gained `profit_before_season`, so GROWTH reads growth from the
company itself.
Profit does not change on a split, so this is split-adjusted, as D146 requires.

**Rules out.** Traders as players with a flag; a trader whose rule is not published;
trader names invented to fill the gap.

### D163 - The desk acts after the settlement, in id order, with two draws per trader
**2026-11-22 · Accepted**

The three conditions of design §5.4, as built:

1. **Traders act in sorted id order.** `NpcDesk.from_definitions` sorts them, and
   `ContentLibrary` sorts the files. A test builds the desk from the content reversed
   and checks the order.
2. **Each trader draws exactly twice a year**, before it decides anything: the
   appetite (70-130, a percent of its conviction), then a pick (0-9,999). Only PANIC
   uses the pick. A test checks that a desk on a live market and a desk on a market
   where every company is bankrupt leave the RNG in the same state.
3. **A decision reads only the state and those two draws.** `NpcDesk.target_for` is
   static and pure.

**Where it runs.** §4 step 13, after `YearSettlement.settle`. So the desk trades on
the settled, published state, its trading cannot move the year it happened in, and
what a player sees of the desk's positions is a record of decisions made on
information the player also has (design §4). It runs in the final year too, which
costs nothing and keeps the draw count the same in every year.

**Recording into flow.** The desk's net shares, short sales included, go into
`EarningsMarket.net_shares_traded` through `EarningsMarket.record_trade`. That
replaces S1 and S3's plain input. The next advance reads the companies' entries
into flow and clears the input. The bond and the index have no flow term, so the
INDEXER and PANIC trades are recorded and never read.

**Players' trades go through the same call, and that call is S5's to wire.** §3.10
counts a player's order exactly as an NPC's. The place a player's trade lands is
`MatchAuthority`, which is shared with the base game and holds a base `YearResolver`.
It cannot run a StalkleHeads match at all until S5 picks the resolver by mode. Adding
`if state.market != null` there now would be the branch on the mode that design
§13.3 forbids in shared code. **S5 must make buying and selling call
`EarningsMarket.record_trade`**, and must pass the squeeze template (D165) when it
builds the resolver. The balance tool records its own players' trades.

**Rules out.** A draw only when a trader has cash; the desk acting before prices are
set; recomputing the desk on a client (S6 sends it, as D105 sends everything else).

### D164 - The SHORT trader keeps real short accounting; players cannot short
**2026-11-22 · Accepted; its target superseded by D169**

Design §5.3 says the SHORT trader "holds a notional short position" and that the
position is the short interest. The probe's version added 60 shares of short interest
a year, forever, with no cash and no cover. That never shrinks, so it could not tell
a player anything that changes. Here a short is a real position:

- **Selling short** adds the sale to the trader's cash and records the shares in
  `NpcTraderState.shorts`. Its worth is cash plus holdings minus what buying the
  shorts back would cost, so opening a short does not change its worth.
- **Sizing.** Each year it brings its short on the target to
  `worth * conviction * appetite / 10000` of shares at the posted price, selling more
  or buying some back. Sizing on worth rather than cash matters: a short sale raises
  cash, so sizing on cash would grow without limit.
- **Moving target.** Any short not on this year's target is bought back first.
- **Dividends.** A short seller pays the dividend on what it is short.
- **Bankruptcy** closes the short at zero, in the short seller's favor. **A split**
  doubles the shares short, as it doubles shares held.
- **Its cash can go below zero** if a shorted price soars. A trader is not a player,
  cannot go bankrupt, and is not ranked, so nothing needs to stop it.

**Superseded by D169:** the target is now the highest P/E. Kept as the reasoning
that was measured and overturned.

**Its target is the slowest earnings growth**, not the probe's highest P/E. Design
§5.1 publishes the rule as "bets against the weakest company on the board", and the
squeeze is foreshadowed for a *failing* company. The slowest grower, from a positive
base, is the readable version of "weakest". A company already losing money has no
positive base and is skipped by both GROWTH and SHORT.

**Players cannot short** (design §14 q10). Nothing was added: a player can sell only
what they hold, the base game's rule, and a test pins it in a StalkleHeads state.

**Rules out.** The probe's ever-growing notional position; a player short.

### D165 - Short interest flags a company at 10%; a flagged year squeezes one time in four
**2026-11-22 · Accepted; numbers confirmed by D170**

Design §5.3 and §15 M: foreshadowing is a real state variable or it is not
foreshadowing.

- **Short interest** is `NpcDesk.short_interest(id)`: the desk's short shares in a
  company, summed. It is derived from the traders' positions, which are the state,
  so it cannot disagree with them.
- **A company is flagged** when its short interest is at least
  `ShortInterestRules.FLAG_AT_PERCENT`, 10%, of its shares outstanding. Three SHORT
  traders committing about 45% of 8,000 each are short about 11% of a 1,000-share
  company priced at 100, and more of a cheaper one.
- **The squeeze is eligible only while something is flagged.** At step 4 a roll of
  1-100 is drawn **every year**. If something is flagged and the roll is at most
  `SQUEEZE_CHANCE_PERCENT`, 25, the year's event is a short squeeze on the most
  shorted flagged company, ties by id, **instead of** a draw from the mood bag, and
  the bag is left untouched. Otherwise the bag is drawn as before. With nothing
  flagged the chance is 0, so a test can and does assert both halves of §5.3's
  promise.
- **The squeeze is content.** `src/data/squeeze/short_squeeze.tres` is a
  `SpecialEventDefinition` with no target, +25 (the largest shipped bull event), and
  placeholder text `EVENT: short squeeze, {company}`. When it fires,
  `ShortInterestRules.squeeze_event` copies it with the target, an id of
  `short_squeeze_<company>` and the name filled in. It is outside `STALKS_DIR`, so the
  base game never loads it, and `EventPool` is untouched.
- **The template is a constructor argument** of `EarningsYearResolver`. Without it no
  squeeze fires, and because the roll is drawn anyway the stream is the same. Tests
  that must not see a squeeze pass none.

**Why replace rather than add.** The base game has one event a year, and the ledger,
the result and the news all assume one. A squeeze that came on top would be a second
event.

**Why these numbers.** They were set once, on the reasoning above, before any
measurement. With S4's first SHORT target **they broke P4** (D167). With the highest
P/E (D169) they pass, and D170 keeps them.

**Rules out.** A squeeze that can fire with no flag; a squeeze in the mood bags;
a short-interest figure stored separately from the positions.

### D166 - The balance tool gains FOLLOW, three flow modes and the squeeze levers
**2026-11-22 · Accepted**

- **FOLLOW** is back (design §2.1), as the tenth strategy. It copies whichever trader
  is worth most at the posted prices, ties to the lowest id
  (`NpcDesk.best_trader`), by holding what that trader holds, equally. A trader that
  holds nothing (a SHORT trader) means the first three companies, as in the probe.
- **`--flow=all|desk|none`** replaces `--player-flow`. `all`, the default, is the
  game: the desk's trades and the players'. `desk` is the desk's only, so which
  strategies run cannot change the market (D145). `none` clears the input before
  every advance: the desk still trades and FOLLOW still reads it, but its trading
  moves no price.
- **`--no-squeeze`, `--squeeze-chance=N` and `--squeeze-size=N`** are levers in the
  sense of D150. Size is a copy of the template; chance reaches the pipeline through a
  third seam, `EarningsYearResolver.squeeze_chance_percent`, which
  `lever_year.gd` overrides and the game never does. `--squeeze-chance=0` reproduces
  `--no-squeeze` to the digit, because the roll is drawn either way.
- The report adds squeezes per match, the share of years with a company flagged, and
  which strategy the desk's richest trader followed at the end.

The smoke test now also checks that the players' trades move the market by default,
that with no flow and no squeeze the desk moves no price, and that FOLLOW plays.

### D167 - With the desk, P4 fails at 41.8%: the squeeze, then flow
**2026-11-22 · Closed by D169 and D170**

The re-run of S2 that design §11 asks of S4. Ten-year matches, 4,000 seeds, ten
strategies, published values. "No squeeze" is `--no-squeeze`.

| Flow | Squeeze | Leader | TREND | LOWPE | FOLLOW | Contenders | P3 | Bankruptcies |
|---|---|---|---|---|---|---|---|---|
| **desk and players (the game)** | **on** | **LOWPE 41.8%** | 16.1 | 41.8 | 16.3 | 5 | 0.44 | 0.52 |
| desk and players | off | LOWPE 28.9% | 24.1 | 28.9 | 15.5 | 6 | 0.63 | 0.68 |
| none | on | LOWPE 32.3% | 16.8 | 32.3 | 14.4 | 7 | 0.58 | 0.53 |
| none | off | TREND 23.7% | 23.7 | 19.7 | 13.6 | 7 | 0.64 | 0.69 |
| S3 baseline (D161): no desk, no FOLLOW | — | TREND 29.6% | 29.6 | 23.9 | — | 6 | 0.63 | 0.69 |

**P4 fails as shipped, by 11.8 points.** Two causes, measured apart:

1. **The squeeze costs 8.6 points without flow and 12.9 with it.** It lands on the
   SHORT traders' target, the slowest grower, which is typically cheap and on a low
   multiple: exactly what LOWPE holds. +25 on a price of 30 to 60 is a very large
   move. It also displaces the year's bag draw, which in a bear-bag year would have
   been a negative event. A +5 squeeze still lifts LOWPE (sweep below), so the
   displacement and the target matter, not only the size.
2. **Flow costs 5.2 points without the squeeze and 9.5 with it**, against §2.6's
   estimate of about one. This is design Q2 (§15) measured on the real pipeline: flow
   amplifies whatever the largest cohort follows, and the VALUE traders, who buy what
   LOWPE buys, are the desk's richest at the end of half of all matches.

**Without the squeeze, P4 holds, by 1.1 points** (LOWPE 28.9%).

**FOLLOW** wins 16.3% as shipped and 13.6-15.5% otherwise, against the probe's 12.8%
(§2.6). It is the highest-mean strategy in every run, as §5.2 predicted.

**The comparison with S3.** With no flow and no squeeze the desk cannot reach a price,
so that market is S3's. The leader falls from TREND 29.6% to 23.7% because FOLLOW, a
tenth strategy, takes 13.6% of the wins.

**The squeeze sweep**, flow on, levers only (D150), `src/` untouched:

| Chance | Size | Seeds | Leader | TREND | LOWPE | FOLLOW | Squeezes / match |
|---|---|---|---|---|---|---|---|
| **25 (published)** | **+25** | 4,000 | LOWPE 41.8 | 16.1 | 41.8 | 16.3 | 1.60 |
| 25 | +10 | 400 | LOWPE 32.8 | 21.3 | 32.8 | 19.5 | 1.84 |
| 25 | +5 | 400 | LOWPE 30.5 | 24.0 | 30.5 | 17.0 | 1.94 |
| 10 | +25 | 400 | LOWPE 32.8 | 21.8 | 32.8 | 20.0 | 0.70 |
| 5 | +25 | 400 | LOWPE 30.0 | 24.0 | 30.0 | 19.5 | 0.36 |
| 10 | +10 | 4,000 | LOWPE 31.5 | 22.5 | 31.5 | 15.6 | 0.76 |
| 5 | +10 | 4,000 | LOWPE 30.8 | 22.8 | 30.8 | 15.9 | 0.38 |
| **10** | **+5** | 4,000 | LOWPE **29.6** | 23.4 | 29.6 | 15.7 | 0.77 |
| **5** | **+5** | 4,000 | LOWPE **29.5** | 23.5 | 29.5 | 15.8 | 0.38 |
| 0 (= no squeeze) | — | 4,000 | LOWPE 28.9 | 24.1 | 28.9 | 15.5 | 0 |

Sampling noise is about ±2.3 points at 400 seeds and ±0.7 at 4,000. --squeeze-chance=0
reproduced --no-squeeze exactly at 400 seeds, as D166 says it must.

**Two settings pass, both by half a point:** chance 10% or 5% with a +5 squeeze. Every
setting still makes LOWPE the leader; the squeeze never helps anything else. A +5
squeeze is the smallest shipped event size, and at 5% a match of ten years sees one
about every two and a half matches.

**At 25 years** (1,000 seeds, flow on), LOWPE leads at 64.8% with the squeeze and
54.9% without, against 49.0% on S2's stand-in (D151). P4 is scoped to ten years (§1),
and §3.10 already records long-match compounding as unsolved.

**Nothing in `src/` was retuned.** The flag at 10%, the chance at 25% and the size of
+25 stay as D165 set them. **For the owner to decide**, with the figures above:

- whether the squeeze ships at all in the first build;
- if it does, its chance and size, of which the sweep's passing settings are the
  candidates;
- ~~whether the SHORT trader's target should move away from what LOWPE holds~~
  **Decided: D169**, the highest P/E;
- whether 5.2 points of flow cost, leaving P4 1.1 points of margin with no squeeze,
  is acceptable, or the flow clamp or the desk's VALUE cohort should change.

**All decided** (D169, D170): the target moves to the highest P/E, the squeeze ships
at the numbers above, and flow's cost is accepted until S5 re-measures it.

**The flag is nearly always set**: some company is flagged in 65% of years with the
squeeze on and 80% with it off. As a foreshadowing signal it says *which* company far
more than *whether*. Also for the owner, with the above.

**The SHORT target, measured (2026-11-22).** The owner asked for the third bullet
above. The tool's `--short-target=highpe` lever (D168) makes the SHORT traders bet
against the highest P/E, what HIGHPE holds, instead of the slowest grower. Ten
years, 4,000 seeds, flow on, levers only, `src/` untouched:

| SHORT target | Chance | Size | Leader | TREND | LOWPE | HIGHPE | FOLLOW | Contenders | P3 | Squeezes / match |
|---|---|---|---|---|---|---|---|---|---|---|
| slowest (published then) | 25 | +25 | LOWPE 41.8 | 16.1 | 41.8 | 0.6 | 16.3 | 5 | 0.44 | 1.60 |
| slowest | 10 | +5 | LOWPE 29.6 | 23.4 | 29.6 | 1.6 | 15.7 | 6 | 0.64 | 0.77 |
| slowest | 5 | +5 | LOWPE 29.5 | 23.5 | 29.5 | 1.5 | 15.8 | 6 | 0.63 | 0.38 |
| slowest | off | — | LOWPE 28.9 | 24.1 | 28.9 | 1.2 | 15.5 | 6 | 0.63 | 0 |
| **highpe** | **25** | **+25** | **LOWPE 27.7** | 23.9 | 27.7 | 2.0 | 17.2 | 6 | 0.64 | 1.16 |
| highpe | 10 | +5 | LOWPE 28.2 | 22.4 | 28.2 | 1.1 | 18.2 | 6 | 0.64 | 0.47 |
| highpe | 5 | +5 | LOWPE 28.8 | 22.3 | 28.8 | 1.1 | 17.9 | 6 | 0.62 | 0.23 |
| highpe | off | — | LOWPE 29.4 | 21.8 | 29.4 | 1.0 | 17.7 | 6 | 0.62 | 0 |

The four `slowest` rows reproduce the figures above to the digit, which shows that
the lever's default path is the game's.

- **With the highpe target, P4 holds at every squeeze setting**, the published one
  included: 27.7%, the best of all eight, and 2.3 points of margin.
- **The squeeze stops favoring anyone.** On the dearest company, a squeeze lands on
  stock that LOWPE never holds and that HIGHPE holds only briefly (HIGHPE wins 1-2%
  in every row). The published squeeze now costs nothing; it is 1.7 points *better*
  than having no squeeze at all.
- **It squeezes less often**: 1.16 a match against 1.60. A dear company is flagged
  less, because the same money is short fewer shares of it.
- **Even with no squeeze, the target moves the market**, 29.4% against 28.9%,
  because SHORT's selling is flow and now pushes a different company.
- **FOLLOW gains about two points** (17.2-18.2% against 15.5-16.3%).
- **At 25 years** (1,000 seeds, published squeeze), highpe has LOWPE at 50.8%
  against 64.8% with slowest, and 54.9% with slowest and no squeeze. P3 is 0.12.

**Decided: D169.** The owner chose highpe, and it is now the published rule in
`src/`. The other bullets above stay open.

**Flow's cost with the highpe target, measured (2026-11-22).** Ten years, 4,000 seeds,
published values with `--flow` and `--no-squeeze`:

| Flow | Squeeze | Leader | TREND | LOWPE | HIGHPE | FOLLOW | Contenders | P3 | Squeezes / match |
|---|---|---|---|---|---|---|---|---|---|
| **desk and players (the game)** | **on** | **LOWPE 27.7** | 23.9 | 27.7 | 2.0 | 17.2 | 6 | 0.64 | 1.16 |
| desk and players | off | LOWPE 29.4 | 21.8 | 29.4 | 1.0 | 17.7 | 6 | 0.62 | 0 |
| none | on | TREND 25.3 | 25.3 | 17.7 | 4.2 | 13.7 | 8 | 0.63 | 1.13 |
| none | off | TREND 23.1 | 23.1 | 19.7 | 2.6 | 14.5 | 7 | 0.64 | 0 |

- **Flow costs 2.4 points as shipped** (27.7 against 25.3), against 9.5 with the old
  target and §2.6's estimate of about one. With no squeeze it costs 6.3 (29.4
  against 23.1).
- **Flow still changes who leads**: TREND without it, LOWPE with it. That is Q2 (§15):
  flow amplifies the largest cohort, and the VALUE traders buy what LOWPE buys.
- **The squeeze works in opposite directions with and without flow.** Without flow it
  adds 2.2 points to the leader, TREND: a dear company is often a fast grower, which
  TREND holds. With flow it takes 1.7 points from LOWPE.
- **The tool overstates flow.** Its players sell everything and rebuy each year at no
  cost, and the game does not yet record players' trades into flow (S5). Re-measure
  when S5 does.

Both decided by the owner in D170: the squeeze ships, and this flow cost is accepted
until S5.

### D168 - A balance-tool lever for the SHORT traders' target
**2026-11-22 · Accepted**

Asked for by the owner, to measure D167's third bullet. `--short-target=slowest|highpe`,
a lever in the sense of D150.

- **The seam.** `NpcDesk.act` now asks `choose_target`, an instance method, for each
  trader's target. In the game it calls the static `target_for`, unchanged, so the
  desk is byte-identical: the suite passes, the golden hash holds, and the published
  rows of D167 reproduce to the digit.
- **The lever.** `tools/balance/lever_desk.gd` extends `NpcDesk` and overrides
  `choose_target` for SHORT only. `highpe` picks the highest P/E among living
  companies with positive earnings, ties to the lowest id. The probe broke ties the
  other way; at P/E measured in floats a tie is rare.
- **How it is applied.** At year 0, `balance_match.gd` replaces `market.desk` with a
  lever desk holding the same traders, only when the lever is off its published value.
- Two smoke tests: the lever at its published value reproduces a match exactly; the
  other value picks its own company, leaves every other strategy's pick alone, and
  moves the market.
- **Since D169** the published value is `highpe` and `slowest` is the lever. The
  lever desk now carries slowest's code, and the game's desk carries highpe's.

**Rules out.** A strategy parameter in `NpcTraderDefinition` for a rule the owner has
not chosen.

### D169 - The SHORT traders bet against the highest P/E
**2026-11-22 · Accepted**

The owner's decision on D167's third bullet, on the figures D168's lever measured.
`NpcDesk.target_for` now gives SHORT the highest P/E among living companies with
positive earnings, ties to the lowest id: the mirror of VALUE, and the probe's rule.
It replaces the slowest grower of D164.

**Why.** Ten years, 4,000 seeds, the published squeeze (10% flag, 25% chance, +25):

| SHORT target | Leader | TREND | LOWPE | HIGHPE | FOLLOW | Contenders | P3 | Squeezes / match |
|---|---|---|---|---|---|---|---|---|
| slowest (D164) | LOWPE 41.8 | 16.1 | 41.8 | 0.6 | 16.3 | 5 | 0.44 | 1.60 |
| **highest P/E** | **LOWPE 27.7** | 23.9 | 27.7 | 2.0 | 17.2 | 6 | 0.64 | 1.16 |

- **P4 holds as shipped**, by 2.3 points, with no squeeze number changed. The slowest
  grower was usually cheap and on a low multiple, which is what LOWPE and the VALUE
  traders hold, so every squeeze paid the leader. The dearest company is what LOWPE
  never holds.
- **The squeeze stops favoring anyone**: with this target, the published squeeze
  measures 1.7 points better for P4 than no squeeze at all.
- **At 25 years**, LOWPE leads at 50.8% against 64.8%. Still above P4, which is scoped
  to ten years (§1).

**What changes for the player, not only the number.** The rule published in design
§5.1 is now "bets against the most expensive company on the board, by P/E", and the
squeeze in §5.3 is foreshadowed for an *overvalued* company rather than a *failing*
one. The brief's phrase was "a squeeze likelier on a failing company"; what is built
is a squeeze on the company the market has priced highest against its earnings. A
loss-making company has no P/E and is never the target, as with VALUE.

**What stayed.** The flag (10%), the chance (25%) and the size (+25) are D165's.
Whether the squeeze ships, and the cost of flow, are D170. The balance tool
keeps `--short-target=slowest` as a lever (D168), so the old rule can still be
measured. A default run reproduces the bold row to the digit.

**Rules out.** A SHORT trader that bets against the weakest company; a squeeze whose
target is chosen by the same reading as LOWPE's.

### D170 - The squeeze ships at 25% / +25; flow's cost is accepted until S5
**2026-11-22 · Accepted**

The owner's decision on D167's remaining questions, taking the recommendation made
with the measurements in D167 (flow's cost with the highpe target).

**The squeeze ships, with D165's numbers unchanged**: flagged at 10% of shares
outstanding, a squeeze in place of the bag draw one flagged year in four, +25.

- It is the one event the brief asks to be foreshadowed, and the only one that is.
- With SHORT on the highest P/E (D169) it improves balance: LOWPE 27.7% with it,
  29.4% without.
- Smaller settings measured no better: 10% or 5% chance at +5 give 28.2% and 28.8%.

**Flow's cost is accepted: 2.4 points as shipped** (LOWPE 27.7% against TREND 25.3%
with no flow), leaving P4 2.3 points of margin against sampling noise of about ±0.7.

- Flow is what makes the desk worth reading: FOLLOW wins 17.2%.
- The tool overstates it. Its players sell everything and rebuy each year at no
  cost, which no real player does.

**Re-measure at S5.** S5 must record players' trades into flow through
`MatchAuthority` (D163). Once it does, re-run the balance tool at 4,000 ten-year
seeds. If the leader passes 30%, tighten the flow clamp (5% of fair value, §3.10)
first, and the VALUE cohort second.

**Known and left alone.** Some company is flagged in about 48% of years, so the
signal says *which* company more often than *whether*. A higher flag threshold is
the lever if that reads badly in play; it is not changed now.

**Rules out.** Shipping the first build without the squeeze; retuning the flow clamp
before players' trades are in flow.

### D171 - The game mode is read once, in `MatchSetup`, and a match holds a `YearPipeline`
**2026-11-22 · Accepted**

Phase S5. `GameSettings.mode` (`GameMode.Value`, `BASE` by default) says which game a
match is. **`MatchSetup` is the only code that reads it**, once, when the match is
built:

| Question | Base game | StalkleHeads |
|---|---|---|
| Content (`load_library`) | the stalks | also `load_fundamentals`: companies, industries, traders, the squeeze |
| Board (`new_game_state`) | `ContentLibrary.build_stalk_states` | `EarningsMarket.new_game_state` |
| Year (`new_pipeline`) | `YearResolver` | `EarningsYearResolver`, passed `library.short_squeeze` (D170) |
| Settings it forces (`apply_mode_rules`) | none | `multiple_loans_enabled` on (D159) |

- **`YearPipeline`** is a new base class for both resolvers, with `advance_year` and
  `record_trade`. `MatchAuthority` holds one and never asks which. `YearResolver`'s
  only change is its `extends` line: its year is untouched, and the golden hash
  (D127) did not move.
- **Players' trades reach flow through the pipeline.** After an accepted buy or
  sell, `MatchAuthority` calls `_resolver.record_trade(state, id, +/-shares)`. The
  base game's is the inherited no-op; StalkleHeads' calls
  `EarningsMarket.record_trade` (D163). A refused trade records nothing.
- **The title screen** gains a **Game** row, an `OptionButton` listing
  `GameMode.label` for every mode, on both SINGLE PLAYER and HOST ONLINE. The
  labels are the two games' own names, not new wording. The card's fixed size
  (D86, D125) holds it on the host tab, which has the most rows; a test checks.
- **The lobby** publishes `mode` as a word, `base` or `stalkleheads`, and the browser
  row puts the mode's name first. **A word, not a number**, because lobby data read
  with `to_int()` gives 0 for a missing key, and 0 is `BASE`: an older build's lobby
  would be labeled as the base game. A missing or unknown word shows nothing
  (design §9.4, D88).
- **The snapshot** carries `mode` with the settings. A snapshot without it is the
  base game.
- **A joining client** loads only the base content, because it does not know the
  mode until the host's settings arrive. `StateSync.apply_state` then calls
  `MatchSetup.prepare_library`, and resolves a row the base game does not ship
  from its company profile (`MatchSetup.board_definition`), as the host built it.
- **A promoted host refuses a StalkleHeads match** (`MatchSetup.why_not_take_over`).
  Until S6 sends the market, a client has the board but no fundamentals and no
  desk, and a year built from a made-up market would not be the match. A lobby that
  has not started is re-hosted from its settings as before, which works in either
  mode.

**Why one place.** Design §10.2 and §13.3: an `if mode ==` inside a year step is
the sign the modes have stopped being additive. Putting every mode question in one
file makes that visible: a second file reading `settings.mode` is the thing to
question in review.

**Why trades go through the pipeline, not to `state.market` directly.** The obvious
alternative, `if state.market != null: state.market.record_trade(...)` in
`MatchAuthority`, is a mode test in disguise inside the class both modes share.

**Rules out.** `if mode ==` anywhere but `MatchSetup` (the client's library top-up
and the take-over refusal live there too); the mode changing during a match; a
numeric lobby key for the mode.

**Not done here.** The market on the wire, and so migration and rejoin of a
StalkleHeads match (S6). Anything on screen beyond the mode choice: the playing
screen shows the twenty-row board and survives a year, and that is all (S7). A
launch flag for the mode.

### D172 - With players' trades in flow in the game, P4 holds at 27.7%; the clamp stays
**2026-11-22 · Accepted**

The re-run D170 asks of S5, once `MatchAuthority` records players' trades into flow
(D171). Ten years, 4,000 seeds from 0, published values, `--flow=all`:

| | D170 baseline | S5 re-run |
|---|---|---|
| Leader | LOWPE 27.7% | LOWPE **27.7%** |
| TREND | 23.9 | 23.9 |
| HIGHPE | 2.0 | 2.0 |
| FOLLOW | 17.2 | 17.2 |
| Strategies winning at least 4% | 6 | 6 |
| RANDOM's median over the leader's (P3) | 0.64 | 0.64 |
| Squeezes per match | 1.16 | 1.16 |

Also measured: splits 1.64 and bankruptcies 0.59 per match, bull years 55.5%, a
company flagged in 47.8% of years, VALUE the desk's richest trader at the end of 36.4%
of matches. 319 s.

**Identical to the digit, and that is the expected result, not a coincidence.** The
balance tool already recorded its players' trades through
`EarningsMarket.record_trade` as net shares per company per year (D166), and the game
now records the same sum, one trade at a time, through the same call. Nothing in the
tool or the pipeline changed, so the market it measures is the one it measured before.
What S5 changed is that the game does what the tool assumed.

**P4 holds by 2.3 points, so the flow clamp is not tightened** (D170's rule: tighten
only if the leader passes 30%).

**What this does not settle.** D170's caveat stands: the tool's players sell
everything and rebuy each year, which overstates flow against real players, so the
true cost of flow in play is probably lower than 2.4 points. Only play (S9) measures
that.

**Rules out.** Retuning the clamp or the VALUE cohort on this evidence.

### D173 - The title screen's settings start at the tab seam; scroll bars are visible
**2026-11-22 · Accepted**

Two faults the owner found running manual-testing.md C1 and C2. Neither was S5's.

**The settings column.** The title card's fields are a two-column `GridContainer`,
and a grid column is as wide as its widest *visible* child. SINGLE PLAYER showed
**Your name**, held at 104px; HOST ONLINE hides it, so its column shrank to
**Starting cash** and every field started further left. Now one always-visible label,
**Years**, holds the column at 98px, and no label is held open on its own. At the
game's 640x360 layout that puts the fields where the SINGLE PLAYER and HOST ONLINE
tabs meet, which is where the owner asked for them, on both tabs.
`test_title_screen_shape.gd` checks both tabs line up, that they start within 3px of
the seam, and that no label is wider than the column.

**The scroll bar.** Every list already showed a permanent vertical bar (D36), but
the Theme drew it 2px wide, dark gray (`BORDER_STRONG`) on the background color, so
a twenty-row StalkleHeads board looked cut off rather than scrollable. The Theme's
`VScrollBar` now has a 4px grabber in `TEXT_FAINT`, `TEXT_MUTED` under the pointer
and `ACCENT` while dragged, in a `SURFACE_RAISED` track. One change in the shared
Theme, so every list in the game gets it. The column headers already inset by the
bar's real width (`_inset_header_for_scrollbar`, D36), and their alignment test
still passes. `test_gameplay_screen.gd` checks the width and the contrast.

**Rules out.** A per-screen scroll bar override; holding the label column open on a
label that one tab hides.

**Not checked by a test.** How either looks on screen. manual-testing.md C1a and C2a.

### D174 - A scroll bar shows only when its list overflows
**2026-11-22 · Accepted**

After D173 made the bar visible, the owner asked for it to appear only when there is
something to scroll. A bar on a list that fits reads as "there is more", which is
false.

Every list's `ScrollContainer` now uses `vertical_scroll_mode = 4`
(`SCROLL_MODE_RESERVE`, Godot 4.3 and later) instead of `2` (show always): the bar
shows only when the rows overflow, but its width is held either way. That is what
keeps the column headers exact. They sit outside the scroll and are inset by the
bar's width (D36), so a mode that gave the width back when the bar hid would knock
every column 4px out of line. Applies to the stalk list, owned stalks, player
rankings, the lobby list, the lobby's players list and the game-over history.

`test_gameplay_screen.gd` checks the base board shows no bar at full size and does
when squashed, that the header alignment test still passes with the bar hidden, and
that every `vertical_scroll_mode` in a UI scene is `4`.

**Rules out.** `SCROLL_MODE_AUTO` (1), which hides the bar but returns its width;
measuring the bar on every layout and re-insetting headers to chase it.

**Not checked by a test.** How it looks. manual-testing.md C2b.

### D175 - The bottom bar shares one middle; scrolling text pauses where it can be read
**2026-11-22 · Accepted**

Four faults reported from play, fixed together and accepted by the owner after
trying them in a build.

**The bottom bar's message sat at no sensible height.** The message column is
four reserved lines (reminder, two message lines, refusal), stacked from the top,
so a one-line message ("Dividends $375") always landed on line 2 of 4, above the
middle, while the buttons either side were centered. And the LOANS button jumped
half a line up whenever "Min $191" appeared under it, because the two were one
centered box. Now:

- `InfoLabel` centers its text in its two lines (`vertical_alignment = 1`). The
  reminder and refusal lines are one each, so the middle of `InfoLabel` is the
  middle of the bar.
- The loan button is the middle of three fixed lines: a blank `LoanTopSpacer`
  above it and `LoanMinLabel` below, both always present, both the `Faint`
  variation so they are the same height without measuring. Nothing in the box
  is shown or hidden any more.

**The messages wrapped with a quarter of the bar empty.** An empty `Gutter`
control sat between the messages and the ready button, taking a 1:3 share of the
free width. It was added on 2026-11-14 because the LOANS button had no minimum
width and was being squashed; both buttons have had minimum widths since, so the
spacer only took room from the messages. Removed.

**A long stalk name never paused on its end.** `MarqueeLabel` held the start of
the name and showed the end for one 0.2 s step before jumping back. It now holds
the end for `END_HOLD_STEPS` (two seconds) as well.

**The event strip was unreadable while scrolling.** It moved a line every 1.6 s;
"... MORE" was placed straight after the words, so it jumped on every step; the
words under it were cut and never shown; and the last lines showed for one step
before it jumped back. `ScrollingLabel` now:

- steps a line every `LINE_SECONDS` (3 s), holds the last lines for
  `END_SECONDS` (5 s), and makes its first step `FIRST_TURN_SECONDS` (1.6 s)
  after the mouse arrives, so hovering visibly does something (D100);
- when the text overflows, wraps every line that can reach the bottom row short
  by the marker's width, so the marker never covers a word;
- pads the bottom row to one column, so the marker never moves.

**Rules out.** Moving a whole page at a time: tried and turned down, because a
three-line description showed its third line alone above a blank row. Showing
and hiding lines to center the bottom bar: that is what made the loan button
move in the first place. Sharing one line between the loan reminder and a
refusal to make the bar a neat grid.

**Checked and not a problem.** The refusal line shows one line, 416px at the
640x360 layout now the spacer is gone. Two refusals are longer than that, but
neither can reach it: "You are ready for the new year. Press the ready button
again to trade." is the host's answer to a trade after readying up, and the
board disables BUY and SELL once ready, so the player cannot send one; "Could
not listen on port N..." is shown on the title screen, which has the width for
it. Found by forcing both into the bottom bar in a test, which is not where
either appears; the owner pointed out neither is ever seen there.

**Tests.** `test_gameplay_screen.gd` checks the message and both buttons share
the bar's middle with and without a loan, the messages run up to the ready
button, and the Pillows cruiselines event steps one line at a time with the
marker in one column and every word shown. `test_marquee_label.gd` checks the
hold on the end of a name. Manual: manual-testing.md C2c.

### D176 - The snapshot carries the market's state; a client derives the readouts
**2026-11-22 · Accepted**

Phase S6. A StalkleHeads snapshot gains a `market` block (`src/net/market_sync.gd`),
built by `MarketSync.encode_market` and applied by `apply_market`, which
`StateSync` calls only when `state.market` is set. **A base-game snapshot has no
such key** and is byte for byte what it was; a test pins its keys.

**What travels is state, not readouts.** Design §9.1's rule is "inputs travel,
readouts are derived". For the snapshot that means every number the next year or
the desk reads that cannot be worked out from the others:

| Travels | Derived on arrival (`CompanyState.derive_readouts`) |
|---|---|
| per company: revenue, margin, profit before the season, revenue growth, event carry, flow (reals); shares, regime, years in regime, growth roll, event delta, price, split flag (integers) | profit, EPS, sentiment, industry standing, regime premium, the multiple, fair value, the clamp flag; and from those P/E, earnings yield and the rest |
| per industry: performance, roll | standing |
| the market: sentiment, the sentiment the year was valued on, the index level, last mood, the flow input per board row, the event bags (D177) | |
| every NPC trader: cash, then (row, shares) for each holding and (company, shares) for each short | worth, short interest, the flagged companies |

**Three things the derivation needed, found by trying to make it exact:**

- **`EarningsMarket.sentiment_used`**, new. `sentiment` has already moved on to next
  year's by the time a snapshot is taken, so the valuation could not be rebuilt
  without the one it was made on.
- **Year 0 is not derived.** A company that has had no earnings season is its
  profile's, as `CompanyState._init` builds it; `revenue x margin / 100` is not
  bit-identical to the profile's `EPS x shares`. `apply_market` rebuilds year-0
  companies from their profiles instead.
- **A failed company has no valuation** (`CompanyState.fail`). It kept the multiple
  and fair value of the year it failed in, which a client could only rebuild from
  that year's market, not the current one. Nothing reads them, so the resolver now
  clears the six valuation readouts at bankruptcy, and a client does the same. This
  is the one change S6 made to what a StalkleHeads match computes. A fingerprint of
  three seeded 99-year matches, every field of every company, industry, trader, row
  and player every year, was unchanged apart from those readouts on failed companies.
  One existing test, which checked every ledgered company's sentiment after the
  year, now skips the companies that failed that year.

**Exactness, measured.** `test_wire.gd` applies every snapshot of three 60-year
matches (with splits and bankruptcies, asserted) to a fresh replica that loaded only
the base content, as a joining client does, and compares every field, every float
by its 64 bits. They are identical. The mirror is fragile in one direction: a change
to `reprice`, `split_if_above` or `fail` is a change to `derive_readouts`, and the
comments on both say so.

**Packed and positional.** Each block is a packed array in a fixed order (design
§9.2): `PackedFloat64Array` for reals, because they are `float` in `sim` (D130) and
64 bits is the only width that arrives as the same number; `PackedInt32Array` for
integers, or `PackedInt64Array` for a block holding a number past 2^31 (`_pack`).
That happens: three VALUE traders' cash passed four billion by year 99 of a
ten-player match. A number's position says what it is, so both ends must hold the
same content in the same order. **`EarningsMarket.content_key`** is a hash of every
company, industry, trader and pool event id in order; a client whose own key differs
refuses the snapshot, as `apply_state` refuses an unknown stalk (design §9.3). Short
blocks, out-of-range positions and 32-bit reals are refused too.

**Why the snapshot carries state rather than relying on the history.** A client
could rebuild the whole market by replaying every year (D178), but the snapshot goes
out on every trade and must be enough on its own for a client to take the match over
(D105). Carrying the state costs about 2.3 to 2.8 KB a snapshot. The market changes
only at a year advance, so this is the price of D42's whole snapshots, kept.

**Rules out.** Sending profit, EPS, the multiple, fair value or anything else
`derive_readouts` rebuilds; floats narrower than 64 bits; a dictionary per company.

### D177 - The event bags travel with the market
**2026-11-22 · Accepted**

A pipeline's `EventPool` holds the shuffled bags each mood's events are dealt from.
The pool belongs to the resolver, not the `GameState`, so it never reached a client,
and a host that took a match over built a fresh pipeline with freshly shuffled bags.

**In StalkleHeads that is now fixed.** `EarningsMarket.event_bags` keeps what is left
in each bag as positions in its pool (`EventPool.bag_state`). The resolver restores
the pool from it at the start of every year (`restore_bags`) and writes it back after
the draw. On a host that has run every year itself the restore puts back exactly what
is there; on a promoted host it puts back the departed host's bags. It is in the
snapshot (D176), about 100 bytes.

**Why it matters.** `test_wire.gd` takes a match over at year 10 and plays thirty
more years on both the old host and the new: identical, year for year. With the bags
forgotten (the fault put back in a test), the two matches part within those thirty
years. A promoted host without the bags could deal an event the old host had already
dealt in the current cycle, which D23 exists to prevent.

**The base game has the same gap, and still has it.** Its migration (D105) rebuilds
the pool from the library, so after a handover the bags are reshuffled and an event
can recur before its cycle ends. Fixing it means a new key in the base game's
snapshot, which this phase was told not to change. Recorded as a follow-up, not
fixed.

**Rules out.** Re-deriving the bags on a new host by replaying the match's events;
keeping event ids rather than positions (the ids are already fingerprinted by
`content_key`, so positions say the same thing in a fraction of the bytes).

### D178 - A StalkleHeads year travels as its draws and is replayed on the client
**2026-11-22 · Accepted**

**The year record** (the year broadcast, and every year of a welcome's history) of a
StalkleHeads year drops `stalk_changes` and `mood` and gains `inputs`, one packed
integer block (`MarketSync.encode_year_into`):

| Block | Integers |
|---|---|
| industries | count, each industry's roll |
| companies | count, then per company: regime, growth roll, the net shares its price read |
| squeeze | the roll, whether it fired, the flagged companies |
| desk | count, then per trader: appetite, target row, action |
| desk flow | count, then (row, net shares) for each row the desk traded |

Kept as the base game sends them: the year, the event id, and the players' part
(dividends, loan changes, net worths, rankings, winners, game over).

**The client replays the year.** `EarningsYearResolver` is split in two: the draws,
which only the host makes and which it writes into the result (`industry_rolls`,
`regimes`, `growth_rolls`, `net_shares_priced`, the squeeze, the event), and
`_settle_prices`, §4 steps 3 and 5-10, which is arithmetic on those.
`advance_year` is draw-then-settle; **`replay_year`** takes the host's draws and runs
the same `_settle_prices` on a players-less copy of the market as it stood before the
year (`EarningsMarket.replay_state`). Every row change, ledger, industry figure, the
index move, the mood and the dividends per share come out of that.
`CompanyState.replay_earnings` and `IndustryState.replay` are the draw-free halves of
`advance_earnings` and `advance`, which now call them. **One implementation of the
year, not a host's and a client's that are meant to agree.** The fingerprint in D176
showed the split changed nothing.

- **Live:** `ClientSession._on_year_pushed` now decodes the year *before* applying
  its snapshot, because the replay needs the market as it was before the year. An
  ENet test shows the old order puts every result a year late.
- **A welcome:** `StateSync.apply_history` replays every year in turn on a fresh
  year-0 match. A 99-year history replays in under 0.2 s. A broken year refuses the
  whole history rather than leaving half of one; `apply_history` now returns a
  reason, and the client treats it as it treats a refused snapshot.
- **A squeeze** is rebuilt from the template, as the host built it, since it is not
  authored content to look up by id.

**Measured** (`tools/wire_report.gd`, seed 4242, every player borrowing every year;
bytes of Godot's own Variant encoding of what the host passes the RPC):

| | 1 player | 4 players | 10 players |
|---|---|---|---|
| Base game snapshot, year 99 | 2,456 | 3,848 | 6,632 |
| StalkleHeads snapshot, year 99 | 6,388 | 7,800 | 11,052 |
| of which the market block | 2,316 | 2,336 | 2,804 |
| of which the desk | 472 | 488 | 968 |
| Largest year packet, base / StalkleHeads | 2,772 / 1,584 | 3,804 / 2,296 | 5,868 / 4,360 |
| Welcome history at 99 years, base | 246,388 | 264,492 | 300,108 |
| Welcome history at 99 years, StalkleHeads | 97,368 | 113,892 | 152,736 |
| of which the market's inputs | 66,388 | 64,780 | 68,020 |
| The same history as dictionaries, built and measured | 1,273,920 | 1,283,272 | 1,319,296 |

**Against design §9.2's estimates:**

- **Per year, the market's inputs are about 680 bytes, not 120.** The estimate
  counted thirteen companies and no desk. There are eighteen companies, at the three
  numbers a year the estimate predicted (216 bytes), and the desk's record is 72
  numbers (288 bytes), which the estimate left out of history entirely.
- **The welcome is about 150 KB at the heaviest, not 12 KB**, because most of it is
  the players' part, which the estimate did not count: 85 KB of the ten-player 153
  KB. It is half the base game's own welcome for the same match.
- **The dictionary encoding would have been 1.3 MB, not 400 KB**, past the 512 KB
  Steam limit more than twice over. The estimate's warning was right and its figure
  was low. The packed format is an eighth of it.
- **The snapshot gains 2.3-2.8 KB, as estimated**, but the base payload is 2.5-6.6
  KB, not "well under one", and a StalkleHeads board's twenty rows add about 1.6 KB
  more as dictionaries.

**Not done, because the figures do not ask for it:** capping the welcome's history
(design §9.2's third measure); packing the players' part, which would also change
the base game's history; packing the desk's three small numbers per trader into one,
about 190 bytes a year. **The 512 KB limit** is from Steam's documentation and still
unconfirmed against the SDK headers, which are not in this repository. Worth knowing
beside it: the base game's own ten-player 99-year welcome, measured here for the
first time, is 300 KB.

**Rules out.** Sending a StalkleHeads year's outcome; a second, client-side
implementation of the year; replaying with a client-side RNG (the players' trades
are not reproducible from the seed alone).

### D179 - Each StalkleHeads year records every company as it left the year; the screens read figures from `MarketReadouts`
**2026-11-22 · Accepted**

**The problem.** The Company tab shows five years of earnings, the Market tab the
index year by year, the digest "margin 12% -> 10%". `CompanyState` holds only the
current year. Nothing kept the past.

**The record.** `EarningsYearResult` gains `companies_after` (a copy of every
`CompanyState` at the end of `_settle_prices`, after dividends) and
`index_level_after`. They are written in `_settle_prices`, the half of the year a
client also runs (D178), so **a client builds the same record by replaying the year**
and nothing new travels on the wire. Year 0 has no result; its record is a fresh
`CompanyState` from the profile, which is what year 0 is.

**The readouts.** `src/sim/market_readouts.gd` (`MarketReadouts`, all static) is the
one place a screen gets a derived number: P/E (and "none" for a loss-maker, the bond
and the index), the dividend shown, earnings yield, market share and its change,
expenses, an industry's average P/E, revenue and compound move, the market's P/E,
breadth, bull years, the risk-free rate, each desk strategy's return, short interest,
which traders traded a company, the regime caption ("SLOWING, 2nd year", design §14
q8). `YearDigest` (`src/sim/year_digest.gd`) picks the year in review's outliers.
`PriceLedger.multiple_total()` sums the three multiple lines the ledger shows as one.

**Why in `sim/`.** CLAUDE.md: a node never computes a game rule. A P/E or a market
share is a derived number, so it is derived where it can be tested without a window
(`test_market_readouts.gd`, 30 tests) and where host and client run the same code.

**Cost.** Eighteen `CompanyState` copies per year in memory: about 2 MB for a 99-year
match. Not sent, not saved. The golden hash did not move.

**Rules out.** A node working out a figure from raw state; sending a year's company
records; a second history store beside the year results.

### D180 - A StalkleHeads match replaces the three boards with four tabs; the base screen is untouched
**2026-11-22 · Accepted**

`GameplayScreen` builds `MarketTabs` (`src/ui/screens/stalkleheads/`) **the first time
its state has a market** (`GameState.market != null`), hides `%Boards` and shows
`%MarketSlot`. It is asked once and asked of the state, not the settings: the market
is what the tabs draw from, and a client may draw its first screen before the host's
first snapshot has given it one, so `refresh` asks again until it has (D171's "read
the mode once"). Everything around the boards - the year card, the news strip, the
yeehaw panel, the bottom bar, the loans and the news panel - is the base game's, with
the same handlers: buying through a tab row calls the same `_on_buy_requested`.

The tabs are **EXCHANGE, MARKET, INDUSTRIES, COMPANY**, toggle buttons in one
`ButtonGroup` (design §7.1). Clicking a company anywhere opens it on the Company tab.

**Why the base screen is not changed.** Design §14 q1: the base board keeps its
three panels and no HELD column. A second screen scene was the alternative; it would
have duplicated the top and bottom bars and every handler, which then drift.

**Rules out.** `if mode ==` inside the base board's code; a StalkleHeads-only copy
of the playing screen.

### D181 - Charts are text, and text tables are measured in characters
**2026-11-22 · Accepted** (design §15 N) · *Charts partly superseded by D188: line and
candlestick charts are drawn; the industry chart stays text.*

`TextChart` (`src/ui/text_chart.gd`) draws bar charts as strings from the font's
eighth-block ramp, ` ▁▂▃▄▅▆▇█`: one character an eighth of a cell tall at a time.
Signed charts draw below the axis with `▀`. A chart is a `Label` with the `Chart`
theme variation (line spacing 0, so the blocks touch). **Why:** the game is a
106 x 30 grid of 6 x 12 cells, so a chart made of characters sits on that grid
exactly, takes its color from the theme, and is tested by comparing strings.
A drawn chart would need its own scaling, colors and screenshot tests.

`CellRow` is one line of a text table: labels a whole number of characters wide,
edge to edge (`TightHBox`, separation 0), so two tables built with the same widths
line up to the pixel. A width of 0 takes the rest of the line.

**Rules out.** `draw_line`/`draw_rect` charts; a chart library; tables whose columns
are set in pixels.

### D182 - What the StalkleHeads tabs show, and where
**2026-11-22 · Accepted**

Choices made while building S7 that the design left open:

- **Collapse and sort are the viewer's, not the match's.** They live in
  `ExchangeTab`, never in `GameState`, so they cannot desync and nothing about
  them travels. A sort survives a refresh; it never crosses an industry, so a
  company's P/E is always two lines from its industry's average (design §7.2).
- **The board's right-hand strip** has CASH, NET (and LOAN when there is one),
  the rankings, THE DESK (each strategy's return, best first) and SHORT INTEREST
  (or "none"). Cash and net worth had been on the base board's stats panel, which
  this mode hides.
  *Replaced by the side panel, D183.*
- **One quantity box per row with B and S**, the base game's holdings list folded
  into the board. S is hidden, not removed, when nothing is held, so columns do not
  move. A bankrupt row hides its CHG column and gives the width to "BANKRUPT".
  *S is grayed instead of hidden since D183.*
- **The ledger has six lines and a total**: earnings, multiple (sentiment, regime
  premium and valuation limits summed), industry, this event, last event faded, flow,
  total. Flow is shown because order flow is published (design §15 Q). Every line is
  always present (D125). The total is the board's CHG, which includes the event in
  this mode (D158).
- **The year in review sits inside the base news panel**, above the event, which
  widens to 480 px when it has one. Design §6.3. Showing it as a second pop-up would
  have stacked two dialogs every year.
- **The Company tab names traders** in NPC ACTIVITY and lists investors by name only
  (design §14 q11), as the base game's company panel does, with no share counts.
- **Not built in S7:** the news headlines, whispers and NPC chatter (S8). Captions in
  the tabs explain, they do not have a voice.

**Rules out.** Collapse or sort state in the snapshot; a separate holdings list in
this mode; a second dialog for the digest.

### D183 - After the first play of S7: the side panel, a fixed trade box, and trading from every company
**2026-11-22 · Accepted** (manual steps E, findings)

The owner played E1-E6. Two bugs and a list of requests came back. Each answer below,
and why.

**Bugs.**

- **`<` and `>` on the Company tab walked by id.** They now walk
  `ExchangeTab.board_order()`, every company in group order and, inside a group,
  in the board's current sort. That order is handed to the Company tab on each
  refresh, so the Company tab never learns how the board sorts.
  *Reversed by D184: this was never asked for. Step 49's wording was wrong,
  not the original order.*
- **A long industry name ran into the regime phrase.** The line under the name
  is three cells - ticker (6), industry (20), regime (the rest) - so each part
  has its own room and a clip can only ever cut the regime's end.
- **Two tabs lit at once.** `select_tab` set the new tab's button with
  `set_pressed_no_signal`, which does not make a `ButtonGroup` release the
  others, so opening a company by clicking it left EXCHANGE lit too. Every
  button is now set, on or off.

**The side panel** (`SidePanel`, 26 characters wide): three pages behind
**HOLDINGS**, **RANKINGS** and **DESK** buttons at the right of the tab strip.
HOLDINGS has CASH, NET (and LOAN), then every company you hold by ticker with its
count and a trade box, in board order. RANKINGS is the rankings; DESK is the desk's
strategies and short interest. This replaces D182's fixed right-hand strip.

- **Always open on EXCHANGE**, showing the page last chosen.
- **On the other tabs it starts closed** with the buttons still showing. A button
  opens it on its page; the same button again closes it; changing tab closes it.
  **Why:** the analysis tabs need their width, and the owner asked for exactly
  this.
- **It sits beside the page, not over it**, so it never hides what it is next to.
  Every tab is measured to fit 640 px with it open; the Market tab's right column
  went from 240 to 180 px for that. *Reversed by D184: it lies over the tab.*

**Trading from every company shown on its own**: a board row, a holding, an
industry's member line and the Company tab (which also says "you hold N"). One
`TradeContext`, built by `MarketTabs` each refresh from the screen's two checks,
prepares and checks every box, so all four ask the same questions the host will.
**Why one object:** four places deciding separately whether S is allowed is four
chances to disagree.

**The trade box is fixed**: `TradeBox` is a quantity box six characters wide, then
**B** and **S**, four each. **S is grayed, never hidden**, when nothing is held, so
the box and B never move. **Why not BUY and SELL in full:** with the side panel,
the board row is 18 px short for the longer captions. *Reversed by D184: BUY and
SELL in full, NAME two characters narrower.*

**Smaller choices.**

- **The sorted column heading shows `^` or `v`** and is no longer faint.
- **Tooltips on the financial terms** (`src/ui/term_tips.gd`, one place for every
  definition): column headings, the Market tab's figures, the Company tab's lines,
  the ledger, the side panel. Explanations only, no voice.
- **YoY on the Company tab**: the ledger's first line shows the price move as a
  percentage of the starting price (`MarketReadouts.percent_change`).
- **The year in review** has a line between its sections, and the sentiment is
  written "year N sentiment +X%" with a tooltip. It is next year's sentiment
  (`YearDigest.next_sentiment`).
- **Clicking the year's event in the top strip opens the news panel**, StalkleHeads
  only, long event or short. Before this, with the panel turned off, a short event
  left no way to reach the year in review.
- **"Don't show again" shows the setting.** This reverses D102's "the box is clear
  every time the panel opens". With the panel turned off, the only way to see it
  is to ask for it, and a clear box then reads as though the setting were off.

**Rules out.** A right-hand strip fixed to the board; S appearing and disappearing;
a trade check written inside one tab; tooltip text scattered through the scenes.

### D184 - After the second play of S7: overlays, the company list, wrapped tooltips
**2026-11-22 · Accepted** (manual steps F, findings)

The owner ran section F. F2's other steps, F3, and F4's sorting passed. These are
the changes.

**The side panel lies over the tab.** On MARKET, INDUSTRIES and COMPANY it opens
over the tab's right-hand side, like a window, in a bright frame (`OverlayFrame`:
the theme's bright green, the color of a selected button, around an opaque
panel). D183 put it beside the page instead, which pushed the tab across.
**How:** `MarketTabs`' body is a `MarginContainer`, which lays each child over the
same rectangle. The row of pages comes first, then a layer for the company list,
then a layer for the side panel. Each layer ignores the mouse where it is empty.
**On EXCHANGE** the board keeps a column free for it (`SideSpace`, exactly the
frame's width), so the board is never covered, and the frame shows there too. The
Market tab's right column is back to 240 px.

**The holdings are the base game's own row.** `HoldingRow` is made compact
(`set_compact`): the ticker in place of the name, HELD in place of OWNED, a box and
SELL, no ALL. There is no buy here; the owner asked for sell only. Clicking a
ticker still opens the company. `TradeContext.prepare_holding` and
`check_holding` apply the same sell check as everywhere else.

**`<` and `>` walk the companies in the match's order again**, as built in S7.
D183 made them follow the board's sort. Nobody asked for that: step 49 described
the arrows wrongly, and the owner was reporting what the step said.

**COMPANIES**, a button on the Company tab's title line, opens a list of every
company (`CompanyPicker`). It covers the tab's left-hand side, below the title
line, so the button that opened it can close it. Click a company: the list closes
and the tab shows that company. A tab change closes it too. Columns: SYM, NAME, and
**NPC**, the number of the desk's traders holding or short that company now
(`MarketReadouts.npc_holder_count`), blank for none. **Why that column:** the
owner asked for a way to see which companies have NPC investors, and this answers
it in the list they open anyway.

**NPC ACTIVITY is a table**: TRADER, LAST YEAR (bought, sold, shorted, covered,
held) and NOW (a share count, "short N", or "-"), with headings and tooltips. The
old line put an 18-character name, then the action, then the position, and the
placeholder names ("NPC NAME: short trader 1") ran into the rest. The result
read as "short" over and over.

**HELD N** on the Company tab, matching the board's column, in place of "you hold
N".

**The sort marker goes after the caption**, always: `P/E^`. A right-aligned heading
moves one character left. *Changed by D185: nothing moves.*

**BUY and SELL in full.** `TradeBox` is quantity 5, BUY 5, SELL 6 characters; five
characters still show four digits. NAME on the board went from 18 to 16
characters to make room. It scrolls on hover, and the ticker is beside it.

**Tooltips.** Three problems, three fixes:

- **Unreadable**: the theme had no tooltip style, so Godot's half-transparent
  default showed text through it. `TooltipPanel` is now opaque with the bright
  border, and `TooltipLabel` uses the game's font.
- **Too wide**: Godot's tooltip is one line per newline, so a long sentence
  stretched most of the way across the screen. Every StalkleHeads tooltip passes
  through `TermTips.fit`, which wraps at `TermTips.MAX_CHARS` (36). The owner asked
  for a maximum width, not a fixed one.
- **Far from the pointer**: that followed from the width. Godot flips a tooltip to
  the pointer's other side when it would run off the screen, but one wider than
  the space could only hug the far edge. Narrow ones flip beside the pointer.
  `display/mouse_cursor/tooltip_position_offset` is (0, 6), down from Godot's
  (10, 10), so the tooltip's corner sits under the pointer's arrow.

**Rules out.** A panel or list that squeezes the tab it opens over; a StalkleHeads
copy of the holdings row; tooltips longer than `MAX_CHARS` on the tabs (tested);
the arrows following the board's sort.

### D185 - After the third play of S7: capitals, pinned title, readable headings
**2026-11-22 · Accepted** (manual steps G, findings)

The owner ran section G. It mostly passed; these are the changes.

**Captions and phrases start with a capital.** The owner's rule: a title of
something is capitalized like a title; a phrase or sentence starts with a capital
letter; anything already all capitals (buttons, section headings) stays that way.
It applies to every StalkleHeads screen, not only the year in review where it was
noticed:

- the year in review: "The market", "Market P/E", "Year 3 sentiment", "Year 2",
  "Biggest earnings surprise", "Profit +31%", "Contrarian and value buying";
- the Market tab's captions ("Index level", "Rose this year"), the Company tab's
  ("Revenue", "Earnings yield ...", "Short interest ...", "None", year columns
  "Year 2"), the ledger ("Earnings", "This event", "Total"), the desk's
  strategies, and NPC ACTIVITY's values ("Bought", "Short 239").

`Palette.sentence_case` capitalizes the first letter of text that is built from
lower-case parts. Godot's own `capitalize()` would capitalize every word.
**Not changed:** the mood words `BULL!!!` and `bear...`. They are the original
game's words, shown the same way in the top bar, and the case is part of their
voice.

**The Company tab's title line is pinned.** The tab is a `VBoxContainer`: the
title line (COMPANIES, `<`, the name, `>`), then a `ScrollContainer` with
everything else. So scrolling a long NPC table never hides which company it is
about.

**NPC ACTIVITY has fixed columns**: TRADER 30, LAST YEAR 10, NOW 10 characters,
under a framed heading row. The name column used to take the rest of the line,
which put the action and the holding at the far edge of the tab.

**The company list sorts** by SYM, NAME or NPC. Click a heading to sort by it;
click again to reverse. The mark goes after the caption, and ties stay in the
match's order. `CellRow` gained `set_cell_clickable` and `cell_pressed` for
this.

**The board's headings.** Two problems:

- **Marking a sort moved the caption.** A right-aligned heading now always keeps
  a trailing space, and the mark replaces it: `P/E ` becomes `P/E^`.
- **Nobody could see where a heading's clickable area began.** The captions sit
  at the right of their cells, over right-aligned numbers, so the gap left of a
  caption belongs to that caption's column. To the owner, that gap looked like
  part of the previous heading. Each heading is now drawn as a cell: a faint line
  down its right edge (`HeaderCell`), lit under the mouse (`HeaderCellHover`),
  bright when sorted (`HeaderCellLit`).

**An industry header has no tooltip.** It repeated the industry's name.

**Key personnel**, asked for in the same round, is recorded in
stalkleheads-design.md §14 as not scheduled. It changes the simulation, so the
owner tabled it until the current plan works.

**Rules out.** Lower-case captions on the StalkleHeads screens; a heading that
moves when sorted; a title line that scrolls away.

### D186 - After the fourth play of S7: The Market:, whole descriptions, padded headings
**2026-11-22 · Accepted** (manual steps H, findings)

The owner ran section H. It passed apart from three things.

**"The Market:"** starts the year in review's market line, with a capital and a
colon, as the owner asked.

**A company's description is shown whole.** It was held to two lines and cut with
an ellipsis. The Company tab is the only place a description is shown, so a cut
one could never be read. The label now has no line limit and no trimming; it sits
inside the tab's scroll, so a long one pushes the rest of the tab down. **Rules
out:** a line limit on the description, and a tooltip or MORE link as the way to
read the rest.

**A heading's caption keeps clear of its lines.** D185 drew each board heading as
a cell with a one-pixel line down its right edge, but with no margin, so captions
touched the lines (`|NAME`, `PRICEv|`). `HeaderCell` and `HeaderCellHover` now have
2 pixels of margin left and right. That made `PRICE^` (6 characters plus 4 pixels)
and `HELD ` too wide for their columns, so the columns were rebalanced at the same
total width, which matters because the board has about 4 pixels to spare at 640:

| | PRICE | CHG | DIV | HELD |
|---|---|---|---|---|
| before | 6 | 6 | 6 | 5 |
| after | 7 | 5 | 5 | 6 |

CHG and DIV give a character each: a year's move in price and a dividend are whole
numbers that need at most five. EPS keeps 7 (`-123.45`). A bankrupt row's
BANKRUPT still spans PRICE and CHG, 12 characters either way.

### D187 - After the fifth play of S7: placeholder descriptions, a colored industry chart, no name tooltip
**2026-11-22 · Accepted** (manual steps I, passed)

The owner ran section I and it passed. Three small changes came with it.

**The ten companies the base game does not ship have lorem ipsum descriptions**,
at the owner's request, so the Company tab shows where a description goes. Their
description was always empty because their board definition is built from a
`CompanyProfile` (`EarningsMarket.definition_for`), which had no description field.
It now has one, and `definition_for` copies it across. A base-game company's
description still comes from its stalk resource. The real text is the owner's to
write; this is placeholder, exactly as the base game's lorem ipsum was (D103, on
its descriptions). **Rules out:** inventing descriptions.

**The industry chart's bars are colored**: green above the zero line, red below,
in the board's gain and loss colors (`Palette.BULL`, `Palette.BEAR`). A `Label`
draws in one color, so the chart is now a `RichTextLabel` (`ChartRich`), and
`ChartWidget.coloured_signed` wraps each run of bar characters in a color tag.
The scale, the axis and the year captions stay uncoloured. `TextChart` still
returns plain text, so the charts are still tested by comparing strings
(`chart_text()` returns the plain text). The index chart is unchanged: the index
level is always positive, so it has no sign to color.

**A desk trader's name has no tooltip.** It repeated the name. The longest name is
29 characters and the column is 30, so a name is never cut. NPC thoughts, a stretch
goal for the tooltip, are recorded in stalkleheads-design.md §14.

**Asked, not yet answered:** a line chart for the index, candlestick charts, and
tabs of charts on the Company tab. They are design questions about D181 (charts are
text) and about what price data exists, so they wait for the owner's answer.
*Answered and built in D188.*

### D188 - Drawn charts: the index as a line, and a company's charts
**2026-11-22 · Accepted** (the owner, after section I)

The owner asked whether the index chart should be a line rather than bars,
whether candlestick charts were possible, and for the Company tab's earnings area
to offer charts of a company's performance. Built as proposed and agreed.

**Some charts are now drawn, not written.** D181 made every chart text: eighth
blocks on the character grid. That suits bars, but text cannot draw a line between
two points or a candle's body between two prices. `DrawnChart`
(`src/ui/widgets/drawn_chart.gd`) draws them in `_draw()` with Godot's own
`draw_line`, `draw_polyline` and `draw_rect`: no art and no plugin. It keeps what
mattered about text charts:

- colors and font from the Theme (the `DrawnChart` type), so it looks like
  everything else;
- whole-pixel positions, so one-pixel lines stay sharp on the 640 x 360 picture
  under the CRT effect;
- tested by numbers, not by eye. `ChartGeometry` (`src/ui/chart_geometry.gd`) does
  all the placing - the scale, each year's slot, each candle and bar - as pure
  static functions, and the widget only draws what it decides.

The industry chart stays a text chart (colored in D187). It is signed bars,
which text does well.

**The index is a line.** A level is read for its path, up and down over the years,
not compared bar against bar.

**Candles have no wicks.** A candlestick shows a period's open, high, low and close.
The match has one price per company per year: the open is last year's close, and
there is no high or low within a year. The choices were:

- candles without wicks, honest about the data (**chosen**);
- invented wicks, which would draw numbers that never happened (ruled out);
- prices that move within the year, which changes the simulation and its balance
  (ruled out for a chart).

**The Company tab's earnings area has six views**, chosen with buttons above it:

| Button | Chart |
|---|---|
| TABLE | the five-year earnings table, as before; the default |
| PRICE | candles, one a year from year 1 |
| SALES | revenue and profit, bars side by side |
| MARGIN | margin, a line |
| PER SHARE | earnings and dividend per share, bars side by side |
| P/E | the company's P/E and its industry's average, two lines |

Charts cover the whole match, from year 0 (from year 1 for the price, whose first
candle needs a year before it). The table still shows five years. The view chosen
is kept while stepping between companies. Resting the mouse on a year shows its
figures. The bond and the index are not companies and get no buttons.
(Changed by D403: the bond has TABLE and RATE.)

**Per-share charts are split-adjusted.** A split doubles a company's shares and
halves its price, so an unadjusted price chart would show every split as a crash.
`MarketReadouts.per_share_adjusted` restates a year's price, earnings per share and
dividend on today's share count, as real price charts do. The tooltips and the
table keep the figures as they were, and the table marks the split.

**New readouts.** `MarketReadouts.dividend_in` (a company's dividend in a given
year) and `MarketReadouts.industry_average_pe_in` (an industry's mean P/E at the
end of a given year). Both read history, not the live board, so a client draws the
same charts as the host from what it already has.

**Not built:** a waterfall chart of why the price moved. The ledger beside the
earnings area already lists the latest year's parts as text.

**Rules out.** Invented highs and lows; per-share charts that are not
split-adjusted; a charting library or plugin.

### D189 - The year in review on the Market tab too (a trial)
**2026-11-22 · Accepted as a trial** (the owner, after D188) · **kept by D190, 2026-11-23**

The owner asked whether the year in review, shown in the "Breaking Market News!"
panel when the year turns, could also live on the Market tab, and asked for it to
be tried in a way that is easy to revert. There was no reason against it: the
panel closes and its figures were gone until the next year.

**The Market tab is two halves.** Left: THE MARKET's figures and the index chart,
as before. Right: THIS YEAR'S NEWS (the event), MOOD, BY YEAR, then THE YEAR IN
REVIEW, in a `ScrollContainer` of its own. The tab as a whole no longer scrolls;
only the right half does.

**The same widget, narrow.** `YearDigestPanel.set_narrow()` lays the review out for
half the tab: the market line becomes two (the move and the mood; the P/E and next
year's sentiment), the industries two columns, and each outlier two lines, its
caption above the company and the figure. The news panel's wide layout is
unchanged, and so is the news panel.

**Also changed to fit:**

- the event text no longer reserves six lines, because the right half scrolls;
- the Market tab's figure rows are 12, 7 and 6 characters (were 14, 8 and 6), so
  "BERRY BONDS FROM DIE HARD" fits in the left half.

**Naming.** It stays "THE YEAR IN REVIEW" with "Year N" at the right. It reviews
the year that has just been played, which is the year the top bar shows. "The
previous year" would contradict the top bar.

**How to revert.** This decision is a single commit. `git revert` of that commit
restores the Market tab, the digest panel and these docs as they were.

### D190 - The Market tab's sections are ruled and spaced
**2026-11-23 · Accepted** (manual steps L, findings)

The owner ran section L. The trial (D189) stays; the feedback was that the right
half looked condensed, everything on top of everything else, with no clear
sections.

- **A bright rule between sections** (`SectionRule`, an `HSeparator` variation in
  the theme): between THIS YEAR'S NEWS and MOOD, BY YEAR, and between the mood and
  THE YEAR IN REVIEW. It is the overlay frame's bright green, so it is plainly a
  different thing from the faint lines inside the year in review, which divide
  that panel's own parts. The owner marked one of the two places as a gap rather
  than a rule; both are rules, so the three sections read alike.
- **A gap between the event and its effect**, half a line.
- **Ordinary line spacing instead of tight** in both halves of the tab, and in the
  narrow year in review.

**Rules out.** Section dividers in the faint line color, which the year in review
already uses for its sub-sections.

### D191 - The company list marks what you own
**2026-11-23 · Accepted** (the owner, after section M)

The Company tab's list of companies puts `*` before the name of every company you
hold shares in, and the NAME heading reads **NAME (* OWNED)**, so the mark explains
itself. Every other name has a space in that place, so the names stay in line.
Sorting by name ignores the mark. The list now takes the same `TradeContext` as the
rest of the tabs, which is what knows your holdings.

### D192 - Private messages between players: a relay, outside the game
**2026-11-23 · Accepted** (the owner asked for it as its own piece of work)

Players in a match can send each other private, text-only messages, and write notes
to themselves. **Messages are not part of the game.** They are never in `GameState`,
never touch the seeded random stream, never travel in a snapshot and never change a
number. So nothing here needed the economy's care for determinism, and the S7 screen
work could go on beside it.

**The host is a relay.** A client sends the recipient's id and the text
(`_rpc_send_message`, `any_peer`, `call_remote`, `reliable`) and nothing else. The
host takes the sender from the peer id, as every other request does (D45), checks
the recipient is a player in the match, cleans the text (D193), applies a per-sender
rate limit, and passes it to that one recipient (`_rpc_message`, `authority`). It is
never broadcast; the ALL PLAYERS room (D195), added later the same day, is one
`rpc_id` per recipient rather than a broadcast. The host keeps a copy only when it is the recipient. A message to
an away player has no peer to go to; the sender's own machine refuses it first, with
a reason.

**Each machine keeps its own book** (`MessageBook`, on `GameSession`), in memory
only. One conversation per other player, keyed by their id, both directions in one
list, at most 200 lines. A note is a conversation keyed by your own id and never
leaves the machine. **Known limits, accepted:** a player who rejoins starts with
an empty book, because a new session object is built and nothing is synced (a host
migration no longer loses it: D197); quitting loses it; a rematch clears it on
purpose, because the new match's seats are filled in arrival order and "p1" need
not be the same person.

**Where it is shown: StalkleHeads only, for now.** A fifth tab, MESSAGES, on
`MarketTabs`. The base game's playing screen is a faithful copy of the original's
three boards with no tab strip, and fitting messages in means inventing a panel or
an overlay the original never had; StalkleHeads already has the strip and room on
it. The networking and the book live on `GameSession`, so the base game needs only
a screen to get the feature. Recorded as open in stalkleheads-design.md §14.

**The tab.** Its button carries the rankings' ready-dot look - a 6 x 6 square,
`StatusDot` - gray (`Palette.TEXT_FAINT`, the away color) with nothing unread and
yellow (`Palette.UNREAD`, new) with something unread. On the right, every player
including you, each with the same dot; clicking a name opens the chat, with a
header saying who it is with, the history scrolling above, and a box and SEND
below. Your own name opens notes. **Two chats side by side**: a third replaces
whichever of the two was used less recently (clicked, typed in or sent from). It
stayed simple, so it was built. A chat that is open while the tab is showing is
read as lines arrive.

**`--game=stalkleheads`**, a new launch flag. A local export has no other way to
host a StalkleHeads match without Steam, and the manual test (section O) needs two
copies on one machine.

**Rules out:** messages in `GameState` or the snapshot; a host-side log of other
players' messages; broadcasting; a sender id in the packet.

### D193 - What a message may contain, and how it is shown
**2026-11-23 · Accepted**

Text typed by one player is drawn on another player's screen, so it is untrusted
input. The aim: it can be read, and it can do nothing else.

- **Printable ASCII only** (0x20 to 0x7E). Every key on an ordinary keyboard, so
  old emoticons such as `<(' ')>` survive. Tab, newline and carriage return become
  a space: a message is one paragraph and cannot fake lines of its own. Other
  control characters and DEL are removed. Everything beyond ASCII becomes `?`:
  accented letters, emoji, the bidirectional overrides that reverse how text reads
  (U+202E and friends) and zero-width characters, so nothing can hide or reorder
  text and something visibly stood there. A Godot string cannot hold U+0000 at all
  (it becomes U+FFFD), so a NUL arrives as `?` too. That is not tested: writing
  `char(0)` in a script makes the editor log a Unicode error every time the project
  opens.
- **The recommendation is to keep the ASCII line.** The game's font, Terminus,
  draws little beyond ASCII anyway, so the line costs a reader nothing they could
  have seen, and it removes the whole class of Unicode tricks (direction,
  invisible characters, look-alike letters) without a list to maintain. If accented
  names are wanted later, the place to widen is `MessageRules.clean`, letter by
  letter, with a test for each.
- **Markup is left as text, not stripped,** because nothing that shows a message
  parses it: every line is a plain `Label`, which has no BBCode, no links and no
  meta handling. A `[url]`, a `https://` address or a `\\server\share` path is drawn
  as exactly those characters, and nothing on screen can be clicked to open it -
  so no link and no SMB fetch. Using a `RichTextLabel` with BBCode off would also
  be safe, but would leave a switch to get wrong; having none is simpler to keep
  true, and a test checks there is none on the tab.
- **200 characters at most** (`MessageRules.MAX_LENGTH`), counted after trimming;
  the send box stops at 200 too. A few sentences, without one message filling a
  panel. The cut happens before the character loop, so an enormous packet costs no
  more than a normal one.
- **Rate limits, two of them.** Each machine lets its player send 5 messages per
  10 seconds, and says so in the chat when they hit it. The host passes on at most
  8 per sender per 10 seconds and drops the rest silently. The host's is looser so
  that packets sent seconds apart and arriving together never cost an honest player
  a message; only a modified client reaches it. Notes are not limited.
- **Cleaned twice.** On the host, which is the authority, and again on the
  receiving machine (`MessageBook.record_received`) before anything is shown, so a
  fault or a modified host cannot put raw text on screen. A client also ignores a
  message naming a sender who is not in the match, or naming itself.
- **Only the host relays.** Godot's server relay lets a client address an RPC to
  another client, so `_rpc_send_message` returns at once on anything but the
  server, and a recipient id longer than 8 characters is dropped before it is
  looked up.

The threat list and where each is tested is in architecture.md §5.8.

**Rules out:** emoji and non-English letters, for now; clickable links of any kind;
multi-line messages.

### D194 - The DEV panel can host StalkleHeads
**2026-11-23 · Accepted** (the owner, to test the Messages tab with more than two players)

The DEV panel (debug builds only, top-left of the title screen) gains a button under
Port that names the game HOST will open: **Stalks Stalks Stalks** until clicked,
**StalkleHeads** after, and back again on the next click. `host_requested` now
carries the game, and `Main._on_dev_host_requested` puts it in the match settings.
JOIN is unchanged: a joiner learns the game from the host (D171).

**A button, not a tick box**, because the panel is drawn outside the game's theme
and an unthemed tick box showed no box, only its caption. A button that says the
game is readable without a theme.

**Nothing in the networking changes.** A StalkleHeads match over a direct ENet
connection was already possible (`--game=stalkleheads`, D192) and is what
`test_wire.gd` plays; the lobby takes up to ten players either way.

### D195 - ALL PLAYERS: one room every player can write in
**2026-11-23 · Accepted** (the owner's request and the owner's name for it)

The MESSAGES tab's list starts with **ALL PLAYERS**, a chat whose every message
goes to everybody else in the match. It is listed only when there is anybody else;
a solo game shows notes alone.

**It is a recipient, not a new channel.** `MessageRules.ALL_PLAYERS` (`&"*all"`) is
sent where a player's id would be, through the same `_rpc_send_message`, the same
cleaning and the same rate limits as a private message. It starts with `*`, which
no player id does, so it can never be mistaken for a seat. In a `MessageBook` the
room is one more conversation, keyed by that id; `record_received` takes an
`in_room` flag to put a line there rather than in the sender's private chat, and
`_rpc_message` carries that flag.

**The host fans it out one peer at a time** (`HostSession._route_to_room`): one
`rpc_id` to each present player's peer except the sender's, and into the host's
own book unless the host wrote it. Not `rpc()`: a broadcast would reach the sender
too, and skipping them by name is what makes "not echoed back" true by
construction. The sender keeps their own copy, as with any message. An away player
has no peer and misses what is said while they are gone, which is the same known
limit as a rejoin (D192).

**One room, not groups.** Picking members, naming groups and keeping their lists in
step across machines is far more than was asked for.

**Rules out:** a separate RPC or a separate rate limit for the room; `rpc()` for
it; sending the room to the sender.

### D196 - Blocking is silent and lives only on the blocker's machine
**2026-11-23 · Accepted** (the owner's design: silent, and kept on the client)

A chat with one other player has a button at the right of its header: **BLOCK?**,
and once pressed, **UNBLOCK** - the owner's words, kept as written (two constants
in `ChatPanel`, if they are ever changed). Notes and the ALL PLAYERS room have
nobody to block and show no button.

**Blocking is a set in `MessageBook`, and nothing else.** `record_received` drops
a blocked player's message before it is cleaned or counted, in their private chat
and in the room alike. Blocking also marks their chat read, so nothing of theirs is
left lighting a dot; what they had already said stays. Unblocking does not bring
back what was dropped, because it was never kept.

**Silent, so nothing is sent.** The host is not told and neither is the blocked
player: their sends succeed, the host relays as before, and the message is dropped
on arrival. This is the simplest design that keeps the secret, because there is no
message that could leak it - not a refused send, not a flag in a snapshot. The cost
is the host delivering what will be thrown away, which at 8 messages per 10 seconds
per sender is nothing.

**How a blocked player looks in the list:** grayed (theme type variation
`BlockedName`: `TEXT_FAINT`, the away color) and with "(blocked)" after the name,
as "(away)" is written. The chat header says "Chat with Bob (blocked)". The owner
suggested italics or a strikethrough. Neither is available with this font:
Terminus is drawn from bitmaps, and Godot's synthetic slant (a `FontVariation`
transform) leaves bitmap glyphs upright - it was tried, and a screenshot showed no
slant. A `Button` has no strikethrough. Gray plus the word reads without either.

**Known limit:** blocks last as long as the book. A rejoin or a rematch starts a
new book, and the player is unblocked (a host migration keeps the book: D197). Keeping blocks would mean
saving them on disk keyed by something that outlives a match (a Steam id), which is
more than was asked for.

**Rules out:** telling the host (it would have to keep the secret, and a host is
just another player); refusing a blocked player's send (that would tell them);
blocking the room as a whole.

### D197 - A host migration keeps everybody's messages
**2026-11-23 · Accepted** (reported from play: the new host's history vanished)

**The fault.** The book lived on the session object, and a host migration throws
every session away: the new host builds a `HostSession` from its own copy of the
match, and every other player builds a new `ClientSession` to reach it. Each new
session started with an empty book, so the new host and every client lost their
conversations, though nothing about them was on the departed host's machine.

**The fix: the machine hands its own book to its own next session.**
`Main._begin_migration` keeps the departing session's `MessageBook` beside the
match state it already kept, and `GameSession.adopt_messages` gives it to the
replacement: in `_start_hosting_the_moved_lobby` for the new host, in
`_settle_in_behind_the_new_host` for everybody else. Nothing crosses the wire, so
D192's "each machine keeps its own" still holds. Blocks are in the book (D196),
so they carry over too. It is adopted before the screen is built, because a
screen keeps the book it was handed.

**Only for the same seat in the same match.** The book is keyed by player id. A
taken-over match keeps every id; a client is handed the book only when the seat
it got back is the one it had. A lobby re-hosted before the match began has had
no MESSAGES tab, so nothing is handed over.

**Still lost, as before:** the departed host's own book, when they come back -
they start a new game process or a new session, and there is nothing on their
machine to hand over - and anything that arrived between a client reconnecting and
the handover, a moment with nothing to show it.

**Tested** in `test_host_migration.gd`: a taken-over host keeps an adopted book,
lines and blocks, and what is relayed to it afterwards lands in that book. The
`Main` plumbing needs Steam: manual-testing.md section R.

### D198 - The cursor stays in the message box after sending
**2026-11-23 · Accepted** (the owner, to send several messages without clicking)

Pressing **Enter** sends and leaves the cursor in the box:
`keep_editing_on_text_submit` on the `LineEdit` in `chat_panel.tscn`. Without it,
Godot ends editing on Enter and the box has to be clicked again. Clicking **SEND**
does the same: SEND takes no focus (`focus_mode` none), but clicking it still ends
the box's editing, so `_on_send_button_pressed` calls `grab_focus()` and `edit()`
on the box after sending. It happens whether the send went or was refused; a
refusal keeps the text, which is then ready to correct.

### D199 - StalkleHeads news lives in one folder of news books
**2026-11-23 · Accepted** (phase S8)

Every news line except special events is a sub-resource inside a `NewsBook`
(`src/data/news_book.gd`), and `ContentLibrary.load_fundamentals` loads **every**
`.tres` in `src/data/news/`. The game ships seven books: `market.tres` (the market
headlines, the earnings commentary for any company, the whispers) and one per
industry holding that industry's reports. A line says what it is about in its own
fields (`industry_id`, `company_id`, `subject`, `npc_id`), so which file it sits in
changes nothing.

**Why not D29's bundling**, which design §8.3 proposed (company-scoped lines on the
company's own resource): the company profiles hold balance numbers, and the news is
words. Keeping words in one folder means the owner can rewrite them without opening
a file that also holds a payout ratio, and a search of one folder finds every line
still to write. The one exception is a trader's own chatter, which S4 already put
on the trader's file (`chatter_bought` and so on); `NewsContent.build` turns those
into `NpcChatter` lines so the selector has one kind to handle.

**Six resource types**, one per category, as §8.1 asks: `MarketHeadline`,
`IndustryReport`, `EarningsCommentary`, `Whisper`, `NpcChatter`, and the existing
`SpecialEventDefinition`. Their conditions are enums in `NewsBands`, with `ANY`
first, so a field a file never mentions means `ANY`.

**Rules out:** news in the company or industry files; a single file of every line
(merge conflicts and an unreadable Inspector); player-authored JSON (D119).

### D200 - The news is chosen from the history, on every peer, with its own generator
**2026-11-23 · Accepted** (phase S8)

`NewsSelector.news_for(state, year)` is a pure function of the match's history and
the news content. Every peer works it out for itself the first time a screen asks
and keeps it on that year's `EarningsYearResult.news`. **Nothing about the news is
sent**, and the snapshot and the year record are unchanged.

**Its own generator.** Each year's draws come from a `RandomNumberGenerator` seeded
with a hash of the year's own draws - its number, the squeeze roll, the industry
rolls and the companies' growth rolls, which every peer receives for the year
anyway (D178). So the host, every client, a rejoiner who replayed the history and a
host that took the match over all draw the same lines, and the match's own
generator is never touched: **choosing the news cannot move a price.**
`test_news.gd` proves both: a client's and a promoted host's news equal the host's
over thirty years, and a match whose news is read every year is identical, field
for field, to one whose news is never read. The golden hash is untouched because
the base game reads none of this.

**The bag, kept in the history.** §8.2 asks for `EventPool`'s bag: draw without
replacement, refill when empty. `EventPool` keeps its bags in the market and sends
them (D177). The news does the same thing without state: among the lines that match
a slot, only those drawn the fewest times so far in the match are eligible, and one
of them is picked. For a fixed set of lines that is exactly a bag - each comes round
once per cycle, in a random order - and it also behaves sensibly when the matching
set changes from year to year, which a slot's does. The counts are read from the
earlier years' news, so a year's news depends on every year before it, and
`news_for` works out any missing earlier year first.

**A specific line beats a general one.** For each slot, lines written for this exact
industry, company or trader are drawn from if there are any; otherwise the general
ones (empty id, or for chatter, the trader's strategy).

**Not in the content fingerprint.** `EarningsMarket.content_key` still covers only
what the wire indexes by position. Two machines with different news files would
show different words in an otherwise identical match; that is a content mismatch
like any other, and refusing the match over it would be out of proportion.

**Rules out:** drawing news from the match's generator (it would shift every later
draw and so every later price); keeping news bags in `EarningsMarket` and sending
them (more wire and more to keep in step, for nothing); sending the chosen lines
(the client can work them out); a generic line when nothing matches (§8.2 rule 3).

### D201 - A whisper is drawn when it can be true, then rolls for honesty
**2026-11-23 · Superseded by D205 the same day** (phase S8)

*Manual section S found these whispers read as a company spotlight: they stated what
was already true. D205 replaces the model; this entry is kept for the record.*

Design §8.1 gives each whisper a `truth_chance_percent` and says that is what makes
whispers a skill. How that works:

1. A whisper is **in play** this year when its trigger holds for at least one
   subject it may name: any living company (any industry, for `SECTOR_RUN`), or only
   its `subject` when that is set.
2. Up to `WHISPERS_PER_YEAR` (2) are drawn from those in play, through the bag
   (D200), each at most once a year.
3. Each rolls 1-100 against its truth chance. **Honest:** it names a subject the
   trigger holds for. **A lie:** it names one the trigger does not hold for. If
   there is no such subject - every company qualifies, or the whisper is tied to one
   subject - nothing is shown in that slot.

So the share of shown whispers that are true is the truth chance (a little more,
because a lie sometimes has nothing to name), whatever the market is doing. The
alternative - roll first, then look for a subject - would show far more lies in a
quiet market than a busy one, and the number on the file would mean nothing a
player could learn.

**A whisper tied to one subject never lies**, because a lie needs something else to
name. When its roll says lie it stays quiet. The authoring guide says so: leave
`subject` empty for a rumor that can mislead.

**What the triggers read** (`NewsSelector.trigger_holds`): `HIGH_SHORT_INTEREST` is
the year's `short_interest_flagged`, the desk as the year began, because that is in
the year's record on every peer, whereas the live desk changes at the year's end.
The others read `companies_after` and `industry_performance` (D179).

**Rules out:** whispers that are always true (a free hint); revealing which are
true; a roll from the match's generator.

### D202 - Where the news bands' edges are
**2026-11-23 · Accepted** (phase S8) · *the trigger edges (PE gap, SECTOR_RUN,
THIRD_GROWTH_YEAR, NEAR_SPLIT, NEAR_FAILURE) are superseded by D205, which has no
triggers; the move and surprise bands stand, and whispers use the surprise bands*

- **Move** (headline: the index's move; report: the industry's performance): CRASH
  at -15% or below, DOWN below -3%, FLAT from -3% to +3% inclusive, UP below +15%,
  SURGE at +15% or above. §8.1's numbers; the inclusive edges are this entry's.
- **Surprise** (earnings commentary): the company's revenue growth against what its
  regime leads one to expect, in points: within 3 is AS_EXPECTED, 3 to 8 is BETTER
  or WORSE, 8 or more is MUCH so. **What is expected** is the middle of the regime's
  growth band put through the same long-match damping and payout retention the
  company's real growth goes through, with no industry effect
  (`NewsSelector.expected_growth`). §8.1 said "against the regime's midpoint"; the
  bare midpoint made a long match, whose growth is damped, "much worse than
  expected" nearly every year. So the surprise is the growth roll's luck plus the
  industry's year, which is what a player would call a surprise.
- **NEAR_SPLIT**: a price above 260. §8.1's 130 was written for the base game's split
  at 150; this mode splits above 300 (D134), so it is the same distance from the
  line.
- **PE gap**: more than 20% above or below the industry's average P/E that year;
  **SECTOR_RUN**: an industry's performance the same sign three years running;
  **THIRD_GROWTH_YEAR**: GROWTH for three years counting the year it was entered;
  **NEAR_FAILURE**: DISTRESS with a price under 20. All §8.1's.

`standing_band` (§8.1) is not built: none of the six categories lists it as a
condition. It can be added beside the others when a category needs it.

### D203 - Where the news shows
**2026-11-23 · Accepted** (phase S8) · *whispers amended by D206*

Into the room S7 left for it (design §7):

| Line | Where |
|---|---|
| Market headline | Market tab, THIS YEAR'S NEWS, above the event |
| Whispers | Market tab, a WHISPERS section at the top of the right half; and on the Company tab of the company a whisper names |
| Industry report | Industries tab, a NEWS heading under the selected industry's members |
| Earnings commentary | Company tab, a NEWS section above INVESTORS |
| NPC chatter | Company tab, faint, under each trader's line in NPC ACTIVITY; and a CHATTER list at the bottom of the side panel's DESK page |

**Empty means absent.** A section with nothing chosen hides with its heading, so a
sparsely written category leaves no empty box (§8.2 rule 3). Headings and tooltips
are explanation and carry no voice, except the WHISPERS tooltip, whose words ("Whispers
from the Avenue...") the owner gave after manual section S on 2026-11-23.

**Not in the year in review.** The design's digest sketch had a headline and a
whisper. The narrow review sits right under the headline and whispers on the Market
tab, so repeating them there would show each line twice; the wide one in the news
panel already has the year's event. Not in the base game's news panel either, which
is shared.

**Not built:** key personnel (design §14, not scheduled); special events for the
eight companies the base game does not ship (they would need flavor text and price
changes, which are the owner's words and S9's balance); messages from NPCs.

**Rules out:** a placeholder or "no news" line in an empty slot; news on the
Exchange tab, which is the board.

### D204 - The S8 roster audit: the content S1 and S4 wrote is complete
**2026-11-23 · Accepted** (phase S8)

S8's first job was to fill the roster, the industries and the traders to the
design. Audited against design §3.2.3, §3.2.4 and §5.1, nothing was missing:

- **18 companies, three in each of six industries**, every one with the §3.2.4
  profile to the digit (opening earnings per share, quality, industry beta,
  payout). The five placeholders carry `TRNA`, `TRNB`, `CONA`, `TECA`, `FODA`.
- **6 industries** with the owner's display names.
- **24 traders**, three per strategy, 8,000 cash and conviction 45 each, names and
  five chatter lines as placeholders (`NPC NAME: value trader 1`).

**One thing for the owner, not changed here:** the five companies that are named
but new to this mode (Landlords United, Video Chrome, Meowly, Chichen Pizza,
Farms+) were given tickers in the placeholder style by S1 - `FINA`, `TECB`, `TECC`,
`FODB`, `FODC` - though §3.2.3 lists only the five placeholder companies' tickers
as temporary. A ticker is a name, so it is the owner's to choose; until then these
stand.

**The validator** gained what §8.2 listed and S1/S4 did not already check: the
transition matrix's rows sum to 100, every news line's ids and bands resolve, and a
warning when a strategy has no trader.

**Rules out:** rebuilding content that already matched the design.

### D205 - Whispers foreshadow next year, from next year's draws kept a year early
**2026-11-23 · Accepted** (after manual section S) · **supersedes D201** and D202's trigger edges

*Amended by D252 (2026-11-28):* each source has a fixed name, shown with its
rating. (D250's hidden, drifting ratings were reversed by D252.)

*Amended by D249 (2026-11-28):* a whisper's truth is no longer growth against
expectations but how next year moves - a company's change in value, an industry's
whole performance. The kept draws, the sources and their odds below are unchanged.

Manual section S found that D201's whispers stated facts about the year just played
("third growth year", "margin slipping"), which a player could check on the Company
tab. The owner wanted them to be the traders' gossip mill: **a hint about next year,
against what everyone expects, from a source of known reliability**
(stalkleheads-design.md §8.4).

**How a whisper can know next year.** A StalkleHeads year's earnings take one swing
per industry and two draws per living company (the regime, then the growth roll from
the new regime's band). Nothing a player does reaches them. So
`EarningsYearResolver` now makes them **a year early**: at the end of each year,
after the desk (new step 14), and once at match start (`YearPipeline.open_match`,
called by `LocalSession.build_authority`). They are kept in
`EarningsMarket.next_draws` (`KeptDraws`) and the next year uses them instead of
drawing. A market nobody opened (a test, the balance tool) draws them at the start
of its first year. After the last year nothing is drawn.

- **The odds are unchanged.** Every draw comes from the same distribution as before,
  only sooner - and **in the same place in the match's stream**. Drawing next
  year's swings and earnings at the very end of a year is the same position as
  drawing them at the start of the next, because nothing draws in between (players'
  trades draw nothing), and year 1's are drawn at match start, before anything
  else. So **every seed plays exactly the match it played before**; only when the
  numbers are drawn has moved. The one change is that nothing is drawn after the
  last year. The base game draws none of this, so the golden hash does not move.
- **The balance tool's regime lever** now overrides `draw_company_earnings`, which
  returns the regime and growth roll rather than applying them; the same two draws.
- **On the wire**, the kept draws travel in the snapshot (`MarketSync`, block
  `next`), so every peer chooses the same whispers and a promoted host goes on with
  the departed host's draws. This exposes nothing new: the snapshot already carries
  the match generator's state for host migration, from which a modified client
  could work out next year anyway. The year record is unchanged; a year already
  played has its draws in its record.

**What a whisper is about.** One company or one industry, and next year's
**outcome against expectations** in the earnings commentary's five surprise bands:

- **A company:** its own growth from next year's growth roll, damped and retained
  exactly as `CompanyState.move_accounts` does (now `CompanyState.own_growth`),
  against what **this** year's regime leads one to expect. A regime change shows up
  as a surprise. The industry's part of its growth is left out: a company's whisper
  is about the company.
- **An industry** (the owner asked for these too, for rumors like new regulation):
  next year's swing, the part of its performance nobody can see coming. The
  carried-over trend and the market's lean are in plain view already.

**Sources** (`WhisperRules`). Each whisper is from one of five sources, rolled
evenly: Rock Solid, Credible, Hit-or-miss, Questionable, Gossip (the owner's names).
The source decides how far the outcome it tells is from the truth:

| Source | True band | One band off | Two or more off |
|---|---|---|---|
| Rock Solid | 85% | 15% | 0% |
| Credible | 60% | 35% | 5% |
| Hit-or-miss | 40% | 35% | 25% |
| Questionable | 30% | 35% | 35% |
| Gossip | 20% | 30% | 50% |

One band off goes either way evenly, or the only way there is at an end; two or more
off picks evenly among the bands that far away. *Changed by D253 (2026-11-29): 65/40/30/20/10 true, Rock Solid 35% one band off. Since D304 a source's word, and so its odds, can move during a match.* The **line** shown is one written for
the outcome the source told (`Whisper.outcome`), so a line always speaks with
conviction and the source says how far to trust it.

**How many.** *(Amended by D245: one shared whisper and one per player.)* Two a round, about two different subjects picked evenly from every
industry and every company still trading, so that a whisper appearing at all says
nothing. A round is heard at the end of every year but the last, from year 1 on
(none in year 0: D207). Chosen by `NewsSelector.whispers_for` with its own generator, seeded from the
draws it is about, never the match's (D200); the bag counts earlier rounds' lines;
a line written for one subject beats a general one; with no line for the told
outcome, that whisper is not heard. Rounds are cached on
`EarningsMarket.whisper_rounds` and never sent.

**Measured.** The balance tool's 4,000-seed default run after the change matches
D172's to every figure (LOWPE 27.7%, TREND 23.9%, six contenders, P3 0.64, splits
1.64, bankruptcies 0.59, bull years 55.5%, squeezes 1.16, flagged 47.8%), and every
seeded StalkleHeads test passed unchanged: the same seed, the same match.

**Rules out:** a whisper that causes its own result (it would nudge the economy to
make rumors come true, and change the odds); sending the chosen whispers (every peer
can work them out); a truth chance on each line (the source now carries it); hiding
the draws from clients (the generator's state already travels).

### D206 - Where whispers show, and their history
**2026-11-23 · Accepted** (after manual section S) · **amends D203**

- **Market tab, WHISPERS:** the latest round, each whisper's source in a faint
  column before its words (`WhisperRow`). Not shown in year 0 (D207): the first
  round is heard at the end of year 1.
- **VIEW HISTORY**, under the whispers (the owner's mockup): every round so far
  opens over the right half of the Market tab, newest first, headed ABOUT YEAR N,
  each whisper with its source and, once its year has been played, **what really
  came of it** ("Outcome: better than expected"), or "Outcome: not known yet".
  CLOSE shuts it, and so does leaving the tab, so the tab always opens on the
  current whispers. The owner offered CURRENT/HISTORY tabs as the lighter
  alternative; the panel was the first choice and fit.
- **Company tab, NEWS:** the current whispers about the company **or its industry**,
  with their sources, after the earnings commentary.
- The outcome is never shown before its year is played: it is next year's earnings.
- The WHISPERS heading's tooltip is the owner's words (D203).

### D207 - No whispers before the end of year 1
**2026-11-23 · Accepted** (found in manual section T) · **amends D205, D206**

As first built, a round of whispers was heard at the match's start, in year 0, about
year 1. The owner found it in play: nobody can buy or sell in year 0, and a whisper
is only worth anything if a player can act on it before the year it foretells. By
the time year 1's trading opens, year 1 is the year being played, and its whisper
also sat in the history as ABOUT YEAR 1.

So the first round is heard at the end of year 1, about year 2
(`NewsSelector.FIRST_WHISPER_YEAR`). `whispers_for` returns null for year 0, the
history starts at year 1, and the Market tab shows no WHISPERS heading and no VIEW
HISTORY in year 0. A five-year match has rounds after years 1 to 4.

`YearPipeline.open_match` still draws year 1's numbers at match start. No whisper
reads them now, but keeping it means a match holds next year's draws from its first
snapshot on, as it does every later year, and it is the same place in the random
stream either way, so no seed changes.

**Rules out:** a year-0 round (it cannot be acted on); dropping the year-1 draws at
match start (it would leave year 0 the one year without kept draws, for nothing).

### D208 - Exchange clicks, the industry chart and the whisper heading
**2026-11-27 · Accepted** (the owner's news notes, after manual section U)

- **Only a row's ticker and name open the Company tab.** Clicking anywhere on an
  Exchange row used to open it, so a missed click on BUY or a share count took the
  player away from the board. `CompanyRow.opens_company_at` is the test; the rest of
  the row does nothing.
- *(Superseded by D218: a text chart again, bars of a fixed width growing to the
  right.)* **The Industries tab's BY YEAR chart shows the latest years that fit**, every bar
  with its year under it (`DrawnChart.show_signed_bars`, `ChartGeometry.slots_that_fit`).
  It used to be a text chart 22 cells wide, so a long match lost its early years
  at a fixed point whatever the window. A wide window shows the whole match; a narrow one
  drops the oldest years first, because the latest are what a player trades on. Bars
  are colored by sign, gain or loss.
- **WHISPERS FROM THE AVENUE** is the whisper heading, on the Market tab and the
  Company tab. The owner's words.

**Rules out:** a whole-row click target on the Exchange; a scrolling chart (it would
hide the latest year behind a scroll position).

### D209 - Market news replaces the headline and the special events
**2026-11-27 · Accepted** · **supersedes** the StalkleHeads half of D154 and D165's
squeeze-as-event · **amends** D199

The base game's special events and S8's market headline said overlapping things in
two places: a headline about the market, and a special event about one stalk. In
StalkleHeads they are now one thing, **market news** (`MarketNews`, in a `NewsBook`):

- a **headline**, the owner's words;
- optional **event text** under it, which may name its company with `{company}`;
- an optional **effect**: a company **or** an industry, and an amount in dollars. An
  industry effect gives the **same** amount to every living member, not a share of it
  (the owner's answer).

It is drawn once a year by the host, as the special event was, **from last year's
mood and last year's index move** (`MarketNewsRules.draw`; the mood half is D154's
rule, kept). (*Superseded by D301: from this year's mood and move as they stand
without the news.*) Like every news bag, the lines drawn fewest times come first, so no line
repeats until every line that fits has had a turn. A line whose target is dead is
not drawn. It travels **by id** beside the year's inputs (`MarketSync`), and a client
that does not have that id refuses the snapshot as a mismatch.

The amount enters the price exactly where a special event's did: as the year's event
term of the price identity, on the ledger's event line, carried and faded the same
way. So nothing in the price path changed.

**The owner's twelve headlines moved over** (`src/data/news/market.tres`): the
"MARKET HEADLINE:" prefix dropped, the event text empty, the amount 0, the mood and
move kept (now read as last year's). `mkt_bull_flat_2` is a bull line, as the owner
fixed it.

**The base game is untouched.** Its special events, `EventPool` and bags are as
they were, and the golden history hash does not move. StalkleHeads no longer builds
an `EventPool` and no longer keeps event bags on the market (D177's bags are gone
from the snapshot; the history holds what was drawn).

**Consequence: every StalkleHeads seed plays a different match from before.** The
special event no longer draws from the RNG; the market news does.

**Rules out:** keeping special events in StalkleHeads alongside market news (two
things for one slot); an industry effect split between members (a big industry
would feel a headline less).

### D210 - Prerequisites: `requires`
**2026-11-27 · Accepted** · partly replaced by D347: a follower now plays once per
showing of what it requires, never as an ordinary line, and a start waits for its
story to end

Every kind of news line has a `requires` list of other news line ids. A line may be
shown only once **every** id it requires has been shown **in an earlier year** - not
the same year, so a follow-up never sits beside its cause. Ids from any kind of news
count, so a company line can follow a market headline or a whisper.

**A follow-up comes first.** Among the lines that fit a slot, one that requires
something, may now be shown, and **has never been shown itself** is drawn ahead of
every other. Once shown it is an ordinary line in the bag. Without that last
condition a follow-up, once eligible, would be drawn every year from then on.

What has been shown is worked out from the history, not stored
(`NewsSelector.shown_through`): the year news, the market news and the whisper
rounds of every year up to the one before. The host's resolver works it out only
when some market news line has a `requires`, so content without any costs nothing.

The validator refuses an id that is not a news line and a line that requires itself.

**Rules out:** signals or stored "was drawn" flags (the history already says it, and
a stored flag would be one more thing to send); same-year follow-ups.

### D211 - Company news: EARNINGS and IN THE NEWS, and the base events ported
**2026-11-27 · Accepted**

The Company tab's NEWS section now reads, top to bottom:

1. **EARNINGS** - an automated line, "Distress. Much worse than expected.": the
   company's regime, then how its revenue growth compared with what that regime led
   one to expect (the same surprise band the commentary is chosen by). The earnings
   commentary, the owner's words, sits under it. The line is worked out, not
   written, so it shows even where no commentary is written.
2. **IN THE NEWS** - one `CompanyNews` line per company per year, chosen by the
   company's **own price move** that year, in the five move bands (CRASH to SURGE).
3. **WHISPERS FROM THE AVENUE** - the whispers about the company or its industry.

**Every base-game special event of a StalkleHeads company is its company news**
(`src/data/news/companies.tres`, ids `cnews_<event id>`), 80 lines for eight
companies, the words as written. Each company's five bear events go to CRASH,
CRASH, DOWN, DOWN, FLAT by size, the biggest fall first; its five bull events to
SURGE, SURGE, UP, UP, FLAT. So each band has two lines per company: spread evenly,
as the owner asked, with FLAT taking one of each. Five general placeholders, one
per band, cover the other ten companies.

**Rules out:** keeping the events' price changes (company news has no effect; only
market news moves a price, D209).

### D212 - The industry report
**2026-11-27 · Accepted**

The Industries tab's NEWS heading is now **FROM THE HEADLINES**, over the industry's
existing headline line. Under it, a new automated **INDUSTRY REPORT** of two lines:

- **The year** (`IndustryYearLine`): chosen by the industry's own move band that
  year, by how its roll compared with what was expected (the surprise band of the
  roll against 0), and optionally by **last year's** move band, so a line can say
  "a second bad year".
- **The outlook** (`IndustryOutlookLine`): chosen by the band of the industry's
  expected move next year, `IndustryState.performance_after` with a roll of 0 and
  this year's sentiment - what the model expects with no surprise.

"Industry mood" in the owner's notes means the industry's own move band; an
industry has no mood of its own. The shipped lines are plain factual placeholders
("INDUSTRY REPORT: {industry}, crash, much worse than expected"); the owner writes
the real ones.

**Rules out:** an outlook that reads next year's draws (that is what whispers are
for, D205; the outlook must be what anyone could work out).

### D213 - The short squeeze is a meme stock
**2026-11-27 · Accepted** · **supersedes** D165's +25 event · **size amended by D233** (4% a point)

As shipped in S4 the squeeze was a +25 special event. It is now modeled on a meme
stock (the owner pointed at GameStop, January 2021):

- **When:** as before, a 25% chance in a year when some company is FLAGGED (short
  interest at least 10% of its shares), on the most shorted one.
- **How big:** 5% of the price for every point of short interest, capped at 150%
  (`ShortInterestRules.spike_for`). 20% short is a 100% jump.
- **No loss that year:** whatever the rest of the year would have taken off the
  price is added back, so a squeezed price never falls in its squeeze year.
- **How long:** a hold roll of 1 to 3 years, drawn every year so the stream does not
  depend on whether a squeeze fired. The SHORT traders buy back **in equal parts**
  over the hold (`cover_now`), and stop shorting a squeezed company. **The year
  after short interest reaches 0, the whole lift comes off** in one go, on the
  ledger's own `squeeze` line, and THIS YEAR'S NEWS says "Short squeeze over".
- **It is not hidden.** The desk's short interest list and the Company tab show the
  percent, with **FLAGGED** while a squeeze can fire and **SQUEEZED** while one is
  in the price. A player watching the percent fall knows the crash is coming.
- **Its own item** in THIS YEAR'S NEWS, beside the market news, which still draws.

The lift is kept on the company (`squeeze_premium`, `squeeze_years_left`), added on
top of the price identity, halved by a split, and sent in the snapshot. The squeeze
template's `price_change` is no longer read; only its words are.

**Rules out:** a squeeze that fades a little each year (the owner wanted the crash);
a squeeze that can lose money in its own year; a fixed size (a barely flagged company
and a 40%-shorted one would jump alike).

### D214 - Squeeze and crash whispers
**2026-11-27 · Accepted** (the owner chose option 3 for the crash)

Two new kinds of whisper (`NewsBands.Subject` SQUEEZE and CRASH), each always from a
**Questionable** source, and taking **one of the two** whisper slots, not a third
(*amended by D218: it now comes on top of the two; by D219: the crash whisper only
in the squeeze's last year, from a Rock Solid source; by D220: Questionable again, heard
as often as the end is likely*):

- **A squeeze whisper** when some company is flagged at the end of the year: about
  the most shorted one. A squeeze is never certain, so the source is never better
  than Questionable.
- **A crash whisper** ("the party's over") when a company is squeezed at the end of
  the year, in place of a squeeze whisper.

Neither foretells an outcome band, so the history says "Outcome: it happened" or
"Outcome: it did not happen" (`NewsSelector.squeeze_whisper_came_true`): for a
squeeze, whether that company was squeezed next year; for a crash, whether its lift
came off next year. The ordinary whisper is about some other subject.

**Rules out:** a third whisper slot; a Rock Solid squeeze whisper (it would make the
25% roll look certain).

### D215 - The EARNINGS and INDUSTRY REPORT are written by code
**2026-11-27 · Accepted** (the owner: "Yes, build it") · **supersedes** the line
lists of D211's EARNINGS and D212, and the earnings commentary of D199

The owner asked for both reports to be **automated**. D211 and D212 built them as
news lines: 25 earnings commentary lines, 25 industry year lines and 5 outlooks in
`market.tres`, chosen by conditions, all placeholders waiting to be written. That
was a mistake: a report worked out wholly from the numbers needs no lines, and the
commentary repeated the EARNINGS line above it word for word.

Now `ReportWriter` (`src/sim/report_writer.gd`) writes both, each year, from the
numbers alone, and `NewsSelector` stores them on `YearNews` (`earnings`,
`industry_years`, `industry_outlooks`):

- **EARNINGS**, one per company that had an earnings season: "Mafia HUD Scam's
  revenue fell 14%, far worse than expected. The company is in distress." The
  revenue change rounded to a whole percent ("held steady" at 0); the surprise band
  against what the regime led one to expect (unchanged from D211); the regime as
  "The company is growing / steady / in decline / in distress" or "Growth is
  slowing".
- **INDUSTRY REPORT**, one per industry: "Energy fell again, worse than expected.
  Expected to rise next year." Its move band as crashed / fell / held steady / rose
  / surged; "again" when last year's band went the same way (a crash and a fall
  both count as down), never in year 1; the surprise band of its roll; the outlook
  band of D212.

Past tense throughout, so every industry name reads right whether it is singular
("Energy fell") or plural ("Consumer Goods fell").

`IndustryYearLine`, `IndustryOutlookLine` and `EarningsCommentary` are deleted, with
their lists in `NewsBook` and `NewsContent`, their validator checks and the 55
placeholder lines. Nothing hand-written was lost: none had been written. The
reports draw nothing from the news bag, so the other lines a year shows may differ
from before for the same seed; no price does.

The wording is explanation, not tone, which is why code may write it. The owner's
own words belong in the news lines.

**Rules out:** content lines for anything worked out from the numbers; an earnings
commentary slot beside the EARNINGS report.


### D216 - GPLv3 with a Steamworks linking exception; name, logo and audio excluded

The repository went public on 2026-11-27 and is licensed **GPL version 3 or
later**, with an additional permission under section 7 to link with Valve's
Steamworks libraries. `LICENSE` is the unmodified GPL text, so GitHub recognizes
it; the exception, the exclusions and the third-party table are in `NOTICE.md`.

**Why the exception.** The game links `steam_api64.dll`, which is proprietary.
Plain GPL binds everybody but the copyright holder, so without it nobody could
legally distribute a Steam-enabled build of a fork, and once anybody else
contributed code the owner would need their permission to keep shipping on Steam.
The exception is the standard wording used by GPL games on Steam and permits that
one combination only.

**Why the exclusions.** The GPL grants no trademark rights, so the name and the
Glacial Lake Studios logo are stated as not licensed. The sound effects in
`assets/audio/` have no recorded origin and so cannot be licensed by this project
at all; the Wilhelm scream in particular is commonly treated as Warner Bros.
material. Until each has a recorded source, they are excluded.

**Same day:** the owner's Windows username was removed from three docs and the
owner's handles from the tests' player names (now "Ada" and "Bea"). They remain in
git history, which was judged not worth rewriting for.

**Rules out:** relicensing contributed code without contributors' consent;
treating anything in `assets/audio/` as free to reuse.


### D217 - Seven screams in turn instead of one Wilhelm scream

A bankruptcy year still plays breaking glass and a scream together, once per
year. The scream is now the next of seven in `AudioService.SCREAMS`, in a fixed
order and round again, instead of the single `wilhelm-scream.mp3`, which had
no recorded source and was removed on 2026-11-27.

- **Five are Wilhelm screams** cut from one 39-second archival reel uploaded to
  Freesound by Craig Smith and marked CC0. The owner chose to use it knowing
  the caveat recorded in `NOTICE.md`: it is a copy of studio effects, so the
  CC0 mark may not cover the original studio's rights. If that is ever raised,
  the five files are the only thing to replace.
- **Two come from Sonniss GDC bundles** (2016 and 2020), whose license allows
  use and distribution in a game without attribution.

**Why in turn and not at random.** Turns guarantee no scream follows itself
and every one is heard within seven bankrupt years; random would need an RNG,
and CLAUDE.md wants randomness injected and seeded, which is out of proportion
for a sound. Each player's game keeps its own count, so two players may hear
different screams for the same year. That is presentation, not state.

**How the files were made** (scripts not kept; the steps are what matter):
each Wilhelm cut starts 50 ms before the scream and runs 300 ms past it so the
echo dies away, because the first cuts stopped while the echo was still about
-40 dB and that was heard as a click. Fades are cosine-shaped: 5 ms in, 200 ms
out, 300 ms out for the female scream, which is one sustained note and has to
be faded mid-scream to be short. DC offset is removed. Every clip's loudest
300 ms is brought to the same RMS. They are 16-bit mono WAV.

That shared level was first set at -11.3 dBFS, which was nearly 30 dB louder
than every other effect and painful in play. **D221 corrects it, leveling every sound to the volume preview.**

**Rules out:** relicensing any scream under the project's code license.

### D218 - The industry chart as text again, and squeeze whispers on top of the two
**2026-11-27 · Accepted** (the owner, after manual section V) · **supersedes** D208's
industry chart · **amends** D214

- **The Industries tab's BY YEAR chart is a text chart again** (`ChartWidget`,
  `TextChart.signed_bars`), with the dashed axis and block bars it had before D208.
  The owner preferred that look. **Every bar keeps its width** (two cells and a
  gap) whatever the year: year 1 is one bar at the left, and the chart grows to the
  right. Once the bars reach the right edge of the chart's half of the tab, the
  oldest year is dropped for each new one. D208's drawn chart spread however many
  years there were across the whole width, so one year was one bar the width of
  the screen and the bars halved in year 2. The chart redraws when its width
  changes, so a wider window shows more years; a tooltip still names the year
  under the mouse.
- **A squeeze or crash whisper comes on top of the two ordinary whispers**, not in
  one of their slots. A squeeze can run for up to three years, and the crash
  whisper took a slot every one of them. A year with a flagged or squeezed company
  has three whispers; any other year has two.
- **No WHISPER: in front of a whisper.** The twelve placeholder whispers lost their
  `WHISPER: ` prefix; they already sit under the WHISPERS FROM THE AVENUE heading.
  They are still placeholders, so to find them search `src/data/news/market.tres`
  for its `whispers` list.

**Rules out:** a squeeze whisper taking an ordinary whisper's place; industry bars
that stretch to fill the chart; a scrolling industry chart (D208's reason holds: it
would hide the latest year).

### D219 - A taller industry chart, whispers in the final year, a certain crash whisper
**2026-11-27 · Accepted** (the owner, after manual section W) · **amends** D207,
D214 and D218

- **The industry chart is three rows each side of zero** (`IndustriesTab.CHART_HALF_HEIGHT`),
  up from two. The owner asked for three, or four if three looked too short; three
  comes first, and four is a one-number change.
- **The final year has whispers.** A match of N years plays years 1 to N and then
  settles once more into year N + 1, which moves every price before the result is
  shown (game-rules.md §12). So players trading in year N are trading for that
  move, and the whispers about it are worth as much as any other year's. The
  resolver now keeps the next year's draws at the end of year N too
  (`EarningsYearResolver`, step 14). They are taken at the same point in the
  random stream as before, when the settling year drew them at its start, so no
  price changes for any seed.
- *(Superseded by D220: a squeeze has no fixed length and the crash whisper is
  Questionable again.)* **The crash whisper is heard only when the squeeze will come off next year, and
  from a Rock Solid source.** The end of a squeeze is not chance: when it fires,
  the hold roll sets how many years it lasts (one to three); the short sellers
  buy back an equal part each year; the lift comes off the year after the last
  is covered (D213). Until that last year nothing can end it early, so a crash
  whisper every year of the squeeze said nothing. Now it is heard once, in the
  year short interest reaches 0%, and it always comes true. The squeeze whisper
  stays Questionable, because a squeeze is a 25% roll.

**Rules out:** a crash whisper while the lift still has years to run; a crash
whisper that can be wrong.

### D220 - A squeeze of no fixed length
**2026-11-27 · Accepted** (the owner: "build the uncertain end") · **supersedes**
D213's hold and D219's Rock Solid crash whisper

D213's squeeze ran on a schedule: a hidden hold of 1 to 3 years, the short
sellers buying back an equal part each year, the lift off the year after short
interest reached 0%. The schedule was readable from the first year: a drop of a
third meant three years, of half meant two. D219 then made the crash whisper
certain and Rock Solid, which said the same thing out loud. The owner wanted a
bet made on analysis, not a countdown, and a squeeze stretched over years - the
jump in year 1, small or medium moves either way in the years after, the crash
whenever it comes - ending "naturally", driven by the short positions and the
market.

Now (`ShortInterestRules`, `EarningsYearResolver`):

- **Year 1 is unchanged:** 5% of the price a point of short interest, at most
  150%, no loss that year.
- **Every later year, the squeeze ends or holds.** It ends when the year's end
  roll (1-100) is at most its end chance: 15% plus 70% times the share of the
  shorts already bought back, 10 points more after a bear year and 10 fewer after
  a bull one, between 5% and 95%. Never certain either way. About a third end in
  their second year, and the chance rises as the shorts cover.
- **A squeeze that holds drifts:** its lift moves by a roll of plus or minus 15%,
  plus up to 25% for the shorts still open, minus 5%, and 5 more after a bull
  year or 5 fewer after a bear one. With most shorts open it tends up; with few,
  down. The ledger's squeeze line shows it, and THIS YEAR'S NEWS says "Short
  squeeze holds".
- **The short sellers buy back an uneven part each year:** the year's cover roll,
  20% to 50% of what they owe. At 10% or less of the shorts still open they buy
  back the rest: the fuel is gone, though the squeeze can still hold a little
  while.
- **The crash whisper is Questionable again**, and heard as often as the squeeze
  would end next year on what is known at the year's end. So it is heard more as
  the end nears, and is still sometimes wrong.

Measured over 739 squeezes (3,000 seeds, one SHORT trader 400 shares short of
stryker, counting the year it fires): 2 years 31%, 3 years 35%, 4 years 23%, 5
years 9%, 6 to 10 years 1%. None ends in its own year, and there is no last year.

**Determinism.** The three rolls (end, drift, cover) are drawn every year, after
the squeeze roll, whether anything is squeezed or not, and are sent with the
year. The share of shorts still open is kept on the company
(`squeeze_remaining_percent`, in the snapshot) rather than read from the desk,
because a client's replay has no desk. So a client and a promoted host replay a
squeeze exactly. The extra draws change every StalkleHeads seed's later years;
the base game does not draw them, and its golden hash is unchanged.

**Balance:** P4 still fails as shipped, by 1.1 points (`TREND` 31.1%, 26.5% with
no squeeze); recorded in stalkleheads-design.md, "After the squeeze of no fixed
length", and not tuned.

**Rules out:** a squeeze length that can be read off the screen; a squeeze that
can end in its own year; a certain crash whisper; a fixed maximum length.

### D221 - Every sound at the loudness of the volume preview
**2026-11-27 · Accepted** (the owner, after reports from play) · **amends** D217

D217 leveled the seven screams against **each other**, at the loudest level
that fit (-11.3 dBFS over their loudest 300 ms). Nobody measured them against
the other effects. The carried-over MP3s are mastered very quietly, so the
screams came out about 28 dB louder than the glass played under them, and the
owner reported it as painful.

Measured in Godot, after import (`tools/measure_loudness.gd`, loudest 300 ms):

| Clip | Before | After |
|---|---|---|
| bull2 (the preview) | -37.7 dBFS | -37.7 |
| bull1 | -38.8 | -37.7 |
| bear1, bear2 | -40.4, -40.6 | -37.7 |
| glass-shattering | -40.4 | -37.7 |
| the seven screams | -11.3 | -37.7 |
| yeehaw | -19.0 | -37.7 |
| (the old wilhelm-scream.mp3, for comparison) | -38.9 | removed in D217 |

**Every clip is leveled to `bull2`**, because that is the clip the volume
slider previews (`play_volume_preview`). A player sets the volume by ear
against it, so every other sound should arrive at that volume. The yeehaw,
19 dB above the rest as it came from the original, is turned down with
everything else; that is a deliberate change from the original, asked for by
the owner.

**How.** The six original MP3s were decoded by Godot, given the gain that
matches them to `bull2`, and re-saved as 16-bit stereo WAV at 44.1 kHz by
`tools/level_sounds.gd`. The MP3s are deleted; MP3 would have meant encoding
the audio a second time. The screams were rendered again from their source
recordings with D217's cuts and fades, only the gain changed. Loudness is the
RMS of the loudest 300 ms, the measure both tools share. Peaks end up between
-21.8 dBFS (yeehaw) and -33.4 dBFS, so nothing is near clipping, and there is
room to turn the whole game up later.

**A mood is still louder than a single clip**, about 3 dB, because it plays two
clips at once, as the original did (see the top of `audio_service.gd`). The leveling is
per clip, not per moment.

**Checked by a test:** every clip must be within 1 dB of `bull2`
(`test_every_clip_is_as_loud_as_the_volume_preview`). Confirmed it fails with a
D217 scream put back.

**Not checked:** how it sounds in a match. Equal RMS is not equal perceived
loudness: a scream is mostly in the frequencies the ear hears best, so it may
still seem louder than a bull at the same number.

**Rules out:** adding a sound without leveling it; leveling by peak, which
let a short scream through at full volume; per-clip volume settings in code.

### D222 - A short interest entry opens its company
**2026-11-27 · Accepted** (the owner, after manual section X)

Each entry under SHORT INTEREST on the side panel's DESK page is clickable and
opens that company on the Company tab, as a holding's name already did (D183).
The whole entry is the target, ticker and percent: it has nothing else to click,
unlike an Exchange row (D208). The tooltips stay.

### D223 - The News Flow Chart: chains from `requires`, ids never reused (Phase 1)
**2026-11-27 · Accepted** (the owner's answers in news-flow-chart.md §6)

A Godot editor tool, the **News Flow Chart**, is planned for writing StalkleHeads
news as chains of news items joined by arrows. An arrow from A to B is B's
`requires` (D210). Its design and phases are in
[news-flow-chart.md](news-flow-chart.md). Phase 1, built now, has no screen yet:

- **A chain is not stored.** It is worked out from the `requires` lists each time
  (`NewsGraph`). A second file of links would drift from the one the game reads.
  The only thing stored about a chain is an optional name, in
  `src/data/news_chains.cfg`, which holds names and never links.
- **The validator refuses a loop of any length** (`NewsContent.requires_loops`).
  It already refused a line requiring itself; a longer loop was let through, and
  none of the lines in one could ever be shown.
- **Ids are generated, fixed once made, and never reused.** `NewsIdMaker` names an
  item from its own fields (`mkt_bear_crash_3`, `ind_energy_down_2`), numbered one
  past the highest ever used. A deleted item's id goes into
  `src/data/news_retired_ids.txt`, and the validator refuses a live item with a
  retired id. Without the list, a new item could take a deleted one's id, and a
  follow-up still requiring the old item would silently follow the new one.
- **The tool's code is an addon**, `addons/news_flow_chart/`. Its `core/` is pure
  logic, tested headless, and is held to `test_conventions.gd` like `src/`. It is
  left out of exported builds. Nothing in `src/` depends on it; it depends on
  `src/data`.
- **The eight books were re-saved once through the editor**, in a commit of their
  own with no content change. Godot reorders a book's blocks on its first save,
  and that reordering would otherwise bury the tool's first real edit. It was done
  from a headless *editor* run: a headless `--script` save drops each file's `uid`
  line, but a headless editor run keeps it.

**Not changed:** what the game does with news. The selector, the bands and D210's
rules are as they were, and the golden history hash does not move.

**Rules out:** a separate "tree file" of links; ids typed by hand in the tool;
renaming an id when its item's fields change; reusing a deleted item's id.


### D224 - The News Flow tab: read-only, one chain at a time, the check in its own process (Phase 2)
**2026-11-27 · Accepted**

Phase 2 of [news-flow-chart.md](news-flow-chart.md) adds the **News Flow** tab
at the top of the editor (`addons/news_flow_chart/plugin.gd`). It shows the
chains, a searchable list of every news item, a chart of boxes and arrows, the
fields of the clicked box, and a Problems strip. It writes no file.

- **Inside the editor every news item is a placeholder.** Godot runs only
  `@tool` scripts in the editor. An object loaded from a file whose script is
  not one keeps its fields, but any method call on it fails ("Attempt to call a
  method on a placeholder instance"). None of the data scripts in `src/data` is
  a `@tool` script. A throwaway plugin in a headless editor run showed
  `ContentLibrary.load_fundamentals` failing at `StalkDefinition.all_events` and
  `NpcTraderDefinition.chatter_for`. So the tab reads news items through their
  fields only (`get`, `is`, and the field list from the script itself, since a
  placeholder's own property list has no enum names).
- **The validator runs in a Godot process of its own.** `NewsProblems.run_check`
  starts the same executable headless on `check/write_news_problems.gd`, which
  runs `load_fundamentals` for real and writes the news errors to a file under
  `user://`. It takes about a second. It checks the books as saved, which is
  what the game and the tests will load. The other way, making the data scripts
  `@tool`, would change about a dozen of the game's own files for an editor tool,
  and would run their code whenever the editor opened one of their files.
- **The traders' own chatter is left off the chart.** It is made by calling a
  method on each trader. The tool does not edit it (§1.2), so the cost is one
  missing arrow if a news item ever requires a trader's line, and the id still
  shows in that item's details.
- **One chain on the chart at a time.** Choosing a chain shows it. Choosing a
  news item from the list shows its chain, or its box alone if it has none. All
  161 shipped items on one chart would be unreadable, and none is in a chain yet.
- **Arrowheads, drawn by the tool.** `GraphEdit` connects two boxes with a
  plain line. The chart's `GraphEdit` overrides `_get_connection_line` to add a
  head at the end that requires (`NewsChartCanvas`). Without it a chain's
  direction, the one thing the chart is for, cannot be seen.
- **One Arrange button, arranging everything.** `GraphEdit`'s own button
  arranges only the selected boxes, and with one selected it does nothing
  visible. It is hidden, and the tab's **Arrange** sets the selection aside,
  shrinks each box to its contents and arranges them all.
- **The tab reloads each time it is opened**, so a change made in the Inspector
  or a text editor shows when you come back to it. No refresh button is needed.
- **The screen scripts are `@tool` and have a `class_name`** (`NewsChart`,
  `NewsItemBox`, `NewsDetailsPanel`), so they run in the editor and the tests can
  name them as types. `plugin.gd` has no `class_name`. The whole addon stays out
  of exports.

**Not changed:** the game, the news rules, the books, the golden history hash.

**Rules out:** running the validator inside the editor process; `@tool` on the
game's data scripts for the tool's sake; calling a method on a news item
anywhere in the tab's code.

### D225 - The News Flow tab edits: held until Save, tied to the editor's own saving (Phase 3)
**2026-11-27 · Accepted**

Phase 3 of [news-flow-chart.md](news-flow-chart.md) makes the News Flow tab an
editor: **+ New news item** for all five kinds, every field editable in the
details panel with dropdowns, arrows drawn and removed, an item dragged onto
the chart, **Rename chain**, and **Save**. Every change goes through Phase 1's
`NewsBookEditor`.

- **Nothing is written until Save.** The books are changed in memory, and the
  status line lists the files waiting. One save writes them all and then runs
  the Problems check. Saving on every change would run that one-second check on
  every keystroke, and would leave half-finished items on disk.
- **The editor's own saving includes the tab** (`EditorPlugin._save_external_data`
  and `_get_unsaved_status`). Ctrl+S and **Scene > Save All** save the news too,
  and closing the editor with unsaved news asks first. The first manual run of
  Phase 2 ended with **Don't Save**, which throws away every scene's unsaved
  changes; the tab should never be a reason to answer that question.
- **Unsaved changes survive leaving and reopening the tab.** Reopening reloads
  only when there is nothing unsaved; otherwise it keeps the books in memory and
  runs the check again. Reloading would forget which books were changed, and
  the changes would then never be saved.
- **Dropdown lists come from the files directly**
  (`NewsFieldChoices.library_from_files`), since the editor cannot run
  `load_fundamentals` (D224). Only ids and display names are read.
- **Two ways to draw an arrow, two to remove one:** on the chart, or in the
  details panel's requires list. Both go through `NewsBookEditor.link` and
  `unlink`, so a loop is refused the same way. The panel's way is there because
  an item in another chain may not be on the chart; the end that is missing is
  put on the chart when the arrow is made, so the arrow can be seen.
- **The chart holds the boxes put on it** rather than always one whole chain.
  Created, dropped and newly linked items join what is shown, and boxes keep
  their places through edits. Re-arranging after every edit would move boxes
  away from under the mouse.
- **A new item is a draft until Create**, as §2 describes. Clicking another box
  drops it, rather than asking: nothing has been written, and its fields take
  seconds to set again.

**Not changed:** the game, the news rules, the golden history hash. The books
change only when the person using the tool saves.

**Rules out:** saving on every edit; reloading the books over unsaved changes;
loading the full content library inside the editor.

### D226 - The News Flow tab after its first edit run: top to bottom, right-click to create, no box on top of another

The first run of manual section AA (D225) passed its linking, editing, naming
and saving steps, and turned up four things. Each is changed as follows.

- **Chains read top to bottom.** An item sits one row below the lowest item it
  requires, and every arrow leaves the bottom middle of one box and points down
  into the top middle of the next. `GraphEdit.arrange_nodes` can only lay out
  left to right, so **Arrange** uses the tool's own `core/news_layout.gd`
  (`NewsLayout`). It is deliberately simple: rows by depth, each row ordered by
  where its items' requirements sit above it, ties by id, rows centered.
  `GraphNode` puts its connection dots only on its left and right sides, and
  that cannot be changed. So **arrows are still drawn with the mouse from the
  right-hand dot to the left-hand dot**, and `NewsChartCanvas._get_connection_line`
  draws a finished arrow from bottom to top instead. It finds the two boxes by
  their dot positions. The line being dragged, which has no box at its loose
  end yet, is drawn sideways as before.
- **Right-clicking empty chart offers the five new items** (the same list as
  **+ New news item**). The new box goes where the right-click was.
- **A new box covers nothing.** A box made from the toolbar, or put on the
  chart as the far end of an arrow, goes to the right of everything already
  there, level with the highest box (`NewsLayout.free_spot`). Before, every new
  box went to the same spot, on top of the first.
- **An item in the news item list opens when the mouse button is let go, not
  when it is pressed.** It used to open on the press. Opening an item replaces
  the chart with its chain, so that swapped the chart out from under a drag
  before the drag began, and nothing could be dropped. Letting go after a drag
  opens nothing. Enter or a double-click still opens the selected item.

One report was not a bug. Company news that names a company goes in that
company's book, `companies.tres`. Company news for **(any)** goes in
`market.tres` (D223, `NewsBookRouter`). The manual step said only market.tres,
which was wrong; it is rewritten.

**Not changed:** the books, the game, the golden history hash.

**Rules out:** Godot's own left-to-right arrange; a box placed over another
when the chart has room beside it.

### D227 - The News Flow tab after its second edit run: dots top and bottom, the first box pressed is required, a tree, arrows deleted with Delete

The second run of manual section AA (D226) passed everything but drawing the
arrows. It turned up three requests and one bug.

- **Each box has its dots at the top middle and bottom middle**, not on its
  sides, and **an arrow can be drawn from either dot to either dot, or let go
  anywhere on the other box.** The box pressed first is the one required. This
  is how the Unity animator makes a transition (the first state clicked is
  where it comes from), and it matches what the line being dragged shows: it
  runs from the dot pressed, with its head at the mouse. The alternative,
  typed dots as Godot's own editors use (one dot only ever an input, one only
  an output), was ruled out. It makes the dot pressed decide the direction,
  which the person using the tool should not need to remember.

  `GraphNode` puts its dots on the sides and that cannot be changed, so the
  dots are moved by hand. `NewsItemBox` leaves Godot's side dots undrawn
  (`_draw_port`) and draws its own at the top and bottom. `NewsChartCanvas`
  tells `GraphEdit` those are where the mouse can press
  (`_is_in_input_hotzone`, `_is_in_output_hotzone`). Godot still only ever
  joins an output to an input, and reports a join by which side each end is
  on. So the canvas notes the box a drag started on (`connection_drag_started`)
  and turns whatever Godot reports into one signal, `arrow_drawn`, from that
  box. That covers `connection_request`, where Godot's from and to are swapped
  when the drag began on a top dot, and `connection_to_empty` /
  `connection_from_empty`, a drop that is not on a dot Godot would join: on a
  dot of the same kind, or on the body of a box.
- **Arrange lays a chain out as a tree.** An item is centered over the items
  placed under it, and they are side by side under it, not lined up with the
  row above. An item that requires two items on the chart is placed under one
  of them, the one in the row just above it, first by id
  (`NewsLayout.positions`). Before, each row was simply centered, so a third
  row stood in columns under the second.
- **An arrow is deleted by clicking it and pressing Delete.** The click selects
  the nearest arrow within 8 pixels (`GraphEdit.get_closest_connection_at_point`)
  and highlights it (`set_connection_activity`). Delete then removes it, which
  takes the id out of `requires`, as **Remove** in the details panel does.
  Dragging an arrow's head off a dot no longer removes it: pressing a dot now
  always starts a new arrow. Delete with only boxes selected does nothing yet:
  deleting an item is Phase 4's, with its question.
- **Bug: an industry headline for (any) made an empty box** and the errors
  "Array is in read-only state" and "Cannot call method 'get' on a null value".
  It goes in `market.tres`, which has no industry headlines. In the editor, a
  book's list that was never saved is its script's default, and that default
  is read-only. `NewsBookEditor.add` appended to the list it was handed. Now
  `add` and `delete` copy the list, change the copy and set it back. In GUT the
  books are real objects, not placeholders, so the default list is writable
  and no test caught it. The regression test makes the list read-only by hand.

**Undo and redo** (Ctrl+Z, Ctrl+Y) of arrows and other chart edits were also
asked about. They are already Phase 4 of news-flow-chart.md, with deleting an
item, and stay there.

**Not changed:** the books, the game, the golden history hash.

**Rules out:** dots on the sides; a dot that decides an arrow's direction by
being an input or an output; removing an arrow by dragging it off a dot.

### D228 - The News Flow tab's dragged line: found in Godot's scrolled space, ended when its release is lost

The third run of manual section AA stopped at drawing the arrows, on two faults
in the line that follows the mouse while an arrow is drawn (D227).

- **The line ran from side dot to side dot once the chart was scrolled.**
  Godot hands `_get_connection_line` a finished arrow's ends as
  `(box offset + side dot) * zoom`, but the line being dragged as that minus
  the scroll offset. The canvas only knew the first, so on a scrolled chart it
  did not recognize the box the drag started on, and drew Godot's own line
  between the side dots. `NewsChartCanvas._dragged_line` now tries both, finds
  the box pressed by name (it is noted when the drag starts), and draws from
  the dot pressed. When the mouse is over a dot Godot would join, Godot puts
  the loose end on that box's side dot; the line ends on the matching top or
  bottom dot instead. The headless tests had all run unscrolled, which is why
  none caught it; two now scroll the chart first.
- **The line stuck to the mouse after a screenshot taken mid-drag.** The
  screenshot tool took the mouse button's release, so Godot never heard the
  drag end and kept drawing it until the next click. The canvas now ends a
  drag (`GraphEdit.force_connection_drag_end`) as soon as the mouse moves with
  the left button no longer held. Godot has no other way to learn the button
  came up.

**Not changed:** the books, the game, the golden history hash.

**Rules out:** assuming Godot passes every connection line in the same space.

### D229 - The News Flow tab: a selected arrow is drawn orange

The fourth run of manual section AA passed every step but one. Clicking an
arrow selected it, and Delete removed the right one, but it looked like every
other arrow, so with several on the chart there was no telling which was
selected. The only change on screen was the chart's blue focus border.

Godot marks a connection with `GraphEdit.set_connection_activity`, which blends
its line toward the chart's "activity" theme color. In the editor's theme that
color is white, the same as the arrows, so the blend changed nothing. A
headless editor run confirmed it: the selected line's colors stayed white.

`NewsChartCanvas` now sets its own "activity" color to orange
(`SELECTED_COLOR`) when it starts. The same run then showed only the selected
line turning orange, and turning back when the selection is cleared. It is set
in code, not in a theme resource: the News Flow tab is an editor tool with no
theme of its own, and the game's shared theme does not reach the editor.

**Not changed:** the books, the game, the golden history hash.

### D230 - The News Flow tab: delete, undo in the editor's own history, dropdowns in the Inspector (Phase 4)
**2026-11-27 · Accepted**

Phase 4 of [news-flow-chart.md](news-flow-chart.md) adds deleting a news item,
undo and redo of every edit made in the tab, and the tab's dropdowns in Godot's
ordinary Inspector.

**Deleting an item.** Select its box and press Delete, or click **Delete news
item** at the bottom of the details panel. It goes through
`NewsBookEditor.delete` (D223): the item, every arrow to and from it, and its id
retired.

- **An item with arrows is deleted only after a question** that names every
  item its arrows join it to (`ui/delete_confirm.tscn`, `NewsDeleteConfirm`), as
  the owner asked in news-flow-chart.md §6. One with no arrows is deleted at
  once: there is nothing to lose that undo cannot bring back.
- **One box at a time.** Delete with two boxes selected deletes neither and
  says so, so the question is always about one item.
- **Clicking a box now clears a selected arrow.** Found while building this:
  an arrow selected earlier stayed selected when a box was clicked, so Delete
  would have removed that arrow instead of the box the person had just
  clicked. A regression test covers it.
- **The retired ids are written on Save**, with the books
  (`src/data/news_retired_ids.txt`), and the status line lists the file as
  unsaved until then. Before Phase 4 the tab never deleted, so it never wrote
  the file.
- **The question hides itself when answered.** Godot hides it when one of its
  buttons is pressed; the tests answer it by emitting the signal instead, and
  a dialog still open when the screen holding it was freed crashed the
  headless test run.

**Undo and redo go into the editor's own history** (`EditorUndoRedoManager`),
not a history kept by the tab. A throwaway plugin in a headless editor run
(`--headless -e`, events sent with `push_input`) showed it reaches the tab: an
action recorded with the chart as its context goes into the editor's global
history, and the editor's own Ctrl+Z and Ctrl+Y undo and redo it with the chart
focused and with nothing focused. Ctrl+Shift+Z redoes too. So the tab's edits
behave like every other edit in Godot: **Scene > Undo** and **Scene > Redo**
reach them. A history of the tab's own would have
needed its own Ctrl+Z handling, which the editor's would compete with, and the
Scene menu would never see its edits. The owner's report that Ctrl+Z "did
nothing on the chart" was the editor's Ctrl+Z finding nothing of the tab's to
undo.

- **Each edit is recorded as two snapshots**, the state before and after
  (`NewsChart._snapshot`, `NewsBookEditor.snapshot`), and undoing applies the
  one before (`NewsChart.apply_snapshot`). A snapshot holds every book's lists,
  every item's stored fields, the retired ids, the chain names, and which boxes
  are on the chart and where. One mechanism covers all six kinds of edit
  (create, delete, a field, an arrow drawn, an arrow removed, a chain renamed)
  instead of an inverse written for each. It puts back the item objects
  themselves, never copies, so a deleted item that comes back is the one the
  Inspector knew, and it uses only `get` and `set`, which placeholders allow
  (D224). Copying 161 items' fields per edit is cheap.
- **Ctrl+Z in a text box of the details panel undoes the typing in that box**,
  as in any Godot text box: the box takes the key first. What it puts back
  changes the item, which is itself a new edit. To undo a field as one edit,
  click an empty part of the chart first, then press Ctrl+Z.
- **Typing in one box is one edit**, recorded with `UndoRedo.MERGE_ENDS`. Godot
  only merges an edit with the one before it when it comes within about 0.8
  seconds, so typing with a long pause in it takes more than one Ctrl+Z. The
  tab's own history in the tests (`NewsEditHistory`) merges regardless of time.
- **Undoing after a Save leaves the book unsaved**, since the file no longer
  matches. A book is marked unsaved whenever an undo changes it, even when it
  ends up as it was on disk; saving it again writes the same thing.
- **Not edits:** moving a box, Arrange, and anything typed into a draft before
  **Create**. They are not undone.
- **Outside the editor** (the tests) there is no `EditorUndoRedoManager`, so the
  tab falls back on `NewsEditHistory`, driven by `NewsChart.undo` and `redo`.
  The plugin sets `NewsChart.record_edit` to switch to the editor's history;
  the tests check that every edit reaches whatever it is set to.

**The dropdowns in the ordinary Inspector** (`editor/id_dropdown_inspector.gd`,
§3.4). An `EditorInspectorPlugin` replaces a news item's company, industry,
subject and trader fields with dropdowns from `NewsFieldChoices`, and its
`requires` with the same list of ids and **Remove** buttons as the details
panel. The Inspector records those changes in the editor's history itself.

- **The Inspector's requires dropdown leaves out ids that would make a loop**
  (`NewsFieldChoices.requires_choices_without_loops`). The tab offers every id
  and refuses a loop with a message in its status line; the Inspector has
  nowhere to put that message.
- **A whisper's subject is worked out again whenever the Inspector refreshes**,
  so changing **About** switches it between companies and industries.
- It was checked in a headless editor run: a company news item open in the
  Inspector showed the company dropdown, **(any)** first, and the requires
  dropdown. How it looks is checked by hand (manual-testing.md section AB).

**Not changed:** the game, the news rules, the golden history hash.

**Rules out:** a history of the tab's own inside the editor; undo written as an
inverse for each kind of edit; deleting several items under one question;
`@export_enum` lists in the game's data scripts.

### D231 - The News Flow tab: Delete takes a box out of its tree; deleting the item is on its right-click menu
**2026-11-27 · Accepted** (the owner's answers after manual section AB)

Section AB passed. Afterwards the owner asked whether pressing Delete on a box
deleted the item everywhere, and it did (D230): the item left its book, its
arrows went, and its id was retired. The owner wants Delete to mean "no longer
part of this chain", and deleting the item to be a deliberate choice. In the
owner's words, the right-click menu offers **Delete resource** and **Remove
from tree**.

- **Right-click on a box opens its menu**: **Delete resource** and **Remove
  from tree**. The box is selected as the menu opens, so it is clear which box
  the menu is for. A right-click on empty chart still offers the new items
  (D226). The box takes its own right-click (`NewsItemBox.menu_requested`), so
  the two menus never both open; a real right-click was checked once in a
  headless editor run.
- **Delete resource** is what Delete did before: the item leaves its book, its
  arrows go, its id is retired. **It always asks first**, arrows or none: it is
  the one action that changes a book file's list of items.
- **Remove from tree** cuts every arrow to and from the item
  (`NewsBookEditor.detach`) and takes its box off the chart. The item stays in
  its book, with its id, and stays in the news item list. **It asks first only
  when the item has arrows**, naming the items they join it to, as deleting
  did before. With no arrows there is nothing to lose but the box's place on
  the chart, and Ctrl+Z puts that back.
- **Nothing is joined around a removed item.** With A to B to C, removing B
  leaves C requiring neither: the owner's answer. Joining A to C would add an
  arrow nobody drew.
- **The Delete key is Remove from tree**, with the same question.
- **The details panel's Delete news item button is gone.** The right-click
  menu is the only way to delete an item.
- Both are edits like any other: Ctrl+Z undoes them, and redo does not ask
  again.

The "tree" in the menu's words is the chain on the chart; the rest of the docs
call it a chain.

**Not changed:** the game, the news rules, the golden history hash.

**Rules out:** Delete removing an item from its book; joining an item's
requirements to its followers when it is removed; deleting an item without a
question.

### D232 - Four more balance-tool levers for S9, and one seam for the flow clamp
**2026-11-27 · Accepted** (phase S9) · **extends D150, D166, D168**

S9's agenda ([stalkleheads-tuning.md](stalkleheads-tuning.md)) names the levers the
design defers to it. Three of them had no tool argument, so they could not be swept:
the slope of the income trade-off (design §3.10a), the flow clamp (§3.10), and the
short-interest flag threshold (D165, D170). A fourth, scaling the clamp with match
length, is §13.2's first long-match lever. All four now exist, in the tool only:

- `--retention-slope=F`: retention becomes `1 + F * (35 - policy) / 100`. The tool
  reaches it by rescaling the positive growth roll in `tools/balance/lever_year.gd`
  so that the real retention factor gives the slope's growth. The roll is a whole
  number, so a slope other than 1 is accurate to about half a point of growth per
  company-year. At 1 the roll is untouched. Exact would need a seam in
  `CompanyState.move_accounts`, which the sweep does not justify.
- `--flag-at=N`: `tools/balance/lever_desk.gd` overrides `NpcDesk.flagged_companies`
  with its own threshold, the same rule otherwise, including skipping a company
  already in a squeeze (D213). A copy written before D213 missed that, and the
  smoke test caught it.
- `--flow-limit=F` and `--flow-limit-99=F`: **these needed a seam in `src/sim/`**,
  because the clamp is applied inside `CompanyState.reprice` and nothing the tool
  could override reaches it. The seam is the kind D166 added for the squeeze chance:
  `EarningsYearResolver.flow_limit_fraction(state)`, which returns
  `PriceIdentity.FLOW_LIMIT_FRACTION` and which nothing in the game overrides, passed
  to `reprice` and on to `PriceIdentity.flow_after` as a trailing argument whose
  default is the same constant. **No published number changed**; the suite and the
  golden hash are unchanged.

`test_balance_smoke.gd` checks each lever set to its published value reproduces the
real matches exactly, and that each one moved does move the market.

**Rules out:** a mutable static for any of these (D150); changing a published value
without the owner's decision.

### D233 - The squeeze jumps 4% a point, not 5%
**2026-11-27 · Accepted** (the owner, phase S9) · **amends** D213's size

P4 failed as shipped after D220: `TREND` 31.1% over 4,000 ten-year seeds, the squeeze
adding 4.6 points (stalkleheads-tuning.md, lever 0). The owner's rule: measure 4% a
point over the same 4,000 seeds, and take it if its leader is lower than 5%'s;
otherwise stay at 5%.

| Squeeze | Seeds | Leader | LOWPE | FOLLOW | INCOME | Squeezes / match | P3 |
|---|---|---|---|---|---|---|---|
| 5% a point (D213) | 4,000 | `TREND` 31.1 | 19.9 | 16.6 | 10.4 | 0.63 | 0.57 |
| **4% a point** | 4,000 | `TREND` **30.5** | 20.1 | 16.4 | 10.7 | 0.63 | 0.57 |

Lower, so `ShortInterestRules.SPIKE_PERCENT_PER_POINT` is 4. A company flagged at 10%
jumps 40% instead of 50%, at 20% 80% instead of 100%, and the 150% cap is reached
at 37.5% short instead of 30%. Nothing else about the squeeze changes: no loss in its
year, then hold or end each year, the whole lift off at the end (D220).

**What it does not do: P4 still fails, by 0.5 points.** The 0.6-point gain is close to
the sampling noise of one run (about ±0.7), though both runs use the same seeds, so
the comparison is tighter than that. A size that passes P4 is 2% a point or less
(1% a point: 28.1% over 4,000 seeds; 2%: 26.6% over 1,000). Whether to shrink it
that far is still open (stalkleheads-tuning.md, section 3).

**Rules out:** testing 3% a point for this decision; the owner's rule compared only 4%
with 5%.

### D234 - The balance tool gains a WHISPER player, named only
**2026-11-27 · Accepted** (the owner asked for it, phase S9)

The ten strategies read the board, the earnings and the desk; none reads the
whispers (§8.4), so what a whisper is worth was unmeasured. `WHISPER`, in
`tools/balance/balance_match.gd`, reads them and nothing else, at the start of each
year: the round heard at the end of last year (`NewsSelector.latest_whispers`).

- Each whisper scores what it **tells** (much worse -2 to much better +2) times its
  source's chance of telling the truth (`WhisperRules.ODDS`). It never reads the truth.
- A company whisper scores that company; an industry whisper scores each member at
  half; a squeeze coming scores +2 and a squeeze ending -2, both times the source's
  odds.
- It holds the best three scoring above 0, equally, rebalancing like the others, and
  the bond when none does. That is every year 1, since the first round is heard at
  its end (D207).

**It plays only when named** (`--strategies=...,WHISPER`). In the game's flow mode
the players' trades move prices, so an eleventh player would change the market the
P4 baseline is measured on.

**Measured** (4,000 ten-year seeds, eleven players): WHISPER wins **38.2%**, with the
highest median (26,096; TREND 21,898). With no squeeze, 30.5%; with no flow, 39.9%;
at 25 years, 43.1%. So reading the whispers is the strongest edge in the game, and the
squeeze whisper is about eight points of it. Not tuned; it is the owner's decision
(stalkleheads-tuning.md, lever 5).

**Rules out:** WHISPER in the default set; a strategy that reads a whisper's truth,
which no player can see.

### D235 - P4's half-point miss stands; the flag, the income slope and long matches stay as they are
**2026-11-27 · Accepted** (the owner, phase S9) · **answers** design §14 q13

The owner's answers to the open items of stalkleheads-tuning.md, section 3, after D233:

- **P4 fails by 0.5 points (`TREND` 30.5% over 4,000 ten-year seeds), and that is
  left alone.** The miss is about the size of one run's sampling noise. Shrinking the
  squeeze to 2% a point or less would pass, at the cost of the meme-stock jump the
  owner asked for (D213).
- **The short-interest flag stays at 10%**: some company is flagged about one year
  in four.
- **The income trade-off keeps its slope of 1.** Halving it was measured as safe and
  worth about two points to INCOME; not taken.
- **Long matches are not flattened (q13).** In the owner's words, the longer the
  match, the more the best reader should be rewarded. So the gradient with match
  length (the leader at about 38% at 25 years, 76% at 99) is the design, not a fault,
  as §1 argued, and lever 2 of the tuning file is closed.

Nothing in `src/` changed for this entry.

**Rules out:** a long-match damping of the premium, or any other mechanism added only
to bring long matches toward parity; retuning the squeeze for P4 alone.

### D236 - Whisper levers for the balance tool, through trailing arguments
**2026-11-27 · Accepted** (the owner asked for them, phase S9) · **extends** D234

D234 found that reading the whispers wins 38% of ten-year matches. Three numbers set
how strong they are, and the tool could not sweep any of them:

- `--whispers=N`: ordinary whispers a round (`NewsSelector.WHISPERS_PER_YEAR`, 2);
- `--whisper-odds=A,B,C,D,E`: each source's chance of telling the true band
  (`WhisperRules.ODDS`, 85/60/40/30/20), each source's one-band-off chance kept;
- `--no-squeeze-whisper`: no squeeze or crash whisper (D214).

**The seam.** Whispers are chosen by static functions, and D150 rules out mutable
statics. So `NewsSelector.select_whispers` gained three trailing arguments, the
count, the odds table and whether a squeeze whisper is heard, and
`WhisperRules.distort` one, the odds table, each defaulting to the game's constant.
The game passes none of them and behaves exactly as before; the suite and the
golden hash are unchanged.

**How the tool uses it.** With a whisper lever set, `tools/balance/balance_match.gd`
works out WHISPER's rounds itself, in order, through `select_whispers` with the
overrides, counting earlier rounds' lines and the lines already shown as
`NewsSelector.whispers_for` does. With every lever set to its published value this
reproduces the game's rounds exactly, which `test_balance_smoke.gd` checks. Whispers
move no price, so these levers change only what WHISPER hears.

**Measured** (1,000 ten-year seeds, eleven players): published 39.7%; halved odds
20.2%; one whisper a round with no squeeze whisper 20.2%; only the squeeze whisper
18.5%; three a round 42.9%. Full table in stalkleheads-tuning.md, lever 5. Nothing
changed in the game.

**Rules out:** mutable statics for the whisper constants (D150); the tool keeping its
own copy of the whisper selection.

### D237 - A balance-tool lever for how often each whisper source is heard
**2026-11-27 · Accepted** (the owner asked for it, phase S9) · **extends** D236

Every whisper's source is picked evenly (`WhisperRules.roll_source`), so each of the
five is heard one time in five. The owner asked whether the good sources could be
heard less often instead of lowering their honesty, which would leave the names
untrue (D236's caveat).

**The seam.** `roll_source` gained a trailing `weights` argument, one per source,
and `NewsSelector.select_whispers` passes one through. Empty, the default, is the
game's even pick. Weighted, it is still one draw, so the rest of a round's stream is
not shifted. `--whisper-sources=A,B,C,D,E` sets it, for WHISPER only. Equal weights
reproduce the published run exactly.

**Measured** (1,000 ten-year seeds, eleven players): evenly 39.7%; 10/15/25/25/25
29.0%; 5/15/25/30/25 28.5%; 2/8/20/35/35 27.7%; no Rock Solid 28.1%; 0/0/20/40/40
26.0%; 5/15/25/30/25 with no squeeze whisper 24.2%. WHISPER leads in every row; any
weighting that makes the good sources rarer brings it under 30%. Full table in
stalkleheads-tuning.md, lever 5. Nothing changed in the game.

**Rules out:** a mutable static for the weights (D150).

### D238 - Whisper sources heard 15/15/25/25/20
**2026-11-28 · Accepted** (the owner's choice, phase S9) · **changes** design §8.4, D205

*D250 tied these weights to dealt named sources; reversed by D252. Replaced by D253 (2026-11-29): 5/10/25/30/30.*

Each whisper's source was rolled evenly, so Rock Solid and Credible were two in
five. They are now heard less often: Rock Solid 15%, Credible 15%, Hit-or-miss 25%,
Questionable 25%, Gossip 20% (`WhisperRules.SOURCE_WEIGHTS`, the default of
`roll_source` and of `select_whispers`' `source_weights`).

**Why.** D234 found that reading the whispers alone wins 38% of ten-year matches.
D237's sweep showed that hearing the good sources less often weakens that while
every source keeps its honesty, so the names on screen stay true; lowering the odds
would have made them untrue. The owner picked a smaller step than the sweep's
29%-or-under rows, having said a perfect reader doing well is acceptable.

**Measured** (4,000 ten-year seeds): WHISPER as an eleventh player 35.5%, from 38.2%
evenly; median 24,375 from 26,096. The default ten are unchanged (`TREND` 30.5%),
as are the suite's 1,563 tests and the golden hash: whispers move no price, and the
weighted roll is still one draw from the news generator.

**Rules out:** even source odds as the rule. `--whisper-sources=1,1,1,1,1` still
measures them.

### D239 - A whisper's claim, said plainly, on the mouse
**2026-11-28 · Accepted** (asked for by the owner)

*Amended by D249:* the earnings claims below now read "{name} will fall sharply",
"will fall", "will hold steady", "will rise", "will rise sharply". Still
placeholders for the owner's words.

A whisper's words are written to be read as rumor, so which way one points can
take decoding. Resting the mouse on the words now shows a tooltip saying plainly
what the whisper claims, on the Market tab, its history and the Company tab:

- an earnings whisper about a company or an industry: "{name}, much worse than
  expected", "worse than", "better than", "much better than"; and "{name} will meet
  expectations" for as expected, which does not read as "as expected than
  expected";
- a squeeze whisper: "{name} will be squeezed";
- a crash whisper: "{name}'s squeeze will end".

The owner gave the first two forms. The squeeze and crash wording was written for
this change and is open to the owner's words.

**It is the claim, never the truth.** The tooltip says what the source tells (the
whisper's `said`), the same thing the words say. Whether it came true stays
hidden until its year is played, and is shown in the history as before (D206).

**Rules out.** Putting the plain claim on screen beside the words: it would double
every whisper's height, and the words would become decoration.

### D240 - Players may message the desk traders; replies are authored lines picked by rules
**2026-11-28 · Option A accepted and built 2026-11-29 (D256, D259-D263); every question answered** · full study in npc-chat-feasibility.md

**Proposed.** On the StalkleHeads MESSAGES tab a player can write to any desk
trader and get an automatic reply (option A of npc-chat-feasibility.md §3). The
reply is always an authored `NpcChatLine`: keyword matching on the player's words
picks one of twelve topics, the trader's state picks the case (what it did last
year, whether it holds a company, the market's mood), the trader's strategy picks
the voice, and code fills slots such as `{company}` and `{shares}` from the game.
Nothing is composed and nothing the player typed is repeated. **Built** on
2026-11-29 in five phases: the responder (D256), the content in the library
(D259), the session (D260), the tab (D261), and the docs with manual section
AQ. The 159 replies in `src/data/chat/` are placeholders.

**Why.** The owner wants bots, obviously bots, restricted to the game, saying only
what the owner wrote. Authored lines picked by rules do exactly that, and every one
can be read before release.

**Why A over a question menu (B) or yearly lines only (C).** A and B say the same
authored lines; A is what the owner described. Moderation is contained by design rather than by a word list: a message
to a trader never leaves the player's machine and is never echoed. B stays available
on the same content if typing feels poor.

**Multiplayer fit.** Messages are outside the game (D192), so a reply needs no host
authority, no RPC and no replay; it is chosen on the asking machine from that
machine's own copy of the match, which D178 makes identical everywhere, with the
chat's own `RandomNumberGenerator`, never the match's. Built from client-side
readouts, a reply cannot leak the host's early draws (D205).

**Kept out of `ContentLibrary` until built**, so no unused files are loaded into a
match. The golden hash and every match are unchanged.

**2026-11-28:** the owner asked for option A to be planned; the build plan is
npc-chat-feasibility.md §8. Not started.

**Answered 2026-11-29:** a trader may say what it holds; no yearly line in a
trader's chat, so a trader speaks only when the player writes first.

**Answered 2026-11-29:** the twelve topics stay as they are, for now.

**Rules out:** any language model, local or cloud; Markov or other statistical
text; fragment grammars; echoing the player's text in a reply; sending a message to
a trader over the network.

### D241 - The News Flow tab's filters narrow the lists, not the chart (Phase 5)
**2026-11-28 · Accepted** (the owner's answers in news-flow-chart.md §7.5, Q1-Q3)

The News Flow tab has a **Filter** strip above its chain list: Kind, Subject (an
industry or a company), Mood, Move and **Include (any)**
([news-flow-chart.md](news-flow-chart.md) §7.1). `core/news_filter.gd` decides
what matches, as pure logic.

- **It narrows the chain list and the news item list, never the chart.** A chain
  is listed when any item in it matches. Hiding boxes on the chart would hide one
  end of an arrow and make a chain look broken. **Show all on chart** puts every
  listed item on the chart, with the arrows between them, for when the matches
  themselves are what is wanted.
- **A subject is what an item is written about:** an industry's market news (its
  Target Industry), its headlines and its industry whispers; a company's market
  news (its Target Company), its company news and its company, squeeze and crash
  whispers.
- **Include (any)** lets in an item that leaves the field empty or at ANY, so
  could be about the subject, mood or move without naming it. Market news with
  no target is not let in: it hits nothing, so it is about nothing.
- **A field an item does not have never matches.** Company news has no mood, so a
  Mood filter hides it, rather than counting it as any mood.
- The search box applies on top, as before.

**Not changed:** the game, the books, the golden hash.

**Rules out:** hiding boxes on the chart; saving the filter to a file. It lasts
until the editor is closed, because it is a way of looking, not data.

### D242 - A news line fits a set of moves, and a whisper a set of outcomes (Phase 6)
**2026-11-28 · Accepted** (the owner's answers in news-flow-chart.md §7.5, Q8-Q9)
· **amends** D202 (a line's move band) and D205 (a whisper's outcome)

Market news, industry headlines and company news had one `move`; a whisper had
one `outcome`. Each is now a **set**: `moves` and `outcomes`, a whole number with
one bit per band (`NewsBands.bit`: Crash or Much worse 1, Down or Worse 2, Flat or
As expected 4, Up or Better 8, Surge or Much better 16). A line fits a year when
that year's band is one of its bits (`NewsBands.fits`). **0 means any**, as ANY
did, and so does 31, every bit.

- **`@export_flags`, not an array.** The Inspector shows one checkbox per band
  with no code of ours, and the file holds one number. An `Array[NewsBands.Move]`
  would show as a list to add rows to, and could hold a band twice.
- **The books were converted once**, by a throwaway script that rewrote each
  `move = N` as `moves = 2^(N-1)` and each `outcome = N` as `outcomes = 2^(N-1)`,
  as text, so every `uid` line stayed (news-flow-chart.md §1.1). A company or
  industry whisper with no `outcome` line held the default, As expected, and was
  given `outcomes = 4`; a squeeze or crash whisper's outcome, never read, was
  dropped. **Checked:** five seeded 30-year StalkleHeads matches drew exactly the
  same news, line for line (11,954 lines), before and after.
- **The validator** refuses a bit beyond the five, and a company or industry
  whisper with no outcome ticked, as it refused ANY before.
- **Ids** name every band ticked, in order: `mkt_bear_crash_down_1`,
  `whisp_company_much_worse_worse_1`. None ticked, or all five, is `any`.
- **The tool** shows a row of checkboxes in the details panel, `Move: Crash, Down`
  on a box, and its Move filter matches a line with that move ticked.

**Game rules:** the selector and `MarketNewsRules` ask "is this year's band one of
the line's" instead of "is it the line's band". With the converted books nothing
is drawn differently. Market news still uses the match's generator in the same
way, so content that ticks more than one move will play differently from content
that does not, as any content change does. **The golden hash does not move**: the
base game reads none of this.

**Rules out:** a list of moves; renaming existing ids; keeping `move` beside
`moves` (two fields that could disagree).

### D243 - Company news and company whispers for any company of one industry (Phase 7)
**2026-11-28 · Accepted** (the owner's answers in news-flow-chart.md §7.5, Q10-Q11)
· **amends** D200 (a specific line beats a general one)

Company news gains `industry_id`, and a whisper `subject_industry`: with the
company left empty, the line fits **any company of that industry** and no other.
"Any Energy company" can be said of PG&Enron or Springfield, never of BoobTube.

- **Which line is drawn:** for a company, its own lines first, then its
  industry's, then those for any company (`NewsSelector.Pick.choose` takes the
  middle list). A waiting follow-up still comes before all three (D210). Within
  each list the order is by id, so every machine draws the same line.
- **Which whispers:** company, squeeze and crash whispers, which are all about a
  company. An industry whisper is already about an industry; the validator
  refuses one with `subject_industry`.
- **Two fields, not one.** `company_id = &"in:energy"` would have kept one field,
  but made a company id that is not a company, and every reader of `company_id`
  would have had to know. Two fields keep each one's meaning; the validator
  refuses a line with both set.
- **One dropdown in the tool.** The details panel's Company (or Subject)
  dropdown lists **Any Energy company** and the others between (any) and the
  companies, and sets the industry field, which it then does not show
  (`NewsFieldChoices.fields_to_set`). Choosing it is one edit for undo. The
  Inspector shows both fields as they are.
- **Ids and books:** `cnews_in_energy_up_1`, in `energy.tres`, beside the
  industry's headlines. Whisper ids do not name a subject and are unchanged.

**Game rules:** none for the shipped books, which use neither field; the seeded
matches draw the same 11,954 lines. **The golden hash does not move.**

**Rules out:** an "industry" kind of company news; a list of industries per line;
the `in:` prefix stored in a file.

### D244 - "Required same year" links between news lines (Phase 8)
**2026-11-28 · Accepted** (the owner's answers in news-flow-chart.md §7.5, Q4-Q7)
· **extends** D210 (follow-ups)

Industry headlines, company news and chatter gain `requires_same_year`: ids of
lines that must be drawn **in the same year**. The owner's example: drag from
`mkt_bull_flat_1`'s right dot to a BoobTube company news item's left dot, and in
every year whose market news is `mkt_bull_flat_1`, BoobTube's news is that item.

- **Only forward through the year** (Q4). The year's news is drawn in a fixed
  order: market news, headlines, company news, chatter, whispers. A line can
  only follow what is already drawn when its slot comes up, so market news leads
  the three later kinds, a headline leads company news and chatter, and company
  news leads chatter. Two of the same kind would make the order companies are
  drawn in matter, so it is ruled out for now. A whisper is in neither role: what
  it says comes from its source's roll, and nothing is drawn after it.
- **First for its slot, every year its leaders are drawn** (Q5): ahead of an
  earlier-year follow-up and of lines for that exact subject. Two that fit one
  slot are chosen between by the bag (D200).
- **Its own conditions still count** (Q6): a follower whose move does not fit
  that year is skipped that year, never forced. With no move ticked it always
  fits.
- **At most once a year.** Only chatter could otherwise be drawn twice, by two
  traders.
- **An "(any)" follower goes to its leader's target** (Q7): market news's Target
  Industry for a headline, its Target Company for company news. Chatter has no
  target. With no target, two different ones, or a target outside the industry
  of an any-company-of-an-industry follower (D243), the validator refuses it.
  Read only from market news: a headline or company news drawn for an "(any)"
  slot has a target only at run time, and a follower's target must be knowable
  from the books.
- **Loops through either kind** are refused: `NewsContent.requires_loops` and
  `NewsGraph.would_loop` follow both lists.
- **Rules in one place.** `SameYearRules` (src/sim/) holds which kind may lead
  which and how a target is found, for the selector, the validator and the
  tool, so the chart never offers a link the validator would refuse.

**On the chart.** A box keeps Godot's own side dots on a second slot, on its
conditions label, with a port type of their own, so Godot joins a side dot only
to a side dot, and a color of their own. The arrow is drawn sideways with a head.
Arrange puts a follower in its leader's row, to its right: each row down is a
later year, and boxes side by side are the same year. The field shows as
**Requires Same Year** in the details panel and the Inspector, which is Godot's
own name for it, as every other field there is shown.

**Game rules:** none for the shipped books, which have no such links; the
seeded matches draw exactly the same news. Market news can never follow, so the
economy draws exactly as before. **The golden hash does not move.**

**Rules out:** a link between two lines of the same kind; a whisper in either
role; forcing a follower whose conditions do not fit; a target read from a
headline or company news.

### D245 - Every player hears one shared whisper and one of their own
**2026-11-28 · Accepted** (the owner's requirement; design §8.5, phase W1) · **amends** D205, D218

The owner asked that each player hear one whisper the same for everyone and one
whisper unique to them, with the squeeze and crash whispers exactly as they were.

- **The shared round** (`NewsSelector.shared_whispers_for`, `select_whispers`) is the
  old round with one ordinary whisper instead of two
  (`SHARED_WHISPERS_PER_YEAR` = 1): the same generator, the squeeze or crash whisper
  first, then one subject, source and line. That slot draws exactly what the first of
  the old two did, so **a seed's shared whisper is its old first whisper**
  (`test_the_shared_whisper_is_the_old_first_whisper`).
- **Each player's personal round** (`personal_whispers_for`,
  `select_personal_whispers`): `PERSONAL_WHISPERS_PER_YEAR` = 1 more, from a generator
  of its own seeded like the shared one with the player's id added
  (`personal_whisper_rng`). Its subject is picked evenly from every industry and
  company still trading **except** the shared round's subjects, the squeeze or crash
  whisper's included. Then a source and a line, as for any ordinary whisper.
- **It depends on the year, the draws and the player's id, and nothing else.** Not on
  who else is in the match or what they heard. So a player who leaves changes nobody's
  whispers, a rejoiner keeps its id (D111) and hears what it heard, and a promoted host
  hears its own as before. Two players can hear about the same subject, from different
  sources; making every personal subject differ would tie each player's whisper to the
  whole roster.
- **The bag** (D200): the shared round counts the shared rounds before it, as before. A
  personal round counts the shared rounds up to and including its own year, and that
  player's earlier personal rounds, never another player's.
- **What a player hears**, `whispers_for(state, year, player_id)`: the shared round with
  their personal whisper placed among its ordinary ones (D246). With no player named,
  the shared round alone, which is what tests of the shared round and anything that must
  be the same on every peer ask for.
- **Every player hears two ordinary whispers a round, as before**, plus the squeeze or
  crash whisper when there is one. A player alone in a match hears both (the owner took
  the recommendation).
- **Cached, never sent:** shared rounds on `EarningsMarket.whisper_rounds` as before,
  personal ones on `EarningsMarket.personal_whisper_rounds` by player id and year.
- Whispers move no price. The base game has no whispers. **The golden hash does not
  move.**

**Rules out:** a personal subject that must differ from every other player's (it would
depend on the roster); a personal whisper from the shared round's generator (it would
shift the shared whisper's draws); dropping to one whisper for a lone player.

### D246 - Nothing tells a player which whisper is shared
**2026-11-28 · Accepted** (the owner: players figure it out among themselves)

The proposal put a faint `PERSONAL` mark beside the personal whisper. The owner
rejected it: which whisper is shared and which is personal is **not labeled**, and
players work out who knows what by talking to each other.

- **No mark**, on the Market tab, in VIEW HISTORY or on the Company tab. A personal
  whisper is shown exactly as a shared one is: its source, its words, its tooltip
  (D239), its outcome once settled.
- **The order tells nothing either.** Always listing the personal whisper second would
  be a label by another name. So the squeeze or crash whisper comes first, as before,
  and the personal whisper is placed before or after the shared one by one last draw
  from the player's own generator (`WhisperRound.place`, `NewsSelector.heard_by`): a
  different way for each player and each round. The test checks both places occur.
- `WhisperRound.Line.heard_by` records whose a personal whisper is, for tests and the
  balance tool. No screen reads it.

**Rules out:** a mark or heading for the personal whisper; a fixed order.

### D247 - A personal whisper is private on screen, not on the wire
**2026-11-28 · Accepted** (the owner took the recommendation)

A personal whisper is worked out from the kept draws every peer holds and the player's
id, so any peer could work out anyone's. True secrecy was considered and cannot survive
host migration:

- If each player's whisper depended on a secret only the host held, a promoted host
  would need every player's secret to carry the match on, so the snapshot would have to
  carry them all, and every client receives the whole snapshot (D105).
- Sending each player only their own lines would make the host keep and resend every
  player's history at a rejoin, and a promoted host would have to rebuild them from the
  same public inputs.

So: **nothing new travels, and nothing shows another player's whisper.**

- Each screen asks for its own player only: the Market tab through the local player's
  id (`MarketTabs._local_id`), the Company tab through `TradeContext.player`. Another
  player's personal round is never worked out on a client
  (`test_no_screen_works_out_another_players_personal_whisper`, three players).
- **What a news line may require counts the shared whispers only**
  (`NewsSelector.shown_through`). Counting personal ones would make the news, which
  every peer must draw alike, depend on who asked about whom.
- Reading a rival's personal whisper would take a modified client, which could already
  work out next year's earnings from the kept draws (D205).

**Rules out:** host-held secrets per player; sending personal whispers only to their
player; personal whispers in the `requires` record.


### D248 - The balance tool hears personal whispers: WHISPER2 and `--personal-whispers`
**2026-11-28 · Accepted** (phase W1) · **extends** D234, D236

- **WHISPER hears what a player hears**: the shared round and its own personal
  whisper, by its player id (`NewsSelector.latest_whispers(state, &"WHISPER")`).
- **WHISPER2** plays exactly as WHISPER, as a second reader with its own personal
  whispers, so two readers in one match can be measured. Optional, like WHISPER.
- **`--personal-whispers=N`**: personal whispers a round (published 1; 0 = the
  shared ones alone). Through a trailing argument of
  `NewsSelector.select_personal_whispers`, as D236's levers are; no mutable static
  (D150). `--whispers=N` now sets the shared ordinary whispers (published 1).
  `--whispers=2 --personal-whispers=0` is the round as it was before D245.
- With every lever at its published value the tool's rounds, personal ones
  included, are the game's (`test_balance_smoke.gd`).

**Measured** (4,000 ten-year seeds, the default ten plus the readers named, on
the code of this change):

| Run | WHISPER | WHISPER median | TREND | Leader |
|---|---|---|---|---|
| Before D245: two shared (`--whispers=2 --personal-whispers=0`) | 37.5% | 25,902 | 17.4 | WHISPER |
| **W1 as shipped: one shared, one personal** | **37.2%** | 25,991 | 16.9 | WHISPER |
| Shared only (`--personal-whispers=0`) | 32.1% | 23,434 | 19.0 | WHISPER |
| Two readers, WHISPER and WHISPER2 | 24.7% and 25.5% | 26,596 and 26,623 | 13.1 | WHISPER2 |

- **W1 changes nothing for one reader** (37.2% against 37.5%, within the ±0.8
  points of one run's noise). As designed: a player still hears two ordinary
  whispers a round.
- **The personal whisper is worth about five points** to a perfect reader (37.2%
  against 32.1%): about what any one ordinary whisper is worth. It is a private
  edge, but no larger than the shared whisper it sits beside.
- **Two readers split the edge**: together 50.2%, each about a quarter, and no
  single strategy over 30%.
- **D238's 35.5% is 37.5% on today's code** with the same setup. Something
  merged since D238 moved it, most likely the news changes D239-D244, which change
  which lines are drawn; that was not traced. It is not W1: the first two rows run
  on the same code, and their market figures (splits, bankruptcies, bull years,
  squeezes) match.

Nothing in the game was tuned.

**Rules out:** a WHISPER that hears another player's personal whisper; a mutable
static for the personal count (D150).

### D249 - A whisper is about how next year moves, not about expectations
**2026-11-28 · Accepted** (phase W1b, stalkleheads-design.md §8.6, from manual section AJ) · **amends** D205, D239

The owner found in play that a Rock Solid whisper said a company would do "much
better than expected" and its price fell; the history said the whisper came true.
Both were right: the truth was growth against the regime's expectation, and in
DISTRESS a smaller loss is "much better". A player cannot tell a gain from a
smaller loss from those words.

- **A company whisper is about its change in value next year**: fair value times
  shares, so a split is no change, before market news, trading and any squeeze
  (`WhisperRules.company_change_percent`). Worked out from the kept draws (D205)
  and this year's record by the game's own code - `IndustryState.performance_after`,
  `CompanyState.replay_earnings`, `reprice` with no event and no flow - on a copy,
  so it is what the year will compute and the real state is never touched.
- **An industry whisper is about its whole performance next year**, the figure on
  the Industries tab, not the swing alone (the owner asked for positive or negative
  growth, not against expectations).
- **Five bands, `NewsBands.Outlook`**: falls sharply, falls, holds, rises, rises
  sharply. Edges: company ±5% / ±20%, industry ±3% / ±10%, inclusive on the HOLDS
  side (`WhisperRules.band_for`). Chosen so each band is heard 13% to 26% of the
  time; the news's ±3 / ±15 would have left a company's HOLDS at 8%.
- **The `outcomes` bits are unchanged** (same order as `Surprise`), so every line
  written keeps working: much worse is now falls sharply, and so on. The News Flow
  tab's ids and checkboxes use the new names; the industry placeholder lines were
  renamed to match. The owner's company lines were kept as written, though two
  still mention expectations. `Surprise` stays for the EARNINGS report.
- **On screen**: the tooltip says "{name} will rise sharply" and so on (placeholders
  for the owner's words); VIEW HISTORY gives the outcome with its figure, "Outcome:
  rose sharply (+24%)". The figure is kept on the round's line (`change_percent`)
  and shown only once the year has settled.
- **Sources, odds, weights (D238), shared and personal rounds (D245), squeeze and
  crash whispers (D214, D220): unchanged.** Same subjects and sources on every
  seed; only the truth, and so the band told, differs. Whispers move no price:
  **the golden hash did not move**.

**Measured.** A probe over 9,656 company-years (not kept in the repository): an
error-free whisper points the price's way 67% of the time on growth against
expectations, 89% on earnings, **93% on value**. The balance tool, 4,000 ten-year
seeds, the default ten plus the readers named:

| Run | WHISPER | WHISPER median | TREND | Leader |
|---|---|---|---|---|
| W1, before D249 (D248) | 37.2% | 25,991 | 16.9 | WHISPER |
| **D249** | **45.0%** | 31,560 | 14.1 | WHISPER |
| D249, two readers | 28.8% and 30.6% | 32,631 and 32,621 | 9.9 | WHISPER2 |

As predicted in §8.6, an honest whisper is now worth more. Market figures (splits
1.72, bankruptcies 0.29, bull years 0.566, squeezes 0.89) are those of the same
code without D249's truth, as whispers move nothing. **Nothing was retuned**: the
owner expects the source weights (D238, `--whisper-sources`) and odds
(`--whisper-odds`) to need adjusting, as a later step.

**Rules out:** a whisper about the price itself (needs next year's news, squeeze
rolls and players' trades, which cannot be known; a Rock Solid source would be an
oracle); a whisper about earnings alone (89% against 93% for the same work);
keeping expectations and showing them.

### D250 - Named sources, their claims, reputation and drift
**2026-11-28 · Accepted** (phase W2, stalkleheads-design.md §8.7, the owner's idea) · **replaces** §8.5's W2 and W3 · **amends** D205, D238 · **simplified by D251**, then **reversed by D252** (only fixed names kept)

- **Five named sources a match, one of each rating**, dealt from year 1's draws by
  their own generator (`WhisperSources.deal`): the ratings in a new order every
  match, a name each from the books' `source_names` (placeholders `SOURCE NAME 1`
  to `5` until there are five). **The rating is hidden.**
- **How often a source is heard is fixed by the rating it was dealt**, by D238's
  weights: a rating is rolled exactly as before (one draw), and the whisper comes
  from the source dealt it. So a drift never shows in how often a name turns up,
  and every seed hears the same subjects in the same order of sources.
- **Drift, not driven by the record**: at the end of each year from year 2, each
  source has `DRIFT_PERCENT` (10) chance to move one rating, up or down evenly,
  inward at an end. A whisper is bent by its source's rating when it is heard.
  A record-driven change was rejected (the owner chose this option): a lucky
  source getting luckier is positive feedback, and over a long match it makes
  oracles and noise.
- **The claim**: each whisper carries the rating its source claims
  (`WhisperSources.claim`): the truth with `CLAIM_HONEST_PERCENT` (60) chance,
  otherwise a better rating evenly, never worse. Shown under the name, "says:
  Rock Solid" (placeholder words). Two more draws from the round's generator,
  so which lines are drawn after the first whisper of a round can differ from
  before D250.
- **Reputation is each player's own** (`WhisperReputation.for_player`): the
  SOURCES list at the top of VIEW HISTORY counts the settled whispers that
  player heard - shared and their own personal - by source: heard, exact, one
  off, two or more off, a score (+2, +1, -1, -2, -4 by bands off, a plain sum)
  and the last three scores, newest first. No verdict word.
- **Squeeze and crash whispers unchanged**: no name, "Questionable".
- **Five sources for every length of match**: drift makes how much can be learned
  independent of length, so no second lever.
- **Nothing on the wire**: the table is worked out on every peer from the kept
  draws and the records; a rejoiner and a promoted host see the same.
  Whispers move no price: **the golden hash did not move.**

**Measured** (balance tool, default ten plus the reader named; 4,000 ten-year seeds
unless stated). WHISPER now learns each source from its own settled record
(recency weighted, from the five sources' average); WHISPER_TOLD reads the true
rating, the ceiling; WHISPER_BLIND trusts every source alike, the floor:

| Run | Reader's win share | Median | TREND |
|---|---|---|---|
| WHISPER_TOLD (ceiling) | 45.9% | 31,494 | 14.9 |
| **WHISPER, learning, drift 10% (as shipped)** | **45.2%** | 31,598 | 13.9 |
| WHISPER_BLIND (floor) | 44.7% | 30,873 | 15.1 |
| WHISPER, no drift | 44.7% | 31,404 | 14.3 |
| WHISPER, drift 25% | 45.5% | 31,972 | 13.9 |
| WHISPER and WHISPER2 | 28.9% and 30.4% | 32,899 and 33,112 | 9.9 |
| 30 years, 1,000 seeds: WHISPER / WHISPER_TOLD | 53.6% / 54.8% | | 9.4 / 9.5 |

**The finding: hiding the rating does not move the balance.** Ceiling and floor
are 1.2 points apart, within about two runs' noise (±0.8 each); drift from 0% to
25% changes nothing measurable. The tool's reader acts on every whisper that
points up and trust only orders them, so knowing whom to trust is worth almost
nothing to it: the edge (45%, D249) is in the whispers being right more often than
not, whoever says them. A human who refuses to act on a doubtful source may do
better or worse than this reader; the tool cannot say. **So reputation is a
feature of feel, not a balance lever**: the levers that move the edge are the
sources' odds and weights (`--whisper-odds`, `--whisper-sources`), which the owner
plans to retune. Nothing was retuned.

**Rules out:** a source's reliability changing by its record (above); weighting
how often a source is heard by its current rating (gives drift away); more sources
for longer matches; a verdict word beside a score; expecting hidden ratings alone
to cut the whisper reader's edge.

### D251 - Reputation is one earned word; no claims, no SOURCES table
**2026-11-28 · Accepted, then reversed by D252 the same day** (the owner, after seeing D250 on screen) · **simplifies** D250

The owner found D250's SOURCES table "gibberish" and the whole "wildly too
complicated": it should be a simple reputation - a source makes a claim, you judge
it, and its reputation goes up when it comes true and down when it does not. A
first redraft ("SOURCE NAME 3 (4 of 6 true)") was "very ugly, and extremely busy":
it should just say what the reputation is.

- **A whisper shows its source's name and, under it, one word**: the reputation
  that source has earned with this player, in the five rating words players
  already know (Rock Solid, Credible, Hit-or-miss, Questionable, Gossip). A
  tooltip on it says what it is.
- **Earned, not true** (`WhisperReputation`): every source starts at 0 points,
  Hit-or-miss, with every player; up one for a settled whisper that came true,
  down one for one that did not, kept within ±5 (`MOST_POINTS`). Two points a
  word: Hit-or-miss -1 to +1, Credible +2 and +3, Rock Solid +4 and up,
  Questionable -2 and -3, Gossip -4 and down. So one lucky call never makes
  a source Rock Solid, and a long run is lost in a few misses.
- **Came true means the direction was right** (`came_true`): said rise and it
  rose (either strength), said fall and it fell, said hold steady and it held.
- **Each player's own**, from the shared whispers and their own personal ones,
  as in D250.
- **The history** adds "Came true." or "Wrong." after each settled outcome:
  "Outcome: rose sharply (+24%). Came true."
- **Removed from D250:** the SOURCES table and its scores (+2/+1/-1/-2/-4),
  counts and last three; the source's claimed rating ("says: Credible") and its
  two draws; `--claim-honesty`.
- **Kept from D250:** five named sources dealt one of each rating, hidden; how
  often each is heard fixed by its dealt rating; drift at 10% a year, one step,
  never by the record; squeeze and crash whispers unchanged. The true rating and
  the earned word can differ: that gap is what a player judges.
- The balance tool's WHISPER now trusts a source by the word it has earned with
  it, as a player sees it. Whispers move no price: **the golden hash did not
  move.**

**Rules out:** a table of figures for reputation; "X of Y true" beside a name;
scoring by how many bands off; a source rating its own whisper; new words for
the earned reputation unless the owner writes them.

### D252 - Back to the shown rating; each rating is one named source
**2026-11-28 · Accepted** (the owner) · **reverses** D250 and D251, except names

The owner, after D251: named sources and reputation were "not working out quite as
I had hoped"; better to go back to a whisper and the reliability of its source.
But keep the sources named, "more for flavor than anything and maybe later if they
can be chatted with".

- **The game is as before D250**: every whisper shows its source's rating; how
  often each is heard and how far each bends the truth are D238's and D205's. No
  hidden ratings, no drift, no reputation, no "Came true / Wrong", no SOURCES
  table, no claim. `WhisperSources`, `WhisperReputation`, `--source-drift`,
  WHISPER_TOLD and WHISPER_BLIND are removed (the code is in git history at
  `51e879f` and `8124739`).
- **Each rating is one named source, the same every match**: Rock Solid is
  always the same person, and so on (`WhisperRules.source_name`). The names are
  content: one news book's `source_names`, five, Rock Solid first; until the owner
  writes them, `A. Whisper` (Rock Solid) to `E. Whisper` (Gossip).
- **A whisper's source column shows the name and, under it, the rating** in
  capitals and brackets: "B. Whisper" over "(CREDIBLE)" (the owner's format).
  The placeholder names are the owner's: `A. Whisper` (Rock Solid) to
  `E. Whisper` (Gossip).
  Squeeze and crash whispers come from the Questionable source, so they show its
  name too: with the rating on screen the name gives nothing away.
- A name is display only: no draw changes, so every seed hears exactly the
  whispers it heard before D250. **The golden hash did not move.**

**Balance.** D250 measured a reader told the true rating at 45.9% against 45.2% for
one that was not, so the odds-and-weights sweep made during D250 holds for this
system too; the retune is still open (stalkleheads-tuning.md).

**Also, from play:** the Market tab's whispers and VIEW HISTORY put the theme's
faint (dark green) rule between two whispers of one round, so a reader sees where one ends, and the bright
`SectionRule` between two years, as the owner's mockup showed.

**Rules out:** names dealt at random each match (a fixed person per rating is what
a later chat with them needs); hidden ratings and earned reputation, for now.

### D253 - Whisper odds and source weights retuned after D249
**2026-11-29 · Accepted** (the owner: "Apply it") · **changes** D205's odds, D238's weights

Whispers about value (D249) made a true whisper point the price's way 93% of the
time, against 67% before, and lifted the balance tool's WHISPER reader from about
37% of wins to 45.0%. D238's balance was measured before D249 and was never redone.

- **Odds** (`WhisperRules.ODDS`, true / one band off / two or more off): Rock Solid
  65/35/0, Credible 40/35/25, Hit-or-miss 30/35/35, Questionable 20/35/45, Gossip
  10/30/60. Every source tells the truth 20 points less often (Credible to Gossip
  the difference goes to two or more off); **Rock Solid is still never far out**,
  so its name keeps its meaning.
- **Weights** (`WhisperRules.SOURCE_WEIGHTS`): Rock Solid 5%, Credible 10%,
  Hit-or-miss 25%, Questionable 30%, Gossip 30%.
- **Measured** (4,000 ten-year seeds, the default ten strategies plus WHISPER):
  WHISPER 30.1% against 45.0%; `TREND` 19.2%, `LOWPE` 16.3%; 6 of 11 strategies
  winning at least 4%; `RANDOM` to the leader 0.59. The eight-run sweep is in
  stalkleheads-tuning.md. The same odds with Rock Solid 15% one band off measured
  29.3%, within noise.
- Odds and weights only change what a whisper tells, not which draws are made:
  whispers move no price, so **the golden hash did not move**.

**Rules out:** odds alone (s4, 32.8%) or weights alone (s1, 39.9%), each too weak;
55/35/25/20/10 (s7, 30.3%), the same effect with Rock Solid barely above even;
letting Rock Solid be two bands off.

### D254 - Dividers on the StalkleHeads tabs; only the Industries news scrolls
**2026-11-29 · Accepted** (the owner, after comparing before and after screenshots; asked for in play notes: blocks of text ran together)

The owner found the four tabs hard to read: one block of text ran into the next,
and on the desk it was hard to tell where one trader's chatter ended. Two lines now
break them up, both from the shared theme, and on INDUSTRIES only the news scrolls.

- **Two styles, defined once.** `SectionRule` (bright green, the overlay frame's
  color, 13 px tall with the line in the middle) divides the sections of a tab.
  `MinorRule` (dark green, the faint line color, 2 px) divides the items of one
  list. Both are `HSeparator` theme type variations in
  `assets/themes/stalks_theme.tres`. `SectionRule` already existed (D190); `MinorRule`
  is new and has the same line as a plain `HSeparator`, but its own name, so a
  later change to the base game's dividers (lobby, loan panel, results) does not
  change these, and a reader can search for it. A rule in a `.tscn` names its
  variation; one built in code comes from `src/ui/dividers.gd`
  (`Dividers.major()`, `Dividers.minor()`), which the Market tab's whispers now
  use too. No color is set on any node.
- **Where.** DESK page: bright over SHORT INTEREST and over CHATTER, dark between
  two traders' chatter. MARKET: bright between THE MARKET's figures and INDEX, BY
  YEAR (the right half's rules are D190's). INDUSTRIES: bright between the table
  and the industry below it; dark over FROM THE HEADLINES and over INDUSTRY
  REPORT. COMPANY: bright under the pinned title line, under the name line and
  description, under the earnings, ledger and yield, and under NEWS; dark between
  two traders in the NPC table. A section that is hidden takes its rule with it,
  so an empty slot still shows nothing (design §8.2).
- **Only the Industries news scrolls.** The tab was one `ScrollContainer`; now it
  is a `VBoxContainer`, and the right-hand column from WITHIN THE INDUSTRY down is
  a `ScrollContainer` of its own (`NewsScroll`). The table and the by-year chart
  stay put. The bar follows D174 (shown only when the news overflows, its width
  held). Picking another industry opens its news at the top.
- **Fit.** The tab's whole height is now on screen at once, so it must fit:
  `test_every_tab_fits_the_picture` still passes at 640 x 360. The rules add height
  in whole pixels; the tabs that grow (DESK, COMPANY) were already scrolling.
- **Checked by hand** as section AN of manual-testing.md: passed 2026-11-29.
- **Base game unchanged.** No base screen uses either variation; the golden hash
  does not move.

**Rules out:** color overrides per node; a rule above a hidden section; scrolling
the whole Industries tab, which carried the chart away with the news.

**How to revert.** This decision is a single commit. `git revert` of that commit
restores the tabs, the theme and these docs as they were.

### D255 - Trader placeholders by role; chatter names what was traded, by ticker
**2026-11-29 · Accepted** (the owner's request)

**Names.** Each trader's placeholder name is a letter and its desk role:
`A. Value`, `B. Value`, `C. Value` to `C. Short`, after the whisper sources'
`A. Whisper` (D252). A trader's role is its strategy, which never changes in a
match, so the role can be in the name. The DESK page's CHATTER list and the
Company tab's NPC ACTIVITY show it with the role in brackets,
"A. Value (Value)" (`SidePanel.trader_caption`), the role written as the DESK
page writes it. On the DESK page the name now wraps rather than being cut off,
since "A. Contrarian (Contrarian)" is longer than the panel's column.

**Chatter.** The `NPC CHATTER:` prefix is gone, and with it the trader's name
in the line, which sits under the name already. The placeholders say what was
traded: `Bought {bought}`, `Sold {sold}`, `Shorted {shorted}`,
`Covered {covered}`, `Held`. The four new tokens are the tickers (the board's
symbol) the trader traded that way that year, in board order, joined with ", ".
A long trader's buys are `{bought}` and its sales `{sold}`; a SHORT trader's
short sales are `{shorted}` and its buy-backs `{covered}`. A trader that bought
may also have sold what it held to pay for it: the BOUGHT line can name both.

**What each trader traded travels.** `NpcDeskYear.trades` records every
trader's trades by stalk as the desk makes them (`add_trade`, which also keeps
the net). Clients do not run the desk, so the year record (D178) gained a last
block: a count, then (trader position, board row, shares) per trade. Estimated at
about 36 trades a year, so about 40 KB more in a 99-year welcome; `test_wire.gd`'s
ten-player 99-year welcome stays under its 256 KB check. **Rules out** working
it out on the client from the traders' books, which would be a second
implementation of the desk (D178's rule).

**Unchanged:** every price, the desk's decisions and draws, the balance and the
golden hash. The desk's net shares are the sum of the trades, as before.

**Checked by hand** as section AO of manual-testing.md: passed 2026-11-29.

**The names are kept** (2026-12-20, the owner, D450). They are no longer
placeholders.

### D256 - Trader chat C1: the responder, its keywords and the ASCII check
**2026-11-29 · Accepted** (the owner asked for phase C1) · builds on D240

`NpcChatResponder` (`src/sim/`) works out a desk trader's reply to a typed
message, as npc-chat-feasibility.md §8.2 plans: topic from the words, case from
the state, line from the content, slots filled. Nothing on screen uses it yet
(C2-C4). Choices made while building it:

- **Keywords shipped** in `src/data/chat/keywords.tres` (`NpcChatKeywords`,
  table in the feasibility doc §5.4). "me" left out of MY_TRADES: "tell me what
  you own" is about holdings.
- **Topic order** is `NpcChatKeywords.ORDER`, not the topic enum's: questions
  (TIP first, then MY_TRADES before LAST_MOVE) before WHO_ARE_YOU, OFF_TOPIC,
  SIGN_OFF and GREETING, so a greeting in front of a question does not hide it.
- **A company is named** by its ticker, its whole name, or a word of its name
  of **five letters or more** that no other name has. Four let "your" and
  "from" name companies ("what's your strategy" would have been a question
  about the pillow company). A keyword never counts as a name.
- **MY_TRADES on a company the trader has no view on is DISAGREES.** A trader
  agrees only with buying what it holds or selling what it is against. One of
  the three cases had to take it; "not what I would do" fits a trader with a
  rule better than agreeing with anything.
- **Money is formatted by a function handed in**, because the game's one
  helper, `Palette.format_money`, is in the UI layer, which `src/sim/` may not
  use. C3 hands in `Palette.format_money` itself.
- **`{shares}` is the plain count**, as the Company tab's NOW column writes
  shares.
- **The validator** (`NpcChatContent`) now also refuses a line that is not
  plain printable ASCII, since a reply goes through the message book's
  cleaning (D193) and a curly quote would show as `?`; and checks the
  keywords: one lower-case word each, no word in two topics, none for COMPANY
  or NOT_UNDERSTOOD, at least one for every other topic but OFF_TOPIC.

**Tested** in `test_npc_chat_responder.gd`, on a played match: each topic from
its words, the order, companies by ticker, whole name and name word, each
case from the state, the bag, a trader's own line first, TIP's fallback, no
echo by fuzz over the shipped content, and asking every trader everything
leaving the match exactly as it was.

**Rules out:** matching phrases or word order beyond a company's whole name;
spelling correction; a stop-word list (the five-letter rule does that job).

### D257 - Exported Packed arrays default to `PackedStringArray()`, never `[]`

**2026-11-29 · Accepted** (the editor showed the shipped keywords as empty)

**What happened.** `src/data/chat/keywords.tres` holds every keyword, and
the game and the tests read them, but the editor's Inspector showed every
`Words` list as empty. Reloading the project and restarting the editor did
not help. The cause was the default in the script:
`@export var words: PackedStringArray = []`. In Godot 4.7.2 the editor does
not run scripts without `@tool`, and for such a script it dropped the
file's value for that field and showed the default instead. Other fields
(`topic`, the typed `Array[NpcChatKeywords]`) loaded fine.

**Proven** with the editor run headless on a copy of the project, loading
the file from an editor plugin: with `= []` every list came back empty; with
`= PackedStringArray()` every list came back as written. A two-script
scratch project showed the same.

**Decided.** An exported `Packed...Array` defaults to its own constructor,
`= PackedStringArray()`, never to `[]`. Fixed in `npc_chat_keywords.gd` and
in `news_book.gd` (`source_names`, which no book sets yet). Checked by
`test_conventions.gd`, which fails on an `@export` line with a Packed type and
`= [`.

**Why it matters.** Saving the file from the editor while it showed empty
lists would have written the empty lists over the real ones.

**Rules out:** `= []` on exported Packed arrays. Typed `Array[...] = []`
exports are unaffected and stay as they are.

**Follow-up, the same day: the export cache kept the empty lists.** After the
fix, an exported build still refused to start with "chat keywords: TIP has
none". Godot's export turns each `.tres` into a binary copy, cached in
`.godot/exported/`, and reuses the copy while the `.tres` file is unchanged.
It does not check the script. `keywords.tres` had been converted while the
script still said `= []`, so the cached copy had no words, and the fix to the
script did not replace it. Proven by exporting a copy of the project three
ways, as below.

| Script default | `keywords.tres` | Cached copy | Words in the build |
|---|---|---|---|
| old (`= []`) | as shipped | none | empty: this run made the stale copy |
| fixed | unchanged | the stale copy | empty: what the owner's build hit |
| fixed | changed | the stale copy | all of them |

Fixed both ways:

- The stale cache on the machine where it happened was deleted.
- `keywords.tres` was changed, so any stale copy anywhere is rebuilt. The
  change gives each block a readable name (`id="greeting"` rather than
  `id="Resource_kmxff"`), which the owner had also found unreadable.

exporting.md now explains the cache and how to clear it.


### D258 - Two more trader outcomes: SWITCHED and COVERED_AND_SHORTED

**2026-11-29 · Accepted** (the owner asked for both)

**The gap.** A desk trader holds one pick at a time. When the pick changes it
sells the old holding and buys the new one in the same year, but the desk
reported that year as BOUGHT, and the chatter said only "Bought GNKO". The
sale was invisible. SOLD was almost never used: a trader only got it when it
sold and then could not afford one share of its new pick. The SHORT trader
hid its buy-backs the same way behind SHORTED.

**Decided.** Two new values of `NpcTraderDefinition.Situation`:

- **SWITCHED**: sold something and bought the pick. BOUGHT now means it
  bought more of what it already held and sold nothing.
- **COVERED_AND_SHORTED**: bought back a short and shorted the pick.
  SHORTED now means it shorted without buying any short back.

Each trader file has a line for each, placeholders `Sold {sold}, bought
{bought}` and `Covered {covered}, shorted {shorted}`, for the owner to write.
A new outcome was chosen over a rule that drops ", sold {sold}" when nothing
was sold, so every line stays plain text with no special case.

**Where the old meaning is kept.** The Company tab's LAST YEAR column is
about what a trader did to *that* company, which is its pick, so it still
reads "Bought" for a switch and "Shorted" for a covered-and-shorted
(`MarketReadouts.situation_word`). The trader chat's LAST_MOVE answers a
switch as BOUGHT and a covered-and-shorted as SHORTED: the new position is the
move worth talking about, and the chat lines have no case for a switch. The
year digest counts a switch as buying the desk's pick.

**Nothing moves.** The values are added after HELD, so numbers already
saved in `.tres` files and sent in the year record keep their meaning. The
outcome is a label on what the desk did: no decision, draw or price
changes, and the golden history test passes unchanged.

**Rules out:** a trader doing more than one thing a year beyond these pairs;
the desk's trading is unchanged.

**Checked by hand** as section AP of manual-testing.md: passed 2026-11-29, once the stale export cache was cleared (D257).

### D259 - Trader chat C2: the chat loads and is checked with the StalkleHeads content

**2026-11-29 · Accepted** (the owner asked for phase C2) · builds on D240, D256

`ContentLibrary.load_fundamentals` now reads `src/data/chat/` into
`ContentLibrary.chat` (an `NpcChatContent`), and `ContentLibrary.validate()`
adds the chat's problems to its errors. Choices:

- **Same loader as everything else.** `NpcChatContent.load_dir` used to read
  only files ending `.tres`. An exported build renames them (`.tres.remap`,
  `.res`), so the chat would have loaded empty in an export. Both now go
  through `ContentLibrary.load_all`, which handles that, as every other
  content folder already did.
- **Skipped with no traders.** The chat check runs only when the library has
  traders, as the desk checks do. The base game has none and loads no chat.
  Tests that build a small library of companies only are unaffected.
- **Not in the content key.** `EarningsMarket.content_key_of` reads the
  market, and the chat is never put in the market, so two players with
  different chat files can still play together. A test pins it.
- **Chat problems are errors, not warnings.** A missing reply is a gap a
  player would see, the same standard as the news.

**Rules out:** a separate loading path for the chat; sending the chat over
the network: each machine reads its own files.

### D260 - Trader chat C3: a message to a trader is answered by the session

**2026-11-29 · Accepted** (the owner asked to continue after C2) · builds on D240, D256, D259

`GameSession.send_message` to a desk trader now records the message, works out
the trader's reply with `NpcChatResponder`, and records the reply as received,
all on the sending machine. Choices:

- **In the base `GameSession`**, not in each kind of session. Nothing goes to
  the host, so local, hosting and joined behave the same, and one code path
  serves all three. The base class now holds the content library
  (`_library`), which host and client sessions already kept and the local
  session now keeps too.
- **A trader is an id on the desk** (`is_trader`). Trader ids cannot look like
  a player's or the room's, so no flag or prefix is needed. A client that sends
  a trader id to the host over the network is refused by `why_not_relay`, as
  any non-player is.
- **Same cleaning and send limit** as messages to players, and the reply is
  unread until the chat is opened, so the tab's dot works unchanged.
- **The chat's generator is its own, seeded at random** when the responder is
  made. Replies are outside the game, so they need not repeat between runs or
  agree between machines.
- **The responder is remade if the library's chat was replaced**, which
  happens on a joining client when its library is topped up for StalkleHeads.
- **Money is formatted by `Palette.format_money`, handed in by `Main`**
  (`use_money_format`), because `src/net/` may not reach the UI layer. Without
  it, as in tests that build a session directly, money is a bare number.
- **This player's trade is told to the session** (`note_own_trade`) and kept
  with the year it was made in. A trade from an earlier year counts as none,
  which is how "forgets them when a year is played" is done, with no signal.
  The gameplay screen calls it in C4; until then MY_TRADES always answers as
  if the player had not traded.

**Tested** in `test_messages.gd` and `test_messages_wire.gd` (testing.md,
"Private messages").

**Rules out:** relaying trader messages through the host; a trader chat that
differs between kinds of session.

### D261 - Trader chat C4: the traders on the MESSAGES tab

**2026-11-29 · Accepted** (the owner asked for phase C4) · builds on D240, D260

The MESSAGES tab lists the 24 desk traders under the players, beneath a
heading, and a trader's chat works like any other. Choices:

- **The heading is DESK**, the same word as the side panel's page about the
  traders. The owner chose to keep it on 2026-11-29. It is one constant,
  `MessagesTab.DESK_CAPTION`.
- **The list shows the trader's name** ("A. Value"); the chat's header and the
  button's tooltip add the role ("A. Value (Value)", `SidePanel.trader_caption`,
  as the desk and Company tab write it). The name already carries the role
  while names are placeholders, and the column is narrow.
- **Desk order**, the traders' id order, as everywhere else they are listed.
- **No BLOCK?** in a trader's chat: blocking is about people (D196), and a
  trader only ever answers what it is asked.
- **Listed in a solo game too.** The traders are there to talk to whether or
  not anybody else is.
- **The player's trades reach the chat from the gameplay screen.** It keeps a
  copy of this player's holdings, and when the player changes it tells the
  session about any holding that moved (`note_own_trade`), then takes a new
  copy. It takes one after every year as well, so a split or a bankruptcy is
  never told as a trade. This needs no change to any session or to the wire.
  Known limit: a client that rejoins sees its holdings arrive as a change, and
  the chat may take that as its latest trade until the player trades again.

**Seen:** `tools/messages_shot.tscn`, frame 41, rendered on 2026-11-29: the
DESK heading and the traders under the players, a trader's chat with its
replies and no BLOCK?. **Tested** in `test_messages.gd` (testing.md, "Private
messages"). **Checked by hand** as manual-testing.md section AQ: passed 2026-11-29.

### D262 - Trader chat: a typing pause before a reply, OFF_TOPIC words, no yearly line

**2026-11-29 · Accepted** (the owner's answers to D240's questions) · builds on D240, D260

- **A trader may say what it holds.** HOLDINGS and COMPANY `likes` stay as
  built.
- **No yearly line in a trader's chat.** For now a trader speaks only when the
  player writes to it first; its yearly chatter stays on the desk and the
  Company tab.
- **A reply is "typed".** Under the chat the trader's name shows with one, two,
  then three dots, over and over ("A. Value..."), until the reply appears. The
  owner asked for this, and for a longer reply to take longer: 0.6 seconds
  plus 0.04 a character, at most 4 (`Main.TRADER_*` constants), so about 1.6
  seconds for a 25-character reply. The reply is worked out when the message
  is sent and shown later, through a `SceneTreeTimer`; a session freed in
  between takes its timer's connection with it, so a late reply never reaches
  another match. Who is typing is kept in the `MessageBook` as a count per
  trader, since a second message can go before the first is answered; a book
  handed to a new session after a host migration forgets it, because those
  replies will never come. The session's pause is zero unless the screen host
  sets it, so tests and tools answer at once.
- **OFF_TOPIC has words** (npc-chat-feasibility.md §5.4): weather, food, sport,
  films, music, politics, family and the like. They are matching data, not
  lines a trader says. None is a word of a company's name or a ticker, because
  a keyword never names a company; `test_npc_chat.gd` checks it. Words often
  about the game too ("game", "work", "hot", "show") were left out, since
  OFF_TOPIC is tried before SIGN_OFF and GREETING.

**Tested** in `test_messages.gd` and `test_npc_chat.gd` (testing.md). **Checked
by hand** as manual-testing.md section AR: passed 2026-11-29.

### D263 - Trader chat: suggested messages behind /? and a ? button

**2026-11-29 · Accepted** (the owner asked for it, from a mockup) · builds on D240, D261

In a desk trader's chat, a **?** button beside SEND, or typing `/?` alone in
the box, opens a list of suggested messages under the conversation. Clicking
one, or reaching it with Up and Down and pressing Enter, puts it in the box and
closes the list; nothing is sent until the player presses Enter or SEND again.
Escape closes the list and clears the `/?`. The box's placeholder says
"Type here, or /? for ideas". "for suggestions" was tried and cut off in a
1280x720 window, so the owner chose this.

- **Trader chats only.** In a chat with a player, the room or your notes there
  is no button and `/?` is ordinary text: the suggestions are things only a
  trader understands.
- **One suggestion per topic**, OFF_TOPIC and NOT_UNDERSTOOD left out, in
  `NpcChatSuggestions.TEXTS` (`src/sim/`), worded after the owner's manual
  testing. They are explanatory text, chosen for what the keywords read, so
  they are not flavor text. The COMPANY one names the company at the top of
  the board by its ticker.
- **Checked against the shipped keywords** by `test_npc_chat_suggestions.gd`:
  each must be read as its own topic, so changing a keyword cannot quietly
  make a suggestion ask something else.
- **The list is plain Buttons in the chat panel**, not a popup, so it is laid
  out by the panel's containers and keeps the focus in the box. They are
  styled not to look like buttons, at the owner's word after seeing the first
  build: gray-green text in the color of the box's own hint, on the input
  box's dark panel (theme variations `SuggestionBox` and `SuggestionItem`),
  with the reached or hovered one on a dim green bar in white.
- **Not slanted.** An italic made by slanting Terminus was tried and dropped
  by the owner: it looked odd in this pixel font. (It needed a second import of
  the font with its built-in bitmaps off, since Godot draws those and they
  ignore a slant; that file was removed with it.) The keys are
  taken in the box's `gui_input` and accepted there, so Enter chooses rather
  than sends.

**Rules out:** the topic name beside each suggestion (shown in the mockup only).

**Seen:** `tools/messages_shot.tscn`, frame 46. **Tested** in
`test_npc_chat_suggestions.gd` and `test_messages.gd` (testing.md). **Checked by
hand** as manual-testing.md section AS: passed 2026-11-29.

### D264 - A year on the Company tab's charts is as wide as the whole match makes it
**2026-11-29 · Accepted** (the owner, after comparing before and after pictures; asked for in play notes, with screenshots)

The Company tab's five charts (PRICE, SALES, MARGIN, PER SHARE, P/E) divided their
width among the years played so far. In year 1 two years filled the chart and the
bars looked stretched; every year after, each year grew narrower. The Industries
chart does not do this: its bars have a fixed width and it grows rightward.

- **Each year is as wide as it would be with the whole match drawn.** The Company
  tab tells the chart how many years the match will show
  (`DrawnChart.set_minimum_slots`): the match's length plus year 0, or the length
  alone for PRICE, whose first candle is year 1. The years fill from the left and
  the chart grows rightward; a year's width never changes during the match.
- **At most 20 years** (`CompanyTab.CHART_YEARS_AT_MOST`), the owner's figure, so
  year 1 of a forty-year match is not a sliver. A match longer than 20 years is laid
  out for 20 until it has played more; from then on its years share the width, as
  every year did before.
- The plot itself does not move or resize; only where each year is drawn changes.
  An empty slot to the right of the latest year shows no tooltip.
- **The bottom line stops at the latest year** (the owner, after seeing the first
  pictures): the line along the bottom, or along zero, ends at the right edge of
  the latest year's slot instead of running on across the empty ones. This holds
  for every drawn chart; on a full chart it ends a few pixels short of the plot's
  edge, where integer slot widths leave a remainder.
- **The chart's bottom line is on the ledger's Total line.** It was one pixel row
  below the line under WHY THE PRICE MOVED's Total. The ledger is the same height
  every year (D125), so the Company tab measures it once and puts the chart's
  plot bottom on that row (`DrawnChart.set_plot_bottom`); the chart keeps its
  size, so switching views still moves nothing below (K2).
- `DrawnChart` with no minimum behaves as before, so the Market tab's index chart
  is unchanged. Presentation only: no game state, and **the golden hash does not
  move**.

**Checked by hand** as section AT of manual-testing.md: passed 2026-11-29.

**Rules out:** shrinking the chart's own width (its height and width are the
earnings table's, so switching views moves nothing below it, manual-testing.md K2);
a fixed width per year in pixels, which would not fit a long match.

**How to revert.** This decision is a single commit. `git revert` of that commit
restores the charts and these docs as they were.

### D265 - Trading on margin in StalkleHeads: which option, and does it replace the loans?
**2026-11-29 · Accepted (option (b), replacing the loans in StalkleHeads); built in M0-M5 (game-rules.md §9.7)** · full study in margin-trading-study.md, build plan in its §11

**Answered.** Asked "Do you accept option (b), a margin account at 1.5x and 8%,
replacing loans in StalkleHeads?", the owner answered "Yes, plan the build". The
build is planned as phases M0-M5 in margin-trading-study.md §11. What follows is the
question as it was put.

**The question.** The loans were meant to stand in for trading on margin. Should
StalkleHeads do it properly, and how? Study §5 sets out three options: (a) keep the
loans but cap them at half of what a player's stalks are worth; (b) a margin account:
one balance with no term or minimum, interest only, a margin call when equity falls
below a share of holdings at a year end, and a forced sale if the call is not cleared
in the next trading window; (c) automatic deleveraging: BUY borrows within one limit
and the bank sells the excess at every year end, with no call state.

**Recommended: (b), replacing the loans in StalkleHeads only.** It is the only
option where the risk comes from prices, which the player can read, rather than from
a payment calendar. The lobby's loans switch would turn the margin account on or off
in this mode; `LoanState`, `LoanRules` and the base game's loans stay unchanged, behind
a `GameSettings.margin_enabled` toggle that `MatchSetup` sets, as D159 does. The
golden hash must not move.

**Would rule out.** Two ways to borrow in one match. `multiple_loans_enabled` (D159)
would no longer be set for StalkleHeads.

**Also found.** The loan dialog never offers a second loan after the first is settled,
even in StalkleHeads where D159 allows one (`LoanPanel.refresh` hides BORROW once any
loan exists). Not fixed by the study; (b) would make it moot.

### D266 - Margin: the borrowing limit, maintenance, the level a call clears at, the rate
**2026-11-29 · Accepted as recommended; built in M0-M5 (game-rules.md §9.7)** · margin-trading-study.md §6, §8

**Answered** in the same answer as D265: 1.5x and 8%, with the recommended call at 30%
cleared at 40%. Phase M0 re-measures them at 4,000 seeds before any game code is
written, and stops for the owner if the leading strategy gains more than a point.

**Measured, M0 (2026-11-29).** TREND borrowing alone at 1.5x and 8%: 28.8% of
ten-year matches against 29.1% without, on the same code (after D272) at 4,000 seeds.
The gate passes and the numbers stand. Everyone borrowing: TREND 31.2%, recorded and not
acted on (stalkleheads-tuning.md, "Trading on margin, phase M0").

**Recommended:** margin owed at most **50% of equity** (1.5x leverage); a call when
equity is below **30%** of holdings value at a year end; a call cleared at **40%**;
interest **8%** a year on margin owed, added at year end, truncated.

**Why.** A leverage probe on the balance tool (study §6, tool-only overrides as D150
requires, 1,000 seeds a row) found that leverage pays the leading reader in a
winner-takes-all ranking even when it loses money on average. With TREND alone
borrowing: 1.25x at 6% (about today's loans) wins 32.1% of ten-year matches, 1.5x at
6% 33.7%, 2x at 6% 34.3%; **1.5x at 8% wins 29.1%**, level with the 29.0% of no
borrowing; at 10% it wins 25.2%, so a rational leader would not borrow at all. A
borrowing RANDOM gains at 6% (9.7% to 11.3% at 1.5x) and loses at 10%. The rate is
the cap that works; the limit and maintenance mainly decide how hard a crash bites.
40% rather than 30% to clear a call, because clearing only to 30% put the
prototype's player straight back into a call the next year from interest alone.

**The alternative the owner may prefer.** 6% at 1.25x, the closest to today's loans,
accepting about three points on P4 (which today's loans already cost, unmeasured).

**Must hold whatever is chosen:** the rate stays above BERRY BONDS' 3% yield, or
borrowing to hold the bond is free money.

### D267 - Margin calls: when enforced, what is sold, what being wiped out means
**2026-11-29 · Accepted as recommended; built in M0-M5 (game-rules.md §9.7)** · margin-trading-study.md §5 (b)

**Answered.** Asked "Do you accept D267-D270 as recommended?", the owner answered
"Yes, accept all". What follows is the recommendation as it was put, now the rule.

**Recommended.** The maintenance check runs at step 11 of the StalkleHeads year, where
loans run now, after interest. A player below 30% is in a margin call. During the next
trading window they may sell and repay but not buy, and the amount to clear the call
never changes, since prices do not move until the year ends. If they ready without
clearing it, then before anything else in the next year advance (a new step 0) stalks
are sold at the prices they saw, **largest holding by value first**, whole shares
rounded up, until equity is 40%; the money repays margin owed. READY asks first, as
the loan payment prompt does (D53), and never blocks. A player at 0 equity or below at
step 11 is **wiped out**: everything sold at once, the rest written off, bankrupt,
as a third missed loan payment makes a player now.

**Why.** It is the fair version of the rule that the game never penalizes a player for
something it hid from them (game-rules.md §9.5): the call is visible a whole window
before anything is sold, and the sale is at prices the player saw. A call is a readout
of cash, holdings, prices and margin owed, never stored, so a promoted host and a
rejoining client see the same call. An away player is sold only as much as needed,
which is kinder than the loans, where every year away is a missed payment.

**Alternatives.** Option (c)'s immediate sale at step 11 with no window; a debt that
survives a wipe-out as negative net worth.

### D268 - Margin: does BUY borrow automatically?
**2026-11-29 · Accepted, amended twice the same day; the second amendment is the rule, built in M2 and M4 (D274)** · margin-trading-study.md §5 (b), §10

**Added after M5 (the owner asked: is the player told the switch exists?).** With the
switch off, a BUY over cash grays the button, so it cannot ask a question when clicked.
Instead the grayed button's tooltip names the switch whenever buying power would cover
the buy. In the owner's words (second manual run): 'This BUY costs $X, but you only
have $Y in cash. Tick the "Buy on margin" option in the MARGIN menu to enable buying
on margin.' ("buying on margin" is the usual term for buying with borrowed money, so it
replaced the owner's "borrowing on margin".) Past buying power the switch would not
help, so the tooltip is the plain refusal. A match without margin never shows it.
The wording is the screen's (`GameplayScreen.SWITCH_HINT`, built in
`_why_not_buy_mine`), because it shows money as $X,XXX and only the interface formats
money; the host's refusal stays the plain "That costs X, and you have Y."

**Changed after the third manual run of AU (2026-11-30): the quantity box counts margin
with the switch on.** The owner found it hard to tell how many shares could still be
bought once cash was spent: the box's number and its tooltip both said 0. Now, with the
Buy on margin switch on, a box whose most-affordable number is larger with buying power
than with cash shows the larger one (`MarginRules.max_affordable_on_margin`: buying
power divided by the price), drawn in a grayed red (`Palette.MARGIN_HINT`, the theme's
`MarginLineEdit`) so it reads as "on margin", and its tooltip says "Most you can afford
on margin". With the switch off, or where cash buys as many, the number is what cash
buys, in the ordinary gray, as before. Showing it whenever it is larger, not only once
cash is down to nothing, means the number on the box is always the most a BUY can take
right then. This reverses the line above that kept Max at cash: that line was there so
nobody borrowed without knowing, and the switch and the first-BUY question now do that.

**Narrowed the same day, at the owner's request: the red number only where cash buys
none.** The owner did not want the red number whenever margin buys more: "If you have
cash, it should show the max you can buy in cash. If you have no cash, then the max with
your margin." So, with the switch on, a box shows what cash buys while cash buys at
least one share of that company, in the ordinary gray; only where cash buys none does it
show what buying power buys, in red. "No cash" is per company: $50 left buys none of a
$118 stalk, so that box turns red while a $42 one still shows 1. The owner asked whether
holding Shift or Ctrl should reveal the margin number while cash remains. Not built: a
held key is something a player has to be told about, and nothing on the screen would
tell them. Instead, the tooltip carries both while cash is shown ("Most you can afford:
5", then "On margin: 8"), so hovering, which the player already does to read the
number, gives the margin figure.

**The rule (second amendment): buying on margin is a switch, off by default, and the
first borrowing BUY asks.** The owner's words: "First time a user buys go into margin,
prompt them. Include a check box for 'don't show again'", and "have an option in the
'margin' UI to enable buying on margin. It is off by default, even if the game supports
margin/loans. Players have to choose to turn it on".

- The margin account dialog has a switch, **Buy on margin**. It is **off** for every
  player at the start of every match, whatever the lobby set.
- **Off:** BUY never borrows. A BUY that costs more than cash is refused exactly as it
  is today. The dialog's BORROW box still borrows cash explicitly; the switch is only
  about BUY.
- **On:** a BUY that costs more than cash, but is within buying power, borrows the
  difference. The **first** time a BUY would borrow, the confirmation (`ConfirmPanel`,
  D53) says how much it borrows and at what rate, with **Go back**, **Buy on margin**
  and a **Don't show again** check box. Ticked, later borrowing BUYs go straight
  through. Unticked, it asks every time.
- **Don't show again** is a local setting kept between matches, like the year in
  review's. The switch is not: it starts off in every match.
- The quantity box's **Max** stays at what cash buys, either way. *(Changed after the third manual run: with the switch on it counts margin; see the addendum.)*
- **The host never borrows for a player who has not switched it on.** A BUY request
  carries whether this player allows borrowing on it, so the switch needs no new match
  state and nothing else on the wire. The host still validates the buy and the
  borrowing; the purchase and the borrowing land together or not at all.

**Why it fits the plan.** Nothing in the rules (§5 (b)) changes: buying power, calls
and interest are the same, and a player who never touches the switch can still borrow
in the dialog. It is option 1 below plus a default that keeps BUY exactly as today
until the player chooses otherwise, which also answers the owner's lean toward option
3. Built in M2 (the request flag, the host check) and M4 (the switch, the prompt).

**History.** The first amendment and the question behind it, kept as they were put:

**Answered.** Asked "Do you accept D267-D270 as recommended?", the owner answered
"Yes, accept all".

**Amended: a BUY that would borrow asks first.** The owner then asked whether a buy of
$101 with $100 of cash would put a player $1 in debt without their knowing. As first
written, it would have. Three fixes were offered: (1) a confirmation before any BUY
that would borrow; (2) a margin switch on the Exchange; (3) borrowing only in the
dialog. The owner answered "Go with option 1, the confirmation. 3 sounds like a better
solution to me though". So the rule is:

- A BUY within cash works exactly as now and never asks.
- A BUY that costs more than cash, but is within buying power, opens the existing
  confirmation (`ConfirmPanel`, D53) saying how much it borrows and at what rate, with
  **Go back** and **Buy on margin**. Nothing is borrowed until the player confirms.
- The quantity box's **Max** stays at what cash buys (*changed: see the addendum*). A player borrows on BUY only by
  typing a larger amount and confirming.
- The host still validates the buy and the borrowing; the confirmation is the client's.
  A buy that borrows is sent as one request, so the purchase and the borrowing land
  together or not at all.

Asked once more whether to keep option 1 or switch to 3, the owner answered "Keep
option 1". Option 1 is the rule.

**If option 3 is preferred later:** remove the margin branch
from `MatchAuthority.buy` and the confirmation; borrowing stays in the dialog's BORROW
box, and buying power becomes information only. Every other margin rule is unchanged,
so the switch is small at any phase.

The original recommendation, as it was put:

**Recommended: yes.** A BUY that costs more than cash borrows the difference if it is
within buying power (cash plus what could still be borrowed), checked on the host by
`MarginRules` and by the same function in the client's pre-check. The dialog keeps a
BORROW box for explicit borrowing. `TradeRules` itself is unchanged: the margin
branch is in `MatchAuthority`, behind the toggle.

**Why.** Otherwise BUYING POWER on the side panel would show money BUY refuses to
spend. Real margin accounts borrow on purchase.

**Alternative.** Borrowing only in the dialog, as the loans do now: smaller, but the
player has to borrow and then buy, and buying power is only informational.

### D269 - Short selling stays closed to players
**2026-11-29 · Accepted as recommended; built in M0-M5 (game-rules.md §9.7)** · margin-trading-study.md §7

**Answered.** Asked "Do you accept D267-D270 as recommended?", the owner answered
"Yes, accept all". What follows is the recommendation as it was put, now the rule.

**Recommended: players still cannot short** (design §14 q10, D164), even with a margin
account. With prices checked only at year end, a short in a squeezed company (D213,
D220) could be wiped out in one step with no chance to act, and a short's loss has no
limit. Option (b) is the foundation if shorting is ever wanted: a short would be a
negative holding in the same account with its own maintenance. That would be its own
study and its own balance probe.

### D270 - Margin: are calls public, and do forced sales move prices?
**2026-11-29 · Accepted as recommended; built in M0-M5 (game-rules.md §9.7)** · **privacy half changed by D339 (2026-12-04): calls, forced sales and wipe-outs are now announced to everyone** · margin-trading-study.md §5 (b), §12 E

**Answered.** Asked "Do you accept D267-D270 as recommended?", the owner answered
"Yes, accept all". What follows is the recommendation as it was put, now the rule.

**Recommended.** A player's margin account, calls and forced sales are shown to that
player only: in their side panel, their dialog and the YOUR MARGIN ACCOUNT section of
their year in review. A forced sale is a trade like any other, so it enters that year's
order flow (D171) and pushes the price down a little, within the 5% clamp.

**Why.** Holdings are not shown to other players today. If holdings become public (a
future wish), announcing calls is the natural next step and adds pressure, but not a
cap on leverage. Recording forced sales as flow is what a real liquidation does and
needs no new rule.

### D271 - A balance-tool lever for a squeeze chance that rises with short interest
**2026-11-29 · Accepted** (the owner asked for it) · **extends** D166, D213

The owner asked whether a company 75% shorted is more likely to be squeezed than one
10% shorted. It is not: the chance is a flat 25% in any year something is flagged
(`ShortInterestRules.squeeze_chance_percent`). Only which company is hit, the most
shorted, and how far it jumps depend on the short percent.

**The seam.** `EarningsYearResolver.squeeze_chance_percent` gained a trailing
`top_short_percent`, the most shorted flagged company's short interest, which the
game ignores. The resolver now works that company and its percent out before the
roll instead of after; the roll was already drawn, so the stream is unchanged and so
is the golden hash. `--squeeze-chance-curve=P1:C1,P2:C2` sets a chance from C1 at P1
to C2 at P2, flat beyond each end; with nothing flagged it is still 0.

**Measured** (4,000 ten-year seeds on `d8bb548`, the default ten): flat 25%,
`TREND` 29.6%; 25% rising to 50% at 75% shorted, 29.6% with more squeezes (1.04 a
match from 0.88); the chance equal to the short percent, 28.0%. Table in
stalkleheads-tuning.md, lever 0. Nothing changed in the game.

**Rules out:** a mutable static for the chance (D150).

### D272 - The squeeze chance rises with short interest
**2026-11-29 · Accepted** (the owner's choice) · **changes** D165, D213 · design §5.3

The chance of a squeeze in a flagged year was a flat 25%, the same for a company 10%
shorted as for one 75% shorted. It now follows the most shorted flagged company's
short interest: 20% at 10% shorted (the flag), rising in a straight line to 50% at 75%
or more, rounded down (`ShortInterestRules.squeeze_chance_percent`,
`SQUEEZE_CHANCE_PERCENT`, `SQUEEZE_CHANCE_MAX_PERCENT`,
`SQUEEZE_CHANCE_MAX_AT_PERCENT`). With nothing flagged it is still 0.

**Why.** The owner saw a company 75% shorted and expected it to be likelier to be
squeezed than one just flagged. A heavy short is now close to a coin flip, and a
light one a little less likely than before.

**Measured** (4,000 ten-year seeds, the default ten): `TREND` 29.1%, from 29.6% with
the flat 25%; seven contenders from six; 0.91 squeezes a match from 0.88. P4 holds
by 0.9. The roll is drawn every year as before, so the random stream is unchanged.

**Rules out:** a flat squeeze chance. `--squeeze-chance=N` still measures one.

### D273 - A margin call is a stored flag plus a readout; selling settles it
**2026-11-29 · Accepted** (a build decision in phase M1) · margin-trading-study.md §5 (b), `src/sim/margin_rules.gd`

**The decision.** `PlayerState.margin_call` records one thing: this player was put in
a call at the last year end. Whether the call is **still open** is a readout,
`MarginRules.is_in_call`: the flag, and equity still below 40% of holdings. The flag
is set or cleared at every year end and cleared by the forced sale at the next year's
start.

**Why a flag at all.** The study wanted the call to be purely a readout of cash,
holdings, prices and what is owed, recomputed on every machine. That cannot carry
the accepted rule (D266) that a call is made below 30% and settled only at 40%:
between the two, the same figures mean "still in a call" for a player who was called
and "fine" for one who was not. One boolean is the least state that tells them apart.

**Why settling is a readout.** Selling raises equity's share of holdings even with no
repayment, because the cash from a sale counts in equity and not in holdings. So a
player who sells the call amount has settled the call; repaying afterwards only turns
that cash into less owed. Had settling been a stored event, triggered by repaying, a
player who sold enough would still have been refused every BUY until they found the
repay box. The screen can still say "sell and repay"; either order works.

**What follows.** While the flag is set and the call is settled, a BUY that would take
equity back below 40% is refused ("That would put you back in a margin call."), or a
player could settle by selling and undo it by buying. Borrowing cash does not move the
ratio and is allowed once settled. The flag must travel with `margin_owed` in the
snapshot (phase M3), so a promoted host and a rejoining client know about the call.

**Rules out.** A call that is purely recomputed; a call settled only by repaying.

**Revisit if.** The call and the clearing level are ever made the same number, when
the flag would carry nothing a readout does not.

### D274 - Margin on screen: the lobby's Loans switch, the call's wording, the switch's home
**2026-11-29 · Accepted** (build decisions in phase M4) · margin-trading-study.md §12, `src/sim/match_setup.gd`, `src/ui/screens/gameplay/gameplay_screen.gd`

**The decisions.**

1. **The lobby's Loans switch turns the margin account on in StalkleHeads.**
   `MatchSetup.apply_mode_rules` sets `margin_enabled` and clears `loans_enabled`
   when a StalkleHeads match is created with Loans on (D265: margin replaces the
   loans in this mode). Written to give the same answer when run twice, because a
   rematch runs it again on settings that already have loans off. With Loans off
   there is neither. The switch's label is unchanged for now; it still says
   **Loans**.
2. **The call is worded as "sell", not "repay".** The mockups (§12 B2, C) say
   "repay $2,760". Under D273 a call is settled by selling: repaying from cash
   lowers what is owed and cash by the same amount and leaves the equity ratio
   where it was. So the dialog, the reminder line and the year in review say
   "Sell $2,760 of stalks", and the dialog's big button is always **Repay all**
   (as much as cash allows), never "Repay the call", which would have repaid
   without settling anything. *(Replaced after the third manual run: see below.)*
3. **The Buy on margin switch lives on the playing screen**, as a plain variable
   set false whenever the screen attaches to a session. Every match builds a new
   screen, so it starts off in every match (D268) with no match state and nothing
   on the wire; the BUY request carries it as `allow_borrow`.
4. **The first borrowing BUY's question has its own panel**, a second
   `ConfirmPanel`, because the first one's two answers are already wired to "ready"
   and "pay first". `ConfirmPanel` gained an optional Don't show again box. The
   choice is `UserSettings.confirm_margin_buys`, saved when the player confirms
   with the box ticked (Go back keeps nothing), and Settings has the way back, as
   the year's news does (D102).
5. **READY's question names what the forced sale would raise**, from
   `MarginRules.forced_sale_value` (the plan's proceeds, shares rounded up), not
   the call amount, so the figure is the one the year in review will show.
6. **EQUITY % shows only while something is owed**; BUYING POWER whenever the
   match has margin. With nothing owed no call can come, and a line that always
   read 100% would be noise.

**Rules out.** A separate lobby switch for margin in this mode; "Repay the call".

**Revisit if.** The owner wants the lobby switch relabelled in StalkleHeads, or other
words on any of the new lines (the study's §12 words are labels and can be changed).

**Changed after the first manual run of section AU (2026-11-29).**
- **Refusal tooltips are wrapped.** A grayed BUY or SELL's tooltip is the refusal
  passed through `TermTips.fit`, on the StalkleHeads trade boxes and the base board's
  rows alike, so a long reason (the Buy on margin hint) stays beside the pointer like
  every other tooltip (D184).
- **"Int." with a period** under the MARGIN button, with a tooltip saying it in full.
  The owner asked whether it should be "Int." or "Interest:" over two lines. Two lines
  would make the bottom bar taller, which its fixed lines exist to prevent (D175); the
  box is 84 px wide, too narrow for the word in full.
- **The dialog's figures are labeled**: "Owed: $X · Equity: $X · Stalks: $X · Equity %:
  N%", then "Buying power: $X · Max you can borrow: $X" in place of "you may borrow $X
  more".
- **The scroll wheel no longer closes the news.** Godot sends each wheel notch as a
  mouse button press, so the first notch closed the panel and the rest scrolled the
  screen behind. `NewsPanel._gui_input` now takes the wheel and does nothing with it.
- **"Margin Account"**, title case, by D185's rule: a title is capitalized like a title.
- **The dialog's terms are the owner's words**, with the figures still read from
  `MarginRules`. Checked against the rules, two changes: "If you don't," before "stalks
  will be sold for you" (the sale only happens to a call left open), and "starting with
  your largest holding" for "starting with highest value stalks" (the order is by the
  value of the holding, not the price of one share).
- **Every tooltip is wrapped, and now checked.** The Buy on margin switch's tooltip was
  set in the scene, unwrapped, and ran off the screen. It and every refusal in the dialog
  now go through `TermTips.fit`. `test_every_margin_tooltip_is_wrapped` walks the whole
  match screen, owing and in a call, and fails on any tooltip line over `MAX_CHARS`. It
  also caught two older ones, the scrolling company name and the holdings row's sell-all,
  which are wrapped too.

**Changed after the second manual run of AU (2026-11-30).** AU passed in full; these
are the owner's wording requests.
- **The title screen words the Loans switch for StalkleHeads.** With StalkleHeads
  chosen the row reads **Margin** and the box **Enable Margin Accounts**; with the base
  game it is **Loans** and **Enabled from year 2** as before. Still the one setting,
  `loans_enabled`. Which mode means margin is asked of
  `MatchSetup.loans_switch_means_margin`, since only MatchSetup may test the mode. This
  settles the first point under "Revisit if" above.
- **The Buy on margin switch's tooltip** puts "Off:" on its own line.
- **The grayed BUY's tooltip** is the owner's sentence (D268 addendum).
- **The question before a borrowing BUY:** "This buy costs $X, but you only have $Y in
  cash. You will need to borrow $Z on margin, at 8% interest per year, to complete this
  purchase." The owner asked "buy" or "purchase": "purchase" is the usual word for the
  transaction, and avoids "buy" twice in one sentence.
- **The question READY asks in a call** (third manual run), in the owner's words: "You
  have a margin call: Your equity is N% of your stalks. A call comes whenever your
  equity drops below 30%. If you ready now and don't cover, $X of stalks will be sold at
  this year's prices, starting with your largest holdings. Your stalks will be sold
  until your equity is back up to 40%." $X is still `forced_sale_value`.

**Changed after the third manual run (2026-11-30): the repay row works like the borrow
row.** The owner found the two halves of the dialog inconsistent: BORROW had Max on the
amount's line, which only fills the amount in, while REPAY had a full-width "Repay all"
on a line of its own that repaid at once. And "Repay all" repaid only what cash
allowed, so a player could press it and find debt still owed next year.
- REPAY is now amount, **Repay All** or **Repay Max**, then **Repay**, highlighted
  (`PrimaryButton`) as Borrow is. Max and Repay Max are the same width, Borrow and
  Repay the same width, so the two rows line up.
- **Repay All / Repay Max fills in the amount and repays nothing.** The player then
  presses Repay.
- It reads **Repay All** only when cash covers everything owed, **Repay Max** otherwise.
- The base game's loan dialog keeps its **Pay minimum** button, which pays at once, as
  the original did.

**Added after a wipe-out in play (2026-11-30): warnings before one.** The owner, trying
for a margin call with everything in one stalk, was wiped out instead, with no warning.
Worked back from the year in review ($89 written off, the stalk from $35 to $23), the
rules did what they say: equity was about 39% or less before the year, and a 34% fall
took it below nothing. But nothing had said that could happen. A call is checked only
at the year end, so one year can go straight past it.
- **The dialog names the wipe-out line** beside the call line: "Your stalks can fall to
  $X before a margin call, and to $Y before you are wiped out."
- **The terms say what a wipe-out is.** Asked for by the owner; the sentence explains
  and is not in the owner's words, so it is theirs to change.
- **READY asks below 40% with no call open**, naming the fall that would wipe the player
  out this year. 40% because that is where a call clears: below it, the cushion is
  thinner than a call would leave. Never a block, like every READY question.
- **The call line now counts this year's interest.** `holdings_at_call` used what was
  owed before the year end's interest, but the call is checked after it, so the figure
  was slightly too generous. Both lines now use what will be owed once interest is
  added, and `test_margin_rules.gd` checks each against `year_end` a dollar either side.
- **Not done:** a warning when the cushion is thin but above 40%. A 34% fall is unusual
  but not rare; a warning on every READY while owing would be noise.

**Changed after the owner's look at the dialog (2026-11-30): two columns and a list.**
The owner: the middle of the dialog was "just another block of text". So:
- **The lower half is two columns.** Left: the figures. Right: **Buy on margin**,
  BORROW and REPAY, which never needed the full width. The warning label (the MARGIN
  CALL text, and any refusal) moved to the right column, under the controls it is
  about; on the left it made a call's dialog taller than the screen. The base game's
  loan dialog uses the same two columns: its status line left, borrowing or paying and
  the warning right.
- **The figures are a list, one to a row**, in the owner's order: Owed, Equity, Stalks,
  Equity %, Buying power, Borrowing max, Fall to before margin call, Fall to before
  wipe-out. Captions start with a capital only (D185). Fixed rows in
  `loan_panel.tscn`, not rows built in code: there are always eight.
- **The sentence "Your stalks can fall to ..." is gone**; its two figures are the last
  two rows, each with the fall in percent. `MarginRules.call_fall_percent` was added
  beside `wipe_out_fall_percent` for it; both share `_fall_percent`.
- **Colors, asked for by the owner** ("Green = good equity. yellow = medium. red = in
  danger"). The bands are mine; the owner may change them, and they are constants at
  the top of `loan_panel.gd`. Equity %: red below 40%, because that is where READY
  starts warning (above); green from 55%, because borrowing the most possible with
  everything in stalks leaves about two thirds, and that should read as safe. Fall lines: green at
  40% or more away, yellow from 20%, red below. A new theme label `Caution` (yellow,
  `Palette.CAUTION`, the same color as the unread dot) joins `Bull` and `Danger`.
- **Rules out:** coloring Owed, Equity or Stalks (they are amounts, not measures of
  danger), and rows that appear only when owing (the list keeps its shape; "--"
  stands in).

**Changed after another wipe-out in play (2026-11-30): READY's words, and a report
afterwards.** The owner reworded READY's wipe-out question and asked for a prompt
after a wipe-out, saying "the user is kind of blind to it still".
- **READY's question is the owner's wording**, with "You will be wiped out" in red.
  The game's pixel font has no bold, so color is the emphasis: `ConfirmPanel` gained
  `ask_with_emphasis`, which shows the question in a `RichTextLabel` (theme
  `MessageRich`) with that phrase in `Palette.DANGER`. The plain text stays in the
  hidden `Message` label so the question is read back from one place.
- **Both lines now mean "below this".** The owner's words say "below $Y" and "fall by
  more than P%". `holdings_at_call` was already the lowest value with no call;
  `holdings_at_wipe_out` was the highest value that wipes out, one dollar lower. It is
  now the lowest that survives (plus one), so both figures read the same way, and the
  dialog's "Fall to before wipe-out" is a value the player can actually fall to.
  The percents are rounded **down**: "more than 45%" when the exact figure is 45.99%
  overstates the danger by under a point, where rounding up understated it.
- A case the owner's sentence cannot say: when this year's interest alone wipes the
  player out, there is no fall to name. That sentence is mine: "You will be wiped out
  unless your stalks rise this year: this year's interest alone is more than your
  equity."
- **YOU WERE WIPED OUT** (`WipeOutPanel`, one `WipeOutRow` per line), in front of the
  news. The owner asked for the holdings and cash, the change in each over the year,
  how that compares to what was owed, and why. It needs what was held at the year's
  start, which nothing kept, so `MarginYearChange` now records it at step 0 for every
  player who owes (`record_year_start`): holdings at the opening prices, cash and what
  was owed. Recorded for every borrower, not only those later wiped out, because who
  is wiped out is not known until the year end. A borrower therefore always has a
  record, where before one with nothing sold was only given one at the year end; the
  year end continues it either way. The new fields travel in `state_sync` like the
  rest. The title is the owner's; the sentence explaining it is mine.
- **Rules out:** a per-holding price column (the value change says the same in less
  width), and reporting a wipe-out for other players (each player is shown only their
  own margin record, as in the year digest).

**Changed after the owner's look at both (2026-11-30).**
- **The wipe-out's percent and value are red too**, after "You will be wiped out".
  `ask_with_emphasis` takes a list of phrases, each found after the one before, so a
  figure that also appears earlier in the question is not the one colored.
- **The call line is named even when no fall is needed.** The owner asked where it had
  gone. It had not been removed: with equity at 35% and no cash, this year's interest
  alone puts the call line above today's value, so "fall by more than" had nothing to
  say and the question said only "unless your stalks rise this year". It now names the
  value: "There will be a margin call unless your stalks rise to at least $X this
  year." My wording.
- **YOU WERE WIPED OUT's explanation is the owner's wording**, ending "You are
  worthless" and "thanks to the generosity of your broker". "Broker" is the plain word
  for whoever lends on margin ("broker-dealer" is the legal term). The forgiveness is
  the game's, not the real world's: a real broker would pursue the shortfall.
- **The figures are a table**: the row's name column no longer stretches, the table is
  centered at its own width, and a `MinorRule` line runs between rows, so the eye can
  follow a row across. The owner: "Everything is spread so far apart horizontally it
  can be hard to track what row you are looking at."

**Added after the owner asked (2026-11-30): REPAY on HOLDINGS.** A line under EQUITY %,
shown only while something is owed: REPAY, an amount box and PAY, from the owner's
mockup. The empty box offers, grayed, the most that can be repaid now
(`MarginRules.most_repayable`, now also used by the dialog's Repay Max). PAY, or Enter
in the box, sends the same request as the dialog's Repay, so the host checks it the
same way and the message line says "Repaid." The box turns red and PAY's tooltip says
why when the amount is more than cash.
- **Rules out:** a Max button (the grayed number already says the most, and the panel
  is 26 characters wide) and borrowing from HOLDINGS (that stays in MARGIN, where the
  terms are).

**Fixed after play (2026-11-30): the boxes' "most you can afford" after a call.** The
owner settled a call by buying, then found a box offering 262 shares (what cash buys)
while BUY refused anything past 17, with the tooltip still saying "Most you can afford:
262". The rule that refuses a BUY taking equity back below 40% after a call was in
`validate_buy` but not in the number the boxes show. `MarginRules.shares_within_call_limit`
now cuts that number to what the check allows: none while the call is open, and after it
is settled the shares that keep equity at 40%, (equity × 100 − holdings × 40) / (40 ×
price). The cash and margin numbers are both cut, and when either is, the tooltip reads
"Most you can buy: N" with "More would put you back in a margin call." (my wording, the
owner's to change). Regression tests in `test_margin_rules.gd` and
`test_margin_screen.gd`.
- **Rules out:** a separate third number for the limit (one number, the one BUY
  accepts, is what the box is for).

### D275 - MESSAGES: a bar over each chat with a framed square, the name and a faint word
**2026-11-30 · Accepted** (the owner's mockup and instructions; phase T1 of docs/messages-chatrooms-plan.md) · `src/ui/widgets/chat_panel.gd`, `src/ui/widgets/chat_heading.gd`, `src/ui/screens/stalkleheads/messages_tab.gd`

The plain header over a chat ("Chat with Ann") is replaced by a bar: a square on
the left, the name, a faint word after it, and BLOCK? where it applies.

**The decisions.**

1. **The square is 16 x 16, the lobby row's avatar size** (the owner's instruction),
   **inside a 1 px bright green frame** (`Palette.ACCENT`; the owner's request after
   seeing the dark bot icon vanish into the panel). The frame is a theme type
   variation, `AvatarFrame`, not an override. The bar is 18 px tall, two more than a
   line of text.
2. **Until there is a picture, the square holds the first letter of the name**
   (plan question Q2, the plan's recommendation, taken when the owner said to start
   T1). ALL PLAYERS' square is blank. Steam portraits (T2) and the bot icon (T3)
   replace the letter; a local build keeps it.
3. **"Chat with" is dropped** (plan Q4, likewise): beside a square with the person's
   letter or face it says nothing. Notes keep their words, "Notes - only you see
   these"; ALL PLAYERS reads "All players".
4. **What used to be in brackets is a faint word after the name**: a trader's desk
   role ("Contrarian"), and "(away)" and "(blocked)" for a player, written as the
   list writes them. One constant each in `MessagesTab`.
5. **The name is the board's `MarqueeLabel`**, unchanged: cut at the edge and
   scrolled to its end on hover. A player's name never needs it in practice - the
   host cuts names to 16 characters and that fits a split chat with one mark after
   it - but a name with both marks, and the chat-room names planned next (24
   characters), do. No second scroller.
6. **`MessagesTab` builds a `ChatHeading`** (name, detail, letter) and `ChatPanel`
   only draws it, because the tab is what knows whether a chat is with a player, a
   trader, notes or the room. `SidePanel.trader_role` was split out of
   `trader_caption` so the role is written one way in both places.

**Rules out.** A taller bar with two lines (the owner chose the lobby's size); a
per-avatar border color set in code.

### D276 - MESSAGES: the lines of a chat sit in a dark, bordered box
**2026-11-30 · Accepted** (the owner's mockup; chosen over a border-only box after seeing both) · `src/ui/widgets/chat_panel.tscn`, `assets/themes/stalks_theme.tres`

What has been said in a chat is drawn inside a box: `Palette.BACKGROUND`, the
screen's darkest color, inside a 1 px `Palette.BORDER_STRONG` border with 3 px of
room inside. It sets the conversation apart from the bar above (D275) and the send
box below. The scroll bar is inside the box.

It is a theme type variation, `MessageBox` (a `PanelContainer` style), wrapped
around the chat's `Scroll` in the scene; the suggestion list and the typing line
stay outside it, under the box, so opening `/?` shrinks the box rather than
covering it.

**Rules out.** The border-only version (same background as the panel, border
only), shown to the owner beside this one: the split from the bar and the send box
was weaker. A per-chat style override.

### D277 - One Steam portrait cache, shared by the lobby and the MESSAGES bar
**2026-11-30 · Accepted** (phase T2 of docs/messages-chatrooms-plan.md) · `src/ui/avatar_cache.gd`, `src/ui/screens/main/main.gd`, `src/ui/screens/lobby/lobby_screen.gd`, `src/ui/screens/stalkleheads/messages_tab.gd`

A chat with a player shows their Steam portrait in the bar's square (D275), and
your notes show your own. Choices:

1. **One cache, `AvatarCache`, owned by `Main`**, replacing the one the lobby kept
   for itself. Steam answers a portrait request later (`SteamService.avatar_ready`)
   because a portrait not on the machine has to download, so the cache asks once
   per account, keeps what arrives, and says so on `avatar_arrived`. The lobby and
   the playing screen are handed the same cache, so a portrait fetched in the
   lobby is already there in the match.
2. **Made only once Steam exists** (`Main._avatar_cache`). Before that, and in
   every game that never starts Steam, screens are handed null and show the
   name's letter. A cache is never made without the service, so it cannot end up
   asking nobody.
3. **Steam id 0 asks nothing.** That is every direct (ENet) connection, local
   export and test. Their square keeps the letter: the plan's question Q2.
4. **The tab redraws the open chats when a portrait arrives**, only while it is
   showing; otherwise the next time it is shown asks the cache again. The
   portrait is put in the `ChatHeading` (`picture`), so `ChatPanel` still knows
   nothing about Steam.
5. **Drawn at 16 x 16 from Steam's 32 x 32**, as the lobby row does.

**Rules out.** A cache on `SteamService` (the network layer would then hold
textures for the UI); asking Steam from each screen separately.

**Not verified in play.** Portraits need two Steam accounts; test builds are
local exports, which show letters. The cache, the tab and the lobby are covered
by tests with a stub Steam service.

### D278 - The desk traders' picture is the owner's own 16 x 16 robot
**2026-11-30 · Accepted** (phase T3 of docs/messages-chatrooms-plan.md) · `assets/sprites/bot_avatar.png`, `src/ui/screens/stalkleheads/messages_tab.gd`

A chat with a desk trader shows a robot in the bar's square, where a player's
chat shows a portrait or a letter (D275, D277). Choices:

1. **The owner's drawing, used as drawn.** The robot first came from another of
   the owner's games. Shrinking it to 16 x 16 and recoloring it in code lost the
   face, so the owner redrew it at 16 x 16 in the theme's colors
   (`assets/palettes/stalks_theme.gpl`) and chose the second of three
   alternatives. The file is committed as `assets/sprites/bot_avatar.png`; no
   script converts it, so changing it means drawing a new 16 x 16 PNG over it.
2. **Every trader shares the one picture.** The traders are told apart by name
   and by the faint role after it.
3. **Drawn at 1:1 with nearest filtering**, the project's default, so its pixels
   stay sharp.
4. **The bright green frame stays** (`AvatarFrame`, D275). Without it the dark
   robot vanished into the bar; with it the robot reads as a picture.

**Rules out.** An ASCII face in the square (the plan's option A); a picture per
trader; recoloring the art in code.

### D279 - Chat rooms are held by the host, and only their creator invites and removes
**2026-11-30 · Accepted** (phase R1 of docs/messages-chatrooms-plan.md) · `src/net/chat_rooms.gd`, `src/net/message_rules.gd`

A chat room is a named chat with a chosen set of players: more than a private
chat, less than ALL PLAYERS. R1 builds the rules on the host with no network
and no screen; R2 sends them over the wire and R3 puts them on screen. The
owner said to start R1 without answering the plan's questions Q5, Q8 and Q9,
so their recommendations are taken, as Q2 and Q4 were for T1:

1. **The host holds the rooms** in `ChatRooms`, a pure class with no nodes.
   A room has state (name, creator, members), unlike ALL PLAYERS, and in a
   host-authoritative game the host keeps state. Every change is checked
   there with the player id worked out from the peer (D45), and answers with
   a reason or with what happened.
2. **Only the creator invites and removes** (Q5, option 1). Anybody may leave.
   At most ten players are in a match, so a creator is enough to keep a room
   in order. Admins (option 3) could be added later as a flag on a member
   without changing this rule.
3. **A creator leaving hands the room to the member who joined earliest**, so
   a room never goes unrun; the members list is kept in join order for that.
   The creator cannot be removed. The last member leaving ends the room.
4. **Room ids are `#r1`, `#r2`, ...**, made by the host and never reused. No
   player, ALL PLAYERS or trader id starts with `#`.
5. **Limits** (Q9): a name of 1 to 24 characters after `MessageRules.clean`,
   names need not be unique; 3 rooms run per player; 10 rooms per match; 5
   room changes per 10 s per player, separate from the message limit. A
   refused change does not count towards that limit, so an honest player's
   mistake costs them nothing.
6. **Desk traders cannot be invited** (Q8). A trader's reply is worked out on
   the asker's machine (D260), so a room would have several machines
   answering differently. Only players in the match may be invited; away
   players may.
7. **A message to a room may be relayed only from one of its members.**
   `MessageRules.why_not_relay` takes the host's rooms; a sender outside the
   room is given the same reason as for a room that does not exist, so asking
   cannot reveal which rooms there are.
8. **Changes report events** (created, invited, joined, removed, left, handed
   over) for the faint lines a room shows (plan 3.2). An invite reports two,
   invited then joined, as the owner worded them ("X invited Y.", "Y has
   joined."); players in a room from its creation report only joined, after
   created.

**Confirmed by the owner, the same day:** Q5 (the creator invites and kicks,
for now), Q6 (invited players join at once), Q7 (the heading CHAT ROOMS, the
menu's Create Chat Room, the plan's button names) and Q10 (keep the lines).

**Rules out.** Rooms in `GameState` or the snapshot (messages are not part of
the game, D192); a client keeping the authoritative member list; a room's
creator being decided by anything other than join order.

**Not built yet.** No RPCs, no screen: nothing a player can see. That is R2
and R3.

### D280 - Chat rooms over the wire: the host tells members only, and members put rooms back after a migration
**2026-12-01 · Accepted** (phase R2 of docs/messages-chatrooms-plan.md) · `src/net/networked_session.gd`, `src/net/host_session.gd`, `src/net/client_session.gd`, `src/net/game_session.gd`, `src/net/message_book.gd`, `src/net/chat_rooms.gd`

R1 (D279) put the rooms and their rules on the host. R2 carries them between
machines. Nothing is on screen yet; that is R3. Choices:

1. **Five requests, client to host**: create, invite, kick, leave, and restore
   (below). Like every request they carry no sender (D45), check they are
   running on the host before anything else, and refuse any id longer than an
   id can be (`MessageRules.MAX_ID_LENGTH`) before looking anything up. A list
   of ids longer than a match's players is refused whole.
2. **Three pushes, host to client**: the whole room (name, creator, members)
   each time anything about it changes; "you are out of this room"; and one
   event. A whole room each time because it is at most ten ids and a whole
   copy cannot drift. **Only members are sent anything**: a player outside a
   room never learns its name or who is in it.
3. **`_rpc_message` carries a chat id** in place of the ALL PLAYERS flag:
   empty for a private message, `*all`, or a room id. A client files the line
   under that room only if its own copy of the room holds the sender.
4. **Each machine's `MessageBook` keeps a copy of its rooms.** It is what the
   screen will draw, what the send box checks before sending (the host checks
   again), and what survives a migration. Being taken out of a room or leaving
   it forgets the room's conversation with it, since its pane closes.
5. **A room's event lines are lines in its conversation** with an event and
   no text. The host says for each member whether the event is unread: an
   invitee's dot lights, the player whose request it was does not get their
   own act as unread. Wording the lines is R3's.
6. **A refusal from the host comes back as an ordinary rejection**
   (`action_rejected`), the same path a refused trade takes. The client checks
   what it can first (the name, its copy of the room) so most refusals are
   shown at once.
7. **Rooms open when the match starts.** In the lobby a player who leaves is
   removed and their id can be given to the next arrival, so a room made there
   could end up holding a stranger.
8. **A returning player is sent every room they are in**, straight after the
   welcome, without its history: a rejoin starts an empty book (D192).
9. **After a migration, members put the rooms back** (`_rpc_restore_room`).
   The new host starts with no rooms. Its own adopted book is restored at
   once; each client sends its copies when it adopts its old book, which `Main`
   does after the new host's welcome. The host keeps one restore per id:
   **from the room's creator, or, when the creator was the host who left, from
   the first other member in the list**, who then runs it. Every member sends
   and the others are refused in silence, so nobody has to know who should.
   Ids are kept, so every member's conversation still matches, and new rooms
   are numbered past them. A member who reorders the list to be first gains
   only what they could have had by making a room and inviting the same
   players. Restores are not rate limited; each one uses up one of the match's
   ten rooms. A room whose claimant has not reconnected waits for them.
10. **Offline there are no rooms**: a solo game has nobody to share one with,
   and every request answers so.

**Rules out.** Sending a room's state to everybody; trusting a client's copy
without the creator rule; a separate migration message saying who left (the
new host already knows, from the old snapshot's host marker).

**Not covered.** The migration plumbing that hands the books over needs
Steam and two accounts (manual-testing.md section R); tests drive the same
calls `Main` makes. Nothing is on screen until R3, so there is no manual
section for R2.

### D281 - Chat rooms on screen: a right-click menu, two panels in place of the chats, and faint event lines
**2026-12-01 · Accepted · superseded in part by D282 the same day (points 1, 3 for MEMBERS, 6 and 7)** (phase R3 of docs/messages-chatrooms-plan.md) · `src/ui/screens/stalkleheads/messages_tab.gd`, `src/ui/widgets/room_menu.gd`, `src/ui/widgets/room_create_panel.gd`, `src/ui/widgets/room_members_panel.gd`, `src/ui/widgets/room_member_row.gd`, `src/ui/widgets/chat_panel.gd`, `src/ui/screens/gameplay/gameplay_screen.gd`

R1 and R2 (D279, D280) built rooms with nothing to see. R3 puts them on the
MESSAGES tab, in the owner's words (Q7, Q10). Choices:

1. **The list**: the rooms this player is in, under **CHAT ROOMS**, between
   ALL PLAYERS and the players, each with its unread dot. The heading only
   shows when there is a room.
2. **A right-click opens a small menu** (`RoomMenu`): Open Chat and Create
   Chat Room on a name (or Create Chat Room alone on the list's empty space);
   Open Chat, Members... and Leave Room on a room. It is a widget, not a Godot
   `PopupMenu`, so it stays inside the 640 x 360 picture and takes the theme;
   an invisible catcher behind it closes it on a click anywhere else.
   **Offline there is no menu**: a solo game has nobody to share a room with
   (`GameSession.has_chat_rooms`).
3. **Creating and MEMBERS are panels shown in place of the chats**, not
   dialogs over them, so they are laid out by the same containers and need no
   layer of their own. CANCEL and CLOSE put the chats back.
4. **The create panel** offers every other player, away or not, and never a
   desk trader (D279); the player right-clicked is ticked. It checks the name
   with the host's own rule first, so an empty or overlong name is refused at
   once.
5. **A room made here opens as soon as the host sends it**: the tab waits for
   the first new room this player runs.
6. **MEMBERS** (in a room's bar, and in the menu) lists the members, then the
   players outside the room. Only the creator sees KICK beside a member and
   INVITE beside an outsider, because only the creator may (Q5); everybody
   sees LEAVE ROOM. Marks after a name: (creator), (you), (away). The panel
   redraws as the room changes, and closes if the room goes.
7. **A room's bar** has a blank square, as ALL PLAYERS has (Q3), the room's
   name scrolling on hover, MEMBERS, and no BLOCK?: blocking is per player and
   still works inside a room (D196).
8. **Event lines are faint, plain `Label`s** with players' names, never
   "You" ("You has joined." would not read): "Ann created the room.", "Ann
   invited Bob.", "Bob has joined.", "Ann removed Bob.", "Bob left.", and, for
   the plan's hand-over line, which had no wording, "Bob runs the room now."
   They explain; the owner may reword them (`ChatPanel.EVENT_WORDS`).
9. **A refusal is shown on the panel that asked**; Leave Room from the menu
   has no panel, so its refusal goes on the screen's message line, where a
   refusal from the host also arrives.

**Rules out.** Godot popups and dialogs for the menu and panels; room controls
offline; rooms with a picture in the square.

### D282 - Chat rooms on screen, revised: players under PLAYERS, a small MEMBERS box, LEAVE ROOM on the bar
**2026-12-01 · Accepted** (the owner's review of D281, with the owner's mockup) · `src/ui/widgets/room_members_panel.gd`, `src/ui/widgets/chat_panel.gd`, `src/ui/screens/stalkleheads/messages_tab.gd`, `assets/themes/stalks_theme.tres`

The owner tried D281 and changed four things. This replaces D281's points 1,
3 (for MEMBERS), 6 and 7; the rest of D281 stands.

1. **The list is PLAYERS, then CHAT ROOMS, then DESK.** D281 put the rooms
   between ALL PLAYERS and the players, and the players had no heading of
   their own, so they read as if they were chat rooms. Now ALL PLAYERS and the
   players sit under PLAYERS, the rooms under CHAT ROOMS, the traders under
   DESK.
2. **MEMBERS opens a small box under the button, not a panel in place of the
   chats.** It has a bright green border (theme variation `PopoverBox`), and
   MEMBERS stays lit (pressed) while it is open. It closes on CLOSE, on
   MEMBERS, or on a click anywhere outside it: like `RoomMenu`, its root is an
   invisible catcher over the whole screen, so the click on MEMBERS lands on
   the catcher and closes it. It follows the button it hangs from every frame
   while open, because a chat opened from the menu has no size until the next
   layout. Members... in the list's menu opens the room's chat first.
3. **Only the creator is marked, "Admin"** (the owner's word). No "(you)",
   no "(creator)", no "(away)". A member who is not the creator sees only the
   names; the creator sees KICK beside each other member and, under a line,
   the players outside the room with INVITE (the owner approved INVITE here
   over a right-click on a player).
4. **LEAVE ROOM is on the bar, far right, with MEMBERS to its left**, and a
   right-click anywhere on the bar but its buttons opens the menu with Leave
   Room alone. It left the box.

**Rules out.** A MEMBERS panel that hides the chats; marks other than Admin.

### D283 - The MEMBERS box pinned to the lines' top right corner; LEAVE; one button width
**2026-12-01 · Accepted** (the owner's second review, with a mockup) · `src/ui/widgets/room_members_panel.gd`, `src/ui/widgets/chat_panel.tscn`, `src/ui/screens/stalkleheads/messages_tab.gd`

Three changes to D282:

1. **The MEMBERS box is pinned to the top right corner of the room's lines**
   (the chat's dark `MessageBox`), not hung under the MEMBERS button. The two
   right edges meet, so the box sits inside the chat it belongs to.
2. **The bar's button reads LEAVE**, not LEAVE ROOM: shorter, so a room's
   name has more of a half-width bar. The menu item stays "Leave Room", where
   there is no bar to say which room.
3. **KICK, INVITE and CLOSE are one width**, the widest of those showing,
   set each time the box is drawn. Computed rather than a fixed pixel width,
   so a different font or caption still fits.

### D284 - Block and Unblock in a player's right-click menu
**2026-12-01 · Accepted** (the owner, after manual section AZ passed) · `src/ui/widgets/room_menu.gd`, `src/ui/screens/stalkleheads/messages_tab.gd`

A right-click on another player's name in the MESSAGES list now offers
**Block** (or **Unblock** when they are blocked) after Open Chat and Create
Chat Room. It does exactly what BLOCK? and UNBLOCK on that player's chat bar
do (D196): it writes the block into this machine's book, nobody is told. Not
offered on your own name, ALL PLAYERS, a chat room or a desk trader, none of
which can be blocked. Like the rest of the menu it exists only in a game with
other machines (`GameSession.has_chat_rooms`), which is the only game with
anybody to block.

### D285 - The block button reads BLOCK
**2026-12-01 · Accepted** (the owner) · `src/ui/widgets/chat_panel.gd`

The button at the top of a chat with one other player read **BLOCK?** since
D196; it now reads **BLOCK** (`ChatPanel.BLOCK_CAPTION`), matching UNBLOCK,
MEMBERS and LEAVE beside it. Its tooltip still says what it does. The current
docs say BLOCK; older decisions keep the words they were written with.

### D286 - The owner's last answers on chat rooms: an A in the square, "is the Admin now", 10 rooms each
**2026-12-01 · Accepted** (the owner, after manual sections AZ and BA passed) · `src/ui/screens/stalkleheads/messages_tab.gd`, `src/ui/widgets/chat_panel.gd`, `src/net/chat_rooms.gd`

1. **Q3: the square in the ALL PLAYERS bar and in every chat room's bar
   holds the letter A** (`MessagesTab.ROOM_LETTER`), the way a player with no
   portrait shows their name's first letter. It was blank (D275, D281).
2. **The hand-over line reads "Y is the Admin now."** in place of "Y runs
   the room now." (D281), in the word the MEMBERS box already uses.
3. **A player may run 10 rooms at once** (`ChatRooms.MAX_OWNED`, was 3).
   The match's cap rises with it, from 10 to **20** (`MAX_ROOMS`): left at
   10, one player could use up every room in the match and the per-player
   limit would never be the one that stops anybody. 20 was proposed here
   and confirmed by the owner; the list on the right scrolls, so it still fits.
4. **Settled, nothing built:** desk traders stay out of rooms (Q8), and the
   room's admin stays as it is, the creator until they leave and then the
   member who joined earliest (Q5, D279). R4 is not planned.

**Rules out.** A blank square on a room's bar; admins chosen by hand.

### D287 - The soundtrack is gitignored; a committed catalog lists its tracks
**2026-12-01 · Accepted** (the owner's answer to Q1 of docs/music-player-plan.md; phase M0) · `.gitignore`, `NOTICE.md`, `src/data/soundtrack_catalog.gd`, `assets/audio/soundtrack_catalog.tres`, `tools/build_soundtrack_catalog.gd`

1. **The MP3s stay out of git** (`/assets/audio/soundtracks/` is ignored).
   They are about 300 MB, seven times the rest of the repository, and git
   never forgets a file: every clone would download them for good, and a
   replaced track would add its new size on top. Git LFS's free allowance
   (1 GB of downloads a month) would run out in three clones. A local export
   packs the folder whether git tracks it or not, so builds lose nothing.
2. **The music is all rights reserved**, the owner's own songs, and is listed
   in `NOTICE.md` beside the sound effects, outside the GPL.
3. **A committed catalog** (`SoundtrackCatalog`, a `.tres`) records each
   track's file name and length. The game never lists the folder: showing
   lengths that way means loading every track (an `AudioStreamMP3` holds its
   whole file, about 300 MB for all of them), and an exported game has only
   import remaps in that folder. `tools/build_soundtrack_catalog.gd` rebuilds
   it; a test compares it to the folder when the folder is present.
4. **A track's id is its file name**, the text the list shows, so there is
   no second name to keep in step. The files were renamed to drop the artist
   and album prefix (`01 Frail Noise.mp3`).
5. **The default order is last track first**, the owner's choice.

**Rules out.** Committing the music; Git LFS; listing the folder at run time;
numeric track ids.

**Not covered.** A checkout without the files - every worktree and fresh
clone - has a catalog naming tracks it cannot play. The MUSIC tab (phase M4)
must show the list and play nothing rather than fail.

### D288 - Music plays on its own bus in the Audio autoload, at a saved volume, muted per match
**2026-12-01 · Accepted** (phase M1 of docs/music-player-plan.md; Q3 and Q4 answered by the owner) · `src/audio/audio_service.gd`, `src/data/user_settings.gd`, `src/ui/widgets/settings_panel.gd`/`.tscn`, `assets/audio/bus_layout.tres`

1. **A `Music` bus** beside `SFX`, both sending to Master, so the two volumes
   are separate and Master stays untouched.
2. **The `Audio` autoload gains one music player** rather than a new
   autoload: CLAUDE.md asks for few, thin autoloads, and both are "make a
   sound at a volume". It decides nothing. `follow_music(path, status,
   position)` is told what the deck says and does it.
3. **`follow_music` leaves a track alone that is already where it should be**,
   within 750 ms. Every push from the host carries a position; without the
   slack a push about something else (shuffle, the order) would jump the
   track by the network delay, which is heard as a skip.
4. **One file at a time.** A track is loaded when it plays, and stopping lets
   go of it. A path that will not load plays nothing (a checkout without the
   music, D287).
5. **The music volume is saved** (`[audio] music_volume_percent`, default 50,
   Q3) and is one value behind three sliders: the Settings panel's new Music
   row (title screen and Esc menu are the same widget) and the MUSIC tab's
   Volume. `Audio.music_volume_changed` keeps every copy on screen in step.
   No sample plays when it moves (Q4).
6. **Mute is the bus's mute flag and is never saved.** The track keeps playing
   silently, so it is in the right place when unmuted, and every match starts
   muted (the owner's rule; set when the board is shown, phase M3).

**Rules out.** A second audio autoload; a saved mute; loading the whole
soundtrack up front.

### D289 - The music player's rules: a deck with its own clock, its own random numbers, and moves rather than lists
**2026-12-01 · Accepted** (phase M2 of docs/music-player-plan.md; Q2, Q5 and Q6 answered by the owner) · `src/audio/music_deck.gd`

1. **`MusicDeck` is pure** (`RefCounted`, no node, no network) and holds the
   order, the current track, PLAYING/PAUSED/STOPPED, how far in, and shuffle.
   Volume and mute are not in it.
2. **Time is passed in.** The position is "where it was at the last change plus
   the time since", worked out from a clock the caller hands over, never read
   from the speakers. The headless test driver plays nothing, and the host must
   end a track on time even while muted, so the deck's own arithmetic is the
   truth and the speakers follow it.
3. **Requests** - play, pause, stop, select, skip, shuffle, move - return a
   refusal or nothing, like every other host-side rule.
4. **NEXT and BACK keep the state** (playing, paused or stopped) and land at
   the start of a track. BACK more than 3 seconds in restarts the track.
   NEXT after the last track loops to the first (Q5).
5. **Shuffle is shared** (Q2) and works in rounds: no track comes round again
   until every one has played, and never the same one twice in a row. BACK
   with shuffle on walks back through what played. It draws from its own
   `RandomNumberGenerator`, never the match's: music cannot change a market.
6. **A reorder is a move** ("put X at N"), not a whole list, so two players
   dragging at once both land.
7. **A client's copy is a mirror**: `take_state` and `take_order` apply what
   the host sent, dropping any track this build does not have. `adopt` makes
   a new host's deck from its mirror after a migration (shuffle round lost).
8. **No correction while a track plays** (Q6): each track starts aligned.

**Rules out.** Reading the position from the audio player; the match's
generator for shuffle; sending whole lists as reorder requests.

### D290 - The music over the wire: one request, two pushes, and the host ends every track
**2026-12-01 · Accepted** (phase M3 of docs/music-player-plan.md; Q7 answered by the owner) · `src/net/game_session.gd`, `src/net/networked_session.gd`, `src/net/host_session.gd`, `src/net/client_session.gd`, `src/ui/screens/main/main.gd`, `src/ui/widgets/settings_panel.tscn`

1. **One request RPC for every control** (`_rpc_music_request(kind,
   track_id, value)`, `kind` a `GameSession.MusicRequest`), not one per
   button as the plan's first draft listed. Every control is checked the same
   way, and one RPC is one place to get that right. Carries no sender (D45);
   acts only on the host; an id longer than any track's is dropped unread.
2. **Two pushes**: the state (track, status, the host's position when sent,
   shuffle) and the order. The order only after a move, or to one machine
   that needs it, because it is the larger.
3. **The host checks**: a seated player, under ten requests in ten seconds, a
   track and an index that exist. A refused or dropped request sends the
   asker the host's order and state, which is how a refused drag snaps back.
4. **A client's own move shows at once**; everything else waits for the host.
5. **The host ends tracks from `_process`, by the deck's clock.** A client
   never advances, even when its own copy reaches the end first.
6. **Arrivals** - a new seat, a returning player, a REJOIN GAME - are sent the
   order and then the state straight after their welcome, so they start where
   the music is.
7. **Main drives the speakers** (`_follow_the_music`), so the session layer
   stays free of the `Audio` autoload. Main mutes the music each time a match
   is first shown - new, rejoined or a rematch - which is the owner's "every
   new game starts muted"; a migration keeps the player's choice and their
   music, and the new host adopts its old mirror. The title screen is silent.
8. **A rematch keeps the order and keeps playing** (Q7): the session and its
   deck carry over; everybody is muted again when the new match is shown.
9. **The Settings panel's slider rows are 14 px tall and the resolution box
   18 px**, down from 20 and 22, so the Music row fits the title screen's
   fixed card (196 px) without moving the title screen or the lobby.

**Rules out.** A client advancing a track; a whole list as a reorder request;
sending volume, mute or the shuffle round; growing the title screen's card.

**Not covered.** The migration hand-over needs Steam and two accounts
(manual-testing.md section R); `test_music_wire.gd` drives `adopt_music`, the
call `Main` makes.


### D291 - The MUSIC tab: three columns, an icon that mutes, and rows that drag
**2026-12-01 · Accepted** (phase M4 of docs/music-player-plan.md; the owner's layout and the scrolling names) · `src/ui/music_icon.gd`, `src/ui/widgets/music_track_row.gd`, `src/ui/screens/stalkleheads/music_tab.gd`, `src/ui/screens/stalkleheads/market_tabs.gd`, `src/ui/screens/gameplay/gameplay_screen.gd`

1. **The owner's three columns.** The list on top left with the now-playing
   name, the transport and Volume under it; a 116 px middle column for the
   level meter (M5) above the equalizer (M6), with the time, Shuffle and
   the volume figure and MUTE under it; and **the side panel kept open**, as
   on EXCHANGE (`MarketTabs._keeps_side_open`), because the player does not
   need the width.
2. **The symbols are drawn in code** (`MusicIcon`, 7x7 pixels, one texture
   per shape and color, cached), not image files: four tiny shapes in
   two colors are clearer as a function than as eight PNGs, and the tests
   can ask which pixels are lit.
3. **A click on the MUSIC button's icon mutes; anywhere else on the button
   opens the tab.** The button's `gui_input` signal fires before the button
   acts, so the handler accepts the press when it is within the icon's
   reach of the right edge, and the button never sees it. The icon is
   the state: white ▷ playing and heard, gray ▷ muted, ‖ paused, gray ■
   stopped.
4. **Double-click plays a row; drag moves it.** Both use Godot's own
   machinery (`double_click` on the mouse event; `_get_drag_data`,
   `_can_drop_data`, `_drop_data`). A drop lands above or below the row
   under the pointer by which half it is in; a 1 px accent line shows
   where. The row only reports what happened; the tab works out the index.
5. **Long names scroll on hover**, in the list and above the controls (the
   owner's request): both are `MarqueeLabel`, which already passes clicks
   through, so double-click and drag still reach the row.
6. **The list scrolls to a new current track**, and only when the current
   track changes, so it does not fight a player scrolling the list.
7. **PLAY and PAUSE are lit toggles** showing the deck, not the click; the
   Shuffle box is put back on click and set again by the deck. On a client
   the buttons show the host's answer.

**Rules out.** Image files for the symbols; a separate mute button on the
tab strip; a drop that sends a whole list; scrolling the list on every push.


### D292 - The level meter: an analyzer on the Music bus, sixteen bars, and only what you hear
**2026-12-01 · Accepted** (phase M5 of docs/music-player-plan.md, a stretch goal the owner drew) · `src/audio/meter_levels.gd`, `src/ui/widgets/music_meter.gd`, `src/audio/audio_service.gd`, `assets/audio/bus_layout.tres`

1. **Godot's `AudioEffectSpectrumAnalyzer` on the Music bus**, read each
   frame by `Audio.music_levels`. No decoding or FFT of our own.
2. **Sixteen bands, 40 Hz to 16 kHz, spaced evenly in pitch** (a log
   scale): an even split in hertz would give most of the bars to treble.
3. **Heights in decibels, -60 dB empty to 0 dB full**; a bar jumps up at
   once and falls back over about half a second, and a peak mark holds for
   0.6 s and then falls. That motion is what makes it read as a meter. The
   rules are a pure class (`MeterLevels`) so they are tested without sound.
4. **It shows what this machine hears.** Stopped, paused, muted or at 0%,
   the bars fall to nothing. The analyzer sits before the bus's volume and
   mute and would otherwise show music nobody can hear.
5. **Drawn in `_draw` as blocks** in the theme's colors (accent, the warning
   color for the top quarter, a white peak), not built from nodes.
6. **After the equalizer** on the bus (D293), so the bars show the music as
   equalized.

**Rules out.** Sending levels over the network; a meter on the title screen.

**Not covered.** Headless runs have no audio device, so no test sees the bars
follow real music; manual-testing.md section BB does.

### D293 - The equalizer: Godot's ten bands, whole decibels, saved here, Flat as the reset
**2026-12-01 · Accepted** (phase M6 of docs/music-player-plan.md; presets were "nice if easy") · `src/audio/equalizer_curve.gd`, `src/ui/widgets/music_equalizer.gd`, `src/audio/audio_service.gd`, `src/data/user_settings.gd`, `assets/audio/bus_layout.tres`

1. **`AudioEffectEQ10` on the Music bus**, first, so the meter comes after it.
   Its ten band centers (31 Hz to 16 kHz) are fixed by Godot.
2. **-12 to +12 dB in whole decibels.** Godot allows -60 to +24, but past
   twelve the music clips or vanishes, and whole numbers keep the settings
   file readable by hand. A hand-edited file is clamped.
3. **This machine's own and saved** (`UserSettings.music_eq_on` and
   `music_eq_gains`), like volume. Off and flat on a first run. OFF disables
   the effect and keeps the gains for turning it back on.
4. **The bands are drawn, not ten sliders**: ten `VSlider`s do not fit in
   116 px. Press or drag on a band to set it; a drag sweeps across bands.
   A drag is applied as it moves and **saved once when let go**, so the
   settings file is not written every frame.
5. **Five presets** - Flat, Bass, Treble, Bass+treble, Vocal - in a list beside
   ON, named for what they boost and kept to eleven letters so the list does
   not cut them off. **Flat is the reset**, so there is no RESET button. The
   list shows the preset the bands match, or nothing for the player's own.

**Rules out.** Sharing the equalizer with other players; per-track settings;
gains outside plus or minus 12.

**Not covered.** Whether a change is audible; manual-testing.md section BB.


### D294 - The buses are made in code if the layout fails, and the music is leveled to the effects
**2026-12-01 · Accepted** (found in the first play of manual test BB) · `src/audio/audio_service.gd`, `src/data/soundtrack_catalog.gd`, `tools/build_soundtrack_catalog.gd`, `assets/audio/soundtrack_catalog.tres`, `src/ui/screens/main/main.gd`

**What was seen.** In an exported build every volume slider did nothing and
read back 100% after the Esc menu was closed and reopened, and the music was
loud whatever the Music slider said.

**Why.** That build started with **only the Master bus**. The game reads a
volume back from its bus and gives 100% when the bus is missing, and the
music played straight into Master. The build had been exported from an editor
that was open while `assets/audio/bus_layout.tres` changed underneath it (M5
and M6 added the equalizer and meter); the editor re-saved the file with a
`uid` the exported game did not recognize. A headless export from the same
folder, and one from a fresh checkout, both had all three buses, so the cause
is the open editor's stale state rather than the file.

1. **`Audio` adds any bus or Music-bus effect that is missing at startup**
   (`_ensure_buses`). When the layout loads, it changes nothing; when it
   does not, the game still has its SFX and Music buses, the meter and the
   equalizer. A layout the editor rewrites can no longer silently break the
   volume.
2. **The editor's re-saved layout, with its `uid`, is committed**, so the
   editor and the repository stop disagreeing about the file.
3. **Every track is played at the effects' level.** Measured through Godot,
   `bull2.wav` (the preview the Volume slider plays) peaks at about -38 dBFS;
   the soundtrack averages -10 to -20 dBFS, about 26 dB louder, and its tracks
   differ by 10 dB among themselves. The catalog now records each track's
   average loudness (whole dB, measured by `tools/build_soundtrack_catalog.gd`),
   and the music player is turned down by `MATCH_DB - loudness`
   (`SoundtrackCatalog.gain_db`), so a track at a given Music setting is as
   loud as the preview at the same setting. The player's own volume carries
   the gain, so the Music bus and its slider still work on top of it. A quiet
   track is never boosted.

**Rules out.** Re-encoding the owner's files (they are not in the repository
and are the released masters); boosting quiet tracks, which could clip.

**Not covered.** Nothing left: manual test BB, which listens to the
leveled music next to the effects, passed on 2026-12-02.


### D295 - The MUSIC tab's second look: symbols, a progress bar, green sliders, and a meter scaled to the soundtrack
**2026-12-01 · Accepted** (the owner's notes after the first play, with a Winamp screenshot "as a guide of sorts", and the mockup they approved) · `src/ui/screens/stalkleheads/music_tab.tscn`, `src/ui/screens/stalkleheads/music_tab.gd`, `src/ui/music_icon.gd`, `src/ui/widgets/music_meter.gd`, `src/audio/meter_levels.gd`, `src/ui/palette.gd`, `assets/themes/stalks_theme.tres`, `tools/measure_meter_range.gd`

1. **The deck sits under the list only**, so the middle column runs the
   tab's full height (meter, equalizer, LO-FI). The deck is three lines:
   the track's name with its time at the right; a progress bar; and one row
   of buttons with the volume slider. The owner drew the borders: the list
   and deck in a bright green frame (the theme's `OverlayFrame`, as the
   side panel), the middle column in a frame of the separator lines' dark color
   (`MinorFrame`), and a line of that color under TRACK and LENGTH.
2. **Symbols, not words**, on square buttons: back, play, pause, stop,
   next. Each has a tooltip naming it. The button for the deck's state -
   play, pause or stop - stays lit; stop became a toggle so it can.
   The icons are drawn white and the theme's `MusicButton` tints them by
   state, so on the bright hover fill they show dark.
3. **Shuffle is a button with two crossed arrows**, gray off and green on
   (theme `ShuffleButton`), instead of a checkbox that took a whole row.
4. **Mute is a speaker**, crossed out in red while muted, and the volume
   slider dims. Its pressed look keeps the normal dark fill (theme
   `MuteButton`): a lit button would read as "on". Muted, its border is
   bright green, so it stands out (the owner, after the first build).
5. **The progress bar only shows.** It ignores the mouse; seeking was not
   asked for, and on a shared player it would mean a new kind of request.
   Empty while stopped.
6. **Sliders are green everywhere** - the tab, the title screen and the Esc
   menu - from the theme: a dark track, a green fill, and a green block for
   a handle (a `GradientTexture2D` of one color, so the theme stays text).
7. **The meter climbs green, yellow, orange, red**, changing at 55%, 75% and
   90% of the bar. `Palette.METER_HOT` is the orange. The equalizer's bands
   are unchanged and still grow up or down from the middle.
8. **The meter is scaled to the soundtrack.** Before, a bar ran from -60 dB
   to 0 dB, and the music never passed halfway: every track is turned down to
   the effects' level (D294). `tools/measure_meter_range.gd` runs the same
   analysis as Godot's analyzer over every track at the level the game plays
   it, offline; checked against the real analyzer on one track, it read about
   2 dB low, and the 2 dB is added back. The loudest band anywhere in the
   soundtrack, -27 dB, is put at 90% of a bar, so it just touches red.
   A bar spans 40 dB, so the loudest band at an ordinary moment (the
   median, -41.6 dB) sits about halfway, where green turns yellow; louder
   passages climb into yellow and orange. A new or changed track means
   running the tool again and updating `MeterLevels.LOUDEST_DB`.

**Rules out.** Seeking by the progress bar; text labels on the transport
buttons; a meter scale that moves with each track (the owner asked for one
fixed to the soundtrack's loudest).

**Not covered.** Nothing left: manual test BB passed on 2026-12-02, meter included.

### D296 - LO-FI: a bitcrusher of Godot's own effects, this machine's only
**2026-12-01 · Superseded in part by D297** (items 1-4 and the steps; 5 and 6 stand) (the owner: "not required", "treat it like volume, if it is added") · `src/audio/lofi_rules.gd`, `src/ui/widgets/music_lofi.gd`, `src/audio/audio_service.gd`, `src/data/user_settings.gd`, `assets/audio/bus_layout.tres`

1. **Bits by `AudioEffectDistortion` in LoFi mode**, which rounds every
   sample to `2 ^ (2 + (1 - drive) * 14)` steps per unit (read from Godot's
   source); `LoFiRules.drive_for_bits` solves that for 16, 12, 8, 6 or 4
   bits. `keep_hf_hz` is at its top, 20500 Hz: below it, Godot passes the
   treble round the crusher untouched.
2. **Turned up 24 dB before rounding and down 24 dB after.** The player
   turns every track down about that much (D294); rounding the quiet signal
   would use only the bottom steps, and 8 bits would be near silence.
3. **Rate by a low-pass filter** at half the rate (44, 22, 11 or 8 kHz).
   Godot has no sample-rate reducer, and one cannot be written in GDScript
   (effects run on the audio thread, in C++). A filter takes away what a
   lower rate takes away, the high pitches, so it sounds muffled; it does not
   add the metallic grit of real rate reduction.
4. **Each effect is on only while it changes something**: LO-FI on at 16
   bits leaves the distortion off. Both sit after the equalizer and before
   the meter, so the meter shows the music as crushed.
5. **This machine's own and saved**, like volume and the equalizer. Off,
   16 bits and 44 kHz on a first run; off keeps the numbers.
6. **Laid out in two rows** - LO-FI beside the bits, then the rate - each
   readout with an arrow either side; the left arrow is cleaner, the right
   cruder. The mockup's three rows did not fit under the equalizer, and the
   lit LO-FI button replaced its "on"/"off" label.

**Rules out.** Sharing LO-FI with other players; true sample-rate
reduction (it would need a compiled GDExtension).

**Not covered.** Nothing left: manual test BB passed on 2026-12-02.


### D297 - LO-FI crushes for real: the game decodes the track and holds and rounds every sample
**2026-12-01 · Accepted** (the owner, after the first LO-FI "just sounds like it is filtering it and making it quieter", listened to rendered samples of the real thing: "the real crusher sounds good", "Build it") · `src/audio/lofi_crusher.gd`, `src/audio/lofi_rules.gd`, `src/audio/audio_service.gd`, `assets/audio/bus_layout.tres`, `tests/unit/test_music_lofi.gd`

1. **Why D296 failed.** Its rate half was only a low-pass filter, which
   muffles and sounds quieter; real rate reduction adds the metallic grit.
   And 8-bit rounding is hard to hear on loud, mastered music.
2. **The steps are the owner's pick from the samples**: bits 16, 8, 6, 4;
   rate 44, 11, 8, 6 kHz. One click from clean is already clearly crushed.
   12 bits and 22 kHz are gone; a saved 12 or 22 reads as clean.
3. **`LoFiCrusher` does it in GDScript, on numbers.** Rate: sample-and-hold,
   each kept frame repeated until the lower rate's next tick, with the tick
   carried across batches so there is no seam. Bits: every sample rounded to
   `2 ^ (bits - 1)` steps either side of silence (the rounding D296 used).
   It has no nodes, so its tests check exact output.
4. **Godot effects cannot be written in GDScript**, so the music is not
   crushed on the bus. While LO-FI changes the sound, `Audio` decodes the
   track itself (`AudioStreamPlayback.mix_audio`), crushes it, and pushes it
   into an `AudioStreamGenerator` that the music player plays. The queue is
   about a third of a second, topped up every frame in `_process`. Estimated
   cost, from rendering the samples: well under a millisecond a frame.
5. **Crushed at the track's own level**, before the player turns it down to
   the effects' level (D294); crushing the quiet signal would use only the
   bottom few steps. D296's 24 dB makeup gain is gone with its effects.
6. **Position is counted while crushing**: a generator does not know where
   in the track it is, so `Audio.music_position_sec` is where the feed
   started plus what was pushed, less what is still queued. Resyncing to the
   shared player uses it.
7. **Turning crushing on or off restarts the track where it is**, through
   the generator or straight from the file. Changing the steps while already
   crushing changes the crusher mid-stream, with no restart. LO-FI on at 16
   bits and 44 kHz plays the file as normal.
8. **The bus is back to equalizer, then meter.** The meter still shows the
   music as crushed, because the generator plays on the Music bus.

**Rules out.** A compiled GDExtension effect (not needed: GDScript is fast
enough); the low-pass "rate"; crushing after the volume drop.

**Not covered.** Whether a slow frame on a weak machine is heard as a gap.
The owner ran BB's LO-FI steps on 2026-12-01: it sounds good and every step
matched.

### D298 - Trader chat: MARKET replies may name the last year's figures
**2026-12-01 · Accepted** (the owner asked for mood, move, biggest gainer and loser) · builds on D240, D256 · `src/data/npc_chat_line.gd`, `src/sim/npc_chat_responder.gd`, `src/data/npc_chat_content.gd`, `docs/text-slots.md`

**What.** A MARKET reply could use only `{trader}` and `{player}`, so it could
say the market was up or down (its case) but not by how much or who led.
It now has six more slots, all describing the last year played:
`{mood}` (`bull` or `bear`), `{move}` (the index's move), `{gainer}` and
`{gainer_move}`, `{loser}` and `{loser_move}`.

**Where the figures come from.** The year's own record, which every machine
already has (D205 still holds): `index_move_percent` for `{move}`, which is
also what decides the mood, and `NewsSelector.company_move_percent` for each
company's move, the same figure the company news is chosen by. Gainer and
loser are among the companies alive at the start of the year; a bankruptcy is
-100%; ties go to the company higher on the board. A move is written by the
UI's `Palette.format_percent_change` (`+7%`), handed to the responder like the
money formatter, because a `src/sim/` class may not reach the UI; without it
the responder writes the same text itself.

**Before year 1.** There is no last year, and MARKET is answered as bull, as
before. A line using any year slot is skipped then, from a bag of its own so
the full bag is untouched once a year is in. To keep the question from going
unanswered, the validator now requires **every strategy to have a MARKET /
bull line with no year slot**. Bear lines are never said before a year, so
they may all use them. The shipped placeholders have no slots, so they pass.
*(Withdrawn by D438: without one, the trader answers with a STRATEGY line.)*

**Also.** `docs/text-slots.md` is new: every slot in every kind of written text
(news, whispers, chatter, the short squeeze, chat), what it becomes, and when it
comes out empty. It was split between development.md, the feasibility doc and
the code comments, and none of them had chatter's ticker slots and the chat's
side by side.

**Rules out.** Filling an empty value with a stand-in word before year 1
(that would be invented text); a separate "no year yet" case, which would add
eight more slots for the owner to write for a moment that lasts one turn.

**Not covered.** A market news line whose text uses `{company}` with an
industry target, or any slot with no target, shows the slot as written; the
validator does not catch it yet. Recorded in text-slots.md.

### D299 - A company named in a whisper is a link to its page
**2026-12-01 · Accepted** (the owner: "When a whisper lists a company in its
text, can that be 'clickable' and bring the user to that company's page?")

On the Market tab, in the current whispers and in **VIEW HISTORY**, the
company a whisper is about is underlined where its name appears in the words,
and clicking it opens the Company tab on that company - the same route the
Exchange, the Industries tab and the DESK's short interest list already take
(D222). The rest of the words, and the tooltip with the plain claim (D239),
are unchanged.

- **Only the whisper's own subject is a link**, at the first place its name
  appears. A whisper about a company, a squeeze or a squeeze ending names a
  company; a whisper about an industry names none, so it has no link. The
  name is found by the company's display name in the finished words, so a
  line whose words do not name it has no link either.
- **Not on the Company tab.** Its whispers are about the company on show, or
  its industry, so a link would go nowhere new.
- **How.** The words became a `RichTextLabel` (`WhisperRow`, theme variation
  `WhisperRich`: the Label's font, size, color and line spacing) so one part
  can be a `[url]`; any `[` in the words is escaped so nothing the owner
  writes is read as markup. The row emits `company_requested`; `MarketTab`
  passes it on; `MarketTabs` opens the company, which also closes the history.

**Rules out:** linking industries (no page of their own on that route);
links on the Company tab.

### D300 - The editor crashed opening any news item: a book's field read directly
**2026-12-01 · Accepted** · **fixes** D250/D252 · **restates** D224

**What happened.** Since D250 added `NewsBook.source_names`,
`NewsContent.build` read it as `book.source_names`. In the Godot editor a news
book is a **placeholder** (D224): its script is not `@tool`, so Godot keeps its
stored fields but runs none of its code, and a field the file does not set
comes back **null**, not the script's default. Seven of the eight books do not
set `source_names`. Reading null as a `PackedStringArray` crashed the editor
outright (signal 11), not with a script error. Two things call
`NewsContent.build` on the editor's books: the Inspector's **Requires**
picker, built whenever a news item is opened there, and the **News Flow** tab
when it opens. So both crashed.

**Fix.** `NewsContent.build` reads it with `book.get("source_names")` and
treats anything that is not a packed array as empty.

**Why no test caught it.** Every test runs the game's own code, where books are
real resources and `book.source_names` is always set. Placeholders exist only
inside the running editor, and no automated check opens the editor. The rule
that code run by the News Flow tool reads items and books only with `get` and
`is` (D224) lived in the tool's own files, while `NewsContent` is in
`src/data/` and is also run by the tool. D257 met the same null for packed
arrays in the chat files, and fixed it there only.

**Found** by running the editor headless with a throwaway plugin that opened a
market news item in the Inspector, then the News Flow tab: both crashed before
the fix and neither after.

**Now checked.** `tests/unit/test_editor_smoke_check.gd` starts the editor
headless with the plugin's smoke check switched on
(`addons/news_flow_chart/editor/editor_smoke_check.gd`): it opens all 165 news
items in the Inspector and then the News Flow tab. It passes on the fix and,
with the old line put back, fails with the editor's crash code
(-1073741819). It runs with the rest of the suite, in about 30 seconds.

**Rules out:** reading any field of a `NewsBook` or a news item directly in
code the editor tool runs (`NewsContent`, `NewsGraph`, `SameYearRules`,
`NewsFieldChoices` and the addon).

### D301 - Market news is chosen by the year it is shown in
**2026-12-01 · Accepted** (the owner: "show the real change"; "build the fix
here") · **supersedes** the market news half of D154 and D209's "last year's
mood and move"

**What was wrong.** The market news headline is shown in THIS YEAR'S NEWS
beside the year's own mood and moves, but since D209 it had been chosen by
**last year's** mood and index move. A line marked bull could appear beside
"-> BEAR!!!", and a line meant to follow a company's good year came a year
late. Nobody chose that. Before D209 the market headline was chosen after
the year's prices, from the year's own mood (D199). D209 merged it with the
special event, which D154 drew before prices from last year's mood - because
in StalkleHeads the mood is worked out from the index move, which the
event's dollars are part of, and choosing the event from this year's mood
looked circular. D209 kept that timing and recorded the owner's headlines as
"now read as last year's" in one parenthesis; the owner was never asked.

**Why it was never necessary.** The news's dollars are one plain term of the
price (`PriceIdentity`: fair value + event carry + flow, plus any squeeze),
the same as a base-game special event added on top of the year's change. So
the year can be worked out without the news first, the news chosen from that,
and the dollars then added.

**Now (`EarningsYearResolver`, `MovesBeforeNews`):**

1. The squeezes end, hold or fire as before (`_end_or_hold_squeezes`, split
   out of `_settle_prices` so it runs first).
2. `moves_before_news` prices every living company on a copy exactly as step
   5 will, with no news dollars, the squeeze lift included; and from those, the
   index move and its mood. It changes nothing and draws nothing.
3. `MarketNewsRules.draw` chooses the line from **that** mood and index move.
4. `_settle_prices` prices the year for real with the news's dollars in, as
   before. Nothing in the price path changed.

**What the screens show is the real change, dollars included** (the owner's
choice). So a line that needs a bull year is chosen in a year that was bull
without it, and its own dollars can still tip the shown mood; the same will
hold for the company movement conditions being added to market news. The mood
it was chosen by is kept on the result as `event_bag` (the field keeps the
special event's old name), and a client works it out the same way on replay,
so host and client agree.

**Squeezes.** The squeeze decisions are all made before the news, so they are
unchanged, and the news sees a squeezed company's lift in its move. The rule
"a squeezed price never falls in the year it fires" still holds against bad
news: the news's dollars go into the price before the lift is set, so the lift
still covers them (`test_bad_news_in_a_squeeze_year_is_still_covered_by_the_lift`).

**Industries** were never affected: an industry's move comes from its own
roll before any price, so it was already this year's.

**Determinism.** The draw takes the same place in the generator's stream; it
draws from a different set of lines. So every StalkleHeads seed plays as
before until the first year a different line is chosen, and differs from
there if that line has an amount. Year 1 is no longer always chosen from the
bull lines. The base game is untouched and its golden hash does not move.

**Measured** (4,000 ten-year seeds, the default ten, `tools/balance_report.gd`),
main before against this change: leader `TREND` 29.1% to 28.0% (P4 holds),
`LOWPE` 21.3% to 21.8%, `FOLLOW` 16.0% to 16.9%, `INCOME` 9.4% to 10.4%;
strategies winning at least 4% 7 to 6 (`HIGHPE` 4.1% to 3.8%); bull years 0.566
to 0.551; squeezes 0.91 to 0.89 a match. Small, as expected: only four shipped
lines move a price, and only by 5 to 20 dollars.

**Tests reseeded.** Two tests leaned on what particular seeds did and were
loosened, not weakened: the desk's per-trader record may now hold a net of 0
for a stalk two traders canceled out on (`test_each_traders_trades_add_up_to_the_desks_net`
treats 0 as no trade), and the margin hand-over test counts only seeds whose
call ends in a forced sale, with three more seeds so at least two do.

**Rules out:** choosing market news from last year's figures; choosing it from
the year's moves with its own dollars in (circular); showing moves without the
news's dollars.

### D302 - Movement conditions on news lines
**2026-12-02 · Accepted** (the owner: all kinds of news; several conditions,
any one enough, "the same as the other news requirements for movement"; "its
own industry/company", yes) · **builds on** D242 (a set of moves), D301 (market
news chosen by this year's moves)

**What the owner asked for.** A news line that needs more than the year's mood
and its own move: a market news line about energy that is only drawn when the
energy industry is Up or Surge; a chained follow-up held back until the market
allows it. `requires` (D210) already delays a follow-up until its leader has
been shown; this lets the author say *what the market must look like* too.

**Now.** Every kind of news line - market news, industry headline, company
news, whisper, chatter - has a list `move_conditions` of `MoveCondition`s. Each
names whose move it reads and the moves that satisfy it, ticked like a line's
own moves (D242), with the same edges (Crash -15% or below ... Surge +15% or
above):

| Target | Reads |
|---|---|
| Industry (named) | that industry's move |
| Company (named) | that company's price move; a company not trading that year never satisfies it |
| Its own subject | what the line is about when drawn: the headline's industry, the company of company news or a company whisper, the industry of an industry whisper, market news's target, the company a trader picked |
| Its own industry | the industry of that subject (for an industry, itself) |

**Any one condition that holds is enough** (the owner: "any one is enough.
Should be the same as the other news requirements for movement"); a line with
none asks for nothing. A line whose conditions do not hold is simply not a
candidate that year, exactly as if its own move did not fit: a follow-up waits
until a year they hold, and a same-year follower is skipped that year.

**Which year's moves (`NewsMoves`).** Each line reads the year it is shown in:
- market news, this year's moves **without its own dollars** (D301): the
  industries' moves, which are set before any price, and the companies priced
  without the news (`MovesBeforeNews.industry_moves` / `company_moves`). So a
  line that needs Energy up is drawn in the year Energy is up;
- headlines, company news and chatter, this year's moves as played - the
  same numbers the INDUSTRY REPORT and the company's change show;
- a whisper, heard at the end of a year about the next, **the year just
  played**: the next year has not happened, and its draws are secret.

**Why a list of small resources, not a string.** Like every news condition
(`NewsBands`), it is bands, not an expression, so the validator checks every
condition at load: a named industry or company exists, at least one move is
ticked, "its own" names nothing and is not used on market news that hits
nothing (it has no subject). Each condition is a sub-resource inside its line
in the book's `.tres`, so a book stays one file and Godot's Inspector edits
the list with no custom code.

**The News Flow tab.** The details panel lists the conditions under **Move Conditions**:
a row each with a dropdown (Its own subject, Its own industry, every industry,
every company), a checkbox per move and **Remove**, then **Add a movement
condition**. Every change writes a whole new list of new condition objects and
never changes one in place, so undo hands back the old list as it was. A box
shows them as `Needs: energy: Up, Surge or its own: Down`. The Inspector shows
the list with Godot's own array editor: a target dropdown, the id typed as
text, a checkbox per move.

**Determinism.** No shipped line has a condition, so every seed draws exactly
the same news as before. Conditions only narrow the candidates; they draw
nothing.

**Rules out:** conditions written as expressions; "all must hold" lists (the
owner chose any one); a condition read from a year other than the one the line
is shown in (or, for a whisper, the one just played); a whisper conditioned on
the year it foretells.

### D303 - The News Flow tab brings a box it opens or adds into view
**2026-12-02 · Accepted** (the owner: "when a new news item is added to the
grid, the player's view will move to it")

**What was wrong.** Double-clicking an item in the list shows its chain and
arranges it, but the chart's scroll did not move. Arrange centers a tree on
its root, so a chain often starts left of the view's edge or below it, and a
box put on the chart from elsewhere (a requirement picked from off the chart)
goes to the right of everything, past the edge of a wide chain.

**Now (`NewsChart.bring_into_view`).** After an item is opened from the list,
dropped on the chart, or put on it as the other end of an arrow, its box is
brought into view: if any part of it is outside the visible chart, the chart
scrolls so the box is in the middle. A box already wholly in view does not
move the view. The zoom is left as it is. It is done one frame after the
layout, once the boxes have shrunk to their contents and the panels beside the
chart have their widths: measured at once, the sizes were still the
unshrunk ones and the box was centered wrongly.

**Rules out:** always re-centering, even on a box already in view (the view
jumping under the mouse); changing the zoom to fit.

### D304 - Whisper sources earn their word: falls fast, climbs slowly
**2026-12-02 · Accepted** (the owner's idea and "build it") · **amends** D252, D253 · **revisits** D250-D251

The owner wanted reputation back with a different shape: easy to fall, hard to
climb, and a source that falls really is worse - it tells worse whispers and is
heard as often as its new word.

- **Five people, one word each** (`SourceReputation`). Each starts the match at
  the rating it is named for (A. Whisper starts Rock Solid). A whisper shows its
  person's name and the word that person has now.
- **The word is the truth.** A whisper is bent by the odds of its person's word
  now (D253's table), and a person is heard as often as its word is (the word's
  weight in `SOURCE_WEIGHTS`, scaled to the total; two people with one word are
  each heard that often).
- **The meter.** Each settled ordinary whisper: exact band +2, right direction
  (rise, hold or fall) but another band +1, the wrong way minus a cost for the
  word it has now: Rock Solid 12.7, Credible 3.0, Hit-or-miss 1.7, Questionable
  1.2, Gossip 0.6 (stored in tenths, all integers). The cost makes a source that
  behaves exactly like its word break even, from 1,350 players' whispers at D253's
  odds, so a Hit-or-miss source wrong half the time stays Hit-or-miss. Up a word
  at +4, down a word at -2, the meter then starting again at 0: falling is twice
  as quick. One miss drops Rock Solid.
- **One record for the match**, counting every ordinary whisper of a round - the
  shared ones, then each player's personal ones by id. Squeeze and crash whispers
  count for nothing (they come from the person who starts Questionable, shown with
  that person's word now).
- **The host works it out and sends it with the year** (`EarningsYearResult.
  source_reputation`, ten integers in the year record). A client never works out
  another player's personal whisper (D247 holds). A player can tell from a word
  moving that some whisper missed, but not whose or which.
- **On screen**: the word in brackets under the name, as before; in VIEW HISTORY,
  under the heading of the first round that uses a new word, a faint line "A.
  Whisper: Rock Solid -> Credible".
- **Easy to undo.** `SourceReputation.ENABLED = false` gives every round the
  starting words: the game of D253 to the draw (a test checks the draw; the
  balance tool's `--reputation=off` is that game). The change is
  one commit. Whispers move no price: **the golden hash did not move.**

**Measured** (4,000 ten-year seeds, the default ten strategies plus WHISPER; each
balance match has eleven players, so twelve whispers a year feed the record):

| Run | WHISPER | `TREND` | `LOWPE` | Winning 4%+ | RANDOM/leader |
|---|---|---|---|---|---|
| `--reputation=off` | 31.4% | 18.0% | 16.8% | 6 of 11 | 0.56 |
| **On, as shipped** | **28.6%** | 18.9% | 16.9% | 6 of 11 | 0.60 |
| On, heard by starting word (`--rep-heard=person`) | 28.4% | 19.2% | 16.9% | 6 of 11 | 0.60 |

P4 (no strategy above 30%) now holds. Measured on main as of D301, where the game without this change scores 31.4% (D253 measured 30.1% before D254-D301). Hearing a source by its word or by its starting word is within noise in these runs. With fewer players the record is fed more
slowly (a lone player's match: two whispers a year), so words move less and the
effect is smaller than measured here; the tool cannot measure a three-player game
against eleven readers.

**Rules out:** a record per player (a source's real odds cannot differ between
players); clients working the record out (D247); a miss being any whisper not
exactly right (Rock Solid would drop on a third of its whispers); drift not driven
by the record (D250).

### D305 - Whisper source names: one labeled box per starting rating
**2026-12-02 · Accepted** (the owner: numbered slots are "not a very good system") · **changes** D252's `source_names`

D252 put the five names in one list, `NewsBook.source_names`, Rock Solid first.
In the Inspector that is five boxes numbered 0 to 4, so an author had to
remember that 0 meant Rock Solid.

- **Five fields instead**, in a group: `source_rock_solid`, `source_credible`,
  `source_hit_or_miss`, `source_questionable`, `source_gossip`
  (`@export_group("Whisper Source Names", "source_")`), so the Inspector labels
  each box with the rating that person starts every match at. Each has a
  tooltip saying so, and that a name is not a rating (D304).
- **The game reads them as before**: `NewsContent.source_names_of` turns a book's
  boxes into the same five-name list, Rock Solid first, read with `get` for the
  editor's placeholder books (D300). Only the first book that names any is
  read; a blank box shows its placeholder.
- No shipped book had names, so nothing moves. A book file saved before this
  with a `source_names = null` line still loads: Godot skips a field that no
  longer exists, and drops the line on the next save.

**Rules out:** numbered slots for the names; a book holding names in more than
one place.

### D306 - Each whisper source has a display name and a full name
**2026-12-02 · Accepted** (the owner's request) · **adds to** D305

- **Display name** is the short name shown beside every whisper, on the
  Company tab and in the history and its change notes: D305's box, unchanged
  (`source_rock_solid` and so on), so names already written stay.
- **Full name** is a new box under each (`source_rock_solid_full_name` and so
  on). `WhisperRound.Line.source_full_name` carries it.
- **The tooltip on a whisper's source** (`WhisperRow.source_tooltip_words`):
  the full name, then the rating the person had when the whisper was heard.
  When that is not the rating they started the match with (D304), both:
  "Rock Solid -> Credible", the arrow the history's change notes use. Back
  at the starting rating, one rating again. No full name: the rating line
  alone. Both use "->", not "→", for a terminal look (the owner's choice;
  the year digest already used it).
- Read like the display names: the first book that gives any full name
  (`NewsContent.source_full_names`), with `get` for the editor's placeholder
  books (D300). Display only: nothing in a match changes.

**Rules out:** renaming D305's boxes to say "display", which would have dropped
the names already written in a book.

### D307 - The Company tab's earnings table is a grid
**2026-12-02 · Accepted** (the owner's request, from a screenshot with the lines drawn on)

The earnings table (TABLE view) was hard to read: the year headings ran into
each other ("Year 13Year 14") and wide figures sat against the edge of their
cell. Each "Year 13" is seven characters in a column seven wide, so two
right-aligned headings touched with no gap. It is now drawn as a spreadsheet.

- **Lines.** Every cell is a `GridCell` label: a dark line on its right and
  bottom, the faint line color `MinorRule` uses (D254). Each line of the table
  is a `GridRow` panel with the same line on its left; the year line is
  `GridHead`, which adds one on top. Together they close the grid on all four
  sides. `GridCellFaint` and `GridCellHeading` are `GridCell` with the `Faint`
  and `SubHeading` colors, because a label has one variation and the cells
  need both the lines and a color.
- **Stripes.** Every second figure line (Expenses, Margin, Price) is
  `GridRowStripe`: `GridRow` filled with the button fill, the next step up
  from the background in the existing palette. The panel color one step
  darker was tried first and was barely visible through the CRT overlay.
- **Padding.** A grid cell has one character (6 px) of room inside each side,
  so text never touches a line (asked for by the owner). The leading space the
  captions used for an indent is gone; the padding does that job.
- **Widths.** A year column is now 9 characters: 7 of text - "Year 20", or a
  seven-figure revenue - plus the padding. The caption column stays 16:
  "Earnings/share" plus the padding. The charts take the table's width, so they
  are wider by the same 10 characters.
- **A year with no figures yet has no column** (the owner, on seeing the
  first version in year 1 with three empty columns). The table starts with
  Year 0 and grows a column a year until it has five; the grid ends after the
  last year shown. A hidden cell takes no width (`CellRow.set_cell_shown`). The
  charts keep the full five-column width from the start, as before.
- **The split mark line sits under the grid, not in it** (`GridCellPadded`:
  padding, no lines), so an empty line does not show as an empty row.
- **Rows are as wide as their cells** (`SIZE_SHRINK_BEGIN`), so lines and
  stripes stop at the table's edge rather than running under the ledger.
- **The earnings box has no gap between lines** (`GridVBox`, separation 0): a
  1 px gap would break the left line and the stripes. Each cell's bottom line
  takes that pixel instead, so the table is the same height.
- **Checked** by `test_the_earnings_table_is_a_padded_striped_grid_that_clips_nothing`,
  which measures text against the room inside each cell (`CellRow.cell_overflows`)
  and fails at a year column of 8. `tools/company_table_shot.tscn` renders the
  table for a before and after picture.
- **Checked by hand** as section BH of manual-testing.md: passed 2026-12-02.
- **Base game unchanged.** Only this table uses the new variations; the golden
  hash does not move.

**Rules out:** color overrides on nodes; empty columns waiting for years
not yet played; a `GridContainer` in place of
`CellRow`s, which would lose the shared row widget the other text tables use;
column widths that fit only this match's numbers.

### D308 - Just one more turn: a finished solo match can be played on, and money stops at a ceiling
**2026-12-02 · Accepted** (the owner's request; answers recorded in one-more-turn-plan.md §6)

When a solo match ends, the result screen offers **JUST ONE MORE TURN** (the
owner's words). Pressing it plays the same match on past its end: the same
seed, nothing reset, for as long as the player likes. The full plan, the
measurements and the multiplayer proposal are in
[one-more-turn-plan.md](one-more-turn-plan.md).

- **`GameState.continued`.** `continue_match` (on `MatchAuthority`, then
  `GameSession`) sets it, clears `is_over`, and calls the pipeline's existing
  `open_match` hook. `YearSettlement` ends a match only when
  `has_passed_final_year() and not continued`, so a continued match never ends
  by itself.
- **The real end stays the end.**
  - Only its result is `is_final_year`, and it holds the winners.
    `GameState.final_result()` finds it.
  - `game_over` fires once. So the achievement reporter, the rejoin record and
    the lobby marking behave exactly as before. Achievements are not changed.
- **`settings.max_years` is never changed.** Everything tuned by match length
  keeps the original match's value: softening, StalkleHeads growth damping,
  whisper and news expectations.
- **Determinism.**
  - Playing on draws from the same match RNG, from where the final year left
    it.
  - StalkleHeads' final advance draws nothing ahead, because there was no next
    year. So `open_match` draws next year's earnings on continuing, and step 14
    of the year draws them every year after (`or state.continued`).
  - The same seed played on always plays the same extra years. The years before
    are untouched. Both are tested in both modes.
- **The screens.**
  - The year label reads `Year: 23` once played on (the owner's choice),
    `Year: 17/20` before.
  - The ready button no longer offers to finish a last year.
  - The market tab's mood strip keeps drawing past the configured length.
  - The result screen's verdict comes from the real end, its standings and
    "after N years" from today. In a continued match it hides VIEW BOARD and
    keeps JUST ONE MORE TURN as the way back to the board.
  - Playing on does not mute the music or remember the match for REJOIN GAME:
    it is the same game, not a new one, and a solo one.
- **The pause menu (phase 2).**
  - **RESULTS**, only in a continued match, opens the result screen brought up
    to date. It is the only way to that screen once a match is played on, since
    the match never ends again.
  - **YEAR BY YEAR**, in every match, shows the same list as the result screen's
    tab of that name, filled fresh each time it opens.
  - Both lists are filled by `YearHistory` (`src/ui/year_history.gd`). The
    wording of a year lives there once.
  - LEAVE TO TITLE SCREEN and QUIT TO DESKTOP are unchanged: they ask, then
    leave, with no summary (the owner, Q3).
- **Solo only.** A networked match needs everybody's agreement. That is plan §5
  and waits for the owner.
- **`MoneyRules`: money stops at 4e18 instead of wrapping.**
  - **Why.** Measured by playing real matches on for 1,000 years: a player who
    reinvests everything wraps net worth from +8.4e18 to −9.2e18 in years 767
    to 939 (base game), inside `price * shares` in `TradeRules.net_worth`.
    StalkleHeads gets as close.
  - **Where.** Net worth, holdings value, a buy's cost, a sale's proceeds, a
    forced margin sale's proceeds and dividends now go through
    `MoneyRules.times` and `plus`.
  - **Below the ceiling they are exact**, so the golden history does not move.
  - **The ceiling is 4e18, not 2^62**, so that a sum of two values at the
    ceiling still fits in an `int`.
- **Left alone (the owner, Q4).** Played on long enough, every moving stalk
  goes bankrupt and the board stops moving. That is the match's natural end.
- **Recorded for later (the owner).** Hitting the ceiling should set off a
  special event of its own. `MoneyRules.is_at_ceiling` is the detector. The
  event is unwritten.

**Rules out:**

- changing `max_years` to extend a match
- a second `game_over` or a second set of winners
- reseeding the RNG for the extra years
- playing on in a networked match before plan §5 is approved
- floats for money to dodge the wrap

### D309 - Every tooltip is wrapped by `TermTips.fit`, and a test says so
**2026-12-03 · Accepted** (the owner, from play: a long year's tooltip in YEAR BY YEAR ran off the screen)

The year-by-year list's WHAT HAPPENED tooltip held the whole year on one line.
A long year ("…rose 10 - split: My Pillow, Your Pillow, We're All Pillows!, …")
was wider than the window, so Godot drew it against the screen's edge, away
from the pointer, and cut it off. It is the same `HistoryRow` on the result
screen and on the pause menu (D308), so both had it.

- **The rule already existed** for StalkleHeads (D184). `TermTips.fit` wraps a
  tooltip at `MAX_CHARS` (36), and a narrow tooltip sits beneath the pointer.
  `HistoryRow` predates it and never adopted it. Neither did a dozen other
  tooltips whose text can be long: player and room names, the yeehaw refusal,
  "X is bankrupt.", the whisper source, three literals of 38 to 40 characters.
- **Now every `tooltip_text` in `src/` goes through `TermTips.fit`.** The one
  exception is a string literal of `MAX_CHARS` or fewer, which has nothing to
  wrap. `fit` leaves already-short text unchanged, so short tooltips look the
  same as before.
- **Checked** by `test_every_tooltip_is_wrapped_to_the_house_width` in
  `tests/unit/test_conventions.gd`. It names the file and line of any
  assignment that does neither. The rule was written down and still drifted,
  which is why it is a test now (D60).

**Rules out:** a custom tooltip control (`_make_custom_tooltip`) for one
widget; a wider limit for the history list alone.

### D310 - Hovering a holding shows the company's full name and its year's move, in both games
**2026-12-03 · Accepted** (the owner asked for it on StalkleHeads' HOLDINGS panel)

Mousing over a holding shows two lines: the company's full name, and its
move over the last year, `+6%` (no caption: the owner, after the first
pictures). The whole row carries the tooltip, and the ticker carries the
same one, so it does not matter where on the row the pointer rests.

- **The figure is the holding's move over the last year**:
  `MarketReadouts.year_move_percent`, the latest `StalkYearChange`'s price
  before against its price after. In a year the stalk split it compares two
  shares after with one before, because the split doubled every holding. The
  halved price would read as a fall of about half when nothing was lost.
- **It includes the special event.** That matches StalkleHeads' CHG column,
  which says it includes it (`TermTips.CHANGE`). The base game's "Yearly
  Change" column leaves the event out on purpose (game-rules.md §5), so in the
  base game the tooltip can differ from that column in an event year. The
  tooltip is about what *your holding* did, and the event moved it too.
- **Rounded to a whole percent** by `Palette.format_percent_change`, the
  shared formatter. Wrapped by `TermTips.fit` (D309).
- **The base game gets it too.** The base game uses the same `HoldingRow` and
  every machine keeps `state.history` (D118). It cost one argument. Before
  the first year ends there is no move, and the tooltip is the name alone.
- **From the year's record, not worked out by the row.** The readout is in
  the sim layer. The row prints what it is given.

**Rules out:** the move since the player bought (needs a cost basis nobody
keeps); a percent column on HOLDINGS (the panel is 26 characters wide).

### D311 - READY's margin call question lists what would be sold, from the plan the year carries out
**2026-12-03 · Accepted** (the owner asked to see the auto-sale ahead of time)

READY's question in an open call already said how much would be sold. It now
lists the sale under that, one line per holding: `TEAM: 50 shares at $181, $9,050`.

- **The same function as the real sale.** The lines come from
  `MarginRules.forced_sale_plan`. That is the function
  `MarginRules.apply_forced_sale` carries out at step 0 of the next year
  (`EarningsYearResolver._sell_for_margin_calls`). The preview and the sale
  cannot choose differently.
- **The prices are this year's, and that is exact, not an estimate.** The
  forced sale is step 0, before anything is drawn and before prices move. It
  sells at the prices the player is looking at. Prices do not move inside a
  trading window. So the only thing that can change the list is the player's
  own trading after closing the question. The sentence above the list already
  said "at this year's prices", so no new wording was needed for it.
- **One formatter for both ends.** `MarginSaleText` words the preview here and
  the report after the year (D312). The two can only differ if the sales do.
- **Checked** by `test_the_preview_is_exactly_the_sale_the_year_makes`
  (`test_margin_year.gd`): four calls of different depth, holding by holding,
  shares, price, total and wording. And by
  `test_the_question_lists_the_sale_and_the_report_after_the_year_matches_it`
  (`test_margin_screen.gd`), on screen.

**Rules out:** a second, approximate calculation for the preview; showing the
list in the MARGIN dialog too (it already says what must be sold, and the
question is where the player decides).

### D312 - After a year that sold for a margin call, a panel says what was sold
**2026-12-03 · Accepted** (the owner asked whether the game ever said what was sold on their behalf)

**The answer before this change:** yes, but only in two places that are easy to
miss. The bottom bar's year summary said `Margin call sale $9,050`, a total
only. The year in review's YOUR MARGIN ACCOUNT section had one line,
`Sold for the margin call  TEAM 50 at 181  = $9,050`. The year in review sits
inside the news panel, and a player who ticked the news panel's
"Don't show again" never saw it. The wipe-out report (D274) covers only a
wipe-out, not a forced sale.

**Now** a panel, SOLD FOR THE MARGIN CALL, comes up after such a year. It shows
in front of the news, and behind a wipe-out report if the same year did both.
It lists each sale in D311's wording, then the total, and has a
"Don't show again" box and Close.

- **The title is the year in review's own caption**, "Sold for the margin
  call", in capitals as panel titles are. The sentence under it is plain
  explanation, not the owner's wording: what happened and where the money went.
- **Don't show again** is unticked when the panel appears. It only appears
  while the setting is on. Ticking it saves at once, as the news panel's does
  (D102). The setting is `UserSettings.show_margin_sales`, key
  `show_margin_sales` in the `[game]` section of `user://settings.cfg`, on by
  default.
- **The way back is the MARGIN dialog**, not Settings: a switch, "Show what a
  margin call sold", on the dialog's bottom row beside **Close**, kept in the settings file like
  the report's box. Without it the box would be a one-way door (D102, D268).
  Settings was tried first. The title screen's card is a fixed 196 px (D290
  rules out growing it), Settings already fills it, and the two margin
  switches side by side need about 655 px where the card has 460. So it went to
  the one place every margin player has, which is also the only kind of game
  the report appears in. It shows only in a margin game; the base game's loan
  dialog never has it.
- **Multiplayer: the host's sale, never a local one.** The panel reads the
  local player's `MarginYearChange.forced_sales` from the year's record. On a
  client that record arrived from the host in the year's message
  (`StateSync._encode_margin_changes`, already on the wire since M2). A client
  computes nothing. `test_wire.gd` already checks that a replica's year
  matches the host's, forced sales included.

**Rules out:** a Settings row (it moves the title screen, see above); reusing
`ConfirmPanel` (a report has one answer, not two);
`WipeOutRow`'s before-and-after columns (a forced sale has no "after");
remembering the choice per match.

### D313 - Checkboxes are drawn in the game's colors, from one theme entry

Godot's own checkbox is a white box with a black tick. Beside the game's dark
green panels it looked like it came from another program, and in Settings the
boxes also took the Button look, filling the row with a green bar when ticked.

- **Four 10 by 10 icons** in `assets/sprites/ui/`: unticked (a `BORDER_STRONG`
  frame on `SURFACE`), ticked (an `ACCENT` frame with a 4 by 4 `ACCENT` square
  inside, like a terminal's `[■]`), and both again disabled (`BORDER` frame on
  `BACKGROUND`, the square in `TEXT_FAINT`).
- **Drawn by `tools/checkbox_icons.gd`**, from `Palette` by name, so a color
  change is a re-run rather than repainting by eye. Run it, then
  `--headless --import`.
- **One `CheckBox` entry in `stalks_theme.tres`**: the icons (radio variants
  too), no background in any state, a one-pixel accent outline for keyboard
  focus, and the label in `TEXT` that turns `ACCENT` on hover. Every checkbox
  in the game reads it: Settings, the single-player and host setup, the MARGIN
  dialog, and the Don't show again boxes on the confirm, news and margin sale
  panels. None of them sets a color of its own.

**Rules out:** per-scene styling of each box; drawing the box in code with
`_draw` (the theme already has a slot for exactly this). The News Flow editor
tool (`addons/`) is the editor's, not the game's, and keeps Godot's look.

### D314 - The holding hover's move is green, red or faint

The hover from D310 shows the year's move on its own line. It is now colored
as the board's CHG column is: `Palette.for_percent`, so a move printed as 0%
is faint, not green.

- **A built tooltip.** Godot's plain tooltip cannot color part of its text, so
  `HoldingRow._make_custom_tooltip` builds two labels in the theme's
  `TooltipLabel` style, the second colored. `tooltip_text` still holds the
  plain text, which is what Godot checks to decide there is a tooltip at all,
  and what the tests read.
- **The name passes the hover to the row.** The ticker (a `MarqueeLabel`)
  has an empty tooltip, and it lets the mouse pass, so Godot walks up to the
  row, the first control with tooltip text, and asks it to build the tooltip.
  Before, the ticker carried its own plain copy.
- Before the first year there is no move, so the plain tooltip (the name
  alone) is used.

**Rules out:** a `RichTextLabel` with BBCode (more moving parts for one
colored line); ": " between name and move, which was only wanted if the move
could share the name's line - it never does.

### D315 - A dropdown's list marks its choice with a round box in the game's colors

After D313 the checkboxes matched the game, but an open dropdown still marked
its choice with Godot's own gray disc and white ring. Three dropdowns show
these: **Game** on the setup screens, **Resolution** in Settings, and the
equalizer's preset list on StalkleHeads' MUSIC tab.

- **Four round icons** in `assets/sprites/ui/` (`radio_*.png`), the same
  colors as D313's square ones: a one-pixel ring, and a dot inside when
  chosen. Drawn by the same `tools/checkbox_icons.gd`.
- **Round, not square**, because a round mark is what says "one of these",
  where a square one says "any of these". The square icons stay on checkboxes.
- **`PopupMenu` in the theme** takes the round icons for its radio items, which
  is what an `OptionButton`'s list is made of, and the square ones for check
  items, should a menu ever have them. `CheckBox`'s radio slots, used when
  boxes share a `ButtonGroup`, take the round ones too; no box in the game does
  that today.

**Rules out:** hiding the mark (the highlighted row is where the mouse is, not
which game is chosen, so the list needs it).


### D316 - The test suite keeps its own settings and rejoin record

**Found by the test audit (docs/test-audit.md FM2, FM5).** The game and its
tests share one `user://` folder: on Windows,
`%APPDATA%\Godot\app_userdata\Stalks Stalks Stalks\`. A suite run on the machine
the game is played on rewrote the player's `settings.cfg`. After the audit's
baseline run it held volume 100 and a 1280×720 resolution, which D126 does not
allow. The run also wrote, then deleted, `last_match.cfg`, the record REJOIN GAME
uses. The only guard was a rule in docs/testing.md that each test driving
`Main` sets `_last_match_path`. One file followed it.

- **`UserSettings.file_path` and `LastMatch.file_path`**, static variables that
  start as `PATH`. Every `load_from()`, `save_to()`, `remember()` and `forget()`
  called without a path uses them. In the game nothing changes.
- **A GUT `pre_run_script`**, `tests/fixtures/test_run_setup.gd`, named in
  `.gutconfig.json`. Before the first test it:
  - points both variables at `user://test_run/`;
  - deletes what an earlier run left there;
  - puts the `Audio` autoload back at the default settings, because autoloads
    start before the hook and `Audio` began from the player's file.
- **`Main._last_match_path` starts from `LastMatch.file_path`**, so a test that
  never sets it still cannot reach the player's record.
- **A guard test**, `test_the_suite_does_not_use_the_players_own_files` in
  `test_user_settings.gd`, fails if a run started without the hook.
- **Cleanup that was missing**, so that no test depends on the order the tests
  run in:
  - `test_main_migration.gd` forgets the match it remembered.
  - `test_audio_service.gd` restores the volume in `after_each`.
  - `test_pause_menu.gd` restores the volume it set, and clears the preview
    before asserting there is none.
  - `test_music_audio.gd` re-applies the stored equalizer after rebuilding the
    buses.

**Why one switch rather than a path on every test.** The rule that every test
choose its own path was written down and was not followed. The settings file is
read and written from more than twenty places in `src/`, so passing a path
through all of them would put a test concern into the game's own signatures. A
single switch, set once before any test, covers tests not yet written as well.

**Rules out:**
- a custom `user://` folder in `project.godot`, which would move the player's
  real files as well;
- the game detecting that it is under test;
- leaving the cleanup to each test's good behavior alone.


### D317 - Tests that could not fail now can (test audit, batch 2)

**What was done.** The test audit (docs/test-audit.md, fix category 2) found
tests that would stay green with the rule they name broken. About 60 were
fixed, across 34 files, in four groups: sim and StalkleHeads economy; news,
chat and networking; migration, audio and core UI; and StalkleHeads UI with
the editor smoke check. Only test files changed. Three tests were added: a
second PANIC case, a board-header click, and a raw-RPC snapshot check that
replaces the old snapshot test.

**How each fix was proved.** Each fix was proved the same way. The `src/`
behavior the test guards was broken on purpose, and the test had to go red.
Then the file was restored and the test had to go green again. Examples:
- removing the creator handover in `ChatRooms.leave` (FN1);
- removing the row-click wiring (FU1);
- paying away players nothing (FM1);
- removing each static-stalk check from `YearResolver` (FS1);
- throwing away skipped events in `EventPool` (FS7).

Several old assertions stayed green under the same change. That is what the
audit meant by a false green.

**No fix found a rule broken in the shipped code, with one exception.**

The scroll-bar check (FU4) now opens every screen and widget scene and reads
each `ScrollContainer`'s real mode. Before, it read only the scene text, which
skipped any container left at the default mode. D174 says lists reserve their
bar's width. Four scene nodes do not (seven paths, because `market_tabs.tscn`
instances three of them):
- `game_over_screen.tscn` RankingScroll
- `company_picker.tscn` (its root)
- `company_tab.tscn` Scroll
- `music_tab.tscn` Top/ListFrame/ListColumn/Scroll

The MUSIC list is the likely visible one: its TRACK/LENGTH header sits outside
the scroll, so LENGTH moves out of line when the bar appears. The seven paths
are listed as `undecided` in
`test_gameplay_screen.gd::test_every_list_reserves_its_scroll_bar_width`, so
the suite stays green while the owner decides. Any other list left at the
default still fails. To enforce D174 on them, set the scenes to RESERVE and
delete the list.

**Not done, and why:**
- **FH8**, the source-history test, was fixed and then put back as it was. The
  fix wrote out one seed's history notes word for word, and those notes come
  from the shipped news books. The next news commit on `main` changed them and
  turned the test red with no code fault. That is the FH14 problem, tests tied
  to content the owner keeps writing, so FH8 goes with FH14 into category 4
  (scratch books built by the test).
- **FN4**, the regime validator's matrix check, cannot be exercised without a
  seam in `src/`, because `RegimeRules.TRANSITION` is a constant. It waits for
  a decision on that seam.
- **Retargeting, timing, duplicates and documentation** were left to the other
  categories. Timing items are fix category 3, which is batch 3.

**Rules out:** deleting or loosening a test to make it pass. Every change here
only made a test stricter or made it reach the case it names.


### D318 - A test cannot hang the suite or flake on the clock (test audit, batch 3)

**Fix category 3 of docs/test-audit.md: flakiness.** None of these had failed
yet. Each could make a run red, or never finish, for a reason that has nothing
to do with the code under test.

**Ports (FW28, FW29, FC12).** There were two port allocators:
- `NetHarness` drew a random base in 42400-42999. That range holds the game's
  own default port, 42420.
- `TestPorts` counted from the same fixed numbers in every process, so two
  suites running at once took the same ports.

Now there is one allocator, `TestPorts`. Each process takes a block of 500
ports, picked from its process id, between 43000 and 48999. Callers get bands
inside the block, and `NetHarness` gets the widest. The harness's retry on a
failed bind is gone. A failed bind logs an engine error, and GUT fails the test
for that whatever happens next, so the retry only hid the cause. Two runs at
once still share a block one time in twelve. Ruling that out would need a probe
bind, which fails the same way.

**The test-run folder (follows D316).** Two suites running at once shared
`user://test_run/settings.cfg`. In batch 2, one run read a setting the other had
just written. Each run now has `user://test_run/<process id>/`, and the setup
hook deletes the folders of runs that have finished.

**Seeds (FW8, FS19, FS20, FN9).**
- `StalksFixture.make_settings()` now sets `StalksFixture.TEST_SEED`. Before,
  every networked test played a market seeded from the clock.
- `StalksFixture.seeded()` does the same for the ten tests that start a match
  from `GameSettings.new()`.
- Five unseeded `RandomNumberGenerator`s now come from `StalksFixture.rng`. Two
  of them, in `test_npc_chat_responder.gd`, meant that "nothing typed is
  repeated" checked different lines on every run.

**Loops (FS18, FE15, FW14 and 21 more).** 24 `while` loops waited for a match to
end, a loan to settle or a squeeze to finish, with no limit. Each now counts its
rounds and calls `fail_test` past `StalksFixture.LOOP_CAP` (500).

**Real-time waits (FN12).** The two trader-typing tests in `test_messages.gd`
waited a fixed number of seconds; one had 0.3 s to spare. They now `wait_until`
the reply or the dots, with a five-second limit that only a reply that never
comes would reach. The splash-screen tests still wait real time, because time is
what they test. The audit found they cannot flake: the test and the tween run on
the same clock.

**Also:**
- the 14 deprecated `wait_frames` calls are now `wait_physics_frames`, which is
  what GUT says they always were;
- the three sessions `test_transport.gd` left as orphans are freed.

**Not done:** the fixed two- or three-frame layout waits (FH18). They have never
flaked, and the audit recommends keeping them unless one does.

**Rules out:** a retry around a bind, a real-time wait for something the test
can watch, and a test match seeded from the clock.


### D319 - A whisper about an industry need not name it

**2026-12-03, the owner's answer.** Two industry whispers in
`src/data/news/market.tres` do not name their industry:
`whisp_industry_much_worse_2` ("There's no more oil") and
`whisp_industry_much_worse_3`. A test required every industry whisper's words
to contain the industry's name. It had never drawn either line, until the news
added in commit 7966a0a changed which lines that seed draws.

**The lines stay as written.** The industry is already on screen. Resting the
mouse on any whisper's words shows its plain claim, such as "Energy will fall
sharply" (`WhisperRow.plain_claim`). On the Company tab, an industry's whispers
appear only on that industry's companies.

`test_a_whispers_truth_is_what_next_year_brought` now asserts that the plain
claim names the industry, instead of the words. `{industry}` stays available in
an industry whisper, and docs/text-slots.md now says it is optional.

**Rules out:** requiring a rumor to spell out its subject when the screen
already does.


### D320 - Tests do not break because news was added

**2026-12-03, the owner's question:** does it make sense for a test to break
every time content is added? No. The news added in commit 7966a0a turned three
tests red without any fault in the code. D319 dealt with one of them. These
are the other two:

- **`test_news.gd` `test_the_shipped_news_loads_and_validates_clean`** asserted
  exactly 12 market headlines. That was D209's check that the twelve old
  headlines all moved into the new format, and they did. The count line is
  gone. The rest of the test stays, since none of it depends on how much news
  there is: no load errors or warnings, no old prefix, and a target named for
  every line that moves a price.
- **`test_wire.gd` `test_a_rejoiner_sees_their_margin_call`** relied on seed
  4242 putting somebody in a margin call. The new news changed that seed's
  prices, so it stopped doing so. The test now takes the first of the margin
  seeds that does, and fails only if none of them does. It still goes red when
  a rejoiner's snapshot loses the call.

**The rule:**
- A test about the shipped content checks that the content is well formed. It
  does not check how much of it there is.
- A test about the rules builds its own content, or looks for a case rather
  than assuming one seed gives it.
- The remaining tests tied to shipped news are fix category 4 of
  docs/test-audit.md: FH14, about seven news-flow-chart tests, and FH8.
- `test_golden_history.gd` is the deliberate exception. It pins the base game,
  whose content does not change.

### D321 - Tests aim at the code that ships

**2026-12-03, fix category 4 of docs/test-audit.md, approved by the owner.**
Some tests were aimed at a function nothing calls any more, at a copy of the
code they checked, or at whatever shipped news there happened to be. They now
check the live path. Each rewrite was proved by breaking the `src/` code it
guards and watching it go red.

- **Dead paths.** FE3 and FE4 called `IndustryState.advance_all`, `advance`
  and `CompanyState.advance_earnings`, which the game stopped using in D205.
  They now drive `EarningsYearResolver.draw_ahead` and check each draw against
  a twin RNG: one swing per industry in id order, then two draws per living
  company. The two dead-path tests were replaced, not kept. The dead functions
  are still in `src/`, because `test_price_ledger.gd` still calls them.
  Removing them is a separate change.
- **Testing the engine.** FS9 checked GDScript's own `int()`. It now drives
  softened bear moves through the price model at 99 years and expects exactly
  -6 to -22.
- **The wrong guarantee.** FS11 compared two loads with each other. It now
  checks the order the game relies on, ascending id, including against files
  named in the opposite order.
- **Copies of the code.** FH7 and FH8 built their expected values with the
  same arithmetic as the code under test.
  - FH7 moved to `test_market_readouts.gd`, with hand-built years and exact
    values.
  - FH8 now uses hand-set source ratings and literal notes.
- **Signal sent by hand.** FW22: the three board tests faked `player_joined`.
  A new test in `test_networked_session.gd` does a real reclaim and checks the
  host sends it.
- **Pinned to shipped news (D320).** FH14: the News Flow Chart tests now use
  scratch books. One shipped-books test remains, and it works out every
  expected id rather than naming one. To check this, items, links and ids were
  added to the shipped books, and every test stayed green. The old tests went
  red on that content in 9 places.
- **Scratch folders.** The flow chart tests' scratch folders moved into the
  run's own folder (D318). They had been shared by every checkout, so two runs
  side by side could empty each other's books.

**What this rules out:** a test that names a shipped news id or a content
count, or that computes its expected value with the code it checks.

### D322 - The convention checker proves its own rules can fail

**2026-12-03, fix category 5 of docs/test-audit.md, approved by the owner.**

- **The gap (FC1).** The split-conditional rule caught only the three-line
  form, a line that is just `if x > 3`. The two-line form, `a if cond` above
  `else b`, passed, and five of them were in `src/` while the suite was green:
  `steam_service.gd`, `gameplay_screen.gd` (two), `game_over_screen.gd` and
  `lobby_screen.gd`. They are now if/else blocks with the same behavior. The
  rule also flags a line starting `else ` that is not an else block, and a
  line ending on `if` or `else`.
- **Why it went unnoticed (FC2).** No test ever gave a rule a line that breaks
  it. A predicate that can never match passes whatever the source says. Every
  rule in `tests/unit/test_conventions.gd` is now a named `_is_...` function.
  `test_every_rule_flags_its_bad_sample_and_passes_its_good_one` checks each
  against one bad line and one good line.
- **Four CLAUDE.md rules that had no check.** All four held already, with no
  violations, and now a test keeps them that way:
  - `src/sim` has no node base class, no `get_node`, `get_tree()`,
    `get_parent()` or `$` path, and no autoload.
  - No code draws from Godot's global random generator: no global
    `randi`/`randf` family, `shuffle()` or `pick_random()`.
  - Every `@rpc` states who may call it, where it runs and how it travels.
  - No node path from `/root`.
- **Proof.** Each new rule was broken on purpose and went red: a global
  `randi()` and an `await get_tree()` in `src/sim`, an `@rpc("any_peer")`, a
  `get_node("/root/Audio")`, the old lobby split put back, and the split
  predicate made to return false.

**What this rules out:** a convention check without a known-bad sample. A new
rule gets a row in the sample table when it is added. A new autoload must be
added to `_is_node_use`'s pattern, or `src/sim` could reach it unseen.

### D323 - Tests for the gaps the audit ranked highest

**2026-12-03, fix category 6 of docs/test-audit.md, approved by the owner.**
These are new tests only; nothing in `src/` changed. Each one was proved by
breaking the code it guards and watching it go red. None found a bug.

- **Gap 1 and G2, the host's own checks.** Every networked test went through
  `ClientSession`, which stops a request before it is sent, so the host's
  refusal never ran. `test_host_refuses_raw_requests.gd` sends each economy
  request raw from a connected peer with no seat. The host refuses every one
  and the match is unchanged. A raw negative margin borrow is refused too. Let
  through, it would make the debt negative.
- **Gap 2, a pinned StalkleHeads trace.** `test_stalkleheads_golden.gd`,
  beside the base game's `test_golden_history.gd`, which is unchanged.
  - Market news takes a draw from the match's stream and moves prices, so a
    trace on the shipped books would re-pin whenever news is added (D320). The
    trace uses four market news lines built in the test. Company news,
    whispers and chatter take no draw and move nothing.
  - Its record is written to `user://`, not the run's own folder, so the file
    a failure points at survives the next run.
- **Gap 3, Main after a migration.** `test_main_migration.gd` now drives Main
  over real ENet on loopback: settling in behind the new host, and a new host
  keeping the music deck and messages.
- **Gaps 5, 6 and 9.**
  - Gap 5: the NPC short seller's squeeze branches, in `test_npc_desk.gd`.
  - Gap 6: the D220 crash-whisper rate checked roll by roll, in
    `test_news.gd`.
  - Gap 9: the "Short squeeze over" and "holds" wording, in
    `test_market_readouts.gd`.
- **Gap 7, a StalkleHeads rematch.** `test_stalkleheads_rematch.gd`.
- **Gap 10 is not a test.**
  - `EventPool.bag_state`, `restore_bags` and `event_ids` have had no caller
    since the D209 change removed StalkleHeads' special events.
  - Their only possible use is the base-game gap that D177 and game-rules.md
    §5 leave open: a promoted host reshuffles the event bags.
  - Fixing that changes the base game's network data. Deleting them or keeping
    them for it is the owner's decision. They stay until then.

### D324 - The event-bag snapshot functions are deleted

**2026-12-03, the owner's decision on gap 10 of docs/test-audit.md (D323).**
`EventPool.event_ids`, `bag_state` and `restore_bags` are deleted. D177 added
them so StalkleHeads could keep its event bags with the match. D209 replaced
StalkleHeads' special events with market news and removed every caller, and
nothing has called them since.

**What this rules out:** keeping them for the base-game gap that D177 and
game-rules.md §5 leave open, where a promoted host reshuffles the bags. Fixing
that changes the base game's network data. If it is ever fixed, D177 describes
how they worked, and `git log -S restore_bags` finds the code.

### D325 - Test runs remove old runs' folders by age

**2026-12-03, a bug in D318 found during the test audit's last batch.** The
pre-run hook gave each run its own folder and deleted the folders of runs
whose process had exited, checked with `OS.is_process_running`. On Windows that
function answers false for any process the caller did not start, which was
checked against a running `explorer.exe`. So every run deleted the settings
file of every other run still going. The settings tests then failed now and
then, but only with two suites running at once: "shows the setting", "saved
the moment it is ticked" and "kept as a local setting".

`tests/fixtures/test_run_setup.gd` now writes a `started` file into its folder
and deletes only folders with nothing written for a day. A full run takes
under ten minutes.

**What this rules out:** using `OS.is_process_running` for a process this one
did not start.

### D326 - testing.md refreshed; duplicates and cosmetics cleared

**2026-12-03, fix categories 7 and 8 of docs/test-audit.md, approved by the
owner.** Findings already fixed by D316-D325 were checked and skipped.

- **testing.md (7).** About 25 claims that were false or stale are corrected.
  Examples:
  - the pre-D205 whisper claims
  - the four StalkleHeads tabs, now six
  - the 1.5x scale step
  - the 25% squeeze chance, now the D272 ramp
  - click-to-pin on the marquee
  - the networked test said to cover raw requests
  Rows were added for `test_one_more_turn.gd` and `test_holding_hover.gd`.
  Every per-file count is recounted: 2,277 tests in 85 scripts.
- **Duplicates (8).** Duplicate tests were merged or deleted, 15 fewer in all.
  Each deleted test's assertions are already made by a named test that is at
  least as strict, or were moved into one first.
- **Cosmetics (8).** Comments that no longer matched the code, docstrings on
  the wrong test, and lines that did nothing were fixed. Debugging prints were
  removed. The unused `StalksFixture.one_stalk` is deleted. `StubSteamService`
  now declares its variables in script order.
- **Wider convention checks (8).** Three checks in `test_conventions.gd` catch
  more:
  - a connection whose target is on the next line
  - every `print` variant anywhere in a line
  - placeholder markers in `docs/` from one shared list
- **Left open** (other categories or the owner's call):
  - FN4 needs a seam in `src/`.
  - FU5: the loan panel builds its own wording and derives a penalty in a
    node.
  - FU7, FU8: the board layout is tested at 1280x720.
  - FU15, FU23, FU26, FC15, FC18, FC19: moves across files.
  - The FU4 scroll-bar scenes stay on the undecided list.

### D327 - Loan warnings ask LoanRules; the board is tested at its real size

**2026-12-03, findings FU5, FU7 and FU8 of docs/test-audit.md, fixed at the
owner's request.**

- **FU5, a game rule worked out in a node.**
  - **The problem.**
    - The loan panel wrote out "10%", "15%", "25%" and "a third seizes" by
      hand.
    - The gameplay screen worked out for itself which miss costs which
      percentage, a second copy of the rule in `LoanRules.process_year_end`.
    - CLAUDE.md says a node never computes a game rule.
  - **The fix.** `LoanRules` now answers each question:
    - `max_loan_percent()`
    - `next_miss_seizes(missed_so_far)`
    - `miss_multiplier(miss_number)`, which `process_year_end` charges with
    - `next_miss_penalty_percent(missed_so_far)`
  - **On screen.** Both screens use these functions. "Third" comes from the new
    `Palette.ordinal_word`, so the panel's words read as before.
  - **Proof.**
    - `test_loan_rules.gd` pins the answers to 25, 10, 15 and seizure on the
      third miss, then checks each against what the year end really charges.
    - With the first-miss multiplier moved to 1.20, only the tests that pin
      the rule went red. Both screens followed.
    - Putting "10%" back by hand in either screen turned the screen tests red.
- **FU7 and FU8, layout tested at twice the real room.**
  - **The problem.** Three tests laid the board out at 1280x720, but a screen
    is always 640x360, whatever the window (D96, D126).
  - **The fix.** They now run at 640x360. The squashed half of the scroll-bar
    test runs at 640x200.
  - **What "the board has room" means now.** All ten rows fit: the scroll is
    as tall as the rows' own minimum heights add up to, and no bar shows. At
    640x360 that is 210 px for 169.
  - **Proof.** Rows 30 px tall turned two tests red, and an uninset header
    turned the alignment test red.

### D328 - Tests live in the file for what they test

**2026-12-03, findings FU15, FU23 and FU26 of docs/test-audit.md, fixed at the
owner's request.** Thirteen tests sat in screen test files without touching a
screen. They moved to the files for the code they test, so somebody looking
for a rule's tests finds them beside the rule's other tests.

- **FU15, out of `test_screens.gd`:**
  - The host-is-the-first-player pair moved to `test_host_migration.gd`.
  - Paying a fresh loan early moved to `test_local_session.gd`. It now checks
    the balance falls by exactly what was paid, not just that it fell. A
    payment that took one less off went red; the old check stayed green.
  - The below-minimum refusal was a duplicate. Its one extra check, that the
    refusal comes once, was added to `test_paying_a_loan_is_validated` before
    the test was deleted.
- **FU23, out of `test_lobby_screen.gd`:** six session tests moved to
  `test_networked_session.gd`, and the `Palette.list_names` test moved to
  `test_market_readouts.gd` beside the shared formatter. The six are:
  - the host need not ready themselves
  - a host alone can start
  - the host cannot kick themselves
  - no kicking once the match is on
  - a join that never completes gives up
  - the join clock stops once the host answers

  They no longer build a lobby screen they never read, and their signal
  handlers are named methods.
- **FU26:** `MarketReadouts.per_share_adjusted` moved from
  `test_drawn_chart.gd` to `test_market_readouts.gd`.
  `Palette.ordinal_word` (D327) moved there too.

### D329 - The level test uses the tool's measure; the 15% penalty is written out

**2026-12-03, findings FC15, FC18 and FC19 of docs/test-audit.md, fixed at the
owner's request.**

- **FC15.** `test_audio_service.gd` had its own copy of the loudness measure
  in `tools/measure_loudness.gd`, so the two could drift apart unnoticed. The
  tool now has static `loudest_window_db` and `peak_db`, and the level test
  preloads the tool and calls them.
  - No global class was added, so nothing in `src/` can come to depend on
    `tools/`.
  - Proof: shortening the tool's window to 0.05 s turned the level test red.
- **FC18.** The second-miss test expected `int(before * 1.15) - before`, the
  code's own formula, which would follow a change of rounding direction. It
  now expects the hand-worked figures:
  - the balance 3089: 2915 with a year's 6% interest, truncated
  - the penalty 463: 15% of 3089 is 463.35, truncated

  The audit had given the balance as 2915; it left out the year's interest.
  Rounding up instead of truncating now turns three tests red.
- **FC19.** Already fixed in batch 2: the two seed-dependent fallbacks became
  assertions (FU10, FW7).

### D330 - The transition-matrix check takes the matrix

**2026-12-03, finding FN4 of docs/test-audit.md, fixed at the owner's
request.**

- **The problem.** `ContentLibrary._validate_transition_matrix` read the
  constant `RegimeRules.TRANSITION`, so no test could hand it a broken row.
  The test named for it summed the constant itself and never reached the
  validator.
- **The fix.** The check is now `ContentLibrary.transition_matrix_errors
  (matrix)`. The validator calls it with the real constant, so the game
  behaves as before.
  - `test_content_library.gd` hands it a matrix with a row summing to 99, a
    row one entry short and a row missing, and expects the three errors word
    for word. The real matrix gives none.
  - The old test in `test_news.gd` keeps its strategy half, under a name that
    says so.
- **Proof.** Dropping the row-length check turned the new test red.
- **Not covered.** That `validate()` calls the check at all: the real matrix
  is clean, so removing the call changes nothing a test can see. A broken
  matrix is still caught by `test_regime_rules.gd`, which sums the constant's
  rows.

### D331 - The music list's LENGTH heading ends where the times end
**2026-12-03, finding FU4 of docs/test-audit.md, fixed at the owner's request.**

- **The problem.** The Music tab's TRACK / LENGTH header sits outside the scrolling track list, so the list's scroll bar narrowed the rows but not the header. LENGTH ended about 4 pixels right of the times under it, over the bar.
- **The fix.** The same as every other list with a header outside its scroll (D36, D174): the list reserves its bar's width (`vertical_scroll_mode = 4`) and the header sits in a `HeaderSlot` margin inset by exactly that width (`music_tab.gd`, `_ready`).
- **The other three lists FU4 found** (final standings, company picker, Company tab) stay at auto. None has a header outside its scroll, so nothing can fall out of line. `test_every_list_reserves_its_scroll_bar_width` names them as `no_header_outside`.
- **Tested by** `test_music_tab.gd::test_the_length_heading_ends_where_the_times_end`, with the bar hidden (one track) and showing (forty). Removing the inset turns both checks red (288 against 284).
- **Not checked by a test.** How it looks: compare the Music tab's LENGTH heading with the times under it.


### D332 - Playing a networked match on: the host decides, and the year gate does the waiting
**2026-12-03, built at the owner's request. Design: docs/one-more-turn-plan.md §5.**

D308 let a finished solo match be played on. This extends it to a networked one.

- **The host decides; nobody votes.** The host's result screen has JUST ONE
  MORE TURN beside Return to lobby. Pressing it plays the match on at once and
  tells every client.
  - A first design opened a vote and waited for every connected player to say
    yes. That is the design D124 rejected for rematches: the agreement is
    shared state that must survive drops and host migrations, and a vote with
    no timer can wait for ever. Games that make a group agree (a ready check,
    a fighting-game rematch, a Source-engine vote) always run a countdown, and
    this project has none.
- **Playing on is a "ready for the new year?".** The seats are the same seats,
  so the ordinary year gate decides who is waited on (D47, D110). A player still
  reading the results has not pressed Finish, so the year waits for them; one
  who drops becomes away and is not waited on; the host can kick. No new
  waiting rule exists. This was the owner's point.
- **Nobody is moved.** A client stays on whatever screen it is on. Its result
  screen says "<host's name> has continued the game" and its button becomes
  **Play On**, which only changes screen: the client's copy is already the
  played-on match. The final board says the same and its button still leads
  back to the results.
- **Clients may ask first.** **Request to Play On** is the twin of Request
  rematch: it names the client on the host's screen ("Guest asked to play
  on.") and gates nothing. The words on all three buttons and the note are the
  owner's.
- **One decision at a time, without a flag.** After a rematch is offered,
  `can_continue_match` is false because the lobby is open and the finished
  match is gone. After playing on, `can_offer_rematch` is false because the
  match is no longer finished. Each rules the other out by itself.
- **Two RPCs.** `_rpc_ask_to_play_on()` (any peer, no arguments, the sender is
  who asked, dropped in silence when there is nothing to ask about) and
  `_rpc_match_continued(snapshot)` (authority, to every seated client). The
  snapshot gains `continued`, so a client knows and a client promoted to host
  never ends the match again.
- **A running match again outside the game.** On `match_continued` every
  machine remembers the match for REJOIN GAME again and the host sets the Steam
  lobby back to playing, undoing what the real end did (D115).
  - So a player who leaves **after** the host played on can come back.
  - One who left the results **before** the host chose cannot: their machine
    forgot the match when it ended. Keeping the record would mean undoing D115
    for every finished match, for a player who walked out of a game that was
    over.
- **Restore point.** The tag `before-multiplayer-one-more-turn` marks `main`
  before this was built, and it landed as one merge commit, so
  `git revert -m 1` on that merge takes it out (plan §5.8).
- **Tested by** `test_one_more_turn_networked.gd` (24 tests, over a real
  socket). **Not tested:** Steam's half - the lobby state and the rejoin
  record - which needs two Steam accounts; manual-testing.md section BN.

### D333 - Four yeehaws, one picked at random, the same one for everybody
**2026-12-04 · Accepted** (the owner, who recorded the clips) · **amends** D221

- **Four yeehaw clips** in `assets/audio/yeehaws/` (`AudioService.YEEHAWS`)
  replace the original's one. Every time a yeehaw is given, one of the four is
  picked at random. The original's `assets/audio/yeehaw.wav` is no longer
  played; the file is kept.
- **Leveled to `bull2` like every other clip (D221).** `bull2` is confirmed in
  code as the clip the volume slider previews (`play_volume_preview` plays
  `BULL[1]`). The files themselves were re-saved by `tools/level_sounds.gd`
  (16-bit WAV, 44.1 kHz), not given a volume offset in data, so the existing
  test `test_every_clip_is_as_loud_as_the_volume_preview` covers them with no
  new mechanism. Loudest 300 ms, measured in Godot after import:

  | Clip | Before | Gain | After |
  |---|---|---|---|
  | bull2 (the preview) | -37.7 dBFS | | -37.7 |
  | 12_08_yeehaw | -33.1 | -4.6 dB | -37.7 |
  | 12_09_yeehaw | -32.1 | -5.6 dB | -37.7 |
  | 13_08_yeehaw | -37.6 | -0.1 dB | -37.7 |
  | 14_08_yeehaw | -37.1 | -0.6 dB | -37.7 |

- **The session picks, once, where the yeehaw is given, and sends the pick.**
  `GameSession.yeehaw_given` carries a third value, `clip`. The host picks it
  in `_apply_yeehaw_give` and sends it in the same `_rpc_yeehaw_given` that
  already announced the yeehaw, so every player hears the same clip. Offline,
  `LocalSession` picks it. The audio service only looks it up, wrapped round
  the pool (`AudioService.yeehaw_clip`), so no number can miss.
  - Each client picking its own would have been one line less, and every
    player would hear a different yeehaw for the same moment.
- **The pick has its own random numbers**, `GameSession._yeehaw_rng`, unseeded,
  as shuffle's are (D289). The match's generator is never touched: a draw from
  it would change every price after the first yeehaw, and replays and
  `test_golden_history.gd` with them. A test checks the match generator's
  state is unchanged across a yeehaw.

**Rules out:** a per-clip volume offset in data (the files are leveled
instead); a client picking its own clip; the clip drawn from the match's
seeded generator.

**Tested by** `test_audio_service.gd` (four clips, each pick plays its own,
wrapping, every clip reachable from the session's pick, all at the preview's
level) and `test_networked_session.gd` (host and client hear the same clips
over a real socket; the match generator is untouched). **Not tested:** what
the clips sound like; manual-testing.md section BO.

### D334 - A price that goes up "increased by", not "rose by"

2026-12-04. The owner's wording. Every line that names a company and the
amount its price moved now reads "Meowly increased by 10" or "Every Technology
company increased by 10" instead of "rose by". A fall still reads "fell by".

- **Two places build the line.** `YearEventText.moved` writes it for
  StalkleHeads market news and the short squeeze; `GameplayScreen` writes the
  base game's special-event effect ("Stryker increased by 20"). Both changed.
- **Only the "<name> rose by <amount>" form.** Words that describe a move
  without an amount ("rose 9%", "Outcome: rose sharply", "the companies that
  rose most") are not this line and are unchanged.

**Rules out:** "rose by" on any amount line.

**Tested by** `test_market_readouts.gd` (the squeeze and news effect strings).
**Not tested:** the base game's event effect label, which no test reads.

### D335 - Player shorting: no, not now

**2026-12-04 · Decided by the owner** · player-shorting-study.md §9, §10

**Answered.** Shown the player shorting study and its recommendation, the owner
answered "no shorting for now". D269 stands: players cannot short.

- **Question 1 of the study's §10 is answered no.** Questions 2-8 only applied if it
  was yes, and question 9 (run phase X0 first) only if it was not a plain no, so none
  of them is open.
- **Why** (the study's §1 and §7). A short loses money on average against almost
  every signal a player can see: -14.8% a year on the highest P/E, -32.6% on a
  FLAGGED company, -10.5% on a DISTRESS one. Only a SQUEEZED company pays (+19.9%),
  which is a bet on the crash. One player shorting DISTRESS companies, counted in
  short interest, raised LOWPE's win rate to 32.9%, over the P4 line. Shorting with
  a whisper, the likeliest way to break P4, was not measured. The build is about the
  size of the margin build (M0-M5).
- **"For now."** The study stays as the plan if this is reopened: the reduced
  version (§9), and phase X0, a measurement with no game code, before any build.

**Rules out:** player shorts, and every short-related control, readout and RPC, until
the owner reopens it.

**Not tested:** nothing was built.


### D336 - The rankings tooltip says what a player owns, never how many

**2026-12-04 · Decided by the owner** (mockups approved with every recommendation)

**Decision.** Hovering a player's row in the rankings - the base game board,
the StalkleHeads side panel's RANKINGS, and the game-over rankings - shows the
name and tags as before, then a list of what that player owns. Ownership only:
one share is enough, and no share count is ever shown. The text comes from
`RankingHoldings` (src/sim/ranking_holdings.gd), a pure helper;
`RankingRow.display` takes it as a string.

- **One question.** `PlayerState.invests_in`, the same one both Investors lists
  ask (D103), so the three places can never disagree about who is in what.
- **No wire change.** Every client already holds every player's holdings (D105).
- **Live, not frozen at the year's start.** The row is rebuilt on every
  broadcast, so a trade shows at once, as it already does in the Investors
  lists. Frozen would have the tooltip disagree with them mid-year. The
  rankings' *order* stays the year's result, as before.
- **Base game: full names in board order, one per line.** Ten stalks, always on
  the board in that order. A long name wraps at `TermTips.MAX_CHARS`.
- **StalkleHeads: tickers, alphabetical, comma-separated.** The Exchange re-sorts
  by whatever column a viewer picks, so board order would differ between
  screens; alphabetical is the same for everybody. Dozens of companies would
  not fit one per line.
- **BERRY BONDS is left out, not shown as "(anonymous)".** D103 keeps its
  investors private; an "(anonymous)" line in a player's tooltip would name
  them. A player holding only BERRY BONDS reads as owning nothing. Driven by
  `investors_are_anonymous`, not the id.
- **The net worth gives the same tooltip** (its `mouse_filter` is now STOP), so
  the whole row answers except the ready dot, which keeps its own.
- **Also on the game-over rankings**, which share the row: what each player
  finished owning.
- **No heading.** The list sits straight under the name and tags, the owner's
  choice on 2026-12-04 after trying "Owns:", then "Owned:" and "Holdings:" by
  mode: a heading was not needed. A player with nothing to list reads
  **"None"** (`RankingHoldings.NOTHING`), the owner's word.

**History.** A broader public-holdings plan (`0b51024`) was reverted on purpose
(`130e5f8`). This is the only piece of it built, and nothing else in it is
implied.

**Rules out:** share counts in the tooltip; a frozen copy of holdings for it;
naming BERRY BONDS holders anywhere.

**Tested:** tests/unit/test_ranking_holdings.gd (the helper and the row), and one
test each in test_gameplay_screen.gd (live), test_stalkleheads_screen.gd (side
panel, tickers), test_screens.gd (game over) and test_client_board.gd (a client
seeing the host's holdings over a real connection). **Manual test passed
2026-12-04:** two local exports, base game and StalkleHeads - a real hover on
the name and net worth, live after a buy and a sell, BERRY BONDS left out, and
the game-over rankings. Passed again the same day after the wording changes,
with no heading and "None".


### D337 - A migrating player is told what is happening, in the owner's words

**2026-12-04 · Decided by the owner** (the wording) · **closes D105's deferred item**

**Decision.** While a match or lobby moves to a new host, a notice sits over the
frozen screen (`MigrationNotice`, src/ui/widgets/migration_notice.tscn):

- **"Migrating to new host..."** from the moment the host is seen to leave
  until Steam names a new owner.
- **"<name> will now host. Migrating..."** once it has, with the new host's
  display name.
- **Gone** when the match resumes - on the new host, or behind it - or when the
  migration is given up on.

The words are the owner's, verbatim apart from a typo fixed. Nothing else may be
written into this notice without asking.

**Where the name comes from: this client's copy of the match, by Steam id**
(`LobbyMigration.new_host_name`). It is the name the board has shown all game,
every client already holds it (D105), and it needs no Steam call - so it is
testable. A new owner missing from that copy keeps the first sentence rather
than printing half of the second.

**Where each screen learns it.** All in `Main._process`, the poll that asks
Steam who owns the lobby:

- **The other clients:** the first poll that answers `JOIN_NEW_HOST`. Every
  later reconnect attempt sets the same words again, harmlessly.
- **The promoted player:** the poll that answers `BECOME_HOST`. Their own
  screen then stays frozen for half a second (`NEW_HOST_START_SECONDS`) before
  hosting.

**What the new host sees: its own name in the second sentence** - "Ada will
now host. Migrating..." on Ada's screen. No other wording was given for that
screen, and this sentence is true there. A dedicated line for it ("You will
now host..." or similar) would be new words, so it is the owner's question
rather than something written here. **Settled by the owner on 2026-12-04:
keep it as is.**

**How it is taken down.** Every way out of a migration goes through
`_end_migration`, which hides it. `_swap` hides it too, the same as the other
overlays, so a screen change that happens some other way never leaves it over
the title.

**Built like the other overlays.** A `Control` child of `Main`, raised to the
top when shown, styled from the shared Theme (a `PanelContainer` card and a
plain `Label`, the same as `ConfirmPanel`). Its dim layer stops mouse input to
the frozen board, whose buttons would act on a session that is going away.

**Rules out:** any wording not supplied by the owner; a Steam persona name in
place of the in-match name.

**Tested:** test_main_migration.gd - both sentences, the departed host never
named, the new host's own screen, a missing seat keeping the first sentence,
the notice drawn over the board, and it clearing on hosting, on giving up, on
a transport that will not open, and on reconnecting behind a new host over real
ENet. test_lobby_migration.gd - the name lookup. **Manual test passed
2026-12-04:** two local exports on two machines, the host quitting - both
sentences shown on the promoted player's screen and cleared when the board came
back. **Not tested:** the JOIN_NEW_HOST branch has still never run in play (it needs a
third machine, manual-testing.md A9 steps 37-40).

### D338 - The Company tab's charts write their axes as text

**2026-12-04 · Accepted** (the owner, after before-and-after pictures)

The owner asked to see the Company tab's five charts (PRICE, SALES, MARGIN, PER
SHARE, P/E) with axes like the Industries tab's BY YEAR chart, a text chart (D181):
`13|` at the top, `|` down the side, `0+-----` along zero. Pictures were made from
the real game, a mockup branch that was never merged. Approved, with one change:
more room between the values and the axis, because the bottom value and the `+`
nearly touched.

**What changed: the axes only.** `DrawnChart.set_text_axes(true)` writes them with
`draw_string` instead of drawing lines:

- `|` on each 12 px text row down the side;
- `+` where the bottom line meets the side, then `-` to the end of the latest year
  (D264). When the scale crosses zero, that line is the zero line, labeled `0`;
- the top and bottom values left of the axis, on its top and bottom rows.

The plotted lines, candles, bars, colors, legend and year numbers are unchanged
(D188). The characters are the ones `TextChart` uses (`AXIS_V`, `AXIS_CORNER`,
`AXIS_H`).

**The plot is a whole number of text rows tall.** The rows are counted from the
bottom line, 12 px apart. The plot's height was not a multiple of 12, so the top row,
which carries the top value, sat up to 11 px off the top of the plot.
`ChartGeometry.snap_to_rows` makes the plot shorter from the top to whole rows. The
bottom does not move, so the chart still lines up with the ledger's Total (D264).
The cost is up to 11 px of plot height (about 5 on the Company tab).

**The `-` lie on the line they stand for.** Each row is written so that the font's
`-` lands on the pixel row of the bottom (or zero) line: `DrawnChart.MINUS_RISE`,
4 px from the middle of a `-` to its baseline, measured on Terminus at the game's
size. A different font needs it measured again.

**The gap.** The axis characters sit in their own cell, `TEXT_AXIS_GAP` (2 px) after
the five-character value column, and the plot starts after that cell. This pulls the
`+` about 4 px away from the value instead of about 1 px (the owner's change). The
plot is 5 px narrower as a result.

**Known limits, seen in the pictures and accepted:**

- The font's `|` and `-` do not fill their cell, so both axes look dashed, as they
  do on the industry chart.
- The `-` run ends on a whole character, so it can stop up to 3 px short of the
  latest year's slot, or run up to 3 px past it.
- On a scale that crosses zero, the rows are counted from zero, so the top and
  bottom values can sit up to 6 px off their rows. No Company chart crosses zero
  in play: every margin target is at least 1% (`RegimeRules.MARGIN_TARGET`), so
  profit, margin and earnings stay positive.

**The Market tab's index chart keeps its drawn axes.** Only the Company tab was
asked about. Turning it on there is one call (`set_text_axes(true)`) if wanted.

Presentation only: no game state, and the golden hash does not move.

**Rules out:** snapping the scale itself so zero lands on a row (it would move the
plotted data); text axes drawn as pixel lines that only look like characters.

**Tested:** `test_drawn_chart.gd` - the gap, snapping, the rows, the length of the
`-` run, a chart with text axes being whole rows tall and the same as before with
them off. `test_company_chart_width.gd` - all five Company charts have text axes
and are whole rows tall, and still line up with the ledger. **Not tested:** how the
characters look (manual-testing.md BQ, **passed 2026-12-04**).


### D339 - Margin calls, forced sales and wipe-outs are announced to every player
**2026-12-04 · Decided by the owner** · **changes** D270 (its privacy half; forced sales still enter order flow) · game-rules.md §9.7

**What changed.** D270 kept a player's margin events private. The owner decided
all three are now announced to everyone: a **margin call** made at a year end, a
**forced sale** at the next year's start, and a **wipe-out**. D270 itself said
that if holdings became public, announcing calls was the natural next step.
Holdings became public in D103/D105, and the rankings tooltip shows them (D336).

**Where: the year in review, and nowhere else.** The owner was shown four
places as real renders: the year in review, the news strip, a tag in the
rankings, and chat. The owner chose the year in review only. A new section,
**MARGIN CALLS**, sits under the outliers and above YOUR MARGIN ACCOUNT, with
one line per event: the player's name, the event in `Danger`, and a detail.
Every player sees the same lines, including the player they happened to. That
player still gets YOUR MARGIN ACCOUNT below it, with the figures the public
line leaves out. The Market tab's narrow copy shows the section too, with each
line split in two.

- **Not the news strip**, because its effect line is already cut off in a busy
  year.
- **Not a rankings tag**, because the name column cut "(margin call)" to
  "(marg…" in the render.
- **Not chat**, because chat has no system lines, and adding them would be a
  new mechanism.

**What each line says** (`MarginAnnouncementText`):

- **Margin call:** the equity percent and what must be sold.
- **Forced sale:** each sale (ticker, shares, price) and the total.
- **Wiped out:** "bankrupt".

Interest alone is not announced. It happens to everyone who owes, every year,
and nobody would act on it. Players come in seat order, and a forced sale comes
before a call because it happens at the year's start.

**The wording is placeholder.** It is the wording of the mockup the owner
approved by choosing the placement. The section's heading and the three event
names are constants in `MarginAnnouncementText`, so changing them is a one-line
edit. Two label suggestions were offered and not taken up, so they are
unchanged: "Sell $X of stalks" and "SOLD FOR THE MARGIN CALL".

**No wire change.** `HostSession._advance` already sends the same encoded year
result to every peer, and that result carries every player's `margin_changes`
(StateSync, since M3). The snapshot already carries each player's
`margin_owed` and `margin_call` (D105). A client had the data and showed only
its own.

**Rules out:** announcing in a dialog that interrupts other players; naming
what is owed or the interest in public; changing D270's order-flow half.

**Tested:** `test_margin_announcement_text.gd` covers each event's words, a
wipe-out not also reading as a call, a sale coming before a call, interest
alone giving nothing, and seat order. `test_margin_screen.gd` covers the
section above YOUR MARGIN ACCOUNT after a forced sale, the Market tab's
two-line copy, and no section in a quiet year or an interest-only year.
`test_margin_announcements_wire.gd` runs over real loopback ENet: the client
sees the host's call, then its forced sale, then its wipe-out, in its own year
in review, without a YOUR MARGIN ACCOUNT of its own. **Not tested:** two
machines over Steam (manual-testing.md BP), **passed on local exports**.

**Also on 2026-12-04, the lobby list row** now reads `Start $X` and
`Loans` / `No loans`. In a StalkleHeads lobby it reads `Margin` / `No margin`,
because that switch turns on margin there (D274,
`MatchSetup.loans_switch_means_margin`), as the host's setup screen already
said. Tested in `test_lobby_row.gd`.

### D340 - HOLDINGS, RANKINGS and DESK span the side panel edge to edge

**2026-12-04 · Accepted** (the owner, after two mockups)

The three buttons above the StalkleHeads side panel were right-aligned at their
natural width. Their right edge met the panel's, but on the left there was an 11 px
gap (640 x 360 pixels) between the panel's edge and HOLDINGS.

Two mockups were rendered from the game:

- **stretched** (chosen): the buttons widen so the row spans the panel from its left
  edge to its right edge;
- **pinned left**: the buttons keep their size and start at the panel's left edge,
  which moves the 11 px gap to the right.

**How.** `MarketTabs._set_side_open` already sizes the board's free column to the
framed panel's minimum width. The button row (`%SideButtons`) is now given the same
minimum width. Each button expands to fill it, with a stretch ratio equal to its own
minimum width, so all three widen by the same proportion and the longer captions
get more of the extra pixels. The panel itself is unchanged.

**Rules out:** widening the panel to fit the buttons (it is 26 characters wide,
D183, and the board's column is sized from it).

Presentation only: no game state, and the golden hash does not move.

**Tested:** `test_stalkleheads_screen.gd` - at 640 x 360, the first button's left
edge and the last button's right edge equal the panel frame's, on EXCHANGE and on
COMPANY with the panel opened. The look: manual-testing.md BR, **passed 2026-12-04**.

### D341 - Scanlines are beams whose width depends on their brightness; no phosphor mask

*2026-12-04. Amends D94 (what the CRT effect draws).*

**The scanlines.** Until now every scanline darkened the picture by the same
amount, over bright text and black background alike. Now each line is a beam,
modeled on crt-geom (libretro's slang-shaders, by cgwg): a generalized
Gaussian whose exponent runs from 2 for a dim channel to 4 for a full one, so a
bright beam is flatter and wider and fills the gap to the next line. Each
point takes light from its own line and the nearer neighbor, each sampled in
full. `beam_profile` in `src/ui/crt_screen.gdshader` is the formula.

**Why.** D94's one real complaint was readability, and the scanline comb cuts
across every letter. A beam that widens when bright leaves bright text almost
whole and keeps the line texture where the picture is dim. Measured at 1440p,
with curvature, bleed, glow and noise switched off so only the scanlines
differ, the comb's depth across bright text went from 23.7% to 13.4% and
across mid tones from 13.8% to 23.9%. Light kept with the full effect: 101.9%,
against 101.5% before. Horizontal stroke detail is unchanged (101.5% at
1440p, 99.3% at 1080p, of the no-CRT picture).

**Normalized, unlike crt-geom's.** The profile is divided by its own integral,
`2 s Gamma(1 + 1/wid)`, so a line carries the same light whatever its shape and a
flat area keeps its brightness. crt-geom's own normalization darkens by about
a quarter, which it makes up elsewhere.

**Same strength number.** `scanline_strength` now says how far towards the
beam model the picture goes. It stays at 0.42, the value the game already ran
at, so the change in look is the beam and not a change in strength. Chosen by
comparing renders at 720p, 1080p and 1440p.

**The material overrides the shader, which nobody had written down.**
`src/ui/crt_screen.tres` lists every shader parameter, because Godot's editor
writes them all when it saves a material, and its values beat the defaults in
the `.gdshader`. The shader said 0.22 for scanline strength and 0.12 for line
noise; the game has run at the material's 0.42 and 0.268 since D96. The
shader's defaults now equal the material's, and its header says to change
both together. manual-testing.md A8i said "the scene sets none of them";
corrected.

**The phosphor mask was built and turned down.** D94 left it out because the
shader ran at 640x360; D96 made it possible. It was built as the Unity
original has it (three raised cosines across monitor pixel columns, a separate
tick box under CRT) and compared on the title screen, the Exchange and the
Company tab's P/E chart:

- At the original's pitch of three monitor pixels per triad, 1440p showed
  color bands, because a game pixel there is four monitor pixels and the two
  patterns beat against each other.
- Tying the pitch to the width of a game pixel, at strength 0.3, fixed that at
  1080p and 1440p: the color difference between neighboring game pixels went
  from 0.0162 to 0.0018, with 98% of the light kept.
- At 720p it cannot be fixed. A triad needs at least three monitor pixels and a
  game pixel there is two, so the mask repeats every two game pixels, and with
  the scanlines that reads as a grid over the picture (0.0298 on the same
  measure).

The owner compared the renders and chose not to add it. **Rules out:** a
phosphor mask, unless something changes the 720p case. Anyone reopening it
should start from the measurements above rather than rebuild it to find out.

**Tooling.** `tools/crt_screens_shot.gd` renders the three screens at the
window's real size, with `--set name=value` to try a shader value without
editing anything. Movie Maker, which `tools/crt_shot.gd` uses, always writes
this project's frames at 1280x720 whatever the window is, so it cannot show
an effect drawn in monitor pixels at 1080p or 1440p.

**Not tested:** the shader itself, as ever (testing.md). Checked by renders
and the pixel measurements above, and by hand (manual-testing.md A8i), **passed 2026-12-05**.

### D342 - The year's news scrolls between a fixed heading and fixed buttons
**2026-12-05 · Asked for by the owner, from play** · extends D101, D125

**The fault.** In a StalkleHeads year with a long news item and margin
sections, the news panel ran off the bottom of the screen, and Close was out of
reach. The screenshot was year 22: the year in review, MARGIN CALLS, YOUR
MARGIN ACCOUNT, then a four-line event.

**The layout now:**

- **Fixed at the top:** "Breaking Market News!", then the year in review's
  heading row ("THE YEAR IN REVIEW" and "Year N"), then a bright rule.
- **Scrolling:** everything between the heading and the buttons, in a
  `ScrollContainer`. That is the rest of the year in review, a bright rule,
  then the year's event and what it did. The bright rule between the review
  and the event is new; it separates YOUR MARGIN ACCOUNT (or whichever section
  is last) from the news.
- **Fixed at the bottom:** Don't show again and Close.

**Only as tall as it needs to be.** A `ScrollContainer` asks for no height of
its own, so `NewsPanel._fit_scroll` sets its height to what it holds, or to
what the screen leaves room for (8 px clear above and below) if that is less.
It runs again after layout, because wrapped text only knows its height once it
has its width, and again when the screen is resized. The scroll bar is at
**auto**, so it shows only when the content overflows, as the owner asked. The
project's rule is that scroll bars reserve their width (D174,
`test_every_list_reserves_its_scroll_bar_width`); this panel is a named
exception, because when the bar shows, the dialog widens by the bar's width, so
the fixed-width rows are never squeezed.

**The heading is moved, not copied.** `YearDigestPanel.title_row()` hands over
its own row, and `NewsPanel.set_header` reparents it. `show_digest` still fills
it each year, so the two cannot disagree. The Market tab's narrow copy keeps
its heading in place.

**Clicking anywhere still closes it** (D101). The scroll passes clicks on to
the panel. The wheel scrolls when there is something to scroll, and is
swallowed otherwise, as before. The base game's panel has no digest, so it has
no heading row and no rules, and it scrolls the same way only if its text is
too long.

**Tested:** `test_stalkleheads_screen.gd`. At 640 x 360, a long year scrolls
and the dialog fits; the heading, Don't show again and Close are outside the
scroll; the review is inside it; both rules show; and the moved heading is still
filled in. A short year shows no scroll bar. **Not tested:** dragging the bar
with a mouse (manual-testing.md BS), **passed 2026-12-05**.

### D343 - HOLDINGS shows STALKS while owing, and its lines read as a sum
**2026-12-05 · Asked for by the owner** · extends D274, margin-trading-study.md §12 A

**The gap.** EQUITY % on the HOLDINGS page is NET over the stalks' value, but
the stalks' value was only in the MARGIN dialog. A player could not see how the
percent was worked out without opening it.

**The change:**

- A **STALKS** line, the shares at today's prices (`TradeRules.holdings_value`),
  shows while something is owed on margin, the same time as EQUITY %.
- The lines are reordered so they read as a sum from the top: **CASH, STALKS,
  MARGIN OWED, NET, EQUITY %, BUYING POWER**, then REPAY. CASH plus STALKS less
  MARGIN OWED is NET, and NET over STALKS is EQUITY %.
- EQUITY %'s tooltip now starts "NET ÷ STALKS".

**Why BUYING POWER is last.** The owner proposed it first. It is not part of
the sum: it is cash plus what can still be borrowed, what a player can do next
rather than where they stand. At the top it split the sum, and with nothing
owed it only repeated CASH. Last, it sits beside REPAY, the other line about
what to do. The owner chose this order.

**With nothing owed** the page is unchanged in content: CASH, NET, BUYING
POWER.

**Tested:** `test_margin_screen.gd`: owing, the six lines in this order, the
sum adding up, and EQUITY % equal to NET over STALKS. **Not tested:** the
tooltip on screen (manual-testing.md BT), **passed 2026-12-05**.

### D344 - The news panel: a rule under the headline, one grid for the year in review, "momentum"
**2026-12-05 · Asked for by the owner, from play** · extends D186, D342

Four changes to the news panel, from one screenshot.

**1. A dark rule between the headline and its text.** StalkleHeads market news
has a headline and text under it; they were one block. The panel now shows the
headline, a dark rule (`MinorRule`), then the text and any squeeze. Dark rather
than bright, because bright rules part sections (D254) and these are two parts
of one item. Only when both are there: a headline alone, text with no
headline (a squeeze-only year, the base game's events) and a quiet year have no
rule. `YearEventText.text_under_headline`; `NewsPanel.show_news` takes the
text as an optional third argument.

**2. One grid for the year in review.** Its sections each had their own column
widths, and the industries' grid added the theme's 4 px between columns, so no
two sections' columns started at the same place. In the wide layout every
section now starts its columns at 0, 28 and 56 characters
(`YearDigestPanel.COLUMN_CHARS`): the market line (its first column holds "The
Market:", the move and the mood), the industries (name, move and gap, with no
grid separation) and the outliers (caption, company, figure). YOUR MARGIN
ACCOUNT and MARGIN CALLS use the same first column.

*Why 28, not 27.* At 27 the market's first column could not fit "The
Market:", a four-character move and "-> bear..." with a space either side of
the move and after the mood: the mood ran into "Market P/E". 28 fits. The news
panel widened from 80 to 84 characters (480 to 504 px) to hold three columns;
it still fits 640 x 360 (`test_stalkleheads_screen.gd`).

The narrow copy on the Market tab is unchanged: it has no three-column grid,
and keeps its widths and the theme's gap between the industries.

**3. "Year N momentum", not "Year N sentiment".** The owner read it as a
forecast and asked for "Year 19 forecast: +2%". It is not a forecast: it is this
year's index move, held to ±20%, carried into next year as a small nudge to
every P/E (glossary "Sentiment"); +2% adds about 0.04 to a P/E of 12.5.
"Forecast" would say the market will rise 2%, which nothing predicts. Offered
"momentum", "Carries into Year N", "forecast" and no change, the owner chose
"momentum". The tooltip is unchanged and still explains it. The code keeps the
name `sentiment`.

**4. An outlier's figure is its tooltip.** The figure is the last column and
takes what is left of the line, so a desk pick naming several strategies was
cut off. The whole figure is now its tooltip, in both layouts; a blank line has
none. *Changed by D345: only when it is cut off.* A tooltip rather than scrolling text on hover: tooltips are how the rest
of the game shows a clipped or explained value, and the board's scrolling names
are for names that are always clipped.

**Tested:** `test_stalkleheads_screen.gd`: the three sections' column edges
equal, measured on screen; every outlier's tooltip equal to its figure; the
rule shown for a headline with text and not for a headline alone or a quiet
year; "Year 4 momentum". `test_market_readouts.gd`: `text_under_headline`.
Rendered with `tools/stalkleheads_shot.tscn` (frames 26 and 61) and looked at.
**Not tested:** the tooltip on screen, and a real year's headline and text
(manual-testing.md BU), **passed 2026-12-05**.

### D345 - The year in review's companies are links; a figure's tooltip only when it is cut off
**2026-12-05 · Asked for by the owner** · extends D222, D299, D344 · amends D344

**1. A company named in an outlier line is a link.** In the four lines
(biggest earnings surprise, biggest disappointment, dividend cut, the desk
piled into) the company's name is underlined, the pointer is a hand over it,
and a click opens its page on the Company tab: the route the Exchange, short
interest (D222) and a whisper's link (D299) already take. In the news panel the
click also closes the news. The Market tab's copy of the year in review links
the same way.

- **How.** `CellRow.set_cell_link` makes a cell a link: clicks emit
  `cell_pressed`, and the cell draws its own one-pixel underline in its font
  color, because a `Label` cannot underline. It stays a `Label` so it keeps
  the grid (D344); the whisper links are a `RichTextLabel` (D299), which a
  table cell is not. `YearDigestPanel` emits `company_requested`; the playing
  screen closes the news and calls `MarketTabs.show_company`; `MarketTab`
  passes its copy's request on with its whispers'.
- **Why a `Label` and not a `RichTextLabel`.** The owner asked. A `Label`
  trims a name too long for its 28-character column with "…" ("My Pillow, Your
  Pillow, We're All Pillows!" is 41); a `RichTextLabel` cannot, and would cut
  mid-letter or wrap to a second line, breaking the panel's fixed height
  (D125). It also keeps every cell of the table the same kind, so alignment
  and the clipped-tooltip check work alike. The cost is drawing the underline,
  about twenty lines. The owner chose to keep the `Label`.
- **Where the underline goes.** Where the font says an underline goes
  (`Font.get_underline_position`, one pixel below the baseline in this font),
  drawn on a whole pixel row, which is where the whisper links' `RichTextLabel`
  draws it. The first version straddled two rows and touched the letters; the
  owner saw it in the pictures.
- **Underlined because the news panel closes on any click** (D101). Without a
  mark a player has no reason to think a name does anything different. The
  owner chose the underline.
- **Not links:** the MARGIN CALLS lines (they name players) and the tickers in
  YOUR MARGIN ACCOUNT. A blank line (no dividend cut this year) has nothing to
  click and no hand.

**2. An outlier's figure has a tooltip only when it is cut off.** D344 gave
every figure its whole text as a tooltip. The owner asked whether that met the
project's tooltip standards. It was wrapped (D309) and drawn like every other,
but a tooltip on "Profit +53%" repeats what is already on screen, which D187
ruled out for a desk trader's name. `CellRow.set_cell_tooltip_when_clipped`
checks, as the pointer arrives, whether the text fits the width it was laid out
at, and gives the tooltip only if it does not. Checked on hover because the
width is only known after layout, and differs between the news panel and the
Market tab.

**Tested:** `test_stalkleheads_screen.gd`: the surprise's company a link and
its figure not; a click closing the news and opening that company, and from the
Market tab's copy; a figure that fits having no tooltip; a cut-off cell giving
its whole text and a short one none. Rendered (frames 26 and 61 of
`tools/stalkleheads_shot.tscn`). **Not tested:** a real mouse click and hover
(manual-testing.md BV), **passed 2026-12-05**.


### D346 - What is left to write is computed from the content, not tracked by hand
**2026-12-05 · Asked for by the owner** · follows D60 · uses D210, D242, D244, D302

**The problem.** The code is mostly finished; the owner's writing is now the
bottleneck. The owner wanted to look up a company or an industry and see which
of its lines are written and which are pending, and to see overall progress.
They asked whether Trello or a kanban board was the tool for it.

**The decision: a page generated from the content files.**
`tools/content_coverage.gd` loads the content through `ContentLibrary`, the
game's own loader, and decides every slot. It writes `content_coverage.html`
(gitignored). How to run and read it: development.md, "Checking what is left to
write".

- **Why not a board, a spreadsheet or GitHub Issues.** Every line already
  records its company, industry, moves and conditions. A board would copy those
  facts by hand and drift from them, which is what D60 found for every rule
  kept by hand. It is also the wrong shape: a grid of 739 slots is not a few
  tasks moving through stages. A spreadsheet drifts the same way. GitHub
  Issues would also publish planned jokes in a public repository before they
  ship.
- **Why not a tab in the News Flow Chart.** Possible later. The counting
  (`ContentCoverage`) has no nodes and no file access, so a tab could reuse it.
  An HTML page was quicker to build and test, and opens without the editor.
- **What it rules out.** Notes kept by hand per slot ("idea drafted"). The page
  shows only what the files say.

**What is required** came from the owner's list, settled in conversation on
2026-12-05, and is written in `tools/content_coverage/requirements.cfg`:

- **Each company, 25** (24 since D355):
  - 10 market news aimed at it: bear:crash, bear:down, any:flat, bull:up and
    bull:surge by mood and move, then any:any with a movement condition on the
    company for each of the five moves;
  - 5 company news for its own moves;
  - 5 industry news with a movement condition on it;
  - 5 whispers, one per outcome.
- **Each industry, 20** (19 since D355): 10 market news on the same pattern, 5 industry news for
  its own moves, 5 whispers.
- **Generic whispers:** 5 squeeze and 5 squeeze-ends.
- **Chat replies:** every reply of every desk role.
- **Optional, shown and not counted:** company news paired with each market
  news line, and company news on its industry's move.
- **Dropped:** company news on the market's move. A movement condition reads
  an industry or a company, not the market, and it was a stretch goal anyway.
- **Not tracked:** the trader chatter lines (`chatter_bought` and the rest),
  which keep their working defaults.
- **Only market news uses mood.** For the market-move slots the mood is set by
  the move: a crash or a fall is a bear year's, a rise a bull year's, a flat
  year either. A line whose mood is any fits all five.

**Chains count nowhere; a pair does.** The owner asked that a line in a chain
(`requires` or `requires_same_year`, at either end) not count, since chains are
stories of their own. A company news line joined only by Requires Same Year to
one market news line for the same company is that line's **pair**, and both
count. The market line must have no `requires` of its own, and nothing else may
link to it. Without this rule, writing the optional paired line would remove its
market line from the count. The owner raised that worry ("it would create a
link").

**A line left on any move fills no move slot.** Each slot is about one move. A
line that fits every move was not written for any one of them, and counting it
five times would overstate progress.

**What is a placeholder** (`ContentCoverage.is_placeholder`):
- empty text;
- text starting `IN THE NEWS:`, `INDUSTRY REPORT:` or `MARKET NEWS:`;
- `{company}, …` or `{industry}, …` followed only by lower-case words;
- text ending `: placeholder` (the chat's placeholders).

For market news the headline is what is checked, since its event text may be
empty.

**Tested:** `test_content_coverage.gd`: each state, the mood rule, own-move
conditions, industry news on a company's move, whispers and generic whispers,
chains, pairs and broken pairs, optional rows, chat counting, the requirements
file, and the real content against the owner's arithmetic. **Not tested:** the
page in a browser. Its script was run against real data under Node.

### D347 - A chained story plays once per run; a line can play once a match
**2026-12-05 · Asked for by the owner** · replaces part of D210 · uses D200, D244

**The problem.** Under D210 a follow-up, once shown, became an ordinary line in
the bag. So it could be drawn again every time it fitted, whether or not its start
played again. The owner saw it happen: `mkt_bear_down_2` once, then
`mkt_bear_crash_2` twice. A probe over 300 twenty-year matches on the shipped
news found a follower drawn more often than its start in 178 of them, and a start
drawn again before its follower in 167. Seed 167 is the owner's exact case: years
3 and 4 tell the story, and year 18 repeats its ending. Chains are stories, and a
story told out of order makes no sense.

**The rule (`ChainRules`, `src/sim/chain_rules.gd`).** Everything is read from
the year each line was **last shown** (`NewsSelector.shown_through`, now a map of
id to year):

1. **A follower plays once per showing of what it requires.** A line with a
   `requires` list may be drawn only while every line it requires was last shown
   in a later year than the line itself was. A line never shown needs each shown
   once, as before.
2. **A line is held while its story is unfinished.** A line that others require
   may not be drawn while any line downstream of it - at any depth, on every
   branch - was last shown before it was. A follower that requires two lines
   holds both until it plays.
3. **No time limit.** A story that never ends in a match keeps its start held to
   the end. The owner's call: "Not ending within a game is perfectly acceptable."
4. **A freed start does not jump the bag.** While a start is held, the lines it
   competes with keep being drawn and its count falls behind, so D200's bag would
   then pick it alone. Instead, a line that others require never counts as fewer
   than the fewest of the other lines in its pool (`ChainRules.fewest_drawn`):
   freed, it joins that group at equal odds. A pool of nothing but such lines is
   the plain bag.
5. **Follow-ups first, every run.** A follower that may be drawn is always
   waiting for its turn, so D210's "never shown" condition is gone: it comes first
   each run, and rule 1 stops it from coming every year.
6. **Plays once.** Every kind of news line has a `plays_once` checkbox. Shown
   once, the line is never drawn again that match. On a chain's start it makes the
   whole story play once. A line that can no longer be shown - spent, or waiting
   on a spent line - does not hold the lines before it, or a repeatable start
   whose follower plays once would be held for nothing.
7. **At most once a year.** A line in a chain, or one that plays once, is drawn
   at most once a year, so a general company news line in a chain is not told for
   two companies the same year. Other lines fill several slots as before.

`requires_same_year` (D244) is a different field and is unchanged.

**Why this mechanism.** The owner asked about keeping a held start in the pool,
rejecting it when drawn and still raising its count. It gives the same result
for the player but needs a record of draws nobody saw: for market news, which the
host draws with the match's own generator, that would be a new field sent to
every client, saved, and restored on a rejoin or a host migration, and each
rejection would take an extra number from the match's generator. Rule 4 gets the
same odds from the history every peer already holds. Comparing years rather than
counting draws also cannot drift when one line fills several slots in a year.

**Fixed on the way.** `NewsSelector.news_for` did not count a year's headlines,
company news and chatter as shown when working out later years, though
`shown_through` did. It does now. No shipped line was affected: only market news
has chains today.

**What it changes.** StalkleHeads only. A seed whose match draws chained market
news now plays differently, since market news moves prices. The base game's
golden history and the StalkleHeads golden match (whose scratch news has no
`requires`) are unchanged. The resolver reads the history only when some market
news line requires another, is required, or plays once (`MarketNewsRules.needs_history`).

**Rules out:** a time limit on held starts; restarting a start before every
branch has played; a stored or sent "drawn" count.

### D348 - The News Flow tab can update the content coverage page

**2026-12-05 · Accepted**

The News Flow tab's toolbar has an **Update report** button. It writes
`content_coverage.html` again (D346), shows the totals in the status line, and
opens the page in the web browser the first time it is clicked.

- **It runs the tool in a Godot process of its own** (`NewsCoverageReport`),
  the same `tools/content_coverage.gd` a person runs from PowerShell, started
  the way the Problems check is (D224). Inside the editor every news item is a
  placeholder whose methods cannot run, and the coverage code calls them. So
  the report reads the books **as saved**: with unsaved changes the status line
  says they are not in it. The other way, counting the tab's in-memory items,
  would need the coverage code to read placeholders through `get` only, and it
  would differ from the page the command writes.
- **The page opens on the first click only.** A browser cannot be told to
  reload a page it already has open, so each click opening it again would leave
  one tab per click. After the first, the status line says to refresh it.
- **A page that refreshes itself was considered and not built.** The page is a
  plain file, and a page opened from a file cannot read other files on disk,
  so refreshing it would show the same data. It would need a small local
  server kept running.
- The tool takes an optional output path after `--`, so the test that runs it
  for real writes under `user://`, not into the project.

**Rules out:** an in-editor coverage count that differs from the command's;
auto-saving the books before the report.

### D349 - Three fixes from the code audit of 2026-12-05

**2026-12-05 · Accepted**

A code audit found 15 problems. These three were fixed first: one blocked
lobbies, one hit every multiplayer base match, and one let a single packet
freeze the host. The rest are listed, ranked, outside the repository and are
not decided here.

- **A new player's id is the lowest free seat number, not the number of
  players.** A player who leaves the lobby is removed without renumbering the
  rest (so nobody's id changes under them), which leaves gaps. Counting the
  players then gave the next arrival an id already in use: after Bea (p1) left
  Host, Bea and Cara, Dan became p2 beside Cara. His Ready set hers, so Start
  waited on him forever, and kicking him deleted her seat. Filling the lowest
  gap keeps ids in p0-p9 for ten seats. Ids still follow arrival order except
  where a gap is refilled. The rematch lobby seats players the same way, so it
  is fixed too. `HostSession._first_free_seat_number`.
- **HOLDINGS rows are kept between refreshes, keyed by stalk id**, as the BUY
  board's rows and the StalkleHeads side panel's already were. D54 made a
  half-typed quantity survive somebody else's trade, but only BUY was tested,
  and HOLDINGS was still freed and rebuilt on every refresh, so the SELL box
  emptied and lost focus whenever anybody traded or readied up. Your own trade
  still clears it, now explicitly in `_on_player_changed`. A kept quantity is
  checked again on each refresh while trading is open, as BUY's is.
- **A player's name is cleaned by joining its pieces once.** The name comes
  from a client with no length limit, and adding to a String a character at a
  time copies it each time, so 160,000 characters took about 4 seconds of a
  frozen host. The result is unchanged for every name; only the cost is.
  Cutting the name to some length first was the other way, and was not taken
  because it could change the result for a name that starts with control
  characters.

**Rules out:** renumbering lobby players when somebody leaves (an id would
change under a connected player); rebuilding HOLDINGS on refresh.

### D350 - The Market tab and the chatter are drawn once per year

**2026-12-05 · Accepted**

In StalkleHeads the Market tab and the side panel's trader chatter are now
redrawn only when what they show can have changed, not on every refresh.

- **Why.** The screen refreshes on every broadcast: anybody's trade, anybody's
  Ready. Each refresh freed and rebuilt every Label and divider of the chatter
  and every whisper row of every past round in the whisper history - shown or
  not. None of it can change within a year: prices move only when a year
  resolves, and the news, whispers, chatter and review are the year's. The
  cost grew every year. Measured headless at year 19 (code audit of
  2026-12-05): a refresh with the MARKET tab open took 50.8 ms and made 482
  nodes, about three dropped frames per trade; now 5.1 ms and 11. On other
  tabs, 12.2 ms became 5.1 ms.
- **How.** `MarketTab.shown_key` names everything that decides what is shown:
  the state object (so a rejoin or a host migration, which bring a new copy,
  always redraws), the year and the history's length (a year resolving), the
  `continued` flag (playing on past the end changes the mood chart without a
  new year, D308), and the player (their own whispers, D245). A refresh with
  the key last drawn does nothing. The chatter uses the same key without the
  player. The same idea as the event strip's `_shown_event_year` (D121).
- **Building the whisper history only when it is opened was considered and
  not done.** With the key it is built once a year, in the same frame as the
  year's other redraws, so laziness would save little and add a state to get
  wrong.
- **Left as they are:** the rankings (live on purpose, D336) and the Company
  and Industries tabs, which rebuild about 5 ms of rows each, and only while
  shown.

**What it rules out:** changing anything the Market tab or the chatter shows
without a new year or a new state. A test that does so must change it before
the tab is first drawn (`test_a_sources_full_name_shows_on_the_market_tab`).

### D351 - A client says which build it is before anything else

**2026-12-05 · Accepted**

A client's first packet to the host is a hello carrying a fingerprint of this
build's RPCs. The host refuses a peer whose hello does not match, or that sends
none, with "The host is running a different version of the game. Everybody
needs the same build." The Steam lobby data carries the same fingerprint, and
the browser marks a lobby from another build "Different version" and offers no
JOIN button.

- **Why.** Godot does not send an RPC's name. It sends a number, the method's
  place in the script's sorted list of RPCs. Two builds with different RPCs
  number them differently, and Godot only logs a checksum error and delivers
  the call to whatever method has that number. The code audit of 2026-12-05
  joined with a client that had one extra RPC: its introduction arrived as
  `_rpc_invite_to_room`, and after 12 seconds the player was told the host
  could not be reached. Where the argument types happen to fit, a different
  action from the one sent would run. Test builds are local exports, so two
  machines on different builds is the ordinary case at a playtest.
- **The hello is raw bytes** (`SceneMultiplayer.send_bytes`), not an RPC,
  because an RPC is the thing that gets misrouted. The refusal is raw too, and
  the client supplies its own words for it, so even a build with different RPCs
  reads it right.
- **The fingerprint is worked out, not written by hand**: an MD5 of every RPC's
  name, mode, transfer mode, channel and argument types, from
  `get_rpc_config()` and `get_script_method_list()`. A version number raised
  by hand is a rule somebody forgets (D60), and forgetting it here is silent.
- **It covers the RPCs only.** Two builds with the same RPCs but different
  rules still meet. The content check and the host's authority cover what they
  always covered. A rules change that should also refuse old builds needs more
  than this.
- **A build from before this check cannot be helped when it is the host.** It
  has no listener for the hello, so a newer client joining it fails the old
  way. Every host from this build on refuses both older and newer clients
  correctly.
- **A peer with no hello is refused**, not let through: it is a build from
  before the check, and its RPCs are not this build's.

**Rules out:** a hand-raised protocol number; letting a client whose hello is
missing play on trust.

### D352 - Settings and the rejoin record are read as the type they should be

**2026-12-05 · Accepted**

`UserSettings.load_from` and `LastMatch.load_from` read every value through
`ConfigValues`, which returns the value if it is the right type, takes the
obvious hand-typed forms (`"50"` for 50, `"false"` for false), and otherwise
returns that one setting's default.

- **Why.** Both files are meant to be correctable by hand. They were read with
  `int(...)` and `bool(...)`, and Godot has neither `bool` from a String nor
  `int` from an Array or Dictionary: `fullscreen = "false"` stopped `load_from`
  with a script error, it returned nothing, and the callers used the nothing.
  The game failed at every start until the file was deleted. Found by the code
  audit of 2026-12-05.
- **One bad value costs one setting**, not the file: the rest of what the
  player chose is kept. A file that does not parse at all still reads as a
  first run, as before.

**Rules out:** a bare `int()` or `bool()` on anything read from a file a person
can edit.

### D353 - A file the content could not load stays an error

**2026-12-05 · Accepted**

`ContentLibrary` keeps what its loaders could not load (a file that would not
load, or was not the kind of resource its folder holds) in lists of their own,
and `validate()` starts `errors` from them every time it runs.

- **Why.** `load_from` added these problems to `errors` and then called
  `validate()`, which begins by emptying `errors`. A broken or wrong-type stalk
  file therefore removed that stalk from the game in silence, and the library,
  the content tests and the game's own check all said the content was valid.
  `load_fundamentals` kept its own list and added it back after `validate()`,
  but a later `validate()` would still have wiped it. Found by the code audit of
  2026-12-05.
- **One list per loader, replaced when that loader runs again**, so running a
  loader twice does not report a problem twice.

**Rules out:** a problem found while loading that a later `validate()` can
erase.

### D354 - A chat draws only the lines that are new

**2026-12-05 · Accepted**

`ChatPanel` keeps the Label it drew for each line. A new message adds one
Label; when a full conversation (`MessageBook.MAX_LINES`, 200) drops its oldest
line, that Label is removed. Anything else - a line gone from the middle,
different names, another local player - redraws every line, which is always
right.

- **Why.** Every line was freed and drawn again for each new message. With a
  full conversation that cost about 57 ms to rebuild and 39 ms to lay out, about
  100 ms per message, for as long as the MESSAGES tab was open in a busy chat.
  Measured headless after the change: 0.2 ms and 29 ms. Found by the code audit
  of 2026-12-05.
- **What is left is layout.** Adding a Label to the container lays out all 200
  word-wrapped Labels again, about 29 ms. Removing that would mean a different
  kind of control for the conversation (one text block, or a virtual list),
  which was not worth it for a chat that rarely reaches 200 lines.
- **Lines are compared by identity.** `MessageBook` appends new `Line` objects
  and drops old ones from the front, and never changes one in place, so the
  same object means the same words.

**Rules out:** rebuilding every line of a chat when one arrives.

### D355 - Market news on a subject's own flat move is not needed

**2026-12-05 · Accepted**

The owner's list asked for market news on each company's and industry's own
move, one per move (D346). The owner has since dropped the **flat** one: a
company or industry holding flat is not worth a market headline of its own.

On the content coverage page that cell is now **not needed**, shown as a dash
and counted nowhere, for every company and industry, and so is the optional
paired company news cell beside it. The required total falls by one per
company and one per industry (24 on today's content: 739 to 715). A flat line
written anyway still shows its id on the dash; it is not refused.

**Why a state, not a smaller row.** Every row on the page has the same five
move columns, so a row with four cells would put the wrong label over each
one. A cell that says "not needed" keeps the columns lined up.

**Rules out:** counting a flat own-move line toward the totals.

### D356 - News is written from a phone through GitHub, with the game's own code

**2026-12-06 · Accepted**

The owner writes StalkleHeads news away from the PC. A static page on GitHub
Pages (`tools/news_inbox/web/index.html`) shows the content coverage grid and a
form for one cell. It decides nothing: what each cell needs and fixes comes
from `coverage.json`, which `tools/news_inbox/export_page_data.gd` writes with
`ContentCoverage` and `SlotTemplates`. Saving starts the **News inbox**
workflow, which builds the line in headless Godot (`apply_request.gd`), checks
it in a second Godot process (`verify_request.gd`) and commits it to `main`.
How to set it up and use it: development.md, "Writing news from a phone".

- **The game's code writes the line, not the page.** The id comes from
  `NewsIdMaker`, the fields from `SlotTemplates`, the checks from the content
  validator and `ContentCoverage`. A second copy of those rules in JavaScript
  would drift from the first (D60).
- **A line is committed only when all four checks hold:** no content error
  the validator did not already report; the line reloads with exactly the
  fields meant; every other news line is unchanged and no other appeared; for
  a new line, the coverage cell it was written for now reads DONE (for a
  replaced placeholder, the line no longer reads as one). Exactly one news book
  may change, or the workflow refuses.
- **The book is written as text.** `ResourceSaver.save` from a headless script
  rewrites a whole book: blocks reordered, external ids renamed, `uid` lines
  dropped (news-flow-chart.md §1.1). `NewsBookTextWriter` instead adds one
  line's blocks in the place and form the editor itself writes them, so the
  commit is the line and nothing else, and a later save in the editor leaves
  the file byte-identical (checked for every kind, and for an edited
  placeholder in `market.tres`).
- **New lines go to their own book, `news_inbox.tres`.** A phone commit then
  never touches a book the owner may be editing on the PC, so pulling cannot
  conflict. **File away inbox** in the News Flow tab moves the lines to their
  books (`NewsBookEditor.file_away_inbox`). A replaced placeholder is the
  exception: it is changed where it is.
- **Page ids carry a `p`** (`mkt_bear_crash_p1`, `NewsIdMaker.next_id` with a
  marker). The PC's editor numbers new lines from what is saved, and cannot
  know what the phone has committed since, so without the marker both could
  make `mkt_bear_crash_3`. The marked numbers count separately.
- **Who may save is GitHub's rule.** Starting a workflow needs write access to
  the repository; anybody else's token is refused by GitHub, and the page only
  says so sooner. The owner's token is fine-grained, for this repository
  only, with Actions read/write and Contents read-only: it can start the
  repository's workflows and read, never push. The request reaches the shell
  only through environment variables and is parsed as JSON by Godot
  (`NewsRequest`), which accepts only the owner's fields for that kind of line.
  Every save is a commit, so a bad one is a `git revert`.
- **Pull with Godot closed.** The editor reloads a changed book when it gets
  focus, replaces its items and drops unsaved edits. `pull.ps1` refuses while
  Godot runs.

**Rules out:** a page that writes `.tres` text itself; saving from a headless
script with `ResourceSaver`; a server of our own to receive saves; phone lines
written straight into the books the PC edits.

### D357 - The phone saves lines in batches

**2026-12-06 · Accepted**

At first every Save started one workflow run. GitHub keeps one running and one
waiting run per concurrency group and **cancels an older waiting run** when a
newer one arrives, so three quick saves would lose the second. Each run also
pays a minute or so to start and import the project.

So **Save** keeps a line on the phone, on a ready list in the browser's
storage, and **Send all** starts one run for the whole batch
(`tools/news_inbox/check_batch.sh`). Each line is still written and checked on
its own, on top of the lines before it that passed (git's index holds those);
a line that fails is undone, reported and put back on the phone's ready list,
and the rest go on. The lines that pass are one commit. If `main` moved while
the batch ran, nothing is committed and every line goes back to the ready list
with "main changed… Send again", so what is committed is always what was
checked. (This first retried up to three times; D358 split checking from
committing, and a retry would have to run the check job again.)

- **One batch at a time.** The page will not send while a batch is being
  written, so a waiting run is never canceled. A run that ends with no result
  (canceled, or the machine failed) puts its lines back on the ready list.
- **Up to 60 lines a batch**, and the batch must fit GitHub's 65,535-character
  limit on a workflow input; the page sends what fits and keeps the rest ready.
- **Drafts never leave the phone until sent.** A half-written form, the ready
  list and the record of batches sent live in that browser's `localStorage`,
  so closing the page loses nothing. Clearing the browser's site data does.

**Rules out:** one workflow run per saved line; queueing a second batch
behind one still running.

### D358 - The news workflow, reviewed for security

**2026-12-06 · Accepted**

The phone page and its workflow were reviewed as an attacker would see them:
someone holding the page's token, someone sending the workflow a crafted
batch, and someone able to change the page or what it loads. One finding was
serious; the rest were hardening. Everything below is fixed except where it
says accepted.

**The serious one: a `.tres` file could be made to carry a script.** A
request's `subject` was written into the inbox book inside a quoted string.
A subject holding `"]` and a newline closed the string and wrote a section of
the request's choosing, including `[sub_resource type="GDScript"]`. That
section would run on GitHub's machine when the check loaded the book, and on
the PC when the project opened. The probe confirmed the section was written;
it did not get as far as running code in one try, but nothing in the way was
designed to stop it, so it is treated as code execution. Fixed in layers, so
no one check has to be perfect:

1. `NewsRequest` refuses a row, subject or edit id that is not
   `[a-z0-9_-]`, at most 64 characters.
2. `apply_request.gd` refuses a subject that is not a real company or
   industry id (and any subject on a row that takes none).
3. `NewsBookTextWriter` refuses an unsafe id, and `unsafe_reason` refuses to
   write a book holding any section outside an allow-list: the book's own
   header, a script from `res://src/data/`, a `Resource` block and
   `[resource]`.
4. `check_batch.sh` checks the same allow-list on each line's diff **before**
   Godot loads the book again, and that each line changed exactly one book
   and made no new file.
5. **The job that runs Godot cannot push.** The workflow is three jobs:
   `check` (read-only, no token in its checkout) writes a patch; `commit`
   (may push, runs no Godot) checks the patch again as plain text: news books
   only, no section outside the allow-list, made on the `main` it is going
   onto. `publish` runs Godot only on `main` as committed. So even a section
   that got past 1 to 4 could run only where it can change nothing.
6. `pull.ps1` checks the workflow's commits the same way before merging, and
   stops with **Do not open the project until this is understood**.

**The hardening:**

- **The token is kept for the tab only** (`sessionStorage`), unless
  **Remember on this device** is ticked. Every GitHub Pages site of one
  account is one origin (`<name>.github.io`), so any other Pages site on the
  account could read a token kept in `localStorage`. The page says so beside
  the box.
- **A Content Security Policy** in the page: scripts and styles only from the
  page's own files (`app.js`, `app.css`, split out for this), network only to
  `api.github.com`, no frames, forms or base URL. An injected inline script is
  refused. The page also refuses to run inside a frame, links only to
  `https://github.com/`, and `?repo=` (for testing against another
  repository) works only from `localhost` or a local file.
- **Godot's download is checked** against its SHA-512, the value in Godot's
  own `SHA512-SUMS.txt` for 4.7.2, and the program against its own hash after
  unzipping. The cache is checked the same way before use, and anything else
  in the cached folder is deleted. Updating Godot means updating both hashes
  in `news-inbox.yml`.
- **Every action is pinned by commit**, not by tag, in both workflows, with
  the version in a comment. A tag can be moved to other code; a commit cannot.
- **The workflow runs only from `main`**, and starts with no permissions;
  each job asks for only what it needs.
- A request key is checked against `^[a-z0-9:_-]{1,160}$` and printed with
  non-printing characters stripped, behind a fixed prefix, so it cannot write
  a workflow command (`::error::`) into the log.
- An amount too large for an `int` is refused rather than wrapped round.
- Failed `git commit` and `git push` are caught and reported, not assumed.
- `NewsIdMaker.next_id` no longer builds a regular expression from a prefix.

**Already safe, no change:** news text shown in the game cannot carry
BBCode. `whisper_row.gd` and `scrolling_label.gd` already escape `[`.

**Accepted:** someone with the token can cancel a waiting run, or start runs
that fail their checks. They cannot change code or anything but news lines
that pass every check. Deleting the token (development.md) ends it.

**Rules out:** running Godot in a job that can push; writing any request
field into a book without checking it against a fixed pattern; keeping the
token in `localStorage` by default; actions or downloads trusted by name
alone.

### D359 - The phone page shows every written line, read-only

**2026-12-06 · Accepted**

The page showed only how many lines filled a cell (✓ 1), not what they said,
and a cell it could not write a line for could not be tapped at all, so it
looked broken. Now `coverage.json` carries every news line's owner fields and
book (`lines`, written by `export_page_data.gd`), and tapping any needed cell
opens its sheet with the words of the lines already there. A cell the page
cannot write for (the paired rows, see `SlotTemplates`) opens too, and says
why instead of offering **Write**.

Showing is read-only. Editing stays limited to placeholders and inbox lines
(D356), so a phone commit still never touches a book being edited on the PC.
The words go into the page as text, never markup (`el()` sets
`textContent`), so a line holding `<` or `[` is shown as written.

**Rules out:** editing a filed line from the phone. *(Superseded by D360 the same day.)*

### D360 - The phone page edits any written line

**2026-12-06 · Accepted**

The owner wants to change any news line from the phone, not only
placeholders and inbox lines, and accepts an occasional merge by hand. So
**Edit** sits beside every line a tapped cell shows, and `apply_request.gd`
no longer refuses a line outside the inbox. An edit still changes only the
owner's fields, through `NewsBookTextWriter.set_fields`, which rewrites only
those fields' lines in the book; every D356 and D358 check holds unchanged.

What this costs: an edit touches a book the PC may also be editing. Git
merges different lines of one book by itself, so a clash needs the **same
or neighboring lines** changed on both sides between two pulls. Made rarer
or easier by design:

- **No silent overwrite.** An edit carries `seen`, the values the page
  showed. If the line has changed since (a PC edit pushed after the page
  loaded), `NewsRequest.stale_reason` refuses it. Without this, git would
  happily apply the phone's words over the PC's newer ones, since the commit
  is made on top of the newer `main`: no clash, just a lost edit. This is
  the case git cannot catch, so it is the one the design must.
- **The phone's commits name their lines.** The message lists
  `<id> (<book>)` per line. `pull.ps1` prints them after a pull, and on a
  clash prints, under each clashing book, the lines the phone changed in it.
- **The habit**, written into development.md: pull before editing on the PC,
  commit after.
- The editor saves books byte-for-byte as the writer writes them (D356), so a
  save on the PC does not reshuffle a book into a clash.

The one case left is a PC change not yet pushed to the same line the phone
edits. The page cannot see work on the PC, so it cannot warn; `pull.ps1`
stops and development.md, "When pull.ps1 stops on a clash", says what to do.

`coverage.json`'s `items` now holds every line (D359's separate `lines` list
is folded into it).

**Rules out:** writing an edit over a line that changed since the page loaded
it; locking books against the PC.

### D361 - The phone page writes paired company news

**2026-12-06 · Accepted**

The paired rows were left to the News Flow Chart because a pair is a link,
and links are chain design (D356). But a pair is the simplest link there is:
a company news line naming one market news line in `requires_same_year`, and
`ContentCoverage` already decides which market lines can take one. So the
page writes them too.

- **The page offers, the game's code decides.** For each paired cell,
  `export_page_data.gd` lists `pairs`: the market lines in the market cell
  above it (`market move`, or `its own move` for the own-move pair row) that
  `SlotTemplates.pair_candidates` accepts, which is the pairing rule of
  `ContentCoverage`: aimed at the company itself, no `requires` of its own,
  and nothing linked to it yet. A second line linked to the same market line
  would break the pair, so a taken one is not offered.
- **The request names the pair** (`slot.pair`), checked against the same
  pattern as every other name (D358). `apply_request.gd` works out the
  candidates again from the content as it is on `main`, and refuses a pair
  not among them, so neither a stale page nor a crafted request can make a
  pair the coverage page would not count. The check then requires the cell to
  read DONE, as for every new line.
- **One pair per market line per batch.** The page offers a market line no
  more once a ready or sending line pairs with it; the workflow refuses the
  second if one gets through.
- The written line is `company_id`, `requires_same_year` and the words,
  laid out as the editor writes a pair.

Still left to the News Flow Chart: chains (`requires`), and links between
any other kinds.

**Rules out:** the page deciding which market lines can be paired; more
than one paired line for one market line.

### D362 - A launcher, a project-only Godot check, and the coverage report on the web

**2026-12-06 · Accepted**

Phone news reaches the PC only through `pull.ps1` (D356), which is one more
thing to remember before opening the editor. Making it automatic was weighed
against moving the editor to a local web app; the GitHub page stays, and the
pull is folded into opening the project.

- **The launcher** (`tools/open_project.ps1`, double-clicked through
  `tools/open_project.cmd`) runs `pull.ps1`, then opens the editor with
  `--editor --path <this folder>`. If the pull stops, its message stays on
  screen and it asks whether to open anyway, because a pull that cannot reach
  GitHub should not lock the owner out of the project. It is optional:
  nothing depends on it.
- **Where Godot is** belongs to one computer (CLAUDE.md), so the launcher asks
  once, with a file dialog, and keeps the answer in the gitignored
  `tools/godot_path.local.txt`. It warns when that Godot is not 4.7.2.
- **`pull.ps1` refuses only for a Godot with this project open**, not for any
  Godot: one open on another project made it useless while working on
  anything else. Windows keeps every process's command line, and an editor
  names its project there (`--path <folder>`, or a `project.godot`), so
  `godot_processes.ps1` can tell. A command line naming no folder, or a
  relative one, depends on the folder Godot started in, which Windows does
  not report; it counts as unknown, and unknown refuses, because a wrong
  "no" costs unsaved news and a wrong "yes" costs closing a window. A folder
  inside this one (a worktree) is not this one.
- **The coverage report is published** beside the phone page. The News inbox
  workflow's `publish` job runs `tools/content_coverage.gd` on `main` as
  committed and puts `content_coverage.html` on the `news-data` branch; the
  News page workflow runs again when the News inbox workflow finishes
  (`workflow_run`, since a push made by a workflow starts no other workflow),
  and copies it in. A report that does not start as an HTML page is not
  published, and the old one stays.
- **The report shares the page's origin, and so its token.** Its data is
  written into an inline script, so `CoveragePage.render` writes `<`, `>`
  and `&` as `<` escapes: no name in the content can end the script.
  The page opens it with `noopener`, in a tab that does not share its
  session storage.

**Rules out:** a pull hidden inside Godot itself (the editor would have the
files open while they change); the launcher opening any project but this
one; publishing the report from the PC.

### D363 - The local coverage report rewrites itself when the editor opens

**2026-12-06 · Accepted**

D362 made the published report follow every phone save, but the copy in the
project folder (`content_coverage.html`) changed only on **Update report**.
After pulling news from the phone it showed the old numbers, which read as the
pull not having worked.

- **When the editor opens**, the News Flow plugin compares the page's file
  time with every file under `src/data/` and the tool's own files
  (`NewsCoverageReport.is_stale`). If any is newer, it starts the same tool
  as **Update report**, without waiting for it, and says so in a notice at
  the bottom right of the editor (the editor's toaster; `print` is kept out
  of the addon by the conventions test). A pull sets the time of every file it changes, so a pull is always
  caught, and so is any other change made with the editor closed.
- **Not in `pull.ps1`.** It does not know where Godot is (D362 keeps that to
  the optional launcher), and the editor does.
- **After the editor's first scan**, so the tool's Godot never imports files
  at the same time as the editor's.
- **Not after every Save.** Saves already show the validator's problems, and
  **Update report** is one click; a process started on every Save was not
  asked for.

**Rules out:** rewriting the report from `pull.ps1`; a report that is newer
than the content being written again on every editor start.

### D364 - A whisper never says holds

**2026-12-06 · Accepted** (the owner: "Whispers never say Holds") · **amends** D249, D253

A whisper told one of five outcomes, holds among them. The owner wanted
whispers to tell only falls sharply, falls, rises or rises sharply.

- **What a whisper says:** never holds. `WhisperRules.distort` leaves holds out
  of the bands one or more away, and when the truth is holds - where no
  true band can be told - the source's true roll is told one band off:
  falls or rises, evenly. Two or more off from holds is still falls sharply
  or rises sharply. One band off from falls is now only falls sharply (it
  was falls sharply or holds), and from rises only rises sharply.
- **What happens is unchanged.** `band_for` still has five bands; a company
  or industry can still end the year flat, and the history still says "held
  steady". A whisper about a flat year is wrong, and its source's reputation
  counts it as a miss (`SourceReputation.credit_for`, unchanged).
- **Selection is unchanged:** the same subjects, sources and lines, no
  whisper skipped and none redrawn. A flat truth now takes one more draw
  from the round's own generator, so later whispers of that round can
  differ; nothing outside whispers draws from it.
- **The two holds lines stay** (`whisp_company_as_expected_1`,
  `whisp_industry_as_expected_1`, the owner's words) but are never shown.
- **Coverage:** the Holds cell of "Whisper · next year's outcome" is not
  needed, for companies and industries (`ContentCoverage.
  WHISPER_NOT_NEEDED`, as D355 did for own-move flat), on the coverage
  report and the phone news page; the page offers no new line for it. A
  company needs 23 slots (was 24), an industry 18 (was 19).

**Measured** (4,000 ten-year seeds, the default ten strategies plus WHISPER):
WHISPER 29.6% to 24.9%, `TREND` 18.7% to 20.2%, `LOWPE` 17.9% to 18.9%; P4
holds. Whispers move no price.

**Rules out:** skipping a whisper that would say holds; redrawing its
subject; removing holds as a true outcome.

### D365 - The News Flow subject filter reads movement conditions

**2026-12-06 · Accepted** (the owner: "fix filter now") · **amends** D241

The Filter strip's Subject matched only an item's own subject field. A Tech
industry headline that needs BoobTube Flat (`ind_tech_any_p5`) was not
listed under BoobTube, though BoobTube's move decides whether it is drawn.

- **Now an item of any kind also matches a subject when one of its
  movement conditions (D302) names it:** a COMPANY condition with that
  company's id, or an INDUSTRY condition with that industry's id
  (`NewsFilter._condition_names_subject`).
- **ITS_SUBJECT and ITS_INDUSTRY conditions add nothing.** They read the
  item's own subject, which the subject field already matches.
- **Not changed:** an industry headline with no condition is still not
  listed under a company of its industry, with or without Include (any).
  Whether it should be is open (docs/plans/web-news-editor.md, Q1).
- Tool only: nothing the game reads changes.

**Rules out:** a subject filter that ignores what an item waits on.

### D366 - The phone news page is the coverage report

**2026-12-06 · Accepted** (the owner: "There's 0 reason for them to be
separate") · **amends** D362

The coverage report and the phone news page showed the same grid twice: the
report's **Look up** is the page's Coverage tab. Now the page's Coverage tab
is the report too, and the report is no longer published as a page of its
own.

- **One tab, not a new one.** Above the grid: the overall percentage, and
  (tap to open) written, required and pending for each kind. Below it:
  **Every company** (tap to open), whose rows open that company or industry
  in the grid, where Write and Edit are. Under **Other**: the desk-trader
  chat replies per role. Both open sections start closed, so on a phone the
  grid stays near the top.
- **The sums are worked out in Godot** (`CoveragePage.kinds`), published in
  `coverage.json` as `kinds`, beside `chat` and `chained`. The local report
  (`page_template.html`) reads the same `kinds`, so the two cannot disagree.
- **No longer published:** the News inbox workflow writes no
  `content_coverage.html`, `publish_data.sh` removes the old copy from
  `news-data`, and the News page workflow no longer runs after every News
  inbox run (`workflow_run`), since the site is the page's own files only.
- **Kept:** `content_coverage.html` on the PC, written by **Update report**
  and when the editor opens (D348, D363). It shows the folder as it is,
  unpushed work included, which the web page cannot.
- The page still decides nothing (D356) and still puts every text in as
  text, never markup.

**Rules out:** a separate report page on the web; the page summing kinds
itself.

### D367 - Every company sorts by any column

**2026-12-06 · Accepted** (the owner asked to sort by who has the most or
fewest of a kind written)

On the Coverage tab's **Every company** table, tapping a column's name sorts
every company by it: most written first, then on a second tap fewest first,
then on a third back under their industries. **Company** sorts A to Z, then
Z to A. Ties go alphabetically.

- **Sorted, the list is flat.** Ranking within each industry would not
  answer "who has the fewest"; the industry name goes beside each company
  instead, and the industry rows (the industry's own slots) are left out
  until the sort is turned off.
- **By lines written, not by percentage.** Every company has the same slots
  in a column, so the two orders are the same, and the count is what the
  cell shows.
- The page only orders what the data says (D356): nothing is counted
  differently.

**Rules out:** sorting the industry rows; a sort that survives reloading
the page.

### D368 - Trader chat lines may have conditions; the most specific line wins

**2026-12-06 · Accepted and built** (the owner chose the recommendation of a
study of how other games make NPC text) · builds on D240, D256

A trader chat line (`NpcChatLine`) gains an optional **Conditions** list of
`fact=value` entries over five facts: `stage`, `mood`, `asker_leads`,
`asked_before`, `company_move`. A line is said only when its conditions all
hold, and among the lines that could be said, those with the most conditions
win. A trader's own lines still come before its strategy's. Rule and facts:
npc-chat-feasibility.md §5.6.

**Why.** The study (how Dwarf Fortress, RimWorld, Crusader Kings, Left 4 Dead,
the Elder Scrolls, Wildermyth, Façade, Versu and language-model NPCs make NPC
text) found that shipped games all pick hand-written lines by state and fill
slots, as this chat does. The one step past it that keeps every sentence
whole and the owner's is Valve's "most specific rule wins". It adds depth
with **no required writing**: the owner adds a special case only where wanted.

- **Only lines without conditions cover a slot.** One with conditions is said
  only some of the time, so it can never be all a slot has. The validator and
  the coverage report both count this way.
- **A trader's own line beats a more specific general one.** Reversing that
  would let a general line override a trader the owner had given its own
  voice.
- **A bag per set of lines that could be said**, so a special-case line never
  empties the bag of the ordinary ones.
- **`asked_before` is kept by the responder only.** Messages are outside the
  game (D192); a memory that a rejoin loses costs nothing a line can rely on.
- **Facts read only what every machine has** (D205): the standings as the
  resolver left them, the latest year's moves, the year number.

**Multiplayer and determinism.** Unchanged from D240: chosen on the asking
machine with the chat's own random number generator; no RPC; the match, its
hash and replays untouched.

**Rules out:** conditions written as expressions (and/or, comparisons), which
would need a parser and make the fact table harder to read; facts about
anything the host knows early; required lines per condition. D240's rule-out
of fragment grammars and language models stands.

### D369 - A new market line from the phone starts with its move's amount

**2026-12-07 · Accepted** (the owner's values)

On the phone news page, the form for a new market news line used to start
its effect amount at 0. It now starts at an amount set by the move the cell
is for:

| Move | Starting amount |
|---|---|
| Crash | -10 |
| Down | -5 |
| Flat | 5 |
| Up | 10 |
| Surge | 15 |

- **Only a starting value.** The field can still be changed before saving,
  and a changed value is kept in the draft like any other.
- **Both market rows:** market news on the market's move and on the
  subject's own move (whose Flat cell is not needed, D355).
- **Godot decides it, not the page** (D356): `SlotTemplates.DEFAULT_AMOUNTS`
  sets it on the line made for the cell, and `describe` sends it to the page
  as the slot's `defaults`. A line sent without an amount gets it too.
- **Not a fixed field.** The pills that show what the cell fixes leave the
  amount out, so they never disagree with an amount the owner changed.
- New lines only. A line already written, and an edit of one, keep the
  amount they have.

**Rules out:** a default typed into the page's script; changing the
amounts of lines already written.

### D370 - A saved draft at 0 does not hide a market line's starting amount

**2026-12-08 · Accepted** (a bug in D369 the owner found on the phone)

D369 set the starting amount, but the form then laid any saved draft over
it. A draft or saved line made before D369 holds an amount of 0, so a form
the owner had already started still opened at 0.

- **0 now counts as "never set"** for a new market line: when the draft or
  saved line says 0 and the cell has a starting amount, the form shows the
  starting amount instead. Any other amount the owner typed is kept.
- **Why 0 can be read that way:** a market line at 0 moves no price, so it
  is never what the owner meant to write.
- **Only when the form opens.** A line saved before D369 and sent without
  being opened again still goes with 0. Open it once before Send all.
- In `tools/news_inbox/web/app.js` (`openForm`). The page still decides
  nothing itself: the amount comes from the slot's `defaults` (D356, D369).

**Rules out:** keeping a deliberate 0 on a new market line (it does
nothing); changing saved lines that are never opened.

### D371 - One table kit for StalkleHeads, a side panel of one width, and mirrored bars

**2026-12-08 · Accepted** (the owner, after an audit of every StalkleHeads
panel; base game screens are not changed)

**What was wrong.** Each table on the StalkleHeads screen was built by hand:
some had a heading line and some had none, a sorted column was marked with a
typed `^` or `v`, and a selected line had different padding from a plain one,
so selecting it moved its text. Column widths were minimums, so one long
number widened the side panel, which pushed the Exchange board and the bars
above and below it. The side panel was 160 or 161 px depending on its page.

**The table kit.** A table is one list of column widths in characters, and
every line of it is a `CellRow` (`src/ui/widgets/cell_row.gd`):

- `show_as_header(captions)`: the heading line, each caption a cell with a
  divider down its right edge. `set_cell_sortable` makes a heading take
  clicks; `show_sort` marks the sorted one. `set_cell_span` puts one heading
  over several of the lines' cells.
- `show_as_row(selected)`: a plain line or the selected one.
- `show_as_line(position, selected)`: a line with a rule under it, every
  other one striped, as the Company tab's earnings grid is drawn (D307).
- **Every one of those has the same 2 px padding left and right**
  (`CellRow.ROW_PADDING`, and the Theme's `TableRow`, `TableRowSelected`,
  `TableLine`, `TableLineStripe`, `TableLineSelected`, `HeaderCard`), so a
  heading's cells stand exactly over the lines' cells and choosing a line
  changes its color and moves nothing.
- A change to how tables look is a change to those Theme variations or to
  `CellRow`, in one place. `tests/unit/test_conventions.gd` fails on a
  `theme_override_` in a StalkleHeads scene or a kit row scene, and on a
  sort mark typed as a character.

**Every table has a heading line**, and a heading sorts where sorting means
something:

| Table | Headings | Sorts by |
|---|---|---|
| EXCHANGE | as before (D186) | every column, within an industry (D182) |
| Side panel HOLDINGS | move icon, SYM, HELD | all three; third click returns |
| Side panel RANKINGS | PLAYER, NET WORTH, READY | PLAYER, NET WORTH |
| Side panel THE DESK | STRATEGY, RETURN | both |
| Side panel SHORT INTEREST | SYM, SHORT | both |
| INDUSTRIES | INDUSTRY ... MARKET SHARE, COMPANIES | every column |
| INDUSTRIES, WITHIN THE INDUSTRY | COMPANY, SHARE, CHG | all three |
| COMPANY, the COMPANIES list | SYM, NAME (* OWNED), NPC | as before (D185) |
| COMPANY, NPC ACTIVITY | TRADER, LAST YEAR, NOW | TRADER, NOW |
| MUSIC | TRACK, LENGTH | none: the list is the play order |

- **The sort mark is a sprite**, the owner's small white triangle
  (`assets/sprites/holdings-panel/triangle-smaller_up_white.png`), up for
  smallest first and flipped for largest first. `SortMark` places it in the
  slot after the caption, so marking a column moves nothing. It replaces the
  typed `^` and `v` everywhere, the Exchange included.
- **Which way a first click sorts** is `TableSort`'s: a figure column starts
  largest first, a name column A to Z. The same heading again reverses it.
- **The ordering itself is `ListOrder.indices`** in `src/sim/`: stable, and a
  missing figure goes last whichever way the column is sorted.
- A sort is presentation only. It lives in the node that owns the table and
  is never sent (as D182).

**Striped lines** (the owner chose these four): INDUSTRIES, the MUSIC track
list, THE DESK and SHORT INTEREST are drawn with a rule under each line and
every other line shaded, the Company earnings grid's colors. Other tables
keep plain lines.

**MARKET SHARE** is one heading over two of the INDUSTRIES lines' cells, the
percentage and its bar, with no divider between them. The lower list, WITHIN
THE INDUSTRY, keeps SHARE.

**The EXCHANGE's marker column** shows only on an industry heading, where
the `-` or `+` is. A company line no longer keeps two empty characters for
it. The board is 455 px wide.

**The side panel is 174 px on every page** and nothing in it can change
that: 27 characters of content, each line's 2 px padding, the frame and the
scroll bar's reserve. Every table in it adds up to 27 characters and every
cell clips.

- **A figure too long for its cell is shortened**, never allowed to widen
  it: `Palette.short_number` and `Palette.short_money` cut it down to K, M
  or B (cut, not rounded up, so it never overstates), and the cell's hover
  gives the whole figure.
- **HOLDINGS** is `SideHoldingRow`: the base game's `HoldingRow` script on a
  scene laid out for the panel, so selling, the hover and the refusals are
  not written twice. Columns: move mark 2, SYM 6, HELD 6, box 7, SELL 6.
- **The move mark** is how the company moved this year, in the news's five
  bands (`NewsSelector.move_band`), drawn with the owner's sprites
  unedited: the large triangle for a surge or crash, the small one for an
  ordinary move, the bar for a flat year; flipped for down.
- **Holdings are listed in the order bought.** `PlayerState.holdings` keeps
  that order and a state snapshot carries it, so a client sees its own. A
  click on the move heading, SYM or HELD sorts; a third click returns to the
  order bought. While the list is not sorted by move the heading shows the
  owner's `column-header_all.png`; sorted, the ordinary sort mark (D372).
- **RANKINGS** is `SideRankingRow`, the base game's `RankingRow` script the
  same way: name (what is left), NET WORTH 11, READY 6.

**The top and bottom bars mirror each other** in a StalkleHeads match: the
year box and the loan box are one width (94 px), the event strip and the
messages box one width (404 px), and the YEEHAW box and READY one width
(128 px), so the dividers line up above and below the tabs.

- The year text is 16 px (`YearHeading`), and its box is sized once for the
  widest year the game can write, "Year: 99/99", so it never changes width.
- The bottom bar's messages box is 18 px narrower than before.
- **Heights are not mirrored**: 47 px above, 60 below. The bottom bar holds
  the three-line loan box, and D63 reserves that space so nothing jumps
  when a loan appears.
- `GameplayScreen._mirror_bars` does it, once, when the tabs are built. A
  base game match never runs it, and a test checks its bars are unchanged.

**Why widths in characters.** The game's font is a 6 x 12 grid and every
table already counted in characters (D181). A column that is exactly its
width, and clips, cannot push its neighbors; a minimum can.

**Rules out:** a table built from loose labels; a per-table sort mark; a
column that grows with its content inside the side panel; sorting the
Exchange across industries (still D182); changing the base game's rows
(`holding_row.tscn`, `ranking_row.tscn`) to suit the panel.

### D372 - After the first play of D371: the move heading, the ledger, the year in review, the MESSAGES list

**2026-12-08 · Accepted** (the owner, from manual section CB)

- **The move heading's sprite no longer touches the rule under it.** The
  owner cut `column-header_all.png` from 14 px tall to 10 (the four rows
  removed were empty). It is placed one pixel down in the 12 px heading
  line, which leaves one clear pixel above it and one between it and the
  rule.
- **Sorted by move, the heading shows the ordinary sort mark.** D371 swapped
  the sprite for a large colored triangle, a different size from every other
  mark. Now the sprite is hidden while the list is sorted by move and the
  cell carries the same white triangle every sorted heading does
  (`CellRow.set_cell_icon` with a null texture). A third click brings the
  sprite back.
- **WHY THE PRICE MOVED is a striped table**, and Total is a line of it. Total
  used to be drawn with the heading line's style, whose padding put it 2 px
  right of the lines above. Now every line has the kit's padding, the rule
  under Flow is the line above Total, and Total keeps a rule under it, which
  the charts' bottom line is aligned to (D264). The widget is the same height
  as before.
- **The news panel's year in review: only the market line and the industries
  keep D344's grid** (wide layout only). D344 put every section on three
  columns 28 characters wide, sized for the market line. But an outlier, or a
  line of YOUR MARGIN ACCOUNT, is a sentence and not a row of a table: nobody
  compares "Profit +46%" with "2 -> 0" down a column. Cut into three and
  spread over those columns, each left long gaps, a company's name ran into
  its figure, and a long figure was cut off with a third of the line empty.
  The owner asked why any of it was a table.
  - **The outliers and YOUR MARGIN ACCOUNT are sentences.** A caption, a
    colon, and each part right after the one before it, with the last taking
    the rest of the line (`YearDigestPanel._fitted`). A company's whole name
    now shows, and a forced sale of three companies fits. Both sections are
    ruled and striped.
  - **The outliers are their own section, STALKS IN FOCUS** (the owner's
    title, from the press heading "stocks in focus"), under a bright rule,
    so they are parted from the industries above.
  - The dark divider under the outliers is hidden in the wide layout: the
    last striped line has a rule of its own, and a second one 4 px below it
    parted nothing.
  - **MARGIN ANNOUNCEMENTS keeps columns**, since names and events are
    compared down the list, but its name column is only as wide as the
    longest name shown. Its lines are plain: it is often a single line, and
    a rule under one read as a second section divider. Its detail has a
    tooltip when it is cut off, as an outlier's figure has (D345).
  - **The industries are plain lines**, three to a line: striped, they ran
    into the section under them.
  - The narrow layout, in half the Market tab, is not changed, apart from
    the captions below.
- **Three outlier captions now say what they measure.** Checked against how a
  real market uses the words:
  - "Biggest earnings surprise" is now **"Biggest profit growth"**. An
    earnings surprise is the gap between reported earnings and what analysts
    expected; the game has no expectations, and the line is the largest
    growth in profit.
  - "Biggest disappointment" is now **"Biggest margin decline"**. A
    disappointment is likewise a miss against expectations; the line is the
    largest fall in profit margin.
  - "Dividend cut" is now **"Biggest dividend cut"**. "Cut" is the standard
    word for a reduced dividend; the line is the largest, in dollars per
    share.
  - "The desk piled into" is unchanged: real market slang for heavy buying,
    and it matches the DESK tab.
  The code keeps the names `surprise` and `disappointment`.
- **The board's rows fill the board.** Every column of the EXCHANGE is a
  whole number of characters, which left the row 3 px narrower than the
  board, so SELL ended 5 px short of the scroll bar. The NAME column now
  takes whatever is left over (`size_flags_horizontal` on `Name` in
  `company_row.tscn`): 99 px for 96, and the industry lines' 123 for 120.
  PRICE to SELL sit 3 px further right, in the heading and every row alike.
  Moving the scroll bar 3 px left was the first proposal; the owner asked
  why the row was not simply made wider.
- **The MESSAGES tab's list of names is 128 px wide**, down from 132, so its
  left edge is on the same line as the READY box below it and the YEEHAW box
  above.
- **The news text stays centered.** Left-aligned and justified were both
  considered; the owner chose to leave it.

**Rules out:** a heading sprite taller than the line it is in; a colored
mark on one sorted heading only; putting a sentence on a table's columns so
that it lines up with a table above it.

### D373 - The COMPANIES list is striped

**2026-12-08 · Accepted** (the owner, from play)

The list that drops from the COMPANIES button on the COMPANY tab was the one
long list left plain by D371. Its lines are now ruled and striped like the
other lists (`CellRow.show_as_line`), by where each line shows, so every
other line stays shaded after a sort; the company on the tab is the solid
band. The list's container changed from `TightVBox` to `GridVBox` so that a
line's rule touches the next line, which keeps each line 13 px apart as
before, so the list is no taller.

### D374 - The earnings table keeps its grid

**2026-12-08 · Accepted** (the owner, from mockups rendered in the game)

D371 put every StalkleHeads table on one kit except the Company tab's
earnings table, which keeps D307's boxed grid and its own theme styles
(`GridHead`, `GridRow`, `GridRowStripe`, `GridCell` and its variants). Moving
it onto the kit was mocked up in the game two ways: the kit's heading line
and ruled, striped lines at the same column widths (16 and 9 characters),
and the same with each column fitted to its text, which made the table
54 px narrower than the charts that take its place. The owner looked at
both beside the grid and kept the grid.

So the earnings table is the one deliberate exception to "one table kit".
Its styles are not leftovers to be cleaned up.

The render tool gained options while this was looked at, which stay:
`--years N`, `--company TICKER`, `--long-names` (with `--players`), and two
pictures of the Market tab's narrow year in review (`market_review`,
`market_review_end`).

**Rules out:** moving the earnings table onto the table kit, or removing the
`Grid*` theme styles as unused, without asking again.

### D375 - The Market tab's year in review: the figure follows the name

**2026-12-08 · Accepted** (the owner, from before-and-after renders)

Rendering the Market tab's narrow copy of the year in review for the first
time showed three faults, all older than D372:

- **A long name ran into its figure.** The name had a fixed 26-character
  cell and no gap, so "My Pillow, Your Pillow, We" touched "Profit +54%",
  and a short name left a hole before its figure. The line is now a
  sentence, as in the news panel (D372): the figure two spaces after the
  name. The figure is what the line is for, so when both do not fit in the
  line (`HALF_LINE_CHARS`, 50) the name is shortened with "…" and is whole
  in its tooltip; it never drops below `HALF_NAME_AT_LEAST_CHARS` (8), and
  past that the figure is cut and has its own tooltip (D345). This also
  stops the desk line's strategies being cut off beside a short name.
- **Two lines over MARGIN CALLS.** The dark rule that closes the outliers
  sat directly over the margin section's bright one. The dark rule now
  shows only when no margin section follows.
- **A long forced sale was cut with no tooltip.** It has one now, shown only
  while it is cut off, the same as the news panel's (D372). Wrapping it onto
  a second line was rendered and turned down: nothing else in these tables
  wraps.

**Rules out:** a fixed width for the company's name on these lines; wrapping
a margin announcement.

### D376 - The margin dialogs scroll when they must; the MARGIN figures are striped

**Date:** 2026-12-08. **Found by:** rendering every margin dialog with a normal
account and a stressed one (99,999 shares of all twenty companies), with the
new `--panels` pass of the render tool (`tools/stalkleheads_shot_panels.gd`).
These dialogs are hard to reach by playing and harder to fill, so nobody had
seen them full.

**What was wrong.** The YOU WERE WIPED OUT report lists every holding. With
twenty it was taller than the 360-pixel picture: its title and its Close
button were off the screen. Escape still closed it, but nothing said so.

**What was decided (the owner's review of the renders).**

1. **The wipe-out report's holdings scroll.** The captions above them and the
   four totals below (Cash, Stalks and cash, Owed, Equity) stay in view, since
   the totals are the lines that explain the wipe-out. The holdings are striped
   by turns with the table kit's line styles, and the totals start under the
   bright `SectionRule` that parts the news panel's sections: with only a faint rule there, the owner did not see
   that the totals were a separate part until the scroll bar stopped short of
   them. Close is centered, as on the news and the sale report; it was on the
   right only because the row was copied from the MARGIN dialog.
2. **What a margin call sold: the list of sales scrolls, and is centered.**
   The total and Close stay in view. It needs to scroll at about sixteen sales
   or more. The lines and the total are centered because READY's question
   shows the same sales centered, and the two are meant to be held side by
   side (D311, D312); the list had been against the left edge only because a
   plain label starts there. Laying it out as the wipe-out report's table was
   tried and dropped the same day: that table shows a year's start, end and
   change, which is a different thing, and the owner's call was that the sale
   report should match the question.
3. **ARE YOU SURE?: a question may have a list under it, and only the list
   scrolls** (`ConfirmPanel.ask_with_details`). READY with a margin call open
   lists every holding the call would sell, so that list's length follows the
   player's holdings; the question above it and the buttons below stay in
   view. The first build put the whole question in the scroll, and the owner
   asked why the words scrolled when only the list is long. Every other
   question, in both game modes, has no list and no scroll, and is drawn as
   before.
4. **The MARGIN dialog's figures are striped by turns**, each line with the
   table kit's own line styles (`TableLine`, `TableLineStripe`, D371). They
   stay eight fixed lines in the scene, not `CellRow`s: the captions and values
   keep their own colors and the dialog is built as text.

**How.** `src/ui/widgets/fitted_scroll.gd` (`FittedScroll`) is a
`ScrollContainer` that is as tall as what it holds until the screen has no
more room. A `ScrollContainer` asks for no height of its own, so something has
to give it one. The news panel has done this sum since D342 and keeps its own
copy; it was not touched, because this change was not about the news panel.
`FittedScroll` fits again whenever its content's minimum size changes, or the
dialog's does, which matters for wrapped text: a label only knows its height
once it has its width. Two traps met on the way: a hidden label does not
report a new height, so the list is shown before it is filled; and the
dialog's size, not only the list's, has to be watched, because the question
above the list is wrapped too.

**The scroll bars.** The wipe-out report's scroll reserves its bar's width
(`vertical_scroll_mode = 4`), as every list with a heading outside its scroll
must (D174), so the table sits in the same place whether or not it scrolls.
The sale report's list and the list under a question have no heading and stay
at auto, as the news panel's does; `test_every_list_reserves_its_scroll_bar_width`
names them.

**What this rules out.** Shrinking the font, dropping holdings from the list,
or summarizing them as "and 12 more": every figure the report had is still
there. A scroll bar appears only when the list is longer than the screen.

**Tests.** `tests/unit/test_margin_dialogs_fit.gd`.

### D377 - The wipe-out report is narrower, and shortens figures too long for it

**Date:** 2026-12-09. **Asked for by:** the owner, on seeing D376 in play: the
table had large empty gaps between its columns, and the panel was wide. Three
layouts were rendered in the real game (narrower table, narrower panel, both)
for three accounts, and the owner picked both.

**What it was.** The panel was 506 pixels wide and its table 454: a 150-pixel
name column and three 90-pixel money columns, sized for the longest thing each
could ever hold. Most reports hold "TEAM x96" and "$1,449".

**What was decided.**

1. **The words above the table are 430 pixels wide, not 500.** The panel is
   436 wide (14% narrower). The words wrap to about one line more. Narrowing
   the panel alone could not pass 8%, because the table set the floor.
2. **The table's columns are narrow.** The name column is 90 pixels; the year
   start and year end columns are 60 (ten characters, the length of the
   caption "Year start"); the change is 66 (one more, for its sign). A first
   build used 54 and 60, and its captions sat 2 pixels out of line with the
   figures under them, because a caption wider than its column pushes itself
   out. A column is never narrower than its own caption.
3. **A figure too long for its column is shortened,** with the game's one
   shortener (`Palette.short_money`, `Palette.short_number`, D371): "$24.3M",
   "x69.0B". A figure that fits is printed whole, so money is exact up to
   $9,999,999 and a share count up to 99,999. Before this, 69 billion shares
   made the columns run into each other and the table wider than its panel.
4. **The name column widens when a name needs it.** A holding that split
   reads "TEAM x96, x192 after split", and one that went bankrupt ends
   ", bankrupt"; both are longer than 90 pixels. `WipeOutPanel` measures the
   longest name in the report and gives every row that width, so the note is
   never cut off and the columns stay in line. The panel does not grow for
   it: the widest note still fits inside the 430 pixels of words.

**What this rules out.** Cutting a name off with an ellipsis (the note is the
part that explains the line). A column sized for the worst case. A second
shortener: the report uses the one the side panel uses.

**Known limits.** The shortener has no unit above B, so trillions read
"$6555B"; that is D371's behavior everywhere and was left alone. The words
above the table still print every figure in full. The exact value of a
shortened figure is not shown anywhere on the panel.

**The render tool** gained `--huge` beside `--stress`: three holdings of 69
billion shares, the case that shows the shortening.

**Tests.** `tests/unit/test_margin_dialogs_fit.gd`: the widths and the
captions' alignment, figures shortened when too long, printed whole when they
fit, and the name column widening for a split holding.

### D378 - Short figures go up to T and Q; the wipe-out report shortens its words and has hovers

**Date:** 2026-12-09. **Asked for by:** the owner, from D377's known limits.

1. **The shortener has two more units: T for a trillion and Q for a
   quadrillion** (`Palette.short_number`, so `short_money` too, and so every
   table that shortens). It stopped at B, so 6.5 trillion read "$6555B", four
   figures where the rule is three. Now "$6.55T". Q reaches the largest
   whole number the engine holds (about 9,223 Q), so there is no unit after
   it. The letters are capitals because K, M and B are.
   The decimal is now worked out by dividing by a tenth or a hundredth of the
   unit. It used to multiply the figure by ten or a hundred first, which is
   past what an integer holds once the figure is in the quadrillions.
2. **A shortened figure in the wipe-out report's table gives the whole figure
   on its hover**, as the side panel's do (D371): the three money columns,
   and the name when its share count was shortened. A figure printed whole
   has no hover.
3. **The words above the table shorten their figures too**, by the same rule
   as the table's money columns (ten characters, so whole up to $9,999,999).
   The words' hover is the same sentence with every figure whole; it has no
   hover when nothing was shortened. One hover for the whole text and not one
   per figure: the text is a plain wrapped label, and a hover per figure would
   mean rebuilding it as rich text for no more information.

**Tests.** `tests/unit/test_list_order.gd` (the units, the largest integer);
`tests/unit/test_margin_dialogs_fit.gd` (the hovers and the words).

### D379 - The news panel uses FittedScroll, and a dark rule parts the news from Don't show again

**Date:** 2026-12-09. **Asked for by:** the owner, from before and after
renders of the news panel on `FittedScroll`, and of three ways to part the
news from the check box (8 pixels of space, a dark rule, a bright rule).

1. **The news panel's scrolling part is a `FittedScroll`** (D376), not its own
   copy of the same sum (D342). The copy fitted when the news was shown and
   once more a frame later, and never again. A StalkleHeads year in review
   whose text settled after that kept a scroll 50 pixels taller than its
   content: an empty band above Don't show again, seen when the panel was
   opened from the top strip. `FittedScroll` fits again whenever its content
   or its dialog changes size, so the scroll is exactly as tall as what it
   holds. A long year scrolls as before; the renders were identical pixel for
   pixel.
2. **With a year in review, a dark rule sits between the news and Don't show
   again** (`%FootRule`, the Theme's `MinorRule`, the rule already under the
   headline). Without the empty band the check box sat directly under the
   last line of news and read as part of it. The owner chose the dark rule
   over plain space and over the bright `SectionRule`, which parts sections
   of the review and would have made the check box look like one.
3. **The base game's news panel is unchanged.** It has no year in review, so
   no rule (the rule is shown by `set_digest`), and its sizes were measured
   the same before and after the change of scroll, short, medium and long.

**Not touched:** the top strip's headline, its "... MORE" and its scrolling
on hover. That is `ScrollingLabel`, a different widget.

**Tests.** `tests/unit/test_stalkleheads_screen.gd`: a short year leaves no
empty band; the dark rule is under the news and above the box; the base
game's panel has no rule.

### D380 - Three more table rules are checked by machine

**Date:** 2026-12-09. **Asked for by:** the owner. The three were proposed
with the table kit (D371) and not built then.

`tests/unit/test_conventions.gd` gains three checks. Each fails with the file
and line, and each has a line it must flag and a line it must pass in
`test_every_rule_flags_its_bad_sample_and_passes_its_good_one` (D322).

1. **No StalkleHeads script overrides the Theme.** The scene half of this
   rule exists since D371 (`theme_override_` in a table scene). A script can
   do the same thing with `add_theme_stylebox_override`,
   `add_theme_font_override`, `add_theme_font_size_override` or
   `add_theme_icon_override`, so those are not allowed; nor is
   `add_theme_constant_override` with a number written in. Two things stay
   allowed, because the Theme cannot hold them: a color picked by a rule
   (green for a gain, `add_theme_color_override`), and a spacing worked out
   while the game runs (a heading inset by the width of its list's scroll
   bar). The scripts covered are those under `src/ui/screens/stalkleheads`,
   the scripts of the kit's row scenes, and the widgets only StalkleHeads
   uses, listed in `STALKLEHEADS_WIDGET_SCRIPTS`. The base game's scripts
   keep the overrides they have: out of scope by folder, not excused line by
   line. A new StalkleHeads-only widget must be added to that list by hand.
2. **No minimum size is a bare pixel count**, in any script under `src/ui`.
   A width set from code is a count of characters times `CellRow.CELL_WIDTH`,
   a named constant, or a measurement. The check flags a
   `custom_minimum_size` given a number that multiplies nothing. Zero is
   allowed (it clears a size), and so is the `-1` handed to a measuring call.
   **Scene files are not checked.** A `.tscn` cannot name a constant, so a
   width written there is a number whatever the rule says; the table scenes
   hold 32 such widths today.
3. **No row is built by hand**, in any script under `src/ui`: no
   `HBoxContainer.new()`. A line of a table is a `CellRow` or a row scene.

**What the checks found.** One line: the year in review set the gap between
its industry columns to 0 from code (`year_digest_panel.gd`). It is now a
Theme variation, `FlushGrid` (a `GridContainer` with no gap between columns),
and the narrow layout clears the variation where it used to remove the
override. A render before and after is the same pixel for pixel. Nothing
else broke either of the other two rules.

**These checks are crude on purpose,** as the file's header says: they read
lines of text. A row built from some other container, or a pixel count
hidden in a variable, passes. They stop the drift that happened, not every
drift possible.

**Also in this change.** `tools/stalkleheads_shot.gd` takes `--news-on` with
`--audit`: the run reads a settings file that does not exist, so the NEWS
panel opens at a year's turn whatever the machine's own settings say, and
the first shot, `year_turn_news`, is the panel as the turn opened it.
`tools/more_shot.gd` does the same and goes on to the base game's panel
(frames 18 and 24). Neither writes the machine's settings. The manual
sections CB to CF are marked as passed.

### D381 - The base game's bars mirror each other too

**Date:** 2026-12-09. **Asked for by:** the owner, from before and after
renders of the base game with the StalkleHeads bars, loans on and loans off.

D371 set out a StalkleHeads match's top and bottom bars as three boxes each,
the pairs one width, and left the base game's alone. The two games share
those bars, so the difference was one function the base game never ran. It
runs it now.

1. **`GameplayScreen._mirror_bars` runs for both games**, once, from `setup`.
   It used to run when the StalkleHeads tabs were built.
2. **What changes in the base game.** The year is written at 16 px
   (`YearHeading`) in a box sized for "Year: 99/99", so the headline has
   about 60 px more room and does not move as the years pass. The bottom
   bar's one frame becomes three framed boxes: the loan button's, the
   messages', and READY's, as wide as the year box, the event strip and the
   YEEHAW box above them. Nothing between the bars is touched.
3. **The bottom-left box stays when it is empty.** The base game used to
   hide the loan button's box with the button, so a match without loans had
   nothing there. It now shows an empty framed box, as a StalkleHeads match
   with no loans and no margin already did. The owner saw this render before
   asking for the change. Hiding the box when it is empty was not rendered
   and not built; it would make the bottom bar's dividers stop lining up
   with the top bar's in those matches.
4. **Removed:** the `_bars_mirrored` flag and the handler that hid the loan
   box's frame with the button. With one layout for both games neither has a
   second case to choose.

**What this rules out:** a bar layout per game. A change to the bars now
reaches both.

**Tests.** `tests/unit/test_table_layout.gd`: the base game's three pairs are
one width and start together, its bottom boxes are framed, its year is at
the smaller size, the loan box's frame stays when the button goes, and its
boards are still shown. `tests/unit/test_gameplay_screen.gd`: the messages
still run up to READY, now with the two frames' edges between them.

### D382 - The base game's rankings heading loses its extra column

**Date:** 2026-12-09. **Asked for by:** the owner, who saw the heading read
"PLAYERNETWORTH READY".

**The fault.** The heading is a `RankingRow` in header mode (D36). Header
mode showed the READY caption and hid the dot, but left the dot's 30-pixel
slot in the line. The heading was therefore one column wider than a row, its
name column was squeezed to its 30-pixel minimum, and "PLAYER" (36 pixels)
ran into NETWORTH. READY also stood one column to the left of the dots.

**The fix.**

1. Header mode hides the dot's slot (`%DotHolder`), so READY stands in its
   place, over the dots.
2. The name's minimum width goes from 30 to 63 pixels. The Rankings board got
   its width from the too-wide heading; without this the board would have
   narrowed by 33 pixels and every player's name been cut shorter. 63 is the
   30 it had plus the slot and gap removed, so the board, its rows and the
   two boards beside it are exactly where they were. A render before and
   after differs only in the heading line.

`SideRankingRow` (StalkleHeads) extends this row and already named the slot;
the name now lives in `RankingRow`. StalkleHeads' rankings render the same
pixel for pixel.

**Considered and not built:** moving the base game's three tables onto the
table kit (D371). Two trials were rendered. A kit heading needs wider
columns than the base game's, which costs each name column one or two
characters at 640 pixels. The owner kept the base game's tables as they are
and took this fix and the bars (D381) only.

**Tests.** `tests/unit/test_gameplay_screen.gd`:
`test_the_rankings_heading_stands_over_its_columns`.

### D383 - The StalkleHeads index moves by its companies' total value

**Date:** 2026-12-10. **Asked for by:** the owner, as step 1 of "Build plan
2" in [stalkleheads-market-audit.md](stalkleheads-market-audit.md).

**The fault.** The index move was the plain mean of the companies'
percentage moves (D157, design §3.9). Every company counted the same,
whatever it was worth. A failing company in this mode lingers at 1 to 5
dollars, where a move of one dollar is 20% to 100%, so a handful of nearly
worthless companies moved the index more than the rest of the board
together. Measured over 300 ten-year matches: the index rose 30% where the
index of only the companies priced over 10 rose 13%, and at 25 years 210%
against 72%. The cheap companies decided the year's mood in about 15% of the
years that had one. A player holding the board saw the index up in matches
where most of their holdings were down.

**The rule.** `EarningsYearResolver.index_move_percent` is now the
percentage change in the total value (price times shares outstanding) of the
companies alive at the start of the year. It is measured before splits, on
the shares each company had before the year's split, so a split still does
not move the index. A company that went bankrupt this year is worth 0; one
already bankrupt is not counted.

**What follows from it, by design.**

- The mood (the sign of the index move) and next year's sentiment (the
  index move, clamped) follow the new figure, as does the market news's
  choice of headline, which is sorted by the index move. They all call the
  one function.
- Measured in the balance tool before the build (1,000 ten-year matches,
  even news): bull years about 50% where they were about 57%; the mean size
  of an index move 8.6% where it was 10.2%.
- **The index no longer rises over a match.** It was only rising because of
  the fault. Its price is about flat over ten years, so a player who holds
  only the index ends behind one who holds only the bond (about 11,600
  against 13,426). The owner was shown this and chose the honest index.
  Raising the growth bands by 1 or 2 points would restore a rising index and
  is measured in the audit document; it was judged a separate matter and not
  done.

**What does not change.** The index's dividend is still the mean of its
constituents' dividends (D157). The index's own split, its bankruptcy only
when every constituent fails, and the unrounded level it is posted from are
as they were.

**What this rules out:** reading the index as "the average stock". It is the
market's total worth. A screen or a line of text that calls it an average is
now wrong; the index tooltip (`TermTips.INDEX_LEVEL`) was reworded.

**The tools.** The balance tool's `--index-by-value` option, which measured
this before it was built, is removed: the game does it.

**Tests.** `tests/unit/test_earnings_year_resolver.gd`: the index tests are
rewritten for the new figure, and
`test_a_cheap_company_doubling_moves_the_index_by_its_share_of_the_value`
is the regression test. The StalkleHeads golden record is re-pinned, since
every match's index, mood and sentiment change. Its seed changed with it,
from 20261203 to 20261207: the old seed's match no longer contained a short
squeeze or wiped the borrower out, both of which the test requires so that
the record covers them. 20261207 is the next seed whose match has both.

### D384 - A year in DISTRESS costs a company 3 dollars of its price

**Date:** 2026-12-10. **Asked for by:** the owner, as step 2 of "Build plan
2" in [stalkleheads-market-audit.md](stalkleheads-market-audit.md).

**The fault.** A StalkleHeads company could almost never reach 0. Its price
is worked out fresh each year from its accounts; revenue moves by a
percentage, the margin moves a third of the way to its regime's target (1%
in DISTRESS) and the multiple never goes under 4. So a failing company
shrank toward nothing without arriving, and sat at 1 to 5 dollars for years.
Measured: a company priced 1 to 5 failed in the next year 6% of the time
and doubled 30% of the time, a ten-year match saw 0.28 bankruptcies, and a
player who bought only such companies had the best record on the board. The
base game never had this, because its prices move by whole dollars. The owner
wanted a penny stock to feel like a gamble that could go either way.

**The rule.** In earnings season, after the accounts move as before, a
company that is in DISTRESS keeps `(price - 3) / price` of its revenue,
never less than none, on the price it ended last year at
(`CompanyState.replay_earnings`, `RegimeRules.DISTRESS_LOSS`). Profit
follows revenue. A company left with no revenue fails that year
(`CompanyState.is_worthless`), even if good news or a squeeze is still in
its price.

**Why revenue and not dollars off the price.** Dollars taken off the price
alone come back the next year, because the price is recomputed from the
accounts. That was tried in the balance tool and made a recovering company
jump several hundred percent. A cut to revenue stays. It also needs nothing
new on screen or on the wire: the Company tab's price breakdown shows it in
its earnings line, revenue is already sent to clients, and a client's
replay and a whisper both go through `replay_earnings`.

**Why 3.** The built rule was measured at 0 to 4 (the table is in the audit
document, step 2). At 3 a company priced 1 to 5 fails 27% of the time and
doubles 26% of the time in a ten-year match; there are 1.1 bankruptcies a
match at ten years and 4.1 at 25, with 13.9 of 18 companies alive after 25.
Failures of a company that was priced over 10 the year before stay rare.

**Known cost, accepted by the owner.** In 25-year matches the
trend-following strategy's share of wins rises with the size: 33.0% at 2,
35.8% at 3, 40.1% at 4, against a ceiling of 30% (P4). At ten years it is
20%. Step 4 of the plan looks at this first.

**Smaller choices.**

- `revenue_growth_percent` includes the cut, so it is the year's real
  change in revenue. The earnings report compares it with what the regime
  led one to expect, so a cheap company in DISTRESS reads as a bad miss.
- The size reaches the balance tool through
  `EarningsYearResolver.distress_loss`, a seam like `flow_limit_fraction`.
  Whispers use the game's size whatever the tool is told.
- A company that fails for having no revenue may show a last price
  breakdown that ends a few dollars above 0, as one that failed below 0
  already ends below it. The row shows 0 and BANKRUPT!!!.

**What this rules out:** tuning DISTRESS by its growth band or margin alone
to get bankruptcies; percentages do not reach 0. It also replaces the
options measured and not taken: failing below a price of 5 (the owner found
it unintuitive), a reverse split, failing after a number of years in
DISTRESS, and a yearly chance of collapse.

**Not decided:** whether any text a player reads should say that a company
in DISTRESS loses value every year. Nothing on screen says so today.

**Tests.** `tests/unit/test_company_fundamentals.gd` (the section "a year in
DISTRESS") and two tests in `tests/unit/test_earnings_year_resolver.gd`.
The StalkleHeads golden record is re-pinned on seed 20261212: with the rule,
seed 20261207's match no longer wiped the borrower out, which the test
requires.

### D385 - StalkleHeads dividends are kept in tenths and paid on the holding

**Date:** 2026-12-10. **Asked for by:** the owner, as step 3 of "Build plan
2" in [stalkleheads-market-audit.md](stalkleheads-market-audit.md).

**The fault.** A dividend per share was a whole number of dollars, truncated
per share (D135, design §3.7). Most companies in this mode earn a few dollars
a share, so a company whose policy owed 0.7 a share paid 0, on a holding of
one share or ten thousand. Measured over 300 ten-year matches: 26% of the
company-years that owed a dividend paid nothing, 18% of everything owed was
never paid, and every company priced under about 25 paid nothing at all. A
player could not tell a company that paid a little from one that paid none.

**The rule.** The dividend per share is a whole number of **tenths of a
dollar**: `int(earnings per share x payout ratio x 10)`
(`DividendRules.dividend_tenths`). A holder is paid `shares x tenths / 10`
in whole dollars, the fraction of a dollar dropped once, on the whole holding
(`DividendRules.paid_on`). The same for the desk's traders, and for what its
short sellers pay. The index's dividend is the average of its living
companies' in tenths. The bond pays 30 tenths, its 3 dollars.

**Why a whole number of tenths and not a fraction.** Money in this project
is `int` so that every machine in a match computes the same figure. A float
dividend multiplied by a holding would be a float becoming money once per
holder per row. In tenths there is still one truncation per company per
year, and everything after it is whole-number arithmetic.

**Why tenths and not hundredths.** Hundredths were built first and rendered.
In the Exchange tab's DIV column, 30 pixels wide, a figure such as 0.84 sat
one character from a P/E shown to one decimal, and read as cramped. Showing
one decimal on the table and two elsewhere was offered and the owner
refused it: the same figure should not differ between screens. In tenths
the one decimal shown is all of the figure, so every screen shows exactly
what a share is owed, and no column changes width. The cost is small: at
most 0.09 a share is dropped where hundredths dropped 0.009, and a company
owing under 0.1 a share pays nothing. Not measured: how much of what is
owed is paid in tenths (estimated at about 95%, against 81% in whole dollars).

**One thing to know.** The truncation to a tenth is of a float, so a figure
that is exactly on a tenth on paper can come out one lower. It is the same
on every machine.

**On screen.** The figure is written as dollars to one place
(`Palette.format_dividend`), and a row that pays nothing as a plain "0", so
that "pays nothing" reads differently from "pays a little". It appears in
three places: the Exchange tab's DIV column, the Company tab's per-share
chart and its tooltip, and the year digest's "Biggest dividend cut".
Rendered in the game and shown to the owner before it was merged. The
"Dividends" total in the year summary is whole dollars and is unchanged.

**The record.** `EarningsYearResult.dividend_per_share` is renamed
`dividend_tenths`, because its unit changed. It is not sent over the
network; each client works it out from the year.

**What this rules out:** reading any StalkleHeads dividend per share as
dollars. The base game's dividends (`StalkState.dividend_per_share`) are
untouched and are still whole dollars per share.

**The tools.** The balance tool's `--dividends-on-holding` option is
removed.

**Tests.** `tests/unit/test_company_fundamentals.gd` (the figure, `paid_on`
and how it is written), `tests/unit/test_earnings_year_resolver.gd`
(`test_a_dividend_under_a_dollar_a_share_is_paid_on_the_whole_holding`, the
regression test), `tests/unit/test_npc_desk.gd` (the desk). The StalkleHeads
golden record is re-pinned on the same seed.

### D386 - Every growth band is one point higher

**Decided 2026-12-10 by the owner.**

**The problem.** With the index moving by value (D383) and a year in
DISTRESS costing dollars (D384), the index ended a ten-year match about where
it began (-2% on average, price alone) and 49% of years were bull years.
These are one fact: a year is a bull year when the index rises. A player who
only held the index ended on about 11,100 against the bond's 13,426.

**The decision.** Every band in `RegimeRules.GROWTH_BAND` is raised by one
point at both ends: GROWTH 16 to 36, STEADY -2 to 7, SLOWING 3 to 13,
DECLINE -19 to -4, DISTRESS -44 to -14. A company's revenue grows one point
more a year than it did, whatever its regime.

**Why one point.** The owner asked for bull years at 50 to 55%. Measured on
the built game before the change (shipped news, 1,000 matches), +1 gave
53.5% at ten years and 51.3% at 25; +2 gave 57.8% and 54.4%, over the range
at ten years, and added four points to the leading strategy. The full table
is in [stalkleheads-market-audit.md](stalkleheads-market-audit.md), "Growth
on the built game".

**What else it moves, as measured before it was built.** Bankruptcies fall
a little (1.05 to 0.93 in a ten-year match), short squeezes a little (0.88
to 0.82), splits rise (1.67 to 2.06). A company priced 1 to 5 fails and
doubles as often as before, because the DISTRESS loss is in dollars. Every
stock strategy ends richer. The index holder is still behind the bond
(12,343 against 13,426), which the owner had already judged not an issue.

**Why the bands and not a separate number.** Raising both ends of a band by
one draws the same random number as before and adds one to it, so it is
exactly what the study measured, and the news selector's "expected growth"
(the middle of the band) moves with it without a second change.

**What this rules out:** reading the first-published bands (15 to 35 and so
on) in older sections of the docs as current. Every baseline in
`docs/stalkleheads-tuning.md` before "The baseline after growth +1" was
measured with the lower bands.

**Tests.** `tests/unit/test_regime_rules.gd` pins the bands and
`tests/unit/test_news.gd` the expected growth. The StalkleHeads golden
record is re-pinned on seed 20261213: seed 20261212's match no longer
contained a short squeeze.

### D387 - The market tide, and a second point of growth

**Decided 2026-12-10 by the owner.**

**The problem.** Companies moved almost independently of each other. A
"bull year" was only a year in which the index happened to end up; in 11% of
years did three-quarters of the companies move the same way. The owner's
yardstick is a market that is believable to a casual player, and a market
with no good years and bad years is not.

**The decision.** One figure for the whole market, the **market tide**
(`EarningsMarket.tide`). It starts a match at 0. Each year it moves by a roll
of -50 to +50 (`ValuationRules.TIDE_SWING`) and the move stays, held between
-120 and +120 (`TIDE_LIMIT`). It is in the same points as an industry's
performance and becomes turns of multiple the same way
(`IndustryState.standing_for`: 15 points is 0.9 turns, about 7% of a price at
12.5x). Every living company's multiple gains it alike
(`CompanyState.market_standing`). It never touches revenue, margin or
profit. With it, every growth band rises one more point (GROWTH 17 to 37,
STEADY -1 to 8, SLOWING 4 to 14, DECLINE -18 to -3, DISTRESS -43 to -13).

**Why a walk.** Four shapes were measured (`docs/stalkleheads-tuning.md`,
"Market-wide swings, measured again"). A tide that fades back toward 0, a
fresh roll every year and a stronger sentiment all gave a mechanical player
something to time: buy after a fall, or ride last year's move, and beat the
field. A walk's next move is independent of where it stands, and neither
timing player gained from it.

**Why the growth point comes with it.** The owner wants bull years at 50 to
55%. The walk alone measured 50.8% at ten years; one more growth point alone
57.5%; the two together 53.1%.

**How it is carried.** The roll is drawn a year early with the other
earnings draws (`KeptDraws.tide_roll`, D205), last, after the companies'. So
a host and its clients use the same roll and a promoted host goes on with
it. The year's record carries the roll (`EarningsYearResult.tide_roll`) for
`replay_year`, and the snapshot carries the tide itself (`MarketSync`,
`MARKET_REALS` 3 to 4) and the kept roll. A whisper's forecast of a company
includes next year's tide, worked out from the record
(`NewsSelector._tide_in_year`), so a whisper stays as true as it was.

**Why its own term, and where it shows.** The tide could have been added to
the industry performance a company is valued on; the arithmetic is the same.
It is kept apart (`market_standing`, and its own line in `PriceLedger`)
because the Company tab's "Industry" line would otherwise move with nothing
on the Industries tab to match it. On screen it is counted in the "Multiple"
line (`PriceLedger.multiple_total`). No screen names the tide yet: build
plan 3 step 2 gives it a face, the bond's coupon.

**Measured on the built game** (shipped news, 1,000 matches, ten standard
strategies; the study's figure in brackets, which drew the tide from a
separate generator, so the matches are not the same ones):

| Measure | 10 years | 25 years |
|---|---|---|
| Bull years | 53.0% (53.1%) | 52.4% (51.7%) |
| TREND's share of wins | 25.4% (25.8%) | 32.4% (31.8%) |
| Bankruptcies a match | 1.11 (1.11) | 3.83 (3.90) |
| Splits a match | 3.06 (2.98) | 6.48 (6.16) |
| Squeezes a match | 0.78 | 2.24 |
| Years three-quarters of companies move together | 33.9% | 33.7% |
| Bond's share of wins | 3.7% | 0.3% |

**What it rules out.** Do not make the tide fade, or draw it fresh each
year, without measuring the DIPPER and RIDER strategies again. Do not let it
reach revenue: it is a change in what the market pays, and a company's
accounts must stay explainable from its own regime and industry.

**The tool.** `--tide`, `--tide-keep` and `--tide-limit` in
`tools/balance_report.gd` are now overrides of the game's numbers, through
two seams on the resolver (`tide_swing`, `tide_after`); `--tide=0` is the
game without a tide.

**Tests.** `test_company_fundamentals.gd` (the walk and its limit, the draw
order, valuation and replay), `test_price_ledger.gd` (its line),
`test_wire.gd` (the snapshot's width, and every replica comparison),
`test_regime_rules.gd` and `test_news.gd` (the bands). Two margin tests
whose set-up depended on one seed's prices were adjusted, not weakened. The
StalkleHeads golden record is re-pinned on seed 20261214 and now writes the
tide and its roll each year.

### D388 - Money is dollars, never "coins"

**Decided 2026-12-10 by the owner.**

The game shows every amount with a dollar sign, as the original does. From
the first StalkleHeads simulation code (2026-11-21) the comments and these
documents called a whole unit of money a "coin", a word chosen by the
author of that code and found nowhere in the original game. On 2026-11-22 it
reached three tooltips a player reads (the price change, the dividend and the
ledger's Multiple line).

Every use was replaced with "dollar": the three tooltips, the comments, the
test names and the documents, earlier decisions in this file included. Only
the wording changed; no rule or figure did. "Coin flip" and "weighted coin",
which are about chance, stay.

`tests/unit/test_conventions.gd` (`test_money_is_dollars_not_coins`) fails on
the word anywhere in `src/` or the project's own addon.

### D389 - The bond's coupon follows the market tide

**Decided 2026-12-10 by the owner**, who approved real-game renders of the
screens it shows on.

**The problem.** The market tide (D387) moves every price and no screen
showed it. And the bond paid a fixed 3 in every year, where the owner
expected it to behave like a bond in a market.

**The decision.** In StalkleHeads BERRY BONDS pays 3 a share with the tide at
rest and moves against it: 1 a share with the tide at +120, 5 at -120, a
straight line between, rounded to a tenth of a dollar
(`EarningsMarket.bond_coupon_tenths_at`, `BOND_RATE_SWING_TENTHS`). When the
market is paid up, the safe return is low; when the market is down, it is
high. This is the tide's face: the one figure a player can read it from.

**A year pays the rate announced before it.** `EarningsYearResolver` reads
the rate when the year opens, before the tide moves, and pays that. So the
bond's DIV on the Exchange and the risk-free rate on the Market and Company
tabs (`MarketReadouts.dividend_shown`, `risk_free_percent`) show what the
bond **will** pay for the year now open. A company's DIV is still what it
paid last year; the bond differs because its payment is known.

**Nothing new travels.** The rate is worked out from the tide, which is
already in the snapshot and the year record, so a client and a promoted host
agree without another field. The NPC desk is paid from the same year record.

**What does not move.** The bond's price, and the 12.5x base multiple, which
was derived from a 3% bond (design §3.4). The tide already moves every
multiple; moving the base as well would count it twice.

**Measured in the study** (`docs/stalkleheads-tuning.md`, "The bond's rate as
the walk's face"): at 1 to 5 the bond's holder ends ten years on about the
same average as at a fixed 3 (13,374 against 13,426) with a spread of 12,164
to 14,801, and a player who switches between the bond and the index by the
rate gains almost nothing over holding either. Measured again on the built
game in build plan 3 step 3.

**What it rules out.** A bond whose price moves (the owner set that aside),
and a rate drawn separately from the tide, which would be a second market-wide
figure with nothing behind it.

**The tool.** `--bond-rate` is now an override of the game's 2.

**Tests.** `test_earnings_year_resolver.gd` (the range; thirty years each
paying the rate shown before it), `test_market_readouts.gd` (the board and
the risk-free rate), `test_balance_smoke.gd` (the lever; the bond's holder no
longer ends every match on one figure). The StalkleHeads golden record is
re-pinned on the same seed.

**Not built.** Anything on the bond's own page, a line in the year in review,
and new tooltip words; see `docs/stalkleheads-market-audit.md`, build plan 3
step 2.

### D390 - The look lock: the interface's look is recorded and compared

**Changed by D402 (2026-12-12):** the lock reads its own fixed copy of the news; dropping what differs between the two matches did not keep news out. D404 adds the companies and the traders to that copy.

**Date:** 2026-12-11. **Asked for by:** the owner, after sessions asked for a
small change (text moved to a new line) came back with a section header in
another color and a broken layout, days after D371 to D382 had standardized
the interface.

**Why the standard did not hold.** It was written in `docs/ui-reference.md`
and enforced only where a rule could be read off a line of source (D371,
D380). `CLAUDE.md`, the one file every session reads, did not point at it,
and no test knew what a screen was supposed to look like. Both are fixed
here.

1. **`CLAUDE.md` has "Before touching any UI, however small":** seven steps,
   the standard to read, a render before and after, and nothing changed that
   the request did not name.
2. **`tests/unit/test_look_lock.gd` compares the look with a record,**
   `tests/fixtures/look_lock.txt`. It opens every StalkleHeads tab, each
   side panel page, the NEWS panel and the base game's board on the real
   playing screen. For each control on show it writes its Theme style, where
   it starts, its width and its height; for each heading and button, its
   words and the color it is drawn in.
3. **It reads two different matches and keeps the lines both give.** What a
   match's own figures and news decide differs between the two and drops
   out, so adding news or changing a company does not trip the lock. A
   record of one match would have failed on every content commit and been
   switched off within a week.
4. **A deliberate change rewrites the record** (one command, in the test's
   header) and commits it with the change. The record's diff then says, line
   by line, what changed in the look, which is what a reviewer needs to see
   whether a session changed only what it was asked to.

**What this rules out:** a change to a header's style, a column's place or
width, or a wrapped line, that nobody notices. It does not stop a session
rewriting the record to hide a fault; the rule in `CLAUDE.md` forbids it and
the diff shows it.

**Not covered:** screens the test does not open (title, lobby, dialogs),
vertical positions (they follow how many lines the news runs to), and colors
other than headings' and buttons'. A color changed inside the Theme for a
figure or a row would not show here.

**Checked when built:** with one header's style changed on purpose the test
failed and listed that header; it gave the same record on repeated runs.

### D391 - A company in DISTRESS is expected to pay the year's loss

**Date:** 2026-12-11. **Asked for by:** the owner, after the check they
asked for found the fault.

**The fault.** A company's EARNINGS line says how its revenue did against
what its regime leads one to expect: "far worse than expected", "worse than
expected", "as expected", "better than expected" or "far better than
expected". Since D384 a year in DISTRESS takes
`(price - 3) / price` of a company's revenue as well, and that loss is inside
the revenue change the line reports. The expected figure
(`NewsSelector.expected_growth`) was still only the middle of the DISTRESS
band, so the two were not measured the same way. A company priced 10 in a
perfectly average DISTRESS year reported revenue down 50% against an
expected 28% and read "far worse than expected", every year.

**Decision.** For a company in DISTRESS the expected figure takes the same
share out: `(100 + middle) * kept - 100`, where `kept` is
`CompanyState.kept_in_distress` on the price the company ended last year at
(the year's `PriceLedger.price_before`). Every other regime is unchanged.

**What changes for a player.** Only which of the five phrases a company in
DISTRESS gets. Measured with `tools/market_audit.gd` (1,000 matches of 10
years, shipped news): 45.8% of DISTRESS lines get a different phrase, and
88.0% of those for a company priced 10 or under. "Far worse than expected"
falls from 47.4% of DISTRESS lines to 24.2%; the five phrases now come out
24.2 / 14.2 / 21.2 / 13.9 / 26.6, near even on both sides of "as expected",
which is what a figure measured the same way as the result should give. No
price, dividend or other rule moves: the phrase is read by nothing else
(`YearNews.earnings_surprise` is recorded and not used by any rule).

**What this rules out:** reading the phrase as news about a cheap company in
DISTRESS when it was only the known yearly loss.

**Not done here:** showing the expected figure itself on the line, which the
owner has asked for and which needs a screen change approved first.

**Tests:** `test_news.gd`, three: the expected figure with the loss in it at
several prices, an average DISTRESS year reading "as expected" at any price,
and the other four regimes left alone.

### D392 - Market tab: "Bond rate", and Mood first

**Changed by D397 (2026-12-11):** the caption is now "BERRY BONDS". The line order stands.

**Date:** 2026-12-11. **Decided by:** the owner, from two lists of choices
("1a" and "3a"), and approved from full-frame renders of the real game beside
renders of the screen before the change.

**Decision.** In THE MARKET table on the MARKET tab:

- The last line's caption is **Bond rate**. It was "Risk-free".
- The lines run **Mood, Index level, Market P/E, Breadth, Bond rate**. Mood
  was third.

**Why.** Since D389 the bond's rate moves each year, between 1.0% and 5.0%.
"Risk-free" named an idea from finance and not the thing on screen; the
figure is what BERRY BONDS pays, and the caption now says so. "Interest
rate" was offered and not chosen: everywhere else in the game interest is
what a player pays on a loan or on margin, and at 13 characters it does not
fit the table's 12-character caption column.

**What did not change:** the column widths (12, 7, 6 characters, then the
rest), the gray notes and their two-space lead, the container's style, the
figures, the tooltips. Compared by script against renders of the screen
before, at year 1, year 6 and with the largest values: only the words in the
table's cells differ, and no control moved or changed size. The look lock
(D390) reports no difference, since it does not record the words in a
table's cells.

**What this rules out:** widening a column to fit a longer caption. A caption
is chosen to fit the column.

**Still open:** the tooltip on this line (`TermTips.RISK_FREE`) is as it was;
its words are the owner's to settle. The code still calls the line
`Line.RISK_FREE` and the readout `MarketReadouts.risk_free_percent`, which
name the same figure.

### D393 - Market tab: the P/E's and the bond rate's change on the year

**Date:** 2026-12-11. **Asked for by:** the owner ("The "Index level" on the
market page shows a "+5" or whatever the change is for the index level. Maybe
use that for the bond also?", "should the "Market PE" row show the yearly
change as well?"). **Colored:** chosen by the owner from renders of a colored
and a plain version.

**Decision.** In THE MARKET table, the Market P/E line and the Bond rate line
each show how far the figure moved on the year, in the third column, where
Index level has always shown its change.

- Market P/E: `MarketReadouts.market_pe_change`, to one place: "-2.2".
- Bond rate: `MarketReadouts.bond_rate_change_tenths`, in points of the rate:
  5.0% after 4.4% reads "+0.6".
- Both are written and colored by the rule the index's change already
  follows: a sign and the figure, green above zero, red below, and a gray
  dash when it did not move, which is also what year 0 shows.
  `Palette.format_change_tenths` writes them; `Palette.for_change` colors
  them.

**Nothing else changed:** no width, gap, style or container. Compared by
script against renders of main at year 0, year 1, year 6 and with the largest
holdings, only the pixels inside the two cells differ.

**How wide they get.** Over 300 seeded matches of 20 years the P/E's change
ran from -31.7 to +41.1, five characters in a six-character column, and
reached 10.0 or more in 32 of 6,000 years. The bond rate's ran from -0.9 to
+0.9 and by D389 can never pass 4.0: four characters. A five-character change
is rendered by `tools/stalkleheads_shot.tscn -- --audit <folder> --worst`,
frame `market_largest_pe_change`, which types +41.1 into that one cell: it
stands 7 px clear of the P/E beside it and nothing else on the tab moves.

**No tooltip** on either figure, as the index's change has none. The captions
beside them keep theirs.

**What this rules out:** reading green on the bond rate's change as good news
for the market. The color says only which way the figure went; the rate goes
up when the market is low (D389).

### D394 - THE MARKET table follows the table standard

**Date:** 2026-12-11. **Asked for by:** the owner, who asked whether this
table should be striped as the others are, then "Show me what this table looks
like following the table standards in the project", and approved the render.

**What was wrong.** THE MARKET table on the Market tab was the one table on
the StalkleHeads tabs that D371 never reached. Its lines had no line style
(the kit's unstyled default, `BareRow`), so they had none of the 2 px padding
every other table line has. And the gap between the change figure and the
gray note was made by typing two spaces at the start of each note's text.
Both dated from the tab's first version (2026-11-22); no decision recorded
either.

**Decision.**

- The five lines are table lines: `CellRow.show_as_line`, a dark rule under
  each and every second one shaded, in a `GridVBox` as the other striped
  tables are.
- The gap is a column. The widths are 12, 7, 6, 1 and the rest
  (`MarketTab.WIDTHS`): caption, figure, change, gap, note. No cell's text
  starts with a space.
- **No heading line.** The owner: a heading line "does not make sense for
  this information and is not needed". This table is five named facts, not
  rows under column captions; the side panel's CASH, STALKS and NET lines
  are the other table without one.

**What moved**, measured by script against main at year 0, year 1, year 6 and
with the largest holdings: each line is 13 px tall where it was 12, so the
rule, INDEX, BY YEAR and the chart sit 1 px lower; the first three columns
sit 2 px further right; the notes start 4 px further left and stand 6 px
from the change figure where they stood 12. The bond's full name needs
150 px and has 154. Nothing else on any tab moved.

**The left column has 2 px of height to spare** (it had 3). A sixth line in
this table will not fit without taking height from the chart.

**Checked by** `test_the_market_table_follows_the_table_standard`: each
line's style, no cell's text starting or ending in a space, and no cell cut.

**What this rules out:** making a gap in any table by typing spaces into a
cell's text. Give the gap a column. The ledger's captions still carry a
two-space indent (`ledger_widget.gd`); that was not asked about and is left
as it is.

### D395 - Company tab: the yield line names BERRY BONDS

**Date:** 2026-12-11. **Asked for by:** the owner, both wordings in their
words.

**Decision.**

- The line under the Company tab's earnings table reads "Earnings yield
  7.1%  against BERRY BONDS at 2.8%". It read "... against risk-free 2.8%".
- Its tooltip's second sentence reads "Above BERRY BONDS' rate, the company
  earns more for its price than the bond pays." It read "Above the risk-free
  rate, ...".

**Why.** "Risk-free" is a finance term the game explains nowhere a player
sees. The figure is the rate BERRY BONDS pays this year, which the Market tab
already calls "Bond rate" (D392); naming the bond says what the yield is being
held against.

**Nothing else changed.** Compared by script against renders of main at year
1, year 6 and with the largest holdings, no control moved or changed size.
The line has room for 104 characters and the text is about 50.

**What this rules out:** "risk-free" in player text. Code comments and
`MarketReadouts.risk_free_percent` keep the term; it is what the figure is.

### D396 - The year in review: next year's momentum and BERRY BONDS' rate

**Date:** 2026-12-11. **Asked for by:** the owner ("show the rate somewhere
in the year in review", "put momentum under THE YEAR IN REVIEW before the
industries on the Market tab"), who approved both layouts from renders and
chose the rate's name.

**Decision.**

- **News panel (wide).** The market line keeps the move, the mood and the
  P/E. A second line under it says what carries into the year now open:
  "Year 7:", "Momentum -20%" under the move, and "BERRY BONDS 4.4% -> 5.0%"
  under the P/E, on the same grid. No stripes.
- **Market tab (narrow).** "Year 7 momentum -20%" alone under the title, then
  the industries. "The Market:" and "Market P/E" are gone from this section:
  THE MARKET table beside it has the move, the mood, the P/E and the bond
  rate. Only the momentum is not there.
- **The name is BERRY BONDS**, the owner's choice, as the Company tab's yield
  line has it (D395). The Market tab's own line still says "Bond rate"
  (D392); the owner left that as it is for now.

**Where the rate comes from.** The review is always the latest year's
(`YearDigest.for_latest_year`), so the panel reads the rate now open and its
change on the year from the state, with `MarketReadouts.risk_free_percent`
and `bond_rate_change_tenths`, as the Market tab's line does. `YearDigest`
did not change. A review of an older year would need the rates kept on the
digest; there is none today.

**The news panel is one line (13 px) taller, and scrolls sooner.** With YOUR
MARGIN ACCOUNT and a two-line news paragraph it is now taller than the
picture allows: the paragraph's second line is below the edge and the
panel's scroll bar shows. Before, that state fit with 6 px to spare. The
owner accepted this: "yes, let it scroll. That's what it was added for", and
a margin call or a wipe-out section already made it scroll. Without a margin
section it has 15 px to spare with a two-line headline and a two-line
paragraph.

**Tests rewritten, because they described the old layout:**
`test_the_digest_names_next_years_momentum`,
`test_the_reviews_columns_line_up` and
`test_the_market_tab_shows_the_year_in_review` in
`tests/unit/test_stalkleheads_screen.gd`. Manual section BU's steps 7 and 9
no longer hold; section CH steps 40 to 46 replace them. The look lock's
record changed in 24 lines, all in the two reviews.

**What this rules out:** putting the momentum back on the first market line
of the news panel, or the market line back on the Market tab's review.

### D397 - Market tab: the bond's line is captioned BERRY BONDS

**Date:** 2026-12-11. **Asked for by:** the owner, from a render; the caption,
the note and the tooltip's sentence are the owner's choices.

**Decision.** On THE MARKET table's last line:

- The caption is "BERRY BONDS". It was "Bond rate" (D392).
- The gray note is "FROM DIE HARD": the rest of the bond's name, so the line
  does not name the bond twice. The code takes the caption off the front of
  the bond's `display_name`, so a renamed bond still shows the rest of its
  name.
- The caption's tooltip starts "The rate BERRY BONDS pays this year: the
  safe return." It started "What BERRY BONDS pays this year for its price".
  The caption no longer says the figure is a rate, so the tooltip does.

**Why.** The Company tab's yield line (D395) and the news panel's year in
review (D396) both call it BERRY BONDS. Three names for one figure on three
screens was two too many.

**Nothing moved.** "BERRY BONDS" is 11 characters in a 12-character column.
Compared by script against renders before the change, only the pixels of the
caption and the note differ.

**What this rules out:** "Bond rate" or "risk-free" as a caption anywhere a
player reads. The glossary keeps "Bond rate" as the term for the figure.

### D398 - The year's news: one set of colors, and each effect its own

**Date:** 2026-12-11. **Asked for by:** the owner, who gave the colors, asked
for the squeeze to have its own, chose "by its own direction" for a squeeze
that holds, and approved the renders.

**Decision.** Everywhere the year's news shows:

- **The headline is red** (the Theme's `EventFlavour`, the bear color).
- **The news text under it is the ordinary white.**
- **What something did is green for a rise and red for a fall**
  (`Palette.for_change`), each effect by its own figure.
- **A short squeeze's sentence** ("EVENT: short squeeze, ...") is the color
  of its lift, which is green.
- **Each squeeze line is its own color:** a squeeze that fires rises, so
  green; "Short squeeze over" falls, so red; "Short squeeze holds" is green
  or red by the way it drifted. Always green for "holds" was considered and
  turned down by the owner: it would show "fell by 4" in green.

**What it changed.**

- *Market tab, THIS YEAR'S NEWS.* The headline was white and the text red;
  now the other way round. The squeeze's sentence was red; now green. The
  squeeze's lines were one block in the first line's color; now one line
  each. Nothing moved.
- *News panel.* The text under the headline was red, now white. The effect
  line was white and held the news effect and every squeeze effect joined
  with "; "; now the news effect, the squeeze's sentence and each squeeze
  line are lines of their own, each in its color. The squeeze's sentence
  used to be part of the text under the headline. In a year with news and a
  squeeze firing the panel is 15 px taller.
- *Top strip.* Still one line, cut with "…" when long, but each effect on it
  has its own color. It was all the first effect's color, so a squeeze that
  rose after news that fell showed red.
- *Base game.* Its news panel's effect line is now colored too, by the same
  call. Its strip is unchanged.

**Why the Market tab was the other way round.** No decision records it. The
headline label was added after the text and given no style, so it took the
default white; the text kept the red it had when it was the only line.

**How.** A `Label` has one color. So lines one under another are a
`ColoredLines` (`src/ui/widgets/colored_lines.gd`), a container with one
`Label` a line, at the Theme's ordinary spacing, which is the spacing of the
lines inside one wrapped `Label`. The strip's line is an `EffectLine`
(`src/ui/widgets/effect_line.gd`): one `Label` a part, side by side with no
gap (`TightHBox`). Every part but the last is exactly as wide as its words;
the first that does not fit takes what room is left and is cut there. The
font is fixed-width, so the line is pixel for pixel what one `Label` drew.
`%EventEffect` is still the first part's `Label`.

`YearEventText` gained `squeeze_changes` (one figure a squeeze line),
`strip_parts()` and `strip_changes()`. They are read from the year's record;
nothing is worked out that the simulation had not decided. `strip_effect()`
and `strip_change()` stay for the final board's year column.
`text_under_headline()` and `full_text()` are no longer used by a screen.

**Checked.** Rendered against main at years 1, 5 and 6 and compared by
script: on the Market tab and the strip only the letters' colors differ. At
year 6, where the strip's line is cut and both effects fell, the strip is
pixel-identical. The look lock's record changed in 66 lines: 60 are the
strip's line becoming a row with its part inside it, at the same place and
size on every tab, and 6 are the style names on the two Market tab labels
and the panel's text.

**Not checked on screen:** a squeeze that holds; the base game's news panel;
a strip line of three effects cut in its middle part.

**What this rules out:** joining several effects into one `Label`; a color
for a news line that is not one of these; "holds" in a fixed color.

### D399 - Four tooltips reworded to match the screens

**Date:** 2026-12-11. **Asked for by:** the owner, shown each tooltip as it
stood. The words are the owner's, or a suggestion the owner picked and
edited.

| Tooltip | Was | Is |
|---|---|---|
| Multiple, in WHY THE PRICE MOVED (`TermTips.LEDGER_MULTIPLE`) | "sentiment, interest rates, the company's regime, ..." | "momentum, BERRY BONDS' rate, the company's regime, ..." |
| Momentum, in the year in review (`TermTips.SENTIMENT`) | ended "up after a rise, down after a fall." | unchanged (see the correction below) |
| DIV heading on the Exchange (`TermTips.DIVIDEND`) | "Dividend: dollars paid for every share you hold, at the end of the year." | "Dividend: dollars paid per share at the end of last year. For BERRY BONDS, what it pays at the end of this year." |
| BERRY BONDS, on the Market tab (`TermTips.RISK_FREE`) | ended "Compare a company's earnings yield with it." | that sentence removed |

**Why.**

- *Multiple.* "Interest" everywhere else in the game is what a player pays
  on a loan or on margin, and "sentiment" is what the screens call momentum
  (D344). The market tide (D387) is not named to a player; BERRY BONDS' rate
  is the one place they see it (D389), so that is the name it takes.
- *Momentum.* Unchanged. See the correction below.
- *DIV.* The old sentence did not say which year. A company's figure is what
  it paid at the end of last year; the bond's is what it pays at the end of
  this one (`MarketReadouts.dividend_shown`). Before any year has run, a
  company's is what it would pay on its opening figures; the tooltip does
  not say so.
- *BERRY BONDS.* The owner's choice.

**Also settled, with nothing changed.** The DIV column is 5 characters wide.
Over 300 seeded matches of 20 years (120,000 dividends) the largest paid was
31.3, four characters, and none reached 100.0, so the column is not at risk.
"Biggest dividend cut" shows a cut of 0.1 only in a year when no company cut
by more; the owner sees nothing wrong in that.

**Checked.** Each tooltip rendered in the real game by the shot tool's
`tip_*` frames, before and after. The tool cannot hover, so it draws the
control's own tooltip text in the Theme's tooltip style. By script only the
tooltips' words differ; the look lock has no difference.

**What this rules out:** "interest rates" or "sentiment" in text a player
reads about the market.

**Correction, the same day.** As first committed, the Momentum tooltip gained
a sentence: "BERRY BONDS' rate moves P/Es more. P/Es are higher when the rate
is low and lower when it is high." It was suggested to the owner, not asked
for, and it is wrong: the rate moves nothing. The market tide (D387) lifts
every multiple and lowers the bond's rate (D389), so the two move together
and neither causes the other. The owner had it removed. **Rule for a
successor:** a tooltip explains the figure it sits on. Do not name the bond's
rate as a cause of anything, and do not use it as a player-facing name for the
tide in a sentence about what moves prices.

What momentum does, for the record, since the question came up: it moves a
multiple by at most 0.4 (`SENTIMENT_GAIN` 0.02 on at most 20) and leans each
industry's roll by at most 2 points (`IndustryState.SENTIMENT_TILT`). It is
weak on purpose: D387 measured a stronger sentiment and rejected it, because
a player could time it.

### D400 - The EARNINGS line shows the expected figure; DISTRESS says what it costs

**Date:** 2026-12-11. **Asked for by:** the owner, who chose the words.

| What | Was | Is |
|---|---|---|
| EARNINGS line (`ReportWriter.earnings_sentence`) | "BoobTube's revenue fell 50%, far worse than expected. ..." | "BoobTube's revenue fell 50%, far worse than expected (-25%). ..." |
| Its last sentence for a company in DISTRESS | "The company is in distress." | "The company is in distress and losing revenue." |
| Regime label's tooltip, for a company in DISTRESS (`TermTips.regime`) | `TermTips.REGIME` | that, then "In distress a company loses revenue every year, worth 3 dollars of its share price. A company can recover and get out of distress." |

**The expected figure.** The line said "than expected" and never said what
was expected. The figure in brackets is `NewsSelector.expected_growth`, the
same number the phrase is chosen from, as a signed whole percent
(`ReportWriter.signed_percent`: "+5%", "-25%", "0%"). It is on all five
phrases, "as expected" included, so the line always has one shape; there the
two figures are close and seldom equal ("rose 11%, as expected (+9%)"). The
owner's choice.

**This is simulation code, changed in a screens-only piece of work,** with
the owner's leave for this one sentence. Only the words changed:
`earnings_sentence` takes the expected growth as a fifth argument, which
`NewsSelector._write_earnings` had already worked out. No rule, roll or band
changed. The sentence is written when the year resolves and sent to clients
as text, so a match saved before this change keeps its old lines.

**DISTRESS.** Nothing on screen said what DISTRESS does (D384: a year in it
costs revenue worth `RegimeRules.DISTRESS_LOSS` dollars of the share price).
The tooltip reads the 3 from the rule. A failed company has no regime label
and gets no DISTRESS lines. The tooltip does not say that a company at a
price of 3 or under fails; the owner left that out.

**What it does to the page.** The EARNINGS line is longer and wraps to a
second line for a long name or the DISTRESS sentence. Everything under it on
the Company page then sits 15 pixels lower; the page scrolls, so nothing is
cut. Measured at years 3, 6 and 9 of the shot tool's match.

**What this rules out:** a "than expected" with no figure beside it.

### D401 - The market index crashes and surges at 25%

**Date:** 2026-12-12. **Decided by:** the owner, from a measured table of
tide sizes and cut-offs.

**The problem.** Market news is chosen by the band the year's index move
falls in (`NewsSelector.move_band`, CRASH at -15% or below, SURGE at +15% or
above). The market tide (D387) moves every company the same way, so the index
moves about twice as far a year as before it (average move 8.9% with no tide,
15.6% with it). Crash or surge market news came up in 44 years in 100, where it
had been 17. The owner found that unacceptable.

**The decision.** The market index has its own CRASH and SURGE edges, -25%
and +25% (`NewsSelector.MARKET_CRASH_AT`, `MARKET_SURGE_AT`,
`market_move_band`). DOWN, FLAT and UP keep the edges at -3 and +3. Read by:

- market news (`MarketNewsRules.draw`);
- the index's mark in the HOLDINGS side panel (`SideHoldingRow.mark_band`),
  so a player holding the index never sees the large "crash" triangle in a
  year whose market news is an ordinary fall.

A company's price, an industry's performance and every movement condition
keep 15%. Movement conditions read only companies and industries, never the
index, so they are untouched.

**Measured** (`tools/market_audit.gd` and `tools/balance_report.gd`, 1,000
matches of 10 years, even market news). Crash or surge years in 100, cut-offs
at 15% throughout, by the tide's yearly swing: 0 (no tide) 16.9, 20 22.8,
25 26.3, 30 30.1, 35 33.9, 50 (the game) 43.9. With the game's tide and the
index at 25%: 6.8 crash + 12.3 surge = 19.1.

**Why two edges and not a smaller tide.** Shrinking the tide brings crash and
surge news down only as fast as it takes away what the tide was built for.
Years in which three-quarters of companies move the same way, in 100: 11.7
with no tide, 18.8 at a swing of 25, 34.9 at 50. The index moves far exactly
when companies move together, so at one edge of 15% there is no tide size
with both. This decision keeps the tide as built (D387).

**Why not one higher edge for everything.** One company moves far more than
the average of 18. At 25% a company crash would fall from 33 company-years in
100 to 24, a change to company news nobody asked for.

**What it does not change.** Prices. Bankruptcies (0.73 a match with no tide,
1.08 with it) and margin wipe-outs (TREND, the balance tool's margin model:
2.8 to 8.4 matches in 100) stay as the tide made them.

**What it changes in a match.** Crash market lines add -10 or -20 dollars to
their targets and down lines -5; surge lines +15 and up lines +10. Fewer
crash and surge years means smaller news hits in those years, so a seeded
match plays differently from before.

**For whoever writes news.** A market news line ticked CRASH or SURGE in the
News Flow tab now fits a year the index moved 25% or more; company news,
industry headlines and movement conditions still mean 15%.

**What it rules out.** Reading market news or the index's mark with
`move_band`. Moving the market edges without measuring how often each band
comes up (the cut-off table in `tools/market_audit.gd`).

**Tests.** `test_news.gd` (`test_market_move_bands_crash_and_surge_at_25`,
`test_market_news_reads_a_fall_of_20_as_down`), `test_table_layout.gd`
(`test_the_index_mark_follows_the_market_bands`), and the market news checks
in `test_news.gd` and `test_earnings_year_resolver.gd` reading the market's
bands. The look lock record (`tests/fixtures/look_lock.txt`) lost four lines
for the Company tab's lower half: its height now differs between the lock's
two matches because they draw different news, so the lock drops it as
content (D390). No layout changed.

**The StalkleHeads golden record is re-pinned** (`test_stalkleheads_golden.gd`,
same seed). The first difference from the record before: one year in which
the index rose between 15% and 25% is now UP for market news, so the
scratch line `golden_rally` (UP only) is drawn there in place of
`golden_lift`; everything after that year follows from the different news.

### D402 - The look lock reads its own fixed copy of the news

**Changed by D404 (2026-12-12):** the copy is now `tests/fixtures/look_lock_content/news/`, made by `tools/look_lock_content_snapshot.gd`, beside copies of the companies and the traders.

**Date:** 2026-12-12. **Asked for by:** the owner ("pin the news for the look
lock"), after the lock failed on main for a news commit made from a phone.

**The fault.** The look lock (D390) reads two matches and keeps only the
lines both give, on the idea that what news decides differs between the two
and drops out. That holds only when the two happen to differ. Where both
draw a headline with a body, or both whispers wrap to three lines, the line
is recorded. News is drawn by position in its pool
(`eligible[rng.randi_range(0, eligible.size() - 1)]`,
`MarketNewsRules.draw` and `NewsSelector._draw`), so one more line in a pool
changes the headline each match draws, and with it which controls show
(`NewsPanel`'s body, rule and effect; the Market tab's event text and effect)
and how tall text runs. Commit `6e77e76` added five market news lines and
the lock failed with 16 differences, none of them a change to the look.
With those five lines taken out it passed. `947f86d` (D401) had already had
to drop four Company tab lines from the record for the same reason.

**Decision.** The lock plays its matches on a copy of the news books kept in
`tests/fixtures/look_lock_news/`, not on `src/data/news/`. Everything else
(companies, traders, chat, the Theme, every screen) is the game's own.

- The copy is made by `tools/look_lock_news_snapshot.gd`. It copies every
  book as it is and gives each a new resource uid, since two files with one
  uid make Godot load the wrong one.
- The lock does not read the retired-ids list: an id retired later would
  make the copy fail to load without any change to the look.
- If the copy stops loading (a company it names renamed or removed, a news
  field changed), the lock fails and says so. Refresh the copy with the
  tool, rewrite the record, and commit both. Refreshing is never a way to
  make a failing lock pass.

**What this keeps.** Every check D390 made: each control's style, place,
width and height, and the words and color of headings and buttons. Checked:
with a heading's style changed, the lock failed and listed that heading.

**What it still trips on.** A change to how news is chosen (bands, chains,
the draw), since that changes which line of the copy each match draws. Such
a change is a rule change and is reviewed as one.

**What this rules out.** Rewriting the look lock's record for a commit that
only adds or edits news.

**Checked.** The record was rewritten once, on the copy taken today: 16
lines, the same 16 the failure on main listed. Then, in a scratch copy of
the project with the shipped news changed (`6e77e76`'s five lines removed,
one headline made much longer), the lock passed; the same scratch copy with
the lock pointed back at `src/data/news/` failed with 16 differences.

### D403 - BERRY BONDS has a Company page of its own

**Date:** 2026-12-12. **Asked for by:** the owner, who approved a mockup
rendered in the real game ("Yes, build it").

**The problem.** The bond's page on the Company tab showed an empty EARNINGS
table and an empty "why the price moved", and nothing about its rate. Since
D389 the rate moves with the market tide, and it is the one place a player
sees the tide.

**What the page shows now.**

| Where | A company has | The bond has |
|---|---|---|
| Buttons | TABLE and five charts | TABLE and RATE |
| Grid | EARNINGS, seven lines, five years | BERRY BONDS, two lines (Rate, Paid/share), the last five years it paid |
| Chart | the chosen chart over the match | RATE: the rate as one line, a point for every year played |
| Beside it | WHY THE PRICE MOVED, the ledger | THE RATE: Last year, This year, Change, then "It is lower when the market is high and higher when the market is low." |
| Under it | the yield line, NEWS | neither |

**Why this shape.** The owner first asked for "a simple graph of the interest
rate", and later agreed to a table. Both are there, behind the buttons a
company's page already has, so nothing new was drawn: the grid is the
earnings grid, the chart is `DrawnChart.show_lines`, the three lines beside
it are the ledger's own striped lines (`LedgerWidget.show_rate`). The
sentence is the BERRY BONDS tooltip's (`TermTips.RISK_FREE`, D397, D399).

**Details a successor would otherwise trip on.**

- Year 0 paid nothing, so it has no column and no point. Before year 1 the
  grid has no year columns, "Last year" and "Change" are blank, and RATE says
  charts start once a year has been played.
- "This year" is the rate for the year now open
  (`MarketReadouts.risk_free_percent`), which is what the Market tab shows.
  The grid holds only years already paid.
- Rate and Paid/share are always the same number, because a bond share is
  always 100 dollars. The owner was told and kept both.
- The grid keeps the chart's height on this page, so choosing RATE moves
  nothing below. It leaves empty space under the two lines.
- RATE is the last member of `CompanyTab.View`. A view the page does not
  offer reads as TABLE (`_view_in_use`): stepping from a company on PRICE to
  the bond shows the bond's table, and stepping back shows PRICE again.
- The chart is unchanged: its scale starts at the lowest rate, and its scale
  figures carry no percent sign.
- `MarketReadouts.bond_rate_percent_in` is new: the rate paid in a year, from
  that year's record. It reads; it decides nothing.
- The test `test_the_bond_has_no_chart_buttons` (D188's rule) is replaced by
  four tests of this page.

**Not done.** The index fund's page still shows the empty table and ledger;
it is to be designed next. The look lock does not record the bond's page, so
it reported no difference; nothing was added to it.

**What this rules out:** an empty table or an empty ledger on the bond's page.

### D404 - The look lock's fixed copy takes in the companies and the traders

**Date:** 2026-12-12. **Asked for by:** the owner ("pin the chat and company
descriptions too if changing those would ever break the look lock").

**Tried first, one change at a time,** on a scratch copy of the project,
against the lock as D402 left it:

- every company description made longer: the lock failed, the Company tab's
  description 57 pixels tall became 87;
- every company description cut to one word: failed, 57 became 12;
- every desk trader's trade chatter (`chatter_bought` and the rest, in
  `src/data/traders/`) made longer: failed, 25 differences, the Company
  tab's activity list;
- every line of the traders' chat replies (`src/data/chat/`) made longer or
  shorter: passed. The lock never opens a conversation.

Both of the lock's matches open the same company on the Company tab, so its
description's length and the chatter under it are recorded.

**Decision.** The fixed copy moves to `tests/fixtures/look_lock_content/`
and holds three folders: `news` (D402), `companies` and `traders`.
`tools/look_lock_content_snapshot.gd` makes it, replacing
`tools/look_lock_news_snapshot.gd`. The chat replies are not copied. The
base game's stalk descriptions (`src/data/stalks/`) are not copied either:
they show only in a panel the lock does not open, and changing them did not
trip it.

Copying whole company and trader files, not only their words, also keeps a
change to a company's figures or a trader's habits from moving what the
lock's matches show. The lock checks the look, not the market.

**Checked.** The news in the new copy is D402's copy, unchanged, so the
record did not change. With the shipped content changed in a scratch copy
(descriptions longer, descriptions shorter, chatter longer, chatter shorter,
and descriptions, chatter and news all at once) the lock passed every time.

**What this rules out.** Rewriting the look lock's record for a commit that
only edits a company description or a trader's chatter.

### D405 - A failed company's page says so and stops at the year it failed

**Date:** 2026-12-12. **Asked for by:** the owner, point by point, after
seeing the page as it was; then approved from a mockup rendered in the real
game ("Yes, build it").

**The problem.** A company fails when its price reaches 0 or when a year in
DISTRESS takes the last of its revenue (`CompanyState.is_worthless`). The
second is common: most matches of ten years have one. Its Company page then:

- said nowhere that it had failed;
- read "3 -> -10, -433%" in "why the price moved", Total -13, for a price
  that went from 3 to 0;
- wrote an ordinary EARNINGS sentence ("revenue fell 100%, as expected
  (-100%). The company is in distress and losing revenue.");
- gained a column of zeros in its table every later year, with an empty
  ledger;
- still drew BUY and SELL.

**What it does now.**

1. **The name reads "Mafia HUD Scam - BANKRUPT", in red.** The red is the
   Theme's `DangerHeading`, which already existed (the wipe-out panel's
   heading): the same font and size as the green `SubHeading` the name
   otherwise has. No look was added. The words are the owner's.
2. **The ledger of the year a company fails ends at 0.** A share price cannot
   be negative. The ledger is written before the bankruptcy step, on a price
   that can be below 0; the step now closes it (`PriceLedger.close_at_zero`).
   The lines are walked in the table's order and each takes off only what was
   left of the price: 3 dollars, -3 of earnings and a -10 event read -3 and
   nothing. A line that adds after 0 was reached is counted from 0. The lines
   still sum to the move (property P1).
3. **The EARNINGS line reads "Mafia HUD Scam has gone bankrupt."**
   (`ReportWriter.bankrupt_sentence`). The words are the owner's.
4. **The page stops at the year the company failed.** The table's five
   years end there, the charts end there, and the ledger is that year's, in
   every later year. `MarketReadouts.failed_in_year` finds the year in the
   match's history; `company_history` and `history_years` take the year to
   end at.
5. **The trade box is gone** from a failed company's page. "HELD" stays, and
   the line keeps the trade box's height, so nothing below it moves.

**Details a successor would otherwise trip on.**

- **The event line can read nothing while the bar at the top of the screen
  says the event was -10.** Both are true: the event was -10, and there was
  nothing left for it to take. The year's `StalkYearChange` still records the
  event and the move as they were worked out; only the ledger is closed.
- **A company with no revenue fails whatever its price**, so the walk can end
  above 0 (a squeeze or a good event holding the price up). What is left then
  comes off the Earnings line, because the business is what went. This case
  is covered by a unit test on the ledger; it was not looked for in played
  matches.
- `NewsSelector.company_move_percent` reads a ledger that ends at or below 0
  as -100%. A company that failed with its price held above 0 now reads -100%
  too, which is what that function's comment always said.
- The record of the failure year still shows a margin (the company's last
  margin on no revenue), "Earnings yield --" still shows, and the NEWS
  section is absent in the years after, as before. The owner saw these and
  asked for nothing.
- The test that quoted the old EARNINGS sentence for every company
  (`test_every_company_gets_an_earnings_report_naming_its_numbers`) now
  expects the bankrupt sentence for a company that failed that year.
- `tools/stalkleheads_shot.gd` takes `--seed N`. Seed 708 with `--company
  MAFIA` is a no-revenue failure in year 6; seed 713 with `--company MONO`
  is a price failure in year 5.

**Not done.** The Exchange board, the company list and the side panels show
a failed company as they did. The bar under the screen still says
"Bankrupt:" for the one year.

**What this rules out:** a negative price anywhere on a failed company's
page; a failed company's table growing after it failed; trading controls on
a company that cannot be traded.

### D406 - My Mutuals and Me Inc. has a Company page of its own

**Date:** 2026-12-12. **Asked for by:** the owner, who approved a second
mockup rendered in the real game ("Yes, build it"), after asking for the list
of companies to be added to the first and for tickers in place of names.

**The problem.** The index fund's page on the Company tab showed an empty
EARNINGS table and an empty "why the price moved", as the bond's did before
D403. The design (stalkleheads-design.md §3.9) always meant the fund to have
a holdings sheet in place of an earnings report.

**What the page shows now.** It is built as the bond's page is (D403), from
the same parts.

| Where | The fund has |
|---|---|
| Buttons | TABLE and PRICE |
| Grid | MY MUTUALS, three lines (Price, Change, Dividend), the last five years |
| Chart | PRICE: the fund's price as one line, a point for every year from year 0 |
| Beside it | THE PRICE: Last year, This year, Change, then "It moves with the total value of every company on the exchange." |
| Under it | COMPANIES IN THE FUND: SYM, SHARE, PRICE, one line per living company |

**Details a successor would otherwise trip on.**

- **SHARE is a company's value out of every living company's**: price times
  shares outstanding (`MarketReadouts.fund_holdings`). These are the weights
  `EarningsYearResolver.index_move_percent` moves the index by (D383). The
  largest is first. A failed company leaves the list.
- **Tickers, not names**, at the owner's word. The column is SYM, 6
  characters, as in the company list. The full name is the ticker's tooltip.
- The list has no sorting, and it is longer than the screen with eighteen
  companies; the page scrolls. It is 26 characters wide while its dividing
  rules run the page's width.
- The grid's heading is "MY MUTUALS": the full name does not fit the first
  column. The owner saw it and kept it.
- Year 0 has a price and no change or dividend.
- **PRICE is the line the Market tab draws** as INDEX, BY YEAR
  (`MarketReadouts.index_levels`, whole dollars here). Like that chart it is
  not adjusted for a split of the fund's own price, so a split year reads as
  a fall on it. The grid marks such a year `^split` under its column, as a
  company's table does (D188): the price halved while Change is the move
  before the split.
- "Change" beside the grid is the year's index move in percent; the grid's
  Change line is the same figure by year.
- A view a page does not offer reads as TABLE (`CompanyTab._page_has`): the
  bond has TABLE and RATE, the fund TABLE and PRICE, a company everything but
  RATE. Stepping from a company on PRICE to the fund shows the fund's PRICE
  line.
- The words on the page that are not the game's existing headings were
  written for the mockup and accepted with it: "MY MUTUALS", "THE PRICE",
  "Price", "Change", "Dividend", "COMPANIES IN THE FUND", "SHARE", the
  sentence, and the SHARE tooltip.

**Not done.** NPC ACTIVITY is empty on the fund's page, as it was. No year in
which the fund's price split was looked at in a played match.

**What this rules out:** an empty table or an empty ledger on the fund's
page.

### D407 - NPC ACTIVITY is shown on the fund's page and the bond's

**Date:** 2026-12-12. **Asked for by:** the owner, who asked whether the empty
NPC ACTIVITY on the My Mutuals page should be removed and whether NPCs ever
buy the fund, then approved a mockup rendered in the real game ("Yes, build
it").

**The problem.** NPC traders do trade both. A trader with the INDEXER
strategy buys My Mutuals and Me Inc. and nothing else; a PANIC trader buys
BERRY BONDS in a bear year (`NpcDesk.target_for`). The Company tab filled NPC
ACTIVITY only when the page showed a company, so on those two pages the
heading stood over nothing, not even "None".

**What changed.** `CompanyTab._show_activity` asks
`MarketReadouts.desk_activity` about whatever the page shows. The table is
the one a company's page has, unchanged: TRADER, LAST YEAR, NOW, each
trader's chatter under its line, sorting by heading. With nobody to name it
says "None": before the first year, and on the bond's page after a bull
year. No game rule changed, and no reader was added.

**Short interest stays a company's.** The line under the table is not
written for the fund or the bond: NPC short sellers only pick companies.

**What this rules out:** removing NPC ACTIVITY from the fund's page or the
bond's because it looked empty. It was empty by omission.

### D408 - COMPANIES IN THE FUND sorts by a clicked heading

**Date:** 2026-12-12. **Asked for by:** the owner ("add sorting to the company
list"), who approved a mockup rendered in the real game.

**The problem.** The list on the index fund's page (D406) was the one table
of its kind whose headings did nothing. NPC ACTIVITY on the same page, the
DESK, INDUSTRIES and the company list all sort by a clicked heading (D371).

**What changed.** All three headings, SYM, SHARE and PRICE, are sortable,
built as NPC ACTIVITY's are: `CellRow.set_cell_sortable`, a `TableSort` kept
by the Company tab, `show_sort` for the mark. A first click on SYM sorts A to
Z; a first click on SHARE or PRICE puts the largest first; the same heading
again reverses it.

**It opens sorted by SHARE, largest first, with SHARE marked.** That is the
order D406 gave it; the mark is new and says so. There is no unsorted state
to return to, so a third click reverses again.

**Tooltips.** Each heading's tooltip ends "Click to sort.", the kit's own
line. SYM takes the company list's SYM tooltip (`TermTips.SYM`). PRICE had
none and has only that line. No words were written for this.

**Presentation only.** The sort lives in the node and is not kept between
matches or sent to anybody.

**What this rules out:** a table of figures on these screens whose headings
do not sort.

### D409 - The fund's page in a year its price splits

**Date:** 2026-12-12. **Asked for by:** the owner, who asked how price charts
normally draw a split, then approved a mockup rendered in the real game
("Yes, build it").

**The problem.** My Mutuals and Me Inc. splits above 300 like a company.
In the year it did (seed 705, year 5: 224 to 310, +38%, split to 155) its
page (D406) read wrongly in two places. THE PRICE said Last year 224, This
year 155, Change +38% in green: a lower price beside a rise. The PRICE chart
drew the split as a fall from 224 to 155.

**What changed.**

- **THE PRICE, in a split year, shows the price before the split** beside
  "This year" (310): the figure the change is measured to
  (`MarketReadouts.fund_price_before_split`). A company's WHY THE PRICE
  MOVED already does this: its heading reads 280 -> 325 in a year the board
  then halves to 163. The grid still shows the board's price, 155, with
  `^split` under the year (D406, D188). A year on, "Last year" is the
  board's 155.
- **The PRICE chart is adjusted for the fund's own splits**
  (`MarketReadouts.fund_prices_adjusted`), as a company's PRICE chart is
  (D188): every year before a split reads half, so the split year is drawn
  as the rise it was. Each point's tooltip still gives the board's price for
  its year, and the split year's adds "Split this year". The button's
  tooltip ends "Adjusted for splits." Both are the company chart's words.

**This supersedes one line of D406**, which said the fund's PRICE chart is
the line the Market tab draws and is not adjusted. **The Market tab's INDEX,
BY YEAR line is unchanged** and still draws a fund split as a fall, so after
a split the two lines differ. The owner was told and has not asked for the
Market tab's line to change.

**The page reads the board's price, not the index level** (found by the
test written for this). D406 showed `int()` of the unrounded index level. A
split halves the board's price rounding up and the level exactly, so in a
split year the grid could say 168 beside a BUY price of 169.
`MarketReadouts.fund_prices` gives the recorded board price of each year, and
the grid, THE PRICE and the chart use it. In a year without a split the two
are the same number.

**Known.** An adjusted price can be a half dollar (99 halved), and the
chart's axis then reads 49.5. A match with two fund splits was not looked
at; the unit test covers the arithmetic for any number.

**Game rules.** None changed. Three readers were added to
`src/sim/market_readouts.gd`.

**What this rules out:** showing the post-split price beside a change
measured to the pre-split one, and drawing a split as a fall on the fund's
own chart.

### D410 - The market index never splits; only the fund does

**Date:** 2026-12-12. **Asked for by:** the owner, on seeing the Market tab's
INDEX, BY YEAR fall in a year My Mutuals and Me Inc. split: "I assume the
'index, by year' would be something like the s&p 500. The mutuals index is
like SPY. SPY can split, but the s&p 500 index just keeps going up."

**The fault.** D157 kept one number and used it as two things: the market
index the Market tab shows, and My Mutuals and Me Inc.'s exact price before
rounding. When the fund splits above 300 that number is halved. That is right
for a fund's price and wrong for an index. In the match of seed 705 the index
went from 224 to 310 in year 5 and the Market tab then showed 155 and drew a
fall.

**Decided.** There are two things with two names.

- **The market index** never splits. It starts at the fund's starting price
  and moves each year by the index move, and nothing else ever changes it.
- **The fund**, My Mutuals and Me Inc., is a stalk that tracks the index. Its
  price is the index until it first splits; after one split it is half the
  index, after two a quarter.

**How it is built.** The match still stores one number, the fund's level.
`MarketReadouts.market_index_levels` gives the index for every year: the
fund's level times 2 for each split of the fund up to that year. A split
halves the level exactly, so this is exactly the number a level that was never
halved would hold; it is not an estimate. The Market tab's Index level line
(the level and its change in dollars) and INDEX, BY YEAR read it. The fund's
own page (D406, D409) shows the fund's price and is unchanged.

**Why not store two numbers.** Nothing in the rules reads the level as "the
market": the yearly index move is worked out from the companies' total value
(D383), and the level's only job in the rules is to carry the fund's price to
next year. A second stored number would add a field to the match and to the
multiplayer snapshot for no figure a player could see differently. If a rule
ever needs the index while a year is being resolved, where the history the
reader uses is not yet written, that is the time to store it.

**What changes on screen.** Only in a match where the fund has split, and only
on the Market tab: Index level (155 became 310 in the example; the +86 beside
it now agrees with it) and INDEX, BY YEAR. A match with no fund split is
pixel-identical to before.

**The tooltip on Index level** said "My Mutuals and Me Inc.: the whole market
as one number." After a fund split those are two numbers, so the owner asked
for it to be made accurate. It now reads: "The whole market as one number."
then the unchanged line on how it moves, then "It never splits. My Mutuals
and Me Inc. follows the index, and its price can split." (The words "the
index" in place of "it" are the owner's, given later the same day.)

**What this rules out:** reading the fund's stored level as the market index.
`tests/unit/test_conventions.gd` fails if a file other than the five that
keep the level reads it. It supersedes D157's line "Splits: above 300, like a
company ... and the level halves" as a description of the index; that line
describes the fund.

### D411 - The stored level is named for the fund

**Date:** 2026-12-12. **Asked for by:** the owner, after D410, so that the
name cannot mislead the next person.

`EarningsMarket.index_level` is now `fund_level`,
`EarningsYearResult.index_level_after` is `fund_level_after`, and
`MarketReadouts.index_levels` is `fund_levels`. Each carries a comment saying
it is the fund's price, that it halves on a split, and where the index is.

**Why it is safe.** The multiplayer snapshot sends the market's numbers by
position, not by name (`src/net/market_sync.gd`), and the game writes no
match to disk, so no stored or sent data names the field. `tools/wire_report.gd`
prints it under the new name.

**Left as they are.** `EarningsMarket.INDEX_ID` (the fund's row id, `&"index"`,
which is content and sent over the wire) and `index_move_percent` (which
really is the index's move). Decisions before this one still say
`index_level`; they are history and were not rewritten.

### D412 - A short squeeze is counted in the ledger's "This event" line

**Date:** 2026-12-12. **Asked for by:** the owner: "WHY THE PRICE MOVED does
not add up to Total in a squeeze year. This should be fixed."

**The fault.** `PriceLedger` has ten parts, and `squeeze` is one (D213). The
Company tab prints six lines and a Total. Total counted the squeeze; no line
did. In a year a squeeze fired, held or came off, the six lines missed Total
by the squeeze's part. Measured on seed 713, My Pillow: year 5 read +3, -3,
+11 and -4 over a Total of +91 (the squeeze was +84), and year 6 added to +19
over a Total of -65.

**The fix.** The "This event" line is now `PriceLedger.event_total()`: this
year's event and the squeeze's change together. The six lines add up to Total
in every year. The line's tooltip says a squeeze is counted there.

**Why this line.** THIS YEAR'S NEWS already reports a squeeze as an item of
the year, beside the event. Three ways were rendered in the real game and the
owner picked this one:

- A line of its own, always shown: the ledger grew one row and Total was cut
  at the bottom of the page in every match.
- A line of its own, shown only in a squeeze year: Total was cut in those
  years, and the ledger changed height between years, which D125 rules out.
- Counted in "This event": nothing moves on the page in any match.

**What it costs.** A company with both an event and a squeeze in one year
shows them as one figure. THIS YEAR'S NEWS still lists them apart.

**What did not change.** `PriceLedger` keeps `squeeze` as its own part, as
D213 and D220 describe; "the ledger's own squeeze line" in those decisions is
that part, not a line on screen. No rule changed. A match with no squeeze
looks exactly as it did.

### D413 - The settings menu's words for fullscreen, the CRT and the news

**Date:** 2026-12-13. **Asked for by:** the owner, who gave every word.

Three texts on the settings panel (`src/ui/widgets/settings_panel.tscn`),
which the title screen's SETTINGS tab and the escape menu both show:

- The note under the rows was "Kept between sessions. Resolution applies in a
  window; fullscreen uses the whole screen." It is now "Resolution is for
  windowed mode only. Fullscreen uses your screen's current resolution." The
  owner does not want a semicolon in a line like this. (A longer wording, also
  the owner's, stood for one commit and made the escape menu a line taller.)
- The CRT box was "Scanlines and curved glass". It is now "Enable or disable
  the CRT screen shader".
- The News box was "Show the year's news". It is now "Show the year's news
  pop-up".

**What it moves.** The note is two lines in both menus, as it was. In the
escape menu the CRT caption is longer, so the menu's box is wider. Nothing
else moves.

**What it drops.** The note no longer says the settings are kept between
sessions. They still are.

`tools/settings_shot.gd` gained `-- --tab=pause`, which starts a solo match
and opens the escape menu's settings, because no shot tool reached them.

### D414 - Financial terms are defined from the SEC's investor glossary

**Date:** 2026-12-13. **Asked for by:** the owner, who wants a glossary of
financial terms for players, opened from the escape menu, with definitions as
near official as can be had and free to use.

**Decision.** `docs/glossary.md` has a "Financial terms" section: every word
of real finance the game shows a player, with a standard definition and then
what it is in the game. Where the glossary of Investor.gov (the United States
Securities and Exchange Commission's investor education site) has the term,
its definition is quoted word for word and marked (SEC). Where it has none,
the definition is written in plain words and marked (ours).

**Why that source.** It is a regulator's own wording, written for ordinary
investors, and the SEC says its site's content "may be copied or further
distributed by users of the web site without the SEC's permission", asking
only to be named and that its seal and logos not be used. The accounting
bodies' definitions (FASB, AICPA, the IFRS Foundation) are their own
copyrighted publications. Commercial finance sites' definitions are theirs
too.

**Not done.** The in-game glossary itself. It is a new screen and needs
mockups in the real game first. This section is what it would be filled from.

**Not checked.** No lawyer has read the reuse statement, and it was read on
sec.gov, not on Investor.gov.

### D415 - The glossary is a page of the escape menu

**Date:** 2026-12-13. **Asked for by:** the owner: "Mock up the in-game
glossary in the ESC menu. Since this will be a lot of information, I assume it
will open in a new scrolling panel." Approved from the mockup the same day.

**Decision.** The escape menu has a GLOSSARY button under YEAR BY YEAR. It
swaps in a scrolling page with BACK under it. The page lists the 35 terms of
`docs/glossary.md`, "Financial terms" (D414), in its five groups: the term, its
standard definition, then a line starting "In the game:". Under the last term
one line names Investor.gov as the source of the standard definitions.

**How it is built.** Exactly as the YEAR BY YEAR page is (D308): a static
filler, `GlossaryList` in `src/ui/glossary_list.gd`, puts labels into a
`VBoxContainer` inside a `ScrollContainer` of the same size, 480 by 200. No new
Theme style: group headings are `SubHeading` over a `SectionRule`, terms are
plain labels, definitions and game lines are `Faint`, and a `MinorRule` closes
each term. It always opens at its top. Escape steps back to the buttons, as it
does from the other two pages.

**The words.** A definition copied from Investor.gov must not be reworded;
`docs/glossary.md` marks which those are. The "In the game:" lines, the group
headings and the credit line were written for this and are the owner's to
change. The text is held in code, in `GlossaryList.GROUPS`, and repeated from
the document by hand. A term added to one is added to the other.

**Why one credit line and no mark on each term.** The SEC asks to be named as
the source. A mark on every entry would tell a player nothing they need.

**What it rules out, for now.** A glossary on the title screen, jumping to a
group, searching, and a link from a tooltip to its term. None was asked for.

**Not checked.** A real mouse wheel on the page; the page in a multiplayer
match; a screen larger than 1280 by 720.

### D416 - A "?" on glossary terms, and a right-click opens the glossary there

**Superseded in part the same day by D417 and D419:** the drawn "?" was
replaced by Windows' help cursor. The right-click that opens the glossary at
the term stands.

**Date:** 2026-12-13. **Asked for by:** the owner: "If a player hovers over a
'glossary term' in the game, a little '?' appears near their cursor. If they
right click, the glossary opens with that term in view." Approved from a
mockup the same day.

**Decision.** While the pointer is over something whose tooltip has an entry
in the glossary, a "?" in the game's font shows up and to the right of the
pointer. A right-click then opens the pause menu on its glossary page, with
that term as the first line. The tooltip says nothing about it: the owner
chose "for now, just the '?'". The owner chose the game font's "?" over
Windows' own help cursor, which is not pixel art.

**How it is built.** Three small pieces, and no change where tooltips are set.

- `GlossaryLinks` (`src/ui/glossary_links.gd`) is one table: which of
  `TermTips`' texts leads to which glossary heading. 25 texts lead to 20 of
  the 35 terms. Line breaks are ignored, since a tooltip is wrapped before it
  is set.
- `GlossaryPointer` (`src/ui/widgets/glossary_pointer.tscn`) covers the whole
  game and takes no clicks. Each frame it asks Godot which control the pointer
  is over (`Viewport.gui_get_hovered_control`), walks up to the nearest
  tooltip as Godot does, and looks it up. It owns the "?" label and emits
  `term_requested` on a right-click.
- `Main` holds the pointer, and on `term_requested` opens the pause menu and
  calls `PauseMenu.show_glossary_at`.

**Why a watcher, not a signal from each label.** Tooltips are set at over a
hundred places in about thirty files. A signal from each would have to be
carried up through every table, row and tab to `Main`. One watcher needs none
of them changed, and a tooltip added later is linked by one line.

**The right-click is not swallowed.** It goes on to the control under it, which
is what makes Godot put the tooltip away. Nothing linked acts on a right-click
today. If a linked term is ever put where a right-click does something (the
chat and messages lists use it), both will happen.

**The "?" is placed by coordinates,** the one place in the interface that is.
It follows the pointer, which no container can do. It is kept on whole pixels
and inside the screen. It has no box behind it and can sit over other text.

**In a match only.** The glossary is a page of the pause menu, which the title
screen does not have. The "?" can show on the title screen if a linked tooltip
is ever put there; a right-click would do nothing.

**Which tooltip leads to which term** was chosen by the builder, not the
owner, and is the owner's to change: `GlossaryLinks._build`.

**Not checked.** A real mouse: the pictures and tests move the pointer by a
made event or hand the control over directly. The "?" over a scrolling list.
Multiplayer.

### D417 - The "?" after its first play test: a trial, not yet approved

**Superseded the same day by D419:** the owner tried it and rejected it. The
heading fix in the first bullet below stands; the rest is history.

**Date:** 2026-12-13. **Status: a trial.** The owner asked to try it in a
build and said: "Right now I'm not enthusiastic about it." Windows' own help
cursor is the alternative still open. Read this as what is in the code, not
as a settled design.

The owner played D416 and found three faults. What changed, and it replaces
the matching parts of D416:

- **No "?" on a sortable heading.** A sortable heading's tooltip is its term's
  text with "Click to sort." after it, and `GlossaryLinks.term_for` matched
  whole tooltips only. It now matches a tooltip that starts with a linked
  text, longest first.
- **The "?" came before the tooltip.** It now shows only while a tooltip is
  up. Godot has no call for that; `GlossaryPointer` looks for an embedded
  window styled `TooltipPanel`. A right-click still works before it shows.
- **The "?" was up and to the right of the pointer.** It now sits just right
  of the arrow, its foot on the tooltip's top edge. The arrow is Windows' and
  does not grow with the game, so its width (12 screen pixels, the standard
  arrow) is divided by how much the picture is enlarged.

**Added by the builder, not asked for:** the "?" is in a small box in the
tooltip's own style (`TooltipPanel`, `TooltipLabel`). A bare "?" beside the
arrow lands on whatever text is there and cannot be read.

**Known limits.** The box covers what is right of the pointer. A larger
pointer set in Windows overlaps it.

**If the help cursor is chosen instead:** a control shows one cursor, so the
sortable headings would lose their pointing hand while they show it.

### D418 - Every glossary heading is a word the game shows

**Superseded in part the same day by D428:** the four renamed headings are the
standard terms again, and D428's rule replaces the one below. The four
removals stand.

**Date:** 2026-12-13. **Asked for by:** the owner, on playing the glossary:
"Why is there an entry for 'risk-free rate'? Is that term used in the game any
more? ... Did you make sure all the terms in the glossary are actually used in
the game?" It had not been checked. Checked then, against every string in
`src/ui` and `src/data`: nine of the 35 headings were words the game never
shows a player.

**Decision** (the builder's recommendation, which the owner took):

- **Removed:** Risk-free rate, Portfolio, Principal, Compound interest. The
  game shows nothing by those names.
- **Renamed to the game's own word,** with the standard term first in the
  definition: Ticker to SYM, Stock market to Exchange, Market capitalization
  to Total worth, Shares outstanding to Shares (a company's).
- **Kept:** Stock. The game says stalk; the entry is where it says a stalk is
  a share of a company, which the owner asked for by name.

31 terms remain. The Bond entry gained the line about its rate moving against
the market, and Interest the line about a loan's interest compounding, so
nothing a removed entry said about the game was lost. The BERRY BONDS rate
tooltip now leads to Bond; the tooltip that led to Portfolio leads nowhere.
24 tooltips lead to 19 terms.

**"Shares (a company's)" is not the word approved.** The recommendation said
"Shares". There is already an entry "Share", and the two side by side read as
one entry twice. The owner's to change.

**The rule from here:** a heading must be a word a player can find on screen.
No test checks it: the game's text is spread over scenes, scripts and news
files, and a word found in one is not proof a player sees it.

### D419 - A glossary term shows Windows' help cursor, not a drawn "?"

**Superseded the same day by D420, then restored by D423:** Windows' help
cursor is the current design, with sortable headings showing the plain
cursor rather than the pointing hand.

**Date:** 2026-12-13. **Asked for by:** the owner, after trying D417 in a
build: "boxed question mark looks very bad. Why was the box added? Use the
windows cursor".

**Decision.** Over a control whose tooltip leads to a glossary term, the
pointer is the system's help cursor (the arrow with a question mark). There is
no drawn "?" any more. The right-click and the jump to the term are as D416.

**What was tried and dropped, so it is not tried again.**

- A "?" in the game's font up and to the right of the pointer (D416): too far
  from the pointer, and it showed before the tooltip.
- The same beside the arrow: it landed on the heading's own letters and could
  not be read. Not shown to the owner.
- The same in a box in the tooltip's style (D417): readable, and the owner's
  verdict was "looks very bad". The box was the builder's addition to fix the
  line above, not something asked for.

**How.** `GlossaryPointer` sets `mouse_default_cursor_shape` to
`CURSOR_HELP` on the control under the pointer while a term is there, and
puts back what the control had when the pointer leaves or the control goes
away. It then calls `Viewport.update_mouse_cursor_state`, because Godot only
picks a cursor when the mouse moves.

**What it costs, known when chosen.** A control shows one cursor. A sortable
heading with a linked term shows the help cursor and not its pointing hand. A
click on it still sorts, and its tooltip still says "Click to sort."

**The cursor shows at once,** not with the tooltip as D417's "?" did: a cursor
that changed half a second after arriving would read as a fault.

**Checked.** In a real window, with the real pointer moved onto the Exchange's
P/E heading by the shot tool, the window's cursor read as the help cursor.
**Not checked.** By eye, by a person; fullscreen; that the cursor returns to
the hand on a heading with no linked term (NAME, PRICE, CHG) is covered by a
test of the swap, not seen on screen.

### D420 - The "?" is a bare glyph beside the pointer: a trial

**Superseded the same day by D422.**

**Date:** 2026-12-13. **Status: a trial**, built so the owner can judge it in
a build. It replaces D419.

The owner rejected the help cursor (D419): beside headings that have no
glossary entry and so show the pointing hand, the change of cursor read as a
fault. The owner then asked for what had been asked for in the first place
and never shown: "Put the question mark in the correct position without a
box."

**What is built.** A "?" in the game's font, no box, just right of the arrow
with its foot on the tooltip's top edge, shown only while the tooltip is up.
The position and timing are D417's; only the box is gone. A right-click opens
the glossary at the term, as D416.

**Known when built.** The "?" is drawn over whatever is beside the pointer,
which is usually the text being pointed at: on the Exchange's P/E heading it
covers the E.

**The lesson recorded.** The box in D417 was added by the builder to hide that
fault, and the bare version was not shown to the owner first. A fix for a
fault in what was asked for is the owner's to choose.

### D421 - The "?" stays where it appeared

**Superseded the same day by D422:** the owner wanted it to move with the
pointer, smoothly.

**Date:** 2026-12-13. **Asked for by:** the owner, on trying D420: "this looks
much better, but the ? looks very choppy when the mouse moves."

**Cause.** The mark followed the pointer. It can only sit on the game's whole
pixels, each two or three of the monitor's, and it is drawn a frame after the
pointer moved. Windows' arrow moves by single monitor pixels and at once. So
the gap between the two kept changing.

**Decision.** The mark is placed once, when the tooltip appears, and stays
there until the tooltip goes. That is what the tooltip itself does: Godot
leaves it where it opened while the pointer moves over the same text.

**Ruled out:** following more smoothly. The mark cannot be placed between the
game's pixels, and the frame's delay cannot be removed.

### D422 - The game has its own cursors, and the "?" is part of them: a trial

**Superseded the same day by D423, and its code and pictures removed.**

**Date:** 2026-12-13. **Status: a trial with stand-in art.** Asked for by the
owner: "use your examples in the game. Make it so a debug build can switch
between green and white cursors with a button press".

**The problem it answers.** The owner wanted the "?" to move with the pointer,
smoothly (after D420), and did not want it still (D421). A "?" the game draws
beside Windows' cursor cannot do that: it moves in the game's pixels, two or
three of the monitor's at a time, and a frame after the cursor. And Windows
has a help cursor only for the plain pointer, not for the pointing hand the
sortable headings show (D419).

**Decision.** The game hands Windows its own cursor pictures
(`GameCursors`, `src/ui/game_cursors.gd`): the plain pointer, the pointing
hand, and each with a "?". Windows draws them, so they move exactly with the
mouse. Over a glossary term `GlossaryPointer` swaps a control's cursor for the
"?" one that goes with it, and puts it back afterwards. Nothing is drawn by
the game any more.

- **Every cursor in the game changes,** menus included, not only the "?"
  ones: a "?" cursor in the game's style beside Windows' own plain one would
  not match.
- **The pictures are enlarged with the game's picture** by the same whole
  number, so their pixels are the size of the game's.
- **Godot has no "hand with a question mark" shape.** That picture is put on
  the cross shape, which nothing in the game uses. If something ever needs a
  real cross cursor, move it.
- **The cursors are given back on the way out** (`GameCursors.put_back`).
  Without that Godot reports the pictures as leaked every time the game
  closes.

**The art is a stand-in.** The eight files in `assets/sprites/cursors/` were
drawn by the builder as examples and the owner has said the pointer looks
large and crooked. They are there so the approach can be judged in a build.
The owner's own drawings replace them: same file names, and `POINTS` in
`game_cursors.gd` if a picture's point has moved.

**F2 in a debug build** switches between the green set and the white set
(`Stage._input`). It is for choosing; it is not saved and a release build
does not have it.

**Not checked.** The cursors by eye, by anyone. The builder could not read
the cursor from a real window either: the owner was using the mouse at the
time and it overrode the test pointer.

### D423 - The help cursor is Windows' own, and sortable headings lose the hand

**Date:** 2026-12-13. **Asked for by:** the owner: "this should just look like
the player's normal cursor", then yes to the builder's proposal to "switch
back to Windows' cursors, use its help cursor over glossary terms, and remove
the pointing hand from the sortable headings, including that line in
docs/ui-reference.md".

**Decision.**

- Over a control whose tooltip leads to a glossary term, the pointer is
  Windows' help cursor, the arrow with a question mark. A right-click opens
  the glossary at the term (D416).
- A heading that sorts shows the plain cursor, not the pointing hand. It still
  lights under the mouse and its tooltip still says "Click to sort."
- The game supplies no cursor pictures. `GameCursors`, its test and its
  pictures (D422) are removed.

**Why Windows' own.** Only Windows can draw the player's cursor: their size,
color, scheme and display scaling, including the accessibility settings. A
game cannot read it. A picture handed to Windows in its place is a different
cursor, the same size on every screen unless the game scales it, and blind to
those settings.

**Why the hand had to go from headings.** Windows has a help cursor for the
plain pointer only. With the hand on sortable headings, the cursor flipped
between a hand (headings without a term) and the help pointer (headings with
one), which the owner rejected in D419. Windows' own programs keep the plain
pointer on sortable headings; the hand there was an earlier session's choice
(2026-11-22) with no recorded reason. A probe of a real match found the hand
and a glossary term together on sortable headings only: eleven of them.

**The hand stays** on links: company names, the holdings' names, the news
panel, the music equalizer. None has a glossary term.

**What was tried on the way, so it is not tried again.**

| Tried | Why it failed |
|---|---|
| "?" in the game's font, up and right of the pointer (D416) | too far from the pointer, showed before the tooltip |
| The same in a box (D417) | added by the builder unasked; "looks very bad" |
| Windows' help cursor with the hand still on headings (D419) | hand and help pointer flipping |
| Bare "?" beside the pointer (D420) | looked right, but moved in steps: the game's pixels against the monitor's, and a frame late |
| The same, kept still (D421) | the owner wanted it to move |
| The game's own cursor pictures (D422) | not the player's cursor: wrong size, and no good answer for other screens |

**Not checked.** By eye. The builder read the help cursor from a real window
once (D419); the headings' plain cursor is covered by tests only.

### D424 - A clickable row lights under the mouse; the hand is for links only

**Date:** 2026-12-13. **Asked for by:** the owner, who chose "rule A" (the
pointing hand on links only), then from mockups in the real game: "go with
look A. For the company row on exchange, highlight the whole row. Do not add
underlines to the company name on the exchange page".

**Decision.**

- A row that takes a click lights while the mouse is on it: its background
  becomes the fill a sortable heading has under the mouse. Its cursor is the
  plain one.
- This covers the table kit's clickable rows (Industries, the company picker,
  the Desk's short list, trade lines), the Exchange's industry lines, and the
  Exchange's company rows.
- A company row lights whole, but only while the mouse is on its SYM or NAME,
  the two cells a click opens the company from. Over its figures or its trade
  box it does not light, because a click there does not open the company.
- The pointing hand stays on underlined links (`CellRow.set_cell_link`).
- Company names on the Exchange are not underlined.

**Why.** D423 took the hand off sortable headings, so "hand on everything
clickable" could no longer be kept without an exception. Before this, no row
lit under the mouse: the hand was the only sign a row could be clicked, and
it was on some clickable rows and not others (the Exchange's company rows had
none). A row that lights also shows how big the click target is, which a
cursor does not.

**How.** Four Theme type variations, each its rest style with the fill added
and the same padding, so nothing moves: `TableLineHover`, `TableRowHover`,
`CardHover`, `HeaderCardHover`. `CellRow.HOVER_LOOKS` and
`CompanyRow.HOVER_LOOKS` say which rest style takes which. A row keeps what it
wears at rest, so a table that redraws its lines under the mouse leaves the
line lit.

**What does not light, on purpose.** A selected line (it already shows it is
chosen) and a bankrupt company's red row (the fill would hide the red).

**Known fault, accepted with the look.** Red and green figures are harder to
read on the fill than on the row's own background.

**Tried in mockups and not taken.** The selected line's dimmer band (look B),
a bright edge with no fill (look C), lighting only the SYM and NAME cells
("looks awful having the highlight cutoff after the name"), and underlining
every company name ("Do not do this").

**Left for D425.** Three things still showed the hand and were neither rows
nor underlined links: a holding's symbol in StalkleHeads' YOUR STALKS list,
the event box at the top of the StalkleHeads screen, and the music
equalizer's bands.

**Not checked.** By eye with a real mouse: manual-testing.md section CS.

### D425 - The hand comes off the holding's symbol and the equalizer

**Date:** 2026-12-13. **Asked for by:** the owner, on being told three things
still showed the hand against D424's rule: "For 1 and 3, go with your
recommendation".

**Decision.**

- **A line in StalkleHeads' YOUR STALKS** (`SideHoldingRow`): no hand on its
  symbol. The whole line lights while the mouse is on the symbol, which a
  click opens the company from, in the Exchange row's style (`CardHover`).
  The base game's holdings row never had the hand and does not light.
- **The music equalizer's bands:** no hand, nothing in its place. The bands
  are dragged, as a slider is, and a slider shows the plain cursor.

**Still open: the event box** at the top of the StalkleHeads screen, where a
click opens the year in review. It keeps the hand until the owner chooses
from mockups whether it lights, and how.
`test_row_hover.gd` lists the files that may set the hand, so a new one
fails.

### D426 - The event box lights as a row does; a trial key switches the color

**Date:** 2026-12-13. **Asked for by:** the owner, from mockups: a build that
"uses the full fill on the event box, same as row highlights", with "a hotkey
to let me switch the row highlight color between the two options you showed
me before. The current one, and the lighter one I initially rejected".

**Decision.**

- **The event box** at the top of the StalkleHeads screen lights with the
  rows' fill while the mouse is in it, and shows the plain cursor. It does not
  light in year 0, when a click opens nothing. With this, the pointing hand
  is set in the table kit's link cell only, and `test_row_hover.gd` fails if
  another file sets it.
- **A trial, removed in D427:** F2 switched the fill of every hover style
  between the green fill (look A, in the Theme) and the selected line's band
  (look B). `HoverTrial` (`src/ui/hover_trial.gd`) does it by changing the
  Theme's styles while the game runs; nothing is saved. `Stage` reads the
  key. The builder took "the lighter one" to be look B, the only other fill
  shown.

**How the box knows the mouse is in it.** The text inside takes the mouse
too, so the box and the text each report entering and leaving, and the box is
lit while the mouse is on either. Reading the mouse's position instead did
not work when the pointer was placed by the shot tool.

**When the owner chooses.** Remove `HoverTrial`, the key in `Stage`, the
trial's test and the `--band` option in `tools/stalkleheads_shot.gd`. If look
B wins, put its color in the five hover styles in the Theme.

**Known fault of look A, seen in the mockup:** the event's orange text is
harder to read on the green fill.

### D427 - The hover color is the selected line's band; music tracks light too

**Date:** 2026-12-13. **Asked for by:** the owner, after trying both colors
with D426's key: "go with the full fill on the news header. Switch to the
lighter colored row highlight", and "The music tracks don't have a row
highlight. Can that be added?"

**Decision.**

- Every hover style (`TableLineHover`, `TableRowHover`, `CardHover`,
  `HeaderCardHover`, `PanelHover`) is filled with the band a selected line
  has (`TableLineSelected`), not the green of a heading under the mouse. The
  event box is filled the same, whole.
- A track in the MUSIC tab's list lights under the mouse. `MusicTrackRow`
  draws its own line, so it draws the hover style itself.
- D426's trial is removed: `HoverTrial`, the F2 key in `Stage`, its test and
  the shot tool's `--band`.

**Why this color.** Figures in red and green stay readable on it, which they
did not on the green fill.

**What follows from it, known and accepted.** In a table with a selected
line (Industries, the company picker), a line under the mouse looks the same
as the selected one. The owner saw this in play: "when the row is selected it
is the same color as the row highlight. It makes more sense now in practice".

**Sortable headings are unchanged:** green under the mouse, as before.

### D428 - Glossary headings are the standard terms again

**Date:** 2026-12-13. **Asked for by:** the owner, on reading the in-game
glossary: "some of these glossary entries are very strange. Why do some start
with 'Standard term:'? Why isn't the standard term the entry?", then yes to
restoring the four.

**Decision.** Four headings D418 had renamed to the game's word go back:
SYM to **Ticker**, Exchange to **Stock market**, Total worth to **Market
capitalization**, Shares (a company's) to **Shares outstanding**. The
"Standard term: ..." sentence the builder had put at the front of each
definition is removed. The line under each definition says what the game
calls it.

**Why.** D418 answered "are these terms used in the game?" with two changes:
removing four entries that had nothing in the game behind them, and renaming
four that did. The removals stand. The renames went too far: a glossary's
heading is the term being defined, three of the four definitions are copied
from the SEC and define the standard term, and "Total worth" and "Exchange"
are ordinary words nobody looks up.

**The rule from here,** in place of D418's: a heading is the standard term,
and an entry belongs only if something in the game is that thing, whatever
the game calls it.

A right-click on the SYM heading opens the glossary at Ticker.

### D429 - A company crashes and surges at 35%

**Date:** 2026-12-13. **Decided by:** the owner, from measured band shares at
edges of 15 to 50%.

**The problem.** A company's own price move picks its IN THE NEWS line and
its mark in the holdings, at the same edges as everything else: CRASH at -15%
or below, SURGE at +15% or above. One company moves far more than the
market or an industry, so a crash or a surge was the most common outcome for
a company: 68 company-years in 100 (crash 33.1, down 12.6, flat 7.0, up
12.4, surge 34.9). A surge line and the large triangle meant little. The owner
wants a surge to be rare against a good but ordinary year, as the market's
is after D401.

**The decision.** A company has its own CRASH and SURGE edges, -35% and +35%
(`NewsSelector.COMPANY_CRASH_AT`, `COMPANY_SURGE_AT`, `company_move_band`).
DOWN, FLAT and UP keep -3 and +3. Read by:

- company news (`NewsSelector._select_company_news`);
- every movement condition on a company, named or the line's own
  (`NewsMoves.holds`), so a condition and the company's own news agree;
- a company's mark in the HOLDINGS side panel (`SideHoldingRow.mark_band`).

An industry keeps 15% (its performance is held within ±30, and at 15 it is
a crash or surge in only 12.7 industry-years in 100), and so do movement
conditions on an industry. The market index keeps its own 25% (D401).

**Measured** (`tools/market_audit.gd`, its five-band tables; 1,000 matches of
10 years, shipped news). A company's bands, company-years in 100:

| Edge | Crash | Down | Flat | Up | Surge |
|---|---|---|---|---|---|
| 15% (before) | 33.1 | 12.6 | 7.0 | 12.4 | 34.9 |
| 25% | 24.2 | 21.5 | 7.0 | 21.1 | 26.2 |
| 30% | 20.4 | 25.3 | 7.0 | 25.0 | 22.4 |
| **35%** | **17.0** | **28.6** | **7.0** | **28.4** | **18.9** |
| 40% | 14.4 | 31.3 | 7.0 | 31.2 | 16.1 |
| 50% | 10.0 | 35.7 | 7.0 | 35.6 | 11.7 |

**What it changes in a match.** What the news says and the holdings mark,
plus one indirect path: market news lines with a movement condition on a
company are allowed in different years, and market news moves prices.
`tools/balance_report.gd`, 1,000 matches of 10 years, at company edges 15,
25, 30, 40 and 50: bull years 52.6 to 53.0%, TREND's share of wins 25.5 to
26.3%, bankruptcies 1.10 to 1.13 a match, splits 3.01 to 3.04, years with
market news 93.5 to 93.8%, median final price 60 at every edge. No
difference beyond chance.

**For whoever writes news.** A company news line ticked CRASH or SURGE, and a
movement condition on a company ticked CRASH or SURGE, now mean a move of 35%
or more. On an industry they still mean 15%; for market news, the index at
25%.

**What it rules out.** Reading a company's move with `move_band`. One edge for
every subject: the market, an industry and a company move by very different
amounts, and one number gives each a different rarity.

**Tests.** `test_news.gd` (`test_company_move_bands_crash_and_surge_at_35`;
company news fitting the company's band), `test_move_conditions.gd`
(`test_a_company_condition_uses_the_company_edges`), `test_table_layout.gd`
(the company mark at 35).
`test_move_conditions.gd`'s market news check now crashes its company by
40%, since 30% is DOWN for a company. The look lock record
(`tests/fixtures/look_lock.txt`) changed in 15 lines, all labels and text
heights that show or not by which market news is drawn; no style, color or
width changed. The StalkleHeads golden record is unchanged: its scratch
news has no movement conditions.

### D430 - The playing track's mark is the small triangle, turned right

**Superseded the same day by D432:** the mark is now a sprite of its own.

**Date:** 2026-12-14. **Asked for by:** the owner: "the current triangle used
as the play indicator is a lopsided pixel triangle ... could it please use
[the sprite used for the small price movement indicator], turned sideways
(point facing to the right) and centered in its column?"

**What it was.** No sprite. `MusicIcon` drew a 7 by 7 triangle in code, the
same one the PLAY button carries, and the track row showed it in the accent
color.

**Why it looked lopsided.** The symbol's rect is a line of text, 12 pixels
high, and the texture is centered in it. A texture 7 high leaves 2.5 pixels
above it: half a pixel off the grid. The slanted edges came out as dim pixels
on one side only. The PAUSE mark sits at the same half pixel and does not show
it, because its bars are the same on every row.

**Decision.** The playing track's mark is the owner's sprite
`assets/sprites/holdings-panel/triangle-smaller_up_white.png`, the triangle
the holdings list and the sort mark use, turned a quarter turn to point right
(`MusicTrackRow.play_mark`). The file is not edited: its nine pixels are
copied, turned, into a texture when the game first needs it. A quarter turn
moves whole pixels. The texture is 8 high, not 7, so it centers on a whole
pixel and lies on the capitals.

**Where it sits.** The column is 12 pixels wide and the triangle 3, so it
cannot be centered exactly: 5 pixels before it and 4 after. Top to bottom it
is 5 high beside capitals 8 high: 2 rows above it and 1 below. Both spare
pixels were the builder's choice.

**Not changed.** The PAUSE mark in the list, the PLAY button and every other
`MusicIcon` symbol. The PAUSE mark is still half a pixel off the grid; it
does not show.

**Test changed.** `test_the_current_track_carries_its_symbol` expected
`MusicIcon`'s PLAY texture on the playing row. It now expects
`MusicTrackRow.play_mark()`, which is the thing asked for.

### D431 - The music player's symbols are the owner's sprites

**Date:** 2026-12-14. **Asked for by:** the owner, on learning the symbols
were drawn in code: "I want to replace these with my own sprites", then nine
sprites and "For the step left and step right, I think you can just re-use
the play sprite".

**Decision.** `MusicIcon` no longer draws anything. Each symbol is a sprite
in `assets/sprites/ui/music-player/`, used as drawn:

| Sprite | Size | Used for |
|---|---|---|
| `back.png`, `play.png`, `pause.png`, `stop.png`, `next.png` | 7 by 7 | the buttons under the track list; play, pause and stop also on the MUSIC tab button |
| `shuffle.png`, `speaker.png`, `speaker-muted.png` | 9 by 7 | the shuffle and mute buttons |
| `pause_track-list.png` | 7 by 8 | the paused track's mark in the list |

LO-FI's right arrow is `play.png`. Its left arrow is `play.png` mirrored when
the game loads, moved one pixel so it takes the same columns the right one
does, as the two did when drawn in code.

**The sprites are white,** and the game colors them: `MusicIcon.texture`
gives a copy in one color, and the Theme tints a button's symbol by state.
`speaker-muted.png` alone is drawn in its final colors, a gray speaker
(64786C) and a red cross (D05948), the colors the code-drawn one showed on
screen.

**One Theme color changed for that:** `MuteButton`'s `icon_pressed_color`,
from the text color to white. The mute button is pressed while muted, and a
tint there would darken the sprite's own colors. Nothing else uses it.

**A replacement keeps its canvas size.** A button centers its symbol. These
sizes land on whole pixels in the buttons as they are; another size may land
half a pixel off (D430). The list's paused mark is 8 high for that reason.

**What looks different.** Stop is a 3 by 3 square (it was 5 by 5). Shuffle,
the speaker and the muted cross are the owner's shapes. Back, play, pause and
next are pixel for pixel what the code drew. The paused mark in the list is
one row taller.

**Tests changed.** Three assertions in `test_music_tab.gd` named the
code-drawn shapes: the paused row's texture, the muted button's texture, and
the speaker's sound at column 8. They now name the sprites. `is_mark` is
gone with the two-color drawing it described.

### D432 - The playing track's mark has a sprite of its own

**Date:** 2026-12-14. **Asked for by:** the owner: "can you update the play
indicator in the track list to use the play_track-list.png sprite?"

**Decision.** The playing track's mark is
`assets/sprites/ui/music-player/play_track-list.png`, 7 by 8, used as drawn
in the accent color. It replaces D430's mark, which was the holdings list's
small triangle copied and turned when the game loaded. The paused mark has
had its own sprite since D431; the two are now a pair, drawn to match.

**Where it sits is the sprite's business.** The texture is centered in the
symbol's rect, which puts its left edge 1 pixel into the 12 pixel column and
its top on the capitals' top. Where the shape is drawn inside the 7 by 8
canvas is where it shows. D430's two "spare pixel" choices are gone with the
code that made them.

**The owner also redrew four sprites** between D431 and this: `stop.png`
(a 5 by 5 square again), `speaker.png`, `speaker-muted.png` and
`pause_track-list.png` (bars 5 high, the triangle's height). They are
committed with this.

**Tests no longer name a pixel of the art.** Several assertions in
`test_music_tab.gd` named pixels of a symbol ("the speaker's sound at column
7"). The owner's redrawing moved two of them, and would have failed tests
though nothing was wrong. They are replaced by checks that hold for any
drawing: each symbol is its sprite with nothing added, each sprite has its
canvas size, the muted speaker has more than one color, the left step arrow
is PLAY mirrored. Removed outright: `test_the_symbols_are_the_shapes_they_say`
and the pixel lines of `test_the_new_shapes_are_drawn` (now
`test_the_wide_shapes_are_wide`).


### D433 - "Jiggle Physics": a gag setting that wobbles the picture

**Date:** 2026-12-14. **Asked for by:** the owner: "Jiggle physics gag
setting. Makes the UI squiggle when you scroll or click on it. Can set a
"jiggle amount" in the settings as well", meant as "a silly gag setting not
something to always keep on", to be skipped if it "proves to be a big
undertaking or breaks how the UI works".

**Decision.** A click or a scroll sets the game's picture wobbling: each row of
the 640x360 picture is pushed sideways by a wave, and the wave dies away in
half a second (`CrtOverlay.JIGGLE_SECONDS`). Off by default. Settings has one
row for it, after CRT: the label "Jiggle Physics", a tick box with no caption,
and a strength slider from 0 to 100% (default 50) with its value. The slider is
greyed out while the box is unticked, as the resolution is in fullscreen. The
label, the single row, the greying and the place were the owner's choices,
from mockups rendered in the real game.

**The picture moves, the controls do not.** The wobble is a shader on the
control that shows the game (`Screen`, D96), the same place the CRT effect
hangs. It runs after layout is finished, so no container, table or widget is
touched; this is what keeps it from breaking how the UI works. The cost is that
during a wobble a control can appear up to its shift away from where it really
is, and a click lands where it really is. At the default strength that is 5
source pixels at most, for half a second after a click. For a gag, accepted.

**Whole pixels.** Each source row moves by a whole number of source pixels
(`floor(x + 0.5)` in `src/ui/jiggle.gdshaderinc`), so every pixel of the game
stays a square of the same size (D76). Rows pushed past an edge show black
rather than a smeared edge column. Measured on a render: every row with a
unique match moved by a whole source pixel, and both screen rows of each
source row by the same amount.

**One material slot, one owner.** The `Screen` control has one material, and
`CrtOverlay` already owned it, so it owns the wobble too:

- CRT on: the CRT material, always. The wobble is part of `crt_screen.gdshader`,
  applied to the reading position before the barrel warp, so the tube bends the
  wobbled picture.
- CRT off: `jiggle_screen.tres` goes on when a wobble starts and comes off when
  it reaches zero. Between wobbles there is no material at all, which is the
  picture exactly as it is with the setting off, at no cost.
- The filter is never changed by the wobble: nearest without CRT, the CRT's
  own linear with it (D94).

The two shaders share the wave through `src/ui/jiggle.gdshaderinc`, so it is
written once.

**Clicks are watched, never taken.** `CrtOverlay._input` starts a wobble on
any mouse button press, the wheel included, and does not mark the event
handled; the click goes on to whatever was under it. Keys do not wobble. The
overlay runs while the game is paused, because the pause menu has the setting
on it.

**Ticking the box, or moving the slider, starts a wobble**, so the strength can
be seen as it is chosen. Both save at once, like the CRT box.

**`tools/settings_shot.gd` switches it off** whatever the machine's settings
file says, because its glossary frames click. `tools/crt_shot.gd` gained
`--jiggle` and `--crt-off` to render a wobble with and without the CRT effect.

**Tuning.** `JIGGLE_MOST_PIXELS` (10 source pixels at 100%) and
`JIGGLE_SECONDS` (0.5) in `src/ui/crt_overlay.gd`; the wave's length and speed
are `JIGGLE_ROWS_PER_WAVE` and `JIGGLE_SPEED` in the shader include. They are
first guesses, not tuned from play.

**Rules it out:** moving the controls themselves (tweening positions, or
offsets on containers). That would fight every container's layout, every
table's widths and the look lock, and is the version of this that "breaks how
the UI works".

### D434 - Jiggle Physics wobbles what was clicked, and ripples to its neighbors

**Amended by D435: the ripple described here is gone.**

**Date:** 2026-12-14. **Amends D433. Asked for by:** the owner, after trying
D433: "Ideally, instead of the whole screen wobbling, it would just be the
individual UI element you were interacting with, And maybe it causing a
"ripple" that causes nearby elements to wobble". The strength was fine ("I
think the amount of wobble is fine"), so `JIGGLE_MOST_PIXELS` is unchanged.

**Decision.** Two parts, both started by one click or scroll:

- **The element.** The control under the pointer (`gui_get_hovered_control`
  on the game's viewport) sways side to side like jelly: the whole element
  moves together, its bottom rows a little behind its top
  (`JIGGLE_LAG`). A scroll sways the scrolling list around the pointer, at
  any size. A click on something larger than a third of the picture
  (`LARGEST_ELEMENT_SHARE`) is a panel or a screen, and does not sway: that
  would be D433's whole-screen wobble again.
- **The ripple.** A ring spreads from the click at 360 source pixels a
  second, pushing the picture outwards by up to the element's strength as it
  passes, fading to nothing 160 pixels out. Things near the click wobble a
  moment later; things far away do not move.

**Still the picture, not the controls.** The game's viewport draws at 640x360
with no transform, so a control's global rect is already in picture pixels and
goes to the shader as it is. Everything D433 said about layout, clicks, whole
pixels, the one material slot and the filter still holds.

**Nothing is behind an element.** The picture is one flat image. Where an
element sways off its own spot, the shader fills the gap with the background
just beside it; at the default 5 pixels this reads as a smear of the border,
not a hole. Rendered and looked at: a BUY button, a stalk row, the stalk list
scrolled, the name box on the title screen, a click on empty space beside the
rankings, and a BUY with the CRT effect on.

**Tried and dropped, on the renders:**

- **A full wave down the element** (a wave every 12 rows, D433's shape on a
  smaller scale). On a button 12 rows tall it shredded BUY into chevrons. The
  sway keeps the text readable while it moves.
- **A ripple that faded with the element's wobble** and had a sine inside its
  ring. It peaked at about one pixel and was spent before it reached the next
  row; on the render nothing near the click moved. It now fades with distance
  only.

**What counts as the element** is whatever Godot says is under the pointer,
so it is as precise as each widget's mouse filter: a table row whose cells
ignore the mouse sways as one row; an empty part of a list sways the list.
Dropdown lists are windows of their own inside the game and are not seen;
their clicks ripple only, from wherever the pointer is in the game's picture.

**Tuning** is in `src/ui/jiggle.gdshaderinc`: `JIGGLE_SPEED`, `JIGGLE_LAG`,
`RIPPLE_SHARE`, `RIPPLE_SPEED`, `RIPPLE_REACH`, `RIPPLE_WIDTH`.
`tools/crt_shot.gd` gained `--board`, `--click-at=X,Y` and `--scroll-at=X,Y`,
which move a real pointer and press, so what is under it is decided as in play.


### D435 - Jiggle Physics' neighbors sway by themselves; the ring is gone

**Date:** 2026-12-15. **Amends D434. Asked for by:** the owner: "I like the way
everything looks when clicked on, but don't really like the circular thing you
see spreading from the mouse click. Is it possible to make the UI elements
"jiggle" without that circular effect?" Asked whether nearby elements should
still jiggle, the answer was yes.

**Decision.** The ring is removed. Each element near the click sways exactly as
the clicked one does, as one whole piece, and nothing between them moves.

- **Weaker and later with distance:** at most 0.8 of the clicked element's
  strength right beside the click, nothing at 90 picture pixels, starting later
  by the distance at 400 pixels a second. The nearest 12 move.
- **The clicked element's own sway, the strength, the slider and the settings
  row are unchanged.**

**What counts as one piece** is `src/ui/jiggle_neighbors.gd`'s job: going down
the tree, the first control no taller than a table row, or a button or text up
to twice that. So a stalk row sways whole, and a panel is passed over for the
rows in it. The row that holds the clicked control is looked into instead, so
the amount box beside a clicked BUY sways on its own. It goes by size and not
by widget type because the base game's rows and StalkleHeads' are different
widgets. Anything hidden, scrolled out of sight, or under a later panel is left
out, so the board does not sway through the pause menu.

**Known and accepted:** what sways is picked at the press. If that click opens
a pop-up, the rows behind it finish their half second and bend the pop-up where
they cross it.

**A drag keeps one clock.** Dragging a slider starts the same wobble again at
every step. Neighbors wait their turn, so restarting their clock each time
would hold them still for the whole drag.

**The click's own position, not `get_mouse_position`.** That call answers with
the machine's real pointer. In play the two agree; for the clicks
`tools/crt_shot.gd` sends they do not, so D434's renders had their ring centered
on wherever the mouse was lying.

Rendered and looked at: a BUY, the name box on the title screen, the stalk list
scrolled, a row that opens its pop-up, the empty holdings list, a BUY with the
CRT effect on, and a StalkleHeads Exchange row. Picking took about half a
millisecond there.


### D436 - Jiggle Physics is drawn once at launch, so the first wobble does not freeze

**Date:** 2026-12-16. **Asked for by:** the owner, who asked whether the effect
had been checked for framerate drops, "when it is first activated or anything
like that". It had not been. It was measured, and there was one.

**What was wrong.** The graphics driver compiles a shader the first time it is
drawn. The jiggle shader was first drawn at the player's first wobble, and that
one frame took 45 to 55 ms: about three dropped frames at 60 a second. Once per
machine, because the compiled shader is then kept on disk.

**Decision.** `CrtOverlay.warm_up`, called by `Stage` at launch, draws the
shader for one frame with no wobble in it, which looks the same as the picture
without it. It happens whether or not the setting is ticked, because ticking it
starts a wobble. With the CRT effect on it waits until that is switched off; the
CRT shader has the wobble inside it and was compiled with it.

**Measured** in the real game at 1920x1080 with no frame cap, on a GTX 1080 Ti
and an i7-7700K, strength 100%. A 60 fps frame is 16.7 ms.

| | Jiggle off | Jiggle on |
|---|---|---|
| Typical frame, base game | 0.74 to 0.81 ms | 0.77 to 0.84 ms |
| Typical frame, StalkleHeads | 1.19 ms | 1.22 to 1.23 ms |
| Worst frame, first click, shader never compiled | 1.9 ms | 45 to 55 ms before, 2.3 to 5.2 ms after |
| Graphics card time a frame | 0.08 ms | 0.2 ms while wobbling |

Finding the neighbors takes 0.3 ms a click in the base game and 0.5 ms in
StalkleHeads. The wobble itself takes under 0.01 ms of processor time a frame.
The CRT effect costs the graphics card more than the wobble: 0.42 ms against
0.2.

**Not measured:** a slow or integrated graphics card.

### D437 - The CRT effect is drawn once at launch too, so ticking its box does not freeze

**Date:** 2026-12-16. **Asked for by:** the owner, who asked for the CRT shader
to be checked the way Jiggle Physics was (D436).

**What was wrong.** The same fault as D436, and worse: the CRT shader is longer,
so the first time a player ticked the CRT box the game froze for about 130 ms,
about eight frames at 60 a second. Once per machine, because the compiled shader
is then kept on disk.

**Decision.** `CrtOverlay.warm_up` now draws the CRT material for one frame at
launch, then the jiggle material for one, whether or not either is ticked. Both
frames fall at the very start of the splash, which is black to the eye (the
brightest value in the rendered frames was 6 of 255), so there is nothing to see. The wait has not gone away: it has
moved to the first launch, onto that black screen.

**Measured** in the real game at 1920x1080 with no frame cap, on a GTX 1080 Ti
and an i7-7700K, forcing a fresh compile each time.

| | Before | After |
|---|---|---|
| First tick of the CRT box, never compiled | 125 to 130 ms | 1.4 to 2.7 ms |
| Longest frame of a launch with CRT off, never compiled | 14 ms | 151 to 187 ms |
| Longest frame of a launch with CRT off, compiled before | 14 ms | 15 to 16 ms |

**What the effect costs while it is on**, in graphics card time a frame:

| Window | Off | On |
|---|---|---|
| 1280x720 | 0.08 ms | 0.23 ms |
| 1920x1080 | 0.09 ms | 0.48 ms |
| 2560x1440 | 0.15 ms | 0.82 to 0.94 ms |

Processor time does not change. At 1920x1080, leaving out the second beam (D341)
saves 0.20 ms, the glow 0.19 and the bleed 0.11; the noise is free.

**A cheaper shader was prototyped and not built.** The glow, the bleed and the
two beams read many of the same pixels. Reading each once takes 28 texture reads
down to 18 and saves 0.13 ms at 1920x1080, with the picture the same to within
one step in 255 on a handful of values. Not worth it as things stand: it needs
`glow_radius` to be exactly 1, saves only 0.03 ms at 1280x720, and takes longer
to compile. It is where to start if a weak graphics card turns out to struggle.

**Not measured:** a slow or integrated graphics card, or AMD and Intel drivers.

### D438 - Trader chat: asked about the market before year 1, a trader may say how it trades

**Date:** 2026-12-16. **Asked for by:** the owner, who asked why a bull line had
to be written for a moment when no bull year had happened. Changes D298.

**What was wrong.** Before year 1 there is no last year, so MARKET is answered as
bull and any line naming last year's figures is skipped. D298 therefore required
every strategy to have a bull line without them. The owner wrote bull lines that
all name `{gainer}`, for three strategies, and the content check refused them.
A content error stops a StalkleHeads match from starting, so the mode could not
be played.

**Decision.** If no MARKET line can be said before year 1, the trader answers
with a STRATEGY line (how it trades). TIP already does this when a trader has
nothing to recommend. The content check no longer asks for a bull line without
year slots; a strategy that has one still says it.

**Why not the other ways.** A case of its own for "no year yet" is eight more
slots to write for one turn (D298). Silence looks broken. A stand-in word would
be invented text.

**Rules out.** Counting on a MARKET line being said before year 1. A bull line
without year slots is also said after any bull year, so it cannot be written
only for the opening; `stage=opening` in its conditions (D368) does that.

### D439 - A mistake in a chat line does not stop the game

**Date:** 2026-12-16. **Asked for by:** the owner, after a misspelled slot in one
chat line stopped every StalkleHeads match from starting. Changes D259; widens
D438.

**What was wrong.** The chat's problems went into `ContentLibrary.errors`, and
`Main` starts nothing while that list has anything in it. The chat moves no
price and is not in the content key, so refusing the match protected nothing.
Single player gave no message at all.

**Decision.**

- **Chat problems have their own list**, `ContentLibrary.chat_problems`, which
  does not make the content invalid. A chat file that will not load goes there
  too. `Main` writes each one as a warning when a match starts. The tests still
  fail on them, and the news editor page and the coverage page still list them
  (`all_problems`).
- **A line that cannot be filled is never said.** `NpcChatResponder` leaves out
  a line with any slot that has no value at that moment, a stray brace or no
  text. One rule covers a misspelled slot, last year's figures before year 1
  (D298) and a company when there is none. With no line left, the trader
  answers with a STRATEGY line, on any topic.
- **LAST MOVE / held names the largest holding.** It had no company, so a line
  using `{company}` showed the braces; the docs wrongly said it came out empty.
- A line using a company where its case never has one, and a brace outside a
  slot, are now reported.

**Rules out.** Trusting that shipped chat is clean because the game starts: only
the tests and the pages say so.

**Not covered.** News (until D440), company, industry and trader files still refuse the
match on any error. A reply over 200 characters once filled is cut, and nothing
reports it. A MY TRADES line cannot tell buying from selling.

### D440 - A bad news line is left out of a match, and listed on screen

**Date:** 2026-12-16. **Asked for by:** the owner: one bad news line should not
stop the game, but whoever wrote it has to find out. Extends D439 to the news.

**Decision.**

- **News problems have their own list**, `ContentLibrary.news_problems`, which
  does not make the content invalid. A news book that will not load goes there
  too. This covers every kind of news, market news included.
- **A match reads `ContentLibrary.playable_news()`**: the news without the lines
  that have a problem, and without any line that requires one of those, however
  long the chain. `ContentLibrary.news` is still every line as written, because
  the coverage page, the phone's save check and the News Flow tab have to see
  the bad ones.
- **Of two lines with one id, the first is kept.**
- **The mistakes are listed on screen.** `ContentProblemsPanel` opens over the
  match, or over the lobby when hosting, with the news' and the chat's problems.
  Development builds only, as the direct-connection panel is. Without it,
  leaving a line out would hide the mistake from the person who made it: a line
  edited in the Inspector is checked by nothing when it is saved.
- **The phone's check is as strict as before.** It compares `all_problems()`, so
  a line with a mistake is still refused, not saved and then left out.
- An unclosed `{` in a news line is now reported too.

**Market news too.** It moves prices and is in the content key, so it was first
meant to keep stopping the match. Leaving the line out is enough: two machines
with the same files leave out the same line and get the same key, and two with
different files get different keys and are refused as before.

**Rules out.** Playing a match from `ContentLibrary.news`.

**Not covered.** A client that joins is not shown the list. A line that is valid
but hardly ever fits a year is not a problem to the checker. Company, industry,
trader and stalk files still stop the match, and single player still gives no
message when they do.

### D441 - Chat replies are written on the news page, beside what each is for

**Date:** 2026-12-16. **Asked for by:** the owner. Extends D356-D361.

**Decision.**

- **The news page has a Chat tab.** It lists every kind of desk-trader reply per
  trader type. Opening one shows what the player asked, when the reply is said,
  an example exchange, and each slot it can use with what that becomes.
- **The kinds, slots and keywords come from the game's code; the explanations
  are prose** in `tools/news_inbox/chat_help.gd`. The slots are the ones the
  game's check accepts, less `{industry}` where it would always be empty (what an
  INDEXER holds, what a PANIC trader tips). A test ties every example to the
  game: the question asks its topic, the reply uses only offered slots.
- **The examples are labeled as not being proposed wording.** The words of the
  game's replies are the owner's.
- **A mistake is named while typing**, and saving is off until it is fixed. The
  workflow checks again with the game's own code, which is what decides.
- **Only the words can be set.** A request names a trader type, topic and case by
  the game's own enum names, or an id; `conditions` and `npc_id` stay as they are.
- **Replies go into their strategy's own book, with no inbox.** Nearly every
  first reply replaces a placeholder, which is already in that book, so an inbox
  would only cover the extras. The cost: a pull stops if that book has
  uncommitted changes on the PC.
- The workflow's file checks allow `src/data/chat/` as well as `src/data/news/`,
  with the same rule on what a book may hold (D358).

**Rules out.** Giving a slot list or a count of kinds on the page by hand.

**Not covered.** Conditions and a trader's own lines are still written on the PC.

### D442 - A desk that said one thing is one chatter entry, and its tickers are links

**Date:** 2026-12-17. **Asked for by:** the owner, about the CHATTER section of
the side panel's DESK page only (not the chatter on Company pages): "Is it
possible to make the stalk symbols clickable?", and, if and only if all members
of a desk do the exact same action and differ only in amount, "Should the
chatter just be collapsed to desk type?" Extends D254, D299.

**What was found first.** The three traders of a desk do not always do the same
thing. Every trader starts with the same cash and conviction and picks its target
from its strategy alone (PANIC aside), but each rolls its own appetite every year
(`NpcDesk.act`). Over 40 seeded matches of 30 years (1,200 years per desk) the
lines of one desk differed in: GROWTH, INCOME, MOMENTUM never; CONTRARIAN 2
years and VALUE 4, when one trader could not afford a whole share; INDEXER 155,
"Bought MUTL" beside "Held" for the same reason; SHORT 166, one trader shorting
more of its target while another covers some, by appetite; PANIC 863, because in
a bull year each PANIC trader picks its own company on purpose. Only 271 of the
1,200 years had every desk agreeing.

**Decision.**

- **A desk is one entry when every trader in it said the very same line**, word
  for word: its role, faint, "Contrarian", then the line. Otherwise the desk is
  an entry per trader, as before: "A. Contrarian (Contrarian)", then its line.
  A desk of one trader is never folded. The test is the shown text, not the
  trades, so it stays right if a trader is ever given lines of its own.
  (`SidePanel.desks_in_order`, `SidePanel.said_as_one`.) Amounts are not shown;
  a folded entry says only what all three did.
- **Every ticker in a chatter line is a link** to that stalk's page on the
  Company tab, the route of a whisper's company name (D299) and of the short
  interest list (D222). Only the stalks that trader traded that year are
  links, each wherever it stands as a word of its own. The line is a
  `ChatterLine` (`src/ui/widgets/chatter_line.gd`), a `RichTextLabel`,
  because a `Label` cannot hold a link; `SidePanel` passes its
  `company_requested` on.
- **A new Theme style, `TableRich`** (approved by the owner): `WhisperRich`'s
  font, size, color and line gap with `TableText`'s 2 px padding, so a chatter
  line stands exactly where the label it replaced stood.
- **`ChatterLine` takes the gap a `RichTextLabel` adds under its last line off
  its own height.** A `Label` puts its 3 px line gap only between lines; a
  `RichTextLabel` puts it after every line, which made each entry 3 px taller in
  the first mockup. No Theme setting does this in Godot 4.7.2, so it is code. It
  measures only while it can be seen: a hidden page does not lay its text out
  again, and a line measured there came out hundreds of pixels tall.
- **The last line keeps that gap** (`ChatterLine.keeps_bottom_gap`). The
  underline is drawn in it: between entries a divider follows, but under the
  last line the panel's frame came next, and the owner saw the underline
  sitting on the frame in play. Keeping the 3 px there leaves the underline
  clear of it; the page ends 3 px lower.

**Rules out.** Folding a desk whose traders did the same trades but said
different words; showing amounts in the chatter; a link that is not underlined
text. Chatter on Company pages is unchanged.

### D443 - A whisper's source says how often its rating is correct

**2026-12-19 · Accepted** (the owner's idea and words) · **adds to** D306

**Why.** Nothing in the game said what Rock Solid to Gossip mean: the source's
tooltip gave only the name and the rating, and the glossary has no entry.

**Decision.** The source's tooltip ends with "QUESTIONABLE: Correct 48% of the
time". Rock Solid says 87%, Credible 65%, Hit-or-miss 57%, Gossip 35%.

- **Correct is the right direction, up or down**, as reputation counts it
  (D304). The chance of the exact band is far lower (Questionable 17%) and would
  read as "bet the opposite", but a Questionable whisper points the wrong way
  only 40% of the time.
- **Worked out from `WhisperRules.ODDS`**, not written twice
  (`WhisperRules.correct_percent`): the true band and one band off, less
  `FLAT_PERCENT`, 13. A whisper never says holds (D364), so all of those are
  wrong. A change to `ODDS` changes the tooltip. A change to how prices move may
  move the flat share, and `test_news.gd` fails if it drifts.
- **Measured** over 650 ten-year matches of four players, 26,000 whispers: right
  direction 88.6 / 65.3 / 56.7 / 46.2 / 35.0%, flat 13.3%. Shared and personal
  whispers came out alike, and so did a source whose word had moved.
- **Not on a squeeze or crash whisper.** They came true 26% and 57% of the time
  whatever rating was shown.
- **The rating is said once, in that line** (the owner). D306's line with the
  rating alone is gone. It stays where it says something more: "Rock Solid ->
  Credible" for a source whose word has moved, and on a squeeze or crash
  whisper, which has no percent.
- **No "~" before the number** (the owner): the font draws it too high.
- **It wraps at 36 characters like every tooltip** (D184), so Questionable, at
  37, puts "time" on a second line.

**Rules out.** The exact-band chance on screen; a second copy of the odds in the
tooltip.

### D444 - The company in what the year's news did is a link

**Date:** 2026-12-19. **Asked for by:** the owner, about "Seed Genes fell by 5"
under THIS YEAR'S NEWS: "could 'Seed Genes' be clickable? Would that also work on
the 'breaking news' pop up menu?" Approved from mockups in the real game. Extends
D299, D345, D398.

**Decision.** In the line saying what the market news did, and in each short
squeeze line under it, the company's name is a link, underlined in the line's own
red or green. A click opens its page on the Company tab, the route every other
company link takes. Both places have it:

- **The Market tab**, under THIS YEAR'S NEWS.
- **The news panel**, where the click also closes the news, as a click on a name
  in its year in review does (D345).

**How.**

- **The link is built from the company's id where the line is worded**
  (`YearEventText.effect_markup`, `squeeze_markups`). No name is searched for in
  finished text, so a name in the headline or the body cannot be taken for it.
- **The line is a `NewsEffectLine`** (`src/ui/widgets/news_effect_line.gd`), a
  `ChatterLine` (D442) in the `WhisperRich` style: a `Label` cannot hold a link.
  It stands pixel for pixel where the `Label` stood; only the underline is new.
  `ColoredLines` is now made of them.
- **A click beside the name belongs to the panel.** The news panel closes on a
  click anywhere (D101). A line that took the mouse stopped that, so the line
  keeps a click only where the cursor is over the link. It asks the cursor and
  not `meta_hover_started`, which in Godot 4.7.2 also fires on the blank space
  beside a centered line.

**Not links.** An industry ("Every Food company fell by 5"), which has no page on
this route. The headline, the body and the squeeze's sentence. The base game's
news, which has no company pages. The top strip: the whole of it is already a
button that opens the news panel, and its line is cut short with "...".

**A failed company** is still a link; its page says it failed (D405).

**Known and accepted.** The underline is drawn at half strength, as Godot draws it
on every `RichTextLabel` link (whispers, chatter). The names in the year in review
are `Label` cells and underline at full strength.

**Rules out.** Finding a company's name by searching the finished words here; a
line in the news panel that takes clicks it does not use.

### D445 - What a release carries: no private files, the license notices, a version

**Date:** 2026-12-20. **Asked for by:** the owner, after a release review.

**Decision.**

- **The export filter names `audio-auditions/`, `reference-images/` and
  `addons/news_flow_chart/`.** Godot packs every resource in the project folder,
  gitignored or not, so the recordings and photos in the first two were inside
  every build. Nothing in `src/` uses any of the three. `steam-store-images/`
  (store and library art, committed) was added to the filter on 2026-12-22 for
  the same reason: it was packed into the 1.0.0 testing build.
- **`THIRD_PARTY_LICENSES.txt` ships beside the `.exe`.** Godot, GodotSteam and the
  Terminus font each ask for their notice to go with every copy. The file is
  generated (`tools/build_license_file.gd`), with Godot's part read from the
  engine itself. `tools/steam_upload.ps1` copies it into the build folder, and a
  test fails when it no longer matches the engine or the plugin.
- **The version is `config/version` in `project.godot`**, starting at 1.0.0. The
  title screen shows it in the bottom right corner and the export writes it into
  the `.exe`. It is for people to quote. Whether two builds can play together is
  still decided by the wire fingerprint (D351), not by this number.

**Rules out.** A version typed into the export presets, which are not in the
repository; a hand-edited license file.

### D446 - The ported company news is free of the base events it came from

**Date:** 2026-12-20. **Asked for by:** the owner, whose spelling corrections to the
news failed a test.

**Decision.** D211 copied 80 base-game events into `src/data/news/companies.tres`.
`test_news.gd` then required each line to keep the same words as its event, to
exist, to fit its event's direction, and to come two per move band. That proved
the copying on the day it was done. The test is removed. The news and the base
game's events (`src/data/stalks/`) are separate texts, and either can be edited,
deleted or moved to other bands without touching the other.

Nothing in the game ever compared the two, so an edit never broke a match. That
every slot still has a line is checked by
`test_every_slot_that_can_come_up_has_a_line`, whatever the words are.

**Rules out.** A test that pins the owner's words, or that needs one content file
to repeat another.

### D447 - The host asks Steam who has connected

**Date:** 2026-12-20. **Asked for by:** the owner, after a release review found the
hole. Completes D105.

**The fault.** A seat in a running match is handed back by Steam ID, and D105 says
that is safe because the ID comes with the connection. It did not: the arriving
game sent its own ID and the host believed it. A modified game could send an
absent player's ID and be given their cash, holdings and loan.

**Decision.** The host asks the transport who is on the connection
(`Transport.account_of`) and uses that answer for everything after it: handing a
seat back, and recording the account on a new seat in the lobby. `SteamTransport`
asks the Steam plugin (`get_steam_id_for_peer_id`), which reads the identity Steam
holds for the connection, and ignores the claim. A false claim is not punished; the
player is treated as who they really are, which in a running match is a stranger.

**A direct connection still goes by the claim.** It has nobody to ask, and it is a
development tool.

**The claim is still sent.** Removing it would change the RPCs, and with them the
wire fingerprint (D351), so builds from before and after could not play together.

**Rules out.** Using the number the client sent for anything, over Steam.

### D448 - Every Steam match goes through Steam's relay

**Date:** 2026-12-20. **Asked for by:** the owner, before the Steam release, so that
no player learns another's home IP address.

**The fault.** Steam can connect two players directly instead of through its relay
(SDR, Steam Datagram Relay). A direct connection shows each player the other's IP
address. The game left the choice to each player's Steam settings, and Steam's
default allows it when the relay would mean high ping. Anyone in the lobby browser
could be the other end.

**Decision.** `SteamService.start()` turns direct connections off
(`forbid_direct_connections`: `P2P_Transport_ICE_Enable` set to 0) right after
`initRelayNetworkAccess()`. Every packet goes from a player to a nearby Valve relay,
across Valve's network, to the host. A direct connection needs both ends to allow
it, so the host turning it off protects the host from every client, even one
running a modified game.

**The cost** is a little latency. The game is turn-based, so it does not matter.

**If Steam refuses the setting** the game warns and carries on rather than refusing
to play.

**It cannot be read back.** GodotSteam's `getConfigValue` answers with an empty
value, so the only evidence in code is that Steam accepted the setting.
`tools/steam_lobby_check.gd` prints that. `test_steam_transport.gd` checks that the
plugin still has the setting under the names used, in case an upgrade renames them.

**Not changed:** ENet (direct connection) games, which are a development tool and
connect by address on purpose.

**Rules out.** Direct peer-to-peer connections over Steam, including between two
players on the same home network.

### D449 - Either message that the host left starts the migration

**Date:** 2026-12-20. **Found by:** the owner, in play, the same day D448 shipped.

**The fault.** A host quit with a client still in the match, and the client went
to the title screen with "The host closed the game." instead of taking over. Its
log had no `[migration]` lines: no migration was attempted. The same machine had
migrated correctly on 2026-12-05.

**The cause.** The departing host closes its connections first and leaves the
Steam lobby second (`_discard_session`). A client hears about each separately:
the closed connection from the Steam networking plugin, which turns it straight
into `server_disconnected` (read in GodotSteam's source, `_disconnect_peer`), and
the lobby departure from Steam's lobby report. Only the lobby report started a
migration (D104). The closed connection sent the player to the title screen and
left the lobby, so the report that followed had nothing to act on. Migration
therefore worked only when the lobby report won the race. D104 assumed it always
would ("the same departure arrives twice, once from Steam and once from the dying
connection").

**Why it showed now.** D448 sends every connection through Steam's relay. No
other change since 2026-12-05 touches what happens when a host leaves (checked:
D349, D351, D440, D444 and D447). The relay changed the timing between the two
messages. Not proven by a test with D448 off; the race was the fault either way,
since timing depends on the network.

**Decision.** Either message starts the same migration, and whichever comes
second is ignored. The closed connection counts only when the host closed it on
a client it had welcomed, with no refusal or kick reason
(`ClientSession.host_went_away`), and only in a Steam game (`Main` knows the
host's Steam account). A direct game still ends when its host leaves.

**It works with any number of clients.** Each client notices on its own and asks
Steam who owns the lobby; Steam gives everybody the same answer. Nothing about
that changed.

**This player's own connection dropping.** The closed connection also arrives
when the fault is at this end. The host has not left then, so Steam still lists
them in the lobby and the owner never changes. After
`LobbyMigration.STILL_LISTED_SECONDS` (ten) of that, the migration gives up with
the session's own reason, "The host closed the game.", instead of waiting the
full twenty seconds and blaming the host for leaving. Ten seconds leaves Steam's
own report time to arrive when the host really did leave.

**What Valve provides.** Steam hands a lobby to another member when its owner
leaves, and tells every member. It has no host migration of its own, and does not
promise which of the two messages arrives first.

**Log lines.** `Main` now logs each message as it arrives (`[migration] the
connection to host ... closed.`, `[migration] Steam says host ... left the
lobby.`), so a log shows the order.

**Rules out.** Starting a migration from one message only. Reverting D448 to make
the old order more likely.

**Verified in play** on 2026-12-20, two accounts on two machines
(manual-testing.md B6k): migration worked with the host quitting, both before
and after the client had rejoined. That run also connected over the relay-only
setting of D448.

### D450 - Release wording: margin announcements, trader names, "stalks" for shares

**Date:** 2026-12-20. **Decided by:** the owner, before the Steam beta.

**Margin announcements (D339) are approved** as they were, with one change: a
detail that starts its line is capitalized, so a margin call reads `Equity 24%,
must sell $500` and a wipe-out `Bankrupt`. The heading `MARGIN CALLS` and the
events `Margin call`, `Forced sale` and `Wiped out` are the owner's wording now,
not placeholders.

**The desk traders' names are kept** ("A. Value" and so on, D255).

**Player text says "stalks" where it means what a player or trader holds.**
Holdings and company rows (`12 stalks`), the year's news (`12 stalks net`),
margin sale lines (`ACME: 12 stalks at $103`), the side panel's short interest
(`40 stalks sold short`), the buy and sell prompts and refusals, the dividend
and bond figures (`Paid/stalk`, "dollars paid per stalk", "every stalk held"),
and the tooltips for PRICE ("What one stalk costs now."), HELD, STALKS, NET and a trader's NOW. The Sell All
tooltip reads "Sell every stalk you hold of this company", since "of this
stalk" would repeat the word.

**Kept as "share":** finance terms the glossary teaches (earnings per share,
EPS, `Earnings/share`, P/E, shares outstanding), the `PER SHARE` chart, which
shows earnings per share beside the dividend, "share" meaning a portion
(`MARKET SHARE`, a fund's `SHARE`, "as a share of revenue"), the glossary's
quoted official definitions, and the Music tab's "Everyone shares it".

**No layout moved.** "share" and "stalk" are the same length and the font is
monospaced. Checked: the StalkleHeads and loan shot tools rendered before and
after are identical in every frame once the mouse pointer's hover is ruled
out, and the look lock (`test_look_lock.gd`) and `test_table_layout.gd` pass
with no change to the record. The bond page's grid and the tooltips are not in
any rendered frame; their width follows from the equal length.

---

### D451 - The result screen says what the game thinks of you

**Asked by the owner, 2026-12-20,** after comparing the port's end screen with
the original's (original-game-audit.md §12): the port named the winner and
nothing else, which read as generic.

**What shows.** Under the verdict (`You win`, `<name> wins`, `A tie: ...`) is
one line picked from a pool, then the existing summary (`You finished on ...`).
A player who won, or shares a tie, gets the win pool; anyone else the loss
pool. Both pools are the owner's text, in `src/ui/result_lines.gd`, and the
first of each is the original's line verbatim. Never reword them.

**What was left out, by the owner's choice.** The original's `And the winner
is...` lead-in, and with it the ` (cash on hand tie breaker).` note. The
verdict keeps the port's wording. `You win` stays in a solo game: the owner
considered leaving it empty, then kept it, because the line under it reads
oddly without it.

**Picked, not drawn.** The line comes from a hash of the match seed and the
player's id, not from a random draw. View board and back rebuilds the result
screen, and a drawn line would change each time. It takes nothing from the
match RNG, so JUST ONE MORE TURN plays out exactly as before. The same seed
gives the same player the same line, which is accepted.

**The card grows by the line.** The result card is 15 px taller (300 of the
360 px screen), and 30 px when a line wraps; only the original's loss line is
long enough to wrap at this width (315 px, the card's top then 2 px into the
screen margin). The card still holds one size on either tab and for any
number of players (D125, `test_panel_sizes.gd`); it differs only between
matches whose lines differ in length. The line uses the plain Label style.
The original's bold and italic are not kept: the port's labels are plain text.

**Rendered with `tools/history_shot.gd`,** which now photographs both tabs and
takes `--case win|loss|tie`, `--mode stalkleheads` and `--line N`. Both modes
use the same result screen.

**Confirmed in play 2026-12-20** on two computers: the winner got a win-pool
line, the loser `<name> wins` and a loss-pool line, and the loser's line held
across View board and back.


### D452 - Saving and loading a game: phase 1, a game played alone

**Asked by the owner, 2026-12-22**: save a game from the escape menu and load
it when creating a game, in both modes, solo and online, including a match
played on past its end. The investigation and the whole plan are in the save
and load notes; the owner approved it, and this entry is its first phase:
the save file and a single-player game. Online saving and loading (held
seats, FREE SEAT, MAKE PUBLIC) is phase 2; letting a client save is phase 3.

**A save is what host migration already carries.** A client that takes a
match over rebuilds it from the snapshot (`StateSync.encode_state`, which
carries how far the random stream has run, D105) and the year-by-year record
(`encode_history`, D118). A save is those two, written to a file, plus the
one thing the base game keeps between years outside `GameState`: which events
are left in each mood's bag (`EventPool`, D23). Nothing about StalkleHeads is
kept outside the state, so its saves need nothing extra. `SaveGame`
(`src/data/save_game.gd`) writes and reads it; `LocalSession.from_save`
carries the match on.

**A snapshot, not a replay.** Replaying from the seed would need every trade
in order, which nothing records, and any rule change would break every save.

**What is not saved, and why that is safe.**
- Whispers, shared and personal, and all the news: each peer works them out
  from the record, next year's kept draws and the player's id, never from the
  match's random stream (news_selector.gd). A loaded game hears exactly what
  it heard before, as long as seat ids do not change; they never do.
- Chat and NPC chat: per machine, never shared, and nothing in the market
  depends on them. A loaded game starts with empty conversations, as a rejoin
  does (D279). The owner agreed.
- The pipeline is not opened again on load (`open_match`): it would draw next
  year's earnings a second time.

**The file.** One file per save under `user://saves`, named by the MD5 of the
save name. The name is kept inside the file, so any text can be a name, and
two saves share a file exactly when they share a name. Godot's binary
encoding, after an `STALKS-SAVE` header, read with objects refused
(`get_var(false)`): the same reason as D41, since a file can be edited. **Not
JSON**: a JSON number is a double, and the random stream's position is a
64-bit integer that would come back wrong. Written to a `.part` file and moved
into place, so a failed write leaves the old save whole.

**What loads.** A save carries a `format` number. A save with another number
is listed, says why, and cannot be loaded. A save whose content this build
does not have is refused by the same checks as the wire: an unknown stalk, a
StalkleHeads content key that differs, an event in the bags this build does
not ship. A save from an older build with the same format and content loads.
If a rule changed since, the rest of that game may play out slightly
differently from how it would have; the owner accepted that.

**No tamper check.** A single player who edits a save cheats only themself. A
broken or edited file is refused with a reason.

**After play, 2026-12-22, the owner asked for two touches:** "Saved as" is
shown in yellow (the Theme's `Caution` variation, already used for notices)
so a save is clearly seen to have happened, while "Give the save a name." and
any refusal stay `Faint`; and the replace prompt's button reads **Cancel**
instead of "Keep it". The title screen's delete prompt was changed to
**Cancel** too, on the owner's yes the same day. All three touches passed by hand on
2026-12-23.

**A save file cannot run code, and the loader is not stricter than that.**
Asked by the owner, 2026-12-22: could somebody send another player a
malicious save? The file is read with object decoding off (`get_var(false)`),
which is the only way Godot turns data into code, the same rule as the wire
(D41); a file without the `STALKS-SAVE` header is not decoded at all. What a
crafted file *can* do was tried by hand that day: a list replaced by a number
is refused, but a player entry that is text, cash that is text, or a year's
record that is a number loads into a broken match with script errors, and
there is no size limit (the list reads every file whole). So the worst case is
a crash or a broken game on the machine of somebody who copied the file into
their own saves folder; nothing arrives over Steam. A checker of every field's
type and range was weighed (about two hours, plus a second description of the
format to keep in step) and **not built, by the owner's choice**. If it is
built later: required fields only for what the game cannot do without,
missing fields default as now so old saves still load, unknown fields
ignored, limits at the game's real maximums (no low cap on the year: a match
played on never ends), save files only (not the wire), and a test that a full
save of each mode passes it. Measured sizes that day: 22-39 KB for ten years
(one to ten players), 250-300 KB for 99 years with ten players.

**Owner decisions, 2026-12-22.**
- Saving is allowed whenever the escape menu is open: year 0, mid-year, the
  result screen, and a match played on past its end. There is no moment inside
  a year to guard against. A year is worked out in one call with no `await`
  (`LocalSession._advance`, `HostSession._advance`), so no click lands inside
  it.
- A save of the same name asks before replacing it. Deleting asks too, and
  says it cannot be undone. Both use the existing `ConfirmPanel`.
- A single-player save loads only as a single-player game, an online save only
  online. Each list shows its own kind. LOAD GAME is on SINGLE PLAYER only
  until phase 2.
- Online (phase 2): the host may start with held seats still empty. A player
  who comes later takes their seat back by Steam account, through the
  existing reclaim (D447). A player given a freed seat takes its money and
  stalks under their own name.

**Where it is on screen.** SAVE GAME is on the escape menu, above LEAVE TO
TITLE SCREEN, and opens a page like Settings: a name field, already filled
with the game and the year (`SaveGame.default_name`), a note, SAVE and BACK.
LOAD GAME is to the left of START. It swaps the settings for the list of
saves, built like the online game list (`SaveRow` copies `SteamLobbyRow`).
Each row has the name, what the game is (mode, year, players, loans or
margin), the day it was saved, LOAD and an X to delete. The X is the lobby
row's remove button. The approved mockup had a DELETE button under the list
with no way to choose a row, so it was replaced by the X on each row. The day
has no time, because with the time the second line was cut short. Every new
label is placeholder wording for the owner.

**A loaded finished match opens on its result screen**, where it was saved
from. JUST ONE MORE TURN is still on offer there. Anything else opens on the
board.

**Proved by `test_save_load.gd`.** A seeded match is saved to a real file and
loaded against freshly loaded content. Both copies then play on with the same
trades and are compared field by field, every year's record and every
player's whispers included. Covered: the base game, StalkleHeads, StalkleHeads
on margin, year 0, a finished match played on after loading, and a match
saved while played on. Checked against faults put back by hand: without the
random stream's position 7 tests fail, without the event bags 4. A test also
shows that a base-game save without the bags plays differently, so the
comparison is not vacuous. `test_golden_history.gd` is untouched and passes:
nothing in the year's rules changed.

**Confirmed in play 2026-12-22** (manual-testing.md CW): saving, replacing,
loading at the saved year with the same cash and stalks, a finished match
loading on its result screen and played on, a played-on save, deleting, and
a StalkleHeads margin game with its whispers unchanged.

**Rules this rules out.** Saving more state outside `GameState` without
putting it in `YearPipeline.draw_record`; the determinism tests would fail.
Changing the layout of a save without raising `SaveGame.FORMAT`.


### D453 - Saving and loading a hosted game: held seats (save-load phase 2)

**Asked by the owner, 2026-12-22**, after phase 1 (D452) passed in play. The
host of an online game saves it, and loading it opens a lobby where each
player's seat is kept for them.

**Who saves.** The host, once the match has started: `GameSession.can_save`
is true on a solo game and on a host past its lobby, false on a client.
A client holds every number but not the base game's event bags, so its save
would deal events again early; letting clients save is phase 3, once the
bags travel in the snapshot. A host's save is `SaveGame.KIND_ONLINE` and
lists only under HOST ONLINE; a solo save only under SINGLE PLAYER.

**Loading opens an invite-only lobby.** LOAD GAME on HOST ONLINE asks Steam
for a new lobby (the old one is gone), invite-only, with a place for every
saved seat, then `HostSession.from_save` builds the match: `take_over`'s
build with a lobby in front of it. The host keeps their saved seat, with
their current Steam account. Every other seat is away and **held**: kept for
the Steam account saved with it.

**Seats are claimed by Steam account, as a rejoin is.** An arrival whose
account (`Transport.account_of`, D447) matches a held seat is given it, with
its money, stalks and name. Nothing a client sends decides it. Nobody new is
created: the roster is the saved one. An arrival with no seat is turned away
("Every seat in that game is kept for the players who played it."), unless
the host has freed one.

**FREE SEAT** (`HostSession.free_seat`) clears a held seat's Steam account.
The next arrival with no seat of their own takes it, with its money and
stalks, under their own name, and it becomes theirs to come back to. Its id
stays, so its years and whispers stay with it. Lobby only; never the host's
seat or a player who is here.

**START with seats held** (owner's decision): held players are away (D110)
and paid, charged and ranked as any away player is. A held player may join
after the start, through the same check. So may somebody into a freed seat.

**Leaving a loaded lobby keeps the seat.** In a new game's lobby a player who
leaves is forgotten (D48); in a loaded one their seat is held for them again.
A kicked player's seat is held too, and the host can then free it.

**MAKE PUBLIC** (`SteamService.make_lobby_public`, `setLobbyType` public)
lists the lobby in JOIN GAME. Strangers can still only take freed seats. It
is offered once, and only in a Steam lobby.

**A finished game loaded online** opens on its result screen when the host
starts, as a solo one does. Nobody can ready in it, so START waits on nobody.

**Direct connections** (the development overlay) have no Steam accounts, so a
loaded game's seats there have none: every seat is free from the start.

**Not verified.** Anything Steam does: whether an invite reaches an invite-
only lobby, whether a held player can find a started loaded game (its lobby
is hidden from the browser and their REJOIN GAME points at the old lobby, so
an invite is the only way), and whether `setLobbyType` on a live lobby lists
it. The rules are tested with `VouchingTransport` standing in for Steam
(`test_save_load_online.gd`).

**Confirmed in play 2026-12-22** (manual-testing.md CX), on two computers,
in Stalks Stalks Stalks and in StalkleHeads: the host's save, the loaded
invite-only lobby with the seat held, MAKE PUBLIC and joining from JOIN GAME,
the seat given back with its money and stalks, FREE SEAT and the seat taken,
and START with a seat held. MAKE PUBLIC on a live lobby therefore works. Still
not tried: an invite into the invite-only lobby, a held player returning after
the start, and a freed seat taken by a different Steam account.

**Placeholder wording**, for the owner: SEAT HELD, SEAT FREE, AWAY, FREE
SEAT, MAKE PUBLIC, the lobby's status lines, and the refusal above.


### D454 - Clients save too: the event bags travel with the match (save-load phase 3)

**Asked by the owner, 2026-12-22**, after phase 2 (D453) passed in play.

**The one thing a client lacked was the base game's event bags.** Every
client already held every number (D105) and the whole record (D118), but the
bags live in the host's year pipeline, outside `GameState`. A client's save
without them would deal events again early. So the host's snapshot now
carries `YearPipeline.draw_record()` under `StateSync.KEY_DRAWS`. It is added
in `HostSession._snapshot`, so it goes with every snapshot: a few event ids,
empty in StalkleHeads. Not sent only with the year: a client's copy has to be
whole whenever it is asked for, and the cost is small.

**A client saves from its own seat.** `ClientSession.can_save` is true once
the match is under way and a snapshot with the bags has arrived; SAVE GAME
then appears on its escape menu. The save is an online one. Loading it makes
that player the host, with every other seat held, the old host's included
(D453).

**A host from an older build** sends no bags, so its clients are not offered
SAVE GAME rather than writing a save that would play differently. An older
client ignores the new key. The key is not in the wire fingerprint (D351
hashes RPCs only), so the two builds still talk.

**It also fixes host migration in the base game.** A client taking a match
over used to start with fresh bags, so an event could come round again early
(the gap noted under D105). `HostSession.take_over` now takes the departed
host's bags from the last snapshot. A record this build cannot read leaves
fresh bags, as before.

**Proved by `test_save_load_online.gd`.** A base-game match and a StalkleHeads
match are played over the wire with trades. The host's save and the client's
save are each loaded, played on four years with the same trades, and compared
field by field, every year included. A new host's bags are compared with the
old host's. Checked against the fault put back by hand: with the bags left
out of the snapshot, the base-game comparison and the new host's bags both
fail.

**Confirmed in play, 2026-12-22.** The owner ran manual-testing.md CY on two
computers and reported every step passed.

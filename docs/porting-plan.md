# Porting Plan

Phased schedule for the port. Rules are in `game-rules.md`; structure is in
`architecture.md`.

**Status (updated 2026-12-14):**

- **Built:** Phases 0 to 7, every parity gap below, every Phase 8 follow-up
  except one, and the work under *Asked for after Phase 7* (StalkleHeads,
  messages and chat rooms, trader chat, the music player, one more turn, the
  News Flow Chart, writing news from a phone, the glossary, the market audit's
  rules, the bond's and the fund's Company pages).
- **Open:** the port is on a Steam beta branch; replacing the published game
  on the default branch is a separate decision
  ([publishing.md](publishing.md) §6).
- **Bot players** are done, in both games, alone and online (Phase 8, decisions.md D462).

**Scope comes from the original game, not from `game-rules.md`.** That document
specifies the economy exhaustively and says almost nothing about menus, settings, the
lobby browser or the pause menu — all of which are functionality a player notices.
`original-game-audit.md` inventories the whole of the shipped game and marks each
piece ported, changed or missing; its **§17 gap list** is the outstanding parity work
and is summarized below under *Parity gaps*.

**Ordering principle:** the economy is built and fully tested *before* any UI exists,
and networking comes *before* Steam. This is deliberate. The game is fundamentally a
random number generator with a scoreboard, so if the numbers are wrong nothing else
matters — and numbers are far easier to verify in a headless test than by clicking
through two Steam clients. Steam is last because it is the most
environment-dependent part and the least able to be automated.

Each phase lists what "done" means, so progress is never a matter of opinion.

Legend: 🖱️ = needs the owner's hands in the Godot editor. ❓ = needs a decision.

---

## The documentation gate

**No phase is complete until its documentation is updated.** This applies to every
phase below, in addition to its own stated criteria, and is not optional — see
decisions.md D20.

The bar: someone with no access to the original authors, no copy of the Unity source,
and **no AI assistance** must be able to read `docs/` and continue the work.

At each phase boundary, update:

- [ ] `porting-plan.md` — mark the phase done, record what was actually delivered
- [ ] `architecture.md` — any new layer, system or seam, and how it connects
- [ ] `decisions.md` — every decision taken, with its reasoning
- [ ] `game-rules.md` — any rule confirmed, changed, or still open
- [ ] `testing.md` — new coverage, and what remains untested
- [ ] `development.md` — any change to setup or workflow
- [ ] `glossary.md` — any new term
- [ ] `README.md` (in `docs/`) — the index, if documents were added

A refreshed visual code map is also worth publishing at each boundary, but the
markdown in `docs/` is the authoritative copy.

---

## Phase 0 — Scaffold ✅ Complete

Repo, `project.godot`, folder structure, `.gitignore`, strict-typing gate, docs,
smoke-test scene. Toolchain verified: import, typecheck, headless run, and
reproducible seeded RNG.

---

## Phase 1 — Economy core ✅ Complete

The heart of the port. **No scenes, no UI, no networking.** Pure GDScript in
`src/sim/` and `src/data/`, exercised entirely by headless tests.

**Delivered:** 1,024 lines of simulation across 14 files, plus GUT 9.7.1 and a
suite of **67 tests / ~12,600 asserts running in 2.4 seconds**. See
`docs/testing.md`.

**Build:**
- `GameSettings`, `StalkDefinition`, `SpecialEventDefinition` resource classes
- `GameState`, `StalkState`, `PlayerState`
- `MarketMood` with weighted bull/bear selection (7/12 bull)
- `PriceModel` interface + `RandomRangePriceModel`:
  - per-stalk range by mood
  - 10% contrarian move
  - long-game softening (>19 years, >49 years)
  - **inclusive** range endpoints
- The year pipeline: `advance_year()` running all ten ordered steps
- Splits (above 150, halve rounding **up**, double holdings)
- Bankruptcy (≤ 0, zero out holdings) — both passes
- Dividends (after splits, by mood)
- Net worth, rankings, tie-breaking
- Buy/sell validation against cash
- `YearResult` record and the year-history list

**Tests (GUT, headless) — the real deliverable:**
- Split at 151 and at 152; odd-price rounding up (153 → 77)
- No split at exactly 150
- Bankruptcy at 0 and below 0; holdings zeroed
- BERRY BONDS never moves, never splits, never bankrupts
- Dividends paid on post-split share counts
- Contrarian roll produces a gain in a bear year and a loss in a bull year
- Softening multipliers at 19/20 and 49/50 year boundaries
- Range endpoints reachable at both ends (the inclusive-range fix)
- Net worth with and without holdings, with price-0 stalks excluded
- Tie-break by cash; three-way tie means all win
- **Determinism:** same seed + same actions ⇒ identical `YearResult` sequence

**Done when:** a 10-year and a 99-year game can be simulated start to finish in a
headless test with zero scenes loaded, all assertions green. ✅ Met — both run to
completion, and a 99-year 10-player match is asserted year by year.

GUT was installed from the release zip rather than the Asset Library, so no editor
step was needed after all.

---

## Phase 2 — Loans ✅ Complete

Still pure, still headless.

**Delivered:** `LoanState`, `LoanRules`, `LoanYearChange`, wired into step 8 of the
year pipeline, with **41 new tests** (40 in `test_loan_rules.gd`, 1 added to
`test_trade_rules.gd`) taking the suite to **108 tests / 12,754 asserts in about 2.8
seconds**.

Two details recovered from the original that changed the math — the 11-year term
counter and the interest-only first year — are recorded in decisions.md D28, and the
reference schedule in game-rules.md §9.2.1 was **corrected** as a result. One-loan-
per-game is D27.

**Build:**
- `LoanState`
- Annuity minimum payment: `principal / a(n, 6%)`, truncated to `int`
- Max loan = 25% of net worth; minimum 100; one loan at a time; from Year 2
- Yearly processing: years decrement → miss penalties (×1.10, ×1.15, bankruptcy on
  third) → re-amortize → ×1.06 interest
- Payment validation: ≥ minimum, ≤ cash, clamped to balance, overpay allowed,
  partial rejected
- Re-amortization after payment over `yearsRemaining − 1`
- Loan balance subtracted from net worth
- Player bankruptcy: cash 0, net worth 0, holdings cleared

**Tests:** ✅ all passing
- `a(10, 6%)` payment: a 2,500 loan gives a minimum payment of 339; also 100 → 13,
  1,000 → 135, 10,000 → 1,358
- **The full schedule matches game-rules.md §9.2.1 year by year** — ten payments,
  landing at exactly 0, totalling 3,392 on 2,500 borrowed
- The first year is interest-only and counts no miss
- First miss (+10%), second miss (+15%), third miss (default) in sequence, with the
  default landing on the fourth year-end because the first year is free
- A penalty raises the minimum payment
- Minimum payment drifts by ±1 from truncation — asserted, not "fixed"
- Overpayment is clamped to the balance and lowers the subsequent minimum
- Partial payment rejected; payment above cash rejected; payment on a settled loan
  rejected
- One loan per game, even after payoff
- Loan deducted from net worth; a settled or defaulted loan is not
- The pipeline processes loans, reports defaults, and skips loans entirely when
  disabled

~~Holding the payment fixed instead of re-amortizing leaves a residue — a guard test
proving the annual re-amortization is actually doing work~~ — **dropped.** This
criterion was based on the incorrect schedule noted above. With the correct term
counter the minimum barely moves, so the test would prove nothing. Re-amortization
still matters for overpayment, which is covered.

**Done when:** every loan rule in `game-rules.md` §9 has a passing test. ✅ Met.

---

## Phase 3 — Content ✅ Complete

**Delivered:** ten `.tres` stalk files, each carrying its own events, plus
`ContentLibrary` (loader and validator) and **29 new tests** taking the suite to
**137 tests / 13,302 asserts in about 3.3 seconds**.

- Ten `StalkDefinition` `.tres` files with the exact stat blocks from
  `game-rules.md` §3
- 90 `SpecialEventDefinition` entries (45 bull, 45 bear), ported **verbatim**
  including flavor text, bundled onto their stalks (decisions.md D29)
- `ContentLibrary` loads the directory in a deterministic order (D30) and validates
  it, collecting every problem rather than the first (D31)
- Authoring instructions in `development.md` §6

The 90 events were imported by machine rather than retyped: the `SpecialEvent` lines
were extracted from the original source, parsed (three contain escaped quotes), and
the `.tres` files were written by `ResourceSaver`. The importer was then deleted — the
`.tres` files are the source of truth from here. Retyping ninety strings by hand was
exactly the risk worth avoiding.

**Done when:** a headless test loads all content, validates it, and confirms pool
sizes of 45/45 and ten stalks all starting at 100. ✅ Met, plus a cross-check that
every shipped stat block matches the documented table, and an end-to-end match played
from the authored content.

---

## Phase 4 — Single-player UI ✅ Complete

First visible game. Still **no networking at all** — driven by `LocalSession`.

**Delivered across two increments.** A complete solo game plays end to end from the
main menu, and the numbers on screen are asserted to match a headless run of the same
seed. 77 new tests take the suite to **214 tests / 13,524 asserts in about 3.3
seconds**.

### Increment 1

- `GameSession` (the interface the UI talks to) and `LocalSession` (offline,
  authoritative in-process) — `src/net/`
- `Palette` and a generated shared `Theme` — all color in one place
- Widgets: `StalkRow`, `HoldingRow`, `RankingRow`
- The gameplay screen: market board, holdings, standings, header with cash and net
  worth, special-event panel, buy and sell with **live validation and visible
  rejection**, ready-up, bankruptcy presentation, game-over message
- The throwaway smoke-test scene is deleted; the gameplay screen is now
  `main_scene`

### Increment 2

- Main menu with game settings: years (2–99), starting cash, loans on/off, and an
  optional seed. Player count is deliberately absent — meaningless solo, and it
  belongs to the Phase 5 lobby
- `Main`, a screen host that owns the session and moves between menu, play and
  result, so screens stay ignorant of each other
- Game-over screen: winner (or tie), final standings, how the player did against
  their starting cash, and the seed
- Loan panel: terms, maximum, status, borrow and pay controls, the escalating
  missed-payment warnings, and an **advisory, never blocking** payment prompt.
  Loans are now **on by default**
- Year summary line reporting dividends, splits, bankruptcies and loan interest —
  all of which previously happened invisibly
- The match seed on screen, in the header and on the result screen

### Layout fixes

The first increment's screen was reported as having five distinct layout faults. All
five were diagnosed by measuring the computed layout headlessly rather than by eye,
and all five are fixed with a scene test guarding the two that can regress silently:

| Reported | Cause | Fix |
|---|---|---|
| Text on stalks cut off | Name column got 199px; the longest name needs 289px | Fewer, narrower columns; dividends merged into one; ellipsis plus a tooltip (D36) |
| Everything shifts left when you buy | Board minimum widths totalled 1198 of 1248, so the stretch ratio could not apply and content changes moved the split | Minimums cut to 510/483; the ratio now governs |
| Rankings unreachable with several players | Standings had no scroll and no reserved height | Own scroll container with a minimum height |
| Special events push everything down | The panel was shown and hidden, reflowing the screen | Always visible with a placeholder (D37) |
| Dead space at top and bottom | An anchored `Control` root with a nested anchored `MarginContainer` | Container-rooted screens, no anchors (D35) |

A sixth fault was found while measuring and had not been reported: the board header
was misaligned from its rows by 20px, and by a further 8px whenever a scrollbar
appeared. See D36.

**Build:**
- Shared `Theme` resource; all colors and fonts in one place
- Widgets: stalk board row, holdings row, ranking row
- Gameplay screen: available stalks, your stalks, cash, net worth, year, mood,
  rankings, special-event display
- Buy/sell controls with **visible rejection feedback** — the original's silent
  failure is explicitly fixed here
- Ready-for-new-year flow and year-advance presentation driven by `YearResult`
- Split / bankruptcy / dividend presentation; **BANKRUPT!!!** overlay
- Loan panel: terms, max loan, minimum payment, advisory (never blocking) prompt
- Game-over screen with winner and final rankings
- Main menu with game settings: starting cash, years, loans on/off

**Done when:** a complete 10-year solo game is playable end to end from the main
menu, with no Steam and no network peer, and the numbers on screen match what a
headless simulation with the same seed produces.

✅ **Met.** A test plays a full match through the real controls, then plays the same
seed headlessly and compares every stalk price and the final net worth — the UI
invents nothing. Another starts from the menu, plays to the end, and checks the result
screen takes over.

**Known rough edges, deliberately left:** no sound, no pause or settings menu during
play, and no animation on a year advance — prices simply change. Sound and polish are
Phase 7.

### Done in Phase 5: confirm ending a turn with a loan payment due

Requested after play-testing in Phase 4, built during Phase 5 when it came up
again. Readying up with an unpaid loan now asks before it goes through, naming
the penalty it will cost.

This was **not** a change to the advisory rule in game-rules.md §9.5 — it is how
that rule should have been implemented. The rule is that the game must never
penalize a player for something it hid from them, while never taking the choice
away. A confirmation does both: it guarantees the player saw the consequence, and
they can still decline and take the penalty. The bottom-bar nag alone was easy to
miss, which is exactly the failure the rule exists to prevent. See D53.


🖱️ Heaviest editor phase. I'll write the scenes as text where the node tree is
regular, and give numbered click-by-click steps for theme authoring and any fiddly
container layout.

---

## Phase 5 — Multiplayer over ENet ✅ Complete

**Status: built, tested, and played.** The last gate, two people playing a match
over a direct connection, was met on 2026-11-15: two machines, Test A in
[manual-testing.md](manual-testing.md). What that session turned up is under
Phase 6, "Found by playing, fixed on 2026-11-15".

### Increment 1 — delivered

- `MatchAuthority` extracted from `LocalSession`, so one implementation of
  validate-and-apply serves offline and hosted play alike (D43). The existing
  `LocalSession` tests passing unchanged is what verified the move.
- `NetworkedSession`, declaring every `@rpc` once for both sides (D44).
- `HostSession`: peer-to-slot mapping, every request re-validated through the
  authority, redacted per-player snapshots pushed out, year results broadcast.
- `ClientSession`: a replica that asks and computes nothing.
- `StateSync`: hand-written encoding of built-in types only (D41), whole snapshots
  rather than deltas (D42), per-recipient redaction (architecture §5.3).
- `YeehawRules` plus the full request/notify/give/broadcast path — the first
  networked feature, working end to end in both directions.
- A one-process test harness (`tests/fixtures/net_harness.gd`) and 48 new tests —
  20 pure encoding tests and 28 with a real host and client over real ENet. With
  increment 2's screen tests the suite stands at **337 tests / 14,003 asserts in
  about 19 seconds**; the networked tests account for most of that time, since
  each opens a socket.

Two de-risking spikes ran before any of it was written, because the testing
approach depended on the answer: two ENet peers *can* coexist in one process, and
RPCs route both ways. The three non-obvious requirements that makes are recorded in
[architecture.md §5.2](architecture.md) and in the harness itself.

**Disconnect handling, corrected in place.** The first attempt kept a dropped
player in the match, which deadlocked the year: the all-ready gate counts every
player, so the remaining players could ready up forever. A dropped player now
leaves the active roster while their portfolio is retained for a later rejoin or
bot takeover. See D46 (superseded) and D47, and the owner-requested direction under
Phase 8 below.

### Increment 2 — delivered

- Menu with three paths: Solo, Host and Join. A joiner is not offered the match
  settings, because the host owns them.
- Lobby screen serving both sides: the player list with who you are and who is
  hosting, ready-up, and a Start button only the host sees. Start waits for
  everybody to be ready, and the host can remove a player who is holding the
  lobby up (D49).
- `Main` wiring — `host_match`, `join_match`, the lobby, and the swap into the
  playing screen when the match begins. A busy port or an unreachable host is
  shown on the menu rather than only logged.
- Roster built from arrivals rather than declared up front (D48), which removed
  the unclaimed-slot deadlock before it could be hit.
- Latecomers and a full match are refused *with a reason*, sent before the
  disconnect.
- 44 tests in `test_lobby_screen.gd`, driving the real controls.

**Found by actually playing two windows**, after the suite was green. Each one
was invisible to the tests for the same underlying reason — solo play hides
anything that depends on a second player:

- The client died on Start: a swapped-out lobby still reacting to the state
  broadcast that follows (D50).
- A kicked player stayed sitting in the lobby, with only a status line to say
  otherwise (D50).
- The board never acknowledged a Ready press, so a client could reach the match
  and find nothing responded at all (D51).

The lesson is recorded in D51: any control whose effect depends on another
player needs a test with a real second peer, because solo play will never show
the fault.

Yeehaw is now complete bar the sound (Phase 7, with the rest of the audio): one
button asks or gives, a pending request is synced match state, and the asker
cannot answer themselves. The confirmation before ending a year with a loan
payment due — outstanding since Phase 4 — is also in (D53).

**Still open in Phase 5:** nothing. The yeehaw *sound* was the last item and
arrived with the rest of the audio on 2026-11-15 (D72).

**Worth knowing: only one `Main` can hold a peer per process.** `Main` uses the
tree's default `MultiplayerAPI`, as a shipped game should, and a tree has exactly
one of those — so two `Main` instances in one process overwrite each other's
peer and both break. Two *sessions* in one process is what `NetHarness` does, and
it works only because each side gets its own subtree and its own API. That is why
the host-and-client handshake is tested at the session level while `Main` is
tested one session at a time.


**Build:**
- `HostSession` / `ClientSession` behind the existing `GameSession` interface
- `ENetMultiplayerPeer` transport; direct IP/port connection
- Server-side re-validation at every `any_peer` RPC entry point, including that the
  caller owns the player they act as
- All-players-ready gate for year advance
- Per-player private view: you see your own cash, holdings and loan, not others'
- **Yeehaw** — request, notify, give, broadcast sound
- Lobby screen: player list, ready-up, host starts

**Why Yeehaw first:** it is trivial logic that still needs a request, an authority
check ("not yourself"), and a broadcast to every peer. It exercises the whole RPC
path end to end while being impossible to get subtly wrong in a way that corrupts
the economy. It is also, per the owner, a critical feature.

**Done when:** two instances on one machine can play a full game together over ENet,
the host rejects a malformed or unaffordable client request, and both clients show
identical market state after every year.

Of those three: the rejection and the identical-market conditions are met and
tested (`test_networked_session.gd`). Two instances playing together is now
*possible* — menu, lobby and transport are all in place — and was done by a
person on 2026-11-15, which is what the suite cannot prove (see the note on one
`Main` per process below). **All three are met.**

---

## Phase 6 — Steam ✅ Complete

**Status: complete, on a Steam beta branch, not on the default branch.** Two Steam
accounts on two machines have played full matches since 2026-11-15, including
rejoin, host migration and the rematch (manual-testing.md B6 to B8). On
2026-11-20 the port went up as a beta branch and was played from two real
installs; Steam invites, host migration and rejoining all worked
(manual-testing.md, "Known gaps"). Replacing the published game on the default
branch is a separate decision, not a build step; see
[publishing.md](publishing.md) §6.

Full detail, including the setup steps, is in
[steam-integration.md](steam-integration.md). In short:

- **Done:** the transport seam (D56). `HostSession` and `ClientSession` are
  handed a `Transport` and never build one, so Steam is now a swap as a property
  of the code rather than a claim. Proven by `test_transport.gd`, which stands
  both sides up on a transport that is not ENet.
- **Done:** researched which GodotSteam build to use. **GDExtension v4.24-gde**
  (Steamworks 1.65), from **Codeberg** — the GitHub repo is archived.
- **Done:** App ID decided (1821800, D57), the GDExtension installed and
  committed (D58), and the achievement catalog pinned against the backend.
- **Done:** `SteamService`, `SteamTransport` and the lobby browser. Verified
  live on one machine — Steam starts, a real lobby is created, and the
  transport turns it into a working `SteamMultiplayerPeer`. Nothing in the
  economy, the RPCs or the lobby flow changed to accommodate it, which is what
  the transport seam was for.
- **Done:** two Steam accounts in one lobby, playing. Confirmed by the owner
  on 2026-11-15: lobbies are findable and joinable, Steam persona names load,
  the host can kick, and the whole game plays through. A kick takes a few
  seconds longer to land than over a direct connection, which is Steam's lobby
  callback latency and was left alone.
- **Fixed after that session:** the title screen's settings never reached a
  Steam match, so every Steam game was played with loans off whatever the
  player had chosen (D62). The browser now states what HOST would start.
- **Done:** Steam invites, both directions. The lobby's INVITE button opens
  Steam's own friend picker, an invite accepted while the game is running
  joins that lobby, and one accepted while the game is **closed** launches it
  with `+connect_lobby` and joins from there. Invite-only lobbies too, which
  was the last setting in game-rules.md §2 without an implementation. See
  decisions.md D69.

  **Half-tested, and the other half cannot be tested here.** Confirmed on
  2026-11-15: the INVITE button appears only for an online game, Steam's
  friend picker opens, an invitation is sent and arrives, and an invite-only
  lobby is absent from the browser. *Accepting* an invite could not be tried
  — Steam launches whatever is installed for App ID 1821800, which is the
  published Unity original (D57). That needs a Steam branch upload, not a code
  change. **Since done:** the beta branch went up on 2026-11-20, and invites
  worked between two real installs of it.
- **Done:** achievements. `AchievementRules` decides what a match earned and
  `AchievementReporter` tells Steam, including the four lifetime counters.
  28 tests cover the thresholds. **Deliberately untested against Steam**: the
  App ID is the published game's, so trying one would unlock it for real on
  the tester's account. See decisions.md D70.
- **Still open:** the four Steam *stat* names (`sss_wins`, `sss_loses`,
  `lifetime_networth`, `sss_yeehaws`) have never been checked against the
  partner backend. They are unambiguous in the original's source, but a wrong
  stat name fails the same silent way a wrong achievement name does.

### Found by playing, fixed on 2026-11-15

A two-machine direct-connection game (Test A in
[manual-testing.md](manual-testing.md)) and a two-account Steam game between
them turned up five things. All are fixed and covered by tests:

| What was wrong | Fix |
|---|---|
| Losing the host mid-match left the client on a board that answered every click with "Not connected" | The playing screen now reports a lost connection and `Main` returns to the title screen with the reason (D61) |
| A player leaving mid-match simply vanished from the host's standings | The host is told who left (D61) |
| A Steam match always had loans off | The title screen was rebuilt: one Create Game panel, with single player, host online and host locally as choices on it (D65, replacing the same-day D62) |
| The bottom bar was taller at year 0 than afterwards | It reserves its tallest shape permanently (D63) |
| No way out of a match but closing the window | Escape backs out, asking first when a match is running (D64) |

Two smaller things came out of the same session: the minimum loan payment is
now shown under the **LOAN** button, and that button reads **PAY LOAN** for as
long as anything is owed — both of which were the Phase 7 items recorded on
2026-11-14, brought forward because they were asked for again.

One documentation fault was found too: the A5 step in
[manual-testing.md](manual-testing.md) said a player's net worth changes when
they buy. It does not — buying converts cash into shares at that moment's
price — and the table has been corrected.

⚠️ **A correction to the note below.** The `callable_method_pointer.h` —
`callable_mp.h` rename in Godot 4.7 breaks the **module** build, which compiles
against engine headers. The GDExtension binds through the stable GDExtension ABI
and its releases say "4.4 and up" with no 4.7 caveat. Unconfirmed by running it;
see steam-integration.md 2.

**Build:**
- GodotSteam **GDExtension** v4.24-gde or newer, from Codeberg
- Steamworks SDK placed locally, gitignored
- `SteamMultiplayerPeer` swapped in for ENet — no game-logic changes
- Lobby create / browse / search / join, invite-only lobbies, Steam invites
- Steam profile names in the lobby
- Achievements (25 IDs, one canonical casing each, verified against the partner
  backend)

**Done when:** two Steam accounts can find each other through the in-game browser
and through a Steam invite, play a full game, and unlock at least one achievement —
while single-player still runs with Steam closed.

⚠️ **Two of those cannot be met on a development machine**, both because of
D57. *Accepting* an invite needs the port to be what App ID 1821800 installs,
which means a Steam branch upload. *Unlocking an achievement* can be done here
but would award it for real on the tester's account, so it is being left
alone. Everything else in this phase is built and tested. Read Phase 6 as
complete **pending an upload**, with those two as what the upload is for.
The upload went to a beta branch on 2026-11-20 (see the status line above).

The upload itself is now prepared rather than described: a `Windows Release`
export preset, `tools/steam_upload.ps1`, and [publishing.md](publishing.md)
with the partner-site steps. Used for the beta branch on 2026-11-20.

🖱️ Owner needed for: Steamworks SDK download from the partner site, app ID decision,
and testing with a second Steam account.

✅ Decided: **reuse App ID 1821800** (D57), which means all 25 achievements
carry over and the partner backend owns their exact names. **GodotSteam
GDExtension**, not the module build and not Foundation for Steamworks — see
[steam-integration.md](steam-integration.md) 2.

✅ Also settled: both singular "one game" achievements are `Title_Case`
(`SSS_Win_One_Game`, `SSS_Lose_One_Game`), read off the backend. The four Steam
*stat* names are still unverified, though unambiguous in the source.

---

## Phase 7 — Polish ✅ Complete

- ~~Sound: bull, bear, bankruptcy, yeehaw~~ — **done 2026-11-15** (D72).
  **2026-12-04:** four recorded yeehaws replace the original's one, picked at
  random and the same for every player (D333).
  The original's seven effects are in `assets/audio/`, copied on the owner's
  instruction after the licensing question was put to them. A mood plays two
  clips layered and a bankruptcy plays glass and a scream once per year, both
  as the original did. A volume control followed the same day (D74): a
  **SETTINGS** tab beside Create Game and Join Game, with a slider that
  previews what it is doing, as the original's did.
- ~~Loan button: minimum payment underneath, "PAY LOAN" whenever a loan is
  outstanding~~ — **done 2026-11-15**, brought forward after a second request
- ~~Esc as a way out of a match~~ — **done 2026-11-15** (D64)
- ~~Settings persistence and tidy quit handling~~ — **done 2026-11-15** (D71).
  `user://settings.cfg` holds the effect volume, and closing the window now
  shuts the Steam lobby and the peer instead of vanishing. Match settings are
  deliberately **not** remembered — the first version did and it was removed
  the same day; D71 says why. There is no pause menu and no settings screen
- ~~Error and edge-case presentation~~ — **done 2026-11-15** (D74).
  Network failures say what went wrong instead of carrying a bare code, and a
  damaged install names what a player can do about it instead of pointing at
  a log they cannot open
- ~~Export presets and a Windows build, excluding `steam_appid.txt`~~ —
  **done**. `export_presets.cfg` has excluded it since the preset was written
  (Valve's guidance is that it is a development-only file) and builds have
  been produced from it all through Phases 6 and 7. A second preset,
  **Windows Release**, was added on 2026-11-16 (D75): no debug symbols, no
  test suite, its own output folder. See exporting.md and publishing.md
- ~~Year history retained and inspectable~~ — **done 2026-11-15** (D73).
  The result screen has a **YEAR BY YEAR** tab beside the final standings: one
  row per year with its mood, what you were worth at the end of it, and what
  the market did. Nothing new crosses the wire — every machine already kept
  the history. Not available *during* a match; that is a layout question and
  the board is full

---

## Asked for after Phase 7, and built

Not port work — the original did none of it — and not big enough to be a phase.
Kept here so the record of what exists stays in one place.

- **A studio splash** — **done 2026-11-16** (D93). The Glacial Lake Studios
  logo fades in, holds and fades out before the title screen, skippable by any
  key or click, and skipped entirely when the game was launched into a lobby or
  by a development flag.
- **An optional CRT effect** — **done 2026-11-17** (D94). A tick box in
  Settings draws the whole game through a shader ported from a Unity one the
  owner wrote for another project: barrel warp, scanlines, colour bleed, beam
  glow, vignette. Off by default, remembered between sessions, and reaching
  nothing else in the game — one `CanvasLayer` over the top.

  **It has no phosphor mask**, which the Unity original does have. That needs
  monitor-pixel density and this game renders at 640x360. Getting one means
  rendering into a `SubViewport` and displaying that at window size, which is
  the same restructure the unfinished half of **D85** needs — the resolution
  dropdown doing nothing in fullscreen, and the final stretch filter being out
  of our hands. If either is ever picked up, they are one piece of work.

  **2026-12-04 (D341):** after D96 made it possible, a phosphor mask was built,
  compared and turned down (a grid at 720p). The scanlines became beams whose
  width depends on brightness, after crt-geom, which keeps bright text more
  whole.

- **"Jiggle Physics", a gag setting** — **done 2026-12-14** (D433). One
  Settings row after CRT: a tick box and a strength slider, greyed while
  unticked. A click or a scroll sways what was clicked, and its neighbors more
  weakly, for half a second (D434, D435); the controls never move. Off by default
  and free when off.
- **"Colorblind Mode"** — **done 2026-12-24** (D456). One tick box in Settings,
  after CRT, that shows the game's reds as magentas. Off by default, and the
  picture is then exactly what it was.
- **The PERFORMANCE tab** — **done 2026-12-26** (D458). What each stalk cost the
  player and what it has made or lost, on a tab of its own in StalkleHeads and in the
  hover on a holding in both games.
- **The display path rebuilt** — **done 2026-11-17** (D96). The game is drawn
  into a `SubViewport` at 640x360 and enlarged by a whole number to fit the
  window. This is what let the CRT effect run at the monitor's resolution,
  which was the fix for text that came out blurrier on some rows than others.
  Godot's own stretch settings are off and must stay off.

  Two rungs left the resolution list with it: 960x540 and 1600x900 are 1.5x
  and 2.5x the picture, the only two the new path cannot fill.

  **Still not done, and now unlikely to be:** the resolution setting does
  nothing in fullscreen, because the monitor's size is the window. D85's half
  of that is closed by D96 saying plainly that a 640x360 game has one picture
  size.

- **A panel for the year's news** — **done 2026-11-17** (D101). The special
  event was only ever shown in the strip along the top of the board, where it
  was easy to miss. It now also comes up in the middle of the screen when the
  year turns, dimming the board until it is closed. Every year, including the
  ones with no event.

  The strip went back to two lines with it, and the yeehaw corner back to a
  name rather than a sentence: both had been widened or heightened earlier the
  same day trying to make the strip carry the whole description on its own.

- **A shared music player** — **built 2026-12-01** (D287-D297), manual test
  BB passed 2026-12-02. A MUSIC tab in StalkleHeads plays the owner's soundtrack on
  every machine; anybody can play, pause, skip, reorder or shuffle, through
  the host. Volume, mute, a level meter and an equalizer are each machine's
  own, and so is LO-FI, a bitcrusher. The music files are not in the
  repository (D287). Full record in
  music-player-plan.md.
- **StalkleHeads**, an additive game mode — **built 2026-11-21 to
  2026-11-28** (D128 onward, phases S0 to S9). Prices come from a simulated market of
  companies with earnings, industries and news. Full record in
  stalkleheads-design.md; tuning in stalkleheads-tuning.md. Trading on margin
  in it followed on 2026-11-29 (D265-D274, margin-trading-study.md).
- **Private messages** — **built 2026-11-23** (D192-D198). A MESSAGES tab in
  StalkleHeads: player to player, ALL PLAYERS, notes to yourself, blocking.
  Relayed by the host and never part of the match.
- **Messaging the desk traders** — **built 2026-11-29** (D240, D256-D263,
  D298). Replies are lines the owner writes, picked by rules; most are still
  placeholders. Full record in npc-chat-feasibility.md.
- **A bar over each chat, and chat rooms** — **built 2026-11-30 to
  2026-12-01** (D275-D286). Full record in messages-chatrooms-plan.md.
- **Just one more turn** — a finished match can be played on. Solo **built
  2026-12-02** (D308), networked **built 2026-12-03** (D332, the host decides);
  manual tests BI and BN passed. Full record in one-more-turn-plan.md.
- **The News Flow Chart** — **built 2026-11-27 to 2026-11-28** (D223,
  D241-D244). A Godot editor tool for writing StalkleHeads news as chains of
  news items joined by arrows, worked out from each item's `requires` list.
  Full record in news-flow-chart.md.
- **Writing news from a phone** — **built 2026-12-06 to 2026-12-07**
  (D356-D369). A page on GitHub Pages shows the news coverage report and a
  form; saving runs a workflow that builds and checks the line with the
  game's own code in headless Godot and commits it. Full record in
  plans/web-news-editor.md; setup in development.md.
- **A glossary of financial terms** — **built 2026-12-13** (D414-D428). A
  GLOSSARY page in the escape menu, with standard definitions from
  Investor.gov where it has the term. Windows' help cursor shows over a
  glossary term, and a right-click opens the glossary at that term.
- **The market audit's rules** — **built 2026-12-10 to 2026-12-13**
  (D383-D391, D400, D401, D410, D429). Changes to how StalkleHeads prices,
  dividends, the index and the bond's rate move, from a measured audit of
  many seeded matches. Full record in stalkleheads-market-audit.md.
- **Company pages for BERRY BONDS and My Mutuals and Me Inc.** — **built
  2026-12-12** (D403-D409). The bond's page shows its rate; the fund's shows
  the companies in it. Both show NPC ACTIVITY.

---

## Parity gaps — unscheduled

Phases 0–7 delivered the whole economy and a playable game over Steam, but an audit
of the original on 2026-11-16 found functionality the port does not have. These are
**port work, not new features**: the original did each of them.

Full detail, with suggested scope for each, is in
[original-game-audit.md §17](original-game-audit.md). Not repeated here, so there is
one list rather than two that can disagree. In rough order of how much a player would
miss it:

| # | Gap | Decision |
|---|---|---|
| 1 | ~~No in-game pause menu~~ | **Done 2026-11-16.** Escape opens Back to the Game / volume / Leave to Title / Quit to Desktop |
| 2 | ~~No quit button anywhere~~ | **Done 2026-11-16.** On the title screen and the pause menu |
| 3 | ~~No fullscreen toggle, and no resolution dropdown~~ | **Done 2026-11-16.** Dropdown of exact 16:9 sizes the monitor can show, fullscreen toggle, revert countdown. See D85 |
| 4 | ~~The host cannot choose a player limit~~ | **Done 2026-11-16.** Max players 1-10 on Host Online, applied as the Steam lobby limit and enforced for direct connections. D87 |
| 5 | ~~The lobby browser omits the year limit and whether loans are on~~ | **Done 2026-11-16.** Years, starting cash and loans published as lobby data and shown on the row. D88 |
| 6 | ~~No search box in the lobby browser~~ | **Done 2026-11-16.** Filters as you type, and does not stick across refreshes |
| 7 | ~~No Steam avatars on lobby rows~~ | **Done 2026-11-16.** A player carries a Steam id; the lobby row shows the portrait. D92 |
| 8 | ~~No supporter DLC thank-you message~~ | **Done 2026-11-16.** Steam DLC ownership, App ID 1856290. D91 |
| 9 | ~~The final board cannot be inspected after the result screen appears~~ | **Done 2026-11-16.** View board on the result screen, BACK TO RESULTS on the board. D90 |
| 10 | ~~**The window is resizable and nobody chose that.**~~ | **Done 2026-11-16.** `window/size/resizable=false`. See audit §17.10 |

**Every gap on this list is to be ported.** "Port it — no choice to make" means the
original had the thing, the port does not, and restoring it needs no decision from
anybody: build it as the original had it. It does **not** mean the item was dropped.
The rest were decided on 2026-11-16; those decisions are in
[original-game-audit.md §20](original-game-audit.md) and in each gap's own entry under
§17. Gaps 3 and 10 together revise **D40**, which chose integer scaling without
settling either the resolution list or the window policy.

Every decision recorded in the audit still needs a `decisions.md` entry when its work
is scheduled. The audit is where the answer was captured, not where it belongs
permanently.

---

## Phase 8 — Requested follow-ups, after the port ships

Things the owner has asked for that are **not** port work: the original did
none of them. First recorded as three items deliberately not started, so the
port ships first; more were added as they were asked for. **All are built except
the bot**, which has no plan and no date.

### Public holdings — seeing who owns what — **done 2026-11-18**

**The membership half shipped first** (D103): a stalk's row opens a panel
listing the players holding it. **The amounts followed on 2026-11-18** (D105),
not because the feature asked for them but because host migration did - a new
host continues the match from a client's copy, and a redacted copy is not a
match. The owner settled it in one line: secrecy is not important in this game,
integrity is.

So the wire now carries every player's cash, holdings and loan schedule, and
the `GameSettings` toggle below is settled rather than outstanding: there is no
toggle, and the book is open. What the **screens** show is a separate question
and unchanged - the Investors panel still lists names without amounts, because
that is what it was designed to say.

**Rankings tooltip, done 2026-12-04 (D336).** Hovering a player in the
rankings lists which stalks they own (tickers in StalkleHeads), never how many.
Live during the year, also on the game-over rankings, BERRY BONDS left out. No
wire change: the data was already on every client. A broader plan (`0b51024`)
was drafted and reverted the same day (`130e5f8`); this is the only part built.

**Margin events announced to everyone, done 2026-12-04 (D339).** Margin calls,
forced sales and wipe-outs now show to every player, in a MARGIN CALLS section of
the year in review. This reverses D270's privacy. The owner chose the placement
from rendered mockups of four options. No wire change: every player's records were
already on every client. The wording is placeholder. The same day, the lobby
list row now reads "Start $X", "Loans" / "No loans", and "Margin" / "No margin"
for StalkleHeads.

**The year's news scrolls, done 2026-12-05 (D342).** A long year ran off the
screen. The title and the year in review's heading now stay at the top, the
buttons at the bottom, and the rest scrolls, with a bar only when needed. New
bright rules sit under the heading and between the review and the event.

**HOLDINGS shows STALKS while owing, done 2026-12-05 (D343).** EQUITY % is NET
over the stalks' value, which only the MARGIN dialog showed. A STALKS line now
shows while anything is owed, the lines read CASH, STALKS, MARGIN OWED, NET,
EQUITY %, BUYING POWER, and EQUITY %'s tooltip starts "NET ÷ STALKS".

**The news panel tidied, done 2026-12-05 (D344).** A dark rule between a
headline and its text; the year in review's sections on one three-column grid
(the panel 4 characters wider); "Year N sentiment" now reads "Year N momentum";
an outlier's figure is its tooltip, so a cut-off desk pick can be read.

**The year in review's companies are links, done 2026-12-05 (D345).** A
company in the four outlier lines is underlined; a click closes the news and
opens its page, and the Market tab's copy does the same. A figure's tooltip now
shows only when it is cut off.

**Chained news plays once per run, done 2026-12-05 (D347).** A follower no
longer repeats on its own: it plays once each time what it requires is shown,
and a start is held until every link after it has played, with no time limit.
A freed start does not jump the bag. Every news line has a **Plays Once**
checkbox. Scope grew once during the work: Plays Once was asked for midway.

### Quitting to desktop mid-match asks first — **done 2026-11-19**

Asked for 2026-11-19, from play. The pause menu's **Exit to Desktop** closes the
game on the press, with no confirmation, while **Leave Game** right above it
asks before going back to the title screen. A misclick ends the session.

**Why it was built that way, and why that reasoning does not hold here.**
`Main._notification` deliberately does not ask when the window's X is clicked:
a confirmation in front of a window that is already going away is an argument
with somebody who has finished (D71). That is right for the X and wrong for a
button inside a menu, which sits two pixels from one that *does* ask and is
reachable by accident.

**It should be the same question the leave button asks**, through the same
`ConfirmPanel` — `Main._ask_about_leaving` is the shape to copy. Note that
rejoining exists now, so quitting to desktop mid-match is no longer the end of
your game: the wording should not say it is, and the title screen will offer
**REJOIN GAME** when they come back (D111).

Delivered: `Main._ask_about_quitting` raises its own `ConfirmPanel` - not the
leave prompt's, because a shared panel would need its `confirmed` handler
swapped on every ask - and `PauseMenu` closes on the press so the question is
not asked from behind it. The window's X and the title screen's button are
unchanged and deliberately so. Seven tests in `test_pause_menu.gd`. See D117.

### Saving and loading a game — **all three phases confirmed in play 2026-12-22**

Asked for 2026-12-22. Phase 1, built: the save file and a single-player game.
SAVE GAME on the escape menu and LOAD GAME on the title screen, with the
determinism tests that prove a loaded game is the same game. Phase 2, built
(D453) and passed by hand in both modes (manual-testing.md CX): online saves, with the
host loading into an invite-only lobby that holds each player's seat, FREE
SEAT and MAKE PUBLIC. Phase 3, built (D454), passed by hand 2026-12-22
(manual-testing.md CY): clients save too, because the base game's event bags
now travel in the snapshot, which also mends host migration's bags. See
D452 and architecture.md §5.10. Phase 1 passed by hand: manual-testing.md CW.

### Rejoining a match you were already in — **done, confirmed in play 2026-11-19**

Asked for 2026-11-18, after host migration, which is what made it cheap.

**Delivered.** REJOIN GAME at the right-hand end of the title screen's bottom
row, opposite QUIT TO DESKTOP, shown only when this machine has an online match
to go back to. Pressing it joins the remembered Steam lobby and the host's
existing reclaim path seats the player back on their own slot.

Two halves, and the second was the work:

- **The route.** `src/data/last_match.gd` writes the Steam lobby id to
  `user://last_match.cfg` when a match reaches the playing screen, and
  `Main` offers it, joins it, lands on the board, and reports every failure as
  a sentence on the title screen. Deliberately not in `UserSettings` (D71 and
  D111). A rejoin does **not** forget the record on failure; the match ending
  does.
- **The economics of being away**, which contradicted the model and had to
  replace it. `PlayerState.is_away` keeps a dropped player **in**
  `state.players` — paid their dividends, split and bankrupted with their
  stalks, charged their loan, a missed payment for every year gone, ranked in
  the standings and able to win — and takes them out of the ready gate instead.
  That is the owner's spec ("the game goes on without you and your position is
  still affected"; "tough but fair"), and it amends D47, which had fixed the
  same deadlock by removing them from the economy. See D110 and game-rules.md
  §4.6.

Three things fell out on the way: `HostSession` now keeps one roster instead of
two, a join Steam refused reports itself instead of failing in silence (D112),
and a typed-array fault on the result screen's defensive branch is fixed (D113).

**Confirmed working over Steam on 2026-11-18**, first try, and the liveness fix
on 2026-11-19 (manual-testing.md B6a-B6i). Two faults came back from those runs
and both are fixed. The title screen went on offering a game that had ended,
because remembering a lobby was treated as knowing it was alive: Steam is now
asked before the button appears and every five seconds while the menu is up
(D115). And a player coming back through any route other than the button was
seated correctly and then stranded on a lobby screen, because the welcome never
said the match had begun (D116).

The round trip has been played through a migration: B rejoins A's match, A then
quits, B takes the match over, and A rejoins the match **now hosted by B**.

**The rest is not verified in play.** Everything that talks to Steam needs two
accounts on two machines; see manual-testing.md B6. The economics, the ready
gate and the `Main` orchestration are unit-tested — `test_away_players.gd` (20),
`test_main_rejoin.gd` (21), and additions to `test_host_migration.gd` and
`test_networked_session.gd`. What the code establishes and Steam has to confirm
is that an unlisted lobby really does admit a returning client.

**Steam's half was run on the beta build on 2026-11-20.** Steam's friends-list
"Join Game" works for an ordinary online game and is not offered for an
invite-only one, which is what an invite-only lobby means. The game's half: that
route goes through `Main.join_online_game`, and since D116 a reclaiming peer is
told the match is under way, so it lands on the board rather than on a lobby
screen. See manual-testing.md B6j.

#### What was written before it was built, kept for its reasoning

Asked for 2026-11-18, and **to be done after host migration is working**, not
instead of it.

**The distinction that matters.** A player who was in the match and lost it -
quit, crashed, dropped - should be able to get back into it. A player who was
*not* in it should not, and the host must not be able to invite one in after
the start either. Those are different things and were briefly conflated into
one; the owner wants the first and not the second.

**The mechanism already exists**, because host migration needed it.
`HostSession._slot_to_reclaim` matches an arrival's Steam ID against the
roster and gives them back the seat they left with the cash, holdings and loan
still on it; anybody not on the roster is turned away with a reason (D105).
The lobby also stays joinable while a match runs so such an arrival is not
stopped by Steam before the host can decide (D106).

**What is missing is a way to arrive.** A running match is deliberately absent
from the lobby browser, so a returning player has no route to it from inside
the game. Steam's own friends list should already offer "Join Game" on a
friend who is in a joinable lobby, which arrives as `Steam.join_requested` and
is already wired to `Main.join_online_game` - that wants confirming in play
before anything is built on top of it.

If it does work, this may need no new UI at all. If it does not, the natural
in-game form is the title screen remembering the last lobby and offering to
return to it - **not** an invite from the host, which is the thing that was
explicitly not wanted.

### Host migration — **done and confirmed in play 2026-11-18**

Not in the original either, and asked for on 2026-11-18. When the host leaves a
Steam game, the lobby or the match carries on with somebody else hosting.

Delivered: `LobbyMigration` for who takes over (D104), `HostSession.take_over`
for continuing a match from a client's own copy, reclaiming a seat by Steam ID
— which is also the rejoin D47 deferred — and the `Main` plumbing that polls
Steam and holds the match while it waits.

**Verified in play on 2026-11-18**, with two accounts on two machines, after
three failed attempts (D106, D107, D108). Three handovers in both directions,
one of a lobby and two of a match in progress; the logs are the evidence and
are the reason migration logs what it does (D108a). Each surviving player took
over and carried on, which is the thing that distinguishes a migration from a
game quietly continuing single-handed and is not distinguishable on screen.

**One branch has still never run: reconnecting to somebody else.** With two
accounts the survivor is always the one Steam promotes, so every real handover
took BECOME_HOST. The JOIN_NEW_HOST branch — Steam names a third player and
this one reconnects to them — exists only in `test_main_migration.gd` and needs
a third machine (manual-testing.md A9, steps 37-40).

Two things were deliberately left out and are recorded in D105: a cross-check
of the new host's first snapshot against what each client already held, and
anything on screen telling a waiting player what is happening. **The second is
done (D337, 2026-12-04):** the owner supplied the words, and a notice now sits
over the frozen screen until the match resumes or is given up on. The first is
still not built.

**A fourth fault came back from play on 2026-11-20, and is fixed: a handover
during the result screen.** A player reading the final standings when the host
left was put into a *lobby* for the match that had just finished — carrying its
name, and with a Play button that would have replayed the same market, because
the finished seed travels in the settings. `_migrating_in_match` was read off
the screen's class, and the result screen is not the playing screen. A finished
match is now carried over like any other, and which screen a migrated player
lands on is derived from the match rather than from the screen they were on, as
a three-way whose third branch nothing can reach yet (D122). It absorbed a
second fault — a migration from the final board left the player with no way
back to the standings — and amended D111, so a seat-holder may now return to a
finished match and see how it ended. The confirmation-prompt leak this made
reachable is D123.

**Play again does not exist in a networked match**, for the same report. It
called the single-player path, so it walked the player out of the game and, on
the host, tore the session down around everybody else. The original has no
rematch at all, so the button is hidden rather than rewired (D122). A
multiplayer rematch is a feature in its own right and is not built: the design,
its edge cases and its cost are written up outside the repository. *(Since built
the same day: "A rematch" below, D124.)*

**B7a, B7c and B7d confirmed in play on 2026-11-20**, two accounts on two
machines: the client stayed on the standings when the host left, the finished
game was gone from the browser and not offered as a rejoin, and an open "leave
the game?" prompt went away when the host's departure migrated the match.

### A rematch — **done, confirmed in play 2026-11-20**

Asked for on 2026-11-20 and not in the original, which ends a match with `Quit
Game`. The host reopens the lobby on a finished match, with the same settings
and a new seed; the players who want another game join it, and whoever does not
is not in the next match. A client can ask the host for one, which names them on
the host's result screen and decides nothing.

Delivered: `HostSession.offer_rematch` and the opt-in seating, four RPCs that
all carry nothing, the result screen's rematch controls, and the `Main` plumbing
that reopens the Steam lobby and shows the new lobby when a seat arrives.

Nobody can hold a rematch up and there is no timer, because the new roster is
built from arrivals rather than inherited — D48's rule, which is why no timeout
or result-screen kick was needed. See decisions.md D124 for the two designs that
were costed and rejected first, both of which failed on shared state about who
wants a rematch.

**Confirmed in play on 2026-11-20**, two accounts on two machines: asking and
being told, both players returning to the lobby and playing a new match with a
different seed, the host starting one alone after the client declined, and four
cases of a rematch lobby changing hands — the lobby migrating to the client when
the host leaves it, the new host offering a rematch of its own, and each side
finding the other's rematch lobby in the browser after going to the title
screen. Those four are manual-testing.md B8g.

One fault came back from that run and is fixed: a client learned the host wanted
another game only from a button quietly changing its label. The result screen
says it in words now, on the same line the host uses to name whoever asked.

Button wording is the owner's to write; what is there now is theirs.

### The original note, kept for its reasoning

Players should be able to see which stalks other players hold, and how much. The
owner's suggested shapes, any of which would do:

- a separate panel or menu listing holdings per player
- hovering a player in the rankings
- an eye symbol on a stalk row whose tooltip lists every holder and their amount

**What it changes.** This reverses part of the privacy model in
[architecture.md §5.3](architecture.md): holdings are currently redacted per
recipient and never put on the wire. Making them public is a change to
`StateSync.encode_player` — delete the redaction for `holdings` — plus the UI to
show them. Cash and the loan schedule are a separate question and should stay
private unless asked for.

**Do it as a `GameSettings` toggle, not a code change.** "Open book" versus
"hidden holdings" are genuinely different games, and the toggle costs almost
nothing while the alternative is choosing for everybody. Note the redaction tests
in `test_state_sync.gd` encode the current rule and will need to express both.

### Bot players — **done 2026-12-29**

Asked for by the owner. See decisions.md D462 to D465, and game-rules.md §18.

1. **Single-player, base game: done, confirmed in play.** A Bots box on the setup page, 0 to 9; the bots'
   decisions; saving, loading, PLAY AGAIN and "just one more turn" with bots.
2. **Single-player, StalkleHeads: done, confirmed in play.** Each bot blends two of the desk traders'
   strategies and holds a few companies. Bots are left out of whispers and the messages
   page. `tools/bot_report.gd` measures how bots do, in either mode.
3. **Online: done, confirmed in play** on one computer and in Steam lobbies. The host adds and removes bots in the lobby, up to the player limit. A
   person joining a full lobby takes the last added bot's place. In a loaded game's
   lobby, the host can free a bot's seat, or give a missing player's seat to a bot. Bots
   stay when the host leaves, and in saved games.
4. **Rematches: done, confirmed in play.** They bring the bots along.

No difficulty setting: the owner decided against one for now on 2026-12-29. Maybe in a
future release (decisions.md D465).

### A bot takes over a vacant slot — **not built**

Not for a player who leaves during a match: the owner decided against it on 2026-12-29.
A loaded game's lobby is the one place it happens (phase 3 above). A dropped player's seat is away and still
ranked (D110) instead.

When a player drops, a bot plays their position rather than the slot sitting empty.

Needs AI logic that does not exist yet — at minimum: decide whether to buy or sell,
pick a stalk and an amount, and ready up. Note that a bot must go through
`MatchAuthority` exactly as a human does, not mutate state directly, or it becomes
a second source of truth. The groundwork is already in place: D47 keeps a dropped
player's portfolio alive, so a bot has a position to take over rather than needing
one invented.

### A disconnected player rejoins and resumes — **done 2026-11-19**

A player who drops can reconnect and pick their own position back up.

**Built and confirmed in play on 2026-11-19** — see "Rejoining a match you were
already in" above, and D110-D117. Identity is the Steam ID, which is what made
it possible and what the note below correctly said was missing.

The one part still outstanding is **taking over from a bot**, because there are
no bots; that is the entry below this one.

### The original note, kept for its reasoning

**Deferred until after Steam, by the owner's call on 2026-11-14.** At the time
none of it was implemented, and an earlier version of this plan wrongly said
part of it worked: a latecomer is turned away once a match starts, so a vacated
slot could not be claimed at all.

What is missing is **identity**. The host cannot tell a reconnecting player from a
stranger, and handing a vacated slot to whoever turns up next would let any
arrival claim a dropped player's portfolio. Phase 6 brings Steam IDs, which is
what makes the claim checkable — match the reconnecting ID against the one that
vacated, and refuse otherwise. That is the reason to wait for Steam rather than
bolt something on now.

The groundwork that does exist: a dropped player's `PlayerState` is retained in
the host's roster with its cash and holdings (D47), so there is a position to
resume. Nothing reads it yet.

---

## Phase ordering rationale

| Choice | Why |
|---|---|
| Economy before UI | The game *is* its numbers. Headless tests catch rule bugs that clicking never would — and the original shipped with several. |
| Loans separate from Phase 1 | Self-contained, mathematically fiddly, and optional in-game. Worth its own tested slice. |
| Content after logic | Authoring 90 events is only safe once a validator exists to catch typos in 90 stalk references. |
| Single-player before multiplayer | Removes network variables while the UI is being shaped. Also a genuinely new feature — the original had no offline mode. |
| ENet before Steam | Proves the authority model with zero external dependencies, two windows, and no accounts. |
| Steam last | Most environment-dependent, least automatable, and a transport swap by design. |

---

## Future direction — not in this plan

"StalkleHeads" mode (earnings reports, industries, momentum, indices, charts, news
hinting at events) and JSON-authored custom stalks are **out of scope** for the port.

*Since written:* StalkleHeads was built after the port, as an additive mode
(*Asked for after Phase 7*, above). Custom stalks were built and then taken back
out (D119).

They are not, however, ignored: `architecture.md` §7 records the four decisions taken
now specifically so those features are additive later rather than a rewrite — the
`PriceModel` interface, market-wide read access in the price model, year history from
Year 0, and `id`-based content identity.

### Questions deliberately deferred to that mode's design

Not open questions for the port — settled for now, with the review scheduled:

- **Should a player be able to take more than one loan per game?** The port
  faithfully reproduces the original's one-loan-ever behavior, which appears to be
  an oversight on its part. Repeat borrowing would let a player compound leverage
  across a long match, which suits a deeper financial model better than it suits the
  faithful port. If both are wanted it should become a `GameSettings` toggle rather
  than a code change. See decisions.md D27. **Answered in StalkleHeads S3:**
  `GameSettings.multiple_loans_enabled`, off in the base game (decisions.md D159).
- **Should an event still fire when its target stalk is already bankrupt?** Currently
  skipped, because an event affects exactly one stalk and a dead target makes it a
  no-op. Once events also move an industry or the wider market, firing it for the
  sector effect may be right. The decision lives inside `EventPool` precisely so this
  can change without touching the year pipeline. See decisions.md D24. **Kept in
  StalkleHeads:** still skipped there, because no shipped event carries an industry
  or market effect yet (decisions.md D154).

The port ships the original game, faithfully and correctly, on a structure that can
grow into the bigger one.

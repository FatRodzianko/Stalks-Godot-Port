# Just one more turn — plan

**Status:** 2026-12-02. The owner answered §6. Single-player phases 1 and 2 are
built (decisions.md D308). Phase 3 (multiplayer) is a recommendation only and waits for the
owner's approval.

**What it is.** When a match reaches its final year, the player can keep playing
the same match: more years, on the same seed, with nothing reset, for as long as
they like. Nothing about the original match changes; the extra years are added on
the end of it.

**Read with:** `game-rules.md` §12 (how a match ends today), `architecture.md`
(the sim/session/screen split), decisions D81, D113, D122, D124 (the result screen,
the final board, play again, the rematch).

---

## 1. How a match ends today

The same in both modes. StalkleHeads does not have an end of its own.

1. Year N (the last configured year) plays normally. The ready button reads
   `Finish Year N` (`gameplay_screen.gd`, `_refresh_bottom_bar`).
2. When everyone is ready, one more year advance runs, into year N + 1, with
   trading closed (game-rules §12).
3. `YearSettlement.settle` sees `GameState.has_passed_final_year()`
   (`year > settings.max_years`), sets `state.is_over`, marks the result
   `is_final_year` and records `winners`.
4. The session (`LocalSession._advance`, `HostSession._advance`, or the client
   on receiving the year) emits `year_resolved`, then `game_over(winners)`.
5. Who listens to `game_over`:
   - `GameplayScreen._on_game_over` closes the loan panel and emits
     `match_finished`.
   - `Main._on_match_finished` forgets the rejoin record, marks a host's Steam
     lobby finished, and swaps to the result screen (`show_results`).
   - `AchievementReporter._on_game_over` awards the end-of-match achievements
     and adds to the lifetime stats. This happens **once** per match.
6. The result screen (`GameOverScreen`) shows the verdict and the standings, a
   HISTORY tab (one row per year), and these buttons:
   - PLAY AGAIN (solo only, D122)
   - REMATCH (networked, D124)
   - VIEW BOARD (the finished board, read-only, D81)
   - MAIN MENU
7. With `is_over` set, `MatchAuthority.set_ready` refuses with "The game is over."
   Trading is closed (`is_trading_open`), and so are yeehaws.

**What quitting does today.** Mid-match, Escape opens the pause menu (BACK TO THE
GAME, SETTINGS, LEAVE TO TITLE SCREEN, QUIT TO DESKTOP). Both ways out ask first,
then discard the session with **no summary**. The result screen is reached only
through `game_over`. A solo player who leaves early sees no end-of-game screen.

**The year-by-year history** is only on the result screen. It reads
`state.history`, which every machine already keeps (D118).

---

## 2. The design (single player)

### 2.1 Continuing

- The result screen gets one more button, **solo only**, the same rule as PLAY
  AGAIN: **JUST ONE MORE TURN** (Q2).
- The button calls a new `GameSession.continue_match()`, which goes to a new
  `MatchAuthority.continue_match()`:
  1. `state.is_over = false`
  2. `state.continued = true`, a new field on `GameState`
  3. `pipeline.open_match(state, rng)`, which is the existing hook. In
     StalkleHeads it draws next year's earnings because the final advance did not
     (§3.2). In the base game it does nothing.
- `Main` swaps the board back in (the same route as VIEW BOARD, but playable)
  and play goes on.

### 2.2 Ending again

- `YearSettlement.settle` ends the match only on the first pass of the limit:
  `has_passed_final_year() and not state.continued`.
- A continued match **never ends by itself**. `is_final_year` stays true only on
  the original final year's result, which is how history and the result screen
  find the real ending.
- `game_over` is therefore emitted once, at the real end. The achievement
  reporter, the rejoin record and the lobby marking all behave exactly as they
  do now. In continued years, the per-year achievement checks (`while_playing`,
  `for_year`) keep running as they do in any year. Nothing about achievements
  is changed.

### 2.3 What stays tied to the configured length

`settings.max_years` is **never changed**. Everything that reads it keeps the
original match's value, as the owner asked:

| Reader | What it does with `max_years` | Past the end |
|---|---|---|
| `GameSettings.softening_multiplier` | dampens yearly moves in long matches | unchanged |
| `CompanyState.replay_earnings`, `EarningsYearResolver.draw_company_earnings`, `RegimeRules.growth_damping`, `NewsSelector.expected_growth`, `WhisperRules.company_change_percent` | StalkleHeads growth tuning by match length | unchanged |
| `AchievementRules` (`SSS_MORTGAGE`, `SSS_CENTURY`) | match length | unchanged |
| `GameOverScreen` "after %d years" | detail line | reads the years played (§2.4) |
| `GameplayScreen` year label `Year: %d/%d` | display | `Year: %d` once continued (Q1) |
| `GameplayScreen` ready button `Finish Year N` | final-year wording | `Ready for New Year` in continued years |
| `MarketTab.mood_chart_text` | stops drawing at `max_years` | must read the last year played (§3.3) |
| `CompanyTab.chart_span_years` | minimum chart width | unchanged. Charts already grow past it |
| `EarningsYearResolver` step 14 `year <= max_years` | whether to draw next year's earnings | `or state.continued` (§3.2) |

### 2.4 Quitting a continued match (Q3, accepted)

- **The winner of the match is decided at the real end, and stays decided.**
  Solo, that is always "You win", so the verdict means little alone. It matters
  for multiplayer (§5). The achievement reporter has already been told.
- The pause menu gets a **RESULTS** entry, shown only in a continued match. It
  opens the result screen, brought up to date:
  - The detail line counts the years actually played.
  - HISTORY includes the extra years.
  - The continue button is offered again.
- LEAVE TO TITLE SCREEN and QUIT TO DESKTOP do what they do today: ask, then
  leave with no summary. A solo match has no rejoin record, so nothing else
  changes.

---

## 3. Risks, and their fixes

### 3.1 Integer overflow

**What overflows, measured in Godot 4.7.2:**

- Money is a 64-bit `int`. The largest value is 9,223,372,036,854,775,807.
- Past it, the value wraps silently to −9,223,372,036,854,775,808, with no error.
- A float too large for an `int`, including `inf`, converts to that same most
  negative value. This applies to `int()` and `roundi()`.
- A float itself overflows only past about 1.8e308. That gives `inf`, and then
  `nan`.

**Where it could happen.** These are the products and sums that grow with wealth:

- `TradeRules.net_worth` and `holdings_value`: `price * shares`, summed with cash.
- Dividends credited to cash, every year.
- `LoanRules.max_loan_for`: `int(net_worth * 0.25)`. `process_year_end`:
  `int(balance * (1 + rate))`. A loan cannot compound forever, because three
  misses bankrupt the player.
- Margin interest on `margin_owed`. Bounded by the call and the wipe-out.
- StalkleHeads `shares_outstanding` doubles at each split. `profit` and
  `fair_value` are floats, so they cannot wrap, but they come back to `int`
  through price.

Prices cannot run away:

- Base-game prices are held near 150 by the split rule (game-rules §6).
- StalkleHeads prices also split.

**So the realistic route to a wrap is a player's wealth**, through cash and
holdings. Prices are not the route.

**Measured: it does happen.**

- **The probe.** A scratch script, not committed, played real matches through
  `MatchAuthority` past the end:
  - 99-year settings, starting cash $69,420, 1,000 years.
  - The end check was suppressed by hand.
  - One player sold everything each year and spread the cash evenly over every
    stalk still moving.
- **Base game, 20 seeds.** Five runs peaked above 8.3e18, within 10% of the
  limit, and the three traced all wrapped:

  | Seed | Net worth passes 1e15 | Wraps | What wrapped |
  |---|---|---|---|
  | 1 | year 663 | year 939 | 8.9e16 shares of Mutuals at $101 |
  | 8 | year 677 | year 931 | 8.0e16 shares of Mutuals at $115 |
  | 14 | year 576 | year 767 | 4.3e16 + 3.7e16 shares of two survivors |

- **StalkleHeads, 19 seeds.** Three runs peaked above 8.2e18 and a fourth at
  6.8e18, so it gets there too, on the same timescale.
- **Where it breaks.** The first wrap is `price * shares` inside
  `TradeRules.net_worth`. Net worth went from +8.4e18 to −9.2e18 in one year.
- **What would break next.** The same multiplication in a sale's proceeds.
  Then cash itself: the year's dividend alone was 2.7e17.
- **Why it can happen.** A stalk that survives pays dividends year after year.
  A player who reinvests everything in the last survivors compounds without
  limit.
- **Why prices are not the route.** They stay near 100 to 150, held there by the
  split rule.
- **When.** The 99-year cap kept this out of reach. An endless match reaches it
  in about 770 to 940 years, which is a long time to keep pressing a button but
  is possible.

**The guard.** Saturating arithmetic at a ceiling, `MoneyRules.CEILING` (4e18):

- **Where.** The money products and sums that grow with wealth:
  - net worth and holdings value
  - a buy's cost and a sale's proceeds
  - dividends credited to cash
  - the loan limit (`int(net_worth * 0.25)`)
- **What it changes.** Below the ceiling, every result is identical to today.
  - So the golden history cannot move: its richest year is many orders of
    magnitude short of it.
  - At the ceiling, the value stops instead of wrapping to a huge negative.
- **Tests.**
  - The helpers at and around the boundary.
  - A player holding enough shares to pass the ceiling has a positive net worth
    and can still sell.

**Not covered by the guard, and noted.** Money text for a 19-digit figure is
wider than any label was laid out for. It is cosmetic, and only reachable after
hundreds of years.

**About the −3.7e15 figure from S9.** It came from the balance tool
(`tools/balance_report.gd`), not a match in the game:

- The tool is a mean over many seeds, and the tool's FOLLOW rebalances
  completely every year at no cost.
- A mean dragged below zero is what a few wrapped runs, like the ones above,
  would produce.
- It has not been traced inside the tool. The guard here makes the shared
  `TradeRules.net_worth` saturate, which the tool also calls.

**Future goal, the owner's idea (2026-12-02).** Recorded, not built:

- **Reaching the ceiling should set off a special event of its own.** The
  saturating guard is the detector.
- The plan is for `MoneyRules` to report that it clamped. The year settlement
  then records on the `YearResult` which players hit the ceiling that year.
- That is the hook such an event would hang from.
- What the event says and does is the owner's to write.

**Future goal, the owner's idea (2026-12-02).** Recorded, not built:

- If a player's net worth reaches the ceiling, that should set off a **special
  event** of its own.
- The saturating guard above gives this a clean hook: "this player's net worth
  hit the ceiling this year" can be recorded on the `YearResult` the year it
  happens.
- What the event says and does is the owner's to write.

### 3.2 Determinism

- Continuing draws from the **same match RNG**, picking up exactly where the
  final year left it. The years before continuing are already in history, so
  they cannot change.
- **StalkleHeads keeps next year's draws ahead of time** (D219). The final
  advance skips them, because `year <= max_years` fails. Continuing calls
  `open_match`, which draws them only if they are missing. From then on, step
  14 draws whenever `state.continued` is set.
- So a continued match is a pure function of the seed. The same seed, continued,
  always plays the same extra years.
- **The golden history cannot change.** The test never continues, and every
  change is behind `state.continued`, which is false unless somebody presses the
  button. The saturating guard is a no-op below the ceiling.
- Tests:
  - The first N + 1 years of a continued match match an uncontinued one, year by
    year.
  - Two runs of the same seed, continued to N + 20, match exactly.
  - Both, in both modes.

### 3.3 Things sized by the configured year count

| Thing | Finding | Fix |
|---|---|---|
| `state.history` | an unbounded array, one entry a year | none needed |
| Event bag (base game) | refills and reshuffles when empty | none needed |
| News / whispers | picked per year from the year's results, no "used once" list | none needed |
| Company charts | minimum width is `min(max_years, 20)`, then grow | none needed: 99-year matches already exceed it |
| Market tab mood strip | stops at `max_years` | read the last year played instead |
| Ready button | `Finish Year N` whenever `year >= max_years` | only when not continued |
| Year label | `Year: y/N` | Q1 |
| Result screen detail | "after N years" | years played |
| Achievement checks | `game_over` once; per-year checks run every year | none. Behaviour unchanged |
| Snapshot size (multiplayer only) | carries the full history | grows linearly. Fine for hundreds of years; noted for §5 |
| News flow chart | an editor tool reading authored content, not match years | none needed |

### 3.4 The board dies (found by the probe)

**Bankruptcy is permanent** (game-rules §7): a stalk at 0 stays off the board.

Played on past the end, the board empties.

**Base game, 20 seeds, 1,000 years:**

- Half the moving stalks were gone by year 56 to 367. The median is about year
  100.
- In 14 seeds every moving stalk was bankrupt by year 212 to 985. After that only
  Berry Bonds is left, and it never moves.
- In the other 6 seeds, one survivor was still trading at year 1,000. That
  survivor is what drives the overflow above.

**StalkleHeads, 19 seeds, 1,000 years:**

- Half the moving stalks were gone by year 126 to 355. The median is about year
  195.
- In 15 seeds the board was dead by year 345 to 822.

Once the board is dead, nothing moves, and nothing can be won or lost.

This is the natural end of an endless game, and the feature works without doing
anything about it. **The owner's answer (Q4): leave it for now.**

---

## 4. Build plan

### Phase 1 — continue a solo match (both modes)

1. `GameState.continued`, with `has_passed_final_year` unchanged and the end check
   in `YearSettlement` made `and not continued`.
2. `MatchAuthority.continue_match()`, refusing unless the match is over and not
   already continued. `LocalSession.continue_match()`, with a `GameSession` base
   that refuses ("Only in a single-player game.").
3. `EarningsYearResolver` step 14 draws when `state.continued`.
4. The saturating money guard (§3.1).
5. UI:
   - the result-screen button (solo only)
   - `Main` swaps to a playable board
   - the year label: `Year: %d` once continued (Q1)
   - ready-button wording
   - the mood strip
   - the result screen's "after N years" and its verdict from the real final
     result rather than the latest one
6. A decision entry in `decisions.md`, game-rules §12 amended, glossary
   ("continued match"), and this file's status.

**Tests:**

- The sim: does not end again; the RNG continues; determinism (§3.2); StalkleHeads
  draws ahead.
- `LocalSession` emits `game_over` once only.
- The result screen offers the button solo only.
- The gameplay screen: the year label, and the ready button in continued years.
- The money ceiling.
- The golden history is untouched.

### Phase 2 — history and results from the pause menu

1. The pause menu gains **RESULTS**, visible only in a continued match (Q3).
   It shows the result screen brought up to date.
2. Stretch, per the owner: **HISTORY** on the pause menu in **any** match, as a
   page of the menu.
   - It reuses `HistoryRow` and the result screen's history builder, moved into
     a shared widget so there is one copy.
   - It is always up to date, because it reads `state.history` when opened.

**Tests:**

- The pause menu shows RESULTS only when continued.
- The history page lists every year played, including continued years.
- Escape backs out of it one step, as it does from settings.

### Phase 3 — multiplayer (designed; build after approval)

See §5: design, protocol, edge cases, phases 3a to 3c, mockups, open questions.

---

## 5. Multiplayer — design and build plan (proposed 2026-12-03, awaiting approval)

**The owner's shape:**

- The host offers to continue, and the players vote.
- Anyone who does not want to continue leaves.
- If every remaining player votes yes, the match resumes from where it left
  off, with no real end.

### 5.1 How it plays

1. **The match ends as it does today.**
   - Every machine shows the result screen.
   - `game_over` fires once.
   - Achievements are reported.
   - The rejoin record is forgotten.
2. **The host's result screen shows JUST ONE MORE TURN** beside Return to
   lobby (mockup M1). The host chooses one:
   - **Return to lobby** starts a rematch (D124), as today.
   - **JUST ONE MORE TURN** offers to play on.

   Whichever is pressed first rules out the other.
3. **Pressing JUST ONE MORE TURN opens the vote.**
   - The host counts as yes.
   - Every client's result screen shows JUST ONE MORE TURN and a line saying
     the host wants to play on (mockup M3).
   - The ranking dots show the vote, on every machine: green for yes, red for
     not answered yet. They are the same dots the board uses for "ready", and
     mean the same thing: who is still being waited on.
4. **Each client answers in one of two ways:**
   - **Yes:** they press JUST ONE MORE TURN. Their button greys out, and the
     note names who is still being waited for (mockups M2, M4).
   - **No:** they press **Main menu**, as they can today. That is leaving. The
     host sees an ordinary disconnect, and nobody waits on them any more.
5. **When every connected player has said yes**, the host plays the match on:
   - `continue_match()` runs on the host.
   - The host broadcasts the snapshot.
   - Every machine still in the match goes back to the board (mockup M5).
   - Nobody presses anything more. The last yes is what starts it.
6. **From then on it is an ordinary match with no end**, exactly as in solo:
   - The year label reads `Year: 21`.
   - Pause-menu RESULTS and YEAR BY YEAR work as in solo.
   - The winner stays the real end's.

### 5.1a Before the host chooses (mockup M0)

**A client sees today's result screen, unchanged:** View board, Main menu and
**Request rematch**.

- **No JUST ONE MORE TURN, and no Return to lobby.** A client can neither offer
  a rematch nor open a vote. Both are the host's (D124).
- **Request rematch is a request, not a choice.**
  - It names the client on the host's screen ("Bob asked for another game.").
  - It commits the client to nothing.

**So a client cannot have "selected Return to lobby" before the host picks.**
The two cases where a client has done something:

- **The client pressed Request rematch, then the host picks JUST ONE MORE
  TURN.**
  - The request is dropped.
  - The vote opens on the client's screen like everybody else's (M3).
  - The earlier request does not count as a no. Only Main menu is a no.
- **The host picks Return to lobby.** The rematch runs exactly as today:
  - The client's button turns into Return to lobby.
  - Pressing it takes a seat in the new lobby.

Open question M-Q4: should a client also be able to *ask* for one more turn, as
they can ask for a rematch?

### 5.1b Switching between the two

- **JUST ONE MORE TURN → Return to lobby: yes, while the vote is open** (mockup
  M2).
  - Return to lobby stays on the host's screen during the vote.
  - Pressing it closes the vote and starts the rematch exactly as today. Every
    client's screen drops the vote and offers Return to lobby instead.
  - This is also the host's way out of a vote somebody never answers (M-Q2).
- **Once the vote completes and the match plays on, no.** A running match cannot
  offer a rematch: `can_offer_rematch` requires a finished match.
  - The host's way out is the same as any player's: leave from the Esc menu.
- **Return to lobby → JUST ONE MORE TURN: no.**
  - `offer_rematch` replaces the host's match with a brand-new one: a new seed,
    a roster rebuilt from whoever arrives (D124).
  - The finished match no longer exists on the host, so there is nothing left
    to play on.
  - The host's JUST ONE MORE TURN disappears the moment Return to lobby is
    pressed.
  - This is not a new limit. It is how the rematch already works.

### 5.2 Who is in the continued match

- **A player who said no keeps their seat, as an away player** (D110). This is
  open question M-Q1.
  - The seat keeps its money and holdings, collects dividends, and stays in
    the standings with a grey dot (mockup M5, "Dee (away)").
  - The year does not wait for them.
  - This is what any player who drops out of a running match already gets.
  - Removing a seat with holdings in the middle of a match would take shares
    out of the market, which is an economy change.
- **Leaving is final in practice.** A leaver's machine forgot the rejoin record
  when the match ended (step 1), so REJOIN GAME does not offer this match. The
  host would let them back, since the match is running, but nothing on their
  screen leads there.
- **A player who was already away when the match ended** is not waited on,
  just as readiness never waits on an away player. Their seat carries on away.
  - They can come back with REJOIN GAME if their title screen still remembers
    the match.
  - It may not. Their machine forgets a match the moment Steam says the lobby
    is OVER (D115), and in the time before the vote ends it says exactly that.
- **No new players.** The lobby stays closed. Only seats from the finished
  match exist.

### 5.3 Protocol (host-authoritative, every RPC with an explicit mode)

| Direction | RPC | Mode | What it carries |
|---|---|---|---|
| host → all | `_rpc_continue_offered(yes_ids)` | `("authority", "call_remote", "reliable")` | that a vote is open, and who has said yes |
| client → host | `_rpc_continue_vote()` | `("any_peer", "call_remote", "reliable")` | "yes", from this peer |
| host → all | `_rpc_continue_votes(yes_ids)` | `("authority", "call_remote", "reliable")` | the updated yes list, after every vote or departure |
| host → all | `_rpc_match_continued(snapshot)` | `("authority", "call_remote", "reliable")` | the playable match; the client adopts it and swaps to the board |

**Host checks, at the top of `_rpc_continue_vote`.** A failed check drops the
packet silently, as the rematch's checks do (D124), because none of these is a
packet a player could have sent on purpose. The vote counts only if:

- a vote is open
- the match is over and has not been played on
- the peer has a seat
- the peer has not voted already

**Host state.** The host keeps a yes list (`_continue_yes`). These change it:

- **A disconnect** takes the player off the list. It may also complete the
  vote: "everybody connected has said yes" is checked again on every departure,
  just as readiness is.
- **Offering a rematch** closes the vote.
- **Migration.** The vote is not part of the snapshot, so a host migration
  during the vote ends it. The new host sees an ordinary finished match and can
  offer again. A vote lasts a minute; writing it into the snapshot is not worth
  the risk.

**The snapshot gains `continued`** (`state_sync.gd`):

- A client adopting a match played on needs it for the year label and the
  ready button.
- A host taking over a continued match needs it so the match never ends again.
- Next year's StalkleHeads draws already travel in the market snapshot
  (`market_sync.gd`, D205), so continuing needs nothing more there.

**Steam lobby and rejoin.** When the match is played on, these are undone, so a
player who drops from the continued match can come back with REJOIN GAME like
in any running match:

- The host sets the lobby back to playing (`hide_lobby_from_the_browser`).
  `mark_lobby_finished` had set it to OVER.
- Every machine still in the match remembers it again (`_remember_this_match`).

### 5.4 Edge cases

| Case | What happens |
|---|---|
| The host is alone, because everybody else left or was already away | The vote completes at once: the host's own yes is everybody connected. It plays on with the others' seats away. |
| A client never answers | The vote waits. The host can still press Return to lobby (which closes the vote, §5.1b) or Main menu. Open question M-Q2. |
| A client pressed Request rematch before the vote | The request is dropped when the vote opens. It is not a no (§5.1a). |
| The host presses Return to lobby during the vote | The vote closes and the rematch starts as today. There is no way back to the vote (§5.1b). |
| The host presses Main menu during the vote | The host leaves. Migration picks a new host (D105). The vote is gone, and the new host's screen offers the choice again. |
| A client is on the final board (VIEW BOARD) when the vote opens | The board's bottom bar shows the same notice line, as it does for a rematch (`RematchNotice`). BACK TO RESULTS is where they vote. |
| The last yes arrives while a client is on the final board | That client is swapped to the playable board like everybody else. |
| A stray vote packet with no vote open, or from a seat that has voted | Dropped silently (the checks in §5.3). |
| Host migration in a continued match | `continued` travels, so the new host never ends the match. |
| Achievements | `game_over` is not emitted again. Per-year checks run as they do in any year. Nothing changes. |

### 5.5 Build phases

**3a — the protocol, no screens.** `HostSession`, `ClientSession`,
`GameSession`, `StateSync`. Tests use the two-peer ENet harness
(`tests/fixtures/net_harness.gd`):

- An offer reaches every client.
- Yes votes from all connected players continue the match on every machine.
- The host's and a client's states are identical after five continued years.
- A disconnect during the vote is not waited for, and completes the vote when
  it was the last one outstanding.
- The leaver's seat is away and still ranked.
- Stray and duplicate votes are dropped.
- Offering a rematch closes the vote, and the other way round.
- `continued` survives a snapshot and a host migration.
- A host alone continues at once.

**3b — the screens.** `GameOverScreen`, `RematchNotice`, `Main`:

- JUST ONE MORE TURN on the host's and the clients' result screens.
- Vote dots, and the "Waiting for …" line.
- Main swaps every machine to the board on `match_continued`.
- The Steam lobby state and the rejoin record are restored.

Tests are scene tests through `Main` with the harness.

**3c — documents.** A decision entry, game-rules §12, glossary, testing, and a
manual section with two local exports joining over JOIN GAME.

**Size.** It touches these files: `host_session.gd`, `client_session.gd`,
`networked_session.gd`, `game_session.gd`, `state_sync.gd`, `main.gd`,
`game_over_screen.gd`, `rematch_notice.gd`. Nothing in `src/sim/` changes:
`continue_match` already exists. About the size of the rematch build.

### 5.6 Mockups

The mockups are rendered from the real screens in a four-seat match, with the
proposed texts and dots set by hand. They are not built.

| | Screen | Machine |
|---|---|---|
| M0 | Result screen before the host chooses: Request rematch, as today. No vote yet | client (Cy) |
| M1 | Result screen, before choosing: JUST ONE MORE TURN beside Return to lobby | host |
| M2 | Vote open: Ann (host) and Bob have said yes. "Waiting for Cy and Dee." JUST ONE MORE TURN is greyed; Return to lobby is still there (§5.1b) | host |
| M3 | Vote open, not yet answered: the notice line, and JUST ONE MORE TURN | client (Cy) |
| M4 | Cy has said yes. "Waiting for Dee." | client |
| M5 | Played on: Year 21. Dee said no and left, so her seat is away (grey dot) | any |

### 5.7 Open questions for the owner

- **M-Q1 — a player who says no:** does their seat stay as an away seat
  (recommended), or leave the match entirely?
  - As an away seat it keeps its holdings and its place in the standings, as
    any dropped player's does.
  - Leaving the match entirely would mean selling their holdings off the
    market or freezing them.
- **M-Q2 — a player who never answers:**
  - Recommended: the host waits. The host can still go back to the lobby or
    leave.
  - Alternative: give the host a second press that plays on without them, and
    disconnects them.
- **M-Q4 — may a client ask for one more turn?** It would mirror Request
  rematch: a button on the client's screen that only names them on the host's,
  and decides nothing.
  - Recommended: **yes**, as Request rematch does.
    - The client's row would have four buttons, the same as the host's row in
      M1 and M2, which fits.
    - It costs one more client-to-host RPC, and a name in the host's notice
      line.
    - The button's words are the owner's.
  - An earlier draft said no, on the grounds that it would crowd the row. That
    was wrong for the reason above, and was withdrawn on 2026-12-03.
- **M-Q3 — the client's notice line.** Placeholder: "The host wants to play on.
  JUST ONE MORE TURN to stay, Main menu to leave." It explains rather than sets a
  tone, but the owner may want other words. "Waiting for …" reuses the board's
  existing line.

## 6. The owner's answers (2026-12-02)

- **Q1 — the year label past the end:** `Year: 23`.
  - Up to the end it reads `Year: 17/20` as before.
  - Once continued, the length is dropped.
- **Q2 — the continue button:** **JUST ONE MORE TURN**.
- **Q3 — quitting a continued match:** as proposed in §2.4.
  - The winner is fixed at the real end.
  - RESULTS on the pause menu in a continued match.
  - Leave and quit as today.
- **Q4 — the dying board:** leave it for now.

Still open: phase 3, multiplayer. It was on hold on 2026-12-03, then designed the same day (§5), and waits for the owner's approval and answers to §5.7.

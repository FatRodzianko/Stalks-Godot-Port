# Just one more turn — plan

**Status:** updated 2026-12-04. All three phases are built.

- **Built:** phases 1 and 2, single player (decisions.md D308); phase 3,
  multiplayer, the host decides (D332, §5). Manual test BN passed 2026-12-04.
- **Open:** nothing. The owner answered §5.9 and §6.
- **Not planned:** fixing the dying board (§3.4, Q4: leave it for now).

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

### Phase 3 — multiplayer (built 2026-12-03, D332)

See §5: design, protocol, edge cases, phases 3a to 3c, how it lands and how to take it out again.

---

## 5. Multiplayer — design and build plan (revised and built 2026-12-03, D332)

**Restore point.** The git tag `before-multiplayer-one-more-turn` marks `main`
just before any of this was built: solo one more turn (both modes) is in,
multiplayer is not. The build lands on `main` as **one merge commit**, so it can
be taken out again in either of two ways (§5.8).

**The shape: the host decides, and nobody votes.** It is the rematch's shape
(D124) applied to playing on, and it replaced a first draft built on a vote:

- The first draft opened a vote and played on when every connected player had
  said yes. D124 had already rejected exactly that ("everybody must agree, then
  it starts"): the agreement is shared state that has to survive drops and host
  migrations, and a vote with no timer can wait for ever, while a timer is
  something this project has decided against.
- Other games split the same way. Where the group must agree (a ready check, a
  fighting-game rematch, a Source-engine vote) there is always a countdown.
  Where there is no countdown (Among Us, Jackbox, most Steam lobby games) the
  host decides and anyone who does not want to play leaves.
- **Playing on is a "ready for the new year?".** The seats are the same seats,
  so the ordinary year gate already decides who is waited on (D47, D110). No
  new waiting rule is needed. This was the owner's point, and it is why a
  player still reading the results is waited on (§5.4).

### 5.1 How it plays

1. **The match ends as it does today.**
   - Every machine shows the result screen.
   - `game_over` fires once.
   - Achievements are reported.
   - The rejoin record is forgotten, and the host marks the Steam lobby
     finished.
2. **The host's result screen shows JUST ONE MORE TURN** beside Return to
   lobby. The host chooses:
   - **Return to lobby** starts a rematch (D124), unchanged.
   - **JUST ONE MORE TURN** plays the match on, at once.
   - **Main menu** leaves; a migration makes somebody else the host, and their
     result screen offers the same choice.
3. **JUST ONE MORE TURN, on the host:**
   - `continue_match()` runs and the host broadcasts the match.
   - The host goes to the board: `Year: 21`, the same seed, the same seats.
   - Every ready flag is clear, so the rankings show every client as red: the
     year waits for them, as any year does.
4. **On each client:**
   - **Nothing moves them.** They stay on whatever screen they are on.
   - The result screen's note reads **"Ann has continued the game"** (the
     host's name), and its buttons become View board, Main menu and
     **Play On**. Request rematch and Request to Play On go.
   - **Play On** takes them to the board. They trade and press Finish as in
     any year.
   - **Main menu** leaves the match (§5.4).
5. **Year 21 resolves once every player present has finished.**
6. **From then on it is an ordinary match with no end**, as in solo: the
   winner stays the real end's, and the pause menu has RESULTS and YEAR BY
   YEAR.

### 5.2 Before the host chooses

A client's result screen shows View board, Main menu, **Request to Play On**
and **Request rematch**.

- Both requests are requests, not choices. Each names the client on the host's
  screen ("Cy asked for another game." exists today; "Dee asked to play on."
  is its twin) and commits the client to nothing. Nothing reads them as a gate
  (D124: *if it ever gates anything it has become the first rejected design
  again*).
- A client who has asked for one and gets the other simply gets the other. A
  request is never a no.

### 5.3 Switching between the two

**One decision at a time.** Whichever the host picks rules out the other:

- **After Return to lobby, no playing on.** `offer_rematch` replaces the
  finished match with a new one (new seed, roster rebuilt from arrivals), so
  there is nothing left to play on. The host's JUST ONE MORE TURN goes, and
  so does every client's Request to Play On.
- **After JUST ONE MORE TURN, no rematch.** A running match cannot offer one:
  `can_offer_rematch` requires a finished match. The host's way out is the
  same as anybody's: leave from the Esc menu.

### 5.4 Who is waited on, who leaves, who comes back

- **A player still reading the results is waited on** (owner, 2026-12-03). The
  year gate (`waiting_on`) waits for every player present who has not pressed
  Finish, and somebody on the result screen has not. They show a red dot like
  any slow player.
- **Somebody who walked off is handled as in any year:** if their connection
  drops, their seat goes away and the year stops waiting; the host can kick
  them.
- **Main menu is leaving.** The seat stays in the match as an away seat
  (D110): it keeps its money and holdings, collects dividends, keeps its place
  in the standings with a grey dot, and no year waits for it. Taking a seat
  with holdings out mid-match would take shares off the market, which is an
  economy change.
- **Coming back depends on when they left.**
  - *After* the host played on: their machine had remembered the match again
    (below), so REJOIN GAME offers it, as in any running match.
  - *Before* the host played on: their machine forgot the match when it ended
    (step 1 of §5.1), so their title screen does not offer it. Leaving from
    the results before the host chooses is final in practice. Keeping the
    record would mean undoing D115 for every finished match, to cover a
    player who left a game that was over.
- **No new players.** The lobby stays closed; only the finished match's seats
  exist.

### 5.5 Protocol (host-authoritative, every RPC with an explicit mode)

| Direction | RPC | Mode | What it carries |
|---|---|---|---|
| client → host | `_rpc_ask_to_play_on()` | `("any_peer", "call_remote", "reliable")` | nothing; the sender's peer id is who asked (D45), as `_rpc_ask_for_rematch` |
| host → all | `_rpc_match_continued(snapshot)` | `("authority", "call_remote", "reliable")` | the playable match; the client adopts it and stays on its screen |

Two RPCs, and no vote state. The asked-for list is the rematch's twin: the host
keeps the names, shows them, and nothing reads them.

**Host checks at the top of `_rpc_ask_to_play_on`,** dropping a failing packet
silently as the rematch does: the match is over, has not been played on, no
rematch has been offered, and the peer has a seat.

**The snapshot gains `continued`** (`state_sync.gd`): a client needs it for the
year label and the ready button, and a host taking over after a migration
needs it so the match never ends again. Next year's StalkleHeads draws already
travel in the market snapshot (`market_sync.gd`, D205).

**Steam lobby and rejoin, when the match is played on:**

- The host sets the lobby back to playing (`hide_lobby_from_the_browser`),
  undoing `mark_lobby_finished`.
- Every machine still connected remembers the match again
  (`_remember_this_match`), so REJOIN GAME works from here on.

### 5.6 Edge cases

| Case | What happens |
|---|---|
| The host is alone, because everybody else left | JUST ONE MORE TURN plays on with the others' seats away. Nobody is waited on. |
| A client is on the final board (View board) when the host plays on | The board's bottom bar shows the same note, as it does for a rematch (`RematchNotice`). BACK TO RESULTS, then Play On. |
| A client asked to play on, then the host returns to the lobby | The rematch runs as today. The request is forgotten with the finished match. |
| A stray `_rpc_ask_to_play_on` after the host chose | Dropped (the checks in §5.5). |
| The host leaves from the results | Migration (D105). The new host's result screen offers the choice; the lobby stays marked finished meanwhile. |
| Host migration in a continued match | `continued` travels, so the new host never ends the match. |
| Achievements | `game_over` is not emitted again. Nothing changes. |

### 5.7 Build phases

**3a — the protocol, no screens.** `HostSession`, `ClientSession`,
`GameSession`, `StateSync`. Tests on the two-peer harness
(`tests/fixtures/net_harness.gd`):

- JUST ONE MORE TURN continues the match on every machine; host and client
  states are identical after five continued years.
- A client who has not pressed Finish holds the year; one who drops does not.
- The leaver's seat is away and still ranked.
- Request to Play On names the client on the host and gates nothing; stray
  asks are dropped.
- A rematch rules out playing on, and the other way round.
- `continued` survives a snapshot and a host migration.
- A host alone continues.

**3b — the screens.** `GameOverScreen`, `RematchNotice`, `Main`:

- JUST ONE MORE TURN on the host; Request to Play On, then Play On, on
  clients; the "has continued the game" note.
- Main swaps the host to the board on continue, and a client on Play On.
- The Steam lobby state and the rejoin record are restored.

Scene tests through `Main` with the harness.

**3c — documents.** A decision entry, game-rules §12, glossary, testing, and a
manual section with two local exports joining over JOIN GAME.

**Size.** `host_session.gd`, `client_session.gd`, `networked_session.gd`,
`game_session.gd`, `state_sync.gd`, `main.gd`, `game_over_screen.gd`,
`rematch_notice.gd`. Nothing in `src/sim/` changes. Smaller than the vote
design: two RPCs instead of four, and no tally.

### 5.8 Landing, and taking it out again

The build is done on its own branch and merged into `main` with
`git merge --no-ff`, so all of it is one merge commit. Two ways back:

- **Take out only the multiplayer build, keep everything since:**
  `git revert -m 1 <merge commit>`, then commit and push. History is kept;
  the revert is itself a commit that can be reverted later to bring it back.
- **Go back to exactly how things were:** compare against, or check out, the
  tag `before-multiplayer-one-more-turn`. Use this to look, not to reset
  `main`: resetting would also throw away anything else merged since.

### 5.9 The owner's answers (2026-12-03)

- **No vote.** The host decides, as for a rematch.
- **A player still reading the results is waited on**, like any player who
  has not pressed Finish.
- **Client buttons:** **Request to Play On** before the host chooses;
  **Play On** once the host has played on.
- **Client note once the host plays on:** "<host's name> has continued the
  game".
- The earlier open questions are settled by the above: M-Q1 (a leaver keeps an
  away seat) and M-Q4 (clients may ask) are yes; M-Q2 (a player who never
  answers) no longer exists; M-Q3 is the note above.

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

Phase 3, multiplayer, was designed, revised to the host-decides design and built on 2026-12-03 (§5, D332). What it delivered differs from §5 in one place: a client's result screen hides VIEW BOARD once the host has played on, as the solo screen does in a continued match, since Play On is the way to the board. Steam's half was checked by hand: manual-testing.md section BN, passed 2026-12-04.

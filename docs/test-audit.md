# Test audit (2026-12-03)

**Superseded by D461 (2026-12-28).** This audit asked whether each test was
correct, not whether it was worth having, and its claim that adding news "cannot
turn any of them red" proved wrong. File names, test names and counts below are as
of 2026-12-03.

An audit of every test in `tests/unit/` (82 files, 2,245 tests, counts as of 2026-12-03) and every helper in `tests/fixtures/` (8 files). Each test was checked against four questions:

- **Q1 Target.** What does it guard: a rule, a decision (D-number) or a bug?
- **Q2 Done correctly.** Does it really test that? This covers tautologies, asserting on a stub or copy, missing asserts, unseeded randomness, shared state, passing for the wrong reason, timing, and skips.
- **Q3 Still serving its purpose.** Has the code moved on, so the test now checks a dead path or an old rule?
- **Q4 Still relevant.** Is it a duplicate, does it test a removed feature, or is it covered better elsewhere?

**Fix status (2026-12-03).** The owner approved all eight categories, then the findings left open by them (FU4, FU5, FU7, FU8, FU15, FU23, FU26, FC15, FC18, FC19, FN4). All are applied and merged to `main`. Nothing from the audit is pending:

| Category | Decision | What was done |
|---|---|---|
| 1. Real-file isolation | D316 | A GUT pre-run hook moves settings and the rejoin record into a folder of the run's own. A guard test fails if the hook is skipped. |
| 2. False greens | D317 | About 60 tests fixed in 34 files. Each fix was proved by breaking the guarded `src/` code on purpose and watching the test go red. FH8 was reverted to category 4, and FU4 found four scenes that break D174 (left on an `undecided` list for the owner). |
| 3. Flakiness | D318 | One port allocator with a block per process, no bind retry, fixed test seeds, caps on 24 loops, condition waits instead of fixed real-time waits, no deprecation warnings, no orphans. |
| 4. Stale targets | D321 | FS9, FS11, FE3, FE4, FH7, FH8, FH14 and FW22 now test the code that ships or content they build themselves. 2 tests deleted (each replaced) and 1 moved. Every rewritten test was proved by breaking the `src/` code it guards. Adding news cannot turn any of them red. |
| 5. Convention checker | D322 | The split-conditional rule now catches the two-line form, and the 5 live splits are if/else blocks. Every rule is a named predicate tested against a bad and a good line. Four rules added: node-free `src/sim`, no global RNG, explicit `@rpc` modes, no `/root` paths. |
| 6. Ranked gaps | D323 | 34 new tests for gaps 1, 2, 3, 5, 6, 7 and 9 (4 and 8 were closed by D321 and D322). No bugs found. Gap 10 was unused code; the owner had it deleted (D324). |
| 7. testing.md refresh | D326 | About 25 false or stale claims corrected, every count recounted (2,277 tests in 85 scripts). |
| 8. Duplicates and cosmetics | D326 | 15 fewer tests: duplicates merged or deleted, each covered by another test. Stale comments, misplaced docstrings and dead lines fixed. Three convention checks widened. The test-run cleanup bug was fixed (D325). |
| FU5, FU7, FU8 | D327 | The loan warnings ask `LoanRules` instead of hard-coding the rule. The board tests run at 640x360. |
| FU15, FU23, FU26 | D328 | Thirteen tests moved out of screen files into the files for what they test. One duplicate was merged. |
| FC15, FC18, FC19 | D329 | The level test uses the tool's loudness measure. The 15% penalty is hand-worked (balance 3089, penalty 463). FC19 was already fixed in batch 2. |
| FN4 | D330 | The matrix check takes the matrix and is tested with broken rows. |
| FU4 | D331 | The music list reserves its bar and its LENGTH heading is inset to match; the other three lists have no header outside the scroll and stay at auto. |

All eight categories and every finding the owner chose are applied. Finding-level text below is as audited; where a fix landed, the decision entries above say so.

**Method.** Eight parallel auditors each read one area against the current `src/` and `docs/decisions.md`. A few findings were backed by probe scripts run outside the repository. The lead then re-checked every high finding, and most medium ones, against the code. Where that re-check changed a finding, the change is noted in "Lead corrections".

Severity:

- **high**: a rule is unguarded while the suite says it is guarded (a false green), or the suite damages something outside itself.
- **medium**: a weak assertion, partial coverage, a stale target, or a real flakiness risk.
- **low**: a duplicate, a stale comment, a cosmetic issue, or harmless redundancy.

Finding ids start with the area's letter: S sim, E StalkleHeads economy, N StalkleHeads social, W net/wire, M migration and audio, U core UI, H StalkleHeads UI, C conventions and coverage. Ids prefixed with G mark coverage gaps in the net/wire section.

---

## Summary

| Area | Test files | Tests | Findings | High | Medium | Low | Clean test files |
|---|---|---|---|---|---|---|---|
| Sim / base economy (S) | 16 (+2 fixtures) | 310 | 21 | 0 | 5 | 16 | 2 |
| StalkleHeads economy (E) | 9 | 272 | 20 | 0 | 4 | 16 | 2 |
| StalkleHeads social: news, chat, messages (N) | 7 | 333 | 15 | 1 | 5 | 9 | 1 |
| Net / wire (W) | 12 (+6 fixtures) | 319 | 29 | 0 | 10 | 19 | 1 |
| Migration, rejoin, audio (M) | 14 | 297 | 14 | 2 | 4 | 8 | 3 |
| Core UI (U) | 16 | 384 | 27 | 1 | 7 | 19 | 6 |
| StalkleHeads UI (H) | 6 | 318 | 19 | 0 | 3 | 16 | 0 |
| Conventions, fixtures, coverage (C) | 2 (+8 fixtures) | 12 | 20 | 1 | 4 | 15 | 0 |
| **Total** | **82 (+8 fixtures)** | **2,245** | **165** | **5** | **42** | **118** | **15** |

What the numbers mean:

- About 2,100 of the 2,245 tests answer all four questions cleanly.
- The 165 findings touch roughly 140 tests. Most are low: stale comments, duplicates, and fixed-frame waits that have never flaked.
- The five high findings are each either a false green or the suite writing to the player's real files.
- Coverage gaps are listed per area at the end of each section, and the highest-risk ones are ranked below.

---

## Baseline run

Run from a fresh worktree: `--headless --import`, then the GUT CLI runner with `.gutconfig.json`.

| Item | Value |
|---|---|
| Scripts / tests | 82 / 2,245 |
| Passing | 2,244 |
| Pending | 1: `test_soundtrack_catalog.gd` `test_the_catalog_matches_the_folder_when_the_folder_is_here`. The soundtrack folder is gitignored and absent from worktrees and fresh clones. It runs in the main checkout, which has the folder. It is the only test that compares the catalog to the files on disk (FM13). |
| Asserts | 69,285 |
| Wall time | 483 s |
| Orphans at end | 3, all in `test_transport.gd`: two sessions and one host left unfreed by the three transport-construction tests |
| Deprecation warnings | 34 at run time, all `wait_frames`. There are 14 call sites: 13 in `test_panel_sizes.gd` and 1 in `test_music_wire.gd`. GUT 9.7 wants `wait_process_frames` or `wait_physics_frames`. |
| Engine errors in log | All expected, from tests that provoke a failure on purpose: "Couldn't create an ENet host" ×4 (taken-port tests), "Couldn't resolve the server IP" ×1, "Couldn't connect to the ENet multiplayer server" ×1, "Drag end requested without active drag!" ×1 (flow-chart drag test) |
| Exit noise | 202 ObjectDB instances leaked, 136 resources still in use. Harmless, but it hides real leaks. |
| Flaky in this run | None observed. Real-time waits and port use are the risks (FW28, FW29, FN12). |

---

## Lead corrections to area findings

- **G2 (net/wire gap) is downgraded from high to low.** `MarginRules.validate_borrow(_player, 0, _state)` is asserted at `test_margin_rules.gd:100`, and a negative amount takes the same `amount <= 0` branch (`margin_rules.gd:254`). What really is untested is the raw-RPC path, which is G1.
- **FU5 is narrowed.** `GameplayScreen._penalty_percent_for` (`gameplay_screen.gd:1305`) reads `LoanRules.FIRST_MISS_MULTIPLIER` and `SECOND_MISS_MULTIPLIER`, so it derives wording from the rule rather than restating the rule. The real defect is `loan_panel.gd:208,258,262`, whose literal "10%", "15%" and "25%" strings would stay green if `LoanRules` changed.
- **FM2 and FM5 are confirmed beyond the auditor's evidence.** After the baseline run, the player's real `%APPDATA%\Godot\app_userdata\Stalks Stalks Stalks\settings.cfg` had a modification time inside the run, and held volume 100 and a 1280×720 resolution, which D126 rules out. `last_match.cfg` had been deleted. Running the suite on the same machine the game is played on therefore resets settings and erases the REJOIN GAME record.

---

## Top findings (verified by the lead)

### High

1. **The suite writes the player's real settings and last-match record** (FM2, FM5, FU3).
   - `test_main_migration.gd`, `test_game_mode.gd`, `test_screens.gd` and `test_lobby_screen.gd` instantiate `main.tscn` without overriding `Main._last_match_path`. Only `test_main_rejoin.gd:59` overrides it.
   - The audio, music and display tests write `user://settings.cfg`. Some restore it afterward, and `test_audio_service.gd` restores only the volume. `test_the_volume_slider_applies_without_a_preview_clip` leaves the volume at 100.
   - Fix: point every Main instance at a test path, and give settings a test path in the same way.
2. **The split-conditional convention check misses the form actually used** (FC1). `test_conventions.gd:166-169` only flags a line that starts with `if `. The two-line form `(a if cond` / `else b)` passes. It is live in five places:
   - `steam_service.gd:202`
   - `gameplay_screen.gd:1060` and `:1679`
   - `game_over_screen.gd:299`
   - `lobby_screen.gd:138`

   `docs/testing.md` says this rule is checked.
3. **The chat-room owned limit is unguarded** (FN1). `test_leaving_frees_a_place_under_the_owned_limit` creates 3 rooms, but `ChatRooms.MAX_OWNED` has been 10 since D286, so the create after leaving succeeds whether or not leaving frees a place.
4. **Clicking a stalk row is untested** (FU1). `test_clicking_a_row_asks_for_its_details` emits `info_requested` itself and then asserts that it was emitted. The row click (`stalk_row.gd:137-144`) and the screen's wiring to `show_stalk_details` (`gameplay_screen.gd:419`) are both untested.
5. **Away players' dividends are unguarded** (FM1). `test_an_away_player_is_paid_their_dividends` uses teamsters with seed 1. That is a BEAR year, and teamsters pays 0 in a bear year, so the test asserts 0 == 0 and D110 is unguarded. Fix: pick a stalk that pays in that mood, and assert `per_share > 0`.

### Medium (most consequential)

- **FS7** `test_event_pool.gd` `test_a_skipped_event_is_not_consumed` cannot fail. `EventPool.draw` refills the bag whenever `_take_viable` finds nothing (`event_pool.gd:49-52`).
- **FE1** `test_margin_year.gd` `test_a_year_end_below_the_line_makes_a_call`: seed 41 wipes the player out, so the margin-call branch never runs. Nothing checks that a call is made through the year pipeline.
- **FE2** `test_npc_desk.gd` `test_short_ignores_a_company_losing_money` cannot fail. A loss-maker's flipped P/E ranks last even without the `eps <= 0.0` guard (`npc_desk.gd:211`).
- **FE3, FE4** `test_company_fundamentals.gd` tests `IndustryState.advance_all` and `CompanyState.advance_earnings`, which nothing ships since D205. The shipped draws, `EarningsYearResolver.draw_ahead` and `draw_company_earnings`, have no direct test.
- **FS1** The static-stalk tests in `test_year_resolver.gd` use a fake price model that already refuses to move static stalks. Removing the static checks from `YearResolver` would fail neither test.
- **FW28, FW29** Port allocation:
  - NetHarness's range 42400-42999 contains the game's default port, 42420.
  - Its retry cannot rescue a test, because the failed bind has already logged an engine error.
  - TestPorts uses the same fixed bases in every process, so two suite runs in two worktrees collide.
- **FN3** Four chat-room limit tests assert only `reason != ""`. A refusal by the wrong rule passes.
- **FU2** `test_the_title_screens_quit_button_still_asks_nothing` presses nothing.
- **FU4** The scroll-bar reservation check reads `.tscn` text and skips ScrollContainers left at the default mode. Four scenes are in that state, which is the mode D174 rules out.
- **FM3** `test_shuffle_never_touches_any_generator_but_its_own` never hands `match_rng` to the deck, so it cannot fail.
- **FC2** No convention check is tested against a known-bad line. FC1 shows why this matters.
- **FC9** `test_editor_smoke_check.gd` passes even if zero news items open. The count is printed but not asserted.
- **FC17, FN unseeded RNG** `test_npc_chat_responder.gd:385` and `:407` use an unseeded `RandomNumberGenerator`. The "nothing typed is repeated" check therefore covers different lines on every run.
- **FH14** About 7 news-flow-chart tests hard-code the ids and links of the shipped news books. Adding news content turns them red with no code change.
- **FH7** `test_dividends_and_industry_pe_by_year` copies `MarketReadouts.dividend_in` as its expected value. Neither `dividend_in` nor `industry_average_pe_in` has an exact-value test.

### Highest-risk coverage gaps (all areas, ranked)

1. **G1, high.** No test sends a raw economy RPC (`_rpc_buy`, `_rpc_sell`, loan, margin, ready, yeehaw, rematch) from a peer with no seat. Every test goes through `ClientSession.request_*`, and its `_may_act` check (`client_session.gd:222`) stops the request on the client. The host's `_require_player` refusal (`host_session.gd:1347`, used at `:575`, `:581` and `:599`) is never exercised, though `docs/testing.md:161` claims it is. CLAUDE.md requires authority checks on every `any_peer` RPC.
2. **There is no recorded StalkleHeads trace** (E gap 1). Every StalkleHeads determinism test compares two runs within the same build. A change that alters every StalkleHeads match in the same way passes. `test_golden_history.gd` covers the base game only and must stay as it is, so this needs a separate, new pinned trace.
3. **Main's successful reconnect to a new host** (`main.gd:924`, `_settle_in_behind_the_new_host`) and the handover of the music deck and messages on take-over (`main.gd:865-868`) are never reached (M gaps).
4. **The real reclaim path that emits `player_joined`** (`host_session.gd:1102`, the D120 fix) is untested. Tests emit the signal by hand (FW22).
5. **The NPC short seller's squeeze branches are untested.** This covers partial cover in a squeeze, short reduction, and the SOLD and COVERED outcomes (E gaps).
6. **The D220 crash-whisper rate** is backed only by "at least one squeezed seed was held back" (N gap).
7. **No StalkleHeads rematch test.** Nothing checks a fresh market, a fresh desk, next year's draws, or margin cleared (E gap).
8. **Rules nobody checks mechanically**, all of which hold today: node-free `src/sim`, no global `randi`/`randf`, explicit `@rpc` modes, and no `/root` lookups (C).
9. **Short-squeeze wording** in YearEventText ("Short squeeze over/holds") is untested (C).
10. **`EventPool.bag_state`, `restore_bags` and `event_ids`** have no test and no caller in `src/`. They are dead code or missing wiring (S gap).

### docs/testing.md drift

- The headline says "1973 tests in 70 scripts". The suite has 2,245 tests in 82.
- About 20 per-file counts are stale.
- `test_holding_hover.gd` and `test_one_more_turn.gd` are missing from the table.
- These claims describe behavior that has been removed or changed:
  - "click-to-pin" (removed in D103)
  - "1.5x half-step" (removed in D96)
  - "full volume on a first run" (the default is now 50)
  - "Max still at cash" (margin)
  - "four tabs" (there are six)
  - an EARNINGS "commentary" line, which D215 forbids
  - a MORE button
  - a "hosting locally" tab
  - "chance (25%)" (D272 changed it to 20 rising to 50)
  - pre-D205 whisper truth claims
- One claim is too modest: it says squeeze and crash whisper subjects are not asserted, but they are (`test_news.gd:743-744`).

The full list is in each area section.

---

## Fix categories

Every finding falls into one of these. The owner chose to apply all eight (D316-D326); the findings they left open were fixed afterward (D327-D331). See "Fix status" at the top.

| # | Category | Findings | Touches src/? |
|---|---|---|---|
| 1 | **Real-file isolation.** Tests must not touch the player's `user://settings.cfg` or `last_match.cfg`. | FM2, FM5, FU3, FM6 and the related settings writers | Small. A test path on Main and on settings, as `_last_match_path` already does. |
| 2 | **False greens.** Fix the assertion so the test can fail. | FN1, FU1, FM1, FS7, FE1, FE2, FS1, FS3, FM3, FM4, FU2, FU6, FW2, FW12, FW21, FW24, FN3, FC9 and similar | No |
| 3 | **Flakiness hardening.** Ports, real-time waits, unseeded RNGs, unbounded loops, `wait_frames` deprecation. | FW28, FW29, FC12, FN12, FC17, FS18, FE15, FS19, FS20, FW8 | No |
| 4 | **Stale targets.** Retarget at the shipped code path. | FE3, FE4, FW22, FH7, FH14, FS9, FS11 | No |
| 5 | **Convention checker.** Catch the two-line split conditional, add known-bad self-tests, add the four unchecked rules. | FC1, FC2, C gaps | Yes. The 5 live violations must be rewritten as if/else. |
| 6 | **New tests for the ranked gaps.** | G1, M gaps, E gaps, N gap, C gap | No, except a new StalkleHeads golden trace (a new file; `test_golden_history.gd` is untouched) |
| 7 | **docs/testing.md refresh.** Counts and stale claims. | FC, FH19, FU and N doc items | Docs only |
| 8 | **Duplicates and cosmetics.** Merge or delete duplicates; fix stale comments, misplaced docstrings and `if rows.is_empty(): return` guards. | Most lows | No |

---

# Area detail

The sections below are the auditors' findings files, re-checked by the lead. Each finding gives the file and test, the question it fails, the evidence, a recommendation and a severity.


## Area: sim (S) — base-game simulation / economy
Files: 16 (+2 fixtures)   Tests: 310   Findings: 21 (high 0 / medium 5 / low 16)

Method: read every test file and fixture listed below against current src/sim and src/data. No suite runs; every finding below is from code reading, with the line quoted.

### test_year_resolver.gd  (21 tests)
Target: the ordered year pipeline (game-rules.md §4.1, §6-§8, §12): split rounding up/threshold, the two bankruptcy passes, a negative event preventing a split, dividends after splits, the displayed change leaving out the event, 10- and 99-year termination, determinism.
Verdict: has findings
Findings:
- FS1 | `test_holdings_of_a_static_stalk_are_never_doubled`, `test_a_static_stalk_never_goes_bankrupt` | Q2 | medium
  Evidence: BERRY BONDS stays at price 100 in both tests. `FixedPriceModelStub.next_change` returns `0 if stalk.is_price_static() else delta` (fixed_price_model_stub.gd:23), so the stub enforces the static rule itself. At 100 the stalk is never above `SPLIT_ABOVE` (150) and never at or below 0. Removing `or stalk.is_price_static()` from `YearResolver._apply_splits` (year_resolver.gd:126), from `_apply_bankruptcies` (:105) or from step 2 (:62) would still pass both tests. They prove only what the stub does.
  Recommendation: fix. Set `bonds.price = 200` and assert it does not split or halve. Use a stub that ignores static (or a resolver_with_delta(-500) on a non-stub path) so the resolver's own guard is the only thing that holds the price.
- FS2 | `test_a_ninety_nine_year_match_runs_to_completion` | Q2 | low
  Evidence: lines 257/262 are `state.year = 1` ... `state.year = 0` around `set_shares`. `PlayerState.set_shares` never reads the year, so the two lines do nothing.
  Recommendation: fix. Drop the two lines.

### test_trade_rules.gd  (30 tests)
Target: buy/sell validation (D97's ready gate), max affordable, net worth with holdings and loans, ranking and tie-breaking (game-rules.md §1, §11).
Verdict: has findings
Findings:
- FS3 | `test_unaffordable_purchase_is_rejected_with_a_reason` | Q2 | medium
  Evidence: `assert_true(reason.contains("10000"), "the reason should state the player's cash")`. The reason is `"That costs 100000, and you have 10000."` (trade_rules.gd:74, 1000 shares x 100). The cost "100000" already contains "10000", so the check passes even if the cash figure is left out.
  Recommendation: fix. Assert the exact string, or `contains("you have 10000")`.
- FS4 | `test_trading_is_closed_in_year_zero` | Q2 | low
  Evidence: the sell half runs `validate_sell(_player, _stryker, 1, _state)` on a player who holds nothing. If the `is_trading_open()` gate were removed, `"You own no shares of ..."` (trade_rules.gd:94) would still refuse it, so the sell half does not test the year-0 gate. `test_trading_is_closed_once_the_game_is_over` does not check sells at all.
  Recommendation: fix. Give the player shares first, then assert the exact reason "Trading is closed.".

### test_loan_rules.gd  (44 tests)
Target: annuity arithmetic, eligibility (year 2, 25%, min 100, D27 one loan, D159 multiple loans), payments, the canonical 10-payment schedule (§9.2.1), 10% / 15% / seizure, pipeline integration.
Verdict: has findings
Findings:
- FS5 | `test_the_minimum_payment_drifts_by_one_from_truncation` | Q2/Q4 | low
  Evidence: `assert_between(amount, 338, 341, "... drifted further than +/-1")`. 341 is +2 from 339, so the bound is looser than the message says. The canonical schedule test above it already pins every minimum exactly (339/340).
  Recommendation: fix or delete. Tighten the bound to 338..340, or drop the test as covered by the schedule.
- FS6 | `test_a_settled_loan_stops_reducing_net_worth`, `test_a_defaulted_loan_stops_reducing_net_worth` | Q2 | low
  Evidence: after a full pay-off `apply_payment` sets `balance = 0` (loan_rules.gd:156), and `_default` also zeroes the balance (:218). So `owes()` is 0 whether or not `LoanState.amount_owed` checks `is_settled()`. The asserted 7500 equals the outstanding-loan case in `test_an_outstanding_loan_reduces_net_worth`. The guard is exercised only by test_trade_rules `test_net_worth_ignores_a_settled_loan` (paid-off with a 2500 balance left).
  Recommendation: keep. They are harmless. Optionally merge into the trade_rules test.

### test_event_pool.gd  (9 tests)
Target: the no-repeat bag per mood, refill on exhaustion, skipping (not consuming) events aimed at a bankrupt stalk (game-rules.md §5).
Verdict: has findings
Findings:
- FS7 | `test_a_skipped_event_is_not_consumed` | Q2 | medium
  Evidence: the test asserts only that a second `draw` after un-bankrupting is non-null. `EventPool.draw` refills whenever the bag is empty (event_pool.gd:42-43). If `_take_viable` wrongly removed non-viable candidates, the bag would be empty, the next draw would refill, and it would still return a or b. The test cannot fail for the bug it names. docs/testing.md claims "bankrupt-target skipping without consuming".
  Recommendation: fix. After the null draw, assert `pool.remaining(MarketMood.Value.BULL) == 2`.
- FS8 | `test_pool_sizes_match_the_shipped_content`, `test_static_stalk_has_no_events` | Q2/Q4 | low
  Evidence: both read `StalksFixture.build_events`, which builds exactly 5 per mood for each non-static stalk and skips static ones by construction (stalks_fixture.gd:53-54). They test the fixture, not shipped content. The shipped versions are test_content_library `test_event_pools_are_forty_five_each` and `test_the_static_stalk_is_berry_bonds_and_carries_no_events`.
  Recommendation: delete both, or rename them as fixture checks.

### test_random_range_price_model.gd  (8 tests)
Target: contrarian 10%, inclusive range endpoints (§4.5 divergence), softening thresholds and magnitude (§4.4), static stalks.
Verdict: has findings
Findings:
- FS9 | `test_truncation_runs_toward_zero_like_the_original_cast` | Q2 | low
  Evidence: the test is `assert_eq(int(-13.5), -13)` and `assert_eq(int(13.5), 13)`, which tests the GDScript built-in and never calls the model. docs/testing.md lists "truncation direction" as covered. No unit test drives a softened bear move through `next_change` (e.g. strYker bear at 99 years gives `int(-15 * 0.45) = -6`), and `test_softening_shrinks_moves_in_a_long_game` checks only the bull maximum. The golden hash is the only guard.
  Recommendation: rewrite. Assert that the softened bear range at 99 years is exactly -22..-6, with no -7 floor overshoot.

### test_market_mood.gd  (5 tests)
Target: 7:5 bull/bear weighting, labels, degenerate weights (§4.2).
Verdict: has findings
Findings:
- FS10 | `test_shipped_weighting_is_seven_to_five` | Q2 | low
  Evidence: the test calls `MarketMood.pick(7, 5, rng)` with literals. The shipped values are `GameSettings.bull_weight = 7` / `bear_weight = 5` (game_settings.gd:87-88), and no test reads them (grep of tests/unit for bull_weight/bear_weight finds only zeroing). The golden hash is the only guard on the defaults.
  Recommendation: fix. Pass `GameSettings.new().bull_weight, .bear_weight`.

### test_golden_history.gd  (1 test)
Target: P5 / D127. A seeded 99-year base match on shipped content, hashed. The base game is bit-for-bit unchanged.
Verdict: clean (audit only; pinned)
All 1 tests answer all four questions; no findings. Notes: seeded (SEED 20261121). The script checks that it reached a split, a bankruptcy, penalties, exactly one default and a pay-off. It writes `user://golden_history_record.txt` on purpose, as a diff aid, and no test reads that file back.

### test_content_library.gd  (29 tests)
Target: the shipped stalks/events load clean, the stat blocks match the documented table, 45/45 pools, a full match on real content, and the validator breaking a good stalk one way at a time.
Verdict: has findings
Findings:
- FS11 | `test_loading_is_deterministic_in_order` | Q2 | medium
  Evidence: the test compares two `load_from()` calls in the same process, on the same platform. The guarantee it describes is the id sort (`library.stalks.sort_custom(_by_id)`, content_library.gd:128, plus `loaded_names.sort()` :113). Without those sorts, two listings on the same machine would still agree, so the test cannot catch the cross-platform drift it names. `test_the_expected_stalk_ids_are_present` sorts before comparing, so nothing asserts the order.
  Recommendation: rewrite. Assert that `_library.stalks` ids are in ascending order.

### test_achievement_rules.gd  (28 tests)
Target: `AchievementRules` thresholds and near-misses (all-in, diversified, loan, split/bankrupt from holdings-before, win/lose, net-worth targets, doubled/halved, mortgage/century, lifetime ladders).
Verdict: has findings
Findings:
- FS12 | `test_every_id_these_rules_award_is_in_the_catalogue` | Q2 | low
  Evidence: the setup is 10 years, a winner, net worth 10000, so it never produces MORTGAGE, CENTURY, HALVED, NETWORTH_HUNDRED, LOSE_ONE or DEFAULT_LOAN. Every id the rules can return is an `Achievements.*` constant, and all 25 are in `ALL` (achievements.gd:117-125), so the check is close to tautological.
  Recommendation: keep. It is cheap; no change needed.

### test_achievements.gd  (11 tests)
Target: the catalog (25 ids, no case collisions, title-case one-game ids per D57), and a rematch forgetting held-before (D124).
Verdict: has findings
Findings:
- FS13 | `test_the_unconfirmed_ids_are_real_ids`, `test_the_win_achievement_keeps_the_spelling_that_actually_fired` | Q4 | low
  Evidence: `test_nothing_is_waiting_on_a_backend_check` asserts `UNCONFIRMED_CASING == []`. While that holds, the strays loop runs over nothing and cannot fail. The win-spelling test repeats line 76 of `test_the_two_single_game_achievements_are_title_case` (`assert_eq(Achievements.WIN_ONE, &"SSS_Win_One_Game")`).
  Recommendation: keep. Both are harmless and their comments explain the intent. Optionally merge the duplicate.

### test_game_mode.gd  (34 tests)
Target: D171. BASE is the default; `MatchSetup` picks the pipeline, content and loans; player trades reach flow; the mode on the wire; the lobby row; the title screen; only MatchSetup branches on the mode.
Verdict: has findings
Findings:
- FS14 | `test_a_base_game_trade_touches_no_market` | Q2 | low
  Evidence: `assert_null(authority.state.market)` after a buy. `market` is null from the start of a base match and nothing on the base buy path could create one.
  Recommendation: keep or delete. It is a trivial check.
- FS15 | `test_a_stalkleheads_match_without_its_market_cannot_change_hosts` | Q2 | low
  Evidence: the return value of `StateSync.apply_state(replica, old_build, ...)` is ignored, and only `opened["error"] != ""` is asserted. Any other refusal from `HostSession.take_over` would also pass. The intended refusal is `MatchSetup.why_not_take_over`'s "no market to carry on from".
  Recommendation: fix. Assert that apply_state returned "" and that the error contains "no market".
- FS16 | (file) | Q3 | low
  Evidence: docs/testing.md gives the count as 33; the file has 34 `func test_`.
  Recommendation: fix the doc count.

### test_price_ledger.gd  (6 tests)
Target: StalkleHeads P1 (the ledger sums to the move) and the `int(fair+carry+flow)` identity on a hand-rolled year; ledger lines; determinism.
Verdict: has findings
Findings:
- FS17 | (header / `_run_match`) | Q3 | low
  Evidence: the header (lines 5-8) says EarningsYearResolver "does not exist yet". docs/testing.md:264-268 justifies the hand-rolled loop because "random net shares exercise flow, which the real pipeline cannot until S4's desk", but the desk exists now (NpcDesk; test_npc_desk.gd). P1 on the real pipeline is `test_every_ledger_balances_and_is_the_yearly_change` (test_earnings_year_resolver.gd:210). The identity check is also in test_company_fundamentals.gd:272.
  Recommendation: keep, and update the header and doc rationale. Or trim the 40x30 run if suite time matters.

### test_final_board.gd  (8 tests)
Target: the result screen → final board → back (audit 17.9), Play again in solo (D122).
Verdict: has findings
Findings:
- FS18 | `_finished_match` (used by 6 tests) | Q2 | medium
  Evidence: the helper is `while not session.state().is_over: session.set_ready(...)` with no iteration cap. A regression where readying does not advance (a refused set_ready, a ready-gate change) makes the suite hang instead of failing. Compare test_year_resolver's `advances < 50` guard.
  Recommendation: fix. Add a counter cap and an assert.
- FS19 | `test_a_board_still_being_played_is_not_a_way_back` | Q2 | low
  Evidence: `main.start_match(GameSettings.new())` with `rng_seed` 0, which `LocalSession.build_authority` replaces with a time-based seed (local_session.gd:48-49). The assertion does not depend on the outcome, but this breaks the "always seed" rule in docs/testing.md.
  Recommendation: fix. Set `rng_seed`.

### test_move_conditions.gd  (13 tests)
Target: D302 movement conditions: the check, selection per line kind, the validator, persistence, the News Flow tool.
Verdict: has findings
Findings:
- FS20 | `test_market_news_reads_this_years_moves_before_its_dollars` | Q2 | low
  Evidence: line 173 is `var rng: RandomNumberGenerator = RandomNumberGenerator.new()` with no seed. Each case leaves at most one eligible line, and `MarketNewsRules.draw` picks the least-drawn line (market_news_rules.gd:69-80), so the result does not depend on the seed. It still breaks the seeding convention.
  Recommendation: fix. Use `StalksFixture.rng(n)`.

### test_market_readouts.gd  (32 tests)
Target: S7 / D179. Readouts checked against an independent working-out over seeded WireMatch games; text charts; formatters.
Verdict: clean
All 32 tests answer all four questions; no findings. All matches are seeded through WireMatch.start(seed, ...), and the expected values are worked out separately from the readouts.

### test_balance_smoke.gd  (31 tests)
Target: StalkleHeads balance smoke (D144-D150, D232-D272, D304). 30 seeded matches in before_all, read-only afterwards. Lever identity at published values; margin model.
Verdict: has findings
Findings:
- FS21 | `test_weighted_sources_are_picked_by_weight_with_one_draw` | Q4 | low
  Evidence: this is the only test of `WhisperRules.roll_source` in the suite (grep), and it sits in a balance smoke file rather than with the whisper/news tests.
  Recommendation: keep; consider moving it to the news area's whisper tests.

---

### Coverage gaps (area)
Ranked by risk.

1. **The static-stalk guards in `YearResolver`: none is tested.** (src/sim/year_resolver.gd:62, :78, :105, :126) — risk medium. BERRY BONDS is held only by the stub's own static check and a price that never reaches 0 or 151 (FS1). An event aimed at a static stalk, or a static stalk priced above 150, is never set up.
2. **`EventPool.bag_state` / `restore_bags` / `event_ids` have no tests and no callers anywhere in src/** (event_pool.gd:65-101; grep finds no references outside the file) — risk medium. Their comments cite D177 and `EarningsMarket.content_key`, which no longer use them. Either this is dead code, or base-game event bags are meant to survive a snapshot or host change and are not; this audit did not check which.
3. **Softened bear moves and unsoftened contrarian moves** (random_range_price_model.gd:170-195) — risk low-med. Only the golden hash covers them. The docs claim "truncation direction" is covered, but that test checks engine `int()` (FS9).
4. **The rest of the missed-payment year** (loan_rules.gd:192-204): `interest_added` on the penalized balance, and `min_payment` re-amortized over `years_remaining` after a miss. The miss tests assert only `penalty_added`; only the golden hash covers the rest — risk low.
5. **`StalkState.did_split` cleared at the start of the next year** (year_resolver.gd:40-41). The UI reads this flag, and no test sees a split one year and checks the flag is false the next — risk low.
6. **`TradeRules.validate_buy` refusing a bankrupt player** (trade_rules.gd:59) **and `validate_sell` on a bankrupt stalk** (:97-98) — no direct test. Both are mostly unreachable in play: the player's cash is 0 and their holdings are wiped — risk low.
7. **The default weights 7:5 and the default contrarian 10%** (game_settings.gd:87-92) — only the golden hash and the contrarian test's use of defaults cover them (FS10) — risk low.
8. **`YeehawRules` has no pure unit tests** (src/sim/yeehaw_rules.gd). The rules are exercised only through sessions and UI (test_client_board.gd:382, test_networked_session.gd:185, test_away_players.gd:290). The game-over and unknown-player branches of `validate_give` are not seen directly — risk low.
9. **An exact tie through the pipeline** (year_settlement.gd:559-562 → `TradeRules.winners`). Tie-breaking is tested only by calling `TradeRules` directly with hand-set net worths. That is adequate, because settlement just calls it — risk low.

Checked and found covered: `MoneyRules` (test_one_more_turn.gd 167-185), `GameState.final_result`/continued (test_one_more_turn), the away/ready helpers (test_away_players, test_host_migration), `DividendRules` (StalkleHeads, test_company_fundamentals), and splits, bankruptcy, net worth and tie-breaking per the docs claims (test_year_resolver, test_trade_rules).

## Area: stalkleheads-economy
Files: 9   Tests: 272   Findings: 20 (high 0 / medium 4 / low 16)

Test counts per file (grep `^func test_`): resolver 49, margin_rules 45, margin_year 16, regime_rules 16, npc_desk 53, one_more_turn 19, company_fundamentals 37, company_content 15, rematch 22.

Evidence method: read every test and the src it targets. One probe run outside the repo (scratchpad script, `--script`, repo untouched) for FE1.

### test_earnings_year_resolver.gd  (49 tests)
Target: the StalkleHeads year pipeline (S3, D152-D160), market news (D209, D210, D301), index/bond/bankruptcy/split/dividends, seam scans (§13.3, §3.7).
Verdict: has findings
Findings:
- FE8 | `test_the_mood_label_moves_no_price_except_through_the_market_news` | Q3 | low
  Evidence: since D301 the market news is chosen from this year's mood (`moves_before_news`, earnings_year_resolver.gd:169-171), not `last_mood`, so "except through the market news" is stale. The only remaining reader of `last_mood` before prices is the squeeze end/drift (`_end_or_hold_squeezes`, :353, :358, D220), which this test excludes by using `_quiet_resolver()` (no template, so no squeeze).
  Recommendation: fix — rename/reword the comment to say the squeeze is the one remaining channel and is excluded here on purpose.
- FE9 | `test_the_price_path_uses_no_transcendental_function` | Q2 | low
  Evidence: the scanned list (:718-727) omits `short_interest_rules.gd` (spike, end chance, drift all feed the price since D213/D220) and `market_news_rules.gd` (news dollars, D209); the `**` power operator is not searched for. All are clean today (grep found none).
  Recommendation: fix — add the two files and `"**"` to the scan.
- FE10 | `test_no_shared_pipeline_file_asks_which_mode_it_is` | Q2/Q4 | low
  Evidence: list (:700-707) omits `src/sim/year_pipeline.gd`, the base class both resolvers extend. The `settings.mode` half is superseded by test_game_mode.gd `test_only_match_setup_branches_on_the_game_mode` (whole-src scan); only the `market != null` half is unique, and it would miss `market == null` / `if state.market:`.
  Recommendation: fix — add year_pipeline.gd; match `market == null` too.
- FE11 | `test_index_move_counts_only_companies_alive_at_the_start_of_the_year` | Q2 | low
  Evidence: :575-582 never passes a company whose `before` price is <= 0, so the `if was <= 0: continue` branch (earnings_year_resolver.gd:529-531) the title names is not exercised; it tests the -100 rule and the empty case.
  Recommendation: fix — add a constituent with `before.price = 0` and assert it is not counted.

### test_margin_rules.gd  (45 tests)
Target: MarginRules on the study's worked figures §12 A/C/E (D266-D268, D273, D274): limit, buying power, call line, settlement, forced sale, wipe-out, READY warnings.
Verdict: has findings
Findings:
- FE12 | `test_ready_warns_only_below_the_clearing_level_with_no_call` | Q2 | low
  Evidence: last assertion (:558-560, "cash covers it") also passes through `equity_percent < CLEAR_AT_PERCENT` being false (cash 6000 + 6000 held - 5000 owed = 116%). The `holdings_at_wipe_out(player) <= 0` branch (margin_rules.gd:210) cannot change the outcome: cash >= owed + interest implies equity >= holdings, i.e. >= 100%.
  Recommendation: keep — note the branch is redundant; or delete the redundant src branch (code change, not test).
- FE13 | `test_a_settled_call_refuses_a_buy_that_would_reopen_it` | Q4 | low
  Evidence: :292 sets `_monorail.price = 11`, already 11 from `_after_the_crash`; message "22 more keeps 40%" is the cost, not shares. Both `validate_buy` assertions repeat inside `test_the_most_a_settled_call_may_buy_is_what_validate_buy_allows` (:307-308).
  Recommendation: merge — fold into the following test.

### test_margin_year.gd  (16 tests)
Target: margin inside a StalkleHeads year (M2): year end in YearSettlement, step-0 forced sale, flow, MatchAuthority actions, digest, D311 preview.
Verdict: has findings
Findings:
- FE1 | `test_a_year_end_below_the_line_makes_a_call` | Q2 | medium
  Evidence: probe (same seed 41, same set-up) prints `wiped=true in_call=false`: the test takes the `if change.wiped_out` branch (:122-123) and never sees a call. The else branch only checks `change.in_call == is_below_call_line(...)`, which restates `year_end` (margin_rules.gd:439-441). Nothing asserts `in_call == true` through the pipeline; docs/testing.md lists "a call made below the line". Comment "unless the two rows rose by about a half" is also wrong (no call needs roughly +23%).
  Recommendation: rewrite — set owed so equity lands strictly between 0% and 30% after the seeded year (e.g. pick owed from the known post-year prices, or seek a seed), then `assert_true(change.in_call)` and `assert_true(player.margin_call)`.
- FE5 | `test_a_seeded_match_with_a_borrower_runs_to_the_end` | Q2 | low
  Evidence: :397 `assert_lte(borrower.margin_owed, maxi(0, owed_limit) * 2 + 100000)` — with 10,000 starting cash this bound is effectively unreachable; only `state.year == 11` and the final net worth assert anything.
  Recommendation: fix — drop the bound or assert owed <= owed_limit right after each buy.
- FE6 | `test_buy_borrows_only_when_the_request_allows_it` | Q2 | low
  Evidence: :315 `assert_eq(net_shares_traded.get(row.id, 0) >= shares, true, ...)`. The entry already holds the desk's year-1 net for that row (resolver :184-186); a desk sale would break it, a desk buy would hide a missing record.
  Recommendation: fix — read the entry before the buy and `assert_eq(after, before + shares)`.
- FE14 | file header | Q3 | low
  Evidence: :8-9 "no match turns it on until phase M4" — M4 is done (margin-trading-study.md:716, D274); `MatchSetup.apply_mode_rules` sets it (match_setup.gd:66-68).
  Recommendation: fix — reword the header.

### test_regime_rules.gd  (16 tests)
Target: transition matrix, quality bias, aging, recovery, damping, published tables (§3.3, D131, D151).
Verdict: clean
All 16 tests answer all four questions; no findings. (`PAYOUT_SCALE` is pinned in test_company_fundamentals.gd instead.)

### test_npc_desk.gd  (53 tests)
Target: NPC desk content, §5.4 determinism, eight strategies (D169), trading, flow, short interest and squeeze (D213, D220, D233, D272, D301), D255/D258 trade records.
Verdict: has findings
Findings:
- FE2 | `test_short_ignores_a_company_losing_money` | Q2 | medium
  Evidence: meowly at price 1000, profit -5000: P/E = -200. SHORT scores `-pe` (npc_desk.gd:218) = +200 and sorts lowest-first (:354-357), so meowly ranks last whether or not the `eps <= 0.0` guard (:212) exists. The test cannot fail if the guard is removed for SHORT.
  Recommendation: rewrite — make the loss-maker the only living candidate (bankrupt every other company) and assert `target_for(SHORT, ...) == &""`.
- FE7 | `test_the_pipeline_settles_the_desk_through_splits_and_bankruptcy` | Q2 | low
  Evidence: :394-404 dooms pillows and checks only the bankruptcy wipe-out; no split happens. `NpcDesk.split` through the pipeline (resolver :643) is not exercised by any test here (only directly, `test_a_split_doubles_shares_and_shorts`).
  Recommendation: fix — add a forced split (as test_earnings_year_resolver `test_a_split_doubles_holders...` does) or rename.
- FE15 | `test_a_squeezed_company_is_not_shorted_again_or_flagged` | Q2 | low
  Evidence: `while company.in_squeeze():` (:692) has no year cap, unlike `test_squeezes_run_for_years_of_no_fixed_length` (`years < 30`). Deterministic today; a change that stopped squeezes ending would hang the suite rather than fail.
  Recommendation: fix — add a cap and assert it was not reached.
- FE16 | `test_a_player_cannot_sell_what_they_do_not_hold` | Q4 | low
  Evidence: asserts only `TradeRules.validate_sell(...) != ""`, the base rule already covered by test_trade_rules.gd:138 `test_selling_what_you_do_not_own_is_rejected`.
  Recommendation: keep — intentional §14 q10 pointer; harmless.

### test_one_more_turn.gd  (19 tests)
Target: D308 playing on (both modes), session game_over once, MoneyRules ceiling, screens and pause menu.
Verdict: has findings
Findings:
- FE17 | file scope | Q2 | low
  Evidence: :10 `const WireMatch := preload("res://tests/fixtures/wire_match.gd")` — `WireMatch` is already a global `class_name` (wire_match.gd:1); the const shadows it. Also `test_the_year_by_year_page_is_filled_fresh_each_time` awaits a fixed `wait_physics_frames(1)` (:306); the rest is synchronous.
  Recommendation: fix — drop the preload; keep the one frame unless it flakes.

### test_company_fundamentals.gd  (37 tests)
Target: earnings, industries, valuation, price identity, split, dividends (§3.3-§3.6, §3.10a, D129-D135).
Verdict: has findings
Findings:
- FE3 | `test_industries_advance_in_id_order_whatever_order_they_are_held_in`, `test_one_industry_draws_once` | Q3 | medium
  Evidence: `IndustryState.advance_all` and `IndustryState.advance` have no caller in src/ or tools/ (grep). Since D205 the live draws are `EarningsYearResolver.draw_ahead` (earnings_year_resolver.gd:215-218, its own `_industry_by_id` sort). The id-order guarantee that ships is untested; these test a dead path. (`next_performance` in the other two industry tests is also dead, but wraps the live `performance_after`, so those still guard the formula.)
  Recommendation: rewrite — call `draw_ahead` on two markets holding industries in different orders and compare `industry_rolls` and RNG state; delete the dead-path tests or the dead functions.
- FE4 | `test_earnings_season_draws_exactly_twice` | Q3 | medium
  Evidence: `CompanyState.advance_earnings` has no caller in src/ or tools/. Production draws a company's season in `EarningsYearResolver.draw_company_earnings` (:474-484) and replays it with `replay_earnings`. The two-draws contract that ships is not checked against a twin. `test_years_in_regime_counts_up_and_resets_on_change` also goes through `advance_earnings`, but its target (`enter_regime`) is live.
  Recommendation: rewrite — twin-check `draw_company_earnings` / `draw_ahead` (one swing per industry + two draws per living company).

### test_company_content.gd  (15 tests)
Target: 18 profiles / 6 industries content and the validator (D128, f41d317 roster).
Verdict: clean
All 15 tests answer all four questions; no findings. (Untested validator branches listed under gaps.)

### test_rematch.gd  (22 tests)
Target: D124 rematch over a real socket: offer, new seed, seats keeping name and Steam ID, peer map, asks, result-screen/board wording.
Verdict: has findings
Findings:
- FE18 | whole file | Q2 | low
  Evidence: every network step waits a fixed frame count, `NetHarness.settle` = `wait_process_frames(frames)` (net_harness.gd:139-140), 6-10 frames, rather than `wait_until` a condition (as `await_join` / `drop_client` do). Loopback makes this reliable today; it is timing-based. Also the file is base-game only (`StalksFixture.make_settings()`, base `ContentLibrary`), although it sits in this area; see gap 4.
  Recommendation: keep — consider `wait_until` on the expected state for the assertions that depend on a reply.

### Docs claims (docs/testing.md) for this area
- FE19 | testing.md table rows :147-148 | low
  Evidence: test_margin_rules.gd says 37 tests, file has 45; test_margin_year.gd says 14, file has 16. test_one_more_turn.gd has no table row (prose at :808-836 only), and that prose omits `test_the_year_label_counts_towards_the_length_until_the_end`.
  Recommendation: fix — update the counts and add the row.
- FE20 | testing.md S3 section (~:266) and NPC desk table ("Short interest" row) | low
  Evidence: "Tests that need one event build their own `EventPool`" — the resolver tests use market news via `StalksFixture.news_with_market` (D209); no `EventPool` appears in the file. "The flag (10%) and the chance (25%) as constants" and "fires about a quarter of the time" — the test pins 20 rising to 50 at 75% shorted (D272) and expects `_chance_for_shorted(...) * 4` of 400, not a quarter.
  Recommendation: fix — reword both passages.

### Coverage gaps (area)
1. No recorded StalkleHeads trace — risk med. Every determinism check here is run-vs-run in the same build (`test_the_same_seed_reproduces_a_whole_match`, `test_the_same_seed_reproduces_the_desk_too`, one_more_turn's `test_the_same_seed_plays_on_the_same_way`). A self-consistent change to draw order or arithmetic in earnings_year_resolver.gd / company_state.gd / npc_desk.gd passes all of them. test_golden_history.gd covers the base game only (left as is). Intended changes (D301 changed seed 4242's later years) mean any such trace needs a deliberate re-record step.
2. Live draw functions untested directly — risk med. `EarningsYearResolver.draw_ahead` (industry id order, one swing per industry, two draws per living company) and `draw_company_earnings` (:212-223, :474-484). Their tests target dead `IndustryState.advance_all` / `CompanyState.advance_earnings` (FE3, FE4).
3. NPC short seller in a squeeze — risk med. `_trade_short` partial cover via `ShortInterestRules.cover_now` (npc_desk.gd:304-317), with and without a target, and the short-reduction branch `change < 0` (:339-343) have no exact-figure test. Only "short interest never rises" is asserted (FE15's test). `Situation.SOLD` and `Situation.COVERED` outcomes are never asserted in test_npc_desk.gd (only as chatter words).
4. StalkleHeads rematch — risk med. `HostSession.offer_rematch` rebuilds via `LocalSession.build_authority` on duplicated settings (host_session.gd:453-458). No test does a StalkleHeads rematch: fresh market, desk, `next_draws`, `margin_owed`/`margin_call` reset, `continued` false. `apply_mode_rules` idempotence alone is covered (test_margin_screen.gd `test_turning_margin_on_twice_gives_the_same_settings`).
5. Split of a squeezed company — risk low. `CompanyState.split_if_above` halves `squeeze_premium` (company_state.gd:271-272); no test.
6. Margin across the continue boundary — risk low. A call made at the real final year end, sold at step 0 after `continue_match` (D308): no assertion in test_one_more_turn.gd or test_margin_year.gd.
7. Validator branches — risk low. Negative `industry_beta_percent`, starting margin > 100, company with no id or no display name (content_library.gd:651-690) have no test.
8. `MarginRules.interest_due` — risk low. No direct test; feeds the bottom bar (gameplay_screen.gd:1006). The same arithmetic is checked through `year_end`.

## Area: stalkleheads-social
Files: 7   Tests: 333   Findings: 15 (high 1 / medium 5 / low 9)

Counts per file (grep `^func test_`): test_news 66, test_news_filter 11, test_npc_chat 25,
test_npc_chat_responder 26, test_npc_chat_suggestions 4, test_messages 147, test_chat_rooms 54.
No test was run; every finding below is from reading the test against current src/.

### test_chat_rooms.gd  (54 tests)
Target: ChatRooms on the host (D279), restore after migration (D280), limits (D286), MessageBook's room copy, MessageRules relay to a room.
Verdict: has findings
Findings:
- FN1 | `test_leaving_frees_a_place_under_the_owned_limit` | Q3 (still serving purpose) | severity high
  Evidence: test_chat_rooms.gd:285-289 creates only 3 rooms (A, B, C), leaves A, then asserts D is allowed. Since D286, `ChatRooms.MAX_OWNED` is 10 (src/net/chat_rooms.gd:49), so D is allowed whether or not leaving freed a place. If `_owned_by` stopped dropping a room on leave, this test would still pass. A false green: the rule "leaving frees an owned place" has no working test.
  Recommendation: fix. Create `ChatRooms.MAX_OWNED` rooms (spaced past CHANGE_WINDOW_MSEC, as `test_a_player_may_run_three_rooms_and_not_four` does). Assert the next create is refused, leave one room that has another member, then assert the create succeeds.
- FN2 | `test_a_player_may_run_three_rooms_and_not_four`, `test_a_match_may_have_ten_rooms_and_not_eleven` | Q3 | severity low
  Evidence: the bodies loop over `ChatRooms.MAX_OWNED` (10) and `MAX_ROOMS` (20) correctly, but the names still give the pre-D286 numbers 3/4 and 10/11. docs/testing.md already says "10 rooms run per player and 20 per match (D286)".
  Recommendation: fix. Rename to the constants, e.g. `..._may_run_max_owned_rooms_and_not_one_more`.
- FN3 | the limit refusals: `test_a_player_may_run_three_rooms_and_not_four`, `test_a_match_may_have_ten_rooms_and_not_eleven`, `test_the_sixth_change_in_ten_seconds_is_refused`, `test_the_limit_is_per_player` | Q2 (done correctly) | severity medium
  Evidence: each one asserts only `reason != ""` (e.g. :145, :156, :303, :324). `create` checks four different rules, each with its own text (chat_rooms.gd:306-309, 145-146): the match limit, the owned limit, the change limit, and the name check. A refusal by the wrong rule would pass. Today the order happens to give the right one (ownership is checked before the change limiter), but the test cannot tell the cases apart. The file header claims "Every refusal is checked for a reason".
  Recommendation: fix. Use `assert_string_contains(reason, "You run")`, `"rooms already"` and `"Too many room changes"` in the four limit tests.
All other tests answer all four questions.

### test_news.gd  (66 tests)
Target: StalkleHeads news S8 (D199-D215) and everything since: the validator, bands, the bag, whispers (D205, D214, D218-D220, D245-D249), same-year links (D244), sets of bands (D242-D243), source names and reputation (D252, D304-D306), determinism, and client or promoted-host replay.
Verdict: has findings
Findings:
- FN4 | `test_the_validator_checks_the_transition_matrix_and_the_strategies` | Q2/Q4 | severity medium
  Evidence: lines 311-315 sum `RegimeRules.TRANSITION` directly, so they never exercise `ContentLibrary._validate_transition_matrix` (content_library.gd:403) or its error. They duplicate test_regime_rules.gd:16-24 `test_every_matrix_row_sums_to_one_hundred`. The name, and docs/testing.md ("checking the transition matrix"), say the validator is tested here, and it is not. The strategy-warning half is fine.
  Recommendation: fix. Drop the matrix loop and rename the test to the strategy warning. If the validator's matrix error matters, make the check take the matrix as a parameter and test it with a bad row.
- FN5 | `test_each_trader_says_its_own_line_for_what_it_did` | Q2/Q4 | severity low
  Evidence: :1028 compares only the first word (`get_slice(" ", 0)`) of the chatter. `test_chatter_names_the_tickers_a_trader_traded` (:335-366) asserts the exact full text for every trader in 30 years.
  Recommendation: merge. Keep only the `news.chatter.size()` check from this test, inside the other one, and delete the rest.
- FN6 | `test_whispers_start_after_year_one_and_run_to_the_final_year` | Q3 | severity low
  Evidence: the doc comment at :589-592 contradicts itself. "at the end of the final year too (D219)" is followed by "and none after the last year" (D207 wording, superseded). The body checks the D219 behavior.
  Recommendation: fix. Delete lines 591-592 of the comment.
Coverage note on this file: `test_squeeze_and_crash_whispers_come_on_top...` backs D220 ("heard only as often as the end is likely") only by `held > 0` (:756). See gap 2.
All other tests answer all four questions. Unlike most tests here, the statistical whisper tests are seeded (`StalksFixture.rng(77)` and `rng(3)`, with 2-point tolerance).

### test_news_filter.gd  (11 tests)
Target: NewsFilter for the News Flow tab (D241, D242, D243).
Verdict: clean
All 11 tests answer all four questions; no findings.

### test_npc_chat.gd  (25 tests)
Target: the chat content and its validator (D240), keywords (D256), the library loading it (D259), off-topic words (D262), and year slots (D298).
Verdict: has findings
Findings:
- FN7 | file header | Q3 | severity low
  Evidence: lines 3-4 say "The chat itself is not built, so nothing here plays a match." The responder, the session send path and the tab were built in C1-C4 (D256-D261).
  Recommendation: fix. Point the comment at test_npc_chat_responder.gd and test_messages.gd instead.

### test_npc_chat_responder.gd  (26 tests)
Target: NpcChatResponder C1 (D256) and the MARKET year slots (D298).
Verdict: has findings
Findings:
- FN8 | `test_panic_in_a_bull_year_answers_a_tip_with_its_strategy` | Q2 | severity medium
  Evidence: :320-323 branch on `market_case(_state())` of the one seeded match (4242, year 12), so only one of the two branches ever runs. `tip_for` (npc_chat_responder.gd:208-211) has the PANIC + BULL fallback that this test exists for, and whichever branch the seed does not reach is unguarded.
  Recommendation: rewrite. Assert both cases with no `if`: the fresh match is BULL by `test_the_market_is_bull_before_any_year`, so use it for STRATEGY, and use a year whose `latest_result().mood` is BEAR for TIP.
- FN9 | `test_nothing_the_player_typed_is_ever_repeated`, `test_asking_never_moves_the_match`, `test_market_year_slots_are_the_latest_year` | Q2 | severity low
  Evidence: the responder gets `RandomNumberGenerator.new()` with no seed (:385, :407, :267). In the first two it chooses among the shipped lines, so the line drawn changes from run to run. The assertions happen to hold for any line today. Still, CLAUDE.md says "Seed the RNG explicitly in every test involving randomness."
  Recommendation: fix. Set `rng.seed = SEED` before passing it in.
- FN10 | `test_a_tip_is_what_the_traders_rule_picks_now` | Q2 | severity low
  Evidence: the expected value is `NpcDesk.target_for(VALUE, state, 0)` (:309), the same call `tip_for` makes (npc_chat_responder.gd:211). The test checks the wiring, not which company is picked.
  Recommendation: keep. The desk's pick is tested in the desk area.

### test_npc_chat_suggestions.gd  (4 tests)
Target: suggested messages (D263), each read as its topic by the shipped keywords.
Verdict: has findings
Findings:
- FN11 | `test_the_company_suggestion_names_the_top_company_of_the_board` | Q2 | severity low
  Evidence: :52 uses a hard-coded `texts[5]`, which mirrors the private `_COMPANY_INDEX` (npc_chat_suggestions.gd:43). If the list is reordered, the test reads the wrong suggestion.
  Recommendation: fix. Use `NpcChatSuggestions.TOPICS.find(NpcChatLine.Topic.COMPANY)`.

### test_messages.gd  (147 tests)
Target: private messages D192-D196 (sanitizer, limiter, relay rules, book, ALL PLAYERS, blocking, send path), trader chat C3/C4 (D260-D263), and the MESSAGES tab and chat rooms on screen (D275-D286). About 90 of the 147 tests are UI (MessagesTab, ChatPanel, theme), outside this area's "logic" brief. They were read for Q2 problems only.
Verdict: has findings
Findings:
- FN12 | `test_a_trader_reply_waits_for_its_pause`, `test_a_trader_chat_shows_the_trader_typing_with_moving_dots` | Q2 (timing) | severity medium
  Evidence: both wait on real time. :325/:330 set a 0.2 s delay and then `wait_seconds(0.4)`. :1115/:1122/:1125 set a 1.0 s delay, wait 0.5 s (1.5 / `TYPING_DOTS_PER_SECOND` = 3.0), then 0.8 s, which leaves 0.3 s of margin before asserting the reply is in. A slow headless frame could make either one flake. Neither has been seen to fail.
  Recommendation: fix. Wait for the condition instead, using `wait_until(func..., timeout)` or the book's `changed` signal with a generous timeout. Keep the "not yet at first" assertions.
- FN13 | `test_money_in_a_reply_uses_the_format_handed_in` | Q2 (shared state) | severity low
  Evidence: :408-410 set `line.text = "{price}"` on `session._library.chat.lines`. Those are the shipped book's own NpcChatLine sub-resources: `ContentLibrary.load_all` uses `load()`, which is cached, and `NpcChatContent.from_books` appends `book.lines` without copying them (npc_chat_content.gd:52). The mutation is visible to anything else that holds the cached book. Today nothing outlives the test, so it does not leak, but the safety is incidental.
  Recommendation: fix. Replace the lines with `duplicate()`d copies before editing them, as test_npc_chat_responder's `_labelled()` does.
- FN14 | `test_the_bar_has_no_rich_text_and_no_words_chat_with` | Q2 (name) | severity low
  Evidence: :950-951 check only that the title does not begin with "Chat with", and nothing about rich text. Rich text is covered by `test_no_rich_text_anywhere_on_the_tab` (:666).
  Recommendation: fix. Rename to `test_the_bar_does_not_say_chat_with`.
- FN15 | `test_the_screen_tells_the_chat_about_a_confirmed_trade`, `test_a_year_is_not_told_to_the_chat_as_a_trade`, `test_messaging_traders_leaves_the_match_as_it_was` | Q2 | severity low
  Evidence: these assert or poke private members (`_session._own_trade_id`, `_own_trade_shares` at :1232-1245; `session._send_limit` at :444). A rename breaks them silently as a parse error, and they bypass the public `note_own_trade` / MY_TRADES path. The public path is already tested in `test_my_trades_reads_the_trade_noted_this_year_and_forgets_it_after`.
  Recommendation: keep. Optionally assert through a MY_TRADES reply instead of the private fields.
All other tests answer all four questions. `_screen` and `_session` are reassigned each test and freed with `add_child_autofree`, so they carry no state between tests.

### Coverage gaps (area)
1. **Leaving frees an owned room place**: `ChatRooms._owned_by` / `leave` (chat_rooms.gd:200-218, 391). Risk high. The only test for it is the false green FN1, while docs/testing.md lists "leaving frees" among the room rules.
2. **D220 crash-whisper frequency**: `NewsSelector.crash_whisper_subject` (news_selector.gd:1083-1092) rolls against `ShortInterestRules.end_chance_percent`. The only test asserts that at least one squeezed seed was held back (test_news.gd:756). It does not check that the rate follows the end chance, and does not check that a 0% or 100% chance always holds back or always speaks. Risk medium. A wrong comparison (`<` for `<=`) or the wrong company's chance would pass.
3. **TIP for PANIC in a bear year, or in a bull year**: `NpcChatResponder.tip_for`. One branch is unexercised (FN8). Risk medium.
4. **docs/testing.md claims for test_news.gd that no test backs (stale)**:
   - Row 133 claims "whispers honest and lying as their roll says, truth 100 and 0, a one-company whisper never lying; the triggers reading real state". That is pre-D205 whisper behavior, and no test (`grep`) covers it.
   - Row 133 says 65 tests. The file has 66.
   - Line 634 says "`test_news.gd` (33 tests)".
   - Lines 316-318 say a squeeze or crash whisper's "subject and source are not asserted in a seeded match". They are, at test_news.gd:743-744.
   Risk low (docs). Fix the doc, not the tests.
5. **Restore refused at MAX_ROOMS**: `ChatRooms._why_not_restore` (chat_rooms.gd:367-368). No test fills the match and then restores a room (`grep MAX_ROOMS tests/` finds only test_chat_rooms.gd:152-155, which uses create). Risk low. After a migration, a full match could silently exceed 20 rooms.
6. **`NewsBands.regime_band`**: defined in src/data/news_bands.gd with no caller in src/ and no test. Risk low. Dead code; delete it or test it.
7. **Client-side room checks**: `ClientSession` uses `MessageBook.is_room_member` before asking to invite or kick (client_session.gd:434, 447). No unit test calls `is_room_member`, and these checks are not in test_chat_rooms or test_messages. Risk low. This belongs to the wire area (test_chat_rooms_wire.gd), so flag it to that auditor.

## Area: net-wire (W)
Files: 18 (12 test files + 6 fixtures)   Tests: 319   Findings: 29 (high 0 / medium 10 / low 19)

Evidence runs:
- Probe (scratch script outside repo): seed 4242, base game, year 1 draws event `submissives_bull_4` with 1 or 2 players. So the `pass_test` branch in test_networked_session is dead today (FW7).
- No GUT run of my files completed. `-gtest=` was ignored and the whole suite started, so I killed it. Before that it passed test_chat_rooms_wire.gd and test_client_board.gd with no failures.

---

### test_wire.gd  (28 tests)
Target: StalkleHeads over the wire (S6, D176-D178, D209, D213, D273, M3). Covers snapshot and replay bit-equality, history, migration determinism, refusing malformed blocks, payload size, packing widths, and the base-game wire staying unchanged.
Verdict: has findings
Findings:
- FW9 | `test_a_stalkleheads_match_can_change_hosts` | Q2 | low
  Evidence: the docstring says "its draws now the same as the old host's would have been". The only assert is `assert_eq(MatchSetup.why_not_take_over(replica), "")` (l.389).
  Recommendation: fix. Reword the docstring to "take-over is permitted". `test_a_promoted_host_makes_the_years_the_old_host_would_have` already proves the draws.
- FW10 | `test_a_failed_company_has_no_valuation` | Q2 | low
  Evidence: the docstring says "on the host as on a replica (D176)", but only `played.state.market.companies` (the host) is checked (l.695-706). The replica side is covered only indirectly, through `company_lines` in the snapshot tests.
  Recommendation: fix. Apply the snapshot to a replica and assert the same four fields, or drop "as on a replica".
- (folded into FW8) `test_a_base_snapshot_clears_a_stale_market` builds from `GameSettings.new()`, which has seed 0 and so falls back to a wall-clock seed (local_session.gd:48-49). The result does not depend on the seed.

### test_state_sync.gd  (38 tests)
Target: snapshot completeness (D105), RNG position, round trips of the market, holdings, loans, settings, margin (M3, D273) and history (D118), refusing mismatched content, and only built-in types on the wire.
Verdict: has findings
Findings:
- FW1 | file header | Q3 | medium
  Evidence: l.10-12 says "the second is `host_session.gd` validating every request against its own state, tested in test_host_session.gd". **tests/unit/test_host_session.gd does not exist.** The integrity half the header points to has no file.
  Recommendation: fix. Point at the real coverage, or see the coverage gap G1.
- FW2 | `test_every_player_is_sent_the_same_snapshot` | Q2 | medium
  Evidence: `encode_state(state, rng_state)` (state_sync.gd:60) has no recipient parameter. `_replica_of(state)` is called twice on the same input (l.93-94), so the test compares a function with itself and cannot fail. The real property ("one snapshot, not one per recipient") lives in `HostSession._broadcast_state` / `_advance` (host_session.gd:997-1002, 1040-1044), and no test covers it.
  Recommendation: rewrite as a 3-peer harness test asserting that both clients' `_rpc_state` payloads are equal, or delete it and record the property as structural.
- FW3 | `test_a_player_sees_their_own_cash`, `test_a_rivals_whole_position_is_sent`, `test_another_players_net_worth_is_sent`, `test_a_rivals_position_round_trips_onto_a_client` | Q4 | low
  Evidence: the "own" vs "rival" framing has nothing behind it because there is no viewer. These are field round trips that overlap `test_a_snapshot_round_trips_holdings_and_loan`.
  Recommendation: merge into one round-trip test per field group.
- FW4 | `test_a_rival_sold_out_of_a_stalk_stops_being_an_investor` | Q4 | low
  Evidence: `set_shares(40)` then `set_shares(0)` happens before encoding (l.134-135). This tests `PlayerState.set_shares` deleting the key, not the wire. The wire-level case is `test_sold_out_positions_disappear_from_the_replica`.
  Recommendation: delete, or move it to the PlayerState tests.

### test_networked_session.gd  (48 tests)
Target: a host and a client over real ENet. Covers seating, yeehaw, trades applied by the host, refusals reaching only the asker, the all-ready gate, drops marked away (D110), the reclaim (D105, D116, D122), lobby lifecycle (D48, D49), and name sanitising.
Verdict: has findings
Findings:
- FW5 | `test_a_client_cannot_act_as_another_player`, `test_seeing_a_rivals_cash_does_not_let_a_client_spend_it` | Q2/Q4 | medium
  Evidence: both call `client.request_buy(&"p0", ...)`. `ClientSession.request_buy` returns at `if not _may_act(player_id)` (client_session.gd:222) before any packet leaves, so the host is never exercised. The first test's own comment admits this ("really asserting that the client-side guard also refuses"). The two are the same test. docs/testing.md:161 lists both as wire coverage.
  Recommendation: merge into one test and label it client-side. Add a raw `_rpc_buy.rpc_id(1, ...)` test (see G1).
- FW6 | `test_readiness_is_visible_to_the_other_side` | Q2 | medium
  Evidence: the only assert is that the client's **own** replica shows p1 ready (l.408-411). That the host's readiness reaches the client is never asserted, and the closing `host.set_ready` plus settle (l.413-414) has no assert at all.
  Recommendation: fix. Before the host readies, assert `client.state().player_by_id(&"p0").is_ready` after `host.set_ready(&"p0", true)` in a 3-player match, or with the year gate held.
- FW7 | `test_the_client_receives_the_years_event_and_its_text` | Q2 | low
  Evidence: `if host_result.event == null: pass_test(...)` (l.454-456). The probe shows seed 4242 fires an event in year 1, so the branch is dead. A content or seed change would make the test pass silently.
  Recommendation: fix. Replace with `assert_not_null(host_result.event, "seed 4242 draws an event")`.
- FW8 | `_connect_lobby`, `_match_with_steam_ids`, `test_a_client_in_a_lobby_does_not_think_the_match_is_on` | Q2 | low
  Evidence: `StalksFixture.make_settings()` leaves `rng_seed = 0` (stalks_fixture.gd:119-123), so the seed falls back to the wall clock (local_session.gd:48-49). The same applies across the area: test_client_board `_started_match`/`_joined_lobby`/`_board_on_a_match_in_progress`, test_chat_rooms_wire `_connect_three`, test_messages_wire `_connect_three`, test_music_wire `_connect` and the solo tests, test_transport `_settings`, and test_wire `test_a_base_snapshot_clears_a_stale_market`. No assertion depends on the draw (year-1 trades on prices of about 100), but this breaks CLAUDE.md's "Seed the RNG explicitly in every test involving randomness".
  Recommendation: fix. Set `rng_seed` in each helper, or give `make_settings` a fixed default.

### test_local_session.gd  (26 tests)
Target: the offline session seam. Covers start-up, the seed recorded, trades and their refusals, pre-checks agreeing with enforcement, ready-up and the year gate, a full solo match, and loans.
Verdict: has findings
Findings:
- FW12 | `test_trading_is_refused_once_the_game_is_over` | Q2 | medium
  Evidence: `watch_signals` runs once, then `request_buy` emits `action_rejected`. The second `assert_signal_emitted(_session, "action_rejected")` after `set_ready` (l.266-267) is already satisfied by the buy, so it **cannot fail**. "Ready after the match is over is refused" is unguarded.
  Recommendation: fix. Use `assert_signal_emit_count(..., 2)`, or re-`watch_signals` / clear between the two.
- FW13 | `test_paying_a_loan_is_validated` | Q2 | low
  Evidence: only `action_rejected` is asserted (l.300). If the loan were never granted, the pay would be refused for "no loan" and the test would still pass. `test_a_loan_pays_out_and_shows_in_net_worth` covers the same setup, so this is a latent risk, not a live one.
  Recommendation: fix. Assert `has_outstanding_loan()` before paying, and check the reason.
- FW14 | `test_two_sessions_with_the_same_seed_play_identically`, `test_trading_is_refused_once_the_game_is_over` | Q2 | low
  Evidence: the `while not ...is_over:` loops have no guard (l.95-98, 259-260), so a regression would hang the run instead of failing. `test_a_full_solo_game...` does have a guard.
  Recommendation: fix. Add a guard counter.

### test_transport.gd  (22 tests)
Target: the transport seam (D56, D74). Covers a non-ENet peer, failures surfacing, the hint from below, the LAN ranking, and ENet error wording.
Verdict: has findings
Findings:
- FW15 | `test_the_enet_transport_names_its_port` | Q4 | low
  Evidence: this is a strict subset of `test_the_hint_names_an_address_not_just_a_port` (both assert the hint contains "42420").
  Recommendation: delete.
- FW16 | `test_a_mistyped_address_says_to_check_it` | Q2 | low
  Evidence: `EnetTransport.new(42420, "nope").open_client()` performs a real name resolution. A DNS search suffix or an ISP's NXDOMAIN redirect can resolve a single-label name, and then the test fails along with its two `assert_engine_error` expectations. It depends on the environment.
  Recommendation: fix. Use a reserved invalid name, such as `"nope.invalid"` (RFC 6761).
- FW17 | `test_a_host_can_be_built_...`, `test_a_client_can_be_built_...`, `test_the_joining_hint_comes_from_the_transport` | Q2 | low
  Evidence: the returned `HostSession`/`ClientSession` nodes are never added to the tree or freed, which leaves orphans.
  Recommendation: fix. Call `autofree(result["session"])`.

### test_steam_transport.gd  (34 tests)
Target: SteamTransport argument checks, the lobby browser and rows, lobby-departure bit decoding (D68), refusal wording, `+connect_lobby` parsing (D69), the warm-up headless guard (D59), and the visibility no-ops (D106).
Verdict: has findings
Findings:
- FW18 | `test_the_browser_survives_having_no_service`, `test_it_is_a_transport`, `test_warming_up_steam_does_nothing_without_a_display`, `test_lobby_visibility_is_a_no_op_without_steam` | Q2 | low
  Evidence:
  - `assert_true(true, ...)` (l.115).
  - `SteamTransport is Transport` is decided at compile time.
  - In the warm-up test, the first assert checks the environment, and `main.session()` is null whatever happens.
  - `current_lobby()` was already 0.
  The real guard in each is GUT's error tracker failing on an engine error (`error_tracker.gd:35`, `treat_engine_errors_as = FAILURE`), so they do function as crash tests. The asserts just do not carry the meaning they claim.
  Recommendation: keep. Rename or comment them as crash guards and drop the tautological asserts.

### test_steam_identity.gd  (12 tests)
Target: steam_id surviving the snapshot (audit 17.7), lobby row portraits (D277), the supporter note, and Steam-absent answers.
Verdict: has findings
Findings:
- FW19 | `test_a_steam_account_is_not_redacted_from_rivals`, `test_asking_for_an_avatar_without_steam_does_nothing` | Q4/Q2 | low
  Evidence:
  - The first duplicates `test_a_steam_account_survives_the_snapshot`. `encode_state` has no viewer, so "seen_by_ada" means nothing.
  - The second: `avatar_ready` would arrive asynchronously anyway, so asserting it was not emitted synchronously proves little. Its real guard is "no crash".
  Recommendation: merge the first into the round-trip test. Keep the second as a crash guard.

### test_launch_args.gd  (23 tests)
Target: `--host`/`--join` dev flags (parse, defaults, `--game`, `--seed`, `--port`) and Main applying them.
Verdict: clean (see G5 for untested flags)
All 23 tests answer all four questions; no findings. The ports come from `TestPorts.LAUNCH_BASE`, and the failed bind is expected through `assert_engine_error`.

### test_client_board.gd  (34 tests)
Target: the client's lobby-to-board path. Covers the board filling, detached screens going quiet, a kick ending the lobby, controls driving the host, the ready and yeehaw UI, the host leaving (D68-ish), history in the welcome (D118), the host redrawing on a rejoin (D120), and the event strip on a rebuilt board (D121).
Verdict: has findings
Findings:
- FW21 | `test_a_lobby_swapped_out_on_start_ignores_the_state_that_follows` | Q2 | medium
  Evidence: the test ends `assert_true(true, ...)` (l.102). It never asserts that the lobby actually left the tree (`remove_child` runs only if `play_requested` fires, via lobby_screen.gd:356-357) or that the state push arrived afterwards. If `match_started` stopped reaching the lobby, the scenario would not happen and the test would still pass. `test_a_board_out_of_the_tree_ignores_a_trade` has the same `assert_true(true)`, but there the test detaches the board itself, so it is fine (low).
  Recommendation: fix. Assert `not lobby.is_inside_tree()` after the settle, plus a state-arrival counter.
- FW22 | `test_the_host_board_redraws_when_a_player_comes_back`, `test_the_host_is_told_a_player_rejoined`, `test_the_rejoin_message_names_the_player` | Q2 | medium
  Evidence: all three call `_harness.host.player_joined.emit(&"p1")` by hand (l.680, 703, 717). D120's fault was that the reclaim path did not notify the host. The fix is `player_joined.emit(returning)` in `_on_introduced` (host_session.gd:1102), and no test asserts it fires on a real reclaim. The reclaim tests in test_networked_session check only `is_away` and `has_joined`.
  Recommendation: fix. Add one reclaim test (reuse `_come_back`) with `watch_signals(host)` and `assert_signal_emitted(host, "player_joined")`.
- FW23 | `test_a_client_can_ready_up_from_the_board`, `test_a_clients_board_opens_for_trading_in_year_one` | Q2 | low
  Evidence: leftover debugging `gut.p(...)` prints (l.213, 235-236, 242).
  Recommendation: fix. Remove them.

### test_chat_rooms_wire.gd  (19 tests)
Target: chat rooms over ENet with three players (D279, D280). Covers member-only delivery, raw-RPC refusals, the overlong-id guard, kick/invite/hand-over events, the change limit, a rejoin restoring rooms, and the migration restore.
Verdict: has findings
Findings:
- FW24 | `test_a_room_sent_back_twice_is_kept_once` | Q2 | medium
  Evidence: the only assert is `_third.messages().room_ids() == ["#r2"]` (l.407). `MessageBook._rooms` is a `Dictionary[StringName, Room]` (message_book.gd:62, `room_ids` l.208-211) and `ChatRooms.restore` writes `_rooms[room_id]` (chat_rooms.gd:250), so a duplicate restore can never show up as a second id. The test cannot fail on the property it names. What a second restore could actually double is the room events or pushes, and nothing checks those.
  Recommendation: fix. Assert the host's room event count, or that the second restore was refused, after `send_rooms_for_restoring`.
- FW25 | `test_rooms_wait_for_the_match_to_start` | Q2 | low
  Evidence: `_harness.start(...)` return value is ignored (l.134).
  Recommendation: fix. Wrap it in `assert_eq(..., "")`.

### test_messages_wire.gd  (19 tests)
Target: private and ALL PLAYERS messages over ENet (D192, D193, D195, D260). Covers relay-only, sender taken from the peer, cleaning, the relay limit, notes staying local, and blocking.
Verdict: has findings
Findings:
- FW32 | file | Q4 | low
  Evidence: the docs/testing.md:189 table says 18 tests. There are 19 (`grep -c '^func test_'`). testing.md:479 says 19.
  Recommendation: fix. Correct the table.
(The test logic is sound. Hostile cases go straight through `_rpc_send_message.rpc_id`. The relay limit window is `WINDOW_MSEC = 10000` (message_rules.gd:46), far above the settle time.)

### test_music_wire.gd  (16 tests)
Target: the shared music player over ENet (D290). Covers controls both ways, refusals of unknown, nonsense and overlong values, move and snap-back, arrival and rejoin handover, the host-only track end, solo play, and take-over.
Verdict: has findings
Findings:
- FW26 | `test_two_players_moving_at_once_both_land` | Q2 | low
  Evidence: `assert_eq(host_order.slice(0, 2).size(), 2)` (l.210) holds for any order of five tracks.
  Recommendation: fix. Delete the line, since the next assert carries the meaning.
- FW27 | `test_the_client_is_told_the_hosts_position` | Q2 | low
  Evidence: `assert_lt(on_client, held + 2000)` (l.143) depends on wall time passing during `settle`. It only matters on a badly stalled machine.
  Recommendation: keep. Note it as a real-time bound.

### Fixtures
#### net_harness.gd
- FW28 | `start` / `_take_port` | Q2 | medium
  Evidence:
  1. **The retry cannot keep a test green.** GUT fails a test on any unexpected engine error (`addons/gut/error_tracker.gd:35`, `treat_engine_errors_as = FAILURE`), and a failed ENet bind logs "Couldn't create an ENet host" (testing.md, 2026-11-16 note). Attempt 2 may bind, but the test is already red. The "safety net" comment (l.88-90) is wrong, and it is also stale: "Ports are picked at random", whereas `_take_port` walks sequentially.
  2. `PORT_FLOOR..PORT_CEILING` is 42400-42999, which **contains the game's default port 42420** (dev_overlay.gd:42). TestPorts was written to avoid exactly that port ("a developer may well have a copy of the game sitting on" it). With about 180 harness starts per run, the walk (including wrap-around) crosses 42420 whenever the random base is ≥ ~42840 or ≤ 42420, roughly 30% of runs. In those runs a developer hosting on the default port gets a red networked test.
  Recommendation: fix. Move the range clear of 42420. Either remove the retry or make it expect the engine error.
#### test_ports.gd
- FW29 | `TestPorts.next` | Q2 | medium
  Evidence: the bases are fixed constants (43100/43600/44800) and the counter starts at 0 in each process. Two suite processes running at the same time (one per git worktree, which this repo's workflow uses; several Godot test processes were running on this machine during the audit) take identical ports in identical order. The second one's bind fails and the test goes red. The docstring's claim that the earlier run's ports were released "when it exited" assumes runs never overlap.
  Recommendation: fix. Add a per-process random offset within each band, as NetHarness does.
#### stub_transport_source.gd
- FW30 | `host_in` / `client_to` | Q2 | low
  Evidence: `lobby_id` and `owner_steam_id` are discarded, and `built` records only `&"host"`/`&"client"` (l.12-20). The real `SteamTransportSource` passes both to `SteamTransport.new` (steam_transport_source.gd:21-27). So nothing in the suite can assert *which* owner `Main.join_steam_match` dials (main.gd:598) or which lobby a migrated host re-hosts in (main.gd:831, 850), and D107 ("a new host nobody could connect to") was a fault of that kind.
  Recommendation: fix. Record `[kind, lobby_id, owner_steam_id]`.
#### stub_transport.gd, stub_steam_service.gd, wire_match.gd
No findings. Notes:
- `StubTransport` hands back a real `OfflineMultiplayerPeer`. It is faithful for construction and the take-over (test_wire `_take_over`) but carries no traffic, and no test pretends it does.
- `StubSteamService` records calls and answers synchronously, which its docstring says on purpose.
- `WireMatch.start` changes `loans_enabled`/`margin_enabled` *after* `build_authority` has already run `apply_mode_rules` (wire_match.gd:47-53). It does this deliberately (D274) to keep the pinned matches.

---

### Coverage gaps (area)
1. **G1, high: client→host economy RPCs are never sent raw, and the unseated-peer path is untested.**
   - Where: `_rpc_buy`, `_rpc_buy_on_margin`, `_rpc_sell`, `_rpc_take_loan`, `_rpc_pay_loan`, `_rpc_margin_borrow`, `_rpc_margin_repay`, `_rpc_set_ready`, `_rpc_ask_yeehaw`, `_rpc_give_yeehaw`, `_rpc_ask_for_rematch` and `_rpc_want_rematch` (networked_session.gd:56-133). No test calls any of them through `.rpc_id`; every test goes through `ClientSession.request_*`, which `_may_act` filters first. `HostSession._require_player` returning `&""` for a peer with no seat (host_session.gd:1347-1348, used by every `_on_*_requested` at l.574-631) is not exercised by any test.
   - Contrast: chat, messages and music do have raw-RPC tests.
   - Unlike those RPCs, the economy RPCs have no `multiplayer.is_server()` check, and they rely on ClientSession's handlers being no-ops (networked_session.gd:349-390). That reliance is untested too.
   - Why high: CLAUDE.md requires "Authority checks go at the top of every `any_peer` RPC", and docs/testing.md:161 reports "a client unable to act as another player" as wire coverage.
2. **G2, low (lead-corrected from high; see "Lead corrections"): a hostile margin borrow of zero or a negative amount.** `MarginRules.validate_borrow` refuses `amount <= 0` (margin_rules.gd:254). A raw `_rpc_margin_borrow(-N)` would otherwise make `margin_owed` negative and add cash. The zero case is asserted at test_margin_rules.gd:100 and a negative amount takes the same branch; only the raw-RPC route is untested (G1). The sim-side check belongs to that area, but over the wire this is a direct exploit.
3. **G3, medium: a second `_rpc_introduce` cannot rename.** The early return at host_session.gd:1068-1072 ("would let a client rewrite the rankings") has no test.
4. **G4, medium: a full lobby is turned away.** `_seat_new_player` returning empty leads to `_turn_away(peer, "That game is full.")` (host_session.gd:513-514 and the lobby path). `MAX_CLIENTS = 9` (networked_session.gd:28) is never driven.
5. **G5, medium: `--ready` and `--autostart`.** These are parsed at launch_args.gd:109-113, and `--autostart` also forces HOST mode. No test parses them or drives Main with them. docs/testing.md:181 claims "every flag and its default".
6. **G6, medium: one snapshot to all peers.** `_broadcast_state` and `_advance` send the same dictionary to each peer (host_session.gd:997-1002, 1040-1044), which is the D105 property. It is covered only by the tautological FW2.
7. **G7, low: Main's Steam owner and lobby arguments** (main.gd:598, 831, 850) cannot be asserted through StubTransportSource (FW30).
8. **G8, low: `NetworkedSession.close()` with no peer, called twice** (networked_session.gd:529-537). It is exercised only incidentally, with no direct test of the "safe to call twice" contract.

## Area: migration-audio
Files: 14   Tests: 297   Findings: 14 (high 2 / medium 4 / low 8)

Evidence notes:
- A probe script, kept outside the repo and run with `--script` against the worktree, confirmed FM1 and FM4 (output quoted below).
- The real `%APPDATA%/Godot/app_userdata/Stalks Stalks Stalks/last_match.cfg` held `lobby_id=4242` and `game_name="Friday night"` at 13:07, the time of the lead's suite run. Those values are this area's test constants (FM2).
- An attempt to run test_main_migration.gd alone was killed by the timeout, and its output showed other files' tests too. Other auditors were also running Godot at the same time, so that run proves nothing on its own. FM2 rests on the code path, quoted below.

### test_lobby_migration.gd  (9 tests)
Target: the pure `LobbyMigration.next_step` decision: wait, take over as host, join the new host, or give up after 20 s (D104, D68).
Verdict: clean
All 9 tests answer all four questions; no findings.

### test_host_migration.gd  (26 tests)
Target: `HostSession.take_over` from a client's copy of the match: the state carries over, everyone else is marked away, the RNG stream continues, a returning player reclaims their seat by Steam id, the refusal sentences, the host marker, and messages and chat rooms carry over (D105, D110, D111, D122, D197, D280).
Verdict: has findings
Findings:
- FM11 | `test_the_year_does_not_wait_for_players_who_have_not_reconnected` | Q4 | low
  Evidence: it asserts `state().all_players_ready()` with one present player ready. test_away_players.gd:39 asserts the same `GameState` rule. The part that belongs to take_over (others marked away) is already checked by `test_everybody_else_starts_away`.
  Recommendation: keep — cheap, and it documents the D47 deadlock at the migration seam. Optionally merge.
- FM14 | `test_the_new_host_plays_their_own_slot` | Q2 | low
  Evidence: `assert_eq(session.roster()[1].id, &"p1")` only echoes the fixture's order (`roster()` returns `state.players` unchanged, host_session.gd:387). The `is_away(&"p1")` assertion carries the test.
  Recommendation: fix — drop the roster assert, or assert `_host_player_id == &"p1"` after `attach_peer`.

### test_main_migration.gd  (29 tests)
Target: how `Main` orchestrates a host leaving: noticing it, polling, standing down and then hosting (two separate frames), retrying, giving up after 20 s, re-advertising or hiding or marking the lobby finished, and a handover during the results (D106, D107, D108, D115, D122, D124).
Verdict: has findings
Findings:
- FM2 | file-wide (concretely `test_taking_over_a_match_hides_it_from_the_browser_instead`) | Q2 shared state | high
  Evidence: `before_each` never sets `_main._last_match_path`, so it stays at `LastMatch.PATH` = `user://last_match.cfg` (main.gd:1200).
  The path that writes it:
  1. That test sets `_migrating_in_match = true` and ticks twice.
  2. `_start_hosting_the_moved_lobby` sets `_is_online_match = true` (main.gd:825).
  3. `_show_the_screen_for(state, true)` calls `_show_gameplay`, which calls `_remember_this_match()` (main.gd:1495).
  4. The stub's `is_running()` returns true and `lobby = LOBBY (4242)`, so `LastMatch.remember(4242, "Friday night", _last_match_path)` writes the real file.

  `after_each` calls `_discard_session(true)`, which with keep_lobby never forgets it. The owner's real file held exactly `lobby_id=4242 / game_name="Friday night"` after the lead's run.
  This breaks docs/testing.md:1065: "A test that drives `Main` must set `_last_match_path`." It overwrites a match the owner meant to rejoin, and any later suite that reads the default path sees an invented record (order dependence).
  test_main_rejoin.gd does this correctly (`_main._last_match_path = RECORD`). Outside this area, test_game_mode, test_screens, test_lobby_screen and others instantiate main.tscn without the override as well.
  Recommendation: fix — set `_main._last_match_path = "user://test_main_migration.cfg"` in `before_each`, and `LastMatch.forget` it in `after_each`. Consider making test_conventions check every main.tscn instantiation for this.
- FM15 (gap, listed below) | the JOIN_NEW_HOST success path is never reached | Q2 partial coverage | medium
  Evidence: every attempt fails at the stub transport. `_settle_in_behind_the_new_host` (main.gd:924) is not called by any test (grep: zero hits).
  Recommendation: fix — add a test that fakes `client._has_joined = true` after `_try_the_new_host`, ticks once, and asserts that the migration ended, the messages were adopted and the screen is right.

### test_main_rejoin.gd  (38 tests)
Target: REJOIN GAME: remembering the lobby on the way to the board, offering it, asking Steam whether it still exists or is over, re-checking on a timer, joining as a client while staying in the lobby, failing with a sentence, and marking the lobby finished (D111, D112, D115, D116).
Verdict: has findings
Findings:
- FM10 | `test_the_button_sits_opposite_quit_to_desktop` | Q2 | low
  Evidence: `assert_eq(quit.size, rejoin.size)` runs right after `show_menu()` with no frame awaited, so containers have not sorted yet. main_menu.tscn:258/269 gives both buttons `custom_minimum_size = Vector2(150, 22)`, so the sizes are equal from the .tscn alone, before any layout.
  Recommendation: fix — `await wait_process_frames(2)` before comparing sizes, or assert the shared minimum explicitly.
Note: user:// use is correct here. `RECORD` is forgotten in both before_each and after_each, and every test sets the path override. Clean apart from FM10.

### test_away_players.gd  (20 tests)
Target: D110. An away player is out of the ready gate but stays in the economy: dividends, splits, bankruptcy, net worth, the missed-payment schedule 10% / 15% / seizure, rankings, winning, yeehaws and the wire flag.
Verdict: has findings
Findings:
- FM1 | `test_an_away_player_is_paid_their_dividends` | Q2 passes for the wrong reason | high
  Evidence: the probe ran this exact setup (`make_state(10, 2)`, p1 away holding 10 teamsters, `frozen_resolver().advance_year(state, rng(1))`) and printed `mood=1 BULL=0 per_share=0 delta=0`.
  With seed 1 the year is BEAR, and teamsters' bear dividend is 0 (stalks_fixture.gd:20: `..., 0, 8, false`). So the test asserts `cash == cash + 0` and `dividends[p1] == 0`. A resolver that skipped away players would still pass. This is the headline D110 rule ("dividends paid") and it is unguarded.
  Recommendation: fix — use a stalk that pays in both moods (berry_bonds 3/3, mutuals 2/3), and add `assert_gt(per_share, 0)` as a precondition.
- FM4 | `test_an_away_player_can_be_overtaken_while_they_are_gone` | Q2 | medium
  Evidence: the probe printed the net worth before the year: `p0=10000 p1=500`. p0 holds 100 shares at price 100 and is already far ahead, so ranking p0 first proves nothing about being overtaken during the year away. The test passes even if the year did nothing.
  Recommendation: fix — start p1 ahead (for example p1 cash 10,500 against p0's 100 teamsters at 100) and use a bull year or a price delta that moves p0 past p1.
- FM11 (see test_host_migration) | `test_the_year_does_not_wait_for_a_player_who_is_away` | Q4 | low — keep; this file is the canonical home for the rule.

### test_audio_service.gd  (15 tests)
Target: sound effects: a mood is two layered clips, a bankruptcy is glass plus one scream cycling round-robin, loudness leveled to the preview (D221), volume clamp and silence, the SFX bus, and the volume preview's own voice.
Verdict: has findings
Findings:
- FM5 | `test_volume_survives_being_set_and_read_back`, `test_zero_is_silence_rather_than_quiet`, `test_a_volume_outside_the_range_is_clamped` | Q2 shared state | medium
  Evidence: `Audio.set_volume_percent` does `UserSettings.load_from()` and then `stored.save_to()` (audio_service.gd:248-258). That rewrites the real `user://settings.cfg`, the file the game itself reads (it was modified at 13:09 during the lead's run). The tests restore only by calling `set_volume_percent(before)` inline, and there is no after_each.
  test_music_audio, test_music_equalizer and test_music_lofi also write the real file (via `Audio.set_music_*` and `_saved_user.save_to()`) and restore it in after_each. A crash or abort mid-file leaves the owner's settings changed (for example test_music_audio.gd:63-65 writes `volume_percent=65, crt_effect=true` to the real file).
  Recommendation: fix — give `UserSettings`/`Audio` a settings-path seam the way `Main._last_match_path` works, and point the suite at a scratch file. At minimum, add snapshot-and-restore in after_each here.
- FM12 | `test_previewing_twice_leaves_one_clip_sounding_not_two` | Q2 | low
  Evidence: the preview is one `AudioStreamPlayer` (audio_service.gd:166) with the default `max_polyphony` of 1, so a second `play()` replaces the first whether or not `_preview.stop()` (line 218) exists. The assertions (`stream == BULL[1]`, `_sounding().size() == 0`) restate `test_the_preview_has_a_voice_of_its_own`.
  Recommendation: keep — harmless. Optionally assert `max_polyphony == 1` to make the actual guard explicit.

### test_avatar_cache.gd  (5 tests)
Target: the D277 shared portrait cache: nothing is asked for id 0 or without Steam, each account is asked once, arrivals are stored and announced once.
Verdict: clean
All 5 tests answer all four questions; no findings.

### test_music_audio.gd  (22 tests)
Target: music volume, mute, settings, `follow_music`, the Settings panel row, rebuilding missing buses and per-track gain (D288, D294).
Verdict: has findings
Findings:
- FM5 (see test_audio_service) | file-wide | medium — writes the real `user://settings.cfg` and restores it in after_each.
- FM6 | `test_missing_buses_are_rebuilt_and_the_sliders_work_again` | Q2 order dependence | medium
  Evidence: it removes the Music and SFX buses and calls `Audio._ensure_buses()`, which rebuilds the Music bus's EQ off and flat (`assert_false(Audio.is_music_equalizer_on(), "...back, off")`). It restores only the two volumes (lines 219-220), never `_apply_equalizer(saved.music_eq_on, saved.music_eq_gains)`, and after_each does not either.
  If the saved settings have the EQ on, the process's bus no longer matches the file for every later test. Today's later EQ tests set their own state, so nothing fails yet. Any test that reads `Audio.is_music_equalizer_on()` without setting it first would now depend on file order.
  Recommendation: fix — after `_ensure_buses()`, re-apply the stored EQ (and LO-FI) from `_saved_user`.
- FM9 | `test_mute_is_the_buss_and_is_not_saved` | Q2 weak | low
  Evidence: `assert_false(file.has_section_key(SECTION_AUDIO, "music_muted"))`. Nothing has ever written the key `music_muted`, so this cannot fail unless someone picks that exact name. `file.load(UserSettings.PATH)` reads the real file, and its return value is not checked.
  Recommendation: fix — compare the whole real file before and after `set_music_muted(true)` instead of looking for one guessed key name.

### test_music_deck.gd  (40 tests)
Target: the pure `MusicDeck` rules: play, pause, stop, select, skip with the 3-second back rule, looping, shuffle rounds, move, and mirror/adopt (D289).
Verdict: has findings
Findings:
- FM3 | `test_shuffle_never_touches_any_generator_but_its_own` | Q2 tautology | medium
  Evidence: `match_rng` (line 262) is never passed to anything. The deck gets `seeded(1)`, so `match_rng.state` cannot change whatever the deck does, and the global `randi()` cannot affect it either. The property it claims (shuffle never draws from the match's or the global RNG) is unguarded.
  Recommendation: rewrite — `seed(123)`, record `randi()`, re-`seed(123)`, run the shuffle, and assert the next `randi()` is unchanged (the global stream is untouched). And/or assert the deck's own rng state moved while a second injected rng did not.

### test_music_equalizer.gd  (22 tests)
Target: the D293 equalizer: curve cleaning and presets, the EQ effect sitting before the analyzer on the Music bus, saving, and the widget (drag saves only on release).
Verdict: has findings
Findings:
- FM5 (see test_audio_service) | file-wide | low here — real settings are snapshot in before_each and restored in after_each. The scratch files (`user://test_music_equalizer*.cfg`) are removed inline in the test body, so a failed run that crashes before that line would leave them.
`await wait_process_frames(2)` waits on frames, not real time; acceptable for layout.

### test_music_lofi.gd  (25 tests)
Target: D296/D297 LO-FI: the steps, the crusher math, playing through the generator (including swapping mid-track), the saved setting and the widget.
Verdict: has findings
Findings:
- FM5 (see test_audio_service) | file-wide | low here — snapshot and restore in after_each, scratch files removed inline.
No other findings. The tracks are synthesised in memory, so these tests do not depend on the missing music folder.

### test_music_meter.gd  (18 tests)
Target: D292/D295 meter: band edges, height mapping, rise, fall and peak hold, colors, the analyzer on the bus, and its place in the MUSIC tab.
Verdict: has findings
Findings:
- FM7 | `test_nothing_playing_reads_silence`, `test_the_meter_draws_at_rest_without_error` | Q2 passes for the wrong reason | low
  Evidence: audio_service.gd:388-389 says `music_levels` returns "all zeros without an audio device (the headless test driver)". Headless, the analyzer never reports anything, so these pass whether or not the `heard`/muted/0% guard exists. The guard itself is untestable headless; it is a manual step.
  Recommendation: keep — label it as a headless smoke test in the comment.
- FM8 | `test_the_soundtracks_loudest_moment_reaches_ninety_percent` | Q2 tautology | low
  Evidence: the second assertion, `TOP_DB - FLOOR_DB == RANGE_DB`, is the definition at meter_levels.gd:39 (`FLOOR_DB = TOP_DB - RANGE_DB`). The first is the formula at line 36 restated. Neither checks that `LOUDEST_DB = -27` matches the real soundtrack (`tools/measure_meter_range.gd`).
  Recommendation: keep the first assertion. Drop the second, or replace it with a folder-gated measurement the way test_soundtrack_catalog does.

### test_soundtrack_catalog.gd  (15 tests)
Target: the committed catalog (D287, D294): ids, lengths, loudness and gain, the default order, path_of, format_time, and the catalog matching the folder.
Verdict: has findings
Findings:
- FM13 | `test_the_catalog_matches_the_folder_when_the_folder_is_here` | Q2 pending/skip | low
  Evidence: `pending("No soundtrack folder in this checkout...")` at line 80. This is the skip in this worktree, where `assets/audio/soundtracks/` is gitignored and absent.
  Does the skip hide unique coverage? Only in worktrees and fresh clones. No other test compares the catalog with the files on disk (grep for `FOLDER` and `soundtracks` in tests/ shows only a deliberately missing path in test_music_audio). In the main checkout the folder exists (49 MP3s), so the test runs there. Nothing is permanently hidden; what is lost is a worktree-run signal.
  The comparison covers ids only. Drift in lengths or loudness against the real files is never checked, even when the folder is present.
  Recommendation: keep. Optionally extend it, when the folder is present, to spot-check one track's `get_length()` and loudness against the catalog.

### test_user_settings.gd  (13 tests)
Target: `UserSettings` round trips, defaults, clamping, corrupt files, not resetting other keys (the D71 regression) and the title screen remembering nothing.
Verdict: clean
All 13 tests answer all four questions; no findings. It uses a scratch path and cleans it in after_each with `globalize_path`.

### Coverage gaps (area)
1. **Main's successful reconnect to a new host** — `_settle_in_behind_the_new_host` (main.gd:924-940), including adopting messages only when `client.local_player_id() == my_player_id`. No test reaches it; every migration attempt in tests fails at the transport. Risk: high. This is the client half of the D108 fault class, which the test_main_migration header says is where every migration bug was.
2. **The music deck carried over in a migration** — `session.adopt_music(_migrating_music)` (main.gd:868), captured from `client.music()` at main.gd:731. test_music_wire.gd:312 tests `HostSession.adopt_music` directly, but the Main wiring is untested. Risk: medium. If it were dropped, the music would restart on a handover and nothing would notice.
3. **Messages carried over by Main on take-over** — main.gd:865-866. test_host_migration covers only the `adopt_messages` half. Risk: medium.
4. **The `_give_up_on_migration` sentence** — `test_it_gives_up_after_the_deadline` asserts only `_migration == null`, not that the player lands on the menu with "The host left the game." Risk: low.
5. **`music_levels` guards for muted, paused and 0%** (audio_service.gd:391-396) — untestable headless; manual only. Risk: low.
6. **`stop_volume_preview` clearing the stream** — used incidentally by test_music_audio, with no direct test of the behavior its docstring says tests depend on. Risk: low.
7. **Catalog lengths and loudness against the real files** — never verified (see FM13). Risk: low.
8. **A suite-wide seam for `user://settings.cfg`** — four files in this area write the player's real settings file (FM5). It is not a behavior gap but a shared-state hazard. Risk: medium.

## Area: ui-core
Files: 16   Tests: 384   Findings: 27 (high 1 / medium 7 / low 19)

Evidence run: `-gtest=test_gameplay_screen.gd -gunit_test_name=test_a_bankrupt_stalk_is_marked -glog=3` (passed; seed 20261114 bankrupts stryker and teamsters, so the bankrupt branch is really exercised today).
Root viewport in tests is 1280x720 (`project.godot:38-39`); the game lays out at 640x360 (D96, D126).

### test_gameplay_screen.gd  (66 tests)
Target: the real gameplay screen driven through its controls: buy/sell, live validation, ready graying (D97), news panel (D101, D183), event strip and marker (D100, D107a, D175), investors (D103), bar heights (D63, D175), scroll bars (D173, D174), UI-equals-headless seed check.
Verdict: has findings
Findings:
- FU1 | `test_clicking_a_row_asks_for_its_details` | Q2 | high
  Evidence: line 583 `row.info_requested.emit(stalk.id)` then line 585 `assert_signal_emitted_with_parameters(row, "info_requested", [stalk.id])`. The test emits the signal it then asserts was emitted. Neither the click path (`stalk_row.gd:137-144` `_gui_input` -> `info_requested.emit`) nor the screen wiring (`gameplay_screen.gd:419` `row.info_requested.connect(show_stalk_details)`) is exercised. `info_requested` appears in no other test file.
  Recommendation: rewrite — push a left-click `InputEventMouseButton` to `row._gui_input` (or `gui_input`) and assert `_screen.stalk_panel().is_open()` for that stalk; add a header-row case (`_is_header` returns early).
- FU4 | `test_every_list_reserves_its_scroll_bar_width` | Q2 | medium
  Evidence: lines 1128-1134 scan `.tscn` text for `vertical_scroll_mode = ` lines only. The default (AUTO, the mode D174 rules out) is never serialized, so a ScrollContainer left at default is skipped. Four are: `game_over_screen.tscn` RankingScroll, `stalkleheads/company_picker.tscn` CompanyPicker, `company_tab.tscn` Scroll, `music_tab.tscn` ListColumn/Scroll. None sets the mode in code (`grep SCROLL_MODE src/**/*.gd` finds only a comment). Scene-file text, not the instanced scene.
  Recommendation: rewrite — instance each scene and check every `ScrollContainer` found, or fail on a ScrollContainer node block with no mode line; decide per container whether D174 applies.
- FU8 | `test_the_board_header_columns_line_up_with_the_rows`, `test_a_scroll_bar_shows_only_when_its_list_overflows` | Q3 | medium
  Evidence: line 897 `_screen.size = Vector2(1280, 720)`; line 1111 same, asserting "the base board fits: no bar". D126 says a screen is 640x360 however big the window is; this file's own `test_every_row_has_identical_column_geometry` (line 971) uses 640x360. Alignment and "fits" are proven at twice the real room.
  Recommendation: fix — lay out at 640x360 (and a smaller squashed size for the overflow half).
- FU10 | `test_a_bankrupt_stalk_is_marked_and_cannot_be_bought` | Q2 | low
  Evidence: lines 948-949 `if not found_bankrupt: pass_test(...)`. Verified real today (two bankruptcies), but a content or seed change makes it vacuous with no signal.
  Recommendation: fix — `assert_true(found_bankrupt, ...)` so a vacuous run fails.
- FU11 | `test_the_event_panel_always_holds_its_space` | Q2 | low
  Evidence: asserts `panel.visible` (831, 837); `_event_panel.visible` is never written anywhere in `gameplay_screen.gd` (only lines 54, 273, 527-530, 1596). The visibility half cannot fail; the "says something" half is real. Bar height is guarded properly by `test_the_top_bar_holds_one_height_for_every_event`.
  Recommendation: fix — drop the visibility asserts or replace with a height check.
- FU12 | `_two_player_screen` helper / `test_the_message_and_both_buttons_share_the_bar_middle` | Q2 | low
  Evidence: helper is a one-player `LocalSession` (its own comment at 124-128 says so); line 163 `session.set_ready(&"p1", true)` targets a player that does not exist.
  Recommendation: fix — rename helper (e.g. `_board_at_design_size`) and drop the `p1` call.
- FU13 | `test_ticking_dont_show_again_is_remembered` / `test_it_is_saved_without_waiting_for_the_panel_to_close` | Q4 | low
  Evidence: both tick the box and assert `UserSettings.load_from().show_news` is false (316, 333); the second only adds `is_open()`.
  Recommendation: merge.

### test_screens.gd  (72 tests)
Target: Main root anchors, title-screen settings, screen host swaps, result screen and year-by-year (D73), loan panel and unpaid-loan prompt (D53), bottom bar height (D63), Escape, host marker, board audio.
Verdict: has findings
Findings:
- FU5 | `test_the_panel_warns_about_the_consequence_of_missing_a_payment`, `test_the_prompt_names_what_it_will_cost`, `test_the_prompt_counts_the_misses_already_on_record`, `test_the_prompt_warns_when_the_next_miss_ends_the_game` | Q2 (blesses a UI-computed rule) | medium
  Evidence: `loan_panel.gd:258-262` hardcodes "A second adds 15%", "A third seizes", "adds 10%", and `:208` "up to 25%%" — literals, not from `LoanRules.FIRST_MISS_MULTIPLIER`/`SECOND_MISS_MULTIPLIER`/`MAX_NET_WORTH_FRACTION`. The test asserts the literal "10%" (482), so a rule change leaves UI and test both green and wrong. Separately `gameplay_screen.gd:1305 _penalty_percent_for` and `:1282 missed_so_far >= MISSES_BEFORE_DEFAULT - 1` re-derive in a node which miss gets which multiplier, duplicating `LoanRules` assess (`loan_rules.gd:188-194`); CLAUDE.md: "A node must never compute a game rule inline."
  Recommendation: fix — add a `LoanRules` function for "penalty percent for the next miss" and use it in both widgets; tests assert against that function rather than literals.
- FU6 | `test_the_loan_button_invites_borrowing_before_any_loan` | Q2 | medium
  Evidence: line 314 `assert_true(button.visible)`. Only `_loan_box.visible` is ever set (`gameplay_screen.gd:952, 1000`); the button's own flag is always true. The sibling test at 307 explains exactly this and uses `is_visible_in_tree()`.
  Recommendation: fix — `is_visible_in_tree()`.
- FU7 | `test_the_playing_screen_fills_the_window_through_the_host` | Q3 | medium
  Evidence: viewport 1280x720 (line 70), then `assert_gt(scroll.size.y, 300.0, "the market board should get real height")`. Under D96/D126 the screen is always 640x360, where 300px is impossible; the "board has room" claim is tested only in space that does not exist. The anchor half (root fills its viewport) is valid at any size.
  Recommendation: fix — keep the fill assertion; re-measure board height at 640x360 with a threshold derived from ten rows.
- FU9 | `test_the_tooltip_says_everything_the_row_says`, `test_a_player_called_you_is_not_labelled_you_twice`, `test_each_row_names_its_year_and_what_you_were_worth`, `test_the_summary_is_repeated_on_hover_because_the_column_is_narrow`, `test_a_year_always_says_something_happened` | Q2 | low
  Evidence: `if rows.is_empty(): return` before any assert (985, 1009, 1111, 1130), and an assert-only-inside-loop (1123). Empty list -> zero asserts -> risky pass. Mitigated: `test_the_host_is_marked_in_the_rankings` and `test_there_is_a_row_for_every_year_played` assert the counts.
  Recommendation: fix — `assert_false(rows.is_empty())` first.
- FU15 | `test_paying_early_is_still_allowed_on_a_fresh_loan`, `test_a_payment_below_the_minimum_is_refused_with_a_reason`, `test_the_first_player_is_the_host`, `test_an_empty_match_has_no_host_rather_than_crashing` | Q4 | low
  Evidence: no screen involved (session/GameState only). Below-minimum duplicates `test_local_session.gd:292 test_paying_a_loan_is_validated`. `host_player_id` is also covered in `test_host_migration.gd`.
  Recommendation: move the host-id pair to a sim test file; delete or merge the below-minimum one into test_local_session.
- FU16 | `test_the_online_list_does_not_offer_to_create_a_game` | Q4 | low
  Evidence: asserts `%HostButton` and `%HostingSummary` absent (950-951) — nodes of a removed design; `grep` finds neither name anywhere in `src/`.
  Recommendation: delete, or keep as a cheap regression guard (owner's call is not needed; either is harmless).
- FU17 | `test_a_solo_winner_is_told_they_win_not_that_they_wins` | Q4 | low
  Evidence: `assert_eq(over.verdict_text(), "You win")` (1141) is already asserted at 257 in `test_the_result_screen_names_the_winner_and_the_outcome`.
  Recommendation: merge.
- FU14 | `test_hosting_online_carries_the_settings_straight_from_the_menu`, `test_pressing_single_player_emits_the_chosen_settings` | Q4 | low
  Evidence: same setup and assertions as `test_lobby_screen.gd:103 test_hosting_online_carries_the_same_settings` (HOST, loans ticked, years 25) and `test_lobby_screen.gd:88 test_a_single_player_game_carries_the_settings`.
  Recommendation: merge — keep one copy of each (menu tests are split across test_screens, test_lobby_screen and test_title_screen_shape).

### test_lobby_screen.gd  (77 tests)
Target: title-screen modes and settings carry (D65, D66), lobby over a live ENet HostSession (list, tags, ready, start gate D49, kick), Main hosting/port errors, join timeout (D67), invites, settings tab, volume slider preview, starting-cash bounds.
Verdict: has findings
Findings:
- FU21 | `test_hosting_online_sends_no_player_name_at_all` | Q2 | low
  Evidence: lines 171-177 assert only inside the branch where a signal named `host_online_requested` is found; rename the signal and the test runs zero asserts.
  Recommendation: fix — assert the signal was found (`menu.has_signal(...)`) before inspecting args.
- FU22 | `test_leave_is_offered_on_both_sides` | Q2 | low
  Evidence: only the host lobby's LeaveButton is pressed (507-516); no guest lobby is built.
  Recommendation: fix — add the `_guest_lobby()` half, or rename.
- FU23 | `test_a_host_alone_can_start`, `test_the_host_cannot_kick_themselves`, `test_kicking_is_refused_once_the_match_has_started`, `test_a_join_that_never_completes_gives_up`, `test_the_clock_stops_once_the_host_answers`, `test_several_waiting_players_are_listed_readably`, `test_the_host_does_not_have_to_ready_themselves` | Q4 | low
  Evidence: none touches a screen (HostSession/ClientSession/Palette only). They are the sole coverage of kick refusal (only test_client_board also calls `kick_player`), so keep them, but they are misfiled.
  Recommendation: move to the session/net test files.
- Note (not counted): every lobby test waits a fixed `settle()` of 6 or 30 process frames over real ENet loopback (`net_harness.gd:139`). Reliable in current runs; owned by the net area's harness.

### test_pause_menu.gd  (16 tests)
Target: pause overlay open/close, resume/leave/quit signals, quit asks first mid-match (D117), title screen quit does not ask (D71).
Verdict: has findings
Findings:
- FU2 | `test_the_title_screens_quit_button_still_asks_nothing` | Q2 | medium
  Evidence: lines 413-421 build Main, call `show_menu()`, and assert `quit_prompt()` is null without pressing anything. `_quit_prompt` is created lazily only in `_ask_about_quitting` (`main.gd:356-359`), so it is null whatever the title screen's button does. The real wiring is `main.gd:410 menu.quit_requested.connect(quit_to_desktop)`; reconnect it to `_ask_about_quitting` and this test stays green.
  Recommendation: rewrite — assert `menu.quit_requested.is_connected(host.quit_to_desktop)` (same technique as `test_the_yes_on_that_question_closes_the_game`).
- FU3 | `test_the_volume_slider_applies_without_a_preview_clip` | Q2 (shared state) | medium
  Evidence: `slider.value = 35` then `Audio.set_volume_percent(100)` (255-259). `set_volume_percent` saves to the real settings file (`audio_service.gd:248-257`), so every run leaves the developer's game at 100% volume rather than restoring the prior value (the lobby tests save `before`). It also asserts `preview_voice().stream` is null without clearing it first; it passes only because the last preview test before it alphabetically (`test_lobby_screen.gd:1120`) happens to leave it null.
  Recommendation: fix — save and restore `Audio.volume_percent()`, and null `preview_voice().stream` before acting.

### test_title_screen_shape.gd  (25 tests)
Target: one card size across tabs, title/quit fixed, start/quit placement, themed confirm, dev overlay (canvas layer, title-only, F1, host/join, game choice D194), lobby browser search, pause settings page, resolution grayed in fullscreen (D85), settings column (D173).
Verdict: has findings
Findings:
- FU18 | `test_the_panel_is_the_same_size_on_every_tab`, `test_the_title_and_the_quit_button_do_not_move`, `test_the_start_button_is_not_as_wide_as_the_panel`, `test_the_quit_button_is_clear_of_the_panel`, `test_the_settings_start_*` | Q3 | low
  Evidence: `_menu()` never sizes the screen, so it lays out at the 1280x720 root, not 640x360 (D126); test_panel_sizes.gd sizes to 640x360 explicitly. `test_the_title_and_the_quit_button_do_not_move` duplicates `test_panel_sizes.gd test_switching_tabs_does_not_move_the_title_screen` (which is at 640x360 and covers more tabs).
  Recommendation: fix — size to 640x360; delete the duplicate.
- FU19 | lobby-browser search tests (4) and dev-overlay `pass_test("release build...")` branches | Q4 | low
  Evidence: `test_the_list_can_be_searched_by_name` etc. test `LobbyBrowser` and call private `_on_lobby_list`/`_on_search_changed`; nothing to do with title-screen shape. The release-build branches (125-127, 141-143) are dead in a debug test run (`main.gd:211 if not OS.is_debug_build()`), and `test_a_failed_host_leaves...` in test_lobby_screen asserts the overlay non-null anyway.
  Recommendation: move the search tests beside `test_lobby_row.gd`; replace dead branches with `assert_not_null`.

### test_splash_screen.gd  (10 tests)
Target: splash ends once, any key/click skips it, release does not, timeout, headless never shows it, hands to menu, fade uses its constants.
Verdict: has findings
Findings:
- FU24 | `test_it_is_still_on_screen_well_past_the_old_running_time`, `test_it_ends_on_its_own_if_nobody_touches_it`, `test_the_fade_in_takes_the_time_it_says` | Q2/Q3 | low
  Evidence: real-time waits of 2.6s, 4.9s (1.4+2.0+1.1+0.4) and 1.54s — about 9s of suite time. The 2.6s one pins a superseded duration ("used to be over in 2.5 seconds"). Same clock as the tween, so not flaky.
  Recommendation: keep the timeout and fade tests; delete the 2.6s one (fade test already proves the constants reach the tween).

### test_holding_hover.gd  (7 tests)
Target: holding hover shows full name and year move (D310), colored by sign (D314), split-year handling.
Verdict: has findings
Findings:
- FU25 | `test_the_move_is_the_last_years_price_before_and_after` | Q2 | low
  Evidence: lines 240-242 rebuild `expected` with the implementation's own formula including the `did_split` doubling — a mirror. The hand-computed `test_a_split_year_compares_the_holding_not_the_halved_price` (13.333) is the real guard.
  Recommendation: keep but assert a hand-computed value for the seeded year.

### test_marquee_label.gd  (14 tests)
Target: stalk-name marquee: overflow, hover scroll, stepping, end hold (D175), click passes through (D103).
Verdict: has findings
Findings:
- FU20 | `test_a_name_stops_scrolling_the_moment_the_mouse_leaves`, `test_scrolling_returns_to_the_start_after_reaching_the_end` | Q2/Q4 | low
  Evidence: the first calls `stop_scrolling()` directly (126), not the mouse exit, duplicating `test_stopping_restores_the_start_of_the_name` and `test_hovering_scrolls_and_leaving_stops`. The second accepts any tail of the name after 200 steps (81) and is superseded by `test_the_end_of_the_name_holds_before_going_back_to_the_start`. `_click()` helper (142) is unused.
  Recommendation: delete both and the helper.

### test_drawn_chart.gd  (13 tests)
Target: `ChartGeometry` placement and `DrawnChart` tooltip/message (D188).
Verdict: has findings
Findings:
- FU26 | `test_a_split_is_restated_on_todays_shares` | Q4 | low
  Evidence: tests `MarketReadouts.per_share_adjusted` (`src/sim/market_readouts.gd`), a sim function, in a UI file; it is the only test referencing it.
  Recommendation: move to `test_market_readouts.gd`.

### test_crt_overlay.gd  (15 tests)
Target: CRT material on/off, linear sampling, group apply, saved state, settings tick box, survives screen change (D96).
Verdict: has findings
Findings:
- FU27 | `test_the_game_builds_one`, `test_applying_with_no_overlay_in_the_tree_is_harmless` | Q4 | low
  Evidence: the first is existence-only and subsumed by `test_it_hangs_from_the_control_that_shows_the_picture` (which dereferences it); the second is `pass_test` only (no-crash smoke).
  Recommendation: delete the first; keep the second.

### test_confirm_panel.gd  (6 tests)
Target: yes/no overlay and its revert countdown; silence counts as no.
Verdict: clean
All 6 tests answer all four questions; no findings. (`wait_seconds(1.5)` on a 1s countdown shares the process clock with the Timer; adequate margin.)

### test_lobby_row.gd  (8 tests)
Target: Steam browser row shows years, cash, loans, omits unpublished fields, full game not joinable (audit 17.5).
Verdict: clean
All 8 tests answer all four questions; no findings.

### test_panel_sizes.gd  (16 tests)
Target: result and lobby cards fixed size (D125), title screen does not move for messages/tabs, message clear of column (D126), all at 640x360.
Verdict: clean
All 16 tests answer all four questions; no findings.

### test_display_settings.gd  (17 tests)
Target: resolution ladder arithmetic, 16:9 exactness, monitor fitting, integer scale (D96).
Verdict: clean
All 17 tests answer all four questions; no findings. (`test_every_rung_of_the_ladder_is_a_whole_multiple` and test_stage's ladder test check different layers: arithmetic vs. Stage layout.)

### test_stage.gd  (12 tests)
Target: 640x360 SubViewport, whole-number enlargement, letterbox, whole-pixel offset, embed subwindows, stretch (D96).
Verdict: clean
All 12 tests answer all four questions; no findings.

### test_company_chart_width.gd  (10 tests)
Target: Company tab year width (D264), plot bottom, ledger alignment at 640x360.
Verdict: clean
All 10 tests answer all four questions; no findings.

### Coverage gaps (area)
1. Stalk row click opens company details — `stalk_row.gd:137-144` (`_gui_input` -> `info_requested`) and `gameplay_screen.gd:419` (`connect(show_stalk_details)`). Risk high: the only test is the tautology FU1, and docs (D103) present this as tested. (Also the src comment at `stalk_row.gd:136` "The name label keeps its own click, which pins its scrolling" is stale against D103.)
2. Title-screen QUIT TO DESKTOP goes straight to `quit_to_desktop` (`main.gd:410`, D71). Risk med: FU2's test cannot fail.
3. ScrollContainers left at default AUTO in 4 scenes (see FU4). Risk med: D174 says headers are inset by the reserved bar width; any of these that has a header would misalign when its bar hides, and the test that claims "every list" cannot see them.
4. Board layout at the real 640x360 — ten-row board height and header/row column alignment (FU7, FU8). Risk med.
5. Loan penalty wording not derived from `LoanRules` in `loan_panel.gd:208, 258-262` (FU5). Risk med: a rule change would leave the player shown the old numbers with a green suite.
6. docs/testing.md claims in this area no test backs (stale doc text, low):
   - line 154: test_gameplay_screen.gd "65" (actual 66) and "... MORE button ... in its bottom right corner and landing between characters" — the button is gone; the test asserts no `%MoreButton` (452).
   - line 151: test_marquee_label.gd "hover and click-to-pin" — click-to-pin removed by D103; the test asserts the opposite.
   - line 164: test_display_settings.gd "the layout scale including the 1.5x half-step" — no such test, and `DisplaySettings` has only `integer_scale_for`.
   - line 170: test_panel_sizes.gd "both still fitting a 720-tall window" — tests use 360.
   - line 182: test_screens.gd "hosting locally ... offered the same settings" — no local-host tab exists (`MainMenu.Mode` is SINGLE/HOST/JOIN/SETTINGS).

## Area: ui-stalkleheads
Files: 6   Tests: 318   Findings: 19 (high 0 / medium 3 / low 16)

Counts: test_stalkleheads_screen 91, test_margin_screen 50, test_news_flow_chart 43, test_news_flow_chart_ui 90, test_stalkleheads_dividers 10, test_music_tab 34.

Cross-file notes (no separate finding):
- No unseeded randomness: every match is `rng_seed`-ed (SEED / 99 / 5 / WireMatch seeds).
- No asserts on scene-file text; all drive instanced scenes (`gameplay_screen.tscn`, `news_chart.tscn`, `market_tabs.tscn`).
- No UI-computed game rule blessed: margin colors/bands in `loan_panel.gd:368-404` are presentation; every figure goes through `MarginRules`/`TradeRules`/`MarketReadouts` (`trade_context.gd:50-73`).
- user:// scratch dirs cleaned in `after_each` (flow chart files).

### test_stalkleheads_dividers.gd  (10 tests)
Target: D254 divider placement on every StalkleHeads tab and the Industries-only scroll (D174 RESERVE mode).
Verdict: has findings
Findings:
- FH1 | `test_short_industries_news_shows_no_scroll_bar` | Q2 | low
  Evidence: lines 198-199 hide all six news nodes by hand (`visible = false`) before asserting no bar. "News that fits" is fabricated, so the test checks Godot's `SCROLL_MODE_RESERVE`, not that the tab's real short news fits. The mode itself is already asserted in `test_only_the_industries_news_scrolls` (line 167).
  Recommendation: fix - set `%Report` to one short line (as the overflow test sets a long one) instead of hiding nodes.
- FH2 | file-wide `before_each`/`after_each` (also test_stalkleheads_screen, test_margin_screen, test_music_tab) | Q2 | low
  Evidence: `UserSettings.load_from()` / `save_to()` with default `PATH = "user://settings.cfg"` (`src/data/user_settings.gd:25`) - the game's real settings file is rewritten each test and restored in `after_each`. A crash/abort mid-test leaves the real file modified; a first-ever run creates it. Suite-wide pattern, not specific to this area.
  Recommendation: keep for now; suite-level fix is a test path override for UserSettings.

### test_music_tab.gd  (34 tests)
Target: MUSIC tab (D291, D295, D294): icons, button/mute, list order, drag/drop, transport, volume, Main muting.
Verdict: has findings
Findings:
- FH3 | `test_every_match_is_shown_muted_and_the_menu_is_silent` | Q2 | low
  Evidence: lines 360, 369, 376 call private `main._mount_session`, `main._show_gameplay`, `main._discard_session`. Couples to Main's internals; a rename breaks the test without a behavior change.
  Recommendation: keep - acceptable; prefer a public seam if Main grows one.
- FH4 | `test_the_icon_in_each_state` / `test_the_button_shows_what_the_music_is_doing`; `test_the_transport_buttons` / `test_the_lit_button_is_the_decks_state` | Q4 | low
  Evidence: second of each pair re-asserts the first's states (PLAY/PAUSE lit at 283/290 vs 401/404). Harmless overlap; each also covers something the other does not.
  Recommendation: keep.

### test_margin_screen.gd  (50 tests)
Target: margin on screen (D265-D270, D273, D274, D311, D312): setup, bottom bar, side panel, dialog states, switch/BUY, READY questions, sale/wipe-out reports, fit.
Verdict: has findings
Findings:
- FH5 | `test_ready_below_the_clearing_level_warns_about_a_wipe_out` | Q2 | low
  Evidence: lines 755-756 ("The new lines fit the 640 x 360 picture...") are a docstring for `test_the_margin_lines_and_dialog_fit_the_picture` (line 943) left on top of the D274 test's own docstring.
  Recommendation: fix - move the two lines to line 942.
- FH6 | `test_stalkleheads_with_loans_on_gets_a_margin_account_instead`, `test_stalkleheads_with_loans_off_has_neither`, `test_the_base_game_keeps_its_loans`, `test_turning_margin_on_twice_gives_the_same_settings` | Q4 | low
  Evidence: these test `MatchSetup.apply_mode_rules` (D265), a pure rule; grep shows `apply_mode_rules` is referenced only in this UI file. The rule's only guard lives in a scene-tree file.
  Recommendation: keep; consider moving the four into test_margin_rules.gd (no scene needed).

### test_stalkleheads_screen.gd  (91 tests)
Target: S7/S8 StalkleHeads tabs on the real screen (D179-D191, D208, D218, D222, D239, D247, D249, D252, D299, D304, D306, D307), client/host parity.
Verdict: has findings
Findings:
- FH7 | `test_dividends_and_industry_pe_by_year` | Q2/Q4 | medium
  Evidence: lines 1251-1259 touch no UI. `dividend_in` is asserted equal to `latest.dividend_per_share.get(company.id, 0)` - the exact body of `MarketReadouts.dividend_in` (`src/sim/market_readouts.gd:166-170`), a mirror. `industry_average_pe_in` is only checked `not is_nan` and `> 0`. Grep: neither function is tested anywhere else, yet they feed the company charts.
  Recommendation: rewrite - move to test_market_readouts.gd with a hand-built state and exact expected values (dividend in a given year, a mean P/E that excludes a no-earnings company).
- FH8 | `test_the_history_says_when_a_sources_word_changed` | Q2 | low
  Evidence: expected (1720-1729) is built with `now.moved_from(before)`, `WhisperRules.source_name`, `SOURCE_NAMES[...]` - line for line the body of `MarketTab.reputation_moves` (`market_tab.gd:221-234`). It can fail only on the format string; no concrete note is pinned. `moved_from` itself is covered in test_news.gd.
  Recommendation: fix - pin one literal expected note for seed 4242 (e.g. "Name: ROCK SOLID -> HIT-OR-MISS" at a known year).
- FH9 | `test_the_earnings_report_is_one_plain_line_naming_the_company` | Q2 | low
  Evidence: line 1532 `assert_ne(lines[2], lines[1])` is near-tautological (lines[2] is usually a heading like "IN THE NEWS"), and indexes `lines[2]` without checking size; a company with only EARNINGS would error rather than fail cleanly.
  Recommendation: fix - assert `lines.size() == 2 or lines[2] in [ "IN THE NEWS", CompanyTab.WHISPERS_HEADING ]`.
- FH10 | `test_opening_a_company_lights_one_tab` | Q2 | low
  Evidence: its docstring (lines 625-626, "Opening a company from a click lights COMPANY alone...") sits on `test_the_company_list_picks_a_company`; the test at 670 has none.
  Recommendation: fix - move lines 625-626 to line 669.
- FH11 | `test_the_ledgers_total_is_the_boards_change` | Q2 | low
  Evidence: loop over companies with `continue` on null ledger/bankrupt (596-597) and no count guard; if every company were skipped the test would have zero asserts (GUT "risky", not red). Sibling tests use `assert_gt(named, 0)`.
  Recommendation: fix - count checked companies and `assert_gt(checked, 0)`.
- FH12 | `test_collapsing_and_sorting_change_nothing_in_the_match`, `test_sorting_by_pe_orders_each_group_and_never_crosses_one`, `test_a_refresh_keeps_the_chosen_sort` | Q2 | low
  Evidence: call private `_exchange()._on_header_sort_requested(...)` (268, 279, 291) instead of the header click used in `test_the_sorted_heading_shows_its_direction` (`_click_label`). Skips the header->tab wiring.
  Recommendation: fix - use `_click_label(header.get_node("%Pe"))`.
- FH13 | `test_the_industry_report_is_the_year_line_then_the_outlook`, `test_a_living_company_has_its_own_news_every_year`, `test_fit_wraps_at_the_limit_and_keeps_line_breaks`, `test_a_signed_chart_colours_its_bars_by_sign` | Q4 | low
  Evidence: pure `NewsSelector`/`YearNews`/`TermTips`/`ChartWidget` static checks with no screen use (1489-1498, 1536-1543, 999-1005, 1116-1126). They are the only tests of `TermTips.fit` and `YearNews.industry_report` composition, so they must stay, but they pay for a full screen file's setup context.
  Recommendation: keep; optionally move to test_news.gd / a TermTips unit file.

### test_news_flow_chart.gd  (43 tests)
Target: News Flow Chart core (D223, D227, D230, D231, D242-D244): ids, router, graph, book edits, chain names, dropdowns, snapshots, edit history.
Verdict: has findings
Findings:
- FH14 | `test_a_new_id_never_collides_with_the_shipped_news`, `test_a_new_item_gets_its_id_and_goes_in_its_book`, `test_deleting_an_item_removes_its_arrows_and_retires_its_id`, `test_linking_writes_requires_and_refuses_what_cannot_work`, `test_removing_one_arrow_keeps_the_rest`, `test_a_same_year_link_is_drawn_only_from_an_earlier_kind_in_the_year` (+ UI `test_each_kind_is_created_with_its_id_in_its_book`) | Q3 | medium
  Evidence: expectations are pinned to the shipped books' current contents: `&"mkt_bull_flat_3"` ("the shipped book has _1 and _2", line 145), `&"ind_energy_surge_3"` (227), `&"ind_energy_down_3"` (296); `_requires(editor, &"mkt_bear_crash_1") == []` (269) and `ind_energy_down_1` requiring nothing (277) assume no shipped `requires`; UI file lines 531-555 pin `mkt_bear_crash_3`, `ind_energy_up_3`, `cnews_stryker_surge_1`, `whisp_company_falls_1`, `chat_value_bought_1`. The owner authors news with this very tool (first shipped chain 2026-12-02, `market.tres:134`; noted in test_news_flow_chart_ui.gd:246-250, where one test was already broken this way and rewritten). Adding `mkt_bull_flat_3` or a `requires` on `mkt_bear_crash_1` turns these red with no code change.
  Recommendation: fix - derive expected numbers from `editor.taken_ids()` (highest + 1) or run these on hand-made scratch books as the `_example()` tests do; keep exactly one shipped-books test for "no collision" computed, not literal.

### test_news_flow_chart_ui.gd  (90 tests)
Target: News Flow tab screens (D224-D231, D241-D244, D302, D303) on the real `news_chart.tscn`.
Verdict: has findings
Findings:
- FH15 | `test_the_selected_arrow_is_drawn_in_its_own_color` | Q2 | low
  Evidence: line 970 `assert_ne(NewsChartCanvas.SELECTED_COLOR, Color.WHITE)` compares two constants; it cannot fail from code behavior. Line 969 (theme color applied) is the real check.
  Recommendation: fix - drop line 970 or compare to the canvas's actual arrow color.
- FH16 | `test_the_details_panel_has_no_delete_button` | Q2 | low
  Evidence: line 1157 `assert_null(details.get_node_or_null("%DeleteButton"))` - absence by one node name; any renamed delete button passes.
  Recommendation: keep (cheap) or delete; it guards a removed feature by name only.
- FH17 | `test_the_check_runs_the_real_validator_in_its_own_process` | Q2 | low
  Evidence: line 396 spawns a full headless Godot via `OS.execute(OS.get_executable_path(), ...)` (`news_problems.gd:44`), blocking; result also depends on shipped news being valid (content validity is the content tests' job). Slowest test in the area; a broken shipped book fails it for a reason unrelated to the tool.
  Recommendation: keep (it is the only proof the subprocess path runs); note in its comment that a red here may be content.

### Cross-file
- FH18 | layout waits across dividers, screen, margin, music, flow-chart UI (e.g. dividers 179/187/200, margin 731/947, screen 422/426/462, chart 197/323/1690) | Q2 | low
  Evidence: fixed `wait_physics_frames(2|3)` / `wait_process_frames(2|3)` before reading sizes/positions/scroll. Deterministic headless and no flake recorded in docs/testing.md, but frame counts are guesses, not conditions.
  Recommendation: keep; if any flakes, switch to `wait_until` on the measured property.
- FH19 | docs/testing.md rows for this area | Q3 | medium
  Evidence: margin row says 28 tests (actual 50) and claims "Max still at cash", superseded by `test_the_quantity_hint_shows_margin_only_where_cash_buys_none` (D268 addendum); line 394 says test_stalkleheads_screen (79) and line 747 test_news_flow_chart_ui (85) vs 91/90; screen row says "the four tabs" (six now: MESSAGES, MUSIC, line 121) and "the Company tab's EARNINGS line ("Distress. Much worse than expected."), commentary", contradicted by `test_the_earnings_report_is_one_plain_line_naming_the_company` (D215: "no commentary line under it", 1533).
  Recommendation: fix - update the four rows/lines.

### Coverage gaps (area)
1. Quantity boxes emptied after the local player's trade on the StalkleHeads tabs - `MarketTabs.clear_amounts` -> exchange/side/industries (`market_tabs.gd:281`, called `gameplay_screen.gd:1456`). No test references `clear_amounts`; buy tests (screen 193-217) never check the box after trading. Risk med: a stale typed amount re-submits on the next click.
2. `MarketReadouts.dividend_in` / `industry_average_pe_in` exact values (`market_readouts.gd:166-191`): only FH7's mirror / `> 0` check. Risk med: feeds company dividend and industry P/E charts.
3. Company tab split marker row (`company_tab.gd:354`, `SPLIT_MARK if record.did_split`; accessor `split_line()` unused by tests). Risk low.
4. `MatchSetup.apply_mode_rules` (D265) guarded only in the UI file (FH6). Risk low.
5. Flow chart editor-only parts: `editor/id_dropdown_inspector.gd`, `plugin.gd`, `NewsChart.reload_from_project`. Documented as manual (docs/testing.md 741-795, sections Z/AA/AB). Risk low.

## Area: conventions-coverage (C)
Files: 10 (2 test files + 8 fixtures)   Tests: 12   Findings: 20 (high 1 / medium 4 / low 15)

Evidence runs (single-test, `-gconfig= -gexit`):
- `test_gameplay_screen.gd -gunit_test_name=test_a_bankrupt_stalk_is_marked`: 1 pass, 4 asserts (stryker, teamsters bankrupt), so the `pass_test` fallback is not taken.
- `test_networked_session.gd -gunit_test_name=test_the_client_receives_the_years_event`: 1 pass, 7 asserts (event submissives_bull_4), so the `pass_test` fallback is not taken.
- Smell scan: a Python script over tests/unit (function bodies, assert presence, RNG, time, user://, duplicate names). Every hit below was then checked by hand.

### test_conventions.gd  (11 tests)
Target: CLAUDE.md readability rules checked as text over `res://src` + `res://addons/news_flow_chart` (D60): named signal targets, no split conditionals, tooltips through `TermTips.fit` (D184/D309), no exported Packed `= []` (D257), no leftover placeholders in src and docs, no stray print (D108a exemption), manual-testing TOC, and a reach guard.
Verdict: has findings
Findings:
- FC1 | `test_no_conditional_expression_is_split_across_lines` | Q2 | high
  Evidence: test_conventions.gd:166-169 flags only a line that *starts* with `if ` and lacks `:`, so it catches only the three-line form. The two-line form `(\n  a if cond\n  else b\n)` passes. Five live violations of the CLAUDE.md rule ("No conditional expression split across lines") are in src: steam_service.gd:202-203, gameplay_screen.gd:1060-1061, gameplay_screen.gd:1679-1680, game_over_screen.gd:299-300, lobby_screen.gd:138-139. The suite is green and testing.md:178 says the rule is checked.
  Recommendation: fix. Also flag a trimmed line that starts with `else ` and does not end with `:`, or a line holding ` if ` with no trailing `:` that is followed by a line starting with `else `. Then rewrite the 5 sites as if/else blocks.
- FC2 | all matcher tests | Q2 | medium
  Evidence: `test_the_scan_actually_reaches_the_source` (282-301) proves that files are scanned. No test proves that any predicate can match: there is no known-bad sample string per rule. FC1 is exactly the failure this leaves open.
  Recommendation: fix. Make each lambda a named predicate and assert it flags one bad and one good sample line.
- FC3 | `test_every_connection_target_has_a_name` | Q4 | low
  Evidence: 116-126. Its only catch beyond test 1's `.connect(func` is `.connect( func` (with a space). Its comment says a split connection "is caught by the inline-function rule instead". That is false: `.connect(\n\tfunc() ...` is caught by neither rule. There are no live hits (grep for `\.connect\($` in src finds nothing).
  Recommendation: fix. When `.connect(` ends the line, inspect the next line. Or merge this test into test 1.
- FC4 | `test_no_document_has_a_leftover_placeholder` | Q2 | low
  Evidence: test_conventions.gd:249-251. The docs scan is real (24 `.md` files reached; the reach guard asserts decisions.md is among them). It is narrower than the src scan: it does not check the arrow marker, and it finds the dash marker only as a space-delimited word, so the marker followed by a comma or period, or after an opening bracket, is missed. Today a whole-word search of docs/ finds no dash marker, and none of the arrow or warning markers either.
  Recommendation: fix. Share one marker list between the src and docs scans.
- FC5 | `test_no_source_file_has_a_leftover_placeholder` | Q3 | low
  Evidence: 196-198 reads `later five "—" ones — a second placeholder`. The marker's name appears to have been substituted away, so a reader cannot tell which marker was meant.
  Recommendation: fix the comment wording.
- FC6 | `test_no_source_file_has_a_debugging_trace_left_in` | Q2 | low
  Evidence: 227 matches only `print(` at the start of a line. It misses `prints(`, `printt(`, `print_rich(`, `printerr(`, `print_debug(` and an inline `if x: print(y)`. There are 0 live hits in src.
  Recommendation: fix. Use the regex `\bprint(s|t|_rich|err|_debug)?\(`.
- FC7 | `test_every_tooltip_is_wrapped_to_the_house_width` | Q2 | low
  Evidence: it scans `.gd` files only. `tooltip_text = "..."` in `.tscn` files is unchecked. Today these are all short literals (longest 32 chars against MAX_CHARS 36, e.g. chat_panel.tscn:139), so nothing is broken.
  Recommendation: keep. Optionally add `.tscn` literals to the length rule.
- FC8 | `test_every_manual_test_section_is_in_the_table_of_contents` | Q2 (readability) | low
  Evidence: 263-264 `var text: String = "<real line break>".join(lines)`. The string literal holds a raw newline instead of `"\n"`. It works because `.gitattributes` has `*.gd text eol=lf`. The same artifact is in test_editor_smoke_check.gd:33-34, and it caused the smell scanner's two false "no assert" hits.
  Recommendation: fix. Write `"\n"`.
- Not findings: the Packed-array rule (183-190), the TOC test, the reach guard. All three are correct.
- Unchecked CLAUDE.md rules (see Coverage gaps): node-free `src/sim`, no global `randi()/randf()`, explicit `@rpc` modes, no `get_node("/root/...")`. All currently hold (grep: 0 violations), but no check enforces any of them.

### test_editor_smoke_check.gd  (1 test)
Target: the editor opens every news item as a placeholder resource, and the News Flow tab, without crashing (D300, D224).
Verdict: has findings
Findings:
- FC9 | `test_the_editor_opens_every_news_item_and_the_news_flow_tab_without_crashing` | Q2 | medium
  Evidence: it asserts only that the last line begins with `NEWS FLOW SMOKE CHECK PASSED` and that the exit code is 0 (36-38). The pass line carries a count (latest report: "165 news items opened"), but the count is never checked. In addons/news_flow_chart/editor/editor_smoke_check.gd:55-61, `_run()` silently `continue`s when a hard-coded list name (`market_news`, `industry_reports`, `company_news`, `whispers`, `chatter`) is not an Array, and `_books()` may return nothing if `NEWS_DIR` moves. Either way 0 items are opened and the test still passes.
  Recommendation: fix. Parse the count and assert it is > 0, or equal to the shipped item total.
- FC10 | same | Q2 | low
  Evidence: the report goes to the shared `user://news_flow_smoke_check.txt`. It is deleted before the run (21), so a stale PASSED line cannot satisfy the test. It is never deleted afterward, and orphaned `news_flow_smoke_check.txt<NNN>.tmp` files are sitting in the user dir. The frame budget is fine (165 items × 3 settle frames, against MAX_FRAMES 20000).
  Recommendation: keep. Optionally delete the report after reading it.

### tests/fixtures/*.gd  (8 helpers, no tests)
Target: shared builders and stubs. Usage counts are files in tests/unit using each (tools/ in brackets): StalksFixture 18+, FixedPriceModelStub 1 (via StalksFixture), StubTransport 7, StubTransportSource 2, TestPorts 3, StubSteamService 4, NetHarness 8, WireMatch 9 [+ tools/wire_report.gd].
Verdict: has findings
Findings:
- FC11 | StalksFixture.one_stalk | Q4 | low
  Evidence: stalks_fixture.gd:42-46. It has 0 callers in tests/ or tools/. Every other StalksFixture helper is used.
  Recommendation: delete.
- FC12 | NetHarness._take_port | Q2 | low
  Evidence: net_harness.gd:181 `_next_port = randi_range(PORT_FLOOR, PORT_CEILING - PORT_ATTEMPTS)`. This is global, unseeded randomness, and its range 42400-42999 includes 42420, the game's default port, which test_ports.gd:23-25 deliberately avoids. Two port allocators now coexist (TestPorts was the documented fix, testing.md:1272). The comment at start() (~95) still says "Ports are picked at random", which contradicts the walk-upward doc at 37-41. The retry loop (8 attempts) masks a collision.
  Recommendation: fix. Use `TestPorts.next(<new HARNESS_BASE>)` and drop randi.
- FC13 | static state in fixtures | Q2 | low (by design)
  Evidence: `TestPorts._taken` (static Dictionary) and `NetHarness._next_port` (static int) persist across tests. This is intentional, to keep ports unique within a run, and it hides no outcome state. `WireMatch.start` resets `settings.loans_enabled/margin_enabled` after `build_authority` (wire_match.gd:44-52). That is documented as intentional (D274).
  Recommendation: keep.
- FC14 | StubSteamService | Q2 (convention) | low
  Evidence: stub_steam_service.gd declares vars between methods (`avatars_asked` ~50, `last_one_out` ~85, `joined_lobbies`/`refuse_join_with`/`asked_about`/`details_*` ~95-115). That breaks CLAUDE.md script order. tests/ is outside the test_conventions scan, so nothing catches it.
  Recommendation: fix (cosmetic). Move the vars to the top.
- Not findings: StalksFixture.STALK_ROWS is a hand copy of the shipped stats, and it is cross-checked against the .tres files by test_content_library.gd:90 `test_the_shipped_stat_blocks_match_the_documented_values`. Every StubSteamService knob has at least one user.

### Part 2: tools/
- Tests that depend on tools: test_balance_smoke.gd:16-19 preloads `tools/balance/{balance_match,levers,lever_desk,lever_year}.gd`. A unit test therefore runs code that test_conventions excludes from every rule (test_conventions.gd:22-23, "tools/ is developer scripts; neither is ours to style").
- Tools that depend on tests: tools/wire_report.gd uses the fixture `WireMatch` (tests/fixtures/wire_match.gd:5). Moving or renaming the fixture breaks the tool, and no test notices.
- Duplicated logic: test_audio_service.gd:96-114 `_loudness_db` reimplements tools/measure_loudness.gd's measure ("The same measure as ..."). If the two drift apart, nothing notices (FC15, low).
- No tool is exercised as a test except the tools/balance pieces. tools/balance_report.gd itself is not run.
- Tools that testing.md names as checks but that have no automated check. All are explicitly declared manual, so these are not false claims: wire_report.gd (testing.md:387; test_wire's "welcome under 256 KB" is a partial automated backstop), stalkleheads_shot (459), dividers_shot (470), company_table_shot (475), messages_shot (517/573/594/620/630), loan_shot (1016), crt_shot/crt_compare (1124-1144), steam_check/steam_lobby_check (1239-1240, manual by D14), subviewport_spike/popup_spike (1206-1219, D94a).
- Tools mentioned nowhere in docs/: company_chart_shot, rejoin_shot, settings_shot, steam_invite_api, steam_peer_api, steam_stats_api (doc gap, low).

### Part 3a: docs/testing.md claims
Mechanical checks:
- Every `test_*.gd` and backticked `test_*` function that testing.md names exists. The two exceptions are test_ports.gd, which is a fixture and correctly named as one, and `test_every_event_description_fits_after_shrinking`, which line 1194 records as replaced.
- Every tests/unit file is mentioned somewhere in testing.md.

Claims not backed or stale (FC16, low unless noted):
- testing.md:114 "1973 tests in 70 scripts". Actual: 2245 `func test_` in 82 files.
- The table (118-199) omits test_holding_hover.gd (7) and test_one_more_turn.gd (19). Both are described only in later sections.
- Count drift, table vs actual: game_mode 33/34, news 65/66, margin_rules 37/45, margin_year 14/16, margin_screen 28/50, gameplay_screen 65/66, host_migration 25/26, conventions 10/11, messages_wire 18/19. Inline counts: :394 stalkleheads_screen (79) vs 91, :634 news (33) vs 66, :747 news_flow_chart_ui (85) vs 90.
- :178 test_conventions row: omits the tooltip rule (D309), and over-claims "no conditional expression split across lines" (see FC1).
- :164 test_display_settings "the layout scale including the 1.5x half-step": no test exists. The 1.5x/2.5x rungs were dropped on 2026-11-17 (display_settings.gd:41-43, D96), and only `integer_scale_for` is tested.
- :175 test_user_settings "full volume on a first run": the test is `test_nothing_saved_yet_means_the_default_volume`, and `UserSettings.DEFAULT_VOLUME = 50` (user_settings.gd:40, half volume since 2026-11-17).
- FC17 | testing.md:89-91 "Every test touching randomness takes its generator from StalksFixture.rng(seed)" | medium. Not true. See the unseeded hits in Part 3d.
- Spot-checked distinctive claims, all backed: 7/12 mood, 45/45 pools, 13,426 bond, 256 KB welcome, 32/64-bit packing, pow/sqrt scan, 15.1/28.8 regime distribution, 300 vs 301 split, the 159 chat slots (`7 * 20 + 19`, test_npc_chat.gd:58), the object walk (test_state_sync.gd:526), ERR_CANT_CREATE, sha256 golden, and the third-miss seizure for away players.

CLAUDE.md required coverage. Each item has a real test that asserts literal values:
- Price movement: test_random_range_price_model.gd `test_bull_range_endpoints_are_both_reachable`, `test_bear_range_endpoints_are_both_reachable`, `test_contrarian_move_fires_about_ten_percent_of_the_time`, `test_truncation_runs_toward_zero_like_the_original_cast`; test_market_mood.gd (7/12).
- Splits above 150: test_year_resolver.gd `test_split_halves_the_price_rounding_up_on_odd` (151→76, 153→77, 300→150, shares doubled) and `test_no_split_at_exactly_the_threshold`.
- Bankruptcy at 0: `test_price_of_exactly_zero_is_bankrupt` and `test_price_at_or_below_zero_goes_bankrupt_and_wipes_holdings`.
- Dividend per mood: `test_bear_and_bull_dividends_differ` (springfield 5 bull / 0 bear) and `test_dividends_are_paid_on_post_split_share_counts`.
- Loan interest: test_loan_rules.gd `test_the_first_year_is_interest_only_and_not_a_miss` (150 = 6% of 2500) and `test_paying_the_minimum_each_year_settles_in_exactly_ten_payments` (the whole schedule, total 3392).
- Missed payments: `test_first_missed_payment_adds_ten_percent` (literal 265), `test_second_missed_payment_adds_fifteen_percent`, `test_third_missed_payment_bankrupts_the_player`.
  - FC18 | low: the 15% test's expected value is `int(before * 1.15) - before`, the same formula as `LoanRules.SECOND_MISS_MULTIPLIER`, not a hand-computed literal. It would still catch a 10%/15% swap, but not a rounding-direction change. Recommendation: fix, using the literal for the 2915 balance.
- Max-loan 25%: `test_max_loan_is_a_quarter_of_net_worth` (2500; 4001→1000 truncation; 0).
- Net worth: test_trade_rules.gd `test_net_worth_of_cash_only`, `test_net_worth_includes_holdings`, `test_net_worth_excludes_bankrupt_holdings`, `test_net_worth_subtracts_an_outstanding_loan`, `test_net_worth_ignores_a_settled_loan`.
- Tie-breaking: `test_ranked_by_net_worth_then_cash`, `test_cash_breaks_a_net_worth_tie`, `test_players_tied_on_both_net_worth_and_cash_all_win`.

### Part 3b: src files no test references
Method: each file's `class_name` (whole word) or its `src/`-relative path, grepped across tests/. Result: every file in src/sim, src/net, src/data and src/audio is referenced. Nine src/ui files are not referenced directly, and each is reached only through a screen test:

| Rank | File | Lines | Risk | Why |
|---|---|---|---|---|
| 1 | src/ui/year_event_text.gd (YearEventText) | 158 | medium | The squeeze wording ("Short squeeze over: ...", "Short squeeze holds: ...", the template with the company token filled, D213/D220) is shown in 4 places. `grep 'Short squeeze\|squeeze_text\|squeeze_effects' tests` finds 0. |
| 2 | src/ui/screens/stalkleheads/trade_context.gd (TradeContext) | 102 | low-med | Pre-check wiring for every StalkleHeads trade box and holding row. Covered only indirectly (grayed B in test_stalkleheads_screen, refusals in test_margin_screen). |
| 3 | src/ui/year_history.gd + widgets/history_row.gd | 90+47 | low | The year-by-year list. Indirectly covered by test_screens "a row per year". |
| 4 | src/ui/widgets/ledger_widget.gd | 99 | low | Indirectly covered by test_stalkleheads_screen "the ledger's total is the board's change" (:589). |
| 5 | src/ui/widgets/room_menu.gd | 104 | low | Indirectly covered by test_messages chat-room screen tests. |
| 6 | src/ui/widgets/wipe_out_row.gd | 52 | low | Indirectly covered by test_margin_screen.gd:895 `wipe_out_panel()`. |
| 7 | src/ui/rematch_notice.gd, src/ui/reserved_lines.gd | 34+34 | low | Small helpers. Indirectly covered by test_rematch and test_panel_sizes. |

### Part 3c: Coverage gaps, ranked
1. Split conditional expressions are not actually checked (FC1). There are 5 live violations. high.
2. The node-free `src/sim` rule ("the single most important rule", CLAUDE.md Architecture) and the ban on global `randi()/randf()` in sim are not machine-checked. Both hold today (grep: no `extends Node`/`get_node`/`get_tree()` in src/sim; no bare randi/randf in src). The golden hash and test_wire catch nondeterminism only after the fact. medium. Add both scans to test_conventions, per D60.
3. YearEventText's squeeze wording is untested (Part 3b, rank 1). medium.
4. `@rpc` explicit modes and `get_node("/root/...")` are unchecked. Both are clean today. low.
5. Editor smoke passes with 0 items (FC9). medium.

### Part 3d: mechanical smells across tests/unit (every hit verified)
- Tests with zero asserts: none. The scanner's two hits (test_conventions.gd:261, test_editor_smoke_check.gd:19) were false positives caused by the raw newline in a string (FC8).
- `pending(` / `pass_test(` (6):
  - test_soundtrack_catalog.gd:80 `pending` when the music folder is absent. This is documented, but it means the catalog-vs-folder check never runs in a worktree. low.
  - test_gameplay_screen.gd:949 and test_networked_session.gd:455 are seed-dependent fallbacks. The current seeds (20261114, 4242) take the asserting branch (runs above). The fallback would silently pass if a seed or content change removed the bankruptcy or the event. FC19, low. Recommendation: replace each fallback with `assert_true(found_bankrupt, ...)` or `assert_not_null(host_result.event, ...)`.
  - test_crt_overlay.gd:147: a deliberate no-crash test. ok.
  - test_title_screen_shape.gd:126 and :142: release-build only. Debug runs assert. ok.
- `randi/randf/randomize` in tests/unit: 0. In fixtures: net_harness.gd:181 (FC12).
- `RandomNumberGenerator.new()` with no seed (FC20 / FC17, medium overall):
  - test_npc_chat_responder.gd:385 (`test_nothing_the_player_typed_is_ever_repeated`) and :407 (`test_asking_never_moves_the_match`). The responder's line choice (npc_chat_responder.gd:364) is time-seeded, so which authored lines the "never repeated" fuzz exercises differs every run. A bad line would fail intermittently.
  - test_npc_chat_responder.gd:267: one-line content, so the RNG does not matter. low.
  - test_move_conditions.gd:173: each draw has exactly one eligible line (market_news_rules.gd:85), so deterministic in practice. low.
  - test_music_wire.gd:306: no shuffle is used. low.
- Time-seeded matches: `make_settings()` (rng_seed 0) passed into sessions, so `LocalSession.build_authority` picks a seed from the clock (local_session.gd:48-49). Examples: test_client_board.gd:30,74,155,557,750; test_lobby_screen.gd:244,265,309,543. Spot-checked: these assert on UI and presence, not on market values. low. Failures would not reproduce.
- `Time.get_ticks` / `OS.get_ticks` / `create_timer` / `Timer.new`: 0.
- Real-time `wait_seconds` (8): test_splash_screen.gd:121,161,167,177 (the fade checks bands 0.15-0.85 at half time; GUT's wait and the tween share process delta, so the risk is low); test_confirm_panel.gd:64 (1.5 s for a 1 s countdown); test_messages.gd:330 (0.4 s for a 0.2 s delay), :1122 and :1125 (typing dots against a 1.0 s reply delay; the margins are tight). low.
- `await get_tree().process_frame`: 27 total. test_screens 13, test_gameplay_screen 8, test_lobby_screen 4, test_launch_args 1, test_marquee_label 1. A further ~170 GUT `wait_frames`/`wait_process_frames` calls are spread across 21 files.
- `user://` writes (21 lines, 11 files): all cleaned in-test or in after_each, except:
  - test_golden_history.gd:57: the record is kept on purpose (testing.md:231).
  - test_editor_smoke_check (FC10).
  - Audio-autoload tests write the real `user://settings.cfg` and restore it in after_each (test_music_audio.gd:9-33). A crash mid-run would leave the developer's settings changed.
  - test_music_audio.gd ~110 `test_mute_is_the_buss_and_is_not_saved` reads the real `UserSettings.PATH`. Run alone on a machine with no settings file, it passes vacuously. low.
- Duplicate test names across files (5). None has an identical body, so no action: `test_the_same_seed_reproduces_a_whole_match` (earnings_year_resolver:187 / year_resolver:314), `test_a_transport_failure_reaches_the_caller` (host_migration:139 / transport:57), `test_overselling_is_rejected` (local_session:154 / trade_rules:142), `test_a_hand_edited_file_is_cleaned` (music_equalizer:155 / music_lofi:237), `test_the_widget_shows_the_setting` (music_equalizer:166 / music_lofi:251).

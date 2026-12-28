# Testing

Framework: **GUT 9.7.1**, installed at `addons/gut/`.

Version matters here. GUT's own compatibility table maps **9.7.1 (the `godot_4_7`
branch) to Godot 4.7.x**, while its `main` branch targets 4.6.x — so "latest" is the
wrong thing to grab for this project. If Godot is ever upgraded, check that table
before upgrading GUT.

Do not install gdUnit4 alongside it. One framework only.

---

## Running the suite

From the project root, with `<godot>` being the console executable named in
`CLAUDE.md`:

```
<godot> --headless --path . -s res://addons/gut/gut_cmdln.gd
```

Configuration lives in `.gutconfig.json`, so no flags are needed. On a cold
checkout, import first — there is no `.godot/` cache yet:

```
<godot> --headless --path . --import
```

Useful ad-hoc flags:

| Flag | Effect |
|---|---|
| `-gtest=res://tests/unit/test_year_resolver.gd` | Run one file |
| `-gunit_test_name=test_split` | Run only tests whose name contains this |
| `-glog=2` | More verbose output |
| `-gexit` | Exit when finished (already the default via config) |

### The editor panel needs a one-time setup

The editor also has a GUT panel at the bottom of the window, since the plugin is
enabled in `project.godot`. Headless CLI runs do **not** require the plugin.

**Important:** `.gutconfig.json` configures the **command-line runner only**. The
editor panel keeps its own separate settings in
`user://gut_temp_directory/gut_editor_config.json`, which is in each person's own
Godot user folder, *outside this repository*. It therefore cannot be committed, and
every contributor has to set it once:

> GUT panel → **Settings** → **Test Directories** → type `res://tests/unit` into row
> `0` → **tick the checkbox on that row**.

Until that is done, *Run All* reports *"You do not have any directories set"*. The
checkbox is the part people miss — typing the path alone only lists the directory
without enabling it.

The command line needs none of this and works immediately on a fresh clone, which is
why it is the recommended way to run the suite and the only way a build server should
do it.

---

## Layout

```
tests/
  fixtures/        Shared helpers. NOT scanned for tests.
    stalks_fixture.gd          The ten real stalks, event sets, state builders
    fixed_price_model_stub.gd  Test double with a constant price delta
    test_ports.gd              Hands out a port no other test has been given
    net_harness.gd             A host and a client over ENet in one process
    stub_steam_service.gd      A SteamService that answers without Steam
    stub_transport.gd          A transport that is deliberately not ENet
    stub_transport_source.gd   Hands Main a transport that is not Steam
    wire_match.gd              A seeded StalkleHeads match written out as text
    test_run_setup.gd          GUT's pre-run hook: the run's own settings files
    look_lock.txt              The look lock's record of how every tab looks
    look_lock_content/         The look lock's fixed copy of news, companies, traders
  unit/            Everything GUT runs. One file per unit under test.
    test_market_mood.gd
    test_year_resolver.gd
    ...                        the table below lists them all
```

`.gutconfig.json` points only at `tests/unit`, which is why fixtures can live
beside them without being mistaken for test scripts.

---

## Conventions

**Always seed the RNG.** Every test touching randomness seeds its generator,
usually by taking it from `StalksFixture.rng(seed)`. A test whose outcome depends on unseeded randomness is a
bug, not a test — it will eventually fail for no reason and be ignored.

A match is seeded too. `StalksFixture.make_settings()` sets
`StalksFixture.TEST_SEED`, and a test that starts from the game's own
`GameSettings.new()` wraps it in `StalksFixture.seeded(...)`. A seed of 0 means
"take one from the clock", which is right for the game and wrong for a test.

**A loop that plays until the match is over has a cap.** A `while` that waits
on something the game does counts its rounds, and calls `fail_test` past
`StalksFixture.LOOP_CAP`. Without the cap, a fault where readying no longer
advances the year hangs the whole suite instead of failing one test.

**Wait for the thing, not for a time.** Use `wait_until` with a named check and
a generous limit rather than `wait_seconds`, as the trader-typing tests in
`test_messages.gd` do. A real-time wait passes or fails with the speed of the
machine. The splash screen's tests still wait real time, because time is what
they test.

**Statistical assertions are seeded too.** Checks like "the contrarian move fires
~10% of the time" run 60,000 seeded iterations with a generous tolerance. The point
is to catch a *wrong implementation* (50%, or 0%), not to validate Godot's RNG, so
the tolerance is deliberately loose while the seed keeps it stable.

**Use the stub to isolate a rule.** `FixedPriceModelStub` makes prices move by a
constant, so a split or bankruptcy test can set a price by hand and assert on one
behavior instead of fighting the real random model.

**A test that needs particular draws brings its own news.** News is written
almost daily, straight into `src/data/news/`, and nothing in that path runs the
suite. Market news is drawn with the match's own generator and moves prices, so
every new line changes which years draw what, which companies get squeezed and
which subjects are whispered about, for every seed. A test that plays a match on
the shipped books and expects a particular draw breaks the next time somebody
writes news, though the rule it checks never changed. So such a test builds a
small book in memory and passes it to `WireMatch.start(..., news)`, which puts it
in place of the shipped news before the match is built, and gets the same match
whatever is shipped. In `test_news.gd`, `_played()` plays on `_own_book()` (with
the shipped traders' chatter, which the phone does not write); only
`_played_shipped()` plays on the real books, and only for tests that compare two
copies of one match - host and client, read and unread - which hold for any
news. `test_news_inbox.gd` writes into a fixed empty inbox (`EMPTY_INBOX`), not
the phone's inbox file, which fills and empties daily. `test_stalkleheads_golden.gd`
and `test_content_coverage.gd` build their own content too. A test that must
read the shipped books (that they load and validate clean) asserts only what
holds for any valid content: no exact counts, no particular line.

Left on the shipped news, on purpose: `test_wire.gd` and the other host/client
tests, whose client loads the shipped library, and `test_npc_desk.gd`. Their
"at least once" checks (a split, a bankruptcy, a margin call, a trade) are
counted over several long matches. On 2026-12-07 the whole suite was run
against three earlier versions of `src/data/news/` and with the shipped lines
shuffled into another order. None of those failed; the failures that turned up
were in tests moved onto their own content above.

One did fail later. On 2026-12-13 seven new lines made the desk buy and sell one
company in equal amounts, and `test_npc_desk.gd` compared the desk's trades with
the stored flow input as whole dictionaries: the desk lists that company as 0,
the flow input leaves zeros out. The game reads a missing company as 0, so
nothing was wrong with it. The test now compares company by company. The
lesson for a test left on the shipped news: compare values, not the shape of
the container that holds them.

**Pin ordering, not just outcomes.** Several rules only make sense as a sequence —
dividends paid on post-split share counts, a negative event preventing a split, an
event bankrupting a stalk the base move spared. Those tests exist specifically to
stop a future refactor quietly reordering the pipeline.

**Add a regression test for every rule bug found.** The original shipped with
several; the point of this suite is that the port does not.

---

## Current coverage

2899 tests in 110 scripts (counted 2026-12-26, after D458; the test audit's fixes are D316-D331).

A full run takes under ten minutes (D325). The networked tests account for most of that time — each one opens a real socket.

| File | Covers | Tests |
|---|---|---|
| `test_market_mood.gd` | 7/12 bull weighting, labels, degenerate weights | 5 |
| `test_random_range_price_model.gd` | Contrarian rate, inclusive range endpoints, softening thresholds, a softened bear move truncating toward zero, static stalks | 8 |
| `test_event_pool.gd` | Pool sizes 45/45, no repeats within a cycle, refill on exhaustion, bankrupt-target skipping without consuming | 9 |
| `test_trade_rules.gd` | Buy/sell validation and rejection reasons, max affordable, net worth with holdings and loans, ranking and tie-breaking | 30 |
| `test_year_resolver.gd` | Split rounding, threshold boundary, both bankruptcy passes, dividend sequencing, displayed yearly change, 10- and 99-year matches, determinism | 21 |
| `test_golden_history.gd` | **The base game is bit-for-bit unchanged** (StalkleHeads P5, D127): one seeded 99-year match on the shipped content, with a rotating trader, a borrower who defaults and a borrower who misses once and overpays, written year by year as sorted text — prices, deltas, splits, bankruptcies, mood, event, dividends, loan assessments, cash, holdings, net worth, standings, game end — and compared by sha256 with a recorded hash; plus checks that the match really reached a split, a bankruptcy, penalties, a default and a paid-off loan | 1 |
| `test_stalkleheads_golden.gd` | **A pinned StalkleHeads trace** (D323): one seeded 10-year match with margin on and two scripted players, written year by year and compared by sha256. It runs on four market news lines the test builds itself, because market news takes a draw and moves prices, so adding shipped news never re-pins it. It catches a change that moves every StalkleHeads match the same way, which run-against-run determinism tests miss. Re-pinning is a decision with a decisions.md entry | 1 |
| `test_regime_rules.gd` | **StalkleHeads regimes** (§3.3, D131): every matrix row sums to 100 and is the published one; a neutral unaged company rolls exactly its row; the stationary distribution within half a point of 15.1 / 28.8 / 22.8 / 22.9 / 10.4 (GROWTH's row since D151); aging taking 10 points a year off GROWTH and applying to SLOWING; STEADY and DECLINE never aging; recovery letting DISTRESS out at 12 points a year; quality biasing both ways and its -10 to +10 range; the adjusted roll's clamp; one draw per roll; the roll following its odds over 20,000 draws; the damping ladder at 19/20 and 49/50 years; the growth, margin and premium tables | 16 |
| `test_company_fundamentals.gd` | **StalkleHeads earnings, industries, valuation, price, split and dividends** (§3.3-§3.6, §3.10a, D129-D135): **the market tide (D387)**: a walk held within its limit, its roll drawn last of the kept draws, every living company valued on it and no company's accounts touched, a client's rebuilt valuation and a replayed year agreeing with the host's; **dividends in tenths (D385)**: the figure truncated to a tenth, a holding paid in whole dollars with the fraction dropped once and held at the money ceiling, and the figure written to one place with nothing as a plain 0; **a year in DISTRESS (D384)**: the share of revenue kept by arithmetic, the cut reaching revenue, profit and the growth figure but not the margin or the price, the game's size being the published constant, no cut outside DISTRESS, and a company priced at or under the loss left with no revenue and worthless; year 0 at EPS x 12.5; margin a third of the way; revenue from own growth plus industry through beta; damping and retention reaching own growth and never the industry's share; earnings season drawing exactly twice; years-in-regime counting; the industry roll's carry, tilt, clamp, one draw and id order; standing; the multiple's four terms and its clamps; sentiment clamped to 20; fair value and its clamp; the one truncation; carry halving; flow's persistence, gain and **5% clamp asserted as a constant**; a desk buying everything held at the clamp; player and NPC shares counting the same; the split value-neutral with the identity holding, the §3.6 worked example, odd prices rounding up, and 300 versus 301; policy 0 never paying, DISTRESS never paying, policy 35 against the old table, the published scales, the dividend truncation, and the retention factor | 47 |
| `test_price_ledger.gd` | **The StalkleHeads ledger (P1) and determinism**: the market tide as its own line, counted with the multiple (D387); over forty seeds of thirty years on all eighteen companies, every company's ledger sums exactly to its price move and every price equals `int(fair + carry + flow)`; the event and fade lines; earnings, sentiment, standing and regime separated; a clamp reported on its own line; balancing across a split; the same seed giving the same market and a different one not. **D405:** a failed company's ledger ending at 0, never below it on the way, and what is left above 0 coming off earnings; the screen's event line is the event and the squeeze together, and the six screen lines add up to the total (D412) | 11 |
| `test_company_content.gd` | **StalkleHeads content and its validator** (D128): the 18 profiles and 6 industries load clean with no warnings; six industries of three; the owner's industry names; the approved roster, with the owner's names from f41d317; every ticker different; shipped companies agreeing with their stalk's name and ticker; all 18 opening prices; the base game never loading any of it; and the validator refusing an unresolvable industry, an industry of one or none, a missing or duplicated ticker, out-of-range fundamentals and duplicate ids, and reporting but allowing an industry of two | 15 |
| `test_earnings_year_resolver.gd` | **The StalkleHeads year (S3)**, **the bond's rate (D389)**: 1 to 5 against the tide, each of thirty years paying the rate the board showed before it, the price never moving;, D152-D160: the twenty-row board, companies at their own prices, shared and built definitions, a dividend under a dollar a share paid on a holding of a thousand (D385); a company in DISTRESS priced at the loss failing even with good news in its price and a dear one losing a sliver (D384); the index at its authored price, and moving by its companies' total value so that a cheap company doubling moves it only by its share (D383); `YearSettlement` computing net worth and standings, ending the game and skipping loans when off; the earnings pipeline running the same loans and game end; same seed same match; **every ledger balancing and being the Yearly Change** over 20 seeds of 15 years; market news inside Yearly Change; the mood BULL exactly when the index rose; sentiment as last year's move clamped; **no circularity** (prices valued on the sentiment carried in, and the mood label moving no price but through the market news); **the derived bull rate between 45% and 65%** over 200 seeds; **market news (D209, D210, D301):** chosen by the year's own mood in year 1 and after, in bull and bear years, last year's mood choosing nothing, chosen before its own dollars (a heavy bull line drawn in a bull year though its dollars pull the index down), the shipped news fitting the mood it was chosen by over a whole match, drawn before prices and in them, not drawn at a bankrupt target, an industry target giving every living member the same amount, a follow-up waiting for an earlier year then coming first, then the story taking turns with its start (D347), a requirement never shown keeping a line out, the index never hit; the index as the mean pre-split move, a bankrupt constituent at -100 once then dropped, alive while one constituent is, failing only when all do, paying the average dividend; the bond fixed at 100 and paying 3 in both moods, and its 3% / 8% / 5-point yardstick; one bankruptcy pass wiping out holders; a dead company frozen; a split doubling holders and value-neutral; dividends from earnings on post-split shares; policy 0 never paying; the flow input consumed once; scans for mode checks in the shared files and for `pow`/`exp`/`log`/`sqrt` in the price path | 54 |
| `test_game_mode.gd` | **StalkleHeads mode and lobby (S5)**, D171: the base game the default; `MatchSetup` choosing board, pipeline, content and loans by mode; players' trades reaching flow; the mode in the snapshot and a base-content client resolving a StalkleHeads board; take-over refused without a market (since S6: a snapshot from an older build that sent none); the lobby row; the title screen's Game row and its card size; `Main` starting either mode; only `MatchSetup` branching on the mode | 34 |
| `test_wire.gd` | **StalkleHeads over the wire (S6)**, D176-D178: every snapshot of three 60-year matches rebuilding the host's market on a base-content replica to the bit, derived readouts included; year 0 as the profiles' figures; every live year replayed to the host's result, ledgers and all, then the snapshot; a year sent as inputs only; a welcomed history year for year; a rejoiner equal to a player who stayed; **a promoted host making the same thirty years the old host would have**; every year's market news reaching the client by id (D209); the squeeze's premium, share of shorts still open, rolls, spike, moves and drifts in every comparison (D213, D220); the same through real sessions over ENet; refusals of other content, short blocks, 32-bit reals, a desk entry off the board, a truncated year and a history with one broken year; the 32/64-bit packing; the layout widths pinned; the base game's snapshot and year keys unchanged; a stale market cleared; a failed company's valuation cleared; the 99-year ten-player welcome under 256 KB. **On margin** (margin-trading-study.md M3): every snapshot and live year of margin matches equal to the host's, with calls, forced sales and wipe-outs all happening (three seeds always, more only until all three have, so new news lines cannot leave one out); a rejoiner seeing their own call and amount; a promoted host making the same forced sale and the years after it; over ENet, a BUY over cash refused with the switch off and borrowing with it on, borrow, repay, and every client pre-check equal to the host's; the base game's players and settings carrying no margin field. **The tide and the bond's rate on a rejoin (2026-12-11):** at every year of a 25-year match a fresh replica has the host's market tide (D387) and shows the host's rate for the bond (D389), in a match where both moved | 29 |
| `test_news.gd` | **StalkleHeads news (S8)**, D199-D215 (whispers rebuilt by D205, reports written by code since D215): the shipped news loading clean and covering every slot that can come up; the validator reporting every kind of authoring mistake, warning on a strategy nobody follows; a strategy nobody follows being a warning; a trader's own chatter as a news line; the move and surprise bands at their edges and the expectation damped like real growth; the least-drawn line first and a full cycle before any repeat; an empty slot staying empty; a specific line beating a general one; an EARNINGS report for every company and `ReportWriter`'s wording (D215); next year's draws kept and then used, whispers from after year 1 to the final year, each source bending the truth as often as its odds say and a bent outcome staying on the scale (D205); **D364:** no source ever telling holds, a flat year told as each of the other four, Rock Solid's one band off; chatter by trader and by strategy with tokens filled; the same match the same news; **reading the news never moving the match**; a welcomed client's and a promoted host's news equal to the host's; **D209-D214:** the twelve market headlines moved over, follow-ups and target errors in the validator, squeeze whispers from a Questionable source on top of the two (D218), crash whispers Questionable, heard only as often as the end is likely (D220), with whether they came true; whispers and kept draws in the final year (D219); **D223:** a loop of requires of any length refused and named once, a retired id refused, the retired-ids file shipping and read with its comments skipped; **D242:** a set of bands fitting each band ticked, none or all five meaning any; every shipped line converted to at most one move or outcome, none for a squeeze or crash whisper; company news with two moves drawn in a year of either; a whisper with two outcomes heard for either; market news with two moves drawn after a year of either; **D243:** company news for any company of an industry beating any company and losing to a company's own; a whisper for any company of an industry said only of its companies; the validator refusing such a line that also names a company or an unknown industry, and an industry whisper with one; **D244:** a same-year follower drawn every year its market news is and never otherwise, skipped in a year its move does not fit, an any-company follower going to its market news's target, same-year chatter at most once a year, and the validator refusing a missing id, the line itself, a kind drawn later, no target, two targets, a target outside the follower's industry and a loop through both kinds; **D245-D247:** each player hearing the shared whisper and one of their own about another subject, a lone player too; the shared whisper the old first whisper; a personal whisper independent of the other players; players hearing different ones, in an order that tells nothing; personal whispers never changing the news; a client's and a promoted host's personal whispers equal to the host's; **D249:** every whisper's truth and figure equal to next year's recorded change in value or industry performance, and the band it falls in; the band edges; working the truth out leaving the match unchanged; **D252:** each rating's name and the book that gives them; **D304:** credit by exact, direction and wrong way; one miss dropping Rock Solid, two exact whispers climbing back, nothing past either end, the old table unchanged; a squeeze whisper moving nothing; weights by word; over thirty years every table the one before after every whisper of its round, some word moving, every whisper bent by and shown with its person's word; a fresh table drawing exactly the round before D304; **D305:** a book's five labeled name boxes read Rock Solid first, a blank one a placeholder; **D306:** full names read beside them and carried on every whisper, and the source's tooltip with a moved rating; **D323:** the D220 crash whisper checked roll by roll against the end chance in five fuel and mood cases, a roll exactly on the chance included, the rate heard within 4 points. **D391:** a company in DISTRESS is expected to pay the year's loss: the expected figure with the loss in it at several prices, an average DISTRESS year reading "as expected" at any price, and the other four regimes unchanged. **D401:** the market index's own move bands at their edges, crash and surge at 25; market news reading a fall of 20% as DOWN. **D405:** a company that failed that year gets the bankrupt sentence. **D429:** a company's own move bands at their edges, crash and surge at 35; **D440:** a bad line and whatever requires it left out of a match, the first of two lines with one id kept, the same content key on two machines | 77 |
| `test_npc_chat.gd` | **Desk-trader chat replies, content only (D240)**, npc-chat-feasibility.md §5; the shipped placeholders loading clean, at least one for each of the 159 slots; the placeholder format; the validator reporting a missing slot, a trader's own line not covering its strategy, a case its topic does not use, a slot its topic does not fill, an unknown trader, a duplicate id, empty text and a missing folder; a SHORT trader having no COMPANY `likes`; **C1 (D256):** a line outside plain ASCII, the shipped keywords covering every topic that needs them, a keyword in two topics, not one lower-case word, or given to COMPANY, and a topic with none; **C2 (D259):** the library loading the chat with the StalkleHeads content and clean, the base game loading none, a file in the chat folder that is not a book, and the content key ignoring the chat; **D262:** no OFF_TOPIC word being a company's word or ticker; **D298:** MARKET filling the year slots and no other topic; **D438:** every MARKET line, bull or bear, allowed to use them; **D439:** a chat problem listed but not refusing the content, a slot its case never has, a held line naming what is held, and a brace outside a slot | 27 |
| `test_npc_chat_conditions.gd` | **Trader chat lines with conditions (D368)**, npc-chat-feasibility.md §5.6, on a played match: a line whose conditions hold said over a plain one, one whose conditions fail falling back; the most conditions winning; equally specific lines sharing a bag; a trader's own line beating a more specific general one, and own lines that cannot be said leaving it to the general ones; `asked_before` per player, trader and topic; `stage` opening, middle, final and over; `asker_leads` as `TradeRules.winners`; `company_move` as the latest year's move, and unknown without a company; a COMPANY question picking the line for its company's move; the shipped chat clean; the validator refusing a malformed entry, an unknown fact, an unknown value, `company_move` on a topic about no company and a fact tested twice; a line with conditions never covering a slot; the Inspector tooltip on Conditions listing every fact and value | 16 |
| `test_npc_chat_suggestions.gd` | **Suggested messages in a trader's chat (D263)**: one per topic but OFF_TOPIC and NOT_UNDERSTOOD; every one read as its topic by the shipped keywords; the company one naming the top company's ticker; an empty board leaving it out | 4 |
| `test_npc_chat_responder.gd` | **Trader chat C1, the responder (D256)**, on a played match: words lower-cased and split; each topic from its keywords, nothing recognized, a question beating a greeting and MY_TRADES beating LAST_MOVE; a company named beating every keyword, by ticker, whole name or a long word only it has, and never by a keyword or a short word; LAST_MOVE as the desk record says, with the company and shares; HOLDINGS; the stance (holds, shorts, untouched); a company's name, industry and price; MARKET by the latest mood and BULL before any year; TIP as the rule's pick, PANIC in a bull year falling back to STRATEGY and in a bear year answering it; MY_TRADES agreeing, disagreeing or none; every line of a slot before a repeat; a trader's own line first; a trader not on the desk; **nothing typed ever repeated**, by fuzz over the shipped content; **asking never moves the match**; **D298:** the MARKET year slots as the latest year's mood, index move, gainer and loser, a move written as a signed whole percent without a formatter, and before year 1 a line with a year slot never said; **D438:** before year 1 a trader whose every MARKET line has a year slot answering with STRATEGY, then with MARKET once a year is played, and every shipped trader having an answer; **D439:** a held line naming the largest holding, or STRATEGY with none, a line with a mistake never said, and lines sharing an id still answering their own question | 33 |
| `test_news_flow_chart.gd` | **The News Flow Chart's core (D223)**, news-flow-chart.md Phase 1: the id for every kind from its own fields, numbered after the highest taken, retired ids never reused, no collision with the shipped news; the book each new item goes in; arrows from `requires`, chains, roots and chain keys, loops found before they are drawn; adding, editing, linking, unlinking and deleting items in fresh copies of the shipped books, saved under `user://`, reloaded and passed by the validator; the retired-ids file written under its explanation; chain names read and written, following a new root, a deleted root or middle, dropped and reported when they cannot be placed; what each dropdown offers ; an item added to and deleted from a book whose list is read-only, as an unsaved list is in the editor (D227). **Phase 4 (D230, D231):** the Inspector's requires list leaving out ids that would loop; cutting every arrow of an item without joining anything around it; a snapshot restored putting a deleted item back as the same object, with its arrows and its id no longer retired, and fields back with the book marked unsaved; the retired ids counting as changed until written; the edit history undoing and redoing in order, forgetting what was undone on a new edit, and merging edits with one merge key; **D242:** an item with several moves named for all of them in order, all five as any, a whisper with two outcomes; **D243:** company news for an industry named `cnews_in_<industry>` and filed in its book; the details dropdown offering any company of each industry and setting both fields, the Inspector's not; **D244:** same-year links as arrows of their own that join chains and count for roots and loops; drawn only from an earlier kind, with the reason when refused; a loop through both kinds refused; Remove from tree and Delete cutting them; the picker offering only what may lead | 43 |
| `test_news_flow_chart_ui.gd` | **The News Flow tab (D224, D225, D230)**, news-flow-chart.md Phases 2-4, on the real `news_chart.tscn` in GUT's scene tree: each chain listed by its root's id or its own name, an item on its own not a chain; the first chain's boxes shown; one arrow per `requires` inside the chain, none for an id that is not an item; choosing a chain or an item in the lists showing its members and selecting the item's box; a box's kind, id, conditions and first words; every shipped item listed with exactly the chains the shipped items declare; the search box; clicking a box filling the details panel with every field, nothing in it editable; a lost chain name and the validator's news errors in Problems; the real check run in its own headless process on the shipped books; every arrow with a head at the end that requires; no box taller than its contents; Arrange moving every box with one selected, and `GraphEdit`'s own arrange button hidden. **Phase 3:** drawing an arrow writes `requires`, removing one takes out only that id, a loop refused with the reason; the details panel adding and removing a requirement, and putting an off-chart end on the chart; a dropped item's box where it was dropped; each kind created with its id in its book, and Cancel making nothing; the id a label and every other field a control, the company dropdown listing every company and (none); changing a field changing it and nothing else; **D347:** Plays Once a checkbox that sets the field, undone in one step; renaming a chain, and a name following its chain; Save writing the changed books and names and then re-running the check; nothing written before Save. **After AA's first run (D226):** Arrange (top to bottom) putting each follower below what it requires; an arrow from the bottom middle of one box to the top middle of the next, its head pointing down, and a line being dragged still headed; an item opening on the release of a click on the list, not the press; new boxes not covering one another; the right-click menu listing every kind and making the item where the click was; `NewsLayout`'s rows and free spot. **After AA's second run (D227):** Arrange as a tree, each item centered over its own followers; an arrow from the box pressed first whichever dot it was; letting go anywhere on a box, and on nothing; the top and bottom middle answering the mouse, not the side dots; a line being dragged starting at the dot pressed; a clicked arrow selected and Delete removing it. **After AA's third run (D228):** the line being dragged on a scrolled chart running from the dot pressed to the mouse, or onto the dot under it, from a top dot too; a drag whose button release was lost ending when the mouse moves. **After AA's fourth run (D229):** the selected arrow's color, not the arrows' white. **Phase 4 (D230, D231):** Delete resource always asking, even with no arrows, then the item, its box, its list entry and its id gone, the question naming every linked item and only its own arrows removed; Remove from tree asking when there are arrows, then cutting them without joining anything around the item, keeping it in its book and the news item list, and taking its box off; with no arrows, its box off without a question; Cancel changing nothing; the Delete key as Remove from tree, and with two boxes selected changing nothing; a box clicked after an arrow making Delete mean the box (regression); a right-clicked box asking for its menu, which offers both and selects the box; no Delete button in the details panel; Save writing the retired ids; `delete_confirm.tscn` on its own, for both questions; undo and redo of a created item, a delete (the same item, its arrows, its id and its box where it was), a removal from the tree, a field, typing in one box (one step), an arrow drawn and one removed, a chain rename; a refused arrow not an edit; every edit handed to `record_edit` when it is set, as the plugin does. **Phase 5 (D241):** a filter narrowing the news item list and the chain list and leaving the chart alone; a listed chain still opening; **Show all on chart** showing every listed item, the search applied, with the arrows between them; the Subject dropdown listing every industry and company, and each control filtering. **Phase 6 (D242):** moves as five checkboxes, ticking a second setting both and nothing else, the box reading `Move: Crash, Down`; a new item with two moves getting both in its id. **Phase 7 (D243):** choosing Any Energy company setting the industry and clearing the company, the box saying so, one undo taking it back. **Phase 8 (D244):** side dots of their own port type and color; a same-year arrow drawn, kept apart from `requires` and undone; one between kinds that cannot refused with the reason; Delete on it leaving the earlier-year arrow; the details panel's Requires Same Year list adding and removing; Remove from tree cutting it; Arrange putting a follower beside its leader. **D303:** an item opened from the list, and a requirement put on the chart, scrolled into view from far away; a chain arranged partly off the left edge still showing its chosen box; a box already in view not moving the view | 96 |
| `test_news_filter.gd` | **The News Flow tab's filter (D241)**, news-flow-chart.md §7.1: an empty filter letting everything through; a kind alone; an industry's market news, headlines and whispers; a company's market news, company news and whispers; Include (any) adding what could be about the subject, and not untargeted market news; a mood only for the kinds that have one; a move taking in company news; every part at once; a chain matching when any member does; an item with two moves matching either, all five only with (any) (D242); lines for any company of an industry matching it, and its companies only with (any) (D243); a line with a movement condition naming a company or industry matching that subject, of any kind, chatter included, and a condition on its own subject or industry adding nothing (D365) | 15 |
| `test_content_coverage.gd` | **The content coverage tool** (D346): how each slot of the owner's list is decided from the lines that exist, mostly on a tiny world built in memory, the last few on the real content and requirements file; see "What `test_content_coverage.gd` covers" below | 29 |
| `test_news_inbox.gd` | **The remote news editor's Godot side** (D356, D357, D360): the line made for each coverage cell, the text writer, the request checks, the `p` ids and File away, writing only in the run's own folder; see "The remote news editor" below | 20 |
| `test_news_inbox_chat.gd` | **The news page's Chat tab, Godot's side** (D441): help for every kind of reply, the request checks, writing into a copy of a chat book; see "The remote news editor" below | 13 |
| `test_move_conditions.gd` | **Movement conditions on news lines (D302).** The check on hand-made moves: no conditions always allowed, any one enough, each target reading its own move (a named industry or company, its own subject, its own industry), a company not trading never satisfying one. Each kind drawn only when its conditions hold in a played match: an industry headline on Energy's move, company news on its own and its industry's move, chatter on the company its trader picked, a whisper on the year just played; market news read from this year's moves before its dollars, its own subject being its target. The validator's six refusals; a condition saved in a book and read back; the tool's target dropdown and the `Needs:` text. Also one scene-tree test in `test_news_flow_chart_ui.gd`: **Move Conditions** rows added, ticked, retargeted, undone and removed. **D429:** a condition on a company read on a company's move bands and one on an industry on an industry's, so a 20% fall is DOWN for a company and CRASH for an industry | 14 |
| `test_chain_rules.gd` | **Chained news plays once per run (D347).** The owner's two cases: a follower not running ahead of what it requires, a start not restarting before its follower; a second run; a follower never shown needing its start; a start waiting for every link further down and for every branch; a follower of two waiting for both and holding both; no time limit; a line that plays once, a start that plays once making the story play once, a spent follower and a link cut off by one not holding their start; the bag letting a freed start join the fewest drawn at equal odds, unchanged outside chains and plain for a pool of only starts; a chain line at most once a year; `shown_through` holding the last year shown; a made-up chain taking turns over a 20-year match; the shipped chains never running ahead or restarting early over 20 seeds of 20 years | 19 |
| `test_editor_smoke_check.gd` | **The News Flow tool in a real editor (D300).** Starts the Godot editor headless on this project with `-- --news-flow-smoke-check`; the plugin then opens every news item in the Inspector and the News Flow tab, prints a pass line and quits. Fails if the editor crashes. The only test that sees news items as the editor holds them (placeholders, D224); about 30 seconds | 1 |
| `test_market_readouts.gd` | **StalkleHeads readouts (S7)**, D179: each year recording every company as it closed, and a year's record not moving with later years; year 0 read from the profile; five years of history oldest first; a P/E without earnings as no figure; an industry's average P/E as its members' mean; market shares and industry revenue shares summing to 100; the three-year move compounding; the regime caption and ordinals; the index by year starting at its opening price; breadth; bull years; the dividend shown as last year's payout; the desk's returns, nothing before it trades; short interest most first; which traders' pick a company was; no digest before year 1, then its market line, industries, surprise, dividend cut and desk pick; `TextChart` bars, the latest values that fit, a flat series, signed bars and share bars as exact strings; the shared formatter's ratios and missing figures; **D321:** a dividend and an industry P/E in a given year on a hand-built market, the P/E leaving out a company with no earnings; **D323:** YearEventText's squeeze wording: the template with its company filled in, the lift, "Short squeeze over" and "Short squeeze holds", in id order and in the order lift, over, holds; **D344:** the text under a headline, the news text then the squeeze, and none without a headline; **D398:** each squeeze line carrying its own change, and the strip's line as parts with theirs. **Readouts for a change on the year (2026-12-11, used by no screen yet):** the market P/E of a past year is what `market_pe` gave then, and the bond's rate before and its change are what the latest year paid against what is shown now. **D403:** the rate the bond paid in a past year is that year's record over its price. **D405:** the year a company failed in, and its history read up to that year. **D406:** the fund's holdings: every living company by value, largest first, summing to 100. **D409:** the fund's prices adjusted for its splits, and its price before a split.; the market index is the fund's level with every fund split put back, and a split year moves by the index move alone (D410) | 50 |
| `test_stalkleheads_screen.gd` | **StalkleHeads on screen (S7)**, D180-D182, on the real `gameplay_screen.tscn`: a base match keeps its three boards and builds no tabs; a StalkleHeads match shows its six tabs (EXCHANGE, MARKET, INDUSTRIES, COMPANY, MESSAGES, MUSIC) in their place; one tab at a time; every row under its industry with its ticker; a header's average P/E and year; a row's figures; buying and selling through a row changing HELD; an unaffordable quantity graying B; year 0 and readying up closing the board; collapsing a group; collapse and sort changing nothing in `GameState`; sorting within groups only, and surviving a refresh; the strip's cash, rankings, desk and short interest; clicking a row opening its company with the regime named; five years of earnings; the ledger's total equal to CHG for every company; the arrows walking and wrapping; traders and investors named; the index chart and mood row; selecting an industry; the digest arriving with the year's news; the mood line carrying the index move; **a client's market tabs, line for line, equal to the host's** after a welcome; every tab fitting 640 x 360; the header lining up with a row; a bankrupt row showing BANKRUPT whole without moving a column. **S8:** the market news headline first in THIS YEAR'S NEWS, whispers, the industry headline and INDUSTRY REPORT (year line then outlook), the Company tab's EARNINGS report as one plain line naming the company, with no commentary under it, then IN THE NEWS and whispers in that order, company news for every living company every year, chatter, the short interest list as percent with FLAGGED or SQUEEZED; with no line written only the worked-out EARNINGS line is left. D208: a click away from a row's name staying on the Exchange. D218: the industry chart as text, every year that fits, each bar the same width in year 1 as later, the oldest dropped once full and on a resize, a tooltip per year. D222: a short interest entry opening its company. D239: a whisper's plain claim for every outcome, squeeze and crash, and as the tooltip on both tabs. D247: the tabs showing the local player's whispers, and on a three-player screen no other player's personal round worked out. D249: the five claims and the outcome with its figure. D304: the history's note when a word changes. D306: a source's full name and rating as its tooltip. D307: the Company tab's earnings table a grid, the year line closed on top and every second figure line striped, every cell padded a character each side, and no cell clipped, "Year 20" and a seven-figure revenue included; a column only for a year with figures, two in year 1 and five by year 6. D252: a source's name above its rating; a faint rule between two whispers of one year, on the Market tab and in the history, and a bright one between years in the history. D299: a company named in a whisper linked, current and in the history, clicking it opening its page; an industry never linked; markup in the words escaped; no links on the Company tab. D336: the side panel's RANKINGS tooltip listing tickers, with no share count. D340: HOLDINGS, RANKINGS and DESK spanning the side panel edge to edge, on the board and on another tab; the news panel scrolling a long year between a fixed heading and fixed buttons, and not a short one (D342). D344: the year in review's market line, industries and outliers starting their columns at the same three places; an outlier's figure as its tooltip (D345: only when cut off, and a cut-off cell giving its whole text); D345: an outlier's company a link, a click closing the news and opening it, and from the Market tab's copy; a dark rule between a headline and its text, and none for a headline alone or a quiet year; "Year N momentum". D350: a trade keeping the Market tab's whisper rows and the side panel's chatter rather than rebuilding them, and a new year redrawing them. D379: a short year in review leaving no empty band under the news; the dark rule under the news and above Don't show again; no such rule in the base game's panel. **D393:** the Market tab's P/E and bond rate lines showing their change on the year, a dash for both in year 0, and a change in tenths written signed to one place. **D394:** THE MARKET table's lines having a table line style, striped by turns, with no cell's text starting or ending in a space and none cut. **D396:** three year in review tests rewritten for the new layout (the momentum and BERRY BONDS' rate on the news panel's second market line, on the grid; the momentum alone on the Market tab). **D397:** the bond's line is captioned BERRY BONDS, with the note FROM DIE HARD and the tooltip's first sentence. **D398:** the Market tab's headline red and its text white; the strip's effects each in their own color; the news panel's text white, its effect and each squeeze line by direction, a squeeze that holds and fell red. **D399:** the reworded tooltips. **D400:** the regime tooltip for a company in DISTRESS. **D403:** the bond's page: its rate grid, the RATE chart, THE RATE beside it, year 0, and a company's page put back after it. **D405:** a failed company's page: the red name, no trade box, the table and ledger stopped at the failure year. **D406:** the fund's page: its grid, the PRICE chart, THE PRICE beside it, year 0, and the list of companies in it. **D407:** NPC ACTIVITY on the fund's page and the bond's, and None when nobody picked them. **D408:** the fund's company list sorts by each heading and opens largest share first. **D409:** the fund's page in a year its price splits: THE PRICE before the split, the chart adjusted; the ledger's six lines add up to Total in a year a squeeze moved the price, over seeded matches (D412) | 128 |
| `test_company_chart_width.gd` | **How wide a year is on the Company tab's charts (D264)**: one slot per year by default; a minimum holding the slots until more years pass it, kept across a new chart, and 0 going back; years filling from the left with no tooltip on an empty slot; the span being the match's length at most 20; year 1 of a ten-year match laid out for eleven years (ten for PRICE); a year keeping its width as the match goes on; a forty-year match starting at twenty-one slots and fitting all twenty-six years at year 25; the bottom line ending at the latest year's slot; `set_plot_bottom` raising the plot but never below the captions' room; on the real screen at 640 x 360, every chart's bottom line on the same pixel row as the ledger's Total underline; every chart having text axes and being whole text rows tall (D338) | 11 |
| `test_chatter_line.gd` | **A chatter line on the DESK page (D442)**: every ticker its trader traded becomes a link to its stalk, wherever it stands as a word of its own and not inside a longer word, the longer of two tickers at one place winning, markup in the words shown as written; a click asks for the stalk; and the line stands exactly as tall as a `TableText` label with the same words, on one line and wrapped | 8 |
| `test_news_effect_line.gd` | **The line saying what the year's news did (D444)**: exactly as tall and wide as the `Label` it replaced, on one line and wrapped with the longest company name; red, green and plain; a bracket shown as written. The links themselves are in `test_stalkleheads_screen.gd`, with real mouse clicks through the viewport on the name and beside it, and their markup in `test_market_readouts.gd` | 2 |
| `test_stalkleheads_dividers.gd` | **Dividers and the Industries scroll (D254)**, on the real `gameplay_screen.tscn`: both divider styles are `HSeparator` variations in the shared theme, the major brighter, neither taking the mouse; a bright rule over SHORT INTEREST and over CHATTER, a dark one between each two chatter entries and none above the first, and no rule when there is no chatter; MARKET's bright rule between its figures and INDEX, BY YEAR; INDUSTRIES' bright rule under the table and dark rules over FROM THE HEADLINES and INDUSTRY REPORT, an empty headline taking its rule with it; **only the Industries news scrolls**: the header, table and chart are in no scroll and keep their position while overflowing news is scrolled to the bottom, the bar shows when the news overflows and not when it fits, and picking another industry opens its news at the top; COMPANY's four bright rules and a dark one between each two traders | 10 |
| `test_balance_smoke.gd` | **StalkleHeads balance, smoke only** (§12.1, D144-D150, on the real pipeline since D161): 30 fixed-seed ten-year matches of the balance tool's ten strategies; the same seed replaying the same match; a strategy subset leaving the market unchanged; the bond player ending on 13,426 every time; splits, bankruptcies and bull-year rate in wide bands; no strategy winning three in four; RANDOM keeping half its cash; the best reader beating RANDOM; the sweep's lever overrides, set to the published values, reproducing the real path exactly, a moved lever moving the market, a rebuilt GROWTH row summing to 100, and the SHORT-target lever at its published value changing nothing while `slowest` moves the market; the whisper levers at their published values, personal whispers and WHISPER2 included, reproducing the game (D248); `--personal-whispers=0` changing WHISPER's play, and WHISPER and WHISPER2 differing only by their own whispers; the tool's margin model (margin-trading-study.md M0): leverage 1 playing today's matches exactly whatever the other margin numbers, a levered match reproducible from its seed, the bond bought on margin losing at 8%, a wipe-out ending at 0 with nothing still owed, and the forced sale selling the largest holding first, rounded up, back to 40%; D304: the reputation levers. Does **not** assert P4 | 37 |
| `test_margin_rules.gd` | **Trading on margin** (margin-trading-study.md M1, D266-D268, D273), on the study's own worked figures (§12 A, C, E): equity, the 50% limit, buying power and equity %; borrowing and repaying, clamped and refused; a BUY within cash never borrowing, refused over cash with the switch off exactly as TradeRules refuses it, borrowing only the shortfall with it on, refused over buying power, and never overriding another refusal; interest truncated; the call line strictly below 30% and settled at exactly 40%; an open call refusing BUY and borrowing but not SELL; selling the call amount settling it; a settled call refusing a BUY that would reopen it; the forced sale's order, ties, rounding up and surplus; wipe-out at exactly 0 and below, with the write-off; a split changing no ratio; a bankrupt holding; the rate above the bond's yield; the base game never seeing margin | 44 |
| `test_margin_year.gd` | **Margin in a StalkleHeads year** (margin-trading-study.md M2): margin on with nobody borrowing playing exactly the same match and drawing nothing more; interest at the year end and net worth subtracting what is owed; a call made below the line; a call settled in the window selling nothing; a call not settled sold for at the prices the player saw, largest first, entering that year's flow; an away player sold for the same; a wipe-out bankrupting with its sales in next year's flow; a call at the final year end; `MatchAuthority` buying on margin only when the request allows it, refusing in a call and over buying power, borrowing and repaying, and with margin off buying exactly as before; the digest giving each player only their own record; a seeded ten-year match with a borrower running to the end | 16 |
| `test_margin_screen.gd` | **Margin on screen** (margin-trading-study.md M4, D268, D274), on the real playing screen: StalkleHeads with Loans on getting a margin account and no loans, with Loans off neither, the base game keeping its loans, the setup giving the same settings twice; the bottom bar's MARGIN, interest and the call on the reminder line; the side panel's BUYING POWER, MARGIN OWED, EQUITY % and MARGIN CALL in `Danger`; owing, its lines in order CASH, STALKS, MARGIN OWED, NET, EQUITY %, BUYING POWER, the sum adding up (D343); the dialog with nothing owed, owing (the cushion), at the limit and in a call (no BORROW, "Sell ..."); borrowing and repaying from it; with the switch off a BUY over cash grayed and refused, never asking; on, the first borrowing BUY asking with its exact text, Go back borrowing nothing, confirming borrowing only the shortfall, Don't show again kept and ending the question; a BUY within cash never asking; the quantity hint showing what cash buys, and what buying power buys only where cash buys none with the switch on; the switch off on a new screen; BUY in a call refused with its reason; READY in a call asking with its exact text, Ready anyway going ahead, Go back opening the dialog; the year in review's YOUR MARGIN ACCOUNT after a forced sale and not in a quiet year; the public MARGIN CALLS section above it, in two lines on the Market tab, and not in a quiet or interest-only year (D339); interest in the year's summary; the board and the dialog in a call fitting 640 x 360; Settings turning the question back on | 55 |
| `test_content_problems.gd` | **Mistakes in news and chat lines (D439, D440)**, through the real `Main`: the match starts without the line and lists it over the match, and over the lobby when hosting; nothing shown when nothing is wrong or in the base game; a long list scrolling with Close in view | 5 |
| `test_margin_dialogs_fit.gd` | **The margin dialogs at their fullest** (D376-D378): each dialog in a 640 x 360 holder with every company in it, staying in the picture with its buttons in view and scrolling its list when the list is too long; shortened figures and their hovers; see "The table kit, the side panel's width and the bars" below | 17 |
| `test_loan_rules.gd` | Annuity arithmetic, eligibility, the full ten-payment schedule, penalties and default, overpayment, one-loan-per-game, pipeline integration | 45 |
| `test_marquee_label.gd` | The scrolling name label: overflow detection against the real font, the full name on hover, a click passing through to the row underneath (D103), scrolling on hover, character-by-character stepping, a two-second hold on the end of the name before going back (D175), reset on leave | 12 |
| `test_content_library.gd` | The shipped content loads and validates clean, stat blocks match the documented table, 45/45 pools, deterministic order, a full match played from real content, and every validator rule rejecting bad content, including each broken transition-matrix row. D353: a file that is not a stalk reported, and still reported after validating again | 32 |
| `test_local_session.gd` | Session start-up, seed recording, trading and its rejections, pre-checks agreeing with enforcement, ready-up and year advance, a two-player wait, a full match, loans through the session | 27 |
| `test_gameplay_screen.gd` | **Scene tests** driving the real screen: rows built, header figures, buying and selling through actual controls, live validation disabling the Buy button, bankrupt presentation, event and year-summary display, header/row column alignment, ellipsis on long names, the UI matching a headless run of the same seed, a clipped description ending with the "... MORE" marker in its own text, on the last line shown, with the line still fitting and no button beside it (D107a), a click on a stalk row, or on its name, opening that company's details and a click on the header opening nothing (D103), and a scroll bar wide enough to see and lighter than its track (D173) that shows only when its list overflows, with every list reserving its width (D174) except the containers in four scenes left at the default mode, whose case is not decided yet and which the test lists by name, the bottom bar's message and both buttons sharing the bar's middle with and without a loan, the messages running up to the ready button, and the event strip stepping a line at a time with "... MORE" in one column and every word shown (D175). D336: a purchase listed in the rankings tooltip at once, with no share count | 68 |
| `test_state_sync.gd` | What crosses the wire, which as of 2026-11-18 is the whole match (D105): a rival's cash, holdings and loan schedule all arriving, every player being sent the identical snapshot — the property host migration rests on — the random stream's position traveling, snapshot and `YearResult` round trips, mismatched content being reported, and a walk of the whole payload asserting nothing in it is an object; the margin account and call flag round-tripping, absent when nothing is owed, a stale account cleared; the margin setting arriving and turning off when absent; a year's margin record, sales and all, round-tripping as plain values | 33 |
| `test_main_migration.gd` | **The orchestration**, driven end to end without Steam: the host leaving being noticed, Steam not having decided yet, Steam still naming the leaver, being made the owner and standing down a turn before hosting, following somebody else and retrying, giving up after twenty seconds, the dying connection not canceling the migration, and a taken-over lobby being advertised again, keeping its name, and being hidden instead when a match was under way; **a handover during the result screen** - a finished match still being carried over rather than re-hosted as a lobby, the player staying on the standings, the lobby being marked finished rather than advertised; all three branches of `_show_the_screen_for`, including the one nothing can reach by playing yet; the result screen not offering Play again in a networked match; an open confirmation being withdrawn by a screen swap, and a rematch that starts without you leaving you on the standings with its way in closed (D122, D123, D124); **D323, over real ENet on loopback:** a client settling in behind the new host, back on the board of the same match with its messages, and a new host keeping the music deck and the messages it held as a client; **D337, the migration notice:** "Migrating to new host..." when the host leaves and while Steam has not decided or still names the leaver, "<name> will now host. Migrating..." for somebody else and on the new host's own screen, a new owner with no seat keeping the first sentence, the notice drawn over the board, and it clearing on hosting, on giving up, on a transport that will not open and on reconnecting over real ENet | 43 |
| `test_away_players.gd` | **What the match does to a player who is not there** (D110): the year gate skipping them while still waiting for everybody present, a deserted match refusing to resolve years at all, dividends paid, splits doubling their shares, a bankruptcy wiping them out, net worth recomputed, every year away counting as a missed loan payment through the 10% and 15% penalties to seizure on the third, their place in the rankings kept, a match won while absent and a lead lost while absent, a lone survivor refused a yeehaw nobody could give, and the flag crossing the wire | 20 |
| `test_main_rejoin.gd` | **The orchestration of REJOIN GAME**, driven without Steam (D111): the lobby being remembered on the way to the board but not for a solo game, the newest match overwriting the last, the match ending forgetting it, the button offered only when there is something to rejoin and sitting opposite QUIT TO DESKTOP, the remembered lobby being asked for, a client built rather than a host, the screen not swapping until the welcome lands and then showing the board, a match that changed hands being rejoined through its new host, Steam's refusal and the host's refusal each reaching the title screen as a sentence, a refused rejoin keeping the record, the handlers coming off once it has landed, and going back to the title screen canceling one in flight. Then **whether the remembered game is still on** (D115): Steam being asked about the lobby before anything is offered, a lobby still playing being offered, one that no longer exists and one whose match is over both being forgotten, Steam's silence hiding the button without forgetting, Steam being closed asking nothing, an answer about another lobby being ignored, the question being re-asked on the timer and only on the title screen, the button going away when the match ends out there and coming back when Steam answers again, leaving a lobby you were the last one in forgetting it while leaving one others are still in keeps it, and the host - and only the host - marking the lobby finished | 38 |
| `test_lobby_migration.gd` | Who takes over a lobby when its host leaves, with no Steam in it: waiting while Steam has not decided, the departed host's id not being mistaken for a new owner, becoming the host, joining the new one, giving up after twenty seconds, and a late answer still being acted on; the new host's display name read from the match by Steam id, and none for an owner not in it, no owner or no state (D337) | 12 |
| `test_host_migration.gd` | Continuing a match on a new host: the year, prices and **every** player's position surviving the handover, the departed host staying in the match marked away, everybody else starting away so the year gate cannot hang while they reconnect, the random stream being picked up rather than restarted, and reclaiming a seat — matched by Steam ID, refused without Steam, refused for a seat already being played, landing them back on the position the match built for them, keeping the player's place in the roster order, and what `why_not_rejoin` decides - a seat-holder let back into a **finished** match, which amends D111, and the two sentences a stranger gets depending on whether that match is running or over (D122) | 28 |
| `test_networked_session.gd` | **Networked tests** with a real host and client in one process: joining and seating, yeehaw in both directions, every player hearing the yeehaw clip the host picked and the pick leaving the match's random numbers alone (D333), a refused self-yeehaw, a client's buy applied by the host, an unaffordable and a nonsense request refused, a refusal reaching only the asker, the client's own guard refusing to act as another player, a client ending up holding the host's whole match and a raw buy RPC from it landing on its own player, never a rival's (raw requests from a peer with no seat are `test_host_refuses_raw_requests.gd`), the all-ready gate, both sides agreeing on every price after a year, the disconnect behavior including the deadlock it used to cause and a dropped player now staying in the match marked away (D110), and **the whole reclaim over a real socket** - a returning Steam account seated back on its own slot with the position the match kept for it, the away flag cleared, a stranger's account refused the waiting seat, and the reclaiming client being told the match is under way (D116) and **remembering it** so a later migration can tell a lobby from a match, which a client in a lobby does not (D122). D349: a player who joins after somebody left the lobby gets the lowest free id, not a taken one, and his Ready is his own; a 160,000-character name is cleaned in well under a second. D351: a client from another build, or from before the version check, refused at once with the reason and not seated; one from this build seated; the fingerprint changing with an added RPC or a changed argument type; only a hello read as one, and an oversized packet not read | 66 |
| `test_lobby_screen.gd` | **Scene tests** for the title screen (Create Game and Join Game; one settings panel serving all three ways to start a game; a joiner offered none of them; the lobby's invite button and invite-only games; the host naming the match, that name heading the lobby on both machines, and an online game taking its player names from Steam rather than from the title screen) and the lobby over a live host session: the player list, who you are and who is hosting, arrivals and departures, ready-up both ways, Start being the host's alone, the all-ready gate and the host's kick that escapes it, that the host has no ready button because Start is their readiness, and `Main` opening a lobby, reporting a busy port and carrying on into the match; and the volume slider neither previewing until it is let go nor leaving a clip sounding into the next drag, both reported from play | 70 |
| `test_client_board.gd` | The client's path from lobby to board, which nothing covered before two windows were played for real: the board building and filling for a `ClientSession`, a swapped-out lobby or board ignoring the signals that follow it, a live one still updating, a removed player returned to the menu with the reason, the board visibly acknowledging a Ready press — readying, un-readying, naming who it waits for, and showing another player's dot — and the host going away mid-match, which leaves the board reporting it and `Main` listening. D336: across the wire, the client's rankings tooltip on the host's row listing what the host bought, with no share count. D349: a half-typed SELL quantity surviving another player's trade, the HOLDINGS row kept rather than rebuilt, and your own trade still clearing it | 37 |
| `test_display_settings.gd` | The resolution list as arithmetic over a monitor size handed in as a number: every offer being exactly 16:9, a monitor offered only what it can show, a 16:10 and an odd laptop panel both resolving to the tallest 16:9 that fits, a saved size too big for a replaced monitor being reduced, and the layout scale as a whole-number enlargement, rounded down and decided by the shorter side | 17 |
| `test_confirm_panel.gd` | The yes/no overlay and its revert countdown: starting at the number given, stopped by an answer, cleared when the panel is reused for a plain question, visible in the message, and — the one that matters — nobody answering counting as no | 6 |
| `test_glossary_links.gd` | **The help cursor on glossary terms** (D416, D423): a linked tooltip giving its term, wrapped or not, with "Click to sort." after it or not, and other text giving none; every linked term being a heading in the glossary; the real Exchange headings being linked; sortable headings, the Exchange's and the kit's, showing the plain cursor and not the hand; the pointer reading the control it is over, or a parent's tooltip as Godot does; a term's control getting the help cursor and its own cursor back afterwards, a freed control not breaking the next; asking for a term opening the glossary at it in a match and doing nothing outside one; the page opening with the term as its first line, and at its top for a term it lacks. **Not covered:** which control a real pointer is over, and so the right-click itself; manual-testing.md section CR | 21 |
| `test_row_hover.gd` | **Clickable rows lighting under the mouse** (D424): a kit line lighting and going back, to its stripe if it had one; a selected line staying as it is; a line that takes no click not lighting; a line redrawn under the mouse staying lit; a plain row lighting; a clickable row showing the plain cursor while a link cell keeps the hand; an Exchange industry line lighting whole and the heading line not; every hover style having its rest style's padding; a YOUR STALKS line lighting over its symbol and the base game's holdings row not (D425); the pointing hand being set in no file but the table kit; every hover style being the selected line's band, and a music track lighting (D427). The event box lighting is in `test_stalkleheads_screen.gd`. The Exchange company row, lit only over its symbol and name, is in `test_stalkleheads_screen.gd`. **Not covered:** a real mouse; manual-testing.md section CS | 16 |
| `test_pause_menu.gd` | Escape during a match opening the pause overlay rather than offering to end the game, leaving still asking first, the overlay not surviving a screen change, its volume slider applying without a preview clip, both quit buttons being present and wired, and **quitting to desktop mid-match asking first** (D117) - the question raised, its yes wired to `quit_to_desktop`, saying no leaving the match untouched, the two confirmations not sharing a panel, the pause menu getting out of the way, and the title screen still asking nothing; and the **glossary page** (D415): its button swapping it in, every term listed with a definition and a game line, the line saying what a stalk is, BACK and Escape going back to the buttons, and it opening at its top each time | 24 |
| `test_title_screen_shape.gd` | The rebuilt title screen: the card being the same size on every tab and the heading and quit button not moving, no address form anywhere on it, the development overlay hosting and joining, the lobby list's search filtering and not sticking across a refresh, the pause menu showing the same settings panel as the title screen, and the layout corrections from play: a start button narrower than the panel and over to the right, a quit button clear of the panel, a confirmation that carries the theme wherever it is parented, and the development overlay being on a canvas layer above the game rather than inside a container that swallowed its clicks, and the settings column starting at the same place on both tabs, where the first two tabs meet (D173) | 21 |
| `test_lobby_row.gd` | What a browser row tells a joiner before they commit: the year limit, "Start" and the starting cash, and "Loans" / "No loans", or "Margin" / "No margin" for a StalkleHeads lobby (D339), each one omitted rather than guessed when the lobby did not publish it, and a full game offering no join button. D351: a lobby from another build, or one that published no fingerprint, saying "Different version" first with no join button; one from this build joinable | 18 |
| `test_margin_announcement_text.gd` | The words of the year in review's public MARGIN CALLS section (D339): a call's equity and amount, a wipe-out reading "bankrupt" and never also a call, a forced sale's lines and total before a call, interest alone announcing nothing, players in seat order | 5 |
| `test_margin_announcements_wire.gd` | Over real loopback ENet, a client sees another player's margin call, then that player's forced sale, then their wipe-out, in its own year in review, with no YOUR MARGIN ACCOUNT of its own (D339) | 1 |
| `test_release_files.gd` | **What a release carries besides the game** (D445): the license file matching the engine and plugin in use, a version Windows accepts, and the title screen showing it |
| `test_rematch.gd` | **Playing again with the same people**, over a real socket: a rematch only being offerable once the match is over, offering reopening the lobby at year 0 with a new seed and the same settings, a second offer doing nothing, the host seated with its own name and Steam ID and the host marker moving, a client being told an offer is live, taking a seat and keeping the name and **Steam account** it played under, both ends able to resolve a year and apply a buy immediately afterwards, everybody starting level with no holdings or loan, the year-by-year not carrying over, a player who never joins being left out and not holding Start up, that player being told it started without them, and the asking — recorded once however often it is sent, gating nothing, forgotten when an offer goes out, and withdrawn when the asker leaves; and the result screen saying both halves of it in words — the host told who asked, a client told the host has restarted the lobby, and the final board carrying the same line without losing the one saying the match has ended (D124) | 22 |
| `test_stalkleheads_rematch.gd` | **A StalkleHeads rematch** (D323), over a real socket after a margin match: a fresh market and a fresh NPC desk equal to a match built from scratch on the rematch's seed, year 1's draws made again on the new seed, and every margin account cleared on the host and the client | 4 |
| `test_host_refuses_raw_requests.gd` | **The host refuses what the client would never send** (D323, audit G1/G2): buy, buy on margin, sell, loan, payment, margin borrow and repay, ready, yeehaw ask and give, message, and rematch ask and want, sent raw from a connected peer with no seat, all refused with the match unchanged; a seated player's raw negative or zero margin borrow refused; a rematch seating neither a stranger nor the same peer twice | 15 |
| `test_panel_sizes.gd` | **Panels that must not change size under the player**: the result card the same height on either tab and for two players or ten, the lobby card the same for one player or ten and for a one-line or a two-line status, both fitting the 640 x 360 picture the game is drawn into, the roster window not resizing whoever is in it, and the lobby lining up with the title screen at both ends (D125), and the title screen not moving when it shows, wraps or clears a message, or when the player changes tab, and the message landing clear of the column and on screen whether it wraps or not, every screen laid out at the 640x360 the game is actually drawn at, the supporter screen included (D126) | 16 |
| `test_final_board.gd` | Looking at the board after the match: the result screen offering it, the board rebuilt from the session the match actually ended in rather than a fresh one, the bottom bar becoming the way back, that same button still readying up during a real match, going back and forth repeatedly, asking for a board when there is no match, and Play again surviving in a solo game where it is the only place it works (D122) | 8 |
| `test_one_more_turn.gd` | **Just one more turn** (D308): playing on refused before the end and the second time; a continued match never ending again, its length unchanged, the years before identical and the same seed playing on the same way, in both modes; StalkleHeads keeping next year's draws; `game_over` once; money exact below the ceiling and saturating at it; the screens and pause menu through `Main`; see "Just one more turn" below | 19 |
| `test_one_more_turn_networked.gd` | **Playing a networked match on** (D332), over a real socket after a match played to its end: only the host can, the client told without being moved, five continued years identical on both machines in both modes, no second `game_over`, the real winner kept, a client still reading the results holding the year, a leaver kept as an away seat and not waited for, a host alone playing on, Request to Play On naming the client once and deciding nothing, raw asks dropped after the host decided either way, a rematch and playing on ruling each other out, a promoted client never ending the match; the host's and client's result screens, the final board and `Main` with the owner's words | 24 |
| `test_holding_hover.gd` | **The year's move on a held stalk** (D310, D314): the move from the latest year's prices, a split year compared by holding, the hover text, both modes' holding rows carrying it, and its color by sign; what was paid each and the gain under it (D458); see "Holdings hover" below | 10 |
| `test_performance_rules.gd` | **What stalks cost and made** (D458): the worked example of game-rules.md §17, rounding, splits, bankruptcies, loan defaults, margin sales and wipe-outs, the year's change; and, through seeded matches of random trading in both games, that the totals equal net worth less starting cash plus what borrowing cost | 13 |
| `test_performance_tab.gd` | **The PERFORMANCE tab** (D458), on the real screen: the readouts (the market's return, weights, Largest, Best and Worst), the lines and their order, both tables' totals agreeing, sorting, a line opening its company, the charts' figures and a bar's hover, interest only after borrowing, headings over figures, and the largest money there can be shortened, not cut off. *Not* covered: a real mouse click | 19 |
| `test_ranking_holdings.gd` | **What a player owns, in the rankings tooltip (D336)**: base game full names in board order, one per line; StalkleHeads tickers alphabetically on one line, real tickers from the shipped content; one share enough; nothing owned and selling out reading "None"; each player their own list; BERRY BONDS never listed, holding only it reading as nothing, and the `investors_are_anonymous` flag deciding rather than the id; no share count in either mode; the row putting the list under the name and tags, the net worth giving the same tooltip and catching the mouse, a long name wrapping at `TermTips.MAX_CHARS` without losing words, and a caller passing no list getting the name alone | 16 |
| `test_steam_identity.gd` | Everything around the Steam calls without making any: a player's Steam id surviving the snapshot and deliberately not being redacted, a lobby row taking the portrait that is its own and refusing one that is not, a player with no account never showing a blank, the supporter thank-you appearing only when it is earned, and every Steam-shaped question answering no when Steam is absent | 11 |
| `test_splash_screen.gd` | The studio logo: that it ends, that it ends only once however many times it is told to, that a key or a mouse click gets rid of it while a key release does not, that it times out on its own, that a headless run never shows one, that it hands over to the menu, and that the fade takes the time its constants say - added after a timing change appeared to do nothing | 10 |
| `test_audio_service.gd` | Sound, checked without listening: a mood being **two** clips layered rather than one, a bankruptcy being glass **and** a scream, the screams taking turns, every clip within 1 dB of the volume preview's loudness (D221, reported from play as painfully loud), a yeehaw being one clip, four yeehaws each played by its own pick, a pick outside the pool wrapping round it, the session's random pick reaching all four (D333), six voices surviving a year and a yeehaw landing together, volume round-tripping with zero meaning silence rather than quiet, the volume preview having a voice of its own so a second one replaces the first instead of echoing over it, and the SFX bus existing at all — without which every volume assertion would agree with itself and mean nothing | 19 |
| `test_user_settings.gd` | Preferences kept between runs: the default volume (50, half) on a first run, a volume round trip, silence staying silent, a hand-edited nonsense value clamped, a corrupt file reading as a first run rather than crashing, and the title screen remembering **nothing** — the guard on a convenience that was added and then removed the same day. D352: a hand-typed `"false"` or `"50"` read as meant, a value of the wrong type costing only that setting, a rejoin record of the wrong type reading as no record, the checked reads themselves, and Jiggle Physics off by default, kept with its strength, a nonsense strength clamped (D433), and Colorblind Mode off by default and kept (D456) | 24 |
| `test_achievement_rules.gd` | What a match earns, decided without Steam: the all-in and diversified thresholds and their near-misses, borrowing and settling, a split or bankruptcy judged from the holdings **before** the year (a bankrupt stalk's shares are zeroed, so the current state would never award it), winning and losing being exclusive, the net-worth targets including the starting-cash guard that stops one being bought, doubling and halving, long-match ids, the lifetime ladders awarding every rung reached, and that every id these rules can award is in the catalog | 28 |
| `test_achievements.gd` | The achievement catalog: 25 distinct ids, none differing only by case (the bug the original shipped), none padded, the win achievement keeping the spelling that actually fired, and a rematch forgetting the position the previous match ended on before judging its own first year (D124) | 11 |
| `test_conventions.gd` | Readability rules checked by machine rather than memory: no inline function connected to a signal, no signal connected to another signal's `emit`, no conditional expression split across lines, no leftover placeholder in `src/` **or in `docs/`**, no stray `print`, no exported Packed array defaulting to `[]` (D257), every tooltip wrapped (D309); and since D322 four CLAUDE.md rules that had no check: `src/sim` touches no node, no draw from the global random generator, every `@rpc` states its three modes, no node path from `/root`. Every rule is a named predicate, and one test feeds each a line that breaks it and one that keeps it, so a rule that can never match goes red; every lettered section of manual-testing.md in its table of contents; the table-kit rules of D371 and D380; only its five keepers read the fund's stored level (D410, D411); money is dollars in `src/` comments and text, never any other unit's name (D388) | 23 |
| `test_list_order.gd` | **The table kit's pure parts** (D371): `ListOrder`, `TableSort` and the short number forms, no scene; a missing figure last either way, ties kept in order, a heading clicked again reversing; see "The table kit, the side panel's width and the bars" below | 12 |
| `test_table_layout.gd` | **The StalkleHeads tables and panels, measured** (D371): the real screen laid out at 640 x 360 with ordinary and with the largest figures, positions read back; the side panel's width, headings over their lines, figures shortened, sorting, the bars; see "The table kit, the side panel's width and the bars" below | 32 |
| `test_look_lock.gd` | **The look lock** (D390, D402, D404): every StalkleHeads tab, side panel page, the NEWS panel and the base game's board compared with `tests/fixtures/look_lock.txt`, read from two matches on the lock's own fixed content; see "The table kit, the side panel's width and the bars" below | 1 |
| `test_steam_transport.gd` | The Steam transport and the online games list **without touching Steam**: that the transport satisfies the `Transport` contract, refuses a missing lobby or host, offers invites rather than a port, and that the browser renders a list, an empty list, a full lobby and a failure, and the decoding of Steam lobby departures (left, dropped, kicked, and an arrival not being one), Steam's join refusals turned into sentences, and the `+connect_lobby` parse an invite from a closed game arrives as; and that advertising, hiding and shutting down a lobby are each a harmless no-op without Steam, which is all of D106 the suite can reach | 34 |
| `test_transport.gd` | The transport seam Phase 6 rests on: a host and a client built on a transport that is deliberately not ENet, failures surfacing to the caller, and the lobby's joining hint coming from below rather than being branched on, and the LAN address ranking pinned against a real multi-adapter machine, and failures reaching the screen as sentences rather than bare error codes — including that ENet reports a taken port as ERR_CANT_CREATE, which is what the obvious mapping got wrong, and that a valid address with nothing listening on it opens anyway, so the only client-side failure to report is a mistyped address | 21 |
| `test_launch_args.gd` | The `--host` / `--join` development flags: `--host`, `--join`, `--port`, `--name`, `--seed` and `--game` and their defaults (`--ready` and `--autostart` have no test), nonsense values ignored rather than breaking the launch, Godot's own arguments passing through untouched, and `Main` going straight into a lobby or falling back to the menu with a reason | 23 |
| `test_screens.gd` | **Scene tests** for the title screen (ranges, defaults, seed handling, and every way to start a game offered across the top), the screen host (one screen at a time, session ownership, play-again), the result screen, the loan panel (borrowing, paying the minimum, the escalating warnings, and that a player may still ready up with a payment due), the minimum payment shown under the loan button, the bottom bar holding one height through a whole match, Escape as the way out, and the title screen's settings reaching a Steam match, and that the board actually asks for its sounds, and the result screen's year-by-year tab — a row per year including the eleventh settling one, a quiet year still saying something ("A quiet year..."), and a solo winner told they *win* rather than that they *wins*. D336: the game-over rankings tooltip saying what each player finished owning, with no share count. D451: the line under the verdict, from the win pool for a winner (a tie you share included) and the loss pool otherwise, the original's two lines first in each pool, the same line every time the screen is built, and no line for a viewer not in the match | 73 |
| `test_npc_desk.gd` | **The StalkleHeads NPC desk (S4)**: item by item in "StalkleHeads NPC desk" below; **D323:** the SHORT trader in a squeeze (cover roll with and without a target, rounding up, full cover once the fuel is gone, an unsqueezed short untouched, HELD once the squeeze ends), a short cut to size (COVERED) and a long trader's SOLD, with exact figures | 58 |
| `test_drawn_chart.gd` | **Drawn charts (D188)**: `ChartGeometry`'s placing and `DrawnChart`'s tooltip, message and split adjustment; text axes (D338): the gap after the values, snapping to whole rows, the rows, the `-` run; see "StalkleHeads on screen" below | 17 |
| `test_messages.gd` | **Private messages** (D192-D196): the sanitiser, rate limit, relay rules, the book, the ALL PLAYERS room, blocking, the send path, the tab, the bar over a chat (D275), the message box (D276) and Steam portraits in the bar (D277), the traders' robot (D278) and chat rooms on screen (D281-D284); see "Private messages" below. D354: a new message adding one line and keeping the rest, a full conversation dropping its oldest line and keeping the rest, and a gap, new names or an emptied chat drawn again correctly | 150 |
| `test_chat_rooms.gd` | **Chat rooms on the host** (D279), no network: creating, the name's cleaning and length, inviting, removing, leaving and the hand-over in join order, the room ending with its last member, the 10-run and 20-per-match limits (D286), leaving freeing a place under the owned limit, the room-change limit, desk traders refused, the relay rule for a message to a room, putting a room back after a migration (D280), and the book's copy of rooms: filing, dropping, forgetting, event lines | 54 |
| `test_chat_rooms_wire.gd` | **Chat rooms over ENet** (D280), three players: a room and its messages reach members only; a non-member, a non-creator and a client handed a request get nowhere, even straight through the RPC; overlong ids refused; removing, inviting and the creator's hand-over told to every member; the room-change limit; a client ignoring a room it is not in; a returning player gets their rooms back; members putting rooms back on a new host, the creator's copy kept and a plain member's refused | 19 |
| `test_avatar_cache.gd` | **The shared Steam portrait cache** (D277): nothing asked for id 0 or without Steam, one ask per account, an arrival kept and told once | 5 |
| `test_messages_wire.gd` | Private messages over ENet: delivery both ways, the sender's own copy, notes staying local, the hostile cases sent straight through the RPC, the room and blocking with three players | 19 |
| `test_soundtrack_catalog.gd` | **The soundtrack catalog** (D287): committed, a length for every track, file names without the album prefix, unique and in order, the default order last track first, paths, `m:ss`; and the catalog against the folder, *pending* in a checkout without the music (every worktree); every track's measured loudness, and its gain bringing it to the effects' level, never boosting (D294) | 15 |
| `test_music_audio.gd` | **The music's sound and setting** (D288): the Music bus, the volume saved, clamped and kept apart from the effect volume and every other setting, mute on the bus and never saved, `follow_music` loading, pausing, replacing and letting go of a track, a missing file playing nothing, the Settings panel's Music row reading, writing and agreeing in both copies, no sample played; missing SFX and Music buses rebuilt with the meter and equalizer, and the sliders working again; buses that loaded left alone; a track played at its gain (D294) | 22 |
| `test_music_deck.gd` | **The music player's rules** (D289), no sound or network: the reversed start, play/pause/stop and the clock, select, NEXT and BACK (the 3-second rule, the loop, paused and stopped), a track ending, shuffle's rounds and its own generator, moves, and a client's mirror taking the host's state and order | 40 |
| `test_music_wire.gd` | **The music player over ENet** (D290): a client's PLAY and the host's controls reach both machines; skip and shared shuffle; the client told the host's position; an unknown track, a nonsense control and an overlong id refused; a client's move shown at once and landing, a refused one snapping back, two at once both landing; an arrival and a REJOIN GAME handed the order and the music where it is; the host ending a track for everybody and a client never advancing; a solo game; a new host carrying on from its copy | 16 |
| `test_music_tab.gd` | **The MUSIC tab** (D291), a solo match: the symbols' pixels, each one its sprite and nothing added, the left step arrow PLAY mirrored, the list's paused mark 8 high (D431); the track list's two marks as their sprites on whole pixels (D430, D432); no test names a pixel of the owner's art; the button after MESSAGES; its icon in every state; a click on the icon muting without opening the tab and on the caption not muting; the icon and MUTE one state; the side panel open; the list last first with whole names; the current track's symbol; long names scrolling on hover in the list and above the controls; double-click playing, one click not; drops above and below and onto its own place; the drop line; the transport, shuffle, the position, the volume slider as the saved setting; an empty soundtrack; the list scrolling to a new track; Main showing every match muted, the speakers following the deck and the title screen silent; the deck row (D295): symbols with tooltips, the lit button following play, pause and stop, shuffle gray off and green on, the progress bar following the track and ignoring the mouse, the speaker crossed out and the slider dimmed while muted, the new icon shapes, the green slider from the theme; the speaker outlined bright green while muted; the LENGTH heading ending where the times end, bar hidden or showing (D331) | 39 |
| `test_music_meter.gd` | **The level meter** (D292): sixteen bands rising in even steps of pitch; heights from full scale to the floor; a bar jumping up and falling at its rate; the peak holding then falling; silence coming to rest; bad input; the analyzer on the Music bus; silence with nothing playing; the meter in the tab. *Not* the bars following real music, which needs an audio device; the scale measured from the soundtrack, its loudest moment at 90% (D295); the colors climbing green, yellow, orange, red | 18 |
| `test_music_equalizer.gd` | **The equalizer** (D293): ten whole gains in range from anything; the presets, Flat first and as the reset; recognizing a preset; the drawn bands' top, bottom and inverse; the effect before the meter on the bus; ON and the gains reaching the effect and the file; OFF keeping the gains; a drag heard but saved only on release; a hand-edited file cleaned; the widget's ON, presets and bands. *Not* whether a change is audible | 22 |
| `test_music_lofi.gd` | **LO-FI** (D296, D297): the steps, cleanest first, stopping at the ends; only settings below clean crushing; bad and retired values cleaned; the crusher's exact output - clean passes through, bits round to the nearest step, the rate holds one frame in four at 11 of 44 kHz, no seam between batches, the input untouched; crushing plays through a generator at the right position, clean settings play the file, on and off mid-track swap streams in place, stop forgets it; no old LO-FI effects on the bus; saved and restored; the widget's readouts, yellow while crushing, one click to 8 bits and to 11 kHz, arrows disabled at their ends; and nothing on the MUSIC tab changing size or place at any bits, rate, on or off (D457). *Not* how it sounds, nor a slow frame | 26 |
| `test_crt_overlay.gd` | The CRT effect around the shader: built, switched on and off, the saved state, the Settings tick box, surviving a screen change; and "Jiggle Physics" (D433): a click or a scroll starts a wobble and a key does not, the jiggle material on for the wobble and off after it, riding on the CRT material when that is on, the filter never changed, off stopping a wobble at once, the strength reaching the shader, the saved state, the Settings box, the slider greyed while unticked and saved; what sways (D434): a clicked control, nothing for an empty spot or a whole panel, the whole list for a scroll, the rect and age reaching the shader, the game handing over its viewport; which neighbors join in (D435): nearest first, weaker and later with distance, a row whole but the clicked row by its parts, nothing hidden, covered or scrolled out of sight, still moving during a drag, and the click's own position used; each effect drawn for one frame at launch (D436, D437); "Colorblind Mode" (D456): straight on the picture by itself, read by the CRT effect and the wobble when they draw, nothing extra built while it is off, the wobble handing back to it, the saved state, the Settings box. *Not* the wobble itself; see "The CRT effect" below | 48 |
| `test_colorblind_colors.gd` | The colors "Colorblind Mode" swaps (D456): every red in `Palette` listed and nothing else, each with its own magenta, no other palette color close enough to be taken for a red, dimmed or not, every dimming panel's brightness listed, the shader's arrays the same length as the lists. *Not* the picture | 6 |
| `test_stage.gd` | The display path: drawn at 640x360, whole-number enlargement, every rung of the ladder, letterboxing, and the stretch, subwindow and filtering properties; see "The display path" below | 12 |

Counts above are read from a suite run, not estimated. If you add tests, re-run and
update them — a stale number here is a small lie that erodes trust in the rest.

The loan schedule test is worth knowing about: it asserts the whole ten-year
amortization **year by year** against the reference trace in
[game-rules.md §9.2.1](game-rules.md) — payment due and resulting balance for each
year, the exact total paid, and that it lands on zero. That table caught a real
transcription error during Phase 2, which is the point of pinning a schedule rather
than spot-checking a couple of figures.

Two tests in `test_content_library.gd` are worth knowing about:

- **The stat-block cross-check** compares the `.tres` files on disk against the table
  encoded by hand in `StalksFixture`. That duplication is deliberate: it means a bad
  edit to a `.tres`, or a mistake in the importer that produced them, fails a test
  instead of quietly changing how the game plays.
- **The validator tests work by breaking a good stalk one way at a time**, so each
  one proves a specific check actually fires rather than relying on the real content
  happening to be correct.

### The golden history: one hash that guards the base game

`test_golden_history.gd` is a different kind of test from everything else in the
suite. It does not state what a rule should do. It records what the whole base
game **did** in one seeded 99-year match and fails if any of it changes. It was
written in StalkleHeads phase S0, before any StalkleHeads code, so that phase S3
(which moves loans, net worth, standings and the game-end check out of
`YearResolver`) can prove the move changed nothing. See
[stalkleheads-design.md §12.1](stalkleheads-design.md) and [D127](decisions.md).

**A failure means a base-game outcome moved.** It does not say which one. Every run
writes the full record to `user://golden_history_record.txt` (the failure message
gives the real path on that machine). To find the change, run the test at the last
commit where it passed, copy that file aside, run it again on the current code,
and diff the two: the first differing line is the first year and the first value
that moved.

**Only update the hash for a deliberate rule change**, and record it in
`decisions.md` when you do. The header of the test says the same thing. Rewording
display text (mood labels, event flavor, stalk names) does not affect the record;
changing a stalk's numbers or an event's price change does, because those are
rules of the game.

**It was shown to bite** when written: flipping split rounding from up to down, and
separately adding 1 to one player's net worth in year 50 only, each changed the
hash. Both were reverted.

### StalkleHeads fundamentals: what is covered and what is not

Phase S1 of [stalkleheads-design.md](stalkleheads-design.md) added the four
`test_regime_rules.gd`, `test_company_fundamentals.gd`, `test_price_ledger.gd` and
`test_company_content.gd` files above. Three things about them are worth knowing.

**Odds are enumerated, not sampled.** `RegimeRules.regime_for_roll` is a plain
function of a roll from 1 to 100, so `RegimeRules.odds` tries all hundred and the
tests assert exact percentages. Only one test samples, to check that `roll_next`
really follows those odds.

**Draw counts are checked against a twin.** A test seeds two generators the same,
runs the code under test on one and makes the documented calls by hand on the
other, then compares their `state`. It compares calls rather than counting state
steps because one `randi_range` call can take more than one step (D131).

**The ledger test uses its own loop.** `test_price_ledger.gd` was written in S1,
before the pipeline existed, and calls the pieces in §4's order itself with a random
event and random net shares standing in for market news and the desk. It still does,
as a check of the ledger on synthetic inputs. The real pipeline's ledgers, with the
real desk and market news, are checked in `test_earnings_year_resolver.gd`.

### StalkleHeads year: what S3 covers and what it does not

`test_earnings_year_resolver.gd` covers the pipeline item by item (the table above).
Three things about it are worth knowing.

- **Tests that need a market news line hand the match their own**
  (`StalksFixture.news_with_market`, D209), and the rest hand it none, so no
  shipped market news line can move their market and adding news never changes
  them.
- **A company is sent bankrupt by wiping out its earnings** (`_doom`), not by setting
  its price, because the pipeline recomputes the price from earnings.
- **The no-circularity test is two tests.** One checks that every company was valued
  on the sentiment carried in. The other flips last year's mood label in a run with
  no events and checks that no price changes.

**Covered since, elsewhere:** players' trades reaching flow and the mode flag
(S5, `test_game_mode.gd`); the wire, migration and rejoin (S6, `test_wire.gd`);
the screen (S7, `test_stalkleheads_screen.gd`); market and industry news
(S8, here). **Not covered yet:** a second loan being offered on screen. The "every money figure that
leaves the sim is an `int`" check is answered by static typing: every money field on
`EarningsYearResult`, `StalkYearChange` and `StalkState` is declared `int`.

**The multiple-loans toggle** (D159) is covered in `test_loan_rules.gd` (off by
default; a settled loan frees the slot; still one at a time; nothing changes with
loans off) and `test_state_sync.gd` (it travels in the snapshot).

### StalkleHeads NPC desk: what S4 covers and what it does not

`test_npc_desk.gd` covers phase S4 item by item, every test seeded.

| Item | What is asserted |
|---|---|
| The content | 24 traders, three per strategy, sorted by id; every name is its placeholder `A. Value` to `C. Short` and every chatter line its placeholder `Bought {bought}` and so on (D255, D258); a switch and a covered-and-shorted each reported as such (D258); each trader's own trades add up to the desk's net, and a trader that bought bought its target (D255); a duplicate id, a conviction over 100 and a zero starting cash are refused; the base-game library loads no traders; the squeeze template exists and names no target |
| Sorted order (§5.4) | A desk built from the content reversed still acts in id order |
| Fixed draw count (§5.4) | A desk on a live market and one on a market where every company is bankrupt leave the RNG in the same state, and that state is exactly two bounded draws per trader |
| The appetite draw | Stays within 70-130 over twenty years |
| Same seed, same desk | Two twelve-year matches on one seed end with every trader's cash, holdings and shorts identical: the StalkleHeads sibling of `test_the_same_seed_reproduces_a_whole_match` that design §5.4 asks for |
| Not players | A year advance adds nobody to `players` or the standings |
| The eight strategies | Each pick on a hand-set board, including VALUE ignoring a loss-maker, INDEXER never substituting for a bankrupt index, PANIC's bond in a bear year and its pick in a bull one, GROWTH needing a positive base, SHORT betting against the highest P/E and ignoring a loss-maker, and no strategy picking a bankrupt company |
| Trading | A long trader's sale and purchase to the dollar; a short sale leaves worth unchanged and is the short interest; a short is covered when the target moves; bankruptcy, splits and dividends for holders and short sellers, alone and through the pipeline |
| Flow | The desk's net shares are exactly the next year's flow input; the next price's flow is the identity's from those shares; flow stays within 5% of fair value every year of a 25-year match |
| Short interest (§5.3) | The flag (10%) and the squeeze chance as constants: 20 at the flag, rising in a straight line to 50 at 75% shorted (D272); most shorted first; over 400 seeds a squeeze fires about as often as that chance when flagged and **never** when not; a squeeze fires exactly when the roll is at most the chance; without a template nothing squeezes and the stream is the same; the desk's own SHORT traders flag something in a real match |
| The meme-stock squeeze (D213, D220, D301) | Bad market news on a company in the year it is squeezed still covered by the lift (D301); The spike as 4% a point (D233), capped at 150%; covering the year's roll, rounding up, and all of it once the fuel is gone; the end chance and the drift at their edges; a squeeze lifting the most shorted company by its spike plus anything the year took off, on the ledger's squeeze line, with the shorts still open; each later year ending exactly when the roll says, the whole lift off, or drifting by the rule, on the ledger; over many squeezes, none over in its own year, some in their second, some four years or more; a squeezed company never shorted more and never FLAGGED; FLAGGED and NONE read from the desk |
| Players cannot short (§14 q10) | Selling shares not held is refused, by the base game's unchanged rule |

**Covered since, elsewhere:** the desk in the snapshot, migration and rejoin
(`test_wire.gd`); the published short interest on screen and chatter
(`test_stalkleheads_screen.gd`, `test_news.gd`). **Still not covered:** the
strategies' help panel. A squeeze or crash whisper's subject, its Questionable
source and whether it came true are asserted in `test_news.gd`; manual section V
checks how they look on screen.

### StalkleHeads mode and lobby: what S5 covers and what it does not

`test_game_mode.gd`, 34 tests, covers phase S5 (D171). Seeded throughout.

| Item | What is asserted |
|---|---|
| The default | `GameSettings.mode` is the base game; every mode has a name and a lobby word; a number that is not a mode reads as the base game |
| Read in one place | A scan of every script in `src/` finds no comparison with a game mode outside `match_setup.gd` and `game_mode.gd`; `test_earnings_year_resolver.gd`'s scan of the shared files now includes `match_authority.gd` |
| The choice, made once | `MatchSetup` gives the base game `YearResolver` and StalkleHeads `EarningsYearResolver` with the library's squeeze template; the base game loads no StalkleHeads content |
| The base game unchanged | A base match is the same board, in the same order at the same prices, as `build_stalk_states`; no market; one loan per match. `test_golden_history.gd` is the proof that its year is unchanged |
| StalkleHeads | A market beside a board of every company plus the bond and the index; `multiple_loans_enabled` on; a year advances and returns an `EarningsYearResult` |
| Players' trades in flow | A purchase adds its shares to the flow input and a sale subtracts them; a refused trade records nothing; on one seed, a match where the player buys ends the next year with more flow and a different price for that company than one where they do not; a base-game trade touches no market |
| The wire | The mode round-trips in the settings; a snapshot without one is the base game; a client holding only the base content resolves every row of a StalkleHeads board at the host's prices; a promoted host refuses a StalkleHeads match with no market, and a base match is not refused |
| The lobby row | A StalkleHeads or base lobby names its mode first; one that published none, or a word this build does not know, names no mode and keeps the rest of the row |
| The title screen (scene tests) | The Game list offers every mode by name and starts on the base game; the choice reaches the settings on both tabs; on the host tab, the one with the most rows, the card is exactly its authored size |
| The screen host (scene tests) | `Main.start_match` builds a StalkleHeads match with a market and a base match without; a StalkleHeads year runs on the existing playing screen |

**Not covered, and why.** Steam lobby data is never written or read by the suite (no
test may touch Steam), so publishing `mode` and reading it back is checked by hand,
[manual-testing.md](manual-testing.md) C3. A real client joining a StalkleHeads lobby
over a socket is not in `test_networked_session.gd`; the snapshot test above covers
what it depends on, and C4 covers the rest by hand. Migration and rejoin of a
StalkleHeads match are S6, below. Anything about how it looks beyond the card size is S7.

### StalkleHeads over the wire: what S6 covers and what it does not

`test_wire.gd`, 29 tests (D176-D178), with `tests/fixtures/wire_match.gd`.

**The property.** A client's copy of a StalkleHeads match, built from what the host
sent, is the host's match. Every comparison writes both copies out as lines of text,
one per field, every float as its 64 bits in hex (`WireMatch.state_lines`,
`result_lines`), and reports the first line that differs. So a pass means identical,
not close, and a failure names the field.

**The ways a copy is made, each tested:** a snapshot onto a fresh replica that loaded
only the base content (every year of three 60-year matches, which are asserted to
include splits and bankruptcies); a live year replayed and then its snapshot applied;
a whole history replayed from year 0; a host migration followed by thirty more years
on both hosts; and the real `HostSession`/`ClientSession` pair over ENet loopback.

**Shown to fail.** Each of these faults, put back by hand, failed the file: the split
halving left out of `derive_readouts` (3 tests), a failed company keeping its
valuation (4), the replay ignoring the flow input (3), the snapshot dropping the
desk's shorts (4), and `ClientSession` applying the snapshot before replaying the year
(the ENet test: every result a year late). The event-bag test is itself the fault
check for D177.

**The base game.** One test pins the base game's snapshot and year-record keys, so a
new key would fail it; `test_golden_history.gd` still proves its year unchanged.

**Before S6 was built**, a fingerprint of three seeded 99-year StalkleHeads matches -
every field of every company, industry, trader, row and player, every year - was
recorded, and the refactor of `EarningsYearResolver` into its two halves was checked
against it: identical, apart from the valuation readouts of failed companies, which
D176 clears on purpose. That probe was a one-off and is not in the suite; the
comparisons in `test_wire.gd` are what guard the two halves from here.

**Not covered, and why.**

- **Steam.** No test may touch Steam. Whether a StalkleHeads match migrates and
  rejoins over Steam between two machines is [manual-testing.md](manual-testing.md)
  D1-D4, passed by hand on 2026-11-22.
- **Two different machines.** Every test runs both ends in one process, on one CPU
  and one build. That float arithmetic gives the same bits on two machines running
  the same build rests on IEEE 754 and on the price path using no transcendental
  functions (D130); D2 and D3 are where a difference would show.
- **The payload over a real socket.** `tools/wire_report.gd` measures the encoded
  size, not what Steam or ENet add to it.
- **Nothing on screen.** Covered since S7, below.


### StalkleHeads on screen: what S7 covers and what it does not

`test_market_readouts.gd` (42) and `test_stalkleheads_screen.gd` (90), `test_drawn_chart.gd` (12), D179-D191.

**After the first play (D183)**, tests for each finding: the arrows walk the board's
order; the identity line keeps the industry whole; one tab lit after opening a
company; the side panel opens and closes as asked; holdings listed and sold from;
the trade box keeps its place with S grayed; the sorted heading's marker; trading
from an industry's members and the Company tab; the ledger's YoY; clicking the event
opens the year in review; the digest's sentiment line; the news panel's tick box
showing the setting (`test_gameplay_screen.gd`).

**After the second play (D184)**: the side panel lies over a tab without changing
its width and beside the board without covering it; the holdings are compact
`HoldingRow`s, sell only; the arrows walk the match's order again; the company list
opens, picks, closes and counts the desk's holders; the NPC table's heading and
lines; `TermTips.fit`; every visible tooltip on every tab within `MAX_CHARS`.

**After the third play (D185)**: sorting moves no heading and the headings take
their cell, hover and lit styles; an industry header has no tooltip; the Company
tab's title line is outside its scroll; the company list sorts by each heading;
the year in review's captions are capitalized.

**After the fourth play (D186)**: the longest description is shown with every line
visible and no trimming; every board heading's style has a margin either side, and
`PRICE^` fits its column without widening it.

**After the fifth play (D187)**: a signed chart colors bars above zero in the gain
color and below in the loss color, and leaves the axis and captions plain; the
industry chart shows color while `chart_text()` stays plain. The placeholder
descriptions are not tested, at the owner's word.

**Drawn charts (D188)**: `test_drawn_chart.gd` tests `ChartGeometry`'s placing -
the scale (NAN skipped, bars reaching zero, a flat scale widened), the top and
bottom of the plot, slots and finding the slot under the mouse, candles never
vanishing, bars side by side from zero, captions thinning, labels within five
characters, the legend's room, and text axes (D338: the gap, whole rows, the
rows counted from the line, the `-` run) - plus `DrawnChart`'s tooltip, its
message, and split adjustment. The screen tests: the index chart is a line of the market index, which does not split when the fund does (D410);
each Company tab view shows its kind of chart at the table's size with one button
lit; switching to a chart moves nothing below (it takes the table's measured height); candles open at last year's close and today's price is not restated; the bond
has no buttons; dividends and industry P/E by year. **Not tested:** the drawing
itself (checked by eye, manual-testing.md section K).

**The year in review on the Market tab (D189)**: it is shown, narrow (two industry
columns, the market on two lines), inside the right half's own scroll; year 0 hides
it.

**Owned companies (D191)**: the company list stars exactly the companies the player
holds, and its heading reads NAME (* OWNED).

**The rule they protect.** No node works out a figure. So the numbers are tested in
`test_market_readouts.gd` without a window, and the screen test checks that each tab
shows what `MarketReadouts` says, not what the screen thinks.

**The client.** One screen test welcomes a client from the host's snapshot and
history, refreshes both screens and compares every line of every tab. Because the
per-year record is written in the half of the year a client replays (D179), this is
the test that would catch a figure the client cannot rebuild.

**Layout.** Two tests measure instead of looking: every tab's combined minimum size
is within 640 x 360, with the side panel shut and open, and the header's columns start where a row's do. A third checks
a bankrupt row's word is not clipped.

**Not covered, and why.**

- **How it looks.** Colors, the text charts' shapes, readability on the CRT. A
  developer tool renders the four tabs and the digest to pictures with Movie Maker
  (`tools/stalkleheads_shot.tscn`, instructions at the top of its script); a person
  looks. Manual steps E1-E6 in [manual-testing.md](manual-testing.md).
- **Hover and scrolling.** The name marquee and the board's scroll bar are the base
  game's widgets, tested there.
- **Tooltips.** That each one appears where the mouse is, over the CRT. Section F.
- **Over Steam.** The tabs draw only from state the suite already proves identical
  on host and client (S6). E6 checks it once by hand.
- **News headlines, whispers and chatter.** Covered since S8, below.
- **The dividers' look** (D254): that the lines read as bright and dark green on the
  CRT. Their places and the Industries scroll are tested in
  `test_stalkleheads_dividers.gd`; how they look is rendered by
  `tools/dividers_shot.tscn` (instructions at the top of its script) and checked by
  hand in section AN.
- **The earnings grid's look** (D307): that the lines and stripes read on the CRT.
  That the grid is built and nothing is clipped is tested in
  `test_stalkleheads_screen.gd`; how it looks is rendered by
  `tools/company_table_shot.tscn` and checked by hand in section BH.

### Private messages: what is covered and what is not

`test_messages.gd` (147) and `test_messages_wire.gd` (19), D192-D193, D195-D196, D260-D262; three
`--game` cases in `test_launch_args.gd`; the DEV panel's game button (D194) in
`test_title_screen_shape.gd` (it names and switches the game, HOST carries it) and
`test_lobby_screen.gd` (HOST opens a StalkleHeads lobby with its market).

- **The sanitiser**, one test per threat in architecture.md §5.8: printable ASCII
  untouched, emoticons, markup and network paths kept as text, newlines and tabs to
  spaces, control characters removed, bidi and zero-width and other non-ASCII to
  `?`, the length cap and that
  leading space does not use it up.
- **The rate limit** with an explicit clock: the count, the sliding window, one
  limit per sender, and that the host's is looser than a player's.
- **The relay rules**: unknown recipient, unknown sender, a note to yourself.
- **The book**: unread counts, sent lines never unread, one ordered conversation per
  player, cleaning on arrival, the 200-line cap, clearing.
- **The ALL PLAYERS room** (D195): it may be relayed to and can never be a player's
  id; a room arrival lands in the room, not the sender's chat; your own copy is kept
  and not unread; sending to it is rate limited.
- **Blocking** (D196): a blocked player's private and room messages are dropped;
  everybody else is still heard; blocking marks their chat read and keeps what was
  said; unblocking hears them again but not what was dropped; `changed` fires;
  clearing forgets blocks.
- **The send path** on a `LocalSession`: notes stay local and are not limited, text
  is cleaned, empty and unknown and away recipients are refused, the player's own
  limit refuses with a reason, and the match's snapshot is unchanged by messages.
- **Messages to desk traders** (C3, D260), on a StalkleHeads `LocalSession`: a
  message gets the trader's reply, unread; a trader is told apart from players and
  the room, and a base game has none; trader messages share the send limit and are
  cleaned; money in a reply uses the formatter handed in; MY_TRADES reads the trade
  noted this year and forgets it once a year is played; asking every trader every
  topic leaves the snapshot unchanged; an adopted book keeps a trader chat. Over
  ENet, a client's message to a trader is answered on the client and the host is
  sent nothing.
- **The traders on the tab** (C4, D261), on the real playing screen: the 24
  traders listed in desk order under the DESK heading, after the players; a
  trader's chat header names it and its role and has no BLOCK; a message drawn
  with the trader's reply, read at once in the open chat; a solo game lists the
  traders; the screen tells the session about a confirmed buy and sale, and not
  about what a year did to a holding. How it looks: `tools/messages_shot.tscn`,
  frame 41, and manual section AQ.
- **The bar over a chat** (D275): each kind of chat's name, faint detail and
  letter (a player, notes with your own letter, the room's A (D286), a
  trader's role, away, blocked and unblocked); the `AvatarFrame` style in the
  theme (bright green, 1 px); the square 18 x 18 and the bar no taller, on a
  split-width panel; a 16-character name with one mark fits, a longer name is
  cut, kept whole and scrolls on hover; no "Chat with". **Not covered:** how it
  reads (manual section AV); pictures in the square (D277, D278).
- **The message box** (D276): `MessageBox` in the theme (dark `BACKGROUND`,
  1 px `BORDER_STRONG`); every line inside it; the box below the bar, above
  the send box, and filling the chat's height. How it reads: manual section AW.
- **Steam portraits in the bar** (D277), with a cache that has no Steam behind
  it: a portrait in hand replaces the letter; one arriving while the chat is
  open replaces it then; notes show your own; a player without Steam keeps the
  letter. `test_avatar_cache.gd` (5): id 0 and no Steam ask nothing, one ask per
  account, an arrival kept and told once, nothing kept for id 0 or no picture.
  `test_lobby_screen.gd`: the lobby asks through the shared cache and shows what
  arrives. **Not covered:** real Steam portraits in play (needs two accounts).
- **The traders' robot** (D278): the picture is 16 x 16; a trader's chat shows
  it and a player's does not. How it reads: manual section AY.
- **Chat rooms on the host** (D279), `test_chat_rooms.gd` (54): every refusal
  has a reason; the name cleaned, 24 characters allowed and 25 refused, empty
  refused; the creator first and invitees after, away players allowed, the
  creator, strangers, traders and a name given twice refused as invitees; ids
  never reused; 10 rooms run per player and 20 per match (D286); only the creator
  invites and removes, and cannot be removed; a creator leaving hands the room
  to the earliest member, by join order not id; the last leave ends it; the
  events: created then joined per starting member, an invite as invited then
  joined; the sixth change in 10 s is refused, a refused change is not counted, and the
  limit is per player; a room read from outside is a copy; a member may send
  to the room, nobody else may, and outside a room reads the same as no room.
  Since R2 (D280), also: putting a room back after a migration (the creator,
  or the first other member when the creator was the host who left; the first
  restore of an id wins; new ids numbered past it), and the book's copy of
  rooms (a room message filed under the room, dropped from outside it or for a
  room the book does not hold, a blocked player dropped there too, forgetting a
  room forgets its lines, event lines unread unless your own, the copy safe
  from outside, cleared with the book, none offline).
- **Chat rooms on screen** (D281-D284), in `test_messages.gd`: no menu offline; the
  CHAT ROOMS heading only with a room, after the players and before DESK; a
  room's dot; the menu's items on a name, a room and the empty space; Block and Unblock in a
  player's menu and not for yourself, a trader or ALL PLAYERS (D284); Open
  Chat from it; the create panel offering the other players and no traders,
  the right-clicked one ticked, an empty name refused without asking, the
  request carrying the name and the ticked players, the offline refusal shown
  on the panel, CANCEL putting the chats back; a room made here opening when
  it arrives and another's not; a room's bar (MEMBERS, LEAVE last, no
  BLOCK, an A in its square, D286) and a right-click on it offering Leave Room, and on
  a player's bar nothing; event lines as faint plain Labels in the owner's
  words, and words for every event; the MEMBERS box beside the chat, not in
  place of it, with Admin on the creator and no other mark, KICK and INVITE
  for the creator only, KICK, INVITE and CLOSE one width, each asking for the right room and player, following
  the room as it changes; MEMBERS lit while the box is open and dark after
  CLOSE or a click outside; Members... in the menu opening the chat and the
  box; leaving or being removed closing the chat, the box and the heading.
  Frames 51 to 71 of `tools/messages_shot.tscn`. **Not covered:**
  how it reads in a real three-player game (manual section AZ).
- **Chat rooms over the wire** (D280), `test_chat_rooms_wire.gd` (19), see the
  table above; and in `test_host_migration.gd`, a new host restoring the rooms
  in its adopted book, the departed host's room passing to it. **Not covered:**
  the Steam plumbing of a migration (manual section R covers the books being
  handed over); anything on screen (R3).
- **The reply's pause and typing line** (D262): with a pause set, only the
  message shows at first, the trader is typing, and the reply arrives after it;
  typing is counted per reply; an adopted book forgets it; a longer reply takes
  longer, up to the cap; the game's pause is above zero; on the tab, the chat
  shows the trader's name with dots that move, gone once the reply is in. Every
  other test runs with no pause, so its reply is there at once. Seen by hand in
  manual section AR, passed 2026-11-29.
- **Suggested messages** (D263): a trader chat has the ? button and a player
  chat has not, where `/?` stays text; the button opens and closes the list,
  which lists `NpcChatSuggestions.for_board`; `/?` opens it and other text
  closes it; clicking one fills the box and sends nothing until SEND; Down,
  Up and Enter through the real input path choose without sending, and the
  next Enter sends; Escape closes it and clears `/?`. That each suggestion is
  read as its topic by the shipped keywords is `test_npc_chat_suggestions.gd`.
  How it looks: `tools/messages_shot.tscn`, frame 46.
- **Over ENet**: delivery both ways; the sender's own copy; between two clients the
  host keeps nothing and the sender is not echoed; a note never reaches the host;
  the match unchanged on both sides; and the hostile cases sent straight through
  `_rpc_send_message`, skipping the client's checks - a forged sender, unknown and
  overlong recipients, addressing yourself, dirty text, a flood past the host's
  limit, and a client asked to relay. With three players: a room message reaches
  everybody but its sender, and is not echoed; the host's own room message reaches
  every client once; the host cleans room messages; a blocked player can keep
  sending, is still heard by the others, and nothing about the block reaches the
  host or them.
- **The tab**, on the real playing screen: the caption; the tab's dot and each
  name's dot, gray and yellow, and their size and colors; every player listed
  including you; opening a chat reads it and puts the dot out; a line arriving in an
  open chat is read at once and on another tab is not; the header; send empties the
  box; Enter (a real key event) and SEND both leave the cursor in the box (D198); a refusal keeps the text and says why; the box's length cap; two chats and
  the third replacing the less recent, by clicking and by typing; every line a
  `Label` and no `RichTextLabel` on the tab; a solo game lists only your notes; a
  base-game screen has no tab. ALL PLAYERS listed first, absent in a solo game,
  with its own dot and header; BLOCK on a chat with a player and not on notes or
  the room; pressing it blocks, turns it to UNBLOCK and marks the header and the
  name; pressing again undoes all of it; the `BlockedName` look is in the theme.

**Not covered, and why.**

- **How it looks**, and whether the history scrolls to the newest line on a real
  screen: `tools/messages_shot.tscn` renders the tab with Movie Maker (instructions
  at the top of its script), checked by eye; manual-testing.md section O.
- **Two real processes.** The ENet tests run both ends in one process;
  section O runs two copies of an exported build.
- **History across a rejoin**: none is kept, by design (D192). Blocks are lost
  the same way (D196).
- **Across a host migration** (D197): `test_host_migration.gd` checks a new host
  keeps an adopted book, lines and blocks, and that later messages land in it. The
  `Main` plumbing that hands the book over needs Steam: section R.
- **That the gray of a blocked name is readable**: frame 31 of
  `tools/messages_shot.tscn`, by eye; section Q.

### StalkleHeads news: what S8 covers and what it does not

`test_news.gd` (73 tests) and more in `test_stalkleheads_screen.gd` and
`test_earnings_year_resolver.gd`, D199-D215.

**Covered.**

- **The content.** The shipped news loads with no errors or warnings, in the
  numbers shipped (the owner's 12 market news headlines, none still prefixed and
  none moving a price yet; 85 company news lines, 12 whispers, 120 trader lines); every base event
  of a StalkleHeads company is its company news, word for word, two per move band
  (D211); every slot that can come up has a line (every mood and move market news
  can have, every industry at every move, every move for company news, a squeeze and a crash whisper, every outcome a
  whisper can tell about a company and about an industry). That second test stays
  true whatever the words become.
- **The validator.** One test plants every kind of mistake - an industry, company or
  trader that does not exist, a misspelt token, a token the kind of line does not
  fill, a whisper that foretells no outcome, a whisper about the wrong kind of subject, an empty
  line, a duplicate id, a band number that does not exist, market news with two
  targets, a target that does not exist or an amount with none, a line that
  requires itself or an id that is not a line - and checks each is reported. A strategy nobody follows is a warning, not an error; the transition
  matrix rows sum to 100.
- **The selector.** The move and surprise bands at their edges; the expectation
  damped and retained like real growth; the least-drawn line first; four lines for
  one slot over twelve years coming round once per cycle (both on energy's
  industry headline, which is drawn every year); an empty slot staying empty in
  every category, while the two reports are still written; an industry's own
  headline beating a general one, with `{industry}` filled in.
- **The reports (D215).** `ReportWriter`'s wording word for word ("Mafia HUD Scam's
  revenue fell 14%, far worse than expected (-3%). The company is in distress
  and losing revenue.", the expected figure signed and whole (D400), "held
  steady" at 0%, "Airways'" for a name ending in s, "again" for a crash after a
  fall and never without a last year); a sentence for every move, surprise and
  regime; over a whole match, every company's EARNINGS report equal to one written
  again from its revenue growth, surprise and regime.
- **Whispers (D205).** Next year's draws are made when the match opens and at each
  year's end, and the next year uses exactly them; none is made after the last
  year. No round in year 0; the first is heard after year 1, about year 2, and none
  after the last year (D207).
  Over thirty years, every whisper's true outcome (squeeze and crash whispers aside) equals one worked out again from
  the next year's record; two a round, never about one subject twice, about both
  companies and industries, each naming its subject. The line heard is written
  for the outcome its source told, and some are wrong. Each source's odds hold
  within 2 points over 20,000 seeded draws; Rock Solid is never two bands out; a
  bent outcome stays on the scale. A line written for one subject beats a general
  one.
- **Shared and personal whispers (D245-D247).** Every player hears the shared round
  and one personal whisper about another subject, two ordinary whispers in all, a
  lone player included; the shared whisper equal to the old first whisper of the
  seed; a player's personal whispers unchanged when others are asked about first
  or leave the roster; players hearing different personal whispers, placed first in
  some rounds and second in others; personal whispers never changing the news; a
  client's and a promoted host's personal whispers equal to the host's (through
  `_all_news`); on a three-player screen, no personal round worked out but the local
  player's. The balance tool's own rounds, personal ones included, equal to the
  game's at the published levers; `--personal-whispers=0` changing WHISPER's play;
  WHISPER and WHISPER2 differing only by their personal whispers.
- **Whispers about how next year moves (D249).** Over thirty years every company
  whisper's truth and figure equal the change in fair value times shares from the
  record of its year to the next (companies that fail next year left out), and
  every industry whisper's the next year's recorded performance, both to 0.001;
  the band edges inclusive at HOLDS; working the truths out for every player
  leaving the match's state, line for line, unchanged. On screen: the plain claim
  for all five outlooks, and the history's "Outcome: rose sharply (+24%)".
- **Source reputation (D304).** The meter's credit and costs, falling and
  climbing, the ends, squeeze whispers counting nothing, weights by word; the
  host's table each year equal to the last one after every whisper of the round;
  a fresh table drawing the old round; the history's change notes; a client's
  whispers equal to the host's (the existing wire and welcome tests, which now
  carry the table); the balance tool's reputation levers. **Not tested:** a
  three-player game's balance (the tool plays eleven).
- **How often a rating is correct (D443).** The tooltip line for all five ratings,
  and none for a squeeze or crash whisper; the percent shown against the share of
  flat years in twenty seeded matches and against what each source really tells.
- **Source names (D252).** Each rating's name from a book's list in order of
  reliability, a blank or missing one a placeholder; every whisper over eleven
  years carrying its source's name; the first book with names naming the sources.
  On screen: the name above the rating. (D250-D251's tests went with their code.)
- **Chatter.** Each trader says its own line for what it did; a strategy line speaks
  for traders with none, with `{trader}` and `{company}` filled in.
- **Determinism.** The same match makes the same news; **reading the news every year
  leaves the match identical, field for field, to one where it is never read**; a
  welcomed client makes the host's news for thirty years; a promoted host goes on
  making the news the departed host would have.
- **On screen.** The Market tab shows the headline and the whispers with their
  sources, and nothing in year 0 (`test_no_whispers_before_trading_opens`); VIEW HISTORY lists every round newest first with its
  outcomes once known, CLOSE and leaving the tab shut it (D206); the Industries tab
  each industry's report; the Company tab each company's EARNINGS report (one line,
  nothing repeating it), company news and the whispers about it or its industry;
  the chatter under each trader in NPC ACTIVITY and on the DESK page, where a desk
  that said one thing is one entry and every ticker opens its company (D442,
  `test_a_desk_that_said_one_thing_is_one_entry`,
  `test_a_ticker_in_the_chatter_opens_its_page`, and `test_chatter_line.gd` for
  the links' markup and the line's height); with no lines
  written, every slot and its heading hidden. The host-and-client comparison now
  includes all of it, and every tab still fits 640 x 360.

**Not covered, and why.**

- **How it reads.** Whether the placement and the faint chatter read well is for a
  person: [manual-testing.md](manual-testing.md) sections S and T.
- **Real words.** Every line is a placeholder. A test cannot judge the owner's
  writing, only that it is valid and reachable.
- **Two machines.** Covered in one process, as for S6; the news adds nothing to the
  wire, so section S does not need Steam.

### News chains: what D347 covers and what it does not

`test_chain_rules.gd` (19 tests), plus one in `test_earnings_year_resolver.gd`
and one in `test_news_flow_chart_ui.gd`.

**Covered.** The rule itself, on made-up histories: every shape the owner
named (a follower ahead of its start, a start before its follower, branches,
a follower of two, a long chain), `plays_once` with its two ways of cutting a
story short, and the bag's floor. Whole matches: a made-up chain over 20 years,
and the shipped chains over 20 seeds of 20 years, checked against the same two
properties the probe that found the bug used.

**Not covered.** A chain across kinds of news (a company news line following a
market line) in a whole match: no shipped content has one, and the rule is the
same code for every kind. A client's view of a chain is not tested apart:
it is worked out from the same history as the host's, which the existing
client-news tests already compare.

### The News Flow Chart: what Phase 1 covers and what it does not

`test_news_flow_chart.gd` (43 tests) covers all of the tool's `core/`
([news-flow-chart.md](news-flow-chart.md) §5): ids, the router, the graph, every
edit to the books, chain names and the dropdown lists. Its books are fresh copies
of the shipped ones (`CACHE_MODE_IGNORE_DEEP`), so editing them never touches the
copies other tests use. It saves only under `user://`, never to src/data/news/,
because a headless save drops a book's `uid` line.

Phase 4 added snapshots for undo (`NewsBookEditor.snapshot`, `restore`), the
tab's own edit history (`NewsEditHistory`) and the requires list the Inspector
offers. **Not covered:** the Inspector plugin itself
(`editor/id_dropdown_inspector.gd`) and the editor's undo history. Both exist only
in the running editor; see the next section.

### The News Flow Chart: what Phases 2-4 cover and what they do not

`test_news_flow_chart_ui.gd` (97 tests) drives the tab's screen,
`news_chart.tscn`, in GUT's scene tree: boxes, arrows, both lists, Arrange, the
details panel, the Problems strip, every Phase 3 edit (creating, editing,
linking, unlinking, renaming and saving), and Phase 4's deleting, with its
question, the box's right-click menu and Remove from tree (D231), and undo and
redo of every edit. It hands the screen a `NewsBookEditor`
directly (`NewsChart.show_content`), on shipped books loaded fresh with
`CACHE_MODE_IGNORE_DEEP` or on hand-made ones, keyed by paths under `user://`;
names and saves go there too, and nothing is written under `res://`. Its
Problems check is a stand-in that counts its runs. One test runs the real
check, a headless Godot process, on the shipped books.

Edits reach the panel's controls by emitting their signals (`item_selected`,
`text_changed`) and the chart's by emitting `connection_request`,
`connection_drag_started`, `connection_to_empty`, `connection_from_empty`,
`delete_nodes_request` and `popup_request`. A click on the news item list is a
press and a release sent to its `gui_input`. A mouse drag is not simulated:
GUT's headless window is too small to hold the screen. Dragging an item from the
list onto the chart is covered by section AA only.

**Not covered automatically:**

- **The tab itself** (`plugin.gd`), and with it saving through Ctrl+S and the
  question asked on closing. `EditorPlugin` exists only in the running editor.
  [manual-testing.md](manual-testing.md) sections Z and AA. Phase 3's whole
  flow (create, dropdowns, link, edit, rename, save, the closing question) was
  also run once in a headless editor with a throwaway plugin, on copies of the
  books under `user://`.
- **Saving the real books keeps their `uid` lines.** Only an editor save does
  (news-flow-chart.md §1.1); section AA checks it with `git diff`.
- **Placeholders.** In the editor a news item's methods cannot run (D224), but
  in GUT they can, so a test would not catch a method call creeping into the
  tab's code. It was checked once with a throwaway plugin in a headless editor
  run (`<godot> --headless -e`): the boxes, the enum names in the details and the
  Problems check all worked. Section Z checks it by hand.
- **The mouse on the chart.** Drawing arrows from the top and bottom dots,
  letting go on a box's body, and clicking an arrow then pressing Delete were
  run once in a headless editor (D227): a throwaway plugin enlarged the
  window and sent real mouse and key events through it. The look of the line
  being dragged was not, since a headless run draws nothing. A drag whose
  release was lost was also run that way (D228), and so was the selected
  arrow turning orange (D229): GUT's window is too small for lines to be drawn. Section AA checks
  both by hand.
- **Undo in the editor (Phase 4).** The tests undo through the tab's own
  history; in the editor the edits go into `EditorUndoRedoManager` instead.
  A throwaway plugin in a headless editor run checked once that the editor's
  own Ctrl+Z and Ctrl+Y, pressed with the chart focused, undo and redo a
  created item, a drawn arrow and a delete, that typing in one box is one
  edit, and that Ctrl+Z in a text box stays with the box. Section AB checks it
  by hand.
- **The Inspector dropdowns (Phase 4).** The same run opened a company news
  item in the Inspector and found the company dropdown, **(any)** first, and
  the requires dropdown. How they look and behave is section AB.
- **A real right-click on a box.** The tests call the box's `_gui_input` and
  emit `menu_requested`; a right-click sent through the editor's window, in a
  headless editor run, was checked once to open the box's menu and not the
  chart's.
- **The delete question in GUT's window.** The 64-pixel window cannot hold
  it, so the tests that open it make the window larger and put it back.
- **How it looks**: box sizes, the split between the panels, readability.

### Just one more turn (D308)

`tests/unit/test_one_more_turn.gd`:

- **The sim, in both modes, on the shipped content:**
  - playing on is refused before the end and the second time
  - a continued match never ends again, and only the real end is a final year
  - `max_years` never changes
  - the years before the end are identical whether or not the match is played
    on
  - the same seed plays on identically
  - StalkleHeads keeps next year's draws in place every continued year
- **The session:** `game_over` fires once.
- **The money ceiling:**
  - exact below it, saturating at it
  - the measured wrap (8.9e16 shares at 101) is now worth the ceiling, and its
    sale stops there
- **The pause menu (phase 2):**
  - YEAR BY YEAR lists every year so far, and again after another year
  - Escape backs out of it one step
  - RESULTS is offered only in a continued match, and leads to the up-to-date
    result screen and back to the board
- **The screens, through `Main`:**
  - the button is offered solo
  - the year label counts towards the match's length until the end
  - it brings back a playable board, with `Year: N` and no "Finish Year"
  - the result screen of a continued match keeps the real verdict, counts the
    years played, hides VIEW BOARD and lists every year

Every tooltip in `src/` is wrapped by `TermTips.fit`, or is a literal short
enough to need nothing. `test_conventions.gd` checks this (D309).

**Networked (D332)**, `tests/unit/test_one_more_turn_networked.gd`, two peers
over ENet:

- **The protocol:** only the host plays on; the client adopts the match without
  being moved; continued years identical on both machines, base game and
  StalkleHeads; no second end; the real winner kept.
- **Who is waited on:** a client still on the results holds the year; a leaver
  is an away seat, still ranked, not waited for; a host alone plays on.
- **Asking:** Request to Play On names the client once and decides nothing;
  raw asks after either decision are dropped; playing on clears both kinds of
  ask; a rematch and playing on rule each other out.
- **Hand-over:** a client promoted to host keeps `continued` and never ends the
  match.
- **Screens:** the host's and client's buttons and note in the owner's words,
  the final board's line, and `Main` taking a client's ask to the host and Play
  On to a playable board.

**Not tested:**

- Steam: the lobby going back to playing and REJOIN GAME after playing on. Both
  need Steam (manual-testing.md section BN).
- The standings' dots on a client's result screen after the host plays on.
- How a 19-digit sum of money looks in a label.

### Holdings hover and the margin call's forced sale (D310-D312)

- **`tests/unit/test_holding_hover.gd`:**
  - the year's move is the latest year's price before and after
  - a split year compares the holding, not the halved price
  - the hover text, with and without a year behind it
  - StalkleHeads' HOLDINGS row and the base game's Your Stalks row both carry it
  - the ticker passes the hover to the row (empty tooltip, mouse passes)
  - the built tooltip's move is green, red or faint by its sign (D314), and the
    row builds it once there is a year
  - what was paid each and the gain, colored by its sign, and neither line without
    a record (D458)
- **`tests/unit/test_margin_year.gd`:** the preview READY shows is exactly the sale the
  year makes. This is checked at four call depths, holding by holding, with the same
  shares, prices, total and wording.
- **`tests/unit/test_margin_screen.gd`:**
  - READY's question ends with the sale's lines
  - after the year, SOLD FOR THE MARGIN CALL lists the same lines and the total, with
    Don't show again unticked
  - ticking it saves at once and stops the next report
  - no report in a year with no forced sale
  - the MARGIN dialog's switch turns it back on, and the base game's loan
    dialog has no such switch
  - it fits 640 x 360

**Not tested:**

- A client's report in a networked match on screen. The record it reads is the
  host's, and `test_wire.gd` checks that a replica's years match the host's,
  forced sales included.
- A real mouse hover. Movie Maker shows no tooltip for a pushed mouse event, so
  the colored tooltip is checked by calling `_make_custom_tooltip` directly,
  and by manual section BL.
- The themed checkboxes (D313) and a dropdown's round marks (D315). They are
  theme entries and eight images, checked by screenshot and manual sections BL
  and BM.

### The table kit, the side panel's width and the bars (D371)

- **`tests/unit/test_list_order.gd`** (pure, no scene):
  - `ListOrder`: numbers and text both ways, a missing value last either way,
    ties in the order they came
  - `TableSort`: a click sorts, the same heading reverses, a figure column
    starts largest first, a third click returns where that is asked for,
    another heading starts at its own first order
  - `Palette.short_number` and `short_money`: whole while it fits, cut to
    three figures with K, M, B, T or Q when it does not, never rounded up;
    the largest integer shortens without overflowing (D378)
- **`tests/unit/test_margin_dialogs_fit.gd`** (D376): each margin dialog in a
  640 x 360 holder with every company in it. The wipe-out report scrolls its
  holdings and keeps its totals and Close in the picture; a small one does not
  scroll; its Close is centered; its holdings are striped and its totals start
  under the bright rule. The sale report scrolls its list, and centers it as
  the question centers its own. A long list under a
  question scrolls while the question and both buttons stay in view; a short
  list does not scroll; a list shows after a question that had none; a plain
  question has no list. The MARGIN dialog's eight figures are striped by
  turns. Not tested: the scroll wheel and dragging the bar.
  D377: the wipe-out report is under 440 px wide and its table under 320, with
  each caption ending where its figures end; figures too long for a column are
  shortened (69 billion shares, ten million owed) and fit; figures that fit
  are whole; a split holding widens the name column in every row alike.
  A holding whose company went bankrupt carries ", bankrupt" after its
  shares, widens the name column the same way, and the report still fits.
  D378: a shortened cell's hover is the whole figure and a whole cell has
  none; the words shorten their figures and their hover has them whole.
  Not tested: that the hover appears under a real mouse.
- **`tests/unit/test_table_layout.gd`** (the real screen at 640 x 360):
  - the side panel is 174 px on every page, with nothing held and with every
    company held at the most shares and more cash than fits
  - the board ends where the panel begins, and the whole screen still fits
    with the largest figures
  - a figure too long for its cell is shortened and its hover gives it whole
  - each heading line stands over its lines, cell edge for cell edge:
    holdings, rankings, the desk, short interest, industries, an industry's
    members, the music list, the company list
  - a selected line's cells are where a plain line's are
  - every heading's caption fits its cell with room for the sort mark, the
    Exchange's included
  - only an industry line on the Exchange has a marker
  - holdings start in the order bought, sort by each heading, and return on
    the third click; that order survives a state snapshot sent as bytes
  - the move heading's icon while unsorted and sorted; the move mark's sprite,
    direction and color in each of the news's five bands; the index's mark
    in the market's bands, crash and surge at 25 (D401); a company's mark at
    its own edges, 35 (D429); no mark before the
    first year ends
  - industries and the desk sort by a clicked heading
  - the top and bottom bars' three boxes are the same widths; the year box is
    the same width in year 1 and year 20; a base game match's bars are set
    out the same way (D381), and its boards are still its own
  - `test_gameplay_screen.gd`, D382: the base game's rankings heading has
    PLAYER clear of NETWORTH, and READY and NETWORTH over their columns
  - D372: the move heading's sprite is clear of the rule and gives way to
    the sort mark when sorted; the ledger's Total stands under its lines; a
    outlier in the year in review reads as a sentence under STALKS IN FOCUS;
    the board's rows end at SELL; the COMPANIES list is striped in the order shown (D373); the Market tab's review shortens a long name for its figure and leaves a short one alone (D375); an announcement's detail is its tooltip only
    when cut off (`test_margin_screen.gd`); the
    MESSAGES list stands over the READY box
- **`tests/unit/test_look_lock.gd`** (D390): the look of every StalkleHeads
  tab, each side panel page, the NEWS panel and the base game's board,
  compared with the record in `tests/fixtures/look_lock.txt`: each control's
  Theme style, where it starts, its width and height, and each heading's and
  button's words and color. Read from two different matches, keeping what
  both give, so a match's own figures do not trip it. The news, the
  company profiles and the desk traders are the lock's own fixed copy in
  `tests/fixtures/look_lock_content/` (D402, D404), so writing news, a
  company description or a trader's chatter does not trip it either; a
  change to how news is chosen still can. Not covered: the title screen,
  the lobby, the dialogs, where things stand vertically, and the colors of
  anything but headings and buttons.
- **`tests/unit/test_conventions.gd`**: no `theme_override_` in a StalkleHeads
  scene or a kit row scene; no sort mark typed as `^` or `v` in `src/ui`.
  Since D380 three more: no StalkleHeads script sets a stylebox, font, font
  size or icon on a node, or a spacing written as a number; no script in
  `src/ui` gives a minimum size as a bare pixel count; no script in `src/ui`
  builds a row from a new `HBoxContainer`.

**Not tested:**

- How the tables look: the stripe colors, the sprite's exact pixels, the
  dividers. Those are Theme entries and the owner's images, checked by
  rendering the real screen (`tools/stalkleheads_shot.tscn`) and by manual
  section CB.
- A real mouse click on a heading. The tests emit the heading's
  `cell_pressed`, which is what a click does.
- RANKINGS with ten players on screen. The row's widths are fixed, so its
  width cannot change, but nobody has looked at ten.
- A client's holdings order on screen in a networked match. The snapshot
  test checks the data arrives in order; the panel draws from that data.

### StalkleHeads balance: the tool and its smoke test

Phase S2 added `tools/balance_report.gd`, the balance tool. How to run it is in
[development.md](development.md); how it is built is [architecture.md §9](architecture.md).

**What it covers.** Properties P2, P3 and P4 of
[stalkleheads-design.md](stalkleheads-design.md) §1: does reading the information win
more often than not reading it, is the no-reader still in the game, and does any one
strategy dominate a ten-year match. Each is a distribution over hundreds of whole
matches, so it is measured, not asserted: the tool prints the strategy table and the
leading strategy's win share against the 30% ceiling, and a person reads it. It plays
the real `src/sim/` classes, which is the difference from the Python probe it replaced
(design Appendix A).

**How it differs from the GUT suite.** The suite asserts exact behavior and has to
stay fast; the tool measures distributions and takes seconds to minutes. Nothing the
tool prints can fail a build. Since S3 it plays the real pipeline,
`EarningsYearResolver`, through `tools/balance/lever_year.gd` (D161).

**The smoke test.** `test_balance_smoke.gd` runs the tool's own code over 30 fixed seeds
of ten years, in about a second, and asserts only what a badly broken market would
violate: the same seed gives the same match; running fewer strategies leaves the
market unchanged when only the desk feeds flow (D145), and changes it when the
players do (the default since S4); with no flow and no squeeze the desk moves no
price; FOLLOW plays in every match; the bond player ends on exactly 13,426 every time; splits,
bankruptcies and the bull-year rate stay in wide bands; no strategy wins three matches
in four; RANDOM's median keeps half its starting cash; the best reader's median beats
RANDOM's. **It does not assert P4**: thirty matches could not measure it. The tool
measured it at 29.6% over 4,000 ten-year seeds on the real pipeline (D161).

**Not covered yet:** the base game's loans; Mutuals as a player's holding;
anything about how a real person plays. Re-run the tool when each arrives. News
(S8) and margin leverage (M0) have since arrived: the smoke test's matches play
the shipped news, and its margin tests are in the table above. The S4
measurement, with the desk, is decisions.md D167; the SHORT target that made P4 pass
is D169. S5 re-ran it once players' trades reached flow in the game: LOWPE 27.7%,
identical to D170 (D172). S8 re-ran it after next year's earnings began to be drawn a
year early for the whispers (D205): identical to D172 in every figure, as expected,
since the draws take the same place in the stream. S9's baseline, on `main` at
`29ab7a9` after market news and the meme-stock squeeze, is `TREND` 31.1%, so P4
fails as shipped; it and every sweep since are in
[stalkleheads-tuning.md](stalkleheads-tuning.md). S9 added four levers (D232), and
the smoke test checks each at its published value reproduces the real matches, each
moved moves the market, the retention rescale touches positive rolls only, and the
long-match clamp scales from ten years. WHISPER (D234) is checked to be outside the default set,
to hold the bond in year 1, and to play a match; its whisper levers (D236) set to
the published values reproduce the game's rounds exactly, and with nothing to hear
it holds the bond; a weighted source roll (D237) follows its weights and takes one
draw, as the even roll does; the squeeze chance curve (D271) follows its two
points, is 0 with nothing flagged, and set to the published ramp (D272) reproduces the
real matches. `test_npc_desk.gd` checks the ramp's points (20 at 10%, 35 at 42.5%,
50 at 75% and above) and that a squeeze is exactly the roll against that chance. S9 closed on 2026-11-28 with the whisper sources
weighted (D238): 1,563 tests, all passing, and the golden hash unchanged through
every S9 change. **Not covered by any test:** how the balance feels to people, which
is section AD of manual-testing.md.

### The content coverage page (D346)

`tools/content_coverage.gd` writes a page of which StalkleHeads lines are written
and which are pending. How to run it is in [development.md](development.md),
"Checking what is left to write".

**What `test_content_coverage.gd` covers.** The counting in `ContentCoverage`,
on a tiny world built in memory:
- the four cell states;
- a line left on any move filling no slot;
- the mood each market-move slot needs;
- own-move market news needing any:any and a condition on itself, its flat
  cell not needed and counted nowhere (D355);
- industry news on a company's move;
- whispers, and generic whispers limited to their industry;
- the Holds whisper cell not needed and counted nowhere, for a company and
  an industry (D364);
- the numbered generic squeeze whispers;
- both ends of a chain counting nowhere;
- a same-year pair counting, and a pair that is followed up, or aimed at
  another company, not counting;
- optional rows counting toward nothing;
- chat replies per role;
- the sums by kind (D366): the required kinds add up to the totals, chat
  last, the optional rows listed apart; a written line counted.

**The News Flow tab's Update report button (D348)**, in
`test_news_flow_chart_ui.gd`: the totals in the status line, the page opened
on the first click only, the note when there are unsaved changes, a failed run
opening nothing, reading the tool's output, and one real run of the tool in its
own Godot process, writing the page under `user://`. Opening the page in a
browser is not tested: the tests swap it for a counter, and it is checked by
hand (manual-testing.md, BX).

### The remote news editor (D356, D357, D358)

**What `test_news_inbox.gd` covers**, headless, writing only under `user://`:
- **every cell's line fills that cell**: `SlotTemplates` makes the line for
  every cell of a company's, an industry's and the global rows, and
  `ContentCoverage` counts each one DONE in its own cell. This ties the two
  together (D60): if the coverage rules change and the templates do not, it
  fails;
- the cells that get no line: the not-needed flat cells, and a paired row
  given no market line to pair with. Every paired cell's line, made with the
  market line beside it, fills its cell (D361);
- which market lines a paired line may go with: not one aimed elsewhere,
  already paired, or followed by a chain; and a pair id refused when it is
  not a plain name (D361);
- the writer: a line appended loads back with every field, quotes,
  backslashes and newlines included, and every line of the old file is still
  there; a condition comes back; setting a field changes one line of the file
  and only that line's field;
- requests refused when malformed, and fields refused when they are not the
  owner's or not sane;
- the `p` ids counting apart from the editor's;
- **File away inbox** moving a line to its own book;
- the security review's fixes (D358): a row, subject or id that could break
  out of a `.tres` string is refused; the writer refuses an unsafe id and
  `unsafe_reason` finds any section that is not news; every shipped book
  passes that check (so a new kind of section in a book fails here first,
  not silently on GitHub); an amount too large for an `int` is refused, not
  wrapped round;
- the page data holding every news line's words and book (D359);
- an edit refused when the line changed since the page loaded it, and the
  values compared as they come back from JSON (D360);
- a new market line starting with its move's amount (D369): every cell of
  both market rows, for a company and an industry, sent to the page as
  `defaults` and left out of the fixed fields; the not-needed own-move Flat
  cell getting no line; a whisper getting no default;
- the page data carrying the report (D366): the same `kinds`, `chat` and
  `chained` as the local report, the required kinds adding up to the page's
  own total.

**What `tools/news_inbox/test_check_batch.sh` covers** (D460). The workflow's bash
scripts, in a small repository of its own with a stand-in for Godot. GitHub runs it
(**Actions**, **News tools test**) when one of those scripts changes, on any branch. It
needs `jq`, so it does not run in Git Bash on Windows as installed.
- files Godot's import made or edited do not stop a line, and are not saved;
- anything else the tool touches is left behind;
- a script hidden in any news or chat book is refused;
- an edit that changes nothing says so;
- one refused line does not stop the rest;
- the reason reaches the run's page once, on one line;
- the commit job by itself refuses any file but a news or chat book.

**What `test_news_inbox_chat.gd` covers** (D441):
- every kind of reply (159) has help, an example, and a meaning and a sample for
  each slot; the states add up to the coverage report's;
- every slot offered, and every example reply, passes the game's own check;
  every example question really asks its topic (`NpcChatResponder.understand`);
- requests refused for a kind of reply that does not exist, a name that could
  break out of the book, an empty or placeholder text, one too long, any field
  but the words, and an edit of a line that changed since;
- every shipped chat book passes the section check; a reply added to or changed
  in a copy of one loads back, and every other reply is as it was.

It does not check that the explanations are true: they are prose that follows
`NpcDesk.target_for` and `NpcChatResponder`. Read `chat_help.gd` again when
either changes.

**What was checked by hand, not by the suite** (2026-12-06):
- **The editor leaves written text alone.** A mixed inbox of eight lines of
  every kind, and an edited placeholder in `market.tres`, written by the
  writer, then opened and saved in the editor: byte-identical. Not automated,
  because only the editor (not a headless script) saves books the way they
  are kept. Repeat it if `NewsBookTextWriter` or the book layout changes.
- **The workflow's scripts** ran on Linux (Ubuntu under WSL, Godot 4.7.2 for
  Linux) against a local bare repository standing in for GitHub, each of the
  three jobs in a fresh clone as GitHub runs them: a batch of seven (three
  committed in one commit; a bad token, a `.tres` injection in the subject, an
  unknown company and a line that is not JSON each refused with a reason; a
  key holding `::error::` printed harmlessly); `main` moving between check
  and commit (nothing committed, "Send again"); three tampered patches handed
  to the commit job (a GDScript section, a file that is not a book, a wrong
  base: all refused); a batch where nothing passes, one that is not JSON, and
  a check job that left nothing (each still published a result).
- **`pull.ps1`** against a local bare repository: a clean pull, nothing new,
  an uncommitted inbox, an uncommitted book the pull would change, a workflow
  commit adding a GDScript section, one touching `project.godot` (both
  stopped, nothing changed), and clean workflow commits passing.
- **The page** in a browser at phone width, with GitHub's API replaced by a
  stand-in: saving to the ready list, changing a ready line, Send all, a batch
  where one line failed (it went back to ready with its reason), a run that
  ended with no result (all its lines went back), Send all refused while a
  batch is in flight. Again under its Content Security Policy (D358): no
  violation in the console, an inline script and an outside image refused,
  the token in `sessionStorage` unless remembered. Again for D359: a written
  cell's sheet shows the line's headline, text, id, book and amount; a paired
  cell opens with the reason and no **Write**. For D360: **Edit** on a
  filed line opens it with its own book named, and the saved edit carries
  the values shown.
- **D360 on Linux**, the three jobs as before: a batch with an edit of a
  filed line (`mkt_bear_crash_3` in `market.tres`, committed, two lines of
  the book changed), a stale edit (refused with the reason) and an add; the
  commit message listed `<id> (<book>)` for both. `pull.ps1` against a local
  bare repository: a clash in `market.tres` named the phone's line under the
  file and changed nothing; a clean pull listed the line under its commit.
- **D441 on Linux**, the check and commit jobs as before (2026-12-16): a batch of
  eight with a placeholder replaced, a second reply for the same kind and a news
  edit (all three committed), a slot the kind cannot use, a curly quote, a stale
  edit, a `.tres` injection in the trader type and one in the words (each refused
  with a reason); a patch touching a script and one adding a GDScript section to
  a chat book, both refused by the commit job. In the browser, at phone and
  desktop width with GitHub's API replaced by a stand-in: writing, slot buttons,
  each mistake named, a second line, editing, changing a ready line, Send all,
  and a refused line coming back. Not checked: opening and saving a phone-written
  chat book in the editor.
- **D361 on Linux**, the same way: a paired line for BoobTube's Crash cell
  with `mkt_bear_crash_3` (committed, written with `requires_same_year` as the
  editor writes it, and the cell read DONE in the published data), a second
  line paired with the same market line in the same batch (refused) and a
  market line from another cell (refused). In the browser: a paired cell
  offers its market line, the form shows it, the saved request carries the
  pair, and the cell then offers it no more.
- **D362, the coverage report on the web, on Linux:** the publish job wrote
  `content_coverage.html` and put it on `news-data` beside `coverage.json`;
  the News page workflow's "Put the site together" step, taken from the YAML
  and run, built the site without it before any report existed and with it
  after (the same bytes, one `<script>` and one `</script>`); a run that wrote
  something not starting `<!DOCTYPE html` left the old report in place. Both
  workflow files parse as YAML. In the browser: the page shows **Report**, and
  the report opens and fills its tables from the escaped data. The unit test
  `test_the_page_data_cannot_close_its_script` covers the escaping.
- **D362, the launcher and the project-only check, on Windows PowerShell
  5.1:** 17 command lines (quoted and unquoted `--path`, forward slashes, a
  `project.godot`, a worktree inside the folder, a folder whose name starts
  the same, the project manager, `--path .`, no command line) answer as they
  should. `pull.ps1` against a local bare repository, with real Godot
  processes: it pulled with an editor open on another project, refused with
  a headless editor open on its folder, refused with a Godot started in its
  folder naming none (showing the command line), and pulled once that was
  closed. The launcher, with a stand-in Godot recording its arguments:
  nothing new (opened), a line arriving (listed, opened), the pull stopping
  answered `n` (nothing opened) and `y` (opened), the project already open
  (said so, opened nothing), and through `open_project.cmd`. The real
  editor started headless the way the launcher starts it, with the quoted
  folder, and stayed open. **Not run:** the first-run file dialog and the
  version warning, and the News page workflow's `workflow_run` trigger on
  GitHub (manual-testing.md, BY).
- **D366, the report in the Coverage tab**, in the in-app browser with
  GitHub's API replaced by a stand-in and `coverage.json` written from the
  real content: at desktop width and at phone width (375 px), the overall
  130 / 691 and each kind's sums as the local report showed them; **Every
  company** rows matching the old report (GinkgoPals 0/23, My Pillow 5/23);
  tapping a company row and an industry row opened each in the grid; the
  chat roles under Other; no console error, so nothing broke the Content
  Security Policy. The local report, written by `tools/content_coverage.gd`
  from the changed template, showed the same table. `app.js` parses
  (`node --check`) and `publish_data.sh` parses (`bash -n`). **Not run:**
  the workflows on GitHub (manual-testing.md, BZ).
- **D367, sorting Every company**, the same way: a column's first tap put
  BoobTube (5/5 market news on the market move) first and dropped the
  industry rows, its second put the 0/5 companies first, alphabetically,
  its third brought the six industry rows back; **Total** put BoobTube
  (18/23) first; **Company** sorted A to Z; a sorted row still opened its
  company in the grid; the table stayed open through each sort.
- **D369, the starting amount**, the same way: on the market-move row the
  five cells' forms opened at -10, -5, 5, 10 and 15, and on the own-move row
  at -10, -5, 10 and 15 (Flat not needed); an amount changed to -12 was
  still -12 when the form was opened again; the pills above the form showed
  no amount. **Not run:** a line sent through the workflow on GitHub
  (manual-testing.md, CA).
- **D363, the local report rewriting itself:** the unit test
  `test_the_report_is_stale_when_missing_or_older_than_its_content` (no page,
  a page newer than the books, a book in a folder below changed after it).
  The real editor, started headless on the project three times: with no page
  it wrote one; with the page current it wrote
  nothing; after a book's time was moved forward, as a pull does, it wrote
  the page again.

**First run on GitHub, 2026-12-06:** one market news line for a company,
written on the phone, sent, and committed by the workflow: the check, commit
and publish jobs all passed (the Godot checksum, the pinned actions and the
artifact between jobs with them), the commit touched only
`news_inbox.tres`, `pull.ps1` merged it with a local commit not yet pushed,
and the line showed in the News Flow tab. Pages and the token's permissions
held. **Second run, the same day (D360):** a batch of a new line and an
edit of a filed line (`mkt_bear_crash_3` in `market.tres`); one commit
listed both as `<id> (<book>)`, `pull.ps1` merged it, and the editor showed
the new line and the changed one. Not yet run on GitHub: a batch with a
failing line, a batch while `main` moves, a stale edit, an edit of a
placeholder and a paired line (manual-testing.md, BY). manual-testing.md, BY.
**Against the real files:**
- `requirements.cfg` lists every row, with the stretch goals off;
- the real content requires exactly the owner's arithmetic: 25 a company, 20 an
  industry, 10 generic whispers and every chat reply;
- the shipped template has its data marker.

**Not covered.** The page itself in a browser. Its script was run against real
data under Node when it was written, not in the suite. Whether a placeholder
pattern catches every placeholder anyone will ever write: a new placeholder
style needs adding to `is_placeholder`.

### Saved games (D452)

**`test_save_load.gd`: a loaded game is the same game.**
- A seeded match is played with scripted trades and saved to a real file.
- The file is read back against freshly loaded content.
- Both copies play on, then every field of the state, every year's record and
  every player's whispers are compared.
- Covered: the base game, StalkleHeads, StalkleHeads on margin, year 0, a
  finished match played on after loading, and a match saved while played on.
- Checked against faults put back by hand: without the random stream's
  position 7 tests fail, without the event bags 4.
- `test_the_base_game_needs_its_event_bags` shows a save without the bags
  plays differently, so the comparison is not vacuous.
- Also covered: the file itself (names, replacing, the list order and kinds,
  a file that is not a save, another format, unknown content, a seat that is
  not in the match) and that a save holds no objects.

**`test_save_load_screens.gd`: the screens, through `Main`.**
- SAVE GAME is on the escape menu and offers the game and year as a name.
- A save needs a name; saving says it was saved.
- A save of the same name asks first, and "Cancel" writes nothing; "Saved as" is in yellow (`Caution`), other notes `Faint`.
- LOAD GAME is on SINGLE PLAYER, not HOST ONLINE.
- The list opens and BACK closes it; an empty list says so.
- A load opens the board at the saved year, or the result screen for a
  finished match; an unreadable save gives a sentence on the title screen.
- Delete asks first.

**Saves never touch the player's folder.** `test_run_setup.gd` points
`SaveGame.folder` into the run's own folder, and each save test uses its own
folder inside that.

**`test_save_load_online.gd`: a hosted game (D453).** `NetHarness.start_from_save`
opens a loaded lobby, and `VouchingTransport` says which Steam account each
arrival is. Covered: the host keeps its seat and holds the others; the host
saves only once started, and a client never; a player gets their own seat
back with its money and name; a stranger is turned away; a freed seat goes to
a stranger under their name; FREE SEAT's refusals; leaving a loaded lobby
keeps the seat; START with a seat held and its player joining after; a
finished game waits on nobody and opens on its result screen; the lobby's
rows for host and guest; MAKE PUBLIC; `Main` asking Steam for an invite-only
lobby (`StubSteamService`); HOST ONLINE listing only hosted saves. Phase 3
(D454): the host's snapshot carries the bags; a client saves once the match
is under way, not from a host that sends none; a client's save of a base-game
and of a StalkleHeads match plays on identically to the host's save; a new
host after migration keeps the bags. Checked
against faults put back by hand: forgetting a player who leaves the loaded
lobby, and never giving out a freed seat, each fail their test.

**Not covered.** Saving and loading by hand in a real window: manual-testing.md
CW, CX and CY. Anything Steam does with a loaded game's lobby (D453, "Not
verified").

### Scene tests

`test_gameplay_screen.gd` instantiates the real `.tscn`, injects a session with a
fixed seed, and interacts **through the actual controls** — setting a `LineEdit`'s
text and emitting a `Button`'s `pressed` signal — rather than calling the session
directly. That is the whole point: it proves the *wiring*, which no amount of
simulation testing can.

It has already earned its place. It caught a real bug where a sold-out position
stayed on the holdings board, because `queue_free()` is deferred to the end of the
frame and the row was still a child immediately afterwards. Reading the code would
not have shown that. Fixing it also cut the suite from 14 seconds to 2, since the
stale rows were accumulating.

Note the helper pattern: setting `text` on a `LineEdit` in code does **not** emit
`text_changed`, so a test that wants live-validation behavior has to emit it by
hand. The helpers at the top of that file do this.

The acceptance test to keep an eye on is
`test_what_is_on_screen_matches_a_headless_simulation_of_the_same_seed`: it plays a
whole match through the UI, plays the same seed headlessly, and compares every stalk
price and the final net worth. It is what proves the UI invents nothing.

### Networked tests

`test_networked_session.gd` stands up a real `HostSession` and `ClientSession`,
connected over real ENet, **in one process**. No second window, no manual
two-window dance, and they run in the ordinary suite.

`tests/fixtures/net_harness.gd` does the work, and the three things that make it
possible are each easy to get wrong:

1. **Each side needs its own subtree and its own `MultiplayerAPI`**, registered
   with `SceneTree.set_multiplayer(api, path)`. A tree has one default API, so two
   peers cannot otherwise coexist. The nodes must already be in the tree when that
   call is made.
2. **The session's path *relative to its API's root* must match on both sides.**
   Godot resolves an RPC by that relative path. The harness mounts both sessions as
   `Session` directly under their own world node — the world names differ, which is
   fine; what is below them may not.
3. **A non-default `MultiplayerAPI` is not polled by the engine.** The harness
   polls both by hand in `_process`. In the real game there is one API, the tree's
   own, and Godot polls it; this is a harness concern only.

Ports come from `TestPorts` (`tests/fixtures/test_ports.gd`), like every other
test that binds a socket. Each process takes its own block of ports, chosen from
its process id, between 43000 and 48999, clear of the game's default 42420. It
counts upward inside the block, so no two tests in a run share a port, and two
suites running at once (one per worktree) usually get different blocks. A
failed bind is not silent: ENet logs an engine error, which GUT counts against
the test. So there is no retry, since it could only hide the cause
(decisions.md D318).

**Only one `Main` can hold a peer per process.** `Main` uses the tree's default
`MultiplayerAPI`, as a shipped game should, and a tree has exactly one of those,
so two `Main` instances overwrite each other's peer. Two *sessions* work only
because the harness gives each its own subtree and API. So the handshake is
tested at the session level, and `Main` is tested one session at a time — the
reasoning is spelled out in a comment partway down `test_lobby_screen.gd`.

A third peer needs its own world too, for the same reason: mounted as a sibling
it cannot be named `Session`, and the host's RPCs would fail with "Failed to get
path from RPC". `attach_extra_client` handles that.

Use `await harness.settle(self)` to let a request and its reply cross. It waits on
**process** frames, not physics frames, because that is where the polling happens —
waiting on physics frames would advance a clock that moves no packets.

What these tests deliberately do *not* cover is the rules. Those are tested without
a network, where they are faster and the failures are clearer. What is asserted here
is only what the wire adds: that a request arrives, that the answer comes back, and
that a client cannot do what it must not.

One teardown quirk is documented in the harness and worth repeating: Godot's
`SceneTree.set_multiplayer` **rejects a null interface**, and there is no removal
API, so a harness cannot unregister the API it registered. Clearing the peer is what
actually releases the socket; the stale path registration is inert.

### Testing by hand

What only a person can check — two separate machines, Steam's relay, and
whether anything feels right — has its own document, written to be worked
through in order: [manual-testing.md](manual-testing.md).

**Looking at the screen without playing the game.** Godot draws nothing with
`--headless`, so a purely visual question used to mean building and playing.
`tools/loan_shot.gd` puts the board into a chosen state and Godot's Movie Maker
writes the frames to PNG files; the script's own header has the command. It was
written to answer three questions at once — does "Min $339" fit under the LOAN
button, does the bottom bar sit at the same height at year 0 as at year 3, and
is the year-0 sentence clipped (it was) — and all three took one run. Point it
at a different state by changing what its `_process` presses.

Being able to see the screen does not replace asserting about it: a picture
proves one state looked right once, where `test_the_bottom_bar_holds_one_height_for_a_whole_match`
proves every state does, every run.

### The orchestration round Steam is tested; Steam is not

Three migration faults reached play with a green suite, and all three were in
`Main` rather than in the pieces it calls (D108). The code that decides what to
do when a host leaves never calls the Steam API - it only acts on answers that
come from it - so it is now driven in tests with those answers faked.

Two fixtures make that possible, and both are worth knowing about before
writing anything else that touches Steam:

- `StubSteamService` answers `is_running`, `local_steam_id`, `current_lobby`
  and `lobby_owner`, and records the lobby-visibility calls instead of making
  them. `join_lobby` records the lobby asked for and answers on the same signal
  the real one does - `lobby_joined`, or `lobby_failed` when
  `refuse_join_with` is set - which is what lets the rejoin's failure paths be
  tested at all. `request_lobby_details` answers on `lobby_details` from
  `details_exist` / `details_state`, or not at all when
  `details_never_arrive` is set, because Steam never answering is a case the
  title screen has to survive. `leave_lobby_as_host` returns `last_one_out`.
**A reclaim needs no Steam at all, and is tested without it.** `_slot_to_reclaim`
only ever asks for a Steam id, and a Steam id is an integer to everything below
`SteamService`, so `NetHarness.start` takes one for each side and ENet carries a
real drop-and-return end to end. The ids default to 0 — which is what a direct
connection really has, and what makes `_slot_to_reclaim` refuse outright — so no
test that is not about reclaiming is affected.

- `StubTransportSource` replaces `Main._steam_transports`. **This one is not
  optional.** Calling `SteamMultiplayerPeer` with Steam uninitialised does not
  return an error, it crashes the process with a signal 11 - a test run that
  reaches it dies mid-suite with a C++ backtrace rather than a failure.

The line is: anything `Main` decides is tested; anything Steam decides is not.

**REJOIN GAME is tested the same way and for the same reason**
(`test_main_rejoin.gd`). Writing it also found a fault by reading rather than
from play: `lobby_failed` was connected only when hosting, so a join Steam
refused reported nothing to anybody (D112).

**The suite never touches the player's own files** (decisions.md D316). The
game and its tests share one `user://` folder, and before 2026-12-03 a run
rewrote the player's `settings.cfg` and wrote or deleted their
`last_match.cfg`. Only one file, `test_main_rejoin.gd`, ever set
`_last_match_path`, and some settings tests did not put back what they changed.

Now `.gutconfig.json` names `tests/fixtures/test_run_setup.gd` as GUT's
`pre_run_script`. Before the first test it points `UserSettings.file_path` and
`LastMatch.file_path` at a folder of the run's own, `user://test_run/<process id>/`
(deleting those of runs that have finished), and puts the
`Audio` autoload back at the default settings. Every load or save called
without a path, in the game code and in the tests, then uses the test files.
`test_user_settings.gd` fails if a run skipped the hook, for example one started
without `.gutconfig.json`.

What is still the test's job: **leave the test file as you found it.** The
file is shared by every test in the run, so a test that changes a setting puts
it back, and a test that makes `Main` remember a match forgets it in
`after_each`. Otherwise the next test depends on this one. `Main._last_match_path`
is still there for a test that wants a file of its own, as
`test_main_rejoin.gd` does.

### No test may touch Steam

`SteamService` is created on demand and is never an autoload, so a test that
does not ask for Steam never gets it (decisions.md D59). Anything that reaches
`Main.show_online_games()` **does** ask for it: that screen starts Steam, and
on a machine where Steam happens to be running that initializes it for real.

This is not hypothetical. Two tests written for the settings carry-over (D62,
since replaced by D65)
went through `Main`; on a machine with Steam open the second one failed with an
engine error from initializing Steam twice, and on a machine without Steam both
would have passed. A test whose result depends on whether the author had Steam
running is worse than no test.

So those tests drive `SteamBrowserScreen` directly and hand it a null service,
which is the real build-without-the-plugin case the screen is required to
survive. What is left uncovered is the single line in `Main` that stores the
settings on the way through — covered at both ends instead: the menu emits
them, and the browser displays them.

### Display settings are tested as arithmetic, not as pixels

`DisplaySettings` takes a monitor size as a plain `Vector2i` and answers with
numbers. That is deliberate: it means the resolution list can be tested for a
1920×1200 panel, a 1366×768 laptop and a 4K display on a machine that has none
of them, and it means the suite never touches a window.

`DisplayMode` is the other half — the only place in the project that sets a
window size or asks `DisplayServer` anything — and it **does nothing at all
under the headless driver**, returning the resolution it would have used. That
is what stops a scene test putting the test runner fullscreen.

**What this does not cover, and no test can:** whether the game actually looks
right at a given resolution. Godot renders nothing headless, so sharpness,
black-bar placement and whether text is legible at 640×360 are all answered by
looking at it. See `manual-testing.md`.

### The CRT effect is tested around the shader, never through it

`test_crt_overlay.gd` covers everything except the picture: that the overlay is
built, that it starts in whatever state was saved, that the tick box in
Settings switches it at once and writes the choice down, that a screen change
does not switch it off, and that the shader hangs on the control that shows the
picture rather than on a rectangle in front of the game. A rect over the whole
game that took clicks would swallow the click that turns the effect off; a
material on the picture cannot (see the header of `src/ui/crt_overlay.gd`).

**What no test here can reach:** the shader. The suite runs headless, nothing
is rendered, and the shader is never compiled, so **a shader that will not
compile at all passes every test in this repository.** That is the gap, and it
is why there is a tool:

```
<godot> --path . res://tools/crt_shot.tscn --write-movie "$env:TEMP\crt\c.png" --quit-after 10 --fixed-fps 10
```

It runs the real game with a real window, switches the effect on, and writes
the frames as PNGs. Compile errors appear in the console output and nowhere
else.

**Judge it by comparing two renders, not by looking at one.** The first build
had an invisible scanline pattern — 180 lines over 360 rows samples every row
at the same phase of the sine, so the comb cancels exactly (decisions.md D94).
On a dark screen that is indistinguishable from "a subtle effect" by eye. It
was caught by rendering the same screen with the effect on and off and
differencing the two images: identical, row for row.

`tools/crt_compare.gd` is that comparison, kept:

```
<godot> --headless --script res://tools/crt_compare.gd -- <on.png> <off.png> [<zoom dir>]
```

Set `EFFECT_ON` in `tools/crt_shot.gd` to render each side. What it prints and
what each figure is for:

| Figure | Answers |
|---|---|
| mean difference, pixels changed | is the effect doing anything at all |
| mean brightness, and the middle half alone | is it darkening the picture — the middle excludes the vignette |
| **detail across** | stroke definition, which is what text legibility is |
| detail down | how hard the scanline comb is cutting across glyphs |
| peak stroke, local contrast | what a bright block keeps |

**"Detail across" is the one that matters for readability**, and it is the one
the obvious measurements miss. When the effect was reported as hard to read,
brightness measured at 99.4% and block contrast at 97.7% — both effectively
untouched — while horizontal detail was at 87.9%. Mean absolute difference
between neighboring pixels is almost the definition of a one-pixel stroke, so
a horizontal smear shows up there and nowhere else. Knocking out one component
at a time said the colour bleed was five of the twelve points.

A third argument writes a nearest-neighbor zoom of both, because a three-pixel
scanline period cannot be seen in a screenshot viewed at anything but 1:1.

**`crt_shot` writes 1280x720, whatever the window is.** Movie Maker writes this
project's frames at its base window size, so it shows the effect as it looks
at 720p and never at 1080p or 1440p. `tools/crt_screens_shot.gd` saves what the
window itself shows instead: the title screen, the StalkleHeads Exchange and
the Company tab's P/E chart, at any size, with the effect on or off, and with
`--set name=value` to try one shader value without editing a file (D341):

```
<godot> --path . res://tools/crt_screens_shot.tscn --fixed-fps 10 -- --size 1920x1080 --out "$env:TEMP\crt_after"
```

`--fullscreen` in place of `--size` takes the monitor's own size; `--crt off`
gives the baseline. Its header lists every option. Turning curvature, bleed,
glow, edge softness and noise to zero with `--set` leaves only the scanlines,
which is how D341's figures were measured.

**"Colorblind Mode" (D456) shares the gap.** Any shot tool renders it: tick the
box in the game first, since the tools read the same settings file, and compare
with a run made with it unticked.

**"Jiggle Physics" (D433) shares the gap.** Its wave is in the same shaders, so
the same tool renders it: `-- --jiggle` starts a full-strength wobble at frame
10, and `-- --crt-off` shows it on its own material. On 2026-12-14 both
compiled and rendered; comparing the wobbled CRT-off frame with a still one
found every row with a unique match shifted by a whole source pixel, both
screen rows of each source row by the same amount. For what sways (D434),
`-- --board --click-at=X,Y` and `-- --scroll-at=X,Y` move a real pointer to
that point of the picture and press; render with `--quit-after 16` and look at
frames 11 to 13, where the sway is at its largest. `-- --stalkleheads` does the
same in a StalkleHeads match.

### The display path is tested as arithmetic and as wiring

`test_stage.gd` covers how the picture is sized and placed: that the game is
always drawn at 640x360, that the enlargement is a whole number, that every
rung of the resolution ladder fills its window exactly, that a 16:10 window
gets bars above and below only, and that a 1366x768 one is letterboxed all
round. None of that needs a window, because `Stage.fit_to` takes the window
size as an argument.

**That argument exists because of a bug.** The first version of these tests
resized the root viewport to pretend the window had changed, and did not put it
back. The root viewport is shared with every other test in the suite, so the
next test that pushed input at it failed — and the failure pointed at the
splash screen, which had nothing to do with it. A test that mutates shared
state and leaves it is worse than no test, because it breaks something else.

The same file asserts three properties that carry the whole design:
`stretch` on the container, `gui_embed_subwindows` on the viewport, and nearest
filtering. Each was established by running Godot rather than by reading about
it, and a silent change to any of them would be found by a player rather than
by a test.

**What none of it covers is whether a click lands where it looks like it
should.** That is the one thing worth checking by hand after any change here,
and it is step one of the display section in `manual-testing.md`.

### Content is tested against the layout that has to hold it

`test_every_event_description_fits_after_shrinking` was replaced by scroll
tests when shrinking turned out not to work (D100), but the idea behind it
stayed: the suite walks all ninety special event descriptions through the real
label at the real width rather than checking the three known-long ones. A new
event written longer than anything in the game today fails there, in a test,
rather than being discovered mid-match by a player.

The same shape covers the top bar: `test_the_top_bar_holds_one_height_for_every_event`
puts every description into the panel in turn and checks the bar never moves.

### Questions about the engine get a spike, not an opinion

Two tools in `tools/` exist only to answer a question about how Godot itself
behaves, and are kept because the answers are worth more than the scripts:

- `subviewport_spike.gd` — does Godot transform mouse input into a
  `SubViewport` for us? (It does.)
- `popup_spike.gd` — does a dropdown land correctly inside one? (With one
  property set, yes.)

Both are recorded in decisions.md D94a. Two things about the method are worth
carrying to the next one of these:

**Both needed a real window.** Headless does no mouse picking and shows no
popups, so neither question can be answered by the test suite. Run them with
`--path . --script res://tools/<name>.gd` and no `--headless`.

**Write the control case first.** The first run of the input spike reported
that Godot does *not* forward input — which was wrong, and would have been
believed, because it confirmed what was expected. What caught it was a plain
button in the ordinary viewport hearing nothing either: the harness was broken,
not the engine. A spike with no control case can only tell you what you already
thought.

### What the suite deliberately will not test

Anything that talks to Steam. `test_steam_transport.gd` covers argument
handling and rendering only, because the suite has to pass on a machine with no
Steam client and no GodotSteam plugin — the same condition the game itself
must run in (decisions.md D14). A test that only passes on one developer's
machine is worse than no test.

The Steam path is checked by hand instead, with two tools:

```
<godot> --headless --script res://tools/steam_check.gd
<godot> --headless --script res://tools/steam_lobby_check.gd
```

The first says whether the plugin is installed. The second starts Steam,
creates a real lobby, turns it into a peer and leaves again. Neither is a test,
because "Steam is not installed" is a legitimate answer on a fresh checkout.

### The red run that could not be reproduced, 2026-11-15 — resolved 2026-11-16

**Almost certainly two tests drawing the same port**, though the 2026-11-15
run's failing test was never named, so this is a matching fingerprint rather
than proof: a lone test, three asserts failing together, gone on the next run.
A failure with that fingerprint was diagnosed on 2026-11-16 and fixed. Left
here in full because the way it was found is the lesson, not the bug.

A full run reported **536 of 537 passing**, the next run with no code change
was clean, and so were ten after it. The failing test's name had not been
captured. All that was known was that three asserts in one test had failed
together, so it was one test rather than a stray engine error. The first
theory — that `test_user_settings.gd`'s teardown removed a file that was not
there and Godot logged an error GUT would count — was probed and disproved:
`DirAccess.remove_absolute` on a missing path returns a failure code and logs
**nothing**. The note closed by asking whoever saw it next to capture the name.

It happened again on 2026-11-16, and the name was there:
`test_leaving_a_lobby_frees_the_port_for_the_next_attempt`, three asserts,
with `ERROR: Couldn't create an ENet host` underneath it. Tests that bind a
socket were each picking a port at random from a range of five hundred. Seven
draws in one script makes a collision about one run in twenty, and a collision
fails only when the first test is still holding its port — which is why it was
rare, and why it never came back on demand.

`tests/fixtures/test_ports.gd` now counts instead of guessing, so no port is
handed out twice in a run. Its docstring explains why it does not probe a port
by binding it first.

**The lesson: capture the name and the engine error before re-running.** A
flake that is re-run is a flake that stays open. This one cost a day of
suspicion pointed at the wrong file.

### One fix is verified by the run dying

`test_pause_menu.gd` cannot press "yes" on the quit confirmation: that calls
`get_tree().quit()`, which in a headless run takes the whole suite with it. So
the yes is asserted as a signal connection rather than exercised.

That leaves the central claim - that the button no longer closes the game on
the press - without an ordinary assertion. It has an unusual one instead.
Reinstating the old wiring and running that file **ends the run mid-suite with
no summary printed at all**, because the test presses the button and the game
quits. A green run of `test_pause_menu.gd` is therefore part of the evidence,
not just the assertions inside it. Recorded here because it looks like a gap in
coverage and is not. See decisions.md D117.

### A regression test that has not failed is not evidence

The tests in `test_client_board.gd` were written twice. The first versions passed
**with the fix removed**: they poked the session with a buy at year 0, which is
rejected, and a rejection broadcasts no state — so nothing ever reached the
detached screen they were supposed to be testing. They proved nothing.

Before trusting a regression test, take the fix out and watch it fail. That is
cheap, and it is the only thing that separates a test which guards behavior from
one that merely runs.

Two tests in `test_gameplay_screen.gd` exist specifically because a layout bug regressed once and would
not announce itself: `test_the_board_header_columns_line_up_with_the_rows` compares
every header column's position and width against the row's, and
`test_long_stalk_names_are_not_hard_clipped` checks the ellipsis behavior and the
tooltip. The first needs a real frame, so it awaits `get_tree().process_frame`
before measuring; the second reads the label's settings and needs none.

**Not yet covered:** the visual *appearance* of a screen. Tests can prove a column is 325px wide and aligned; they cannot say
whether it looks right. That still needs a human pressing F5.

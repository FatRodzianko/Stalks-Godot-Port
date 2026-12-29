# Glossary

Terms used across the code and documentation. Game terms first, then StalkleHeads terms, then the financial terms a player meets, each with a standard definition, then code terms.

---

## Game terms

**Stalk** — a fictional company share, the game's pun on "stock". Players buy and
sell these. There are ten, listed with their statistics in
[game-rules.md §3](game-rules.md).

**Bot** — a player the game plays instead of a person. It is ranked and can win, unlike
the desk traders of StalkleHeads, who are not players. See [game-rules.md §18](game-rules.md).

**Mood** — whether a given year is **bull** or **bear**. Decided once per year and
applied to the whole market. Bull years generally push prices up, bear years down.
Weighted 7 to 5 in favor of bull. See [game-rules.md §4.2](game-rules.md).

**Bull year** — a good year. Prices generally rise and bull dividends are paid.

**Bear year** — a bad year. Prices generally fall and bear dividends are paid, which
for several stalks is nothing at all.

**Contrarian move** — the 10% chance that an individual stalk moves *against* the
year's mood: a small gain in a bear year, a small loss in a bull year. Rolled per
stalk, independently. See [game-rules.md §4.3](game-rules.md).

**Yearly change** — the price movement displayed to players on the stalk board.
Important subtlety: this is the **normal move only** and deliberately **excludes** any
special-event movement, matching the original game.

**Settling year** — the year advance that runs after the players ready up on a
match's last year. It is a full year, with prices, news, dividends and loans, in
which nobody can buy or sell; net worth is then counted and the winner declared.
The last year's whispers are about it (D219). See
[game-rules.md §12](game-rules.md).

**Continued match / playing on / "just one more turn"** — a finished match
that the player (in a networked match, the host) chose to keep playing past its
configured length, with the JUST ONE MORE TURN button on the result screen. A
client then sees **Play On**; before the host chooses, **Request to Play On**
asks for it (D332).

- It is the same match, with the same seed, the same board and the same money.
- It never ends by itself.
- `GameState.continued` is set.
- The winner was decided at the real end.

See decisions.md D308 and D332.

**Saved game / save** — a match written to a file from SAVE GAME on the
escape menu, and carried on later from LOAD GAME on the title screen. It holds
the snapshot, the year-by-year record and the base game's event bags, and a
loaded game plays on exactly as it would have. Saved by a solo player or by
a host, or by any player of an online game. See decisions.md D452-D454 and architecture.md
§5.10.

**Held seat / SEAT HELD** — in the lobby of a hosted game loaded from a save,
a seat kept for the Steam account that played it. That player gets it back,
with its money and stalks, when they join, before or after the start.
**Freed seat / SEAT FREE** is one the host gave up with FREE SEAT: the next
player to join takes it, under their own name. See decisions.md D453.

**Event bags** — the base game's shuffled list of special events still to be
dealt this cycle, one per mood (`EventPool`). An event does not come round
again until its bag is empty (D23). The one part of a base-game match kept
outside `GameState`, which is why a save stores it separately (D452).

**Year by year (YEAR BY YEAR)** — the list of every year played, one row each
with what happened, on a tab of the result screen and in the pause menu in every
match. A year with nothing to report reads "A quiet year...". Filled by
`YearHistory` (`src/ui/year_history.gd`). In a continued match the pause menu
also has **RESULTS**, the result screen brought up to date (decisions.md D308).

**Holding hover** — resting the mouse on a holding (the base game's Your Stalks
row, StalkleHeads' HOLDINGS) shows the company's full name and its move over the
last year, such as `+6%`, green, red or faint as the board colors a change. The
move includes the special event and counts a split as no change
(`MarketReadouts.year_move_percent`; decisions.md D310, D314).

**Money ceiling** — 4e18 (`MoneyRules.CEILING`), the most money the game will
hold. Arithmetic on wealth stops there instead of wrapping round to a huge
negative number, which a 64-bit `int` otherwise does silently. See decisions.md
D308.

**Special event** — one flavored price shock per year, aimed at a single named
stalk, drawn from a mood-specific pool. Carries comedic flavor text and a price
delta. 45 bull and 45 bear events exist. See [game-rules.md §5](game-rules.md).

**Split** — when a stalk's price rises above 150, the price halves (**rounding up** on
an odd price) and every holder's share count doubles. See
[game-rules.md §6](game-rules.md).

**Bankrupt (a stalk)** — when a stalk's price falls to 0 or below, it fails. All
holders lose every share in it, with no compensation. The board entry stays visible,
overlaid with "BANKRUPT!!!".

**Bankrupt (a player)** — a player who misses a third loan payment (or, in
StalkleHeads, is wiped out on margin). Their cash, net worth and holdings are all
set to zero.

**Dividend** — a fixed payment per share held, paid once a year, with a different rate
for bull and bear years. Paid *after* splits, so a stalk that just split pays out on
the doubled share count.

**Static stalk** — a stalk whose price never moves. There is exactly one: *BERRY
BONDS FROM DIE HARD*, the game's risk-free bond. It cannot move, split, or go
bankrupt, and carries no special events. In code this is the `is_price_static` flag,
not a check on its name.

**Net worth** — cash on hand, plus the market value of holdings, minus any
outstanding loan and anything owed on margin (`PlayerState.owes`). The score the
game is won on.

**Long-game softening** — price swings are scaled down in longer matches so prices do
not run away: above 19 years and again above 49 years. Undocumented in the original's
public write-up but present in its code. See [game-rules.md §4.4](game-rules.md).

**Loan** — optional borrowing, available from Year 2 when enabled. Up to 25% of net
worth, minimum 100, 10 years at 6% compound, paid out as cash immediately. **One per
player for the entire game**, even after repayment. See
[game-rules.md §9](game-rules.md).

**Minimum payment** — the yearly amount due on a loan, calculated as
`principal / a(n, 6%)` and truncated to an integer. It is recalculated every year and
after every payment, which makes it drift by about ±1 — expected behavior, not a
bug.

**Annuity factor** — written `a(n, i)`, the standard present-value figure that turns a
principal into a level yearly payment. For the 10-year term at 6% it is about
7.360087. Dividing a balance by it gives the payment that clears the balance over n
years.

**Re-amortization** — recalculating the minimum payment from the current balance over
the years remaining. Happens after every payment and after every penalty. It is what
makes overpaying visibly reduce next year's minimum.

**Interest-only first year** — the year a loan is taken charges interest but counts no
missed payment, because the loan is created already flagged as paid. This implements
"your first payment is next year", and it is why a ten-year term runs to eleven
year-ends.

**Missed payment** — failing to pay the minimum during a year. First miss adds 10% to
the balance, second adds 15%, third is a **default**.

**Default** — a third missed payment. The player's cash, net worth and all holdings
are seized and they are bankrupt. Lands on the fourth year-end after borrowing, since
the first year is free.

**Yeehaw** — a purely social gesture. A player asks for one; any *other* player may
give it; all players then hear a "YeeHaw!" sound effect. No mechanical effect
whatsoever. Impossible in a one-player game, since you cannot give yourself one. The port has four clips and picks one at random each time, the same for every player (D333).

**Yeehaw clip** — one of the four recorded yeehaw sounds (`Audio.YEEHAWS`,
`assets/audio/yeehaws/`). The session picks one with its own random numbers,
never the match's, and on a networked match the host sends the pick with the
yeehaw so every player hears the same one (decisions.md D333).

**Game settings** — the options chosen before a match: the game's name, the game
mode (base game or StalkleHeads), starting cash, number of years, number of
players, whether loans are enabled, and whether an online game is invite only. The original called these "lobby
settings" because every match ran through a Steam lobby; renamed here because the
port must support true offline single-player.

---

## StalkleHeads terms

StalkleHeads is a second game mode, being built in phases, in which prices come from
simulated company earnings rather than random rolls. Its design is
[stalkleheads-design.md](stalkleheads-design.md). None of these terms means anything
in the base game.

**News Flow Chart / News Flow tab** — an editor plugin (`addons/news_flow_chart/`)
that adds a **News Flow** tab to the Godot editor. It draws StalkleHeads' news
items as boxes joined by arrows, one chain at a time, and edits them: create,
join, remove, save. It is a tool for writing content, not part of the game. See
[news-flow-chart.md](news-flow-chart.md) and decisions.md D223-D231.

**News item** — one entry in a news book: a market news, industry headline,
company news, whisper or chatter line. The News Flow Chart's word for what the
other docs call a "news line".

**Chain** — news items joined by `requires`: an arrow from A to B means B can
only appear once A has appeared in an earlier year, and once per appearance of A
(a **run**, D347). Worked out from the `requires` lists, never stored
(decisions.md D223).

**Draft (News Flow tab)** — a news item being filled in after **+ New news
item** and before **Create**. It is in no book and has no id yet (decisions.md
D225).

**Placeholder (in the editor)** — what Godot makes of an object loaded inside the
editor when its script is not a `@tool` script: its fields can be read and
written, but none of its methods run. Every news item, company, trader and stalk
is one while the editor has it open, which is why the News Flow tab reads only
fields and runs the validator in a separate process (decisions.md D224).

**Snapshot (News Flow tab)** — everything an edit in the News Flow tab can
change, recorded before and after the edit: the books' lists and every item's
fields, the retired ids, the chain names, the boxes on the chart. Undo puts the
one before back (decisions.md D230).

**Remove from tree (News Flow tab)** — what the Delete key and a box's
right-click menu do to keep a news item out of a chain: its arrows are cut and
its box leaves the chart, but the item stays in its book. **Delete resource**,
on the same menu, is what deletes the item (decisions.md D231). The "tree" is
the chain on the chart.

**Root** — an item in a chain that requires nothing: where the chain starts. A
chain is called by its first root's id unless it has been given a name.

**Retired id** — the id of a deleted news item, listed in
`src/data/news_retired_ids.txt` so that no new item is ever given it (D223).

**Company** — in StalkleHeads, a stalk with accounts: revenue, a profit margin,
profit, shares outstanding and earnings per share. Authored as a `CompanyProfile`;
live as a `CompanyState`. Eighteen of them, three to an industry.

**Earnings per share (EPS)** — profit divided by shares outstanding. What a company
earns for each share of it. The model moves earnings; the price follows.

**Regime** — which of five states a company's earnings are in this year: GROWTH,
STEADY, SLOWING, DECLINE or DISTRESS. The regime sets how far revenue moves and which
margin the company drifts toward. It changes once a year by a roll against a
published table of odds, the **transition matrix**. See stalkleheads-design.md §3.3.

**Aging and recovery** — the two ways time in a regime changes the odds of leaving
it. Each year already spent in GROWTH or SLOWING makes a worse regime likelier next
year (a good run cannot last); each year already spent in DISTRESS makes leaving it
likelier (a rock-bottom run also ends).

**DISTRESS loss** — what a year in the DISTRESS regime costs a company: 3 dollars of its
share price, taken in earnings season as a cut to its revenue of `(price - 3) / price`.
Small for a high-priced company and total for one priced 3 or less, which fails. It is
how a failing company reaches bankruptcy (decisions.md D384).

**Quality** — a company's 0-100 rating that biases its regime roll toward better
regimes. 50 is neutral.

**Industry** — a group of three companies that share a yearly **performance** figure,
which reaches each member's revenue through its **beta** (how exposed it is to its
industry, in percent). Performance is persistent: 40% of last year's carries into
this year's. Authored as an `IndustryDefinition`.

**Standing** — what the market will pay for an industry's earnings this year, in
turns of multiple: its performance times 0.06. A +20% industry adds 1.2 to every
member's multiple.

**Bond rate** — on screen, the **BERRY BONDS** line of the Market tab (decisions.md D397). What BERRY BONDS pays a share for the year now open, in
StalkleHeads: 3 with the market tide at rest, 1 to 5 against the tide
(decisions.md D389). Since the bond's price is always 100, this is also its
yield; economists call such a rate the **risk-free rate**, but the game's screens
do not use the phrase. It is the one place a player can
see the tide.

**Market tide** — one figure for the whole market that every company's multiple
is moved by alike: the tide times 0.06 turns, as an industry's standing is. It
starts at 0, moves each year by a roll of -50 to +50 that stays, and is held
between -120 and +120 (`ValuationRules.TIDE_SWING`, `TIDE_LIMIT`; decisions.md
D387). It is why a year can be good or bad for the whole board at once. Not the
same thing as **sentiment**, which is last year's move carried over.

**Sentiment** — last year's whole-market price move, in percent, clamped to +/-20. It
nudges every multiple this year and leans slightly into every industry's roll. It is
*last* year's on purpose, so nothing this year depends on itself (stalkleheads-design.md §3.1). The year in review
labels it **momentum** ("Year 7 momentum -2%"), since it is carried over, not a
forecast (decisions.md D344).

**Multiple** — how many years of earnings the market pays for a share:
`12.5 + sentiment x 0.02 + standing + market tide x 0.06 + regime premium`,
clamped to 4-30. The
**regime premium** is a small adjustment per regime, from +1.2 for GROWTH to -1.4 for
DISTRESS. The base of 12.5 comes from BERRY BONDS' 3% yield (stalkleheads-design.md §3.4).

**Fair value** — earnings per share times the multiple. What a company's earnings are
worth this year, before events and trading.

**Event carry** — the part of the price still owed to market news that moved the
company (StalkleHeads has no special events, decisions.md D209). This year's news
lands in full; each year after, half of what is left fades away.

**Flow** — the part of the price pushed by what traders, NPC and human alike, bought
and sold last year. It persists (70% carries into the next year) and is clamped to
5% of fair value either way.

**The price identity** — StalkleHeads' whole price model:
`price = int(fair_value + event_carry + flow)`, plus a short squeeze's lift in
whole dollars while a squeeze is in the price (`CompanyState.squeeze_premium`,
decisions.md D213). Nothing is hidden in it, which is what lets the ledger explain
every move.

**The ledger** — the breakdown of a year's price move into its causes (earnings,
sentiment, standing, the market tide, regime premium, valuation limits, this
year's event, last year's event fading, flow, a short squeeze's lift), in whole
dollars that add up exactly to the move. It is the mode's signature screen, where
the ten parts are printed as six lines (see **Why the price moved**). Code:
`PriceLedger`.

**Dividend in tenths** — how StalkleHeads keeps a dividend per share: a whole
number of tenths of a dollar, so 7 is 0.7 a share. A holder is paid
`shares x tenths / 10` in whole dollars, the fraction of a dollar dropped once on the
whole holding. The screens write it as dollars to one place, which is exactly what is
owed, and a row that pays nothing as a plain 0 (decisions.md D385).

**Payout policy** — the share of its earnings a company pays as a dividend in a
normal (STEADY) year, 0-100, authored per company. Its regime scales it (a growing
company holds more back; a distressed one pays nothing), and the result is the
**payout ratio**. Paying more slows the company's positive revenue growth, through
the **retention factor** `1 + (35 - policy) / 100`, so a big payer is a different
stock rather than a better one (stalkleheads-design.md §3.10a).

**Balance tool** — `tools/balance_report.gd`, a script that plays hundreds of seeded StalkleHeads matches with scripted player strategies and prints how often each finished first (its **win share**). How the design's balance properties P2-P4 are measured. See [development.md](development.md).

**Stand-in year** — the balance tool's own minimal StalkleHeads year (`tools/balance/stand_in_year.gd`) in phase S2, which called the real simulation pieces in order. **Deleted in S3**, when the tool moved onto the real pipeline (decisions.md D161).

**Market audit tool** — `tools/market_audit.gd`, a script that plays many seeded StalkleHeads matches (300 by default, ten years each) with the shipped companies and desk and no players, and counts how prices behave: how far companies move, how many fail, and how often each move band comes up. Its figures are in [stalkleheads-market-audit.md](stalkleheads-market-audit.md). A tool, not part of the game; its options turn the audit's proposed rules on and off so they can be measured. See **Balance tool**.

**Derived mood** — in StalkleHeads the year's bull or bear label is not rolled. It is a report of what the index did: BULL when the index rose, BEAR otherwise, set after every price is final. There are no event bags in StalkleHeads (D209); the mood instead helps choose this year's market news, read as it stands without the news's own dollars (stalkleheads-design.md §3.1, decisions.md D153, D301).

**Index move** — the percentage change, before splits, in the total value (price times shares) of the companies alive at the start of the year; a company that went bankrupt that year is worth nothing. Until D383 it was the plain mean of their percentage moves, which let a company priced 2 swing it as far as one priced 200. It is what moves My Mutuals and Me Inc., what decides the mood, and, clamped, next year's sentiment.

**The index** — in StalkleHeads, the whole market as one number: it starts at My Mutuals and Me Inc.'s starting price and moves each year by the index move. It never splits (decisions.md D410). The Market tab's Index level and INDEX, BY YEAR show it. In code, `MarketReadouts.market_index_levels`.

**The fund** — My Mutuals and Me Inc.: the stalk a player buys to hold the index. Its price is the index until it first splits above 300, like a company; after that it is half the index, and so on. It carries no events of its own and pays the average of its constituents' dividends (decisions.md D157). The match stores the fund's unrounded level (`fund_level`, named `index_level` until D411), not the index. Its Company page lists the companies in it and each one's **share**: that company's value, price times shares, out of every living company's (D406).

**Constituent** — a company counted in the index. Every company alive at the start of the year is one; a bankrupt company stops being one the year after it fails.

**Yardstick** — BERRY BONDS' role in StalkleHeads. Its yield is the risk-free rate: 3% with the market tide at rest, down to 1% with the tide at +120 and up to 5% with it at -120 (decisions.md D389). The 12.5x base multiple is an 8% earnings yield, five points over the 3% at rest (D156); the base does not move when the rate does, because the tide already moves every multiple.

**Earnings pipeline** — `EarningsYearResolver`, the StalkleHeads year: industries, earnings, the event, prices, the index, the mood, bankruptcy, splits and dividends, then the shared settlement. The base game's year is `YearResolver`; the two share only `YearSettlement`.

**Settlement** — `YearSettlement`, the back half of a year that both pipelines share: loans, net worth and standings, the game-end check, and closing the year (decisions.md D152).

**Strategy (balance tool)** — a fixed rule a scripted player follows, such as `LOWPE` (hold the three cheapest by P/E) or `TREND` (hold the three whose earnings grew fastest). The list is in [stalkleheads-design.md](stalkleheads-design.md) §2.1. `WHISPER` (trade only on the whispers) is an eleventh, played only when named, since an extra player changes the market (decisions.md D234). `WHISPER2` is a second such reader, with personal whispers of its own (D248).

**The desk (NPC desk)** — the twenty-four simulated traders of a StalkleHeads match. They are not players: not ranked, cannot win, never asked to ready up. They trade once a year after the year settles, and what they bought and sold becomes next year's flow. Code: `NpcDesk` (design §5, decisions.md D162).

**NPC trader** — one member of the desk, authored as an `NpcTraderDefinition` with a name, a strategy, starting cash and conviction. Names and chatter are placeholders until the owner writes them: names a letter and the desk role (`A. Value` to `C. Short`), shown with the role in brackets, "A. Value (Value)"; chatter only what was traded, by ticker, such as "Bought GNKO" (decisions.md D255).

**Desk role** — a trader's strategy as the screens write it, in sentence case: Value, Momentum, Contrarian, Income, Indexer, Panic, Growth, Short. A trader's role never changes during a match.

**NPC strategy** — the published rule a trader follows: VALUE (lowest P/E), MOMENTUM (rose most last year), CONTRARIAN (fell most), INCOME (highest dividend yield), INDEXER (only My Mutuals and Me Inc.), PANIC (the bond in a bear year, a company in a bull one), GROWTH (earnings grew fastest), SHORT (sells short whichever company has the highest P/E). Three traders follow each. Not the same thing as a balance-tool strategy, though several share a rule.

**Trader chat (desk-trader chat)** — a StalkleHeads feature: a player messages a desk trader on the MESSAGES tab, under the DESK heading, and gets an automatic reply, always a line the owner wrote, picked by rules (decisions.md D240, D256-D262, [npc-chat-feasibility.md](npc-chat-feasibility.md), game-rules.md §5.2). Answered on the player's own machine and outside the game. Not a language model. The lines are `NpcChatLine`s in `src/data/chat/`.

**Topic (trader chat)** — what a player asked a trader, such as GREETING, LAST_MOVE or COMPANY: one kind of reply the owner writes. Twelve exist (`NpcChatLine.Topic`).

**Keyword (trader chat)** — a word that makes a message to a trader one topic, such as "own" for HOLDINGS. One list per topic in `src/data/chat/keywords.tres`; the first topic in a fixed order with a word in the message wins, and a company named wins over every keyword (decisions.md D256).

**Responder (trader chat)** — `NpcChatResponder`, the code that turns a typed message into a trader's reply: topic, case, line, slots. Pure, and outside the game (D256).

**Case (trader chat)** — the fact a reply is written for, within its topic: what the trader did last year (bought, sold...), its stance on a company (likes, neutral, dislikes), the market's mood, whether the player's trades agree with it. A topic with no cases has one line set per strategy.

**Condition (trader chat)** — an optional `fact=value` on a chat line, such as `mood=bear`, making it a special case: said only when every condition holds, and then in preference to the slot's ordinary lines; the line with the most conditions that hold wins. Facts: `stage`, `mood`, `asker_leads`, `asked_before`, `company_move`. None ship (decisions.md D368, npc-chat-feasibility.md §5.6).

**Slot (trader chat)** — one combination of topic, case and strategy that needs at least one written line; 159 in all. Also used for a `{word}` in a line's text that code fills in, such as `{company}`; text-slots.md lists every one, in every kind of text.

**Conviction** — the share of its cash, 0-100, a trader commits to a decision. Authored; 45 for every shipped trader.

**Appetite** — a trader's yearly draw, 70-130, that scales its conviction for that year, so three traders with one strategy buy the same company in different amounts. Drawn every year before the trader decides anything (decisions.md D163).

**Selling short / a short** — selling shares you do not own, to buy them back later, which profits when the price falls. Only the desk's SHORT traders can; **players cannot** (design §14 q10).

**Short interest** — the number of shares the desk is short in a company, summed over its traders. A real figure, not a hint, published on the Company tab (S7). Code: `NpcDesk.short_interest`.

**Flagged / FLAGGED** — a company whose short interest is at least 10% of its shares outstanding, and not already squeezed. Only while some company is flagged can a short squeeze happen (decisions.md D165). Shown as FLAGGED after the percent in the short interest list and on the Company tab (D213).

**Short squeeze** — in StalkleHeads, what happens to the most shorted flagged company with a chance that rises with its short interest, from 20% a year at 10% shorted to 50% at 75% or more (decisions.md D272): its price jumps by 4% for every point of short interest (at most 150%), and does not fall that year. After that, each year it either ends - the jump comes off all at once - or holds and the jump drifts a little up or down. It ends more likely as the short sellers buy back (an uneven part each year) and after a bear year; there is no fixed length. Modeled on a meme stock (decisions.md D213, D220, D233). With nothing flagged it never happens.

**Squeezed / SQUEEZED** — a company whose price holds a squeeze's jump (`CompanyState.squeeze_premium`). Shown as SQUEEZED after its short interest percent. A SHORT trader does not short it again.

**Chatter** — a one-line remark a trader makes about what it did this year (bought, sold, switched, shorted, covered, covered and shorted, held). Shown under its name on the Company tab and on the side panel's DESK page (S8); on the DESK page a desk whose traders all said the same line shows it once, under the desk's role, and every ticker in it is a link (D442). Written on the trader's own file, or for a whole strategy in a news book; placeholders until the owner writes them.

**NPC ACTIVITY** — the Company tab's table of the desk traders that traded the company shown last year: TRADER, LAST YEAR (bought, sold, shorted, covered, held) and NOW (stalks held, "short" and the stalks sold short, or "-"), with each trader's chatter faint under its line, and "None" when no trader did. Also filled on the pages of BERRY BONDS and My Mutuals and Me Inc., which the Panic and Indexer traders buy (decisions.md D184, D407). Code: `CompanyTab`.

**Switched** — a desk trader's year when its pick changed: it sold everything it held and bought the new pick. Its chatter names both ("Sold VDEO, bought GNKO"). A short seller's version is **covered and shorted**: it bought back its old short and shorted the new pick (decisions.md D258).

**FOLLOW** — the balance-tool strategy that copies whichever NPC trader is worth most, holding what it holds. It reads nothing about companies, only the desk.

**Game mode** — which game a match is: the base game (*Stalks Stalks Stalks*) or StalkleHeads. Chosen on the title screen's **Game** row, fixed for the whole match, published to the lobby browser. Code: `GameSettings.mode`, `GameMode`; read only by `MatchSetup` (decisions.md D171). Not the title screen's `MainMenu.Mode`, which is which tab is showing.

**Base game** — the faithful port of the original, as opposed to StalkleHeads. `GameMode.Value.BASE`, and the default everywhere.

**Year pipeline** — the code that advances one year for a game mode, in a fixed order that matters: `YearResolver` for the base game, `EarningsYearResolver` for StalkleHeads. Both extend `YearPipeline`, which is what `MatchAuthority` holds. The back half of every year (loans, net worth and standings, the game-end check) is `YearSettlement`, which both share (decisions.md D152). See [architecture.md §3](architecture.md) and [game-rules.md §4.1](game-rules.md).

**Inputs and readouts** — the two kinds of number in a StalkleHeads market (design §9.1). An *input* is drawn or carried and cannot be worked out from anything else: an industry's roll, a company's regime and growth roll, its revenue. A *readout* follows from the inputs: profit, EPS, the multiple, fair value, P/E. Inputs go over the network; a client works the readouts out itself with the same code (`CompanyState.derive_readouts`). Sending a readout would mean a second copy of the rule on the wire (decisions.md D176).

**Replaying a year** — a client's way of getting a StalkleHeads year: it receives the host's draws for that year and runs the second half of the year pipeline on them (`EarningsYearResolver.replay_year`), which gives exactly the host's result. Only the host rolls dice; everyone runs the arithmetic (decisions.md D178).

**Draws (of a year)** — everything random the host decided in a year: the industry rolls, each company's regime and growth roll, the squeeze roll, each NPC trader's appetite. Recorded on the year's result so a client can replay it.

**Content key** — a fingerprint of the companies, industries, traders and events a StalkleHeads match was built from, in order (`EarningsMarket.content_key`). The market travels as numbers in a fixed order, so both ends must hold the same content; a client whose key differs refuses the host's snapshot.

**Packed block** — a list of numbers sent as one typed array (`PackedInt32Array`, `PackedInt64Array`, `PackedFloat64Array`) where each number's position says what it is, instead of a dictionary per company with named keys. An eighth of the size (decisions.md D178).

**Event bags (as match state)** — what is left of each mood's shuffled bag of events this cycle. In the base game they are not sent, and are reshuffled when the host changes. StalkleHeads kept them on the market until it replaced special events with market news, whose bag is the history itself (decisions.md D177, D209).

**Sentiment used** — the market sentiment a year's prices were valued on (`EarningsMarket.sentiment_used`). By the time a snapshot is sent, `sentiment` has already moved on to next year's, so this is kept to let a client rebuild the valuation.

**Placeholder company** — a company the owner has not written yet, named by industry
and letter (*Transportation Company A*) with an obviously temporary ticker (`TRNA`).


**Ticker** — a company's short code, four or five capitals (`PLLW`, `STRYK`), shown beside its name on the StalkleHeads board (column SYM). Authored on the stalk definition (`StalkDefinition.ticker`); the base game has them too but never shows them.

**The tabs** — in a StalkleHeads match the three boards of the playing screen are replaced by four tabs: **EXCHANGE** (the board), **MARKET** (the whole market), **INDUSTRIES** and **COMPANY** (one company in depth), with **PERFORMANCE**, **MESSAGES** and **MUSIC** beside them (see PERFORMANCE tab and Messages below, and MUSIC tab). Code: `MarketTabs` (decisions.md D180).

**PERFORMANCE tab** — the StalkleHeads tab after COMPANY that shows what your own stalks cost and what they have made or lost. Code: `PerformanceTab`, `PerformanceReadouts` (decisions.md D458).

**Cost (cost basis)** — what a player paid for the stalks they still hold. "Cost basis" is the finance term; the game says COST. Selling some takes away the same share of the cost, so what is left keeps its average (**average cost**). Code: `HoldingRecord.cost` (game-rules.md §17).

**Weight** — how much of a player's stalks and cash together one stalk, or cash, is. Code: `PerformanceReadouts.weight_percent`.

**Industry group** — on the EXCHANGE board, an industry's header line (its year and average P/E) with its companies beneath. Click the header to collapse or expand it. The bond and the index sit in a group of their own, INDEX & BOND.

**HELD** — the EXCHANGE board's column for how many shares of that row you own. StalkleHeads only; the base board keeps its separate "Your Stalks" list (design §14 q1).

**Side panel (HOLDINGS / RANKINGS / DESK)** — the StalkleHeads panel to the right of the tabs. HOLDINGS lists cash, net worth and every company you hold by ticker, in the order bought, each with its move mark, a box and SELL (the base game's row); RANKINGS the players; DESK the desk's strategies and short interest. Always open on EXCHANGE, beside the board; opened by its buttons elsewhere, over the tab in a bright frame. One width, 174 px, on every page. Code: `SidePanel` (decisions.md D183, D184, D371).

**Move mark** — the small sprite at the start of a HOLDINGS line showing how that company's price moved this year: a large triangle for a surge or crash, a small one for an ordinary rise or fall, a bar for a flat year; green and pointing up, or red and pointing down. The five sizes of move are a company's news bands, where a crash or surge is 35% (`NewsSelector.company_move_band`, D429); the index's line uses the market's, where a crash or surge is 25% (`NewsSelector.market_move_band`, D401). Code: `SideHoldingRow` (D371).

**Order bought** — the order a player first bought each company they still hold, which is how HOLDINGS lists them until a heading is clicked. Selling out of a company and buying it again puts it last. It is the order of `PlayerState.holdings` (D371).

**Sort mark** — the small white triangle after the caption of the column a table is sorted by: pointing up for smallest first (or A to Z), down for largest first. Code: `SortMark` (D371).

**Table kit** — the one way every StalkleHeads table is built: a list of column widths in characters, with `CellRow` as the heading line and as every line under it, so headings stand exactly over their columns and all tables change together. See [ui-reference.md](ui-reference.md), "Tables" (D371).

**Striped lines** — a table drawn with a dark rule under each line and every other line shaded: INDUSTRIES, the MUSIC list, THE DESK, SHORT INTEREST and the Company tab's earnings table (D307, D371).

**Short figure** — a number or sum of money too long for its cell, written with K, M, B, T or Q ("12.3K", "$1.23M"; T is a trillion and Q a quadrillion, D378). It is cut, never rounded up, so it cannot overstate, and the cell's hover gives the whole figure. Code: `Palette.short_number`, `Palette.short_money` (D371).

**Company list (COMPANIES)** — the Company tab's list of every company, opened over the tab by its COMPANIES button; click one to show it. Its NPC column counts the desk's traders holding or short that company. Click a heading to sort by it. A `*` before a name means you own shares in it. Code: `CompanyPicker` (D184, D185, D191).

**Trade box** — a quantity box with **BUY** and **SELL**, on every company shown on its own in StalkleHeads. SELL is grayed when you hold none. Code: `TradeBox`, checked through `TradeContext` (D183, D184).

**YoY (year on year)** — a change measured against the same figure a year earlier, as a percentage of the earlier one. The Company tab's ledger shows the price's.

**Why the price moved** — the Company tab's ledger widget: last year's price, this year's, and every point between them attributed to earnings, multiple, industry, this event, last event faded and flow. A short squeeze's part is counted in "this event" (D412), so the six lines add up to the total. Its total is the board's CHG. Code: `LedgerWidget`.

**Earnings grid** — the Company tab's earnings table (TABLE view), drawn as a
spreadsheet: ruled cells with padding inside, every second figure line striped,
and one column per year played, up to five (decisions.md D307). The theme
variations are `GridCell`, `GridRow`, `GridRowStripe` and `GridHead`.

**The year in review** — the extra block at the top of the news panel in a StalkleHeads match: the market's move and mood, each industry's year, and the year's outliers under STALKS IN FOCUS (biggest profit growth, biggest margin decline, biggest dividend cut, what the desk piled into; renamed by D372). Code: `YearDigest`, `YearDigestPanel` (design §6.3).

**Breadth** — how many companies rose this year, out of those still trading ("11/17"). On the Market tab.

**Earnings yield** — earnings per share divided by price, as a percentage: the inverse of P/E. The Company tab puts it beside BERRY BONDS' rate, the yardstick (stalkleheads-design.md §3.8): "Earnings yield 7.1%  against BERRY BONDS at 2.8%" (decisions.md D395).

**Market share (within an industry)** — a company's revenue as a share of its industry's revenue. On the Industries tab, with its change on last year.

**Text chart** — a bar chart drawn in characters, using the font's eighth-block characters so a bar can end an eighth of a cell up. Every chart in StalkleHeads is one (decisions.md D181). Code: `TextChart`.

**Candlestick (candle)** — a chart mark for one period: a bar from the price the period opened at to the price it closed at, green if it closed higher, red if lower. Real candles also have thin "wicks" to the period's high and low; StalkleHeads' have none, because a company has one price a year (decisions.md D188).

**Split-adjusted** — a per-share figure from before a split, restated as if the split had already happened, so a chart does not show a split as a crash. Code: `MarketReadouts.per_share_adjusted` (D188).

**Readouts (on screen)** — every number the StalkleHeads tabs show that is worked out rather than stored: P/E, market share, averages, breadth. All come from `MarketReadouts` in `src/sim/`, never from a node (decisions.md D179).

**News (StalkleHeads)** — the lines a StalkleHeads year shows besides its numbers: the market news, an industry headline and an industry report per industry, the EARNINGS report and company news per company, each desk trader's chatter; and, heard at each year's end about the next, two whispers for each player, one shared and one personal (three while a company is flagged or squeezed). Only market news moves a price. Chosen by `NewsSelector`, the market news by `MarketNewsRules` (design §8, decisions.md D199-D215; rules in game-rules.md §5.1). The two reports are written by `ReportWriter`, not chosen.

**News book** — a `.tres` file in `src/data/news/` holding news lines of any kind (`NewsBook`). The game loads every one in the folder.

**Market news** — StalkleHeads' one news item a year about the market: a headline, optional words, and an optional effect - dollars added to one company, or the same dollars to every living company in one industry. Chosen by **this year's** mood and index move as they stand without its own dollars, which are then added (decisions.md D301). In the top strip and THIS YEAR'S NEWS. Replaces the base game's special events in this mode (decisions.md D209). Code: `MarketNews`.

**Same-year follower** — a news line with a `requires_same_year` list: it is drawn only in a year in which every line on the list (its **leaders**) was drawn, and in such a year it comes first for its slot. Only an earlier kind in the year may lead: market news, then headlines, then company news, then chatter. On the News Flow Chart a same-year arrow runs sideways, from the leader's right dot to the follower's left dot (decisions.md D244).

**Follow-up** — a news line with a `requires` list: it is never shown until every line it names has been shown in an earlier year, and then once each time they are shown again; whenever it may be, it comes first (decisions.md D210, D347).

**Run (of a chain)** — one telling of a chained story, from its start to every line after it. Each link plays once per run, and the start is **held** - not drawn - until the run is finished (decisions.md D347).

**Plays once** — a news line's `plays_once` checkbox: the line is shown at most once a match. On a chain's start it makes the whole story play once (decisions.md D347).

**Industry headline** — one line about an industry's year, chosen by how far it moved, under FROM THE HEADLINES on the Industries tab. Code: `IndustryReport` (its name before D212).

**Industry report** — the INDUSTRY REPORT under it, written by code from the numbers (`ReportWriter`, decisions.md D215), never by hand: how the industry moved, "again" if last year went the same way, how that compared with what was expected, then what is expected of it next year. "Energy fell again, worse than expected. Expected to rise next year."

**Company news** — one line a year about a company, under IN THE NEWS on its Company tab, chosen by its own price move. The base game's events for the eight companies it shares are these lines now (decisions.md D211). Code: `CompanyNews`.

**EARNINGS report** — the Company tab's line under EARNINGS, written by code from the numbers (`ReportWriter`, decisions.md D215): the revenue change, how it compared with what the regime led one to expect (for a company in DISTRESS, the year's loss of D384 counted in, D391), the expected growth itself in brackets (D400), then the regime in plain words. "Mafia HUD Scam's revenue fell 14%, far worse than expected (-3%). The company is in distress and losing revenue."

**Squeeze whisper / crash whisper** — a whisper that a flagged company is about to be squeezed, or that a squeezed one's jump is about to come off. Both are from a Questionable source; the crash whisper is heard as often as the squeeze is likely to end next year, so more as its shorts cover, and can be wrong. Either comes on top of the two ordinary whispers; its outcome is whether it happened (decisions.md D214, D218, D219).

**Whisper** — a rumor about a company or an industry, heard at the end of a year (from year 1; none in year 0) and about **the next year**: whether a company's value, or an industry's year, will fall sharply, fall, rise or rise sharply (decisions.md D249; before it, against what everyone expected). A whisper never says holds (D364). Two a round for each player, one **shared** and one **personal**, on the Market tab with their sources, and on the Company tab of a company they name or its industry. A whisper can be wrong, and how often depends on its **source** (decisions.md D205). Resting the mouse on its words says plainly what it claims (D239).

**Source (of a whisper)** — who a whisper came from, which says how far to trust it, shown with the source's name (D252): Rock Solid, Credible, Hit-or-miss, Questionable or Gossip. Rock Solid tells the exact outcome 65% of the time, unless the year ends flat, and is never far out; Gossip tells it 10% of the time. Its tooltip says how often the direction is right: from Rock Solid 87% to Gossip 35% (decisions.md D443). The good sources are heard less often: Rock Solid 5%, Credible 10%, Hit-or-miss 25%, Questionable and Gossip 30% each (decisions.md D253). The table is in game-rules.md §5.1; the code is `WhisperRules`.

**Shared whisper / personal whisper** — of the two ordinary whispers a player hears each round, the shared one is heard by every player and the personal one by that player alone, about a different subject. Nothing on screen says which is which; players find out by comparing notes (decisions.md D245, D246).

**Reputation (of a source)** — since decisions.md D304, the word a whisper source has now, earned from how its whispers came out: it falls a word fast after a miss and climbs slowly. The word is the truth: it sets how far the source bends whispers and how often it is heard. One record for the match. The code is `SourceReputation`.

**Source name** — each of the five whisper sources is one person with a name, the same every match, shown above its word (decisions.md D252). The person starts at the rating it is named for; its word can then move (D304). Placeholders `A. Whisper` (Rock Solid) to `E. Whisper` (Gossip) until the owner writes them. They are set in a news book's Whisper Source Names, one box per starting rating (D305). Each also has a full name, shown when the mouse rests on the short one, with its rating and, if moved, the rating it started at (D306).

**Display name / full name (whisper source)** — the two names a whisper source
may have (D306): the short **display name** shown above its word beside every
whisper, and an optional **full name** shown in the tooltip when the mouse rests
on the short one. Both are content, in a news book's Whisper Source Names.

**Value (of a company, in a whisper)** — its fair value times its shares: what the price would be before market news, trading and any squeeze, for the whole company, so a split does not change it. A company whisper is about how it moves next year (decisions.md D249).

**Whisper history** — every round of whispers so far, opened with VIEW HISTORY on the Market tab, each with what really came of it once its year has been played (decisions.md D206). It shows the shared whispers and the player's own personal ones, never anyone else's (D247).

**Kept draws** — next year's industry swings and every living company's regime and growth roll, drawn a year early and kept on the market (`KeptDraws`, `EarningsMarket.next_draws`) so a whisper can foretell them. The odds are the same as drawing them in their own year (decisions.md D205).

**Movement condition** — a news line's extra requirement that an industry or a company moved a certain way that year: a named one, or the line's own subject (**its own**) or that subject's industry. A line keeps a list; any one that holds is enough, and none asks for nothing. Shown in the News Flow tab as **Move Conditions** in the details panel and `Needs:` on a box. Market news reads this year's moves without its own dollars; a whisper reads the year just played (decisions.md D302). Code: `MoveCondition`, `NewsMoves`.

**Move band** — a move sorted into CRASH, DOWN, FLAT, UP or SURGE, at -15, -3, +3 and +15 percent. Market news uses the index's move, with the market's own CRASH and SURGE edges at -25 and +25 (D401); company news a company's move, with its own edges at -35 and +35 (D429); industry headlines and industry reports the industry's, at 15. A news line fits a **set** of move bands, its `moves`: one checkbox per band, none ticked for any (decisions.md D242). A whisper's `outcomes` is the same kind of set, of outlook bands: Falls sharply, Falls, Holds, Rises and Rises sharply (D249).

**Any company of an industry** — company news or a company whisper written for every company of one industry and no other: "any Energy company". Its field is `industry_id` on company news and `subject_industry` on a whisper; its company is left empty. It is drawn after a line for the company itself and before one for any company (decisions.md D243).

**Surprise band** — how a company's revenue growth compared with what its regime leads one to expect: MUCH WORSE, WORSE, AS EXPECTED, BETTER or MUCH BETTER, 3 and 8 points either side (decisions.md D202). What the EARNINGS report says. Whispers used it until D249.

**Token** — a word in braces in a news line, filled in when the line is shown: `{company}`, `{industry}`, `{trader}`, and chatter's `{bought}`, `{sold}`, `{shorted}`, `{covered}`. The chat calls the same thing a slot; text-slots.md lists both.

**Coverage slot** — one line the owner's list needs: one kind of line, for one company or industry, for one move (or whisper outcome). The content coverage page shows each as written, generic, placeholder or missing, or as a dash where the list needs none (D355). Not the same as a text slot (`{company}`, in [text-slots.md](text-slots.md)) or a chat reply's slot (its topic and case). Decisions.md D346.

**News inbox** — `src/data/news/news_inbox.tres`, the book where lines written from the phone page wait until **File away inbox** in the News Flow tab moves each to its own book (decisions.md D356).

**Remote news editor / news page** — the web page, on GitHub Pages, that writes news lines for coverage cells, and the desk traders' chat replies (D441), from a phone. Lines are saved on the phone and sent in batches; GitHub writes and checks them with the game's code (development.md, "Writing news from a phone"; D356, D357).

**Ready line** — a line saved on the phone page and not yet sent. **Send all** sends the ready lines as one batch (D357).

**Slot template** — the new, empty line `SlotTemplates` makes for one coverage slot, with every field but the words set (D356).

**Pair (of news lines)** — a company news line joined by Requires Same Year to one market news line for the same company, and to nothing else. Unlike other linked lines, both count on the content coverage page (decisions.md D346).

**Placeholder line** — a news line nobody has written yet: the category in capitals, a colon, and the conditions it was chosen for (`INDUSTRY REPORT: energy, down`), so it says on screen which line is missing (design §8.3).

**MUSIC tab** — the StalkleHeads tab after MESSAGES that plays the soundtrack: one player for the whole match, which anybody can control and everybody hears, each at their own volume (docs/music-player-plan.md). Its icon on the tab mutes and unmutes.

**Level meter** — the bars at the top of the MUSIC tab's middle column that move with the music, loudest band by band; flat when this machine hears nothing (decisions.md D292).

**LO-FI** — the MUSIC tab's bitcrusher, below the equalizer: fewer bits make the music gritty, a lower sample rate makes it metallic. This machine only (decisions.md D296, D297).

**Equalizer (EQ)** — the ten bands below the level meter that turn bass, middle and treble up or down for this machine only, with ON and presets; Flat resets it (decisions.md D293).

**Soundtrack catalog** — `assets/audio/soundtrack_catalog.tres`: every track's file name and length, committed in place of the MP3s themselves, which are not in the repository (decisions.md D287).

**The deck** (`MusicDeck`) — the music player's state and rules: the order of the list, the current track, playing/paused/stopped, how far in, shuffle. The host's deck decides; every client's is a mirror (D289, D290).

### Margin terms (built; in every StalkleHeads match with Loans on)

These come from [margin-trading-study.md](margin-trading-study.md), a study for
StalkleHeads whose option (b) the owner accepted (decisions.md D265-D270). The rules
are `MarginRules` (phase M1). Since phase M4 a StalkleHeads match created with
**Loans** on has a margin account instead of loans (D274).

**Trading on margin** — buying stalks partly with borrowed money, where the loan is
secured by what you hold rather than repaid on a schedule. The loans were meant to
stand in for it (study §1).

**Margin account** — the study's option (b), built: the one line of credit a
StalkleHeads player has instead of a loan. No term, no minimum payment, interest only,
and a forced sale if prices fall too far. Code: `MarginRules`.

**Margin owed** — what a player has borrowed on margin, plus unpaid interest. One
whole number. Real brokers call it the **debit balance**.

**Equity** — cash plus the value of holdings minus margin owed. The same figure as net
worth; the margin rules talk about it as a share of holdings.

**Leverage** — holdings value divided by equity. 1 means no borrowing; the study
recommends at most 1.5; real United States rules allow 2.

**Buying power** — cash plus whatever could still be borrowed. What BUY could spend.

**Buy on margin** — the switch in the margin account dialog that lets BUY spend
buying power rather than only cash (D268). Off at the start of every match. The first
BUY that borrows asks first, unless the player ticked **Don't show again**.

**Initial margin** — the share of a purchase a player must pay from their own equity.
In the study it is written as a borrowing limit: margin owed at most 50% of equity,
which is the same as 1.5x leverage.

**Maintenance margin** — the lowest equity may fall to, as a share of holdings value,
before a margin call: 30% in the study.

**Margin call** — the state of a player whose equity has fallen below maintenance at a
year end. They have the next trading window to sell and repay until equity is back to
40%; otherwise stalks are sold for them. Selling settles it as surely as repaying,
since sale money counts in equity and not in holdings. Code: the flag
`PlayerState.margin_call` (called at the last year end) and `MarginRules.is_in_call`
(the flag, and equity still below 40%), D273.

**Settled** (a margin call) — equity back to 40% of holdings, or nothing owed. A
settled call buys nothing that would take equity below 40% again until the next year.

**Forced sale (forced liquidation)** — the sale made for a player whose margin call was
not cleared: largest holding first, at the prices the player saw, before the next
year's prices are set.

**SOLD FOR THE MARGIN CALL (margin sale report)** — the panel shown after a year
whose start made a forced sale for this player: each sale (`TEAM: 50 shares at
$181, $9,050`), then the total, with a **Don't show again** box. READY's question
in an open call lists the same sale in advance, from the same plan
(`MarginRules.forced_sale_plan`, worded by `MarginSaleText`; decisions.md D311,
D312). Turned back on from the margin account dialog's "Show what a margin call
sold" switch.

**Wiped out** — margin owed at or above everything the player has at a year end. The year it happens, YOU WERE WIPED OUT shows what each holding was worth at the year's start and end against what was owed.
Everything is sold, the rest is written off, and the player is bankrupt, as a third
missed loan payment makes them now.

**Collateral** — what secures a loan. On margin, the holdings and cash in the account.

---

## Financial terms

The words of real finance that the game shows a player, each with a standard
definition and then what it is in the game. This section is the source for the
in-game glossary, the escape menu's GLOSSARY page (decisions.md D415), whose
text in `src/ui/glossary_list.gd` repeats it by hand. Change one, change the other.
A term here that has a tooltip in the game can be reached from it: the
pointer becomes Windows' help cursor and a right-click opens the glossary at
the term (D416, D423). The sections above
and below define the game's own rules; where one of them already covers a term,
the entry here points at it and does not repeat it.

**Where the definitions come from.** A definition in quotation marks marked
(SEC) is copied word for word from the glossary of Investor.gov, the investor
education site of the United States Securities and Exchange Commission
(<https://www.investor.gov/introduction-investing/investing-basics/glossary>,
read on 2026-12-13), except that quotation marks inside a definition are
written as single ones. The SEC's own site says: "Information presented on sec.gov
is considered public information and may be copied or further distributed by
users of the web site without the SEC's permission", and asks for the SEC to be
named as the source and for its seal and logos not to be used
(<https://www.sec.gov/about/privacy-information>). That statement is about
sec.gov; Investor.gov is the SEC's site too, but its own disclaimer page says
only that its content is not legal advice. Nobody with legal training has
checked this. A definition marked (ours) had no entry in that glossary and was
written for this project in plain words.

**Every heading is the standard term** (decisions.md D428). Where the game
shows a different word for the same thing (SYM for ticker, total worth for
market capitalization), the entry's "In the game" line says so. A term with
nothing in the game behind it is not listed (D418).

No accounting body's definitions are used. Those of the FASB, the AICPA and the
IFRS Foundation are their own copyrighted publications.

### Shares and companies

**Stock** — "A share of stock is an instrument that signifies an ownership
position (called equity) in a corporation, and a claim on its proportional share
in the corporation's assets and profits." (SEC) *In the game:* a stock is called
a **stalk**, the game's pun on the word. One stalk is one share of one company.
See **Stalk**.

**Share** — one unit of a company's stock. (ours) *In the game:* the same thing
as one stalk. The screens say "shares" for a count ("How many shares you own")
and "stalks" for the things themselves ("Your Stalks").

**Shares outstanding** — all the shares of a company that exist, whoever holds
them. (ours) *In the game:* every StalkleHeads company has a fixed number, which
doubles when it splits. Earnings per share, the company's total worth and its
short interest percent are all worked out from it. See **Company**.

**Ticker** — "Each publicly traded common stock in the U.S. receives a short
abbreviation that identifies it, known as its stock symbol or stock ticker
symbol." (SEC) *In the game:* the SYM column. See **Ticker** under StalkleHeads
terms.

**Stock market** — "A general term for the organized trading of stocks through
exchanges, over-the-counter, and computerized trading venues." (SEC) *In the
game:* the board of stalks; in StalkleHeads, the EXCHANGE tab.

**Investor** — someone who owns shares in a company. (ours) *In the game:*
INVESTORS on a company's page lists the players who hold it.

**Market capitalization** — "Market capitalization is the value of a corporation
determined by multiplying the current public market price of one share of the
corporation by the number of total outstanding shares." (SEC) *In the game:*
the tooltips call it a company's "total worth (price times shares)". The index
moves by the change in it across every company. See **Index move** and **Value
(of a company, in a whisper)**.

**Stock split** — "An increase in the number of shares of a corporation's stock
without a change in the shareholders' equity. Companies often split shares of
their stock to make them more affordable to investors." (SEC) *In the game:*
automatic, two for one, when a price rises above 150 (above 300 in
StalkleHeads). See **Split** and **Split-adjusted**.

**Bankruptcy** — being unable to pay what is owed; for a company, the point at
which its shares may become worthless. (ours) *In the game:* a stalk whose
price reaches 0 fails and its holders lose their shares; a player can go
bankrupt too. See **Bankrupt (a stalk)** and **Bankrupt (a player)**.

### What a company earns

**Revenue** — "The total amount of money, or gross income, generated by a
company from selling its goods and services." (SEC) *In the game:* the Revenue
line of a StalkleHeads company's EARNINGS grid.

**Expenses** — what it costs a company to run. (ours) *In the game:* revenue
less profit; the Expenses line of the grid.

**Profit** — "Revenue minus cost; money made on a transaction." (SEC) The SEC's
glossary files a company's profit under **net income**: "The profit earned by a
company after all expenses and taxes have been deducted from revenue." *In the
game:* the Profit line of the grid. There are no taxes.

**Earnings** — another word for a company's profit. (ours) *In the game:* the
EARNINGS table and the Earnings line of WHY THE PRICE MOVED both mean profit.

**Profit margin** — profit as a share of revenue, in percent. (ours) *In the
game:* the Margin line of the grid. Not the same thing as **trading on margin**.

**Earnings per share (EPS)** — "A public company's net profit divided by the
number of its common shares." (SEC) *In the game:* see **Earnings per share
(EPS)** under StalkleHeads terms.

**Price-earnings (P/E) ratio** — "A company's P/E ratio is a way of gauging
whether the stock price is high or low compared to the past or to other
companies. The ratio is calculated by dividing the current stock price by the
current earnings per share." (SEC) *In the game:* the P/E columns and charts,
the industry P/E and the Market P/E. A company with no earnings shows no figure.
See **Multiple**.

**Dividend** — "A portion of a company's profit paid to shareholders." (SEC)
*In the game:* paid once a year for every share held. See **Dividend**,
**Dividend in tenths** and **Payout policy**.

**Yield** — "The annual percentage rate of return earned on a bond calculated
by dividing the coupon interest rate by its purchase price." (SEC) More widely,
what an investment pays in a year as a percentage of its price. *In the game:*
BERRY BONDS' rate, and a company's **earnings yield**.

### The market as a whole

**Market index** — "A measurement of the performance of a specific 'basket' of
stocks considered to represent a particular market or sector of the U. S.
economy." (SEC) *In the game:* Index level on the MARKET tab: the whole market
as one number. See **The index**.

**Mutual fund** — "A mutual fund is an SEC-registered open-end investment
company that pools money from many investors. It invests the money in stocks,
bonds, short-term money-market instruments, other securities or assets, or some
combination of these investments." (SEC) *In the game:* My Mutuals and Me Inc.
is named for one.

**Index fund** — "An index fund is a mutual fund, exchange-traded fund (ETF), or
unit investment trust (UIT). These funds follow a passive investment strategy
designed to achieve approximately the same return as a particular index before
fees." (SEC) *In the game:* My Mutuals and Me Inc. in StalkleHeads. Buying it
is buying the whole market. See **The fund**.

**Bull market** — "A time when stock prices are rising and market sentiment is
optimistic. Generally, a bull market occurs when there is a rise of 20% or more
in a broad market index over at least a two-month period." (SEC) *In the game:*
a single year is called bull or bear, with no 20% test. See **Mood**, **Bull
year** and **Derived mood**.

**Bear market** — "A time when stock prices are declining and market sentiment
is pessimistic. Generally, a bear market occurs when a broad market index falls
by 20% or more over at least a two-month period." (SEC) *In the game:* see
**Bear year**.

**Momentum** — the tendency of a price that has been moving one way to keep
moving that way for a while. (ours) *In the game:* the year in review's
"momentum" figure is last year's whole-market move carried into this year. See
**Sentiment**.

### Bonds, borrowing and interest

**Bond** — "A bond is a debt security, similar to an IOU. Borrowers issue bonds
to raise money from investors willing to lend them money for a certain amount of
time." (SEC) *In the game:* BERRY BONDS FROM DIE HARD. Its price never moves and
it pays its holder every year. Its rate is lower when the market is high and
higher when the market is low. See **Static stalk**, **Bond rate** and
**Yardstick**. Economists call such a rate the risk-free rate; the game does
not use the phrase.

**Interest** — "The price paid for borrowing money. It is expressed as a
percentage rate over a period of time." (SEC) *In the game:* charged on a loan
and on money owed on margin. A loan's 6% is compound: charged on the interest
already added too. See **Loan**.

**Default** — "A failure by an issuer to pay principal or interest when due, or
to fulfill other obligations, such as reporting requirements." (SEC) *In the
game:* a player's third missed loan payment. See **Missed payment** and
**Default** under Game terms.

**Net worth** — everything a person owns less everything they owe. (ours) *In
the game:* the score. See **Net worth** under Game terms.

### Margin and short selling

**Margin account** — "A 'margin account' is a type of brokerage account in
which the broker-dealer lends the investor cash, using the account as
collateral, to purchase securities. Margin increases investors' purchasing
power, but also exposes investors to the potential for larger losses." (SEC)
*In the game:* see **Trading on margin** and the Margin terms above, which also
define **equity**, **leverage**, **buying power**, **initial margin**,
**maintenance margin**, **collateral** and **forced sale**. The SEC's glossary
has no entry of its own for those.

**Margin call** — "If you buy on margin and the value of your securities
declines, your brokerage firm can require you to deposit cash or securities to
your account immediately, or sell any of the securities in your account to cover
any shortfall, without informing you in advance." (SEC) *In the game:* see
**Margin call**.

**Short sale** — "A short sale occurs when you sell stock you do not own.
Investors who sell short believe the price of the stock will fall." (SEC) *In
the game:* see **Selling short / a short**, **Short interest** and **Short
squeeze**. The SEC's glossary has no entry for short interest or for a short
squeeze.

---

## Code terms

**The simulation** / **the sim** — everything in `src/sim/`. The game's rules as plain
objects, with no nodes, no scene tree and no networking. The central architectural
rule is that this layer never depends on anything above it.

**Pure logic** — code that computes a result from its inputs without touching the
scene tree, the filesystem, the network, or global random state. All the economy rules
are written this way so they can be tested headlessly.

**Host migration** — carrying a match or lobby on when the host leaves, instead of
sending everybody back to the title screen. Steam hands lobby ownership to another
member by itself, so the game only has to ask Steam who the owner is now and act on
it. See [decisions.md D104](decisions.md).

**Migration notice** — the words over the frozen screen while a match moves to a
new host (`MigrationNotice`): "Migrating to new host..." until Steam names one,
then "<name> will now host. Migrating...". See [decisions.md D337](decisions.md).

**Taking over** — what the player Steam promotes does: `HostSession.take_over` wraps
that player's own copy of the match in a `MatchAuthority` and starts hosting it. The
copy is already complete, so nothing is asked of anybody.

**Reclaiming a seat** — a returning player being put back into the slot they were
playing. Note that it is not the position they *left*: the match went on paying and
charging it while they were gone, so what they get back is whatever it has become.
Matched by Steam ID, because a display name is typed in by whoever is connecting.
See [decisions.md D105](decisions.md) and [D110](decisions.md).

**Away** — a player whose connection has gone while the match carries on. They
are **still in the match**: paid their dividends, split and bankrupted with their
stalks, charged their loan, ranked in the standings and able to win. The one
thing being away changes is that the year does not wait for them. See
[decisions.md D110](decisions.md) and [game-rules.md §4.6](game-rules.md).

**Vacated** — what "away" used to be called, when a dropped player was taken out
of `state.players` and so out of the economy as well as out of the ready gate.
The word is gone from the code; it survives here because
[decisions.md D47](decisions.md) is written in it.

**Rejoining** — getting back into a match you dropped out of, from **REJOIN GAME**
on the title screen. The whole mechanism is a Steam lobby id written down when the
match starts (`user://last_match.cfg`): a match in progress is unlisted but still
joinable, so the remembered id is a working door. The button is shown only once
Steam has confirmed the lobby is still a game being played, and the host decides
whether the arrival gets their seat. See [decisions.md D111](decisions.md) and
[D115](decisions.md).

**Rematch** — playing again with the same people, without going back to the title
screen. The host reopens the lobby on a finished match, with the same settings and
a new seed, and whoever wants another game joins it; whoever does not is simply not
in the next match, and nothing waits on them. Not in the original, which ends a
match with `Quit Game` and nothing else. See [decisions.md D124](decisions.md).

**Lobby state** — the `state` key a Steam lobby carries, which is how the game
says what the lobby *is* without anybody joining it. `open` is a lobby waiting to
start and is the only value the browser lists; `playing` is a match under way,
unlisted but still reachable by somebody coming back; `over` is a match that has
finished, which matters because the lobby outlives it — everybody is still in
there reading the result screen. See [decisions.md D106](decisions.md) and
[D115](decisions.md).

**The stream position** — how far a match's random number generator has run, as
distinct from its seed. A match is reproducible from the seed *plus* the number of
draws taken off it, so a new host adopts the position rather than reseeding, or it
would deal the match's own past out a second time.

**Price model** — a swappable strategy for how a base-game price moves. The current
one (`RandomRangePriceModel`) is the faithful port. StalkleHeads did not swap in a
model here: it replaced the whole year pipeline (`EarningsYearResolver`), so
`PriceModel` is used by the base game only.

**Content** — the authored game data, stored as `.tres` resource files: the ten
stalks and their ninety events in `src/data/stalks/`, and StalkleHeads' companies,
industries, desk traders, news books, trader chat lines and short squeeze in
`src/data/companies/`, `industries/`, `traders/`, `news/`, `chat/` and `squeeze/`. Distinct from code; a new stalk is
new content, not a new feature.

**Content library** — `ContentLibrary`, the only thing that reads the content
directory. It loads every stalk in a deterministic order, validates the whole set, and
builds a fresh market from it. Always returns a library; callers check `is_valid()`.

**Validator** — the checks `ContentLibrary` runs on load: duplicate ids, missing
fields, inverted ranges, events targeting the wrong stalk, events in the wrong mood
list, events on a static stalk. It exists because a typo in an event's target id would
otherwise produce an event that silently never fires.

**The bag** — how special events are drawn. Each mood has a shuffled bag that is drawn
from without replacement, refilled only once empty, so an event cannot repeat until
every other event in its pool has been seen.

**Year result** — an immutable record of everything one year advance did
(`YearResult`). Used four ways: the UI animates from it, the host broadcasts it,
tests assert on it, and the list of them is the match history.

**Match history** — the list of every `YearResult` so far, recorded from Year 0. Kept
because this information cannot be reconstructed later; it is what the charts and
year-over-year figures read.

**Determinism** — the property that the same settings, the same seed and the same
player actions always produce an identical match. Enforced by using integers for all
money and taking all randomness from an injected generator. See
[architecture.md §8](architecture.md).

**Golden record** — a whole seeded match written down year by year as plain text
and pinned by its sha256 hash, so that a change moving every match the same way,
which a test comparing two runs cannot see, fails. There are two:
`tests/unit/test_golden_history.gd` for the base game (a 99-year match, D127) and
`tests/unit/test_stalkleheads_golden.gd` for StalkleHeads (a 10-year match with
margin on, D323). **Re-pinning** one, recording a new hash, is a decision with its
own decisions.md entry. See [testing.md](testing.md).

**Injected RNG** — a `RandomNumberGenerator` passed in as an argument rather than
created on the spot or taken from Godot's global functions. Non-negotiable: global
`randi()` would make the game untestable.

**Session** — the abstraction over "who is playing and who is allowed to do what", and
the only thing the UI talks to. `LocalSession` plays offline, `HostSession` is
authoritative over a networked match, and `ClientSession` joins one. A Node, because
the networked ones need to issue RPCs. See [architecture.md §5](architecture.md).

**Authority** — `MatchAuthority`, the single place a match is allowed to change. It
validates an action, applies it, and returns a rejection reason or an empty string.
Pure: no nodes, no signals, no peers. Both `LocalSession` and `HostSession` own one,
which is why offline and hosted play cannot resolve an action differently.

**Replica** — the copy of the match a client holds. It is overwritten from the
host's snapshots and never computed locally. **Complete since 2026-11-18** (D105):
every player's cash, holdings with amounts, and loan schedule, so a client can
carry the match on if the host leaves. Holding a figure is not being able to
change it: the host still validates every request.

**Snapshot** — one encoded copy of the whole match. The host builds one and sends
the same one to every client (`StateSync.encode_state` takes no recipient). What
keeps a replica current. See [architecture.md §5.3](architecture.md).

**Redaction** — *no longer done.* Until 2026-11-18 a snapshot left out a rival's
cash, share counts and loan schedule as it was encoded. D105 ended it, because a
new host has to continue the match from a client's copy. What the screens choose
not to show - share counts in the Investors lists and the rankings tooltip (D103,
D336) - is a choice about the screen, not about the wire.

**Slot** — a player position in a networked match. Slots are **created as players
arrive**, not declared up front, and the roster is whoever is present when the host
presses Start (decisions.md D48). A peer that drops before Start is forgotten,
because there is nothing to keep; one that drops afterwards stays in the match and
is marked away (D110).

**Roster** — every slot in a match, in the order they were seated. It is
`state.players`, and `HostSession.roster()` is the same list; there were once two
of them, differing only by who had dropped (D110). Its order says nothing about
roles — after a migration the host who left is still first in it, which is why
`hosted_by` exists (D109).

**Lobby** — the waiting room between the menu and the board. Shows who is here and
who is ready; only the host gets a Start button. One screen serves both sides, since
the difference is entirely about what you are allowed to do.

**Pending yeehaw** — the one outstanding request for a yeehaw, held as match
state rather than fired and forgotten. It is what lets a single button read "Can I
Get a Yeehaw?" until somebody asks and "Give Yeehaw" afterwards. Cleared when the
year advances. See decisions.md D52.

**Kick** — the host removing a player from the lobby. Exists because Start waits
for everybody to be ready, so somebody who has wandered off would otherwise hold the
lobby shut; a person can tell the difference between slow and gone, and a rule
cannot. Lobby only. See decisions.md D49.

**Introduction** — the first thing a joining client sends: the name the player typed.
The host creates their slot when this arrives rather than when the socket connects,
so a player never appears under a placeholder name.

**Peer id** — the number Godot assigns each connected machine; the host is always 1.
The host maps peer ids to slots, and derives *who is acting* from the sender's peer
id rather than trusting anything in the packet.

**Pre-check** — a `why_not_*` call on the session that the UI uses to gray out or
red-flag a control *before* anything is sent. It runs the same validation function
the authority runs, so it can never disagree with enforcement. Presentation only: a
client is never a second source of truth.

**Palette** — `src/ui/palette.gd`, the single source of truth for color. The shared
Theme is generated from it. Also holds the money and signed-change formatters, so
every figure on screen is written the same way.

**TermTips** — `src/ui/term_tips.gd`: the tooltip text that explains the game's
terms (P/E, equity %, buying power...), and `TermTips.fit`, which wraps any
tooltip at 36 characters (`MAX_CHARS`) so it sits under the pointer instead of
running off the screen. Every `tooltip_text` in `src/` goes through `fit`, and
`tests/unit/test_conventions.gd` checks it (decisions.md D309).

**Theme type variation** — Godot's mechanism for naming a look (`Heading`, `Numeric`,
`Bull`, `Card`, `PrimaryButton`) that a control opts into. How this project styles
things without per-node color overrides.

**Look lock** — `tests/unit/test_look_lock.gd`, the test that fails when the
interface's look changes. For every control on every StalkleHeads tab, side panel
page, the NEWS panel and the base game's board it records the control's place and
Theme style, its position and size, and for headings and buttons the words and
their color, and compares them with `tests/fixtures/look_lock.txt`. It plays two
matches and keeps only what both show, and reads its own fixed copy of the news,
companies and traders (`tests/fixtures/fixed_content/`), so a match's figures
and newly written content do not fail it. A difference nobody asked for is a fault
in the change; the record is rewritten only when every difference was asked for
(decisions.md D390, D402, D404).

**Shot tool** — one of `tools/*_shot.tscn`: a scene that runs the real game from a
seeded match and shows one screen after another, so a layout can be looked at
rather than only asserted about. Most write each frame to a PNG with Godot's Movie
Maker (`--write-movie`); `crt_screens_shot` saves its own pictures. Each script's
header gives the PowerShell command and which frame shows what. Used to render a
screen before and after a UI change, and for mockups; a new one is added only for
a screen none of them reaches.

**Widget** — a small reusable UI scene under `src/ui/widgets/`: one board row, one
holdings row, one standings row, the loan panel. A widget displays what it is given
and emits intent outward; it knows nothing about the session or the screen holding it.

**Screen host** — `Main`, the node that holds exactly one screen at a time and moves
between the menu, the playing screen and the result screen. It owns the session, so a
finished match's state outlives the screen that displayed it. Screens emit intent and
know nothing about each other.

**Header mode** — a row widget configured by `configure_as_header()` to be the column
header above its own list. Sharing the scene is what guarantees the header's columns
cannot drift out of alignment with the rows'.

**Year summary** — the one-line digest under the special event reporting dividends,
splits, bankruptcies and loan interest. These all happen in the simulation and were
invisible until Phase 4, which made a doubled share count look like a bug.

**Host-authoritative** — the design where one machine owns the simulation and decides
every number. Clients request actions and receive results; they never compute
economics themselves.

**Yeehaw** — see the game term above. In code it is the first networked feature,
chosen because it needs a request, an authority check and a broadcast while being
incapable of corrupting the economy.

**Steam lobby** — Valve's matchmaking object: a small named room with metadata
and a member list, which other players can find or be invited to. It is not the
game's own lobby screen, though the two appear together: the Steam lobby is how
peers find each other, and the lobby screen is what they see once they have.

**Messages** (the MESSAGES tab) — private, text-only messages between the players
in a match, in StalkleHeads. Not part of the game: the host passes each one to its
one recipient and keeps nothing, and every machine keeps its own conversations in
memory (`MessageBook`). See decisions.md D192.

**Note** (messages) — a message to yourself, opened by clicking your own name on
the MESSAGES tab. Kept on your machine and never sent.

**Unread dot** — the small square on the MESSAGES tab and beside each name in its
player list: gray when nothing is unread, yellow when something is. The same shape
as the ready mark in the rankings (`StatusDot`).

**ALL PLAYERS** (messages) — the room at the top of the MESSAGES tab's list:
every message written in it goes to everybody else in the match. See decisions.md
D195.

**Chat room** (messages) — a named chat with a chosen set of players, made by
one of them, who invites and removes; anybody in it may leave. Its id starts with
`#` (`#r1`, `#r2`...). The host keeps who is in each. A name is at most 24
characters; a player may run 10 rooms and a match holds 20 (`ChatRooms`).
Listed under CHAT ROOMS, between PLAYERS and DESK. Offline there are none. See
decisions.md D279-D286 and [messages-chatrooms-plan.md](messages-chatrooms-plan.md).

**Admin** (chat room) — the member who runs a room: its creator, then, if they
leave, the member who joined earliest ("Y is the Admin now."). Only the admin
invites and kicks. Marked "Admin" in the MEMBERS box (decisions.md D282, D286).

**Chat bar** (messages) — the bar along the top of each chat: a 16 x 16 square
in a green frame (a Steam portrait, the first letter of the name, the robot for
a desk trader, or A for ALL PLAYERS and a room), the name, a faint word after it
such as "(away)" or a desk role, and the chat's buttons: BLOCK or UNBLOCK for a
player, MEMBERS and LEAVE for a room (decisions.md D275, D282-D286).

**MEMBERS box** (messages) — the small box a room's MEMBERS button opens, pinned
to the top right of the room's lines: who is in the room, with KICK and INVITE
for the admin, and CLOSE (decisions.md D282, D283).

**Blocked** (messages) — a player whose messages this machine drops, set with
BLOCK at the top of their chat. Silent: nobody else, the blocked player included,
is told. Shown grayed in the list with "(blocked)". See decisions.md D196.

**Relay** (messages) — what the host does with a message from one client to
another: works out who sent it from the connection, checks and cleans it, and hands
it to the recipient alone. See architecture.md §5.8.

**Transport** — what physically carries network messages. Godot's
`ENetMultiplayerPeer` first, Steam's relay later. Deliberately separate from the
session layer so Steam is a swap rather than a rewrite.

---

## Godot terms worth knowing

**Node** — the basic building block of a Godot scene. Everything on screen is a node.

**Scene** (`.tscn`) — a saved tree of nodes. Godot scenes are plain text, which is why
they can be hand-written and reviewed in a diff.

**Resource** (`.tres`) — a saved data object. Used here for authored content: stalk
definitions and special events, and StalkleHeads' companies, industries, traders,
news and chat lines (see **Content**).

**Control node** — Godot's UI node type. This entire game is `Control` nodes; there is
no 2D sprite work and no 3D.

**Autoload** — a singleton registered in `project.godot` and available globally. Used
for services, never for game rules.

**Signal** — Godot's built-in event mechanism. A node emits a signal; listeners decide
what to do. The way this project avoids nodes reaching into each other.

**`@onready`** — an annotation that resolves a node reference once the scene is ready,
rather than repeatedly at runtime.

**GDScript** — Godot's own scripting language, used throughout this project.
Python-like syntax, optional static typing (mandatory here).

**GUT** — Godot Unit Test, the testing framework. Version 9.7.1, matched to Godot
4.7. See [testing.md](testing.md).

**`--headless`** — a command-line flag that runs Godot with no window. How the tests
run, and how a build server would run them.

**Shader** (`.gdshader`) — a small program the graphics card runs once for every
pixel it draws. This project has exactly one, the optional CRT effect.

**`CanvasLayer`** — a node that draws its children on a separate plane, above or
below everything else according to its `layer` number. It is not a `Control`, so no
container lays it out. Used here for the development panel, which must float over
whatever screen is showing. The CRT effect used to be one; it is now a material on
the control that shows the game (`src/ui/crt_overlay.gd`).

**`SubViewport`** — a viewport inside the scene tree rather than the window. The
whole game is drawn into one, 640x360, so the finished picture is an ordinary
texture that an effect can read. See decisions.md D96.

**`SubViewportContainer`** — the control that shows a `SubViewport`. It does the
enlarging, and it transforms mouse coordinates into the viewport so nothing in
the game has to.

**Integer scaling** — enlarging the picture by a whole number only. At 2x every
source pixel is a 2x2 square; at 2.5x some would be three screen pixels wide and
some two, which makes a letter's strokes uneven.

**Letterboxing** — the black bars left when the picture cannot fill the window.
Here they appear whenever the window is not a whole multiple of 640x360.

**Marquee** — a label that scrolls its text sideways, by whole characters, when
it is too long for its column. Hover to start it, click to pin it. Stalk names
use it (`MarqueeLabel`).

**Scrolling label** — the same idea down the page instead of across: a block of
wrapped text that creeps a line at a time when there is more of it than the
panel reserves. The three longest special event descriptions use it
(`ScrollingLabel`, decisions.md D100).

## CRT terms

The optional CRT effect (decisions.md D94) borrows the vocabulary of the
cathode-ray tube televisions it imitates. None of these are Godot terms.

**CRT effect** — the whole thing: the tick box in Settings that draws the game as
though it were on an old television. Off unless a player asks for it.

**Jiggle Physics** — a gag setting, off unless a player ticks it: whatever
was clicked or scrolled sways like jelly for half a second, and the elements
near it sway too, more weakly, by a strength set on the slider beside the box. Only the picture moves; every control stays where it is
(decisions.md D433 to D435). Not a CRT term, but drawn by the same
material slot, which is why it is here.

**Colorblind Mode** — a setting, off unless a player ticks it, that shows the
game's reds as magentas, so that a player who cannot tell red from green can tell
a fall from a rise (decisions.md D456). Not a CRT term either; it shares the same
material slot.

**Scanline** — one horizontal sweep of the electron beam. On a real tube the lines
have gaps between them, which is the faint horizontal banding the effect draws.
Here each line is a **beam** whose width depends on its brightness (D341): a dim
line is narrow and leaves a dark gap, a bright one spreads and nearly fills it, so
the banding shows in dark areas and fades across bright text.

**Barrel warp** — the gentle outward bulge of a tube's glass, which makes straight
lines near the edges bow. Here it is a distortion applied to where each pixel is
read from.

**Vignette** — the darkening towards the corners, where the frame shades the glass.

**Colour bleed** — color running horizontally away from a bright edge, because the
beam cannot change intensity instantly. It trails to the right, the direction the
beam travels.

**Beam glow** — bright areas spreading into their surroundings, because the beam
grows wider as its drive voltage rises. Keyed off a brightness threshold, so dark
areas stay dark.

**Phosphor mask** — the grid of red, green and blue phosphor dots on the glass
itself. **This game does not draw one.** One was built and compared, and at 720p it
read as a grid over the picture; D341 has the measurements.

## Screen

This project's word for a top-level scene that fills the window and is swapped
in and out by `Main`: the title screen, the online games list, the lobby, the
playing screen, the result screen. They live in `src/ui/screens/`.

Godot has no such concept. Its unit is a **scene** (a `.tscn` file), and a
reusable widget — a stalk row, a lobby row — is a scene as well. "Screen"
only means *this* scene owns the whole window, and exactly one of them exists
at a time.

The word was used throughout the code and these documents for weeks before it
was written down here, which is the sort of thing this glossary exists to
catch.

# Player shorting in StalkleHeads: a study

**Status: declined for now (2026-12-04, decisions.md D335). The owner answered "no
shorting for now", so nothing here is built and D269 stands.** The study is kept as
the plan if it is reopened.

It was a study and plan only; no game code changed. It answers seven questions the owner asked about letting players sell
stalks short in StalkleHeads. It ends with a recommendation and the decisions that
are the owner's.

It builds on three earlier answers, all "not yet":

- [stalkleheads-design.md](stalkleheads-design.md) §14 q10: "Not at first ... A capped
  short is a candidate after first play."
- [decisions.md](decisions.md) D164: the desk's SHORT traders keep real short
  accounting; players cannot short.
- [margin-trading-study.md](margin-trading-study.md) §7 and D269: shorting stays
  closed even with margin; the margin account (option b) is the foundation if it is
  ever wanted, "as its own study". This is that study.

Terms used here (short interest, FLAGGED, SQUEEZED, the desk, flow, equity, margin
call) are in [glossary.md](glossary.md).

## Contents

1. [The answer, short](#1-the-answer-short)
2. [What exists today](#2-what-exists-today)
3. [Q1: what a player short would look like](#3-q1-what-a-player-short-would-look-like)
4. [Q2: short interest, squeezes and where shorts show](#4-q2-short-interest-squeezes-and-where-shorts-show)
5. [Q3: the unlimited loss, and what protects a player](#5-q3-the-unlimited-loss-and-what-protects-a-player)
6. [Q4: what must be taught](#6-q4-what-must-be-taught)
7. [Q5: balance](#7-q5-balance)
8. [Q6: implementation plan](#8-q6-implementation-plan)
9. [Q7: recommendation](#9-q7-recommendation)
10. [Open decisions for the owner](#10-open-decisions-for-the-owner)
11. [Appendix: the probe](#11-appendix-the-probe)

---

## 1. The answer, short

- **Possible?** Yes. The desk already keeps real short accounting
  (`NpcTraderState.shorts`), and the margin account was built to hold a short. The
  code is not the obstacle.
- **Worth it? Not now (recommendation, §9).** In this market a short loses money on
  average: the market drifts up, and every signal a player can read points a short at
  something that rises. Measured (§11): a company-year returns **−4.4%** to a short on
  average; shorting the highest P/E, **−14.8%**; a FLAGGED company, **−32.6%**; a
  DISTRESS company, **−10.5%**. The one readable short that pays is a company already
  SQUEEZED, betting on the crash (**+19.9%** a year).
- **So shorting would mostly teach players to lose**, at about the size of the margin
  build, and the two shorts that do pay (the squeeze crash and a "falls sharply"
  whisper) are exactly the ones that threaten P4.
- **And a player's shorts can move the market.** One player shorting DISTRESS
  companies, counted in short interest, took LOWPE from 26.4% to **32.9%**, past P4,
  without winning itself (§7.4). The likely cause is D167's problem again: squeezes
  steered onto cheap companies LOWPE holds. Not yet confirmed.
- **If the owner wants it anyway: a reduced version**, the "capped short" of stalkleheads-design.md §14 q10:
  shorts inside the margin account, at most 50% of equity, a short never costs more
  than twice what it sold for, a 5% yearly fee, dividends paid, no shorting a
  SQUEEZED company. Measured, it never wiped a player out (§5). Built only after a
  phase X0 measures it with WHISPER and passes P4.

---

## 2. What exists today

Every answer below is grounded in this code. Nothing in it changes for this study.

| Piece | Where | What it does now |
|---|---|---|
| NPC short positions | `src/sim/npc_trader_state.gd` | `shorts: Dictionary[StringName, int]` by company. Short sale proceeds go into `cash`; `worth()` subtracts what buying the shorts back would cost. Cash may go below zero: a trader cannot go bankrupt and is not ranked |
| NPC short trading | `src/sim/npc_desk.gd` `_trade_short` | Each year: buy back shorts not on the target; size the target's short to `worth × conviction × appetite / 10000`. Target: highest P/E with positive earnings, never a squeezed company (`target_for`, D169) |
| Short interest | `NpcDesk.short_interest` | The desk's shorts in a company, summed. **Players are not in it** |
| Flag and squeeze | `src/sim/short_interest_rules.gd` | FLAGGED at 10% of shares outstanding. Squeeze chance 20% at 10% shorted to 50% at 75% (D272). Lift 4% of price a point shorted, at most 150%, no loss in its year (D213, D233). Then each year it ends or holds and drifts (D220) |
| What happens to a short in a year | `NpcDesk.wipe_out`, `split`, `settle_dividends` | Bankruptcy closes a short at zero (the short seller keeps the proceeds). A split doubles shares short. A short pays the dividend |
| Squeeze cover | `ShortInterestRules.cover_now`, `CompanyState.squeeze_remaining_percent` | The desk buys back 20-50% of a squeezed short a year. The "fuel" is kept on the company, not read from the desk, because a client's replay has no desk (D220) |
| Where shorts show | `MarketReadouts.short_interest`, `short_status`; `side_panel.gd` SHORT INTEREST list; `company_tab.gd` `_short_line`; NPC ACTIVITY rows ("short 240") | Percent of shares, with FLAGGED or SQUEEZED |
| On the wire | `src/net/market_sync.gd` (trader books, `short_interest_flagged` in the year) | Every trader's shorts are sent; the flagged list travels with the year |
| Players' trades | `src/sim/trade_rules.gd` `validate_sell` | "You own no shares of X." A player sells only what they hold. A test pins this in a StalkleHeads state (D164) |
| Flow | `MatchAuthority.buy` / `sell` → `record_trade` | Every accepted trade is next year's flow, clamped to 5% of fair value (D171) |
| Margin account | `src/sim/margin_rules.gd`, `PlayerState.margin_owed`, `margin_call` | Borrow up to 50% of equity; 8% interest; call below 30% equity / holdings at a year end, clears at 40%; forced sale largest holding first at the next year's start (step 0); wiped out at equity 0 or below (D265-D274, D311-D312) |
| Year order | `src/sim/earnings_year_resolver.gd` | Step 0 forced sales; 4 squeeze; 5 prices; 8 bankruptcy; 9 splits (above 300, halved rounding **up**, `PriceIdentity.split_price`); 10 dividends; 11 settlement (margin after loans); 13 desk acts |
| Snapshot | `src/net/state_sync.gd` | Every client holds every player's cash, holdings and margin figures; privacy is a screen choice, not a wire one |

**The one fact that shapes everything:** prices move once a year, after every player
has readied. Nobody can act between the price they traded at and the next one. A
holder can lose at most what they hold. A short seller has no such floor.

---

## 3. Q1: what a player short would look like

### Possible? Yes.

The accounting already exists and is tested on the desk: a short is a negative
holding, its sale money is cash, and its buy-back cost comes off worth. The margin
account (option b) was built so a short could live inside it (margin study §7). Nothing
in the architecture stands in the way. The difficulty is the game, not the code.

### In play

1. Shorting is a **switch in the MARGIN menu**, off at the start of every game, like
   Buy on margin (D268). Off, nothing on the board changes.
2. On, a company you do not hold shows **SHORT** where SELL was. Type a quantity,
   press SHORT: you sell shares you do not own, and get the money.
3. A company you are short shows **COVER** where BUY was: buying back. HELD shows the
   short in red, as `-50`.
4. The side panel gets a **SHORTS** list beside HOLDINGS: each short's shares, what it
   was sold for, what buying back costs now, and the most it can cost (the cap, §5).
5. At each year end a short pays its company's dividend and a yearly borrowing fee.
6. You win when the price falls: buy back for less than you sold. A company that goes
   bankrupt closes your short at zero, and you keep everything you sold it for.
7. You lose when the price rises, and a squeeze is the way it rises fastest.

Only the 18 companies can be shorted. Not the bond (it cannot fall, so a short only
pays the coupon) and not My Mutuals and Me Inc. (an average; shorting it is a bet on
the mood, which the bond already lets a player sit out).

### In design

- A short is a position **inside the margin account**, never outside it. With margin
  off (the base game), shorting does not exist. A `GameSettings.shorting_enabled`
  setting, on only in StalkleHeads and only with `margin_enabled`, the D152 pattern.
- **One direction per company.** You cannot hold and be short the same company: SHORT
  on a company you hold is refused ("Sell what you hold first"), and BUY on a company
  you are short is COVER. This keeps HELD a single signed number and closes a
  self-squeeze loophole (§7.3).
- The money from a short sale is **cash you can spend**, as it is for the desk. What
  stops that becoming free leverage is the margin account's limit, extended to count
  shorts (§5).

---

## 4. Q2: short interest, squeezes and where shorts show

### Do player shorts count toward short interest? Recommended: yes.

**Why yes.** The design's rule M (stalkleheads-design.md §15) is that foreshadowing
is a real state variable. Short interest is defined as "shares sold short". If players'
shorts were left out, the published percent would be false whenever a player was
short, and a player's short could never be squeezed by its own weight, which is the
lesson a squeeze teaches. Real short interest counts everyone.

**What it costs.** A player short adds to the flag and to the squeeze's size. The probe
(§11) measured the same short player with its shorts counted and not counted:
for a short player on the highest P/E under the
recommended rules, counting changed little (its median 5,515 counted, 5,587 not; years
it was short a squeezed company 1,290 against 1,163 over 1,000 matches). A player
shorting DISTRESS companies, counted, changed the market (§7.4); whether counting is
the cause is not yet separated.

**The alternative, no.** Simpler: `NpcDesk.short_interest` is untouched and the squeeze
stays the desk's business. A player short is then hit by a squeeze only when the desk
happens to be in the same company. It would have to be stated on screen ("desk short
interest"), and the tooltip of SHORT INTEREST rewritten, or the number misleads.

**What counting changes in the squeeze rules.** Only the trigger and the size: the
flag (`ShortInterestRules.is_flagged`), the chance (`squeeze_chance_percent`) and the
lift (`spike_for`) read the total. The fuel (`squeeze_remaining_percent`) stays an
abstract roll on the company, as D220 built it, because a client replays it without
the desk; players' shorts in a squeezed company do not cover by themselves, and are
not pretended to.

**May a player short a SQUEEZED company?** The desk never does (`target_for`). Shorting
a squeeze is betting on the crash, which the crash whisper (D214, D220) is about. The
probe's figures for a short opened in a squeezed year are in §7.1. Recommended: **no
in the first version**, as for the desk; it is the most volatile short there is, and
it is open decision 4.

### Where shorts show

| Place | Today | With player shorts |
|---|---|---|
| Side panel, DESK page, SHORT INTEREST list | Desk total per company, % with FLAGGED / SQUEEZED | The same list, the **total** including players. Its tooltip says "the desk and players" |
| Company tab, short interest line | "Short interest 12% FLAGGED" | "Short interest 14% FLAGGED (desk 11%, players 3%)". Players as one figure, not by name |
| Company tab, NPC ACTIVITY | Each trader's "short 240" | Unchanged |
| Your own side panel | HOLDINGS | HOLDINGS and **SHORTS**, yours only |
| Exchange board, HELD | Shares held | Signed: `-50` in red for a short |
| Year in review | YOUR MARGIN ACCOUNT | Adds YOUR SHORTS: dividends paid, fee, any short bought back for you |

Recommended **both** places for the total, the split on the Company tab only, and no
player named. Margin accounts were shown to their owner only (D270; since D339 calls,
forced sales and wipe-outs are announced to all), and holdings were
not shown to other players yet (since D103/D105 they are). If holdings become public (a wish recorded for the
future), naming who is short is the natural next step. The snapshot already carries
every player's figures to every client (`state_sync.gd`), so this is a screen choice.

---

## 5. Q3: the unlimited loss, and what protects a player

### The danger, measured

A holder's worst year is losing what they hold. A short's worst year has no floor,
and the game gives no chance to act inside the year. From the probe (§11), the share
of company-years in which the price rose (dividends included) by:

| Start of the year | Company-years | Rose at all | Rose over 50% | Rose over 100% | Worst |
|---|---|---|---|---|---|
| Any company | 179,408 | 51.4% | 9.5% | 2.2% | +3,500% |
| Highest P/E (the desk's target) | 10,000 | 54.9% | 16.5% | 7.7% | +500% |
| FLAGGED | 4,195 | 59.0% | 31.8% | 18.2% | +500% |
| DISTRESS regime | 17,492 | 41.2% | 23.3% | 12.7% | +3,500% |
| SQUEEZED | 1,890 | 35.7% | 1.8% | 0.2% | +171% |

The worst rises are cheap DISTRESS companies recovering from a price of a few dollars
(the turnaround from the floor the design wants possible, stalkleheads-design.md §3.3). A 1x short of the highest P/E, with no
cap, was wiped out in **2.7%** of matches; its worst year lost **139%** of equity.
Shorting DISTRESS companies at 1x with no cap was wiped out in **72%** of matches
(first round, §11).

A short of the whole equity in a company that rises 150% loses one and a half times
equity in one step. Margin study §7 said this and D269 kept shorting closed for it.

### What could protect a player

| Protection | What it does | Caps the loss? | Verdict |
|---|---|---|---|
| **Short limit** | Total short value at most a share of equity when opened | No: limits the size, not the move | Needed, not enough |
| **Maintenance and margin calls** | Short value counts in exposure; equity below 30% of exposure at year end is a call, settled in the window or covered for you at step 0 | No: the call comes *after* the move | Needed; it is how the account already works |
| **Forced covering at step 0** | An unsettled call buys back shorts (largest first) as it now sells holdings | No: same timing | Follows from the call |
| **A loss cap per short** | A short can never cost more to buy back than twice what it was sold for. At the year end a short past the cap is bought back for you **at the cap** | **Yes**: the most a short can lose is what it was sold for | **Recommended**: the "capped short" of §14 q10 |
| **Year-end warnings** | READY asks if you are short a FLAGGED company or close to a call; the board marks FLAGGED | No, but nobody is surprised | Needed |
| A yearly borrowing fee | A percent of short value each year | No: a cost, not a cap | Recommended for balance (§7) |

### The recommended rules

1. **Exposure** = holdings value + short value. Short value = shares short × price,
   but never more than the cap (rule 4).
2. **Equity** = cash + holdings − margin owed − short value. The same figure as net
   worth; `TradeRules.net_worth` subtracts short value. In the base game nobody is
   short, so its figures do not move.
3. **Opening a short** is refused unless, after it, total short value is at most
   **50% of equity**, and exposure is at most **150% of equity** (the margin limit of
   D266, now counting shorts). Refused in a margin call, and after a call settled in
   the window if it would put you back in one (the D273 pattern).
4. **The cap.** Each short keeps what it was sold for (`short_proceeds`). Buying back
   never costs more than **2 ×** that. A split doubles shares and leaves proceeds as
   they are. Covering part of a short takes the same part of its proceeds.
5. **Stopped out.** At the year end, after prices and before dividends, a short whose
   price has reached the cap is bought back for you at the cap and closed. You lose
   exactly what you sold it for. It enters next year's flow as a buy, as a forced sale
   enters it as a sell.
6. **Dividends.** At step 10 a short pays shares × dividend per share, from cash.
   Whatever cash does not cover is added to margin owed, so the year end's call check
   sees it.
7. **Fee.** At step 11, before interest, a fee of **5% of short value** is added to
   margin owed (or taken from cash; open decision 6). Real brokers charge a borrowing
   fee; here it also stops a short being a free bet (§7).
8. **The call** reads exposure instead of holdings value: called below 30%, clear at
   40%. The forced action at step 0 covers shorts and sells holdings, largest value
   first, until the call is met (`MarginRules.forced_sale_plan`, extended).
9. **Wiped out** (equity 0 or below at the year end): everything held is sold and
   every short is bought back, at the closing price or the cap, and the player is
   bankrupt, as today.
10. **Bankruptcy of the company** closes a short at zero: the player keeps the
    proceeds, as the desk does.

**What the cap buys.** With rules 3 and 4 together, shorts alone can lose at most 50%
of equity in one year: every short sold for at most half of equity, and none can lose
more than it was sold for. A short alone cannot wipe a player out. Margin-bought
holdings still can, as today.

**What the cap costs.** It is not how real markets work. A real short has no cap; a
real trader buys a call option or a stop order to make one, and both cost money and
can slip. Here the broker buys back at a price the market never printed. That is a
deliberate game rule, in the same spirit as the margin call being checked only at the
year end, and it has to be stated as one. The yearly fee is the price of it.

**Interaction with the margin account.**

- One account, one equity, one call. A player who is long on margin and short at the
  same time has one equity percent, one buying power, one call amount.
- Buying power counts short value as exposure, so shorting uses up borrowing room and
  borrowing uses up shorting room.
- A short sale's cash can repay margin owed. That does not change equity.
- READY's margin call question (D311) and the forced sale panel (D312) list covers as
  well as sales: "Buy back 30 GNKO" beside "Sell 12 VDEO".

---

## 6. Q4: what must be taught

A player who has never shorted a stock must learn four things: that you can sell what
you do not own, that you win when the price falls, that a rise costs you without a
floor (here, up to the cap), and that a squeeze is aimed at short sellers. The game
teaches by tooltip and by question, as margin does. **No flavor text**: every line is
an explanation, worded from the rules, and the words that carry tone are the owner's.

| Where | What | Kind |
|---|---|---|
| MARGIN menu, the switch | "Allow short selling": what SHORT and COVER do, off at the start of every game | Tooltip (`TermTips.SHORT_SWITCH`) |
| SHORT button | Sells shares you do not own; you buy them back later; win if the price falls | Tooltip |
| SHORT, greyed | Why not: over the short limit, in a call, you hold it, squeezed, the switch is off ("Tick Allow short selling in the MARGIN menu", the D268 wording pattern) | Tooltip |
| COVER button | Buys back a short; what it costs now; what you gain or lose | Tooltip |
| SHORTS list headings | SOLD FOR, BUY BACK, MOST (the cap) | TermTips |
| SHORT INTEREST, Company tab line | Now includes players; "desk" and "players" | `TermTips.short_interest()` rewritten |
| Margin dialog | Short value, the short limit, the cap, the fee | TermTips |
| **First SHORT** | A question with "don't show again", as the first borrowing BUY asks (D268): how a short wins and loses, the cap, the fee, the dividend, the squeeze | Dialog |
| READY | "You are short GNKO, which is FLAGGED. A squeeze could cost you up to $N" (the cap, so a real figure); and the existing call and wipe-out questions with shorts counted | Question |
| Year in review | YOUR SHORTS: dividends paid, fee, bought back at the cap | Panel |
| glossary.md | "Selling short" rewritten (players can, in StalkleHeads); new: **cover**, **short value**, **short cap**, **stopped out**, **borrowing fee**, **exposure** | Doc |
| game-rules.md §9.7 | The rules of §5, as built | Doc |

---

## 7. Q5: balance

P4 (stalkleheads-design.md §1): no strategy wins 30% or more of ten-year matches. It
holds today by under a point (TREND about 29%, stalkleheads-tuning.md). Anything that
lets the best reader do more threatens it.

### 7.1 Is there a sure short?

**No readable sure short, and most readable shorts lose.** Mean return to a short
held one year, dividends included, by what a player could see when opening it (§11):

| Signal | Mean | Short lost | Note |
|---|---|---|---|
| Any company | −4.4% | 51.4% | The market drifts up |
| GROWTH / STEADY | −6.8% / −7.9% | 57-59% | |
| SLOWING / DECLINE | +1.2% / +1.5% | 48% / 41% | Barely positive, before any fee |
| DISTRESS ("doomed") | −10.5% | 41.2% | Usually falls, but rebounds hard: 12.7% more than double. **Bankrupt in 0.85% of years** |
| Highest P/E | −14.8% | 54.9% | Where the squeeze lands (D169) |
| FLAGGED | −32.6% | 59.0% | The squeeze is aimed at it |
| **SQUEEZED** | **+19.9%** | 35.7% | The crash bet: the lift comes off |

- **Shorting a doomed stalk is not a sure win.** A DISTRESS company goes bankrupt in
  under 1% of years, and when it does not, it rebounds often and far. The design's
  turnaround from the floor (stalkleheads-design.md §3.3) protects against this exploit already.
- **The crash bet is the real edge.** A squeeze's lift always comes off in the end
  (D220), and a player sees SQUEEZED and the fuel draining. Shorting it pays about 20%
  a year. As a lone strategy it did not threaten P4 (wins 1.0%, the one short strategy
  whose median grew, 10,580 from 10,000), but it is free money from a published
  state, which is why §4 recommends refusing it.

### 7.2 A short and a whisper

Whispers foretell next year's earnings band, from a source whose word is earned
(D205, D304). Long-only, a "falls sharply" whisper is worth only selling what you
hold. With shorts it becomes a bet. WHISPER, the balance tool's whisper-only reader,
wins about 28.6% long-only (tuning log, D304). Allowing it to short roughly doubles
the whispers it can act on. **Not measured here**: the tool's WHISPER would need a
short side. It is phase X0's first measurement (§8), and the most likely way shorting
breaks P4. Personal whispers (D245) make it worse in multiplayer: one player can hear
a "falls sharply" nobody else heard.

### 7.3 Squeezing other players on purpose

- **To squeeze someone, you must raise short interest, which means shorting the same
  company yourself.** The squeeze then hits you too. A lone player cannot squeeze a
  rival without paying for it.
- **Buying to push the price up** is limited by flow's 5% clamp (D171) and is already
  possible against holders' interests.
- **Two players colluding** (one short to raise the flag, one long to collect the
  squeeze) is possible in multiplayer. One of them pays for it, and only one can
  win. The one-direction-per-company rule (§3) stops a single player doing both.
- **Being visible.** If the Company tab shows "players 3%", a rival knows somebody is
  short. Without names that is a hint, not a target.

Not a reason to refuse, but a reason the total and the split should be shown: hidden
player shorts would make a squeeze feel like an ambush.

### 7.4 Effect on P4

An eleventh player who only shorts was added to the balance tool's ten (the method of
margin study §6). The field without it: TREND 27.3%, LOWPE 26.4% over the same 1,000
seeds.

| The short player | Its wins | Median (from 10,000) | Wiped out | Leader of the match |
|---|---|---|---|---|
| Highest P/E, 1x, no cap | 0.5% | 3,009 | 2.7% | TREND 29.5% |
| Highest P/E, recommended rules | 0.0% | 5,515 | 0% | TREND 28.6% |
| The same, not counted in short interest | 0.0% | 5,587 | 0% | TREND 28.3% |
| SQUEEZED companies, recommended rules | 1.0% | 10,580 | 0% | TREND 27.2% |
| **DISTRESS companies, recommended rules** | 0.9% | 5,171 | 0% | **LOWPE 32.9%** |

- **A short player does not win.** None of the readable shorting strategies wins more
  than 1%. Shorting does not, by itself, create a dominant strategy.
- **But it can push another strategy past P4.** With a player shorting DISTRESS
  companies, LOWPE wins 32.9% and TREND falls to 19.9%. The likely cause: those
  shorts add short interest to cheap, falling companies, so squeezes land on what
  LOWPE holds. That is how S4 first broke P4 (D167: the desk shorting the slowest
  grower, LOWPE 41.8%), here caused by a player's choice rather than a rule. **Not
  confirmed:** no run of this player with its shorts left out of short interest was
  made; that run belongs to X0. In multiplayer one player could do it to help another.
- **Not measured: WHISPER with shorts** (§7.2). The most likely break, and phase X0's
  first job.

### 7.5 Dividends

A short pays the dividend, as the desk's does (`NpcDesk.settle_dividends`) and as a
real one does. This matters: INCOME's companies pay most, so shorting a high payer
costs every year. Not paying it would make a short of a high-yield company a free
lunch, and the money would come from nowhere.

### 7.6 Splits and bankruptcy

- **Split** (above 300): shares short double, the price halves **rounding up**
  (`PriceIdentity.split_price`). On an odd price the short loses one dollar per
  pre-split share. The desk already takes this; say so in game-rules.md.
- **Bankruptcy**: the short is closed at zero and keeps the proceeds: the best
  possible outcome. Rare (0.14 a ten-year match, tuning §1) and, per §7.1, hard to
  call.
- **The cap and splits**: proceeds do not change, so the cap does not.

---

## 8. Q6: implementation plan

### Sim (`src/sim/`, pure, no nodes)

| Change | Where |
|---|---|
| `shorts: Dictionary[StringName, int]`, `short_proceeds: Dictionary[StringName, int]`, sparse; `short_of`, `set_short`, `shorted_ids` (sorted) | `PlayerState` |
| **New `ShortRules`**, static: `short_value` (capped), `exposure`, `short_room`, `validate_short`, `apply_short`, `validate_cover`, `apply_cover`, `fee_due`, `stop_outs`, `max_shortable` | `src/sim/short_rules.gd` |
| `net_worth` subtracts short value (nothing in the base game is short) | `TradeRules` |
| Holdings → exposure in `owed_limit`, `borrowing_room`, `is_below_call_line`, `is_call_settled`, `call_amount`, `holdings_at_call`, `holdings_at_wipe_out`; `forced_sale_plan` also covers; `year_end` wipe-out covers | `MarginRules` |
| Short interest = desk + players: one function the resolver, the flag and the readouts all call | `ShortInterestRules` or `MarketReadouts`, with `NpcDesk.flagged_companies` taking it |
| Bankruptcy closes players' shorts at zero (step 8); splits double them (step 9); dividends charged (step 10); stop-outs after prices; fee before interest (step 11) | `EarningsYearResolver`, `YearSettlement.process_margin` |
| `ShortYearChange` per player: dividends paid, fee, stopped out, closed by bankruptcy, covered at step 0 | new, in `EarningsYearResult` |
| `shorting_enabled`, StalkleHeads only, requires margin | `GameSettings`, `MatchSetup` |
| `short_sell`, `cover`: validate with `ShortRules`, apply, `record_trade` (−shares / +shares) | `MatchAuthority` |

### Net (`src/net/`)

- `_rpc_short(stalk_id: String, shares: int)` and `_rpc_cover(stalk_id: String, shares: int)`,
  `@rpc("any_peer", "call_remote", "reliable")`, their own RPCs so the base game's bytes
  do not change (the D268 pattern). The host validates with `ShortRules` (switch on in
  the match, trading open, not ready, not bankrupt, company not bankrupt or squeezed,
  not the bond or index, not held, within the short limit, not in a call). Never a
  client-supplied price or amount of money.
- Results back by the existing accepted / rejected path.

### Snapshot (`state_sync.gd`, `market_sync.gd`)

- Per player, sparse like the margin fields: `shorts`, `short_proceeds`.
- The year: each `ShortYearChange`.
- `short_interest_flagged` already travels with the year; it now reads the total.
- Host migration: the promoted host must hold every player's shorts, which the
  everything-to-everyone snapshot already gives.

### UI (`src/ui/`)

- MARGIN dialog: the switch, short value, short limit, fee.
- Exchange board: SELL reads SHORT and BUY reads COVER per row by state; HELD signed.
- Side panel: SHORTS list, one reusable row scene (SOLD FOR, BUY BACK, MOST, COVER).
- Company tab: the short interest line with desk and players.
- READY: the FLAGGED-short question; call and wipe-out questions counting shorts.
- Year in review: YOUR SHORTS.
- First-use dialog with "don't show again".
- TermTips for every new term (D309: wrapped by `TermTips.fit`).

### Tests (`tests/unit/`)

- `test_short_rules.gd`: every refusal; the 50% short limit; the 150% exposure limit;
  the cap; partial cover takes proceeds in proportion; split doubles shares, keeps
  proceeds; odd-price split rounding; bankruptcy closes at zero; stop-out at the cap;
  dividend from cash and the shortfall to owed; the fee; equity and net worth.
- `test_margin_rules.gd` additions: a call reading exposure; a forced plan that covers;
  a wipe-out with shorts.
- `test_earnings_year_resolver.gd`: a player short counted into the flag and the
  spike; a squeeze on a company a player is short, stopped at the cap; bankruptcy;
  nobody short gives today's results exactly.
- `test_match_authority.gd`: accepted short and cover recorded as flow; refusals.
- State sync round trip with shorts and a `ShortYearChange`; a client's board equal to
  the host's.
- `test_stalkleheads_screen.gd`: SHORT/COVER labels, HELD sign, SHORTS list, greyed
  tooltips.
- The golden history hash does not move (base game untouched).
- The balance tool gets a short side (`Levers`, a SHORTER strategy, WHISPER shorting).

### Phases

| Phase | Delivers | Gate |
|---|---|---|
| **X0 — Measure** | The balance tool's short side: a SHORTER strategy and WHISPER shorting, with the §5 rules (limit, cap, fee, dividends, counted in short interest). P4 at 4,000 seeds | P4 holds, or the owner accepts the figure. **Stop here if it fails badly** |
| X1 — Rules | `PlayerState` fields, `ShortRules`, `TradeRules.net_worth`, `MarginRules` exposure, `MatchAuthority` actions, settings | Unit tests; golden hash unchanged |
| X2 — The year | Steps 8-11 and step 0, short interest total, `ShortYearChange` | Seeded resolver tests; a full seeded match with a short player headless |
| X3 — The wire | RPCs, snapshot fields, year encoding | Round trip; host-vs-client equality; migration |
| X4 — Screens | Board, side panel, dialog, Company tab, READY, year in review | Screen tests; manual test section |
| X5 — Teaching and docs | TermTips, first-use dialog, glossary, game-rules §9.7, decisions, this study marked built | Docs gate of CLAUDE.md |

### Rough size

About the size of the margin build (M0-M5), a little larger, because shorts thread
through margin's figures rather than beside them:

| Area | Rough lines |
|---|---|
| Sim | 400-500 |
| Net and snapshot | 150-200 |
| UI | 500-700 |
| Tests | 700-900 |
| Docs | glossary, game-rules, decisions, design, tuning, manual tests |

Six phases, each with a manual test section for the owner. The risk is concentrated in
`MarginRules`: every margin figure on screen changes meaning from "holdings" to
"exposure", and each one's wording has to follow.

---

## 9. Q7: recommendation

**Do not add player shorting now. Keep D269.** If the owner wants it after weighing
this, build the reduced version, and only after phase X0 passes P4.

**Against:**

- **It mostly loses.** Every common signal points a short at something that rises on
  average (§7.1). Players who try it will mostly learn that it costs money. That is
  realistic, but it is a feature most players would use once.
- **The shorts that pay are the problem ones.** The squeeze crash (+19.9% a year) and
  a "falls sharply" whisper reward reading published state, which is the design's
  aim, but they are the two ways shorting adds edge, and the whisper one is
  unmeasured.
- **Player shorts can break P4 without winning.** One player shorting DISTRESS
  companies took LOWPE to 32.9% (§7.4), most likely by steering squeezes, which
  counting them honestly in short interest allows. Leaving them uncounted makes the published short interest false.
- **It is a margin-sized build** (§8), threaded through every margin figure, and it
  changes the meaning of figures the owner has already tested by hand (holdings to
  exposure, D274's falls, D311's question).
- **Players already manage a lot**: the board, three tabs, whispers and their sources,
  the desk, margin and its calls, chat. A third action on every row, a second list in
  the side panel, a cap and a fee are a real addition to that.
- **The cap is a game rule, not a market rule** (§5). Without it a short can wipe a
  player out in one year with no chance to act; with it, the game has to explain a
  broker that buys back at a price the market never printed.

**For:**

- The squeeze is the mode's most memorable event, and today a player can only watch
  it or ride it. Shorting lets a player be on the other side of it, at real risk.
- It completes the desk: every desk role would be one a player could take.
- With the recommended rules it is safe: no wipe-out from shorts in any run, worst
  year about half of equity.

**The reduced version, if wanted** (§5's rules, with these cuts):

- Companies only; never the bond, the index, or a SQUEEZED company.
- Counted in short interest (honest), with "desk" and "players" shown apart.
- At most 50% of equity short; capped at twice what it sold for; 5% fee; dividends paid.
- No new screen: the switch in the MARGIN menu, SHORT and COVER in the existing
  buttons, a SHORTS list under HOLDINGS.
- X0 first: measure WHISPER shorting and a DISTRESS shorter at 4,000 seeds. If P4
  fails, raise the fee or narrow what may be shorted before building anything.

---

## 10. Open decisions for the owner

**Answered 2026-12-04 (D335):** question 1 is no, not now. Questions 2-9 depended on
a yes, so none is open.

| # | Question | Recommended |
|---|---|---|
| 1 | Add player shorting at all? | **No, not now** (keep D269) |
| 2 | If yes: the reduced version (§9) rather than the full one? | **Reduced** |
| 3 | Do player shorts count toward short interest and the squeeze? | **Yes**, shown as "desk" and "players" on the Company tab |
| 4 | May a player short a SQUEEZED company (the crash bet)? | **No** in the first version |
| 5 | The loss cap: a short never costs more than twice what it sold for, bought back at the cap at the year end? | **Yes**: without it a short can wipe a player out in one step |
| 6 | The yearly fee: 5% of short value, added to margin owed? | **Yes** |
| 7 | The short limit: total short value at most 50% of equity? | **Yes** |
| 8 | Are player shorts shown to other players by name? | **No** until holdings become public |
| 9 | Run phase X0 (measurement only, no game code) before deciding 1? | **Yes**, if the answer to 1 is not a plain no |

---

## 11. Appendix: the probe

A throwaway script, not committed, built on the balance tool's own pieces
(`tools/balance/balance_match.gd`'s ten strategies and trading loop,
`lever_year.gd` with every lever at its default, the real desk and year resolver).
Ten-year matches, the ten strategies, flow from everyone as in the game.

- **Signal table (§5, §7.1):** at the start of every year, each living company's
  regime, whether it had the highest P/E, was FLAGGED or SQUEEZED, and its price; after
  the year, the return to a one-year short: (price before − price after − dividend) /
  price before, with a split's price doubled back and a bankruptcy's price 0.
  1,000 seeds, 179,408 company-years.
- **The short player (§7.4):** an eleventh player, `SHORTER`, that each year buys back
  every short and shorts three companies chosen by a rule (highest P/E; DISTRESS, the
  cheapest first; SQUEEZED, the largest lift first), sized at a share of its equity
  (1x or 0.5x), its trades in the flow. It pays dividends; a split doubles its shares;
  bankruptcy closes a short at zero; equity 0 or below wipes it out. With `--cap=2`
  a short costs at most twice its proceeds and is bought back at that at the year end;
  `--fee=0.05` charges 5% of short value a year. With `--count=1` its shorts are added
  to the desk's short interest (a subclass of `NpcDesk` overriding `short_interest`),
  so they flag, trigger and size squeezes.
- **Runs.** About 0.3 seconds a match; six configurations at 1,000 seeds in parallel
  took about 5 minutes. A first round had a bug (TREND never saw last season's
  profit) and was re-run; only its 1x DISTRESS figure (wiped out 72%), which does not
  depend on TREND, is quoted.
- **Noise.** About ±1.4 points on a win share at 1,000 seeds. The field without a
  short player measured TREND 27.3%, LOWPE 26.4%, a little below the published
  baseline (TREND 29.1%, tuning §1), which was measured on other seeds.
- **What it does not model:** a short player that reads whispers; several players
  shorting at once; margin borrowing alongside shorts; a call's forced cover at step 0
  (the probe rebalances every year, which settles any call).

Worst year under the recommended rules: −48.7% of equity shorting the highest P/E;
−66.7% once shorting DISTRESS companies, the cap's 50% plus dividends and the fee,
which the cap does not cover.

# Game Rules

**Authoritative spec for the port.** Every value here was either confirmed by the
project owner or read directly out of the original Unity source. Where the original
code and the [itch.io write-up](https://rodzianko.itch.io/stalksstalksstalks)
disagree, the **code wins** — it is what players actually experienced — and the
disagreement is noted.

Original Unity source files are cited by name (e.g. `StalkManager.cs`) so the
provenance of each number is traceable. **That project is not in this repository and
you do not need it** — every value extracted from it is reproduced in this document.
The citations are for provenance, not a dependency. Where it exists on the original
author's machine, its location is noted in [development.md §2](development.md).

The original is **reference for rules only**; the port reimplements behavior, not
structure.

Anything still open is marked **[OPEN]**.

---

## 1. Objective

```
net worth = cash on hand
          + sum over holdings of (price per share × shares held)   [only while price > 0]
          - outstanding loan balance
```

Highest net worth after the final year wins.

**Tie-breaking:** highest net worth, then highest cash on hand; if still tied, all
tied players win.

---

## 2. Game settings

Called "lobby settings" in the original, since every game ran through a Steam lobby.
The port renames these **game settings**, because it must support true single-player
with no Steam dependency at all.

| Setting | Range | Default |
|---|---|---|
| Game name | up to 24 characters | named after the host |
| Game | Stalks Stalks Stalks or StalkleHeads | **Stalks Stalks Stalks** (the base game) |
| Starting cash | **150–69,420** | **10,000** |
| Number of years | 2–99 | 10 |
| Number of players | 1–10 | 4 on the title screen's form |
| Bots | 0–9 | **0** (set for single-player; online the host adds them in the lobby; §18) |
| Loans enabled | on/off | off |
| Invite only | on/off | **off** (Steam only; meaningless offline) |

**Game** is new in the port (StalkleHeads phase S5): which game the match is. The
original had one. Everything in this file is the base game unless a note says
StalkleHeads; StalkleHeads' rules are
[stalkleheads-design.md](stalkleheads-design.md). It cannot change during a match,
and it is published to the lobby browser beside the years, cash and loans
(decisions.md D171).

**Read the bounds exactly:** the original tested
`wealth > 149 && wealth < 69421`, so 150 and 69,420 are both legal and 69,421
is not. 69,420 is a joke and it is the ceiling on purpose.

The port ran with 100 to 1,000,000 for a while — bounds guessed before the
2026-11-16 audit read the real ones out of the original's source
(`original-game-audit.md` §3.1). Restored the same day; see decisions.md D89.

**Any whole number in range is accepted.** The field briefly rounded to the
nearest 100, which was a spin-box step nobody chose rather than a rule.

---

## 3. The stalks

Ten stalks, all starting at **price 100**. Bear ranges are stored as positive
magnitudes and negated when applied.

| Stalk | Bear range | Bull range | Bear div | Bull div |
|---|---|---|---|---|
| BERRY BONDS FROM DIE HARD | 0 – 0 | 0 – 0 | 3 | 3 |
| My Mutuals and Me Inc. | 0 – 10 | 0 – 5 | 2 | 3 |
| Springfield Nuclear Power | 10 – 20 | 0 – 15 | 0 | 5 |
| My Pillow, Your Pillow, We're All Pillows! | 5 – 25 | 0 – 15 | 1 | 1 |
| Mafia HUD Scam | 5 – 25 | 5 – 15 | 1 | 3 |
| Unionized Submissives LLC | 0 – 25 | 5 – 20 | 0 | 2 |
| North Haverbrook MONORAIL | 5 – 30 | 0 – 20 | 1 | 4 |
| PG&Enron | 10 – 35 | 5 – 15 | 0 | 4 |
| Teamsters Pension Fund | 15 – 40 | 0 – 15 | 0 | 8 |
| strYker!!! | 15 – 50 | 13 – 42 | 0 | 0 |

Source: `Resources/Prefabs/StalkPrefabs/*.prefab`. **In the port these values are
authored** as one `.tres` per stalk in `src/data/stalks/`, each carrying its own
special events. A test cross-checks the files on disk against this table, so if the
two ever disagree the suite fails. To add or change a stalk, see
[development.md §6](development.md).

The design reads clearly: **BERRY BONDS** is the risk-free bond — it never moves and
always pays 3. **strYker!!!** is the casino — the widest swings either way and no
dividend at all. **Teamsters** pays a huge bull dividend (8) to compensate for a
brutal bear range. **Mutuals** is the index-like safe-ish middle.

### BERRY BONDS is special-cased

It is excluded from price movement entirely by an explicit name check
(`stalk.stalkName != "BERRY BONDS FROM DIE HARD"` in `AdjustStalksForNewYear`), and
it has no special events. It cannot split and cannot go bankrupt.

> **Port note:** do not reproduce this as a name comparison. Give the stalk
> definition a flag (e.g. `is_price_static`) and drive behavior from data.

There is also an unused `StalkPrefab.prefab` template with all-zero stats — the
original's "add a new stalk" starting point. The port replaces it with a documented
`.tres` template.

---

## 4. Year structure

The game opens at **Year 0** with every price at 100 and buying and selling
disabled. When all players press *Ready for New Year*, play advances to Year 1.

During a normal year, players buy and sell freely, then ready up. When all players
have readied, the end-of-year sequence runs.

**Readying up closes your own trading** — a port rule, not the original's. The
year ends the instant the last player readies, so a player who has already said
they are done could otherwise be one stray click from selling everything a
heartbeat before the prices move. Readying is a toggle, so the cost is one
press: un-ready and the board is live again. Other players readying does not
affect you. See decisions.md D97.

### 4.1 End-of-year sequence — the real order

The write-up lists a different order from the code. This is what the code actually
does, traced through `GameplayManager.GetBearOrBull()` →
`StalkManager.AdjustStalksForNewYear()` → `GetYearEvent()` → `CheckForSplitStalks()`
→ `PayDividendsToPlayers()` → `AdjustLoans()` → `CalculateNetWorth()`:

1. **Decide bull or bear** for the year.
2. **Apply the base price change** to every stalk except BERRY BONDS.
3. **Bankruptcy pass 1** — any stalk now at ≤ 0 goes bankrupt.
4. **Apply the one special event** to its single target stalk.
5. **Bankruptcy pass 2** — the event can itself bankrupt a stalk.
6. **Splits** — any stalk now above 150 splits.
7. **Dividends** paid, based on the year's mood.
8. **Loans** — missed-payment penalties, then interest.
9. **Net worth** recalculated, rankings updated.
10. If the year counter has passed the limit, **determine the winner**.

Two consequences worth preserving deliberately:

- **Splits are checked only once, after events.** A stalk pushed above 150 by its
  base move and then knocked back under by a negative event does *not* split. That
  is correct and intentional-looking.
- **Dividends are paid after splits**, so a stalk that splits pays that year's
  dividend on the *doubled* share count. Generous, but it is what shipped.

> The write-up's ordering (events before price changes, bankruptcy before dividends
> in a single pass) is wrong. Ignore it.

### 4.2 Bull / bear odds

Confirmed exactly. `GameplayManager` holds a 12-element array of 5 `"bear..."` and
7 `"BULL!!!"` entries and picks one uniformly:

- **Bull: 7/12 ≈ 58.3%**
- **Bear: 5/12 ≈ 41.7%**

The owner recalled "60/40 favouring bull", which is nearly right. Use the exact
7/12 to start. It is a tunable setting, not a hardcoded array: `GameSettings.bull_weight`
and `GameSettings.bear_weight` (7 and 5).

### 4.3 Base price change

Per stalk, independently rolled — not one roll shared across the market.

```
roll a 10-sided chance:
  10% of the time  -> a contrarian move against the year's mood
  90% of the time  -> a normal move with the year's mood, then long-game softening
```

| | Normal move (90%) | Contrarian move (10%) |
|---|---|---|
| Bear year | −maxChangeBear … −minChangeBear | **+0 … +5** |
| Bull year | +minChangeBull … +maxChangeBull | **−10 … 0** |

### 4.4 Long-game softening — undocumented mechanic

Completely absent from the write-up, and important. The base move is scaled down in
longer games so prices don't run away:

| Game length | Bear multiplier | Bull multiplier |
|---|---|---|
| > 49 years | × 0.45 | × 0.50 |
| > 19 years | × 0.70 | × 0.80 |
| ≤ 19 years | × 1.0 | × 1.0 |

Applied **only to the normal 90% move**, never to the contrarian 10% move. Truncated
to `int` by a C# cast.

### 4.5 ⚠️ Inclusive vs exclusive ranges — a trap in this port

C# `Random.Next(min, max)` excludes `max`. Godot's `randi_range(min, max)`
**includes** it. So a naive line-by-line port silently changes the math: in the
original, `strYker!!!` could gain 13–41 in a bull year and **never 42**, despite its
stat block saying 42.

The displayed stat block clearly *intends* an inclusive range, so the port is
inclusive — as a **deliberate, documented decision**, not an accident, with tests
that pin both endpoints (decisions.md D21).

---

### 4.6 A player who is away — **not in the original**

A player whose connection drops mid-match, or who quits to the title screen,
stays **in the match**. The original had no answer to this at all: its host
simply carried on and the departed player's game was over.

The rule the port settles on, asked for by the owner on 2026-11-18 and summed
up in their words as "tough but fair":

- **The end-of-year sequence does not care whether anybody is watching.** An
  away player is paid their dividends, their stalks split and double their
  shares, a bankruptcy wipes their holdings out, their loan is charged interest,
  and their net worth is recomputed. Every step of §4.1 applies to them
  unchanged.
- **Every year away is a missed loan payment.** Nobody is there to pay, and
  §9.3 records a miss for a year that went unpaid. So the ordinary schedule
  applies: 10% on the first miss, 15% on the second, and everything seized on
  the third (§9.2.2). Three years away with a loan outstanding wipes a player
  out.
- **In StalkleHeads, a margin call is sold for.** A StalkleHeads match with Loans
  on has a margin account instead of a loan (§9.7). An away player cannot settle a
  margin call, so the forced sale at the next year's start happens for them, and
  sells only as much as the call needs. Interest is charged every year as usual.
  This is kinder to a dropped player than the loans' missed payments.
- **They keep their place in the standings and can still win.** The rankings
  and the winner are computed from every player in the match (§1, §12), which
  means an absent player can win a match they were not present for, and can
  equally be overtaken while they are gone.
- **The year does not wait for them.** They cannot ready up, so the all-ready
  gate skips them. This is the one and only thing being away changes.
- **A match nobody is present for does not resolve years at all.** Otherwise it
  would run itself to the end, unwatched, before anybody could come back.
- **They take no actions.** There is nothing to stop: a player who is not
  connected cannot send a request.
- **A yeehaw needs two players who are present** (§10), since there is nobody
  at an absent player's keyboard to answer one.

Coming back is **REJOIN GAME** on the title screen. The seat is matched by
Steam ID, so it is only ever handed back to the account that left it; see
decisions.md D110 and D111.

---

## 5. Special events

One event per year, drawn from a mood-specific pool. The event names its target
stalk, so an event is data about a stalk, not a free-floating market shock.

Each event carries: **target stalk name**, **flavor text**, **price change**.

- **45 bull events** and **45 bear events** — 5 per stalk, for the 9 stalks that
  aren't BERRY BONDS. Hardcoded in `StalkManager.CreateSpecialEvents()`.
- Bull magnitudes run **+5 to +20**; bear magnitudes **−5 to −25**.
- Applied **on top of** the base yearly change, and deliberately **excluded** from
  the *Yearly Change* figure shown to players.
- Presentation: flavor text in red, then target stalk and delta in white.

### Known issues in the original's event handling

- **Off-by-one, drops an event.** `BullEvents[rng.Next(BullEvents.Count - 1)]`
  returns an index in `0 … Count-2`, so **the last event in each pool can never be
  drawn**. Same bug in both pools. Fix in the port.
- **Events repeat.** Nothing removes a drawn event from its pool, so the same event
  can fire in consecutive years. The `else` branch logging *"No more yearly events
  exist!"* is therefore dead code. **Decided: events must not repeat.** The port
  draws without replacement from a shuffled bag per mood. When a bag empties it is
  refilled and reshuffled, so an event cannot recur until every other event in its
  pool has been seen. This matters because a 99-year game has roughly 58 bull years
  against only 45 bull events, so exhaustion is reachable and needs defined
  behavior.
- **Events can target dead stalks.** If the target went bankrupt and was removed, the
  event is announced but changes nothing. **Decided: skip it and draw another.** A
  skipped event returns to the bag rather than being consumed. If every candidate in
  the bag targets a bankrupt stalk, the year simply has no event.

  > Forward note for "StalkleHeads" mode: once events also move an industry or the
  > wider market, an event whose target is bankrupt may still be worth firing for its
  > sector effect. The rule above is specifically for the current model, where an
  > event affects exactly one stalk and nothing else — so a dead target makes it a
  > no-op. Keep the skip decision inside the event-selection strategy, not baked into
  > the year pipeline, so the advanced mode can choose differently.
  >
  > **StalkleHeads has no special events (decisions.md D209).** Its year has
  > **market news** in their place (§5.1): a headline, optional words, and an
  > optional effect on one company or on every living member of one industry,
  > drawn from **this year's** mood and index move, as they stand without the
  > news's own dollars (D301). The base game's events are
  > shown in StalkleHeads as **company news** with no effect (D211).
  >
  > **StalkleHeads: the short squeeze (decisions.md D213).** While some company's
  > short interest (the shares the NPC desk has sold short) is at least 10% of its
  > shares outstanding - FLAGGED - a roll of 1-100 made every year fires a squeeze on
  > the most shorted such company when it comes up at or under its chance: 20 at
  > 10% shorted, rising in a straight line to 50 at 75% shorted or more, rounded
  > down, so 42.5% shorted is 35 (D272; a flat 25 until then). With nothing flagged
  > it cannot happen. Players cannot sell short. The squeeze:
  >
  > - lifts the price by **4% for every point of short interest, at most 150%** (D233; 5% until then);
  > - and on top of that adds back anything the rest of the year took off, so the
  >   price **does not fall in the squeeze year**;
  > - then, **every later year, ends or holds** (D220). It ends - the whole lift
  >   comes off at once - when a roll of 1-100 is at most its end chance: 15%,
  >   plus 70% times the share of the shorts already bought back, plus 10 after a
  >   bear year or minus 10 after a bull one, kept between 5% and 95%;
  > - while it holds, the lift **drifts** by a roll of -15% to +15% of itself,
  >   plus 25% times the share of shorts still open, minus 5%, plus 5 after a
  >   bull year or minus 5 after a bear one;
  > - its short sellers buy back **20% to 50%** of what they owe each year (a roll),
  >   all of it once 10% or less is left, and stop shorting it. It has no fixed
  >   length: it cannot end in its own year, often ends in its second, and
  >   sometimes runs five years or more.
  >
  > The short interest list shows the percent with FLAGGED or SQUEEZED. The market
  > news still draws in a squeeze year. The base game has no squeeze.
  >
  > **When the host changes.** In StalkleHeads every year's market news is in the
  > history, so the player who takes over draws from the same bag. **In the base
  > game it does not hold:** a new host reshuffles every bag, so an event can come
  > round again before its cycle is over. A known gap, left alone because fixing it
  > changes the base game's network data.
  >
  > **A company that fails has no valuation.** In StalkleHeads a bankrupt company's
  > price is 0 and its multiple, fair value, sentiment and the other valuation
  > figures are cleared to 0 in the year it fails. Nothing reads them afterwards;
  > clearing them lets a client rebuild every company exactly (D176).
  >
  > **StalkleHeads: a year in DISTRESS costs 3 dollars of the price (decisions.md
  > D384).** In earnings season a company that is in the DISTRESS regime keeps
  > `(price - 3) / price` of its revenue, on the price it ended last year at,
  > after its ordinary growth for the year. A company priced 200 loses 1.5% of
  > its revenue; one priced 6 loses half; one priced 3 or less is left with no
  > revenue and goes bankrupt that year, whatever news or squeeze is still in
  > its price. The loss is to the company's accounts, so it stays when the
  > company recovers. Not in the original, which has no regimes.

  >
  > **StalkleHeads: the bond's rate (decisions.md D389).** BERRY BONDS pays
  > 3 a share with the market tide at 0, less as the tide rises and more as
  > it falls, in a straight line to 1 a share at +120 and 5 at -120, rounded
  > to a tenth of a dollar. The rate for a year is set from the tide as it
  > stands before that year is played, and is what the board's DIV column
  > and the risk-free rate show while the year's trading is open. Its price
  > stays 100. The NPC desk's bonds are paid the same. In the base game the
  > bond pays a fixed 3, as in the original.
  >
  > **StalkleHeads: the market tide (decisions.md D387).** One figure for the
  > whole market, 0 at the start of a match. Each year, in earnings season and
  > before anything is priced, it moves by a roll of -50 to +50 and is held
  > between -120 and +120; the move stays, so it is a walk. Every company's
  > multiple gains the tide times 0.06 turns (60 points is 3.6 turns). It
  > changes what the market pays for earnings and never the earnings. The roll
  > is drawn a year early with the other earnings draws. Not in the original.
  >
  > **StalkleHeads: growth bands.** Each regime's revenue growth band is two
  > points higher than first designed (D386, D387): GROWTH 17 to 37, STEADY -1
  > to 8, SLOWING 4 to 14, DECLINE -18 to -3, DISTRESS -43 to -13.

### 5.1 StalkleHeads news — **not in the original**

StalkleHeads (phase S8) adds news. Only **market news** can move a price; every
other kind is there to read. The rules, as built (stalkleheads-design.md §8,
decisions.md D199-D215):

| Line | How many a year | Chosen by |
|---|---|---|
| Market news | at most one | **this year's** mood and index move band, as they stand without the news's own dollars (D301); drawn by the host, and may move one company or one industry (D209) |
| Industry headline (FROM THE HEADLINES) | at most one per industry | that industry's move band (and mood, if a line names one) |
| INDUSTRY REPORT | one per industry | written by code, not chosen (D215): its move, "again" if last year went the same way, how its roll compared with what was expected, then the band of its expected move next year with no surprise (D212) |
| EARNINGS | one per company alive at the year's start | written by code, not chosen (D215): its revenue change rounded to a whole percent, its surprise band, then its regime in plain words |
| Company news (IN THE NEWS) | at most one per company alive at the year's start | its own price move band that year (D211) |
| Whisper | two a round for each player, heard at each year's end from year 1, about the next year: one shared, one the player's own (D245) | next year's real outcome for a company or industry, bent by a source; or a squeeze or crash; see below |
| NPC chatter | at most one per desk trader | what the trader did: bought, sold, switched (sold one stalk and bought another), shorted, covered, covered and shorted, or held, and what, by ticker (D255, D258) |

- **Move bands** (percent): CRASH at -15 or below; DOWN below -3; FLAT -3 to +3;
  UP below +15; SURGE +15 or above. For an industry, and every movement
  condition on an industry.
- **A company has its own CRASH and SURGE edges** (D429): CRASH at -35 or
  below, SURGE at +35 or above; DOWN, FLAT and UP as above. Company news,
  every movement condition on a company and a company's mark in the holdings
  read them. Company-years in 100, measured over 1,000 matches of 10 years:
  crash 17.0, down 28.6, flat 7.0, up 28.4, surge 18.9. At 15 crash and
  surge were 68 of the 100.
- **The market index has its own CRASH and SURGE edges** (D401): CRASH at -25
  or below, SURGE at +25 or above; DOWN, FLAT and UP as above. Market news is
  chosen by them, and so is the index's mark in the holdings. With the market
  tide (D387) the index moves about twice as far as before it; at 15, crash or
  surge market news came up in 44 years in 100, where it was 17. At 25 it is
  19 (measured, 1,000 matches of 10 years).
- **A line may fit more than one band** (D242): a line ticked for CRASH and DOWN
  fits a year in either. A line with no move ticked fits every year, as does one
  with all five. A whisper's outcomes work the same way: a line ticked for Falls
  sharply and Falls can be heard when the source tells either.
- **A line for any company of one industry** (D243): company news and company
  whispers can be written for any company of, say, Energy. For a company, its own
  lines are drawn from first, then its industry's, then those for any company.
- **Same-year news** (D244): a headline, company news or chatter can require
  lines in the same year. In every year all of them are drawn, it comes first
  for its slot, ahead of a follow-up and of lines for that exact subject, if its
  own move or mood fits; otherwise that year it is skipped, never forced. At most
  once a year. One with no subject of its own goes to its market news's target.
  Only an earlier kind in the year may be required: market news, then
  headlines, then company news, then chatter. Market news itself never follows,
  so prices are untouched.
- **Movement conditions** (D302): any kind of line may also need an industry
  or a company - a named one, or the line's own subject or its industry - to
  have moved a certain way, using the same move bands. Any one condition that
  holds is enough; a line with none asks for nothing. Each line reads the year
  it is shown in (market news before its own dollars, D301); a whisper reads the
  year just played, at whose end it is heard.
- **Surprise bands:** revenue growth against what the regime leads one to expect -
  the middle of its growth band, with the long-match damping and the payout
  retention applied. Within 3 points AS_EXPECTED; 3 to 8 BETTER or WORSE; 8 or
  more MUCH BETTER or MUCH WORSE. **A company in DISTRESS is also expected to
  pay the year's loss** (D384, D391): its expected figure has
  `(price - 3) / price` of what is left taken out, on the price it ended last
  year at, exactly as its real revenue has. So a company priced 10 in an
  average DISTRESS year is expected to report revenue down about 50%, not 28%.
- **Whispers foretell next year** (§8.4, D205). Next year's industry swings and
  every living company's regime and growth roll are drawn a year early - at the end
  of each year, and at the match's start for year 1 - and kept. The first whispers
  are heard at the end of year 1, about year 2: nobody can trade in year 0, so a
  whisper then could not be acted on (D207).
- **One shared whisper and one of your own** (§8.5, D245). Every player hears the
  same **shared** whisper, about a subject picked evenly from every industry and
  every company still trading. Each player also hears a **personal** whisper that
  nobody else hears, about a different subject from the shared one (and from any
  squeeze or crash whisper). Two players' personal whispers may be about the same
  subject, from different sources. **Nothing on screen says which is which** (D246):
  the personal whisper is listed before or after the shared one, a different way
  each player and round, and players work out who knows what by talking. A player
  alone hears both.
- **A whisper is about how next year moves** (§8.6, D249), in five bands: falls
  sharply, falls, holds, rises, rises sharply. Its **true outcome** is, for a
  company, the change in its **value** - fair value times shares, so a split is no
  change - before market news, trading and any squeeze; for an industry, its whole
  performance next year, as the Industries tab will show it. Both are worked out
  from the kept draws and this year's record, nothing new drawn, by the game's own
  code on a copy. The edges:

  | Band | Company: value change | Industry: performance |
  |---|---|---|
  | Falls sharply | -20% or worse | -10% or worse |
  | Falls | above -20%, below -5% | above -10%, below -3% |
  | Holds | -5% to +5% | -3% to +3% |
  | Rises | above +5%, below +20% | above +3%, below +10% |
  | Rises sharply | +20% or better | +10% or better |

  Before D249 a whisper was about growth against what the regime led one to expect,
  so a company in distress could "do much better than expected" and still fall.
- **Each whisper has a source**, one of five, heard Rock Solid 5% of the time,
  Credible 10%, Hit-or-miss 25%, Questionable 30%, Gossip 30% (D253). The source
  decides how far the outcome the whisper tells is from the truth (D253; before
  it 85/60/40/30/20 true, Rock Solid 15% one band off):

  | Source | True band | One band off | Two or more off |
  |---|---|---|---|
  | Rock Solid | 65% | 35% | 0% |
  | Credible | 40% | 35% | 25% |
  | Hit-or-miss | 30% | 35% | 35% |
  | Questionable | 20% | 35% | 45% |
  | Gossip | 10% | 30% | 60% |

  One band off goes either way evenly (or the only way, at an end); two or more off
  picks evenly among the bands that far away. The line shown is one written for the
  outcome told.
- **A whisper never says "holds"** (D364). It tells falls sharply, falls, rises or
  rises sharply. Holds is still a real outcome: a company or industry can end the
  year flat, and then every whisper about it was wrong. Holds is left out of the
  bands one or more off, so one band off from falls is only falls sharply, and from
  rises only rises sharply. When the truth is holds there is no true band to tell,
  so a true roll is told one band off instead: falls or rises. A whisper predicts value, not the price: market news, trading and
  squeezes still move it. In a probe of 9,656 company-years, value moved the same
  way as the price 93% of the time. The history shows each settled outcome with its
  figure: "Outcome: rose sharply (+24%)".
- **The source's tooltip says how often its rating is correct** (D443):
  "QUESTIONABLE: Correct 48% of the time". Correct is the right direction, up or
  down. It is the first two columns of the table together, less the 13% of years
  that end flat: Rock Solid 87%, Credible 65%, Hit-or-miss 57%, Questionable 48%,
  Gossip 35%. Squeeze and crash whispers do not say it: their rating does not set
  their chance.
- **Each source has a name** (D252): one person per rating, the same every match,
  shown above the rating beside every whisper, the squeeze and crash whispers'
  Questionable source included. The names are content (a news book's Whisper
  Source Names, one box per starting rating, D305); placeholders `A. Whisper` to
  `E. Whisper` until written. Each may also have a full name, shown when the
  mouse rests on the short one, with "Rock Solid -> Credible" while
  it differs from the starting one (D306). (D250-D251 tried hidden ratings and earned reputation; reversed.)
- **A source's word moves with its record** (D304). Each person starts at the
  rating it is named for; the word shown is the one it has now, and it bends
  whispers with that word's odds and is heard as often as that word. One record
  for the match, counting every ordinary whisper of a round, every player's
  personal ones included. A meter per person: exact band +2, right direction but
  another band +1, the wrong way minus Rock Solid 12.7, Credible 3.0, Hit-or-miss
  1.7, Questionable 1.2, Gossip 0.6 (by its word now). At +4 it climbs a word, at
  -2 it drops one, and the meter restarts at 0. Never above Rock Solid or below
  Gossip. Squeeze and crash whispers count for nothing. VIEW HISTORY notes each
  change ("A. Whisper: Rock Solid -> Credible") under the first round that uses it.
- **Squeeze and crash whispers** (D214). When a company is FLAGGED at a year's end,
  a whisper is about a squeeze on the most shorted one. While one is SQUEEZED, a
  whisper that its squeeze is ending is heard as often as the squeeze would end
  next year on what is known now (D220), so more often as its shorts cover. Both
  are from a **Questionable** source and either can be wrong. Either comes on top of the two ordinary whispers, so that year
  has three (D218). Every player hears it: it is part of the shared round. Its outcome is whether it happened next year.
- **The final year has whispers too** (D219), about the settling year that ends
  the match (§12), which moves every price. A round's outcomes are
  shown in the Market tab's whisper history once the year it was about is played.
- **Without replacement.** A line is not repeated while another line that could fill
  the same slot has been shown fewer times.
- **Follow-ups** (D210, D347). A line may require other lines, of any kind, to have
  been shown in an earlier year. Until then it is never shown; once it may be, it is
  chosen ahead of every other line that fits.
- **A chained story plays once per run** (D347). A follower plays once each time
  what it requires is shown, so it never runs ahead of its start. A line that
  others require is held while anything after it in the chain, on every branch,
  has not played since it last did; there is no time limit, so a story left
  unfinished holds its start to the end of the match. Once freed, a start is
  bagged as if it had been drawn as often as the fewest-drawn of its rivals, so
  it does not jump the queue. A line in a chain is drawn at most once a year.
- **Plays once** (D347). A line with `plays_once` ticked is shown at most once a
  match; ticked on a chain's start, the whole story plays once.
- **Nothing matches, nothing shows.** No stand-in line, and the section's heading
  hides with it.
- **The same for everybody.** Every machine chooses the same lines. The market news
  is drawn by the host from the match's random numbers, like the special event it
  replaces, and sent by id; every other line is chosen on each machine from what the
  year drew, never taking a draw from the match's random numbers.

All the shipped text is placeholder - the category in capitals, then the conditions
(`IN THE NEWS: {company}, crash`) - until the owner writes it. Exceptions: the
owner's twelve market news headlines, the owner's industry headlines, the company
news ported from the base game's events, and the two reports, which code writes
(D215, D400): "Mafia HUD Scam's revenue fell 14%, far worse than expected (-3%).
The company is in distress and losing revenue." and "Energy fell again, worse than expected. Expected to rise next
year." A company that failed that year gets one sentence instead: "Mafia HUD Scam has gone
bankrupt." (D405).

**A failed company's price is 0, and so is the end of its ledger** (D405). The
year's "why the price moved" is worked out before the bankruptcy step, on a price
that can be below 0. For a company that fails, each line then takes off only what
was left of the price, in the table's order, so the ledger ends at 0 and no line
takes the price below it.

### 5.2 Messaging the desk traders — **not in the original**

In StalkleHeads a player can message any of the 24 desk traders on the MESSAGES
tab, under the heading DESK, and the trader answers after a short pause, its name and moving dots
("A. Value...") showing under the chat meanwhile (decisions.md D240,
D256-D262; the full design is npc-chat-feasibility.md). **It is not a rule of the
game**: like messages between players (D192), it changes nothing in the match.
A reply uses only what every machine already has, never what the host knows
early. Asking what a trader owns does name its largest position, which no
screen lists in full; traders may say it (D240).

- **Every reply is a line the owner wrote**, picked by rules. Nothing is
  composed, and nothing the player typed is ever repeated back.
- **What the player asked** is read from keywords (`src/data/chat/keywords.tres`)
  or a company named by its ticker, its whole name or a long word of its name. A
  named company wins over every keyword. Anything else is "not understood".
- **What the trader says** depends on its desk role and on the match: what it did
  last year, what it holds, whether it holds or is short a company or sold it
  last year, the latest year's mood, and the player's own latest trade this year,
  which it agrees with when the player bought what it holds or sold what it is
  against.
- **Asked about the market**, a trader may name the last year's figures: the
  mood, the index's move, and the companies that rose and fell most
  (D298; the slots are in text-slots.md). Before year 1 is played it answers
  as in a bull year, with a line that names none of them; if it has no such
  line, it says how it trades instead (D438).
- **Answered on the player's own machine.** Nothing is sent to the host, so the
  same message can get a different line on another machine. The same limit as
  any message applies: five in ten seconds.
- **No BLOCK** for a trader.
- **Suggested messages** (D263): in a trader's chat, typing `/?` or pressing
  the **?** button beside SEND lists one message per topic. Choosing one puts
  it in the box; it is sent only when the player presses Enter or SEND.

Every reply is a placeholder naming what was understood, such as
`GREETING (VALUE): placeholder`, until the owner writes them.

---

## 6. Splits

If a stalk's price is **above 150** after the base change and the event:

- Price is **halved, rounding up on an odd price** — `153 → 77`, not 76.
- Every holder's shares are **doubled**.

The live code is `CheckForSplitStalks()`:

```csharp
newPriceAfterSplit = price / 2;
if (price % 2 != 0) newPriceAfterSplit++;
```

> The owner's instinct was that it *should* round up. It already does. Note that a
> second, **dead** `SplitStalks()` function rounds *down*; it is commented out of the
> call path. Use the round-up behavior.

There is no cap on how high a price can go before splitting, and no limit on the
number of shares a player may hold.

> **StalkleHeads splits above 300** (`PriceIdentity.SPLIT_ABOVE`), not 150, with the
> same round-up on an odd price. A company and the fund, My Mutuals and Me Inc., both
> split. **The market index never splits; the fund does** (D410): the index the
> Market tab shows keeps going, and the fund's price is half the index after one
> split, a quarter after two.

---

## 7. Bankruptcy of a stalk

If a price reaches **0 or below**, the stalk goes bankrupt:

- Every holder's shares in it go to **0**. No compensation.
- The board entry stays visible, overlaid with **BANKRUPT!!!**
- A sound plays.

BERRY BONDS can never go bankrupt (it never moves).

---

## 8. Dividends

Paid per share, after splits, based on the year's mood:

```
payout = shares held × (bull year ? bullDividend : bearDividend)
```

Fixed per stalk — no randomness. Holdings in a stalk that went bankrupt this year
pay nothing, because the bankruptcy pass has already zeroed the share count.

> **StalkleHeads: dividends come from earnings and are paid on the holding
> (decisions.md D135, D385).** A company pays a share of its earnings per
> share, set by its payout policy and its regime; a company in DISTRESS pays
> nothing. The dividend per share is kept in tenths of a dollar, rounded down,
> and a holder is paid `shares x tenths / 10` in whole dollars, the fraction of a
> dollar dropped once. Ten shares of a company paying 0.7 are paid 7; one share
> is paid nothing. The index pays the average of its living companies'
> dividends, and the bond pays 1 to 5 a share against the market tide (§5,
> D389). Not in the original.

---

## 9. Loans

Only when loans are enabled, and only from **Year 2** onward.

**Not in StalkleHeads.** A StalkleHeads match created with Loans on has a **margin
account** instead, and none of §9.1-§9.6 applies to it; see §9.7.

**One loan per player for the entire game** — not one at a time. The original sets a
"has a loan" flag when a loan is issued and **never clears it**; the only line that
would reset it is commented out. So once a player has borrowed, they can never borrow
again, even after paying the loan off in full. Verified in
`GamePlayer.CmdRequestLoan` and every assignment to `doesPlayerHaveLoan`. This looks
more like an oversight than a design choice, but it is what shipped, and the port
reproduces it. See decisions.md D27.

**A toggle for repeat borrowing exists, off in the base game.**
`GameSettings.multiple_loans_enabled` lets a player borrow again once their loan is
settled, still one loan at a time. It is for StalkleHeads (decisions.md D159), which
turns it on for every match since S5 (D171); nothing in the base game turns it on.

### 9.1 Terms

| Rule | Value |
|---|---|
| Maximum principal | 25% of current net worth (`(int)(netWorth * 0.25)`) |
| Minimum principal | 100 |
| Term | 10 years (10 payments) |
| Interest | 6%, **compound, annual** |
| First payment due | the **following** year |
| Loans per player | **One, for the whole game** |

### 9.1.1 Two implementation details that change the math

Both come straight from `GamePlayer.CmdRequestLoan` and are easy to get wrong:

- **The term counter starts at 11, not 10.** A new loan is created with
  `yearsRemaining = 11`, while its opening minimum payment is amortized over **10**.
  The year-end pass decrements the counter before assessing anything, so the extra
  year is consumed immediately. Start it at 10 and every payment figure comes out
  wrong.
- **A new loan is flagged as already paid for the current year.** `paidThisYear` is
  set `true` on creation. That is how "your first payment is next year" is
  implemented: the first year-end sees the loan as paid, counts no miss, and simply
  charges interest. A player *may* still pay in the year they borrow, which is legal
  but produces a different (longer, cheaper-per-payment) schedule.

### 9.2 Minimum payment — standard annuity amortization

`GamePlayer.LoanMinimumPayment(loanAmount, years)` computes:

```
denominator = (1.06^years − 1) / (0.06 × 1.06^years)
minPayment  = (int)(loanAmount / denominator)
```

That `denominator` is the **present-value annuity factor** at 6%. So this is the
textbook amortizing-loan payment, `principal / a(n, 6%)`, truncated to an integer.

For the standard 10-year term, `a(10, 6%) ≈ 7.360087`, so:

```
minPayment ≈ loanAmount / 7.360087
```

A 2,500 loan (the max for a player worth 10,000) gives a minimum payment of **339**.

This settles the open question: **interest is compound, and the scheme is a proper
amortization**, not simple interest.

### 9.2.1 The canonical schedule

> **This section was corrected during Phase 2.** An earlier version of this document
> gave a trace built from a model that started the term counter at 10 and omitted the
> interest-only first year. Both were wrong (see §9.1.1), so its figures were wrong
> too. The trace below is taken from the implemented `LoanRules` and is asserted
> year-by-year in `tests/unit/test_loan_rules.gd`.

A 2,500 loan — the maximum for a player worth 10,000 — where the player pays nothing
in the year they borrow (which is explicitly not a miss) and then pays the minimum
every year:

```
taken:  balance 2500, min payment 339, years_remaining 11, paid_this_year true

  yr  1: paid    0  (not a miss)      +interest 150  -> 2650
  yr  2: paid  339  -> 2311           +interest 138  -> 2449
  yr  3: paid  339  -> 2110           +interest 126  -> 2236
  yr  4: paid  339  -> 1897           +interest 113  -> 2010
  yr  5: paid  339  -> 1671           +interest 100  -> 1771
  yr  6: paid  339  -> 1432           +interest  85  -> 1517
  yr  7: paid  339  -> 1178           +interest  70  -> 1248
  yr  8: paid  339  ->  909           +interest  54  ->  963
  yr  9: paid  340  ->  623           +interest  37  ->  660
  yr 10: paid  339  ->  321           +interest  19  ->  340
  yr 11: paid  340  ->    0                          ->    0   PAID OFF

settled after exactly 10 payments. Total paid 3,392 on 2,500 borrowed.
```

Four things this establishes:

1. **Exactly ten payments, landing precisely on zero.** The advertised "10 year"
   term is real: one interest-only year, then ten payments in years 2–11.
2. **The payment holds at 339 throughout**, drifting to 340 twice. That is the ±1
   integer-truncation drift the write-up describes, and the port preserves it rather
   than "fixing" it.
3. **Interest is charged before the player's first opportunity to pay**, taking the
   balance from 2,500 to 2,650. A borrower never owes less than they borrowed.
4. **Total interest over the term is 892** on 2,500, which is what compound 6% over
   ten amortized years should cost.

**Correction to a claim made earlier:** a previous version of this document asserted
that holding the payment fixed instead of re-amortizing would leave a residue, and
the porting plan listed a guard test for it. That was an artifact of the wrong term
counter. With the correct setup the minimum barely moves, so holding it fixed is
nearly identical and no such guard test is meaningful. The re-amortization still
matters for *overpayment* (§9.4), where it visibly lowers the next minimum.

Other verified minimum payments at the 10-year term: principal 100 → **13**,
1,000 → **135**, 10,000 → **1,358**. The annuity factor is `a(10, 6%) ≈ 7.360087`.

### 9.2.2 Never paying: the default schedule

Same loan, player never pays:

```
  yr  1: no miss (first year is free)   +interest 150  -> 2650
  yr  2: miss 1   penalty +265 (10%)    +interest 174  -> 3089
  yr  3: miss 2   penalty +463 (15%)    +interest 213  -> 3765
  yr  4: miss 3   ->  DEFAULT: cash 0, net worth 0, all holdings seized
```

Note the default lands on the **fourth** year-end, not the third, because the year
the loan is taken is free.

### 9.3 Yearly loan processing (`AdjustLoans`)

Per loan, in this order:

1. `yearsRemaining` decrements.
2. If the player **did not pay** this year, `missedPayments` increments and:
   - **1st miss** — balance × 1.10, then minimum payment re-amortized over the
     remaining years.
   - **2nd miss** — balance × 1.15, then re-amortized.
   - **3rd miss** — **player bankrupt**: cash set to 0, net worth set to 0, all
     holdings removed, loan destroyed.
3. If the player **did** pay, the paid-this-year flag resets.
4. **Balance × 1.06** — interest applied unconditionally, after the payment.

Because the payment is deducted before interest is applied, and the payment is the
annuity amount, the balance amortizes to zero over the term. The math is sound.

### 9.4 Making a payment (`CmdPayLoan`)

Validated server-side, in order:

- Payment must be **≥ the minimum**. Partial payments are rejected with an error.
- Payment must be **≤ cash on hand**, else rejected with an error.
- Payment is **clamped** down to the outstanding balance, so you cannot overpay into
  a negative balance.
- Overpayment **is** allowed, and then the minimum is re-amortized over
  `yearsRemaining − 1`, which is why the owner saw a minimum drop from 657 to 631.
- The ±1 year-to-year drift in the minimum is the `(int)` truncation in the annuity
  formula. It is expected, and the port should reproduce it rather than "fix" it.
- Paying the balance to 0 marks the loan paid off.

### 9.5 Payment prompt is advisory, not blocking

A player with a loan is **prompted** to pay the minimum before ending their turn,
but is **never forced to**. This is a deliberate design choice by the owner: the
player may choose to miss a payment and eat the penalty, but the game must never
penalize them for something it *hid* from them. The prompt must be clearly visible
and dismissible, never a silent default.

### 9.6 At game end

An outstanding loan balance is **subtracted from net worth**, and the balance is
updated for the final year like any other.

### 9.7 StalkleHeads: a margin account instead of loans — **not in the original**

Asked for by the owner as "trading on margin", studied in
[margin-trading-study.md](margin-trading-study.md) and accepted on 2026-11-29
(decisions.md D265-D270, D273, D274). Built in `src/sim/margin_rules.gd`, which every
rule below names a function of. All money is whole numbers and every division
truncates, as everywhere else in the game.

**When.** Only in StalkleHeads, and only when the match was created with **Enable
Margin Accounts** ticked (the base game's Loans switch, which the title screen words
that way when StalkleHeads is chosen): `MatchSetup.apply_mode_rules` then turns `GameSettings.margin_enabled` on and
the loans off. The base game never has a margin account. Trading opens in year 1, so
borrowing does too (the loans wait until year 2).

**The account.** One whole number per player, `PlayerState.margin_owed`, starting at
0. No term and no minimum payment.

| Term | Rule | Function |
|---|---|---|
| Equity | cash + holdings value − margin owed. The same figure as net worth | `equity` |
| Borrowing limit | margin owed at most **50% of equity**. Borrowing does not change equity, so the limit does not move as you borrow. Truncated | `owed_limit` |
| Borrowing room | limit − owed, never below 0; **0 in a margin call** or when bankrupt | `borrowing_room` |
| Buying power | cash + borrowing room | `buying_power` |
| Equity % | equity × 100 / holdings value, truncated; 100 when nothing is held | `equity_percent` |
| Interest | **8%** of margin owed, truncated, added at the year end | `interest_due`, `year_end` |

So holdings can reach 1.5 times equity: $150 of stalks for every $100 owned.

**Borrowing**, two ways (D268):

1. The **Margin Account** dialog's BORROW box borrows cash, up to the room.
2. A **BUY** that costs more than cash borrows the shortfall, within buying power, but
   **only when the player has switched on Buy on margin** in the dialog. The switch is
   off at the start of every match. With it off, a BUY over cash is refused as
   without margin; when buying power would cover it, the grayed BUY's tooltip says
   what it costs and what cash there is, and to tick "Buy on margin" in the MARGIN
   menu, so the player learns the switch exists. The first BUY that would borrow asks
   first, saying how much it borrows and at what rate; a **Don't show again** box, kept on this machine between
   matches, stops the question, and Settings turns it back on. A BUY within cash never
   borrows. The quantity box's most-affordable number is what cash buys; with the
   switch on and cash buying no shares of that company, it shows what buying power
   buys instead, in a grayed red. While cash is shown, its tooltip adds the margin
   number.

The host never borrows for a player who has not switched it on: the BUY request
carries the switch (`allow_borrow`), and the host checks the buy and the borrowing
together.

**Repaying** any amount up to cash and up to what is owed, at any time, from the
dialog or from the REPAY line at the bottom of HOLDINGS' money lines (`validate_repay`, `repay`;
the empty box offers `most_repayable`, cash or what is owed if less). Selling does not repay by itself.

**The year end** (StalkleHeads step 11, where loans would be; `year_end`):

1. Interest, 8% of margin owed, is added to it.
2. **Wiped out**, if equity is now 0 or less: everything is sold at the year's closing
   prices, the money repays what it can, the rest is **written off**, and the player
   is bankrupt, as a third missed loan payment makes them in the base game (§9.3).
   Those sales enter next year's order flow.
3. Otherwise the **margin call check**: a player who owes anything and whose equity is
   **below 30%** of holdings value (equity × 100 < holdings × 30, so exactly 30% is
   not a call) is put in a margin call (`PlayerState.margin_call` set). Anyone else
   has it cleared.

Dividends are paid at step 10, before this, so they count toward equity.

**In a margin call**, through the next trading window (D273):

- The call is **open** while the player was called at the last year end **and** equity
  is still below **40%** of holdings (`is_in_call`). It is made at 30% and cleared at
  40%, so interest alone does not put the player straight back into one next year.
- **Selling settles it.** Sale money counts in equity and not in holdings, so selling
  raises equity's share. The amount to sell is `call_amount`: holdings − equity × 100 /
  40, clamped to between 0 and what is owed. Repaying from cash afterwards only lowers
  what is owed; it does not change the ratio, so repaying alone never settles a call.
- **BUY is refused** ("You have a margin call. Sell and repay first.") and so is
  borrowing. Selling and repaying are allowed.
- Once settled, a BUY that would take equity back below 40% is refused ("That would put
  you back in a margin call.") until the next year end. The quantity boxes' "most you
  can buy" is cut to the same limit (`shares_within_call_limit`): (equity × 100 −
  holdings × 40) / (40 × price) shares, rounded down.
- READY asks first, saying what will be sold and listing the sale holding by holding,
  from the same `forced_sale_plan` the year carries out (D311), and never blocks (as
  §9.5's loan reminder does not).

**Warnings before a wipe-out** (D274, added after one arrived unannounced). A call is
only checked at the year end, so a big enough fall in one year goes straight from no
call to wiped out. So:

- The dialog says how far the stalks can fall before a call and before a wipe-out, as
  two rows of its figures list: **Fall to before margin call** $X and **Fall to before
  wipe-out** $Y, each with the fall in percent of today's value. Both are "below
  this" lines: at $X there is no call and at $Y no wipe-out, one dollar less makes it.
  Both count this year end's interest, as the checks do: $Y is what will be owed less
  cash, plus one (`holdings_at_wipe_out`), $X is what will be owed less cash × 100 /
  70, rounded up (`holdings_at_call`). The percents (`call_fall_percent`,
  `wipe_out_fall_percent`) are rounded **down**, so "a fall of more than P%" is never
  safe when it says it is not. "None" when cash covers what will be owed, "Now" for the
  call line in a call, "--" when nothing is owed.
- **Colors** (presentation only; no rule depends on them): Equity % is green at 55% or
  more, yellow from 40% (where a call clears and READY starts warning) to 54%, red
  below 40% and always red in a call. A fall line is green when it is 40% or more
  away, yellow from 20% to 39%, red closer than 20%. Owing nothing is always green.
- The terms end with a sentence saying what a wipe-out is and that one year can bring
  it without a call.
- READY asks first whenever something is owed, no call is open, and equity is below
  40% (`is_wipe_out_close`), in the owner's words: "Your equity is N% of your stalks.
  You will be wiped out if your stalks fall by more than P%, or they have a combined
  value below $Y. Everything will be sold and you will be bankrupt." then, as a
  paragraph of its own, "There will be a margin call if your stalks fall by more than
  Q% to below $X in value." "You will be wiped out", P% and $Y are in red. When prices
  holding already makes a call once this year's interest is added, there is no fall to
  name and the second paragraph reads "There will be a margin call unless your stalks
  rise to at least $X this year." Never a block; Go back opens the margin account.
- **After a wipe-out, YOU WERE WIPED OUT** shows in front of the news: each holding
  at the year's start and end, the cash, the total, what was owed (with the year's
  interest) and the equity, as a table ruled between rows, under the owner's
  explanation: the combined worth, the interest and what was owed, the equity, that
  everything was sold and the player is bankrupt, and what was written off. The year's start is recorded at step 0 for everyone who owes
  (`MarginRules.record_year_start`), after any forced sale.

**The forced sale**, at the very start of the next year, before anything is drawn
(StalkleHeads step 0; `forced_sale_plan`, `apply_forced_sale`): for each player whose
call is still open, stalks are sold at the prices the player saw, **largest holding by
value first**, ties in board order, whole shares **rounded up**, until the call amount
is raised. The money repays margin owed and any surplus is cash. The call flag is
cleared, whether a sale was needed or the player had already settled. The sales are
trades like any other, so they enter that year's order flow. An away player is sold
for the same way.

**At game end.** Net worth already subtracts margin owed. The last year end makes its
check, but there is no next window, so no forced sale follows. A call cannot be escaped
by the match ending, since equity is what is ranked either way.

**Who sees what** (D270, changed by D339). Calls, forced sales and wipe-outs are
**announced to every player** in the year in review's **MARGIN CALLS** section, one line
each: the player, the event, and the equity and what must be sold (a call), each sale
and the total (a forced sale), or "bankrupt" (a wipe-out). Interest alone is not
announced. The full record for the year (what was owed, the interest, the equity) is
still shown only to that player, in YOUR MARGIN ACCOUNT, and after a forced sale in a
**SOLD FOR THE MARGIN CALL** panel listing each sale (D312). The account itself travels in every snapshot like every other figure (D105),
so a promoted host enforces the same sale.

**Why the rate is 8%.** It must stay above the bond's yield (BERRY BONDS pays 3% at rest, at most 5% (D389)),
or borrowing to hold the bond is free money.

---

## 10. Yeehaw

Purely social. No mechanical effect. The owner calls it **a critical feature**.

- Any player may **request** one: *"Can I get a yeehaw?"* All other players are
  notified.
- Any **other** player may **give** it. You cannot give one to yourself, so a
  1-player game can neither give nor receive.
- When given, **all players hear the "YeeHaw!" sound**.

**In this port** (D333) there are four yeehaw clips, not one. Each yeehaw plays
one picked at random, and every player hears the same one.

Implemented via `PlayerRequestOrGiveYeehaw` → `CmdRequestYeehaw` /
`CmdGiveYeehaw` → `RpcYeehawRequested` / `RpcYeehawGiven`, with the sound broadcast
through `RpcPlayBearOrBullSounds("yeehaw")`.

> Because it is trivial logic that nonetheless requires a request, a broadcast, and
> an authority check, Yeehaw makes an excellent **first networked feature** to build
> and prove the RPC path with.

**Ported, Phase 5.** A pending request is **match state**, not an event: one
request at a time, synced to everybody, exactly as the original kept it. That is
what lets a single button do both jobs — it reads "Can I Get a Yeehaw?" until
somebody asks, then "Give Yeehaw" for everyone else.

`YeehawRules` holds the checks. The self-yeehaw rule is enforced on the host and
a client cannot route around it: the giver comes from the sender's peer id and
the receiver is whoever is asking, so **neither end of the gesture travels in the
packet** (decisions.md D45).

Two deliberate differences from the original, both documented: the asker's button
is disabled rather than hidden, so the top bar does not reflow (D37); and an
unanswered request is cleared when the year advances, where the original left it
pending forever and locked the button for the rest of the match (D52).

The sound is wired: a given yeehaw plays a yeehaw clip for everybody, through the
`Audio` autoload (decisions.md D72). The session picks which of the four
(`_pick_yeehaw_clip`, its own random numbers, never the match's), and on a
networked match the host sends the pick with the yeehaw (D333).

---

## 11. Buying and selling

- Bought from the *Available Stalks* board; sold from *Your Stalks*.
- Proceeds on sale: `shares sold × current price`.
- **No limit** on total shares a player may hold.
- **No short selling.** A player can sell only shares they hold. This holds in
  StalkleHeads too (design §14 q10): only the NPC desk's SHORT traders sell short,
  and players bet against a company by reading them (decisions.md D164).
- Purchases are validated against cash on hand server-side
  (`StalkManager.GetPriceOfPurchase` / `PlayerBuyOrSellStalks`).
- **Who owns what is public; how many is not shown.** *Not in the original.* A
  stalk's Investors list names its holders (D103), and hovering a player in the
  rankings lists what they own (D336). Holding one share is enough to be listed.
  BERRY BONDS is never named in either. Share counts are on every client (D105)
  but no screen shows another player's.

### Failed purchase feedback — improve on the original

The original **failed silently** when a purchase exceeded cash, showing only the
maximum affordable as placeholder text in the input field
(`GetMaxPlayerCanAfford` / `RpcMaxPlayerCanAfford`).

The port must give real feedback. Agreed direction: an error state on the buy
control — red text and/or a rejection sound — plus a clear affordable-maximum
affordance. As built, every refused buy or sell returns a reason, and the board
shows it on its error line (decisions.md D26).

---

## 12. Final year and game end

With a limit of N years, players play out year N normally, including buying and
selling. After they ready up on year N:

- One final year advance runs, with the **full** end-of-year sequence.
- Players **cannot buy or sell** during it. Holdings can still change through splits
  and bankruptcies.
- Net worth is recalculated, the winner is declared, and the game ends.

`CalculateNetWorth` triggers `DetermineWhoWonGame()` once
`currentYear > maxNumberOfYears`.

**Playing on (port only).** The original stops here. The port's result screen
offers **JUST ONE MORE TURN** in a single-player match and, in a networked match,
on the host's screen.

- Pressing it plays the same match on: the same seed, nothing reset, trading open
  again.
- It never ends by itself. The player leaves when they like.
- The winner stays the one declared at the real end.
- The configured length still governs everything tuned by it.
- The year label drops the length (`Year: 23`).
- **In a networked match the host decides**; nobody votes. Each client's result
  screen then says "<host> has continued the game" and offers **Play On**.
  Before the host chooses, a client may press **Request to Play On**, which only
  names them on the host's screen. Playing on and a rematch rule each other out.
- **Who is waited on is the ordinary year's rule**: every player present who has
  not pressed Finish, including anyone still reading the results. A player who
  leaves keeps an away seat, as in any match. See decisions.md D332.

Money in any match stops at 4e18 rather than wrapping round. Only a match played
on for centuries gets near it. See decisions.md D308 and
[one-more-turn-plan.md](one-more-turn-plan.md).

---

## 13. Steam achievements

25 achievements. The port **reuses the original's App ID, 1821800**
(decisions.md D57), so these names must match what the Steam partner backend
already holds — a name that disagrees does not error, it just never unlocks.

The catalog lives in `src/data/achievements.gd`, which is the single source of
truth for the ids. The table below is the same information in prose, read out of
the original's `SteamAchievementManager.cs` and its callers.

| Id | Unlocked by |
|---|---|
| `SSS_Win_One_Game` | Win a game |
| `SSS_WIN_TEN` / `_HUNDRED` / `SSS_WINS_THOUSAND` | 10 / 100 / 1000 lifetime wins (stat `sss_wins`) |
| `SSS_Lose_One_Game` | Lose a game |
| `SSS_LOSES_TEN` / `_HUNDRED` / `_THOUSAND` | 10 / 100 / 1000 lifetime losses (stat `sss_loses`) |
| `SSS_NETWORTH_FIFTY` | Finish with net worth >= 50,000, **and** starting cash <= 10,000 |
| `SSS_NETWORTH_HUNDRED` | Finish with net worth **<= 100**. A wipe-out, despite the name |
| `SSS_ONE_MIL` / `SSS_ONE_BIL` | Cumulative net worth across all games >= 1,000,000 / 1,000,000,000 (stat `lifetime_networth`) |
| `SSS_DOUBLED` | Finish with >= 2x your starting cash |
| `SSS_HALVED` | Finish with <= half your starting cash |
| `SSS_MORTGAGE` | Play a match of 30 years or more |
| `SSS_CENTURY` | Play a match of exactly 99 years |
| `SSS_TOOK_OUT_LOAN` / `SSS_PAID_LOAN` / `SSS_DEFAULT_LOAN` | Borrow / pay off / default |
| `SSS_SPLIT` | Hold a stalk that splits |
| `SSS_ALL_IN` | Hold **300 or more shares of one stalk** |
| `SSS_BANKRUPT` | Hold a stalk that goes bankrupt |
| `SSS_DIVERSIFIED` | Hold **>= 10 shares of all ten stalks** at once |
| `SSS_YEEHAW_ONE` / `SSS_YEEHAW_HUNDRED` | Give 1 / 100 yeehaws (stat `sss_yeehaws`) — **given**, not received |

**The casing bug, resolved.** Steam's achievement API names are case-sensitive,
and the original hedged: it set both `SSS_WIN_ONE_GAME` and `SSS_Win_One_Game`,
and both `SSS_LOSE_ONE_GAME` and `SSS_Lose_One_Game`.

Both were read off the partner backend on 2026-11-14, and the answer is **not**
what the majority pattern suggests: the two singular "one game" achievements are
`Title_Case` (`SSS_Win_One_Game`, `SSS_Lose_One_Game`) while every other id
shouts. Guessing from the other 23 would have got both of them wrong, and a
wrong name does not error — the achievement simply never unlocks.

The shouting variants are dead. Do not reintroduce them.

### Faithful but fragile, worth fixing in the port

The original's lifetime counters test `== 1000` and `== 100` rather than `>=`.
If a `StoreStats` call ever fails on exactly the right game, the achievement is
missed forever. The port uses `>=` throughout (`src/sim/achievement_rules.gd`).
This changes no outcome that the original would have produced correctly.


---

## 14. Confirmed bugs in the original

Carried here so the port fixes them deliberately rather than inheriting them.

| # | Issue | Decision |
|---|---|---|
| 1 | Last special event in each pool unreachable (`Count - 1`) | **Fix** |
| 2 | `Random.Next` max-exclusive makes stat-block maximums unreachable | **Fix** — make ranges inclusive, and test it |
| 3 | Dead `SplitStalks()` rounds down, live path rounds up | Keep **round up** |
| 4 | Duplicate mixed-case Steam achievement IDs | Use one canonical casing |
| 5 | Silent failure on unaffordable purchase | **Fix** — visible error |
| 6 | BERRY BONDS special-cased by string comparison | **Fix** — data flag |

---

## 15. Still open

- **[OPEN]** Whether the long-game softening thresholds, already `GameSettings` fields, become
  options a player can see (§4.4).

Steam App ID reuse is settled: the port reuses 1821800 (decisions.md D57).

## 16. Saving and loading a game — **not in the original**

The original had no saved games. The port adds them (decisions.md D452).

- **When.** A game can be saved whenever the escape menu is open: in year 0,
  during a year, on the result screen, and in a match played on past its end.
  A year is worked out all at once, so there is no half-finished year to save.
- **What comes back.** The whole game: every player's cash, stalks, loan and
  margin account, the prices and every year so far, the market and the NPC
  desks, and the random stream exactly where it was. The game then plays on
  exactly as it would have without the save. Every whisper each player heard
  comes back too, because whispers are worked out from the game's record.
- **What does not.** Chat and NPC chat. A loaded game starts with empty
  conversations.
- **Readiness.** Nobody is ready in a loaded game; the year waits for
  everybody again.
- **Names.** A save with the same name as another replaces it, after asking.
- **Kinds.** A single-player save loads only as a single-player game, from
  SINGLE PLAYER. A hosted game is saved by its host, once it has started, and
  loads only online, from HOST ONLINE. Any other player can save it too, once
  it has started; loading their save makes them the host, with every other
  seat held, the old host's included (decisions.md D454).
- **A loaded hosted game** opens in a new, invite-only lobby. Each player's
  seat is held for their Steam account: they get it back, with its money and
  stalks, when they join. Nobody else can take it unless the host frees it
  (FREE SEAT); whoever joins next then takes it, with its money and stalks,
  under their own name. Nobody new can join without a freed seat. The host
  may start with seats still held: those players are away, and paid and
  charged as away players are, and may join after the start. MAKE PUBLIC
  lists the lobby for anybody to find. (decisions.md D453.)
- **Versions.** A save from another build loads if it uses the same save
  format and the same content. If a rule changed between the builds, the rest
  of the game plays by the new rule.

## 17. What stalks have made you — **not in the original**

The game keeps what each player has paid for and made from every stalk they ever
bought (decisions.md D458). It is a record only: no price, dividend, loan or result
depends on it. Whole dollars throughout.

- **Cost.** What was paid for the stalks still held. A buy adds to it.
- **A sale** takes away a part of the cost: cost × sold / held, rounded down. What
  the sale brought in, less that part, is added to **sold**. Selling everything
  takes all of the cost, so no dollar is lost to rounding.
- **A split** changes nothing but the count, so the average paid halves.
- **A bankruptcy** of the stalk, a loan default and a margin wipe-out book a sale
  for nothing. A forced sale for a margin call books an ordinary sale.
- **Dividends** are added as they are paid.
- **Gain** = worth now − cost. **Total** = gain + sold + dividends.
- **This year** is how much the total changed over the last year played. Buying or
  selling at the market price does not move a total.

All of a player's totals together are their net worth, less the cash they started
with, plus the interest and penalties borrowing has cost them.

### What stalks have made you: an example

StalkleHeads, where a price above $300 splits:

| What happens | Held | Cost | Average | Sold | Dividends |
|---|---|---|---|---|---|
| Buy 10 at $100 | 10 | $1,000 | $100 | | |
| Buy 10 at $140 | 20 | $2,400 | $120 | | |
| Sell 5 at $160 | 15 | $1,800 | $120 | +$200 | |
| The price reaches $302 and splits to $151 | 30 | $1,800 | $60 | +$200 | |
| A dividend of $1.20 a share | 30 | $1,800 | $60 | +$200 | $36 |

Worth 30 × $151 = $4,530, so the gain is $2,730 and the total $2,966. Checked the
other way: $800 from the sale + $36 + $4,530 − $2,400 paid = $2,966.

### Return, and the market's

**Return** is net worth against the starting cash, in percent. **The market's** is the
same for that cash put into My Mutuals and Me Inc. when trading opened, at the end of
year 1, with every dividend buying more of it. Fractions are kept, because nobody is
really trading. **Difference** is one less the other, in points, from the two as shown.

---

## 18. Bots — **not in the original**

A match can have up to nine **bots**: players the game plays (decisions.md D462 to D465).

**A bot is a player in every rule about money.** It starts with the same cash, trades at
the same prices, is paid the same dividends, can borrow, can go broke, is ranked, and can
win. Three things differ:

- It trades and is ready as soon as a year opens, so a year never waits for one.
- A year needs a person. With every person away, the match waits.
- It does not answer a yeehaw. A person with only bots cannot ask for one (§10).

**What a bot knows** is what a person can see: prices, last year's changes, dividends,
and its own cash, stalks and loan. Nothing about what comes next.

### Bots online

- The host adds bots in the lobby with ADD BOT, up to the game's player limit, and removes
  one with the X on its row. Guests cannot.
- **A person comes before a bot.** Somebody joining a full lobby takes the last added
  bot's place. A lobby full of people is full.
- No bot joins or leaves once the match has started. If the host leaves, the bots play on
  under the next host.
- **A rematch** starts with as many bots as the finished match had.
- **In a loaded game's lobby** the host can give an empty seat to a bot (ADD BOT on its
  row), or free a bot's seat for a person (FREE SEAT). The seat keeps its money and stalks.

### Bots in the base game

**How it chooses.** Each bot has two tastes for the whole match, one stronger (50% to 75%)
than the other. Never both RISER and DIP, which cancel out.

| Taste | Likes a stalk that |
|---|---|
| DIVIDEND | pays well for its price |
| RISER | went up last year |
| DIP | went down last year |
| SPLIT | is priced close to splitting |
| CHEAP | has a low price |
| SAFE | does not move much, the bond most of all |

Every year it scores each stalk from 0 to 1 on its tastes, moves the score up or down by
up to 0.2 at random, and adds 0.15 for a stalk it already holds. It puts equal money into
the best two to five and keeps 3% to 20% in cash. How many, and how much, is fixed for
the match. A holding close to the right size is left alone.

**Loans.** With Loans on, about 30 bots in 100 borrow once, in year 2, 3 or 4, for half
the most they could. They pay the minimum every year, selling stalks if they must.

### Bots in StalkleHeads

**How it chooses.** Each bot blends two of these strategies for the whole match, one
stronger (50% to 75%) than the other. Never both MOMENTUM and CONTRARIAN.

| Strategy | Likes a company that |
|---|---|
| VALUE | is cheap for its earnings |
| MOMENTUM | rose most last year |
| CONTRARIAN | fell most last year |
| INCOME | pays the best dividend for its price |
| GROWTH | grew its profit most |

Every year each strategy ranks the companies, 1 for the best down to 0 for the worst. The
bot adds the two by weight, moves the result by up to 0.08 at random, and adds 0.12 for a
company it already holds. It buys the best 3 to 5, with more money in the better ones, and
keeps 3% to 20% in cash.

- About 35 bots in 100 always keep 10% to 40% of what they invest in My Mutuals and Me Inc.
- About 30 in 100 move 30% to 70% of it into BERRY BONDS after a bear year.
- **They never borrow on margin** and, like every player, cannot short.

**Their trades move prices** the way any player's do, so the same seed plays out
differently with bots. In the base game no trade moves a price, so there it does not.

Bots are not on the MESSAGES page, and whispers only a bot was sent do not count toward a
whisperer's reputation.

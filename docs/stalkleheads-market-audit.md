# StalkleHeads market audit (2026-12-09)

An audit of how StalkleHeads prices are made and how they behave over many
matches. It was run before adding anything new to the market, to find what is
already wrong. **Status:** build plans 2 and 3 below were built (D383-D389);
the rest was measured, not adopted. The audit's measurements themselves
changed no game code.

**The yardstick.** This is a casual game for friends. The market has to be
*believable* and feel *fair*; it does not have to be a realistic simulation.
So each finding is rated by one question: would a player notice it, and would
it look unbelievable or unfair? Something no player can see is rated low even
when it is unrealistic.

Terms used here (regime, multiple, flow, squeeze, the desk, the index) are in
[glossary.md](glossary.md). How a price is made is in
[stalkleheads-design.md](stalkleheads-design.md) §3.

## How it was measured

`tools/market_audit.gd` plays seeded matches through the game's own year
resolver and counts what happens. To repeat it, from the project root, with
`<godot>` the console executable ([development.md](development.md)):

```
<godot> --headless --path . --script res://tools/market_audit.gd -- --seeds=300 --years=10
<godot> --headless --path . --script res://tools/market_audit.gd -- --seeds=300 --years=25
```

- 300 matches each: seeds 0 to 299, the shipped 18 companies and NPC desk, no
  players.
- Market news is made even (every company has the same five lines), because
  the shipped news is part-written and uneven
  ([stalkleheads-tuning.md](stalkleheads-tuning.md), "Market news coverage").
- A "company-year" is one company in one year: 53,832 of them at 10 years,
  132,810 at 25.
- Two findings also use the balance tool (`tools/balance_report.gd`), 1,000
  matches each. They say so.

## The root cause: cheap stocks

Most of what follows comes from one fact. **Prices are whole dollars, news is
whole dollars, and nothing stops a price sinking to a few dollars and staying
there.**

A company's profit can never reach zero. Its margin is pulled toward a target
that is never below 1%, and revenue only shrinks by a percentage. So the
earnings side of a price shrinks toward zero without arriving. A failing
company does not go bankrupt from its losses. It becomes a 1-to-5-dollar stock,
and then either the whole-dollar rounding takes it to 0 or a news line does.

| | 10 years | 25 years |
|---|---|---|
| Company-years priced 10 or under | 4.2% | 7.9% |
| Company-years priced 25 or under | 13.2% | 21.4% |
| Surviving companies priced 10 or under at the end | 9.9% | 14.5% |
| Years with at least one company priced 10 or under | 44.8% | 65.8% |

At those prices the rest of the model stops working, as the findings show.

## Findings a player would notice

### 1. The index says the market is up when the stocks are not

The index (My Mutuals and Me) moves by the plain average of every company's
percentage move. A 1-dollar stock that goes to 3 is +200%, and counts exactly as
much as the largest company on the board.

| Over the match | 10 years | 25 years |
|---|---|---|
| Index price, as the game computes it (mean) | +30% | +210% |
| Index price from only the companies priced over 10 each year (mean) | +13% | +72% |
| Average company's total return, dividends counted (mean) | +19% | +51% |
| A typical average company (median, quality 50) | -4% to -12% | +1% to -21% |

- In a year with a cheap company on the board, the cheap companies move the
  index by 6.0 points on average. The index's typical move is about 10.
- In 15.3% of those years they decide whether the year is a bull or a bear.
- The index move also picks the year's market news line and sets next year's
  sentiment, so both inherit the distortion.
- It is why bull years are 57% at 10 years and 62% at 25.

**Rating: flaw.** The index is the one number that tells a player how the
market did. It disagrees with the board they are looking at.

### 2. News dollars are the same size on a 250-dollar stock and a 5-dollar stock

A market news line moves its company by a fixed number of dollars (-10 to +15 in
the base set).

| Price the line lands on | The hit, as a share of the price (mean) |
|---|---|
| 201 and over | 3.4% |
| 101-200 | 6.0% |
| 51-100 | 11.0% |
| 26-50 | 23.0% |
| 11-25 | 48.8% |
| 6-10 | 111.0% |
| 1-5 | 286.9% |

- 18.5% of all news hits are a quarter or more of the price they land on
  (28.9% at 25 years).
- The largest one-year rise seen was +1,700% (+2,700% at 25 years): a cheap
  stock given a good line.
- **Bankruptcies:** 69 in 300 matches (0.23 a match). 26 of them would have
  survived the year without that year's news line. At 25 years: 284 (0.95 a
  match), 117 of them by that year's line.
- The price the year before a bankruptcy: median 2 dollars, nine in ten at 10
  or under.

**Rating: flaw.** A routine "the market fell" line wiping out a company reads
as arbitrary. So does a stock going up eighteenfold on a routine good one.

### 3. Many dividends round down to nothing

A dividend is worked out per share and the fraction of a dollar is dropped.

- 18.7% of all dividends the companies' own policies owe are never paid.
- 26.1% of company-years that owe a dividend pay 0 (35.0% at 25 years).
- By price: 68% of payers priced 26-50 pay nothing; 98% of those priced
  11-25; all of those priced 10 or under.
- A paying company's typical yield is 1.7% (median). The bond pays 3%, safely.
- A split can cut a dividend. 5 dollars a share becomes 2 on twice the shares:
  4 where there were 5.

**Rating: tuning.** A player holding a "dividend" company that pays nothing
will notice. The cause is the rounding, not the policy numbers.

### 4. The index's dividend shrinks as the index grows

The index pays the average of the companies' dividends in dollars, whatever the
index itself costs.

| Year | 1 | 5 | 10 | 15 | 25 |
|---|---|---|---|---|---|
| Index yield | 1.4% | 1.1% | 0.7% | 0.4% | 0.3% |
| Average paying company's yield | 2.1% | 1.8% | 1.5% | 1.5% | 1.3% |

**Rating: tuning.** Finding 1 makes it worse: the index price outruns the
companies, and the dividend does not follow.

### 5. A typical stock loses money over a match

Total return on one share bought at the start and held for 10 years, with
splits and dividends counted:

| Company | Quality | Mean | Median | Best in the match | Worst | Failed |
|---|---|---|---|---|---|---|
| videochrome | 60 | +69% | +1% | 10.3% | 3.0% | 0.0% |
| farmsplus | 60 | +39% | +17% | 8.0% | 1.0% | 0.0% |
| springfield | 60 | +35% | +5% | 6.0% | 1.3% | 0.0% |
| pillows | 55 | +22% | +1% | 4.7% | 3.0% | 0.7% |
| teamsters | 55 | +21% | +4% | 3.3% | 2.0% | 0.0% |
| boobtube | 50 | +27% | -5% | 6.0% | 2.0% | 0.0% |
| electro_moto | 50 | +25% | -8% | 6.7% | 2.0% | 0.3% |
| landlords | 50 | +25% | -4% | 6.7% | 2.0% | 0.7% |
| easy-breezy-air | 50 | +24% | -8% | 5.7% | 5.3% | 0.0% |
| submissives | 50 | +23% | -12% | 4.7% | 4.0% | 1.0% |
| ginkgo_pals | 50 | +22% | -12% | 7.3% | 5.7% | 0.0% |
| seed_genes | 50 | +19% | -10% | 5.7% | 2.3% | 0.0% |
| chichen | 50 | +12% | -12% | 4.0% | 5.0% | 0.3% |
| meowly | 40 | +38% | -30% | 9.7% | 14.3% | 9.0% |
| monorail | 35 | -4% | -40% | 3.3% | 12.3% | 3.7% |
| pgenron | 30 | -16% | -48% | 2.0% | 9.0% | 1.7% |
| mafia | 30 | -24% | -53% | 2.0% | 11.3% | 2.3% |
| stryker | 25 | -9% | -54% | 4.0% | 14.3% | 3.3% |

- The bond returns +30% over the same 10 years, with no risk.
- An average company's mean is positive only because a few matches have a
  big winner. In a typical match it ends below where it started.
- The five low-quality companies typically lose a third to a half. No one
  company is reliably the best: the most often is videochrome, at 10.3%.

**Rating: a design matter for the owner.** It may be the intent: picking is
the game, and holding blindly should lose to the bond. But a player may read
it as "stocks mostly go down".

### 6. Half of a news line comes back the next year, by rule

News dollars fade by half each year. So after a -10 line, +5 returns next year
whatever else happens, and it is computable from the price breakdown.

- The year after bad news, a company moves +14.6% on average, against +2.6%
  after no news. After good news the typical (median) move is -3.0%.
- Balance tool, 1,000 matches, even news: a strategy that only buys the
  companies with the most bad news left in their price (`REBOUND`) wins
  12.4% of 10-year matches and 4.6% of 25-year ones. At 10 years the balance
  target (no strategy over 30%) still holds with it in: `TREND` leads at
  25.0%.

**Rating: fine.** It is a real edge, about as good as several other
strategies, and it is a believable one ("buy the dip after bad news").

### 7. Short squeezes are the largest swings in the game

- A squeeze lifts its company by a median of 126% of its price (largest
  +221%), and takes a median of 55% off when it ends.

**Rating: as designed** (decisions.md D213, D220). Listed so the size is on
record, not as a fault.

### 8. Companies move mostly on their own

- In a typical year 62.6% of the companies that moved went the same way.
  Independent coin flips would give about 59%.
- Three-quarters or more move together in only 11.6% of years.
- A company's regime decides most of its year: +54.6% on average in GROWTH,
  -52.1% in DISTRESS.

**Rating: a feel matter.** There is no such thing as a good or bad year for
the whole market, though the game announces one every year. A study of one
remedy is in [stalkleheads-tuning.md](stalkleheads-tuning.md), "Market-wide
swings".

### 9. Long matches are dominated by one strategy

At 25 years `LOWPE` wins 47.6% of matches (balance tool, 1,000 matches, even
news). Known and unsolved; recorded in
[stalkleheads-tuning.md](stalkleheads-tuning.md).

## Findings a player would not notice

- **More shares held than exist.** The desk holds more shares of a company
  than the company has in 3.0% of company-years (5.7% at 25 years). Nearly
  all are cheap stocks, where a trader's budget buys thousands of shares; the
  most seen was 14,337 times the shares that exist. Nothing limits it. It
  matters only where a screen shows holdings or short interest as a share of
  the company.
- **The investor push vanishes on cheap stocks.** Its limit is 5% of the
  earnings side of the price, which is a fraction of a dollar on a stock under
  20, and the fraction is dropped.
- **The valuation limits never apply.** The multiple's limits (4 and 30) and
  the fair value's (-40 and 1,200) were reached in 0 of 186,642 company-years.
  They are dead numbers, and harmless.
- **Sentiment is too small to see.** Last year's market move changes a price
  by 3% at most.
- **A wrong sentence in the design doc.** stalkleheads-design.md §3.10 and
  §5.1 say the desk's size dilutes one player's push on a price. It does
  not: the 5% limit is reached first. Corrected in the design doc on
  2026-12-09.

## Checked and found sound

- The price breakdown adds up to the move (`PriceLedger.is_balanced`, which
  the unit tests check).
- Splits do not change what a holder owns, apart from the dividend rounding
  in finding 3.
- A year after a rise, a company rises again 53.6% of the time; after a
  fall, 43.1%. Trends exist and are mild.
- Company splits: 1.69 a match at 10 years. The index itself splits in 0 of
  300 ten-year matches and 0.58 times a match at 25 years. ("The index" here
  is the fund, My Mutuals and Me Inc.; see decisions.md D410.)

## What the audit suggests

Since built in another form as build plan 2 (D383-D385). This is the order
the findings pointed to before anything was measured; "The fixes, measured" below is what the measurements
then said.

1. **Deal with cheap stocks first.** Findings 1, 2 and 3 and most of the
   unnoticed ones are one problem. Ways to do it, each a rule change for the
   owner to choose:
   - fail a company when its price falls to some small number rather than
     to 0;
   - limit a news line to a share of the price it lands on;
   - leave cheap companies out of the index, or weight the index by price.
2. **Then the dividend rounding** (findings 3 and 4).
3. **Then anything new,** such as the market-wide swings study. Measuring it
   on top of a distorted index would measure the distortion.

## The fixes, measured (2026-12-09)

The owner asked for candidate rules to be measured before anything is built.
**None of them is in the game.** They exist only as options of the two tools
(`tools/balance/levers.gd`; the options are listed in
[development.md](development.md)).

### The rules tried

| Rule | What it does | Tool option |
|---|---|---|
| Percent news | A market news line's amount is a percent of its company's price before the year, rounded to whole dollars. -10 means -10% | `--news-percent` |
| Dividends on the holding | A holder is paid `int(shares x dividend owed per share)`: the fraction of a dollar is dropped once per holding, not once per share | `--dividends-on-holding` |
| Fail below N | A company whose price ends a year above 0 but below N fails, as it does at 0 today | `--fail-below=N` |
| Index by value | The index moves by the change in its companies' total value (price x shares), not by the plain average of their percentage moves | `--index-by-value` |
| Losses in DISTRESS | DISTRESS pulls profit margin toward a negative figure, so a company stuck there comes to lose money | `--distress-margin=F` |

### Losses in DISTRESS: rejected

It was expected to turn lingering cheap stocks into bankruptcies. It does not.
100 matches of 10 years each, the rule alone:

| DISTRESS margin target | Bankruptcies a match | Company-years priced 1-5 | Index over the match |
|---|---|---|---|
| 1% (the game) | 0.23 | 1.7% | +30% |
| 0% | 0.28 | 2.0% | +42% |
| -2% | 0.71 | 2.1% | +56% |
| -5% | 2.13 | 2.2% | +69% |

A company's price still passes through 1-5 dollars on its way down, and a
recovery from a profit near zero is an enormous percentage jump, which makes
the index distortion worse. More failures, no fewer cheap stocks.

### The others, alone and together

The audit tool, 300 matches, no players. "Index" is the index's price move
over the match as the game would post it; "without cheap" is the same from
only the companies priced over 10 each year. The closer the two, the less the
index is distorted.

**10 years**

| Rules | Bankruptcies a match | Alive at the end (of 18) | Company-years priced 1-5 | News hits a quarter of the price or more | Dividends paid, of those owed | Index | Without cheap | Bull years |
|---|---|---|---|---|---|---|---|---|
| The game today | 0.23 | 17.8 | 1.7% | 18.5% | 81% | +30% | +13% | 57% |
| Percent news | 0.18 | 17.8 | 1.9% | 0.1% | 81% | +22% | +10% | 56% |
| Dividends on the holding | 0.23 | 17.8 | 1.7% | 18.5% | 100% | +29% | +13% | 57% |
| Fail below 5 | 1.58 | 16.4 | 0.3% | 16.5% | 81% | +15% | +10% | 53% |
| Index by value | 0.24 | 17.8 | 1.7% | 18.4% | 81% | +1% | n/a | 50% |
| **Percent news + dividends + fail below 5** | 1.60 | 16.4 | 0.3% | 0.0% | 100% | +9% | +8% | 52% |
| The same + index by value | 1.56 | 16.4 | 0.3% | 0.0% | 100% | +2% | n/a | 50% |
| Percent news + dividends + fail below 3 + index by value | 0.83 | 17.2 | 1.3% | 0.1% | 100% | +1% | n/a | 50% |
| Percent news + dividends + index by value | 0.19 | 17.8 | 1.9% | 0.1% | 100% | 0% | n/a | 50% |

**25 years**

| Rules | Bankruptcies a match | Alive at the end (of 18) | Company-years priced 1-5 | Index | Without cheap | Bull years |
|---|---|---|---|---|---|---|
| The game today | 0.95 | 17.1 | 3.4% | +210% | +72% | 62% |
| Percent news | 0.73 | 17.3 | 4.2% | +148% | +66% | 61% |
| Fail below 5 | 3.96 | 14.0 | 0.5% | +87% | +67% | 58% |
| Index by value | 1.17 | 16.8 | 3.8% | 0% | n/a | 50% |
| **Percent news + dividends + fail below 5** | 4.03 | 14.0 | 0.5% | +71% | +61% | 57% |
| The same + index by value | 4.12 | 13.9 | 0.6% | +2% | n/a | 50% |
| Percent news + dividends + fail below 3 + index by value | 2.59 | 15.4 | 2.1% | -2% | n/a | 49% |
| Percent news + dividends + index by value | 0.82 | 17.2 | 4.6% | -1% | n/a | 49% |

**Balance** (the balance tool, 1,000 matches, ten strategies, even news). The
target is no strategy over 30% of wins at 10 years.

| Rules | Leader, 10 years | Leader, 25 years | Bankruptcies a match, 10 / 25 years |
|---|---|---|---|
| The game today | TREND 28.3% | LOWPE 48.6% | 0.25 / 0.95 |
| Percent news | TREND 31.0% | LOWPE 37.4% | 0.17 / 0.71 |
| Dividends on the holding | TREND 25.3% | LOWPE 49.0% | 0.25 / 0.95 |
| Fail below 5 | TREND 28.5% | TREND 37.6% | 1.54 / 3.86 |
| Index by value | TREND 26.5% | LOWPE 49.9% | 0.26 / 1.05 |
| **Percent news + dividends + fail below 5** | TREND 30.2% | TREND 40.1% | 1.49 / 3.84 |
| The same + index by value | TREND 28.2% | TREND 43.5% | 1.51 / 4.05 |
| Percent news + dividends + fail below 3 + index by value | TREND 28.4% | TREND 40.4% | 0.77 / 2.57 |
| Percent news + dividends + index by value | TREND 28.4% | LOWPE 35.6% | 0.17 / 0.80 |

### What the measurements show

- **Percent news does what it was meant to.** No hit is out of scale with its
  price (0.1% are a quarter of the price or more, from 18.5%), and no company
  fails because of a news line. The largest one-year rise falls from +1,700%
  to +700%. Alone it lifts the leading strategy to 31.0%, just over the
  target.
- **Dividends on the holding does what it was meant to.** Everything owed is
  paid. A paying company's typical yield goes from 1.7% to 2.4%, and the
  index's yield in year 10 from 0.7% to 1.4%. It lowers the leader to 25.3%.
- **Fail below 5 removes the cheap zone and most of the index distortion.**
  With it the index and the index-without-cheap-stocks nearly agree (+9%
  against +8% at 10 years, +71% against +61% at 25). The cost is failures:
  about 1.6 companies a 10-year match and 4 a 25-year one, with 14 of 18
  alive at the end of 25 years.
- **Fail below 3 is a half measure.** About half the failures, and about a
  third of the cheap zone left.
- **Index by value fixes the index completely, and shows something else.**
  Measured by total value, the market does not grow: the index ends a match
  about where it started, at 10 years and at 25, and half of all years are
  bull years. Today's index has been reporting growth that is not there.
  Whether the market *should* grow is a separate question for the owner
  (finding 5); this rule would make the flat market visible.
- **The three-rule set leads at 30.2% at 10 years**, against a 30% target
  and 28.3% today. The difference from the target is inside the run's
  noise (about 1.4 points either way at 1,000 matches), but it is not a
  clear pass.
- **Long matches improve but are not fixed.** The 25-year leader falls from
  48.6% to 35-44% depending on the set, and changes from LOWPE to TREND
  under the floor.

### What the tool only approximates

- Percent news is applied to lines aimed at one company, which is every
  line of the even news used here. A line aimed at a whole industry would
  need a percent per company; the tool leaves such a line in dollars.
- A percent is rounded to whole dollars. On a stock under 5 a 10% line rounds
  to nothing; between 5 and 14 it is one dollar.
- The dividend top-up reaches the NPC desk after it has traded for the
  year, not before.
- The line of market news is chosen before the floor is applied, so in a
  year a company falls under the floor the news is chosen as if it had not.
- No screen was looked at. A percent on a news line, a "failed below 5"
  message and a dividend shown per holding would each need one.

## Build plan (2026-12-09, superseded)

**Superseded by "Build plan 2" below.** Of this plan only step 3,
dividends on the holding, is carried over. Kept for the reasoning.

**On hold.** The owner approved step 1 and then stopped it before any code
changed: a company failing at a visible price of 4 "seems strange on its
face" and would have to be explained to the player. The section "Other ways
out of the cheap-stock zone" below is what was measured instead. Steps 2 and
3 are not affected by that objection, but the penny-stock results there bear
on step 2. Read that section before building anything from this plan.

A plan for putting three of the measured rules into the game: fail below 5,
percent news, and dividends on the holding. **Nothing here is built.** The
index formula and the DISTRESS margin are left alone. Each rule is its own
step, so each can be approved, built, tested and merged by itself.

All three are StalkleHeads rules. The base game shares none of this code and
does not change.

### Step 1: a company fails below 5

**The rule.** A company whose price ends a year at 4 or less fails, exactly
as one at 0 fails today.

**Code.**

- `src/sim/price_identity.gd`: a new constant for the floor, and one function
  that answers "has this price failed?".
- `src/sim/earnings_year_resolver.gd`: three places compare a company's price
  with `TradeRules.BANKRUPT_AT_OR_BELOW` (the news's moves-without-it, the
  index move, the bankruptcy pass). Each uses the new function instead. The
  index's own check (it fails only at 0) stays.
- `src/sim/news_selector.gd`: two places use the same comparison to decide
  whether a company failed in a year. Both use the new function.
- `TradeRules.BANKRUPT_AT_OR_BELOW` itself stays at 0: the base game uses it.
- `src/data/content_library.gd`: a check that no company starts under the
  floor (the lowest today starts at 30).

**Screens.** None. Every display of a bankruptcy already exists and reads
the same flag. A failed company's last price in its price breakdown will be
1 to 4 where it is always 0 or less today.

**Estimate.** 3-4 h with tests and docs.

### Step 2: market news in percent

**The rule.** A market news line's amount is a percent of each target
company's price at the start of the year, turned into whole dollars once. A
line aimed at an industry is worked out per company.

**Code.**

- `src/sim/market_news_rules.gd`, `hits`: takes the prices before the year
  and returns dollars per company. Its one caller in the game
  (`EarningsYearResolver._settle_prices`) already holds those prices, and
  host and client both run it, so nothing new crosses the network.
- `src/data/market_news.gd`: the field's description. The field stays a
  whole number, so **no news item needs rewriting**: 78 market news lines,
  with amounts of -20 to +15, read as percent.
- From the dollars on, everything is as today: the dollars join the price, half
  fade next year, and the price breakdown shows them in dollars.

**Screens and tools.**

- `src/ui/year_event_text.gd`: the Market tab's effect line, today
  "Chichen fell by 10", is built from the line's amount. It must say
  something true under the new rule.
- The news editors label the field as an amount: the flow-chart editor
  (`addons/news_flow_chart/ui/details_panel.gd`) and the web news creator
  (`tools/news_inbox/web/app.js`, `tools/news_inbox/news_request.gd`). The
  labels would say percent. The default amounts for new lines
  (`tools/news_inbox/slot_templates.gd`, D369) keep their numbers.

**Decisions for the owner.**

1. The effect line's wording: the percent ("fell by 10%") or the dollars
   actually moved ("fell by 7").
2. Small prices: 5% of a 9-dollar stock is under half a dollar and rounds to
   nothing. Either accept that, or make every line move its company by at
   least 1 dollar.

**Estimate.** 4-5 h with tests and docs.

### Step 3: dividends on the holding

**The rule.** A dividend is kept per share in hundredths of a dollar, and a
holder is paid `shares x hundredths / 100`, dropping the fraction once.
Hundredths, not fractions, so every amount is still a whole number and every
player's game computes the same figure.

**Code.**

- `src/sim/dividend_rules.gd`, `src/sim/company_state.gd`: the dividend per
  share in hundredths.
- `src/sim/earnings_year_resolver.gd`, `_pay_dividends`: pays players on
  the holding; the index's dividend is the average in hundredths; the bond's
  coupon is unchanged (300 hundredths).
- `src/sim/earnings_year_result.gd`: the per-share record changes meaning
  (dollars to hundredths) and should change name with it.
- `src/sim/npc_desk.gd`: the desk is paid, and its short sellers pay, the
  same way; its INCOME traders rank on the new figure.
- `src/sim/market_readouts.gd`, `src/sim/year_digest.gd`: the readouts the
  screens use, and the year digest's "biggest dividend cut".
- Not sent over the network: each client works it out from the year. Only
  each player's total is sent, and that stays whole dollars.

**Screens.** Three places show a dividend per share as a whole number:

- the DIV column of the Exchange tab (`src/ui/widgets/company_row.gd`), a
  column 30 pixels wide;
- the Company tab's per-share chart and its tooltip
  (`src/ui/screens/stalkleheads/company_tab.gd`);
- the year digest's dividend-cut line, "2 -> 1"
  (`src/ui/widgets/year_digest_panel.gd`).

The tooltip text for the column (`src/ui/term_tips.gd`) stays true. The
"Dividends" total in the year summary is whole dollars and does not change.

**Decision for the owner.** How a dividend like 0.70 is shown, from mockups
rendered in the real game with `tools/company_table_shot.tscn` before any of
it is built (CLAUDE.md, "Extend what exists").

**Estimate.** 6-8 h with mockups, tests and docs.

### Step 4: measure the result

Run the balance tool and the audit tool on the game as built, and record the
new baseline in [stalkleheads-tuning.md](stalkleheads-tuning.md). The tool
measured the three rules together at a leader of 30.2% at 10 years, against
a 30% target, so this run decides whether a balance number needs a nudge.
The tool's own copies of the three rules are then removed.

**Estimate.** 1.5-2 h, most of it waiting.

### Order

Step 1 first: it needs no decision and no screen. Then step 2, then step 3,
then step 4. About 15-19 h in all.

### Not yet checked for this plan

- Whether a match can be saved and resumed across a rule change. Rejoining
  a running match is not affected: host and clients run the same build.
- Whispers and NPC chat lines were searched for dividend and news amounts
  and none quote one, but their tests were not run against the new rules.

## Market growth (2026-12-09, measured; +1 later adopted, D386)

The owner asked whether the index should grow more: with the three planned
rules it rises 9% in price over ten years. Counting dividends, its total
return is about +29% (the middle match +23%), against the bond's fixed +30%.
The owner's aim was for the index to match or beat the bond without becoming
the easy win, and on seeing the two were level judged it not a real issue.
The sweep was finished and is recorded here so the option is known.

Two tool options: `--growth-shift=N` adds N points to every revenue growth
roll, `--distress-shift=N` to rolls drawn in DISTRESS only. An `INDEX`
player holds only the index. 1,000 matches for the players and 300 for the
market, all on percent news, holding dividends and fail below 5.

| Setting | INDEX median, 10 y | BOND median, 10 y | INDEX wins | Leader, 10 y / 25 y | Bankruptcies, 10 y / 25 y |
|---|---|---|---|---|---|
| No change | 12,564 | 13,426 | 0.1% | 30.2% / 40.1% | 1.60 / 4.03 |
| Growth +1 | 14,275 | 13,426 | 0.0% | 29.6% / 39.0% | 1.35 / 3.30 |
| Growth +2 | 16,093 | 13,426 | 0.2% | 27.3% / 37.5% | 1.18 / 2.75 |
| Growth +3 | 18,164 | 13,426 | 0.4% | 27.3% / 36.9% | 1.01 / 2.27 |
| DISTRESS +10 | 14,432 | 13,426 | 0.2% | 26.9% / 34.1% | 0.87 / 2.50 |

- The index holder ends slightly behind the bond holder with no change, and
  ahead from +1.
- The index holder wins under 0.5% of matches at every setting, so holding
  the index is never the easy win.
- Growth does not hurt the balance between strategies.

## Other ways out of the cheap-stock zone (2026-12-09, measured, nothing chosen)

### Why a company cannot reach 0

Every part of a price that comes from earnings shrinks by a proportion.
Revenue changes by a percent a year (at worst about -45% in DISTRESS; -44% since D386).
Margin moves a third of the way to its regime's target, and the lowest
target is 1%. The multiple is held between 4 and 30. Three positive numbers
multiplied never reach 0. A company at 50 needs about six years in a row in
DISTRESS to round down to 0, and DISTRESS rarely lasts that long, so the
company usually leaves DISTRESS priced 1 to 5.

The design document (section on bankruptcy) assumed "earnings go to
nothing". They do not. Today a company fails only by rounding at the very
bottom or by a whole-dollar news line landing on a price smaller than itself.
Market news is the only part of a price that moves in whole dollars.

### What was tried

All in the tools only. Every run below has percent news and holding
dividends on unless it says "whole-dollar news".

- **Reverse split** (`--reverse-split-below`): the mirror of the split above
  300.
- **Fail after N years in a row in DISTRESS** (`--distress-years-fail`).
- **A chance of collapse in DISTRESS** (`--collapse-chance`).
- **A dollar drain given back on leaving DISTRESS** (`--distress-drain`):
  rejected at a 60-match check. The company's price jumped several hundred
  percent the year it left DISTRESS, which inflated the index more than
  today.
- **A permanent loss in DISTRESS** (`--distress-loss`): N dollars off the
  price each DISTRESS year, and the company's revenue and profit cut in the
  same proportion so the loss stays.

### Results

300 matches for the market columns, 1,000 for the leader. "Over 10" is
bankruptcies of a company priced above 10 the year before. "Clean index" is
the index from only the companies priced over 10.

Ten years:

| Rule | Bankruptcies | Over 10 | Company-years at 1-5 | Index / clean index | Leader |
|---|---|---|---|---|---|
| None | 0.18 | 0.00 | 1.9% | +22% / +10% | TREND 28.6% |
| Reverse split below 5 | 0.00 | 0.00 | 0.3% | +24% / +19% | TREND 26.9% |
| Reverse split below 10 | 0.00 | 0.00 | 0.0% | +24% / +24% | TREND 26.7% |
| Fail in DISTRESS year 3 | 1.97 | 1.28 | 1.2% | 0% / -1% | TREND 30.8% |
| Fail in DISTRESS year 4 | 0.57 | 0.13 | 1.7% | +17% / +10% | TREND 29.0% |
| Collapse chance 10% | 2.77 | 2.38 | 1.3% | +1% / -4% | not run |
| Loss 1 | 0.77 | 0.00 | 2.3% | +12% / +8% | TREND 30.9% |
| Loss 2 | 1.37 | 0.02 | 2.4% | +3% / +5% | TREND 30.3% |
| Loss 3 | 1.88 | 0.09 | 2.5% | -4% / +3% | TREND 30.7% |
| Loss 2 + reverse split below 5 | 0.38 | 0.01 | 0.4% | +13% / +17% | TREND 29.4% |

Twenty-five years:

| Rule | Bankruptcies | Alive of 18 | Company-years at 1-5 | Index / clean index | Leader |
|---|---|---|---|---|---|
| None | 0.73 | 17.3 | 4.2% | +149% / +66% | LOWPE 37.4% |
| Reverse split below 5 | 0.00 | 18.0 | 0.5% | +163% / +125% | LOWPE 36.9% |
| Reverse split below 10 | 0.00 | 18.0 | 0.0% | +157% / +153% | LOWPE 33.7% |
| Fail in DISTRESS year 3 | 5.42 | 12.6 | 2.7% | +22% / +13% | TREND 44.9% |
| Fail in DISTRESS year 4 | 1.86 | 16.1 | 3.6% | +110% / +60% | TREND 36.7% |
| Collapse chance 10% | 6.84 | 11.2 | 2.7% | +32% / +8% | not run |
| Loss 1 | 2.70 | 15.3 | 4.4% | +72% / +51% | TREND 44.9% |
| Loss 2 | 4.37 | 13.6 | 4.4% | +31% / +36% | TREND 47.6% |
| Loss 3 | 5.52 | 12.5 | 4.4% | +8% / +29% | TREND 45.7% |
| Loss 2 + reverse split below 5 | 0.77 | 17.2 | 0.6% | +96% / +105% | TREND 43.0% |

- The reverse split clears the cheap zone and the index distortion, and
  ends bankruptcy altogether.
- The DISTRESS-years rule and the chance of collapse fail companies that
  still have a real price (up to 294 for the chance), which reads as unfair.
- The permanent loss makes companies fail from low prices only. It does not
  clear the cheap zone, and it lowers the index because the dollars never come
  back.
- With the reverse split added, the loss causes few bankruptcies: the split
  lifts the price out of reach of a small loss.

### Are cheap stocks bad for play? The penny-stock player

The owner's view: a cheap stock being a way to win is not bad in itself, as
long as it feels risky, "a big payday or losing everything". The base game
balanced this by moving every price in whole dollars.

What a company priced 1 to 5 did the next year (300 matches, ten years):

| Setup | Failed | Fell | Held | Rose | Doubled or more | Mean move |
|---|---|---|---|---|---|---|
| Today | 6% | 29% | 15% | 20% | 30% | +60% |
| Percent news | 5% | 33% | 15% | 21% | 26% | +41% |
| Percent news, loss 2 | 27% | 14% | 20% | 20% | 19% | +6% |
| Whole-dollar news, loss 1 | 18% | 21% | 16% | 18% | 27% | +41% |
| Whole-dollar news, loss 2 | 26% | 13% | 18% | 20% | 23% | +28% |
| Whole-dollar news, loss 3 | 29% | 12% | 21% | 17% | 21% | +16% |

The `PENNY` player (companies priced 1 to 5, else the bond) and `PENNY10`
(up to 10), against the ten standard strategies, 1,000 matches. Median end
worth, win share, and the end worth in a bad and a good match (one in ten).
The bond player always ends on 13,426 at ten years.

| Setup, 10 y | PENNY | PENNY10 | Leader |
|---|---|---|---|
| Today | 14,321, 19.4%, 998 to 87,006 | 20,992, 21.7%, 2,769 to 84,315 | PENNY10 21.7% |
| Percent news | 13,426, 16.0%, 2,485 to 56,278 | 17,292, 17.7%, 3,912 to 66,287 | TREND 19.4% |
| Percent news, loss 2 | 4,891, 12.4%, 0 to 42,324 | 5,238, 10.3%, 0 to 44,526 | TREND 22.8% |
| Whole-dollar news, loss 2 | 6,766, 12.7%, 0 to 54,369 | 7,163, 13.0%, 0 to 59,858 | TREND 21.1% |

At 25 years the leader is LOWPE 26.8% today (PENNY10 25.6%), LOWPE 22.6%
with percent news, TREND 44.3% with percent news and loss 2, and TREND 31.8%
with whole-dollar news and loss 2.

- **Today, buying cheap stocks is the leading strategy at ten years** and a
  one-way bet: five times as likely to double as to fail.
- **Percent news alone leaves it a one-way bet.**
- **A permanent loss of 2 makes it two-way.** The typical match loses money,
  a bad one loses everything, a good one wins big, and it wins about one
  match in eight.
- **Whole-dollar news with the loss is nearest the base game's balance.**
  Percent news with the loss leaves a cheap stock almost no edge (+6%).
- **Whole-dollar news keeps the index distortion** (finding 1). Under
  whole-dollar news with loss 2 the index is +12% at ten years against +8%
  clean, and +72% against +45% at 25. The index-by-value rule would remove
  that without touching cheap stocks; that pairing is not measured.
- **Bankruptcies under loss 2** are 1.38 a match at ten years and 4.36 at
  25 (13.6 of 18 alive). Loss 1 gives 0.79 and 2.79.

### Whole-dollar news, the loss and the index by value together

The combination the results above point to: news stays in whole dollars (the
cheap-stock payday), the loss adds the risk, holding dividends, and the
index moves with its companies' total value so cheap stocks cannot inflate
it. 300 matches for the market, 1,000 for the players (the ten standard
strategies with `INDEX`, `PENNY` and `PENNY10`).

| Loss | Years | Bankruptcies | Alive of 18 | A 1-5 company next year: failed / doubled | Index price / total return | INDEX median | BOND median | PENNY median, win share | Leader |
|---|---|---|---|---|---|---|---|---|---|
| 0 | 10 | 0.24 | 17.8 | 6% / 31% | +1% / +20% | 11,599 | 13,426 | 13,426, 19.1% | PENNY10 21.2% |
| 1 | 10 | 0.78 | 17.2 | 17% / 25% | -1% / +19% | 11,337 | 13,426 | 13,426, 15.3% | TREND 17.2% |
| 2 | 10 | 1.31 | 16.7 | 25% / 22% | -2% / +17% | 11,089 | 13,426 | 6,057, 13.1% | TREND 19.4% |
| 0 | 25 | 1.18 | 16.8 | 5% / 25% | +1% / +42% | 13,506 | 20,893 | 71,462, 14.5% | LOWPE 28.9% |
| 1 | 25 | 3.01 | 15.0 | 15% / 22% | -5% / +36% | 12,389 | 20,893 | 1, 7.0% | TREND 26.4% |
| 2 | 25 | 4.58 | 13.4 | 23% / 20% | -12% / +31% | 11,997 | 20,893 | 1, 5.1% | TREND 30.3% |

- **The cheap-stock bet is two-way** at a loss of 2, and nearly so at 1.
- **The balance between strategies is the best measured**: the leader wins
  17% to 19% of ten-year matches, and 26% to 30% at 25 years, where every
  earlier variant had a leader at 37% or more.
- **The index is flat or falling in price and loses to the bond.** With the
  distortion gone the index shows what the companies really do, which is
  roughly nothing, and the loss takes a little more. The index-only player
  ends on about 11,300 against the bond's 13,426 at ten years, and about
  12,400 against 20,893 at 25. Bull years are just under half.
- So this combination needs the market to grow for the index to be worth
  holding. The growth options ("Market growth" above) were measured on a
  different base; they are not measured with this one.

### The same combination with growth

`--growth-shift` of 1, 2 and 3 on the combination above, for a loss of 1
and of 2. The bond player ends on 13,426 at ten years and 20,893 at 25.

Ten years:

| Loss | Growth | Bankruptcies | A 1-5 company next year: failed / doubled | Index price / total return | Bull years | INDEX median | PENNY median, win share | PENNY10 median, win share | Leader |
|---|---|---|---|---|---|---|---|---|---|
| 1 | +1 | 0.62 | 15% / 28% | +11% / +31% | 53% | 12,740 | 13,426, 14.6% | 14,151, 14.8% | TREND 18.1% |
| 1 | +2 | 0.58 | 17% / 27% | +23% / +44% | 58% | 14,094 | 13,426, 13.0% | 14,582, 17.0% | TREND 19.0% |
| 1 | +3 | 0.42 | 15% / 33% | +37% / +59% | 61% | 15,651 | 13,426, 10.9% | 16,574, 16.3% | TREND 19.4% |
| 2 | +1 | 1.16 | 26% / 26% | +10% / +30% | 53% | 12,319 | 8,952, 13.2% | 8,168, 12.7% | TREND 20.5% |
| 2 | +2 | 1.04 | 25% / 27% | +22% / +44% | 57% | 14,067 | 13,426, 12.8% | 11,055, 11.6% | TREND 21.6% |
| 2 | +3 | 0.92 | 24% / 29% | +35% / +57% | 61% | 15,436 | 13,426, 11.8% | 13,001, 12.9% | TREND 20.8% |

Twenty-five years:

| Loss | Growth | Bankruptcies | Alive of 18 | Index price / total return | INDEX median | PENNY10 median, win share | Leader |
|---|---|---|---|---|---|---|---|
| 1 | +1 | 2.59 | 15.4 | +17% / +61% | 15,523 | 16,084, 13.8% | TREND 26.5% |
| 1 | +2 | 2.07 | 15.9 | +48% / +95% | 18,986 | 21,891, 14.6% | LOWPE 26.8% |
| 1 | +3 | 1.79 | 16.2 | +87% / +138% | 23,280 | 20,893, 15.7% | LOWPE 24.9% |
| 2 | +1 | 3.85 | 14.2 | +10% / +55% | 14,442 | 4, 7.8% | TREND 31.4% |
| 2 | +2 | 3.46 | 14.5 | +41% / +89% | 18,063 | 2, 8.9% | TREND 31.5% |
| 2 | +3 | 2.92 | 15.1 | +84% / +136% | 22,273 | 2, 7.9% | TREND 32.3% |

- **Growth +2 puts the index-only player ahead of the bond at ten years**
  (about 14,100 against 13,426) and a little behind at 25 (about 18,500
  against 20,893). **Growth +3 puts it ahead at both.**
- **The index-only player wins at most 0.3% of matches** at any setting.
- **The balance holds**: the leader wins 18% to 22% at ten years, and 25% to
  32% at 25.
- **Growth lowers bankruptcies** a little and leaves the cheap-stock bet
  about where it was: two-way at a loss of 2, leaning to the upside at 1.
- The loss of 1 and the loss of 2 differ mainly in the cheap-stock bet and
  in how many companies are left at year 25.

### Not measured

- Growth as a change to the earnings rules themselves. `--growth-shift`
  adds points to every roll after it is drawn; a game build would move the
  growth bands in `RegimeRules`, and should be remeasured as built.
- This combination under the shipped news set (every run here uses the
  even set).
- How a player would be told a company is losing dollars in DISTRESS, and
  whether any of this needs a screen. None was designed.
- The tool applies the loss after the year's price ledger is written, so the
  ledger of a tool run does not show it. A game build would need it as its
  own ledger line.

## Build plan 2 (2026-12-10, complete)

**All four steps are done.** The owner asked for a plan for three rules that
came out of the measurements above, and judged the growth change a tangent.

| Rule | What a player gets from it |
|---|---|
| A loss in DISTRESS | Companies really do fail, from a cause on the Company tab, and a very cheap stock is a gamble that can go either way |
| The index by value | The index shows what the companies are worth, and a 2-dollar stock cannot swing it |
| Dividends on the holding | A small dividend is paid, not rounded away |

Deliberately not in the plan:

- **Percent news.** Market news stays in whole dollars. That is what gives a
  very cheap stock its big payday, as in the base game.
- **Failing below a price, the reverse split, the DISTRESS-years rule, the
  chance of collapse.** Measured above and not chosen.
- **Growth.** If the index later feels pointless to hold, moving the growth
  bands by 1 or 2 points is measured above ("The same combination with
  growth").

All three are StalkleHeads rules. The base game shares none of this code.

### Step 1: the index by value

**Built 2026-12-10 ([D383](decisions.md)).** As planned below, with one
addition: the index tooltip was reworded to say "the change in the total
worth (price times shares) of the companies", the wording the owner chose.

**The rule.** The index move is the percentage change in the total value
(price times shares) of the companies alive when the year began, measured
before splits; a company that failed is worth 0. Today it is the plain
average of their percentage moves.

**Code.** One function: `EarningsYearResolver.index_move_percent` in
`src/sim/earnings_year_resolver.gd`. Everything that needs the index move
calls it (the year itself, the moves-before-news used to pick a headline,
and the news selector), so they stay in step. The tool's
`LeverYear.value_move_percent` was the arithmetic to copy; it and the
tool's `--index-by-value` option were removed once this was built.

**What it changes besides the index's price.**

- The mood is the sign of the index move and next year's sentiment is the
  index move, so both follow. Measured: bull years go from about 57% to
  about 50%, and the typical size of an index move from 10.2% to 8.6%.
- The index's dividend is left as it is (the average of the companies'
  dividends); that is how it was measured.
- The index's price is flat over a match where today it rises. That is the
  point of the rule, and it is why the index-only player ends behind the
  bond-only player (about 11,600 against 13,426 at ten years).

**Screens.** No layout change. One explanatory sentence becomes untrue and
needs new words from the owner or their approval of a draft: the index
tooltip in `src/ui/term_tips.gd` (`INDEX_LEVEL`), which says the index
"moves by the average price move of the companies".

**Tests.** `tests/unit/test_earnings_year_resolver.gd` asserts the present
formula in three places and those tests are rewritten for the new one. The
golden histories (`test_stalkleheads_golden.gd`) are recorded again.

**Docs.** `docs/game-rules.md`, `docs/stalkleheads-design.md` (the index's
definition), `docs/glossary.md` ("Index move"), `docs/decisions.md`.

**Estimate.** 2-3 h.

#### Step 1 measured after the build (2026-12-10)

The commit before the build (`9a54d07`) against the commit after it
(`9a778ba`), the same options on both, 1,000 matches each. Asked for by the
owner: does the index change how often a short squeeze or a margin wipe-out
happens?

With two borrowing players (`--market-news=even --margin=2
--margin-who=TREND,LOWPE`). **The margin here is the balance tool's own
model** (2x leverage, a call below 30%), not the game's margin account, so
read the direction and not the exact rates.

| | 10 y before | 10 y after | 25 y before | 25 y after |
|---|---|---|---|---|
| Short squeezes per match | 0.99 | 0.99 | 2.87 | 2.89 |
| Years with a company flagged | 36.3% | 36.5% | 41.2% | 41.5% |
| Margin calls per match, TREND | 0.45 | 0.46 | 0.99 | 1.02 |
| Margin calls per match, LOWPE | 1.07 | 1.11 | 1.97 | 2.08 |
| Wiped out, TREND | 1.9% | 2.8% | 5.1% | 7.7% |
| Wiped out, LOWPE | 23.7% | 22.2% | 35.8% | 36.1% |
| Bull years | 57.3% | 50.7% | 62.5% | 49.9% |
| Mean size of an index move | 10.3% | 8.7% | 11.6% | 9.4% |
| Bankruptcies per match | 0.25 | 0.29 | 0.95 | 1.25 |
| Leading strategy's win share | 27.6% TREND | 25.7% TREND | 31.5% TREND | 30.3% TREND |

With the shipped news (`--market-news=shipped`, no borrowing), which the
plan had listed as not yet checked:

| | 10 y before | 10 y after | 25 y before | 25 y after |
|---|---|---|---|---|
| Short squeezes per match | 0.86 | 0.88 | 2.46 | 2.62 |
| Bull years | 56.7% | 50.1% | 62.0% | 49.0% |
| Mean size of an index move | 9.8% | 8.6% | 10.9% | 9.2% |
| Bankruptcies per match | 0.26 | 0.27 | 1.01 | 1.25 |
| Leading strategy's win share | 27.5% TREND | 26.2% LOWPE | 46.9% LOWPE | 44.9% LOWPE |

**Reading.** Squeezes do not change. Margin calls and wipe-outs move by
about a point either way, within what 1,000 matches can tell apart, except
the trend-following borrower, who is wiped out a little more often (bear
years are now half the years, where they were about 40%). Bull and bear
years are even. Bankruptcies over 25 years rise from about 1.0 to 1.25 a
match. The 25-year lead of `LOWPE` on the shipped news (about 45%) was
there before this step and is not caused by it.

### Step 2: a loss in DISTRESS

**Built 2026-12-10 ([D384](decisions.md)), at a size of 3, chosen by the
owner from the table below.** As planned, with these differences:

- The year's "revenue growth" figure includes the cut, so it is still the
  real change in revenue. The earnings report reads that figure.
- The size reaches the tool through a seam on the resolver
  (`EarningsYearResolver.distress_loss`), like the flow limit, and
  `--distress-loss=N` overrides it. A constant cannot be overridden.
- "A company with no revenue fails" is one method,
  `CompanyState.is_worthless`, used by the bankruptcy pass, the index move
  and the moves worked out before the news.

**The built rule at each size.** `--market-news=even`, the standard
strategies plus `INDEX`, `PENNY` and `PENNY10`; balance figures from 1,000
matches, the cheap-company figures from 300 (`tools/market_audit.gd`).

| Size | Years | Bankruptcies a match | Alive at the end, of 18 | Priced 1-5: failed / doubled next year | Leader | `PENNY` median / wins | Bankruptcies from a price over 10 |
|---|---|---|---|---|---|---|---|
| 0 | 10 | 0.28 | 17.7 | 6.2% / 29.0% | `PENNY10` 22.4% | 13,426 / 17.9% | 0.05 |
| 1 | 10 | 0.51 | 17.5 | 12.7% / 30.1% | `PENNY10` 18.7% | 13,426 / 17.4% | 0.05 |
| 2 | 10 | 0.81 | 17.2 | 20.0% / 28.1% | `TREND` 19.0% | 13,426 / 16.6% | 0.05 |
| **3** | 10 | 1.10 | 16.9 | 27.3% / 25.8% | `TREND` 20.3% | 6,762 / 14.9% | 0.05 |
| 4 | 10 | 1.34 | 16.7 | 30.7% / 25.2% | `TREND` 20.4% | 20 / 14.6% | 0.06 |
| 0 | 25 | 1.19 | 16.8 | 5.3% / 25.2% | `LOWPE` 26.8% | 49,287 / 12.4% | 0.12 |
| 1 | 25 | 2.32 | 15.7 | 11.7% / 22.8% | `LOWPE` 26.5% | 1 / 8.5% | 0.16 |
| 2 | 25 | 3.26 | 14.7 | 17.0% / 21.4% | `TREND` 33.0% | 0 / 6.8% | 0.16 |
| **3** | 25 | 4.06 | 13.9 | 21.4% / 22.3% | `TREND` 35.8% | 0 / 5.9% | 0.25 |
| 4 | 25 | 4.75 | 13.3 | 26.0% / 20.9% | `TREND` 40.1% | 0 / 3.6% | 0.27 |

Bull years are 48% to 51% at every size.

**Why 3.** It is the size at which a company priced 1 to 5 fails about as
often as it doubles in a ten-year match (27% and 26%), with about one
bankruptcy a match and 14 of 18 companies alive after 25 years.

**The known cost.** In 25-year matches `TREND`'s share of wins rises with
the size and is 35.8% at 3, over the 30% ceiling the balance work holds to
(P4). At 10 years it is 20%. The owner was shown this and chose 3. It is
the first thing for step 4 to look at.

**The rule, as proposed for the game.** In earnings season, a company that
is in DISTRESS this year has its revenue cut in the proportion that a fixed
number of dollars bears to its price: `revenue x (price - LOSS) / price`,
using the price it ended last year on, and never below 0. A company whose
price is at or under the loss has no revenue left and fails that year.

**Why a cut to revenue and not a number taken off the price.** A price in
this mode is worked out fresh each year from the company's accounts, so
dollars taken off the price alone come straight back the next year (the
rejected `--distress-drain` above). Cutting revenue makes the loss stay.
It also means:

- the price breakdown on the Company tab already shows it, in its existing
  "earnings" line, with no new line;
- nothing new is sent over the network: revenue is already part of what a
  client receives and replays;
- whispers stay truthful, because they work out next year with the same
  function.

**Code.**

- `src/sim/company_state.gd`, `replay_earnings`: the cut, after
  `move_accounts`. `advance_earnings` (the host), a client's replay of a
  year and `WhisperRules` all go through this one function.
- `src/sim/regime_rules.gd`: the size of the loss, as a named constant
  beside the other regime figures.
- `src/sim/earnings_year_resolver.gd`: a company left with no revenue fails
  in the year's bankruptcy pass. Today a company with no revenue but good
  news left in its price would sit at a few dollars; that case needs its own
  line of code and its own test.
- `tools/balance/`: `--distress-loss` is replaced by an override of the
  constant, so the tool measures the game's own code.

**This is not the arithmetic the tool measured.** The tool took the dollars
off this year's price and scaled revenue to match; the plan cuts revenue by
last year's price, before pricing, because that is the form that fits the
game's order of work. The effect is the same kind but not the same size. So
the step includes measuring the built rule at several sizes and choosing the
size from that. What to aim for, from the measurements above: a company
priced 1 to 5 fails about as often as it doubles (about a quarter of the
time each), about one bankruptcy in a ten-year match, and well over half
the board alive at 25 years. The owner chooses the size from the table.

**Screens.** None changes. The cause is already on the Company tab: the
regime caption ("DISTRESS, 2nd year") and the earnings line of the price
breakdown. Whether the DISTRESS entry in `docs/glossary.md` and any tooltip
that explains the regimes should say that a company in DISTRESS loses
value every year is the owner's call; a draft sentence would be offered,
not written in.

**Tests.** The cut itself, by arithmetic, in `test_company_fundamentals.gd`;
a company at or under the loss fails; a company outside DISTRESS is
untouched; a client's replay matches the host; a whisper about a company
heading into DISTRESS matches what then happens; golden histories recorded
again.

**Docs.** `docs/game-rules.md`, `docs/stalkleheads-design.md` (the
bankruptcy section, whose claim that earnings "go to nothing" becomes true),
`docs/stalkleheads-tuning.md` (the size and how it was chosen),
`docs/decisions.md`, `docs/glossary.md`.

**Estimate.** 5-6 h, of which about 1.5 h is measuring runs.

### Step 3: dividends on the holding

**Built 2026-12-10 ([D385](decisions.md)), in tenths of a dollar, not the
hundredths planned below.** The owner saw the hundredths rendered in the
Exchange tab's DIV column, where two decimals sat cramped against a P/E
shown to one, and did not want one precision on the table and another
elsewhere. In tenths the one decimal shown is exactly what is paid. The
three screens write it to one place (`Palette.format_dividend`), and a row
that pays nothing as a plain 0: "0.8" in the DIV column, "4.3 -> 1.8" in the
year digest. The balance tool's `--dividends-on-holding` option is removed,
since the game now does it.

Unchanged from "Step 3" of the superseded plan above: the dividend per
share is kept in hundredths of a dollar and paid on the whole holding. It is
the only step with a screen change (how a dividend such as 0.70 is shown in
the Exchange tab's DIV column, the Company tab's chart and the year
digest), so mockups rendered in the game come first, for the owner's
approval. 6-8 h.

### Step 4: measure the result

**Done 2026-12-10.** The results and the new baseline are in
[stalkleheads-tuning.md](stalkleheads-tuning.md), "The baseline after the
three market rules". In short: the ten-year balance target holds on both
news sets (`TREND` 26.3% on the shipped news); a company priced 1 to 5
fails 26% of the time and doubles 24%; there are 1.1 bankruptcies in a
ten-year match and 4.2 in a 25-year one; 98% of dividends owed are paid. No
balance number was changed. The tool options the game now does for itself
were removed with steps 1 and 3, and `--distress-loss` became an override
with step 2; the other study options are for rules not adopted and stay.

The balance sweep and the audit at 10 and 25 years, on the game as built,
under both the even and the shipped news sets. The baselines in
`docs/stalkleheads-tuning.md` are recorded again, and the cheap-stock study
options left in the tools that the game now does for itself are removed.
1.5-2 h.

### Order

Step 1, then 2, then 3, each merged on its own. Step 2 is measured on top
of step 1, because the loss lowers the index and the two were measured
together. Step 3 is independent and can wait on its mockups without holding
the others. About 15-19 h in all.

### Not yet checked for this plan

- The news selector sorts a year into crash, down, flat, up or surge by the
  index move. Index moves become smaller under step 1 (8.6% against
  10.2%), so the mix of those headlines will shift. How far is not
  measured.
- Every measurement of this combination used the even news set. (Step 4
  then measured the built game on the shipped set as well.)
- The NPC desk under the loss: its traders hold DISTRESS companies too, and
  whether any of its strategies is hurt enough to matter was not looked at
  apart from the "best trader" line of the balance report.
- Whether any chat line or news line speaks of the index as an average.

## Growth on the built game (2026-12-10, measured; +1 adopted, D386)

Asked by the owner after step 4: the index ending level and bull years at
about half are the same fact, so would a point or two of growth a year lift
bull years to 50-55%, and what else would it move? `--growth-shift=N` adds N
points to every company's growth roll. Shipped news; balance figures from
1,000 matches with `INDEX`, `PENNY` and `PENNY10` added to the standard
strategies, market figures from 300.

| Measure | 10 y, +0 | 10 y, +1 | 10 y, +2 | 25 y, +0 | 25 y, +1 | 25 y, +2 |
|---|---|---|---|---|---|---|
| Bull years | 49.2% | 53.5% | 57.8% | 47.8% | 51.3% | 54.4% |
| `INDEX` median (the bond: 13,426 / 20,893) | 11,086 | 12,343 | 13,769 | 11,465 | 14,448 | 18,475 |
| Index, price alone, mean over the match | -2% | +9% | +22% | -11% | +18% | +47% |
| Leader, of 13 strategies | `TREND` 19.1% | `TREND` 18.8% | `TREND` 23.3% | `TREND` 32.0% | `TREND` 31.2% | `TREND` 32.8% |
| `TREND` median | 20,887 | 23,232 | 25,816 | 71,986 | 90,174 | 115,733 |
| `RANDOM` median | 12,485 | 14,146 | 15,598 | 17,408 | 25,080 | 29,254 |
| `BOND` win share | 2.4% | 2.3% | 0.5% | 0.7% | 0.8% | 0.0% |
| `PENNY` median / wins | 6,586 / 14.7% | 10,981 / 14.0% | 13,426 / 12.9% | 0 / 4.9% | 0 / 3.6% | 0 / 4.0% |
| Priced 1-5: failed / doubled next year | 26.2% / 23.9% | 25.8% / 24.5% | 24.9% / 25.1% | 22.0% / 20.1% | 22.8% / 20.1% | 22.1% / 21.8% |
| Bankruptcies per match | 1.05 | 0.93 | 0.85 | 4.18 | 3.58 | 3.06 |
| Companies alive at the end, of 18 | 16.9 | 17.0 | 17.1 | 13.8 | 14.2 | 14.8 |
| Splits per match | 1.67 | 2.06 | 2.48 | 3.33 | 4.41 | 5.61 |
| Short squeezes per match | 0.88 | 0.82 | 0.77 | 2.64 | 2.39 | 2.12 |
| Years with a company flagged | 32.5% | 30.3% | 28.5% | 37.9% | 34.9% | 31.6% |
| Mean size of an index move | 8.7% | 8.7% | 8.8% | 9.5% | 9.4% | 9.4% |

**Reading.** +1 puts bull years in the range asked for at both lengths; +2
is over it at ten years. The cheap-company odds hardly move, because the
DISTRESS loss is in dollars. Growth makes every stock strategy richer and the
bond a weaker choice, adds splits, and takes a little off squeezes and
bankruptcies. At +1 the index holder is still behind the bond; at +2 it is
just ahead at ten years and behind at 25.

**Adopted.** The owner chose +1, and it is built as every growth band in
`RegimeRules.GROWTH_BAND` raised a point (decisions.md D386). The game was
then measured again; see "The baseline after growth +1" in
[stalkleheads-tuning.md](stalkleheads-tuning.md).

**Not measured in this study.** The leader among the ten standard strategies, which is
what the 30% ceiling (P4) is judged on; these runs had thirteen. The even
news set. Adopting it would also move every baseline again.

## Build plan 3 (2026-12-10, complete)

**What the owner chose.** A market-wide walk of ±50 a year, one more point
of growth to pay back the bull years the walk costs, and the bond's coupon
moving with the walk so the walk has a face. All three were measured in the
balance tool first: [stalkleheads-tuning.md](stalkleheads-tuning.md),
"Market-wide swings, measured again", "The walk at 25 years, and with more
growth" and "The bond's rate as the walk's face". All three were then built
(D387, D389).

**Decided when built:** the coupon's range, 1 to 5 a share (D389), and what
is shown on screen.

### What the walk is, in the game's terms

One number for the whole market, called the tide in the tool. Each year it
moves by a roll of -50 to +50 and the move stays, held between -120 and
+120. It is added to the industry performance a company is **valued** on
(`EarningsYearResolver.valuation_performance`), so it reaches every multiple
alike: 15 points is 0.9 turns, about 7% of a price. It is not added to the
performance a company's **revenue** moves on, so it changes what the market
pays for earnings and not the earnings.

### Step 1: the walk and the growth point (built, decisions.md D387)

**Built 2026-12-10** as below, with one change: the tide is not added to the
industry performance but kept as its own term (`CompanyState.market_standing`,
its own `PriceLedger` line), counted in the Company tab's "Multiple" line.
Added to the industry, it would have moved the tab's "Industry" line with
nothing on the Industries tab to match. So the step does reach one screen:
the "Multiple" line now includes it. The measured figures are in D387 and
agree with the study.

Together, because growth alone measures 57.5% bull years at ten years, over
the owner's range, and the walk alone 50.8%, under it.

- `EarningsMarket`: the tide, a float, 0 at match start. Constants for the
  swing (50) and the limit (120) beside the other valuation numbers.
- `KeptDraws`: next year's tide roll, drawn with the other earnings draws a
  year early (D205), so a host and its clients use the same one and a
  promoted host goes on with it. `EarningsYearResult` carries the roll for
  `replay_year`.
- `EarningsYearResolver`: move the tide before step 3 prices anything;
  `valuation_performance` returns the industry's performance plus the tide.
- `MarketSync`: the tide in the snapshot (`MARKET_REALS` 3 to 4) and the roll
  with the kept draws.
- `RegimeRules.GROWTH_BAND`: every band one more point up (GROWTH 17 to 37
  and so on).
- Tool: `--tide`, `--tide-keep` and `--tide-limit` become overrides of the
  game's numbers, as `--distress-loss` did; `--growth-shift` stays a shift.
- Tests: the tide moves every valuation alike and no revenue; the same seed
  gives the same tide; a client replaying a year ends on the host's prices;
  the snapshot round-trips it. The golden record is re-pinned.
- Docs: decisions, game-rules, design §3.4, glossary ("the tide" or whatever
  it is named), architecture, testing.

**Estimate.** 5-7 h.

### Step 2: the bond's coupon follows the walk (built, decisions.md D389)

**Built 2026-12-10** at 1 to 5, after the owner approved real-game renders of
the three places the rate already showed (the bond's DIV on the Exchange, the
Market tab's risk-free line, the Company tab's yield line). No screen element
was added.

**Left for later, asked for by the owner 2026-12-10:** the bond's own page on
the Company tab shows nothing about its rate. It has an empty earnings table
and an empty price breakdown. The owner wants something there, "even if it is
just a simple graph of the interest rate". Not designed; it needs a real-game
mockup first. The rate for each past year is in the record
(`EarningsYearResult.dividend_tenths` for the bond).

**Also open:** the year in review does not say the rate moved.

**Tooltips, done 2026-12-10 at the owner's word:** the ledger's "Multiple"
tooltip names the tide as "interest rates", and the "Risk-free" tooltip says
the rate is lower when the market is high and higher when it is low
(`TermTips.LEDGER_MULTIPLE`, `RISK_FREE`).

- The coupon for the coming year is set from the tide as it stands while
  that year's trading is open: 3 at rest, down to the bottom of the range
  with the tide at +120, up to the top at -120, in tenths.
- `EarningsYearResolver._pay_dividends` pays it, and the NPC desk's bond
  holding is paid the same (the study left the desk at 3).
- `MarketReadouts`: the bond's DIV is the coupon it **will** pay this year,
  not the one it last paid, and the risk-free rate on the Market and
  Company tabs is the current one.

**On screen, each needing a real-game mockup and the owner's approval before
it is built** (`tools/stalkleheads_shot.tscn`):

- the bond's row on the Exchange tab (DIV column);
- the bond's page on the Company tab, which today is a fixed coupon
  statement (design §3.8);
- the Market tab's risk-free line;
- whether the year in review says the rate moved.

**Words the owner must supply or approve:** what the rate is called, the
tooltip on it (`TermTips.RISK_FREE` says the bond "pays a year for its
price: the safe return"), and whether any news or chat line speaks of it.
None is drafted here.

**Estimate.** 6-9 h, mockups included.

### Step 3: measure the result (done 2026-12-10)

Measured on the built game; the figures are in
`docs/stalkleheads-tuning.md`, "The baseline after build plan 3". In short,
at ten years on the shipped news: bull years 53.0%, TREND 25.4% of wins,
1.11 bankruptcies a match, three-quarters of companies moving together in
33.9% of years, a company priced 1-5 failing 22.9% of the time and doubling
28.2%. Reading the bond's rate or timing the tide wins a mechanical player
nothing.

The balance sweep and the audit at 10 and 25 years on both news sets, and
the baselines in `docs/stalkleheads-tuning.md` recorded again. 1.5-2 h.

### What the measurements say to expect

Shipped news, against the game as built today.

| Measure | 10 y today | 10 y after | 25 y today | 25 y after |
|---|---|---|---|---|
| Years where three-quarters of companies move together | 11% | 34% | 13% | 34% |
| Bull years | 53.3% | 53.1% | 51.2% | 51.7% |
| Leading strategy (`TREND`) | 29.2% | 25.4% | 39.1% | 31.7% |
| Bankruptcies a match | 0.93 | 1.11 | 3.60 | 3.91 |
| Splits a match | 2.03 | 2.98 | 4.45 | 6.16 |
| Bond wins | 1.9% | 5.0% | 0.3% | 0.6% |
| Bond's end result, worst to best tenth (coupon 1 to 5) | 13,426 | 12,164 to 14,801 | 20,893 | 15,759 to 27,496 |

### Not yet checked for this plan

- The study drew the tide from its own generator. In the game the roll
  comes from the match's, with the kept draws, so every match changes; the
  averages should not, and step 3 is where that is confirmed.
- Whether whispers should ever speak of next year's tide, which the kept
  draws would make possible. The plan does not add any.
- The market news selector sorts a year by the index move, and index moves
  nearly double in size under the walk (8.6% to 15.3%), so crash and surge
  headlines will come up more often. How much more is not measured. **Measured 2026-12-11**, "Follow-ups to build plan 3" below.
- The short squeeze, margin calls and wipe-outs under the walk: squeezes a
  match were measured (0.79 to 0.80); margin wipe-outs were not. **Measured 2026-12-11**, "Follow-ups to build plan 3" below.
- Whether a match can be saved and resumed across the change. **Checked 2026-12-11**, same section.
- The even news set for the bond's rate. **Measured 2026-12-11**, "Follow-ups to build plan 3" below.

## Follow-ups to build plan 3 (2026-12-11)

Three of the points listed under "Not yet checked for this plan" above, taken
up at the owner's request. `tools/market_audit.gd`, 1,000 matches of 10
years and 300 of 25, desk only. "No tide" is the same game with `--tide=0`
(the second growth point and the bond's rate still in), so it shows what the
tide alone does.

### Crash and surge headlines

Market news is chosen by the band the year's index move falls in
(`NewsSelector.move_band`: a crash is -15% or worse, a surge +15% or
better, when this was measured; since D401 the index uses
`NewsSelector.market_move_band`, at ±25%, below). The table counts the year's final index move; the selector reads
the move before the year's own news dollars, so read it as close and not
exact. Share of years:

| Band | 10 y, no tide | 10 y, the game | 25 y, no tide | 25 y, the game |
|---|---|---|---|---|
| Crash | 5.8% | **18.7%** | 8.1% | **19.5%** |
| Down | 26.5% | 22.1% | 27.2% | 22.5% |
| Flat | 21.7% | 11.9% | 20.5% | 11.2% |
| Up | 35.2% | 22.0% | 31.7% | 21.4% |
| Surge | 10.8% | **25.3%** | 12.4% | **25.4%** |

Shipped news; even news is within 0.5 points on every line. **With the tide,
44% of years are a crash or a surge, against 17% without it.** A crash
headline comes up about three times as often and a surge headline more than
twice as often; a flat year about half as often.

**Changed by decisions.md D401:** the market index now has its own crash and
surge edges, at 25%. Measured on the game with the tide, 10 years, the share
of years at or beyond each edge: 15% gives 18.8% crash and 25.1% surge, 25%
gives 6.8% and 12.3%, so crash or surge market news falls from 44 years in
100 to 19 (17 without the tide). The tool's table above now counts by
`NewsSelector.market_move_band`, so a fresh run shows the new bands.

### The EARNINGS line of a company in DISTRESS

Measured for decisions.md D391, which made the expected figure count the
year's loss. 10 years, shipped news, 19,505 DISTRESS company-years:

| Phrase | Before D391 | Now |
|---|---|---|
| far worse than expected | 47.4% | 24.2% |
| worse than expected | 12.3% | 14.2% |
| as expected | 14.0% | 21.2% |
| better than expected | 9.7% | 13.9% |
| far better than expected | 16.7% | 26.6% |

45.8% of the lines changed phrase, and 88.0% of those for a company priced
10 or under. At 25 years: 53.1% and 89.6%. Even news gives the same within a
point.

### A match rejoined across the change

The game keeps no match on disk. What "resuming" means here is a rejoin or a
change of host, where the match travels as a snapshot (`MarketSync`). A test
now holds it: at every year of a 25-year match a fresh replica has the
host's tide and shows the host's rate for the bond
(`test_wire.gd`, `test_a_rejoiner_has_the_hosts_tide_and_bond_rate`).

### Margin calls and wipe-outs under the tide

The commit before the tide (`468dc5d`) against the game with it (`0e6de72`),
the same options on both: `tools/balance_report.gd --seeds=1000
--market-news=even --margin=2 --margin-who=TREND,LOWPE`, the ten standard
strategies. **The margin here is the balance tool's own model** (2x
leverage, a call below 30%), not the game's margin account, so read the
direction and not the exact rates. "Before" also lacks the second growth
point and the moving bond rate, which came in with the tide.

| | 10 y before | 10 y with the tide | 25 y before | 25 y with the tide |
|---|---|---|---|---|
| Margin calls per match, TREND | 0.42 | 0.64 | 1.00 | 1.48 |
| Margin calls per match, LOWPE | 1.02 | 1.09 | 1.80 | 1.82 |
| Wiped out, TREND | 4.0% | **8.4%** | 7.3% | **18.9%** |
| Wiped out, LOWPE | 34.2% | 40.2% | 62.0% | 66.0% |
| Short squeezes per match | 0.96 | 0.95 | 2.75 | 2.63 |
| Years with a company flagged | 35.3% | 35.8% | 38.9% | 37.0% |

**A player borrowing to the limit is wiped out more often with the tide**:
about twice as often for TREND at ten years and two and a half times at
twenty-five. LOWPE, already wiped out often, rises by 4 to 6 points.
Squeezes do not change. This is what a market that swings together does to
a borrower, and it is the direction to expect; whether the size is
acceptable is the owner's call. Nothing is changed here.

### The bond's rate on the even news set

The fifteen-strategy table of "The baseline after build plan 3"
(`docs/stalkleheads-tuning.md`), which was measured on the shipped news,
measured again with `--market-news=even`, 1,000 matches:

| Strategy | 10 y median | 10 y wins | 25 y median | 25 y wins |
|---|---|---|---|---|
| TREND | 25,950 | 26.2% | 110,691 | 29.2% |
| TSAVER (TREND, bond when it pays 4 or more) | 23,136 | 23.1% | 74,682 | 19.7% |
| INDEX | 13,228 | 0.0% | 18,371 | 0.0% |
| BOND | 13,355 | 2.8% | 20,616 | 0.1% |
| SAVER (bond when it pays over 3, else index) | 13,304 | 0.7% | 19,257 | 0.0% |
| DIPPER (buys after a fall) | 12,118 | 0.3% | 13,574 | 0.0% |
| RIDER (rides last year's move) | 15,618 | 2.1% | 29,134 | 0.9% |

The same answer as on the shipped news: reading the rate wins nothing.
SAVER ends where the bond and the index do, and TSAVER does worse than plain
TREND at both lengths. The leader stays under the 30% ceiling at ten years
(TREND 26.2%).

## What was not checked

- Matches with players in them, except the two balance-tool runs named above.
- The shipped, uneven news. Even news was used throughout.
- Margin trading, whispers and the chat: none of them make a price.
- Any screen. Whether a player can see a company's quality, or a holding
  larger than the company, was not checked in the running game.

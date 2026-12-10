# StalkleHeads market audit (2026-12-09)

An audit of how StalkleHeads prices are made and how they behave over many
matches. It was run before adding anything new to the market, to find what is
already wrong. **It changed no game code.** Nothing in it is decided; each
finding is for the owner to accept, tune or dismiss.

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

Most of what follows comes from one fact. **Prices are whole coins, news is
whole coins, and nothing stops a price sinking to a few coins and staying
there.**

A company's profit can never reach zero. Its margin is pulled toward a target
that is never below 1%, and revenue only shrinks by a percentage. So the
earnings side of a price shrinks toward zero without arriving. A failing
company does not go bankrupt from its losses. It becomes a 1-to-5-coin stock,
and then either the whole-coin rounding takes it to 0 or a news line does.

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
percentage move. A 1-coin stock that goes to 3 is +200%, and counts exactly as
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

### 2. News coins are the same size on a 250-coin stock and a 5-coin stock

A market news line moves its company by a fixed number of coins (-10 to +15 in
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
- The price the year before a bankruptcy: median 2 coins, nine in ten at 10
  or under.

**Rating: flaw.** A routine "the market fell" line wiping out a company reads
as arbitrary. So does a stock going up eighteenfold on a routine good one.

### 3. Many dividends round down to nothing

A dividend is worked out per share and the fraction of a coin is dropped.

- 18.7% of all dividends the companies' own policies owe are never paid.
- 26.1% of company-years that owe a dividend pay 0 (35.0% at 25 years).
- By price: 68% of payers priced 26-50 pay nothing; 98% of those priced
  11-25; all of those priced 10 or under.
- A paying company's typical yield is 1.7% (median). The bond pays 3%, safely.
- A split can cut a dividend. 5 coins a share becomes 2 on twice the shares:
  4 where there were 5.

**Rating: tuning.** A player holding a "dividend" company that pays nothing
will notice. The cause is the rounding, not the policy numbers.

### 4. The index's dividend shrinks as the index grows

The index pays the average of the companies' dividends in coins, whatever the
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

News coins fade by half each year. So after a -10 line, +5 returns next year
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
  earnings side of the price, which is a fraction of a coin on a stock under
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
  300 ten-year matches and 0.58 times a match at 25 years.

## What the audit suggests

Not decided, and not built. In the order the findings point to:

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

## What was not checked

- Matches with players in them, except the two balance-tool runs named above.
- The shipped, uneven news. Even news was used throughout.
- Margin trading, whispers and the chat: none of them make a price.
- Any screen. Whether a player can see a company's quality, or a holding
  larger than the company, was not checked in the running game.

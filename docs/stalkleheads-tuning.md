# StalkleHeads tuning — the record of phase S9

**S9 was closed on 2026-11-28.** The owner's decisions are D233, D235 and D238;
nothing here is waiting. The file stays as the reference for tuning the mode again:
re-run §1 first, then the lever in question.

Phase S9 of [stalkleheads-design.md](stalkleheads-design.md) is "Play it. Tune.
Repeat." This file is where the loop lived:

1. **The baseline** — what the market measures as shipped, so any change can be
   compared with it.
2. **The agenda** — every balance lever the design leaves open, its current value,
   what it measures, and the balance-tool argument that sweeps it.
3. **Decided by the owner** — what was chosen, and what only play can still change.

How to run the tool is in [development.md](development.md) ("Measure StalkleHeads
balance"); what it can and cannot tell you is in [testing.md](testing.md). What to
watch for in play, and what to write down, is section AD of
[manual-testing.md](manual-testing.md).

**The rules of the loop.**

- A sweep changes a number **in the tool only**, through its lever arguments
  ([decisions.md](decisions.md) D150, D232). Nothing in `src/` changes until the
  owner picks a setting.
- When the owner picks one, it is changed in `src/sim/` as an ordinary change with
  its tests, recorded as a decision, and the baseline below is re-run and replaced.
- The golden hash (`test_golden_history.gd`) must stay green and is never re-pinned:
  StalkleHeads may not change the base game.
- **Any change to the market voids the figures here.** Market news (D209) and the
  squeeze (D213, D220) each changed every seed's match. After such a change, re-run
  section 1 before trusting anything below it.
- Compare like with like. A 1,000-seed run is compared with a 1,000-seed run on the
  same seeds, never with the 4,000-seed baseline: the seeds differ, and so does the
  noise.

**How big the noise is.** A win share measured over N matches moves by about
±2.3 points at 400 seeds, ±1.4 at 1,000 and ±0.7 at 4,000 from sampling alone. A
difference smaller than that is not a result. For example, the published market
measures `TREND` 31.1% over seeds 0-3,999 and 29.4% over seeds 0-999. It is the same
market, measured on a different sample.

---

## 1. The baseline (2026-11-27, after D233)

Published values, flow from the desk and the players, the squeeze on. Market news
(D209), the meme-stock squeeze (D213), the squeeze of no fixed length (D220) and the
squeeze at 4% a point (D233) are all in. The ten-year table is the D233 run; the
comparison column and the long matches were measured at 5% a point, just before.

### Ten years, 4,000 seeds

| Strategy | Median net | Mean net | Win share |
|---|---|---|---|
| HOLD | 10,991 | 11,462 | 0.1% |
| LOWPE | 15,707 | 21,281 | 20.1% |
| HIGHPE | 12,810 | 14,544 | 2.2% |
| **TREND** | 22,059 | 25,518 | **30.5%** |
| MOMENTUM | 15,399 | 17,383 | 6.1% |
| CONTRARIAN | 6,372 | 8,713 | 1.5% |
| INCOME | 15,028 | 17,105 | 10.7% |
| FOLLOW | 10,924 | 21,378 | 16.4% |
| RANDOM | 12,599 | 15,901 | 9.6% |
| BOND | 13,426 | 13,426 | 2.7% |

| Measure | Now (4% a point) | D170 / D172 (before market news) |
|---|---|---|
| **P4: leading strategy** | **`TREND` 30.5%, fails by 0.5** (31.1% at 5% a point) | `LOWPE` 27.7%, held by 2.3 |
| Strategies winning at least 4% | 6 of 10 | 6 |
| P2: the best reader's median over RANDOM's | 22,059 / 12,599 = 1.75 | 1.64 |
| P3: RANDOM's median over the leader's | 0.57 | 0.64 |
| Bull-year rate | 55.6% | 55.5% |
| Splits / bankruptcies per match | 1.69 / **0.14** | 1.64 / 0.59 |
| Short squeezes per match | 0.63 | 1.16 |
| Years with a company flagged | 25.6% | 47.8% |
| Desk's richest trader at the end | GROWTH 32.7%, VALUE 27.9%, PANIC 15.2%, INCOME 13.1% | VALUE 36.4%, GROWTH 24.7% |
| No squeeze (`--no-squeeze`) | `TREND` 26.5%, 7 contenders | `LOWPE` 29.4% |
| No flow (`--flow=none`) | `TREND` 31.9%, `LOWPE` 10.5%, 8 contenders | `TREND` 25.3% |
| Cost of the squeeze | **4.0 points** (4.6 at 5% a point), all to TREND | it took 1.7 from LOWPE |
| Cost of flow | **none** (31.1 with it, 31.9 without); it moves 9 points from TREND's rivals to LOWPE | 2.4 points |

**P4 moved, and fails.** At 5% a point it matches the figure recorded after D220 (design
Appendix A, "After the squeeze of no fixed length"). Three things changed between D172
and now, all in the owner's news and squeeze work, none in S9:

- **Market news replaced the base game's special events** (D209). The shipped lines
  carry no amounts, so the event noise left the prices. Bankruptcies fell from 0.59
  to 0.14 a match.
- **The squeeze became a meme stock** (D213, D220). A squeezed price rises for years
  in a row, which a trend follower rides. It adds 4.6 points to TREND.
- **The flag now skips a company already in a squeeze**, and SHORT traders stop
  shorting it. So companies are flagged in a quarter of years, not half.

P5 (the base game unchanged) is the golden-hash test, green.
P1 (every point of every move has a cause) is `test_price_ledger.gd`, green.

### Long matches, 1,000 seeds

| Length | Leader | TREND | FOLLOW | Contenders | P3 | Bull rate | Splits | Bankruptcies | Squeezes | Flagged |
|---|---|---|---|---|---|---|---|---|---|---|
| 10 (4,000 seeds, 4% a point) | `TREND` 30.5% | 30.5 | 16.4 | 6 | 0.57 | 55.4% | 1.69 | 0.14 | 0.63 | 25.6% |
| 25 (4% a point) | `LOWPE` 38.6% | 31.7 | 21.0 | 4 | 0.22 | 61.2% | 3.97 | 0.67 | 1.82 | 29.0% |
| 25 (5% a point) | `LOWPE` 38.0% | 31.9 | 21.6 | 4 | 0.25 | 61.3% | 3.98 | 0.67 | 1.75 | 27.9% |
| 50 (5% a point) | `LOWPE` 59.3% | 19.0 | 20.7 | 3 | 0.02 | 64.2% | 6.10 | 0.97 | 3.19 | 24.7% |
| 99 (5% a point) | `LOWPE` 76.2% | 10.2 | 13.4 | 3 | 0.00 | 65.1% | 11.34 | 3.25 | 4.87 | 19.3% |

**Long matches are flatter than they were** (D169: 50.8% at 25 years; this file's
first round, before market news: 73.5% at 50 and 89.2% at 99). They are still far
from parity. FOLLOW's median at 99 years is 0: copying the richest trader often ends
with nothing.

---

## 2. The agenda

Each lever: what it is, where it lives, its value, the argument that sweeps it, and
what was measured. The ten-year sweeps are 1,000 seeds from 0. Compare them with the
**published row at 1,000 seeds: `TREND` 29.4%, LOWPE 19.3, FOLLOW 18.5, INCOME 9.1,
BOND 2.2, 6 contenders, P3 0.56**. `--flag-at=10` reproduces that row exactly, which
checks the flag lever. Rows marked 4,000 are confirmations.

### Lever 0 — the squeeze's size and chance (D213, D220): what P4 now turns on

- **What it is.** The most shorted flagged company is squeezed with a chance that
  rises with its short interest (D272), jumping 4% of its price per point of short
  interest, at most 150%. It then holds or ends each year.
- **Where:** `ShortInterestRules.SPIKE_PERCENT_PER_POINT`,
  `SQUEEZE_CHANCE_PERCENT`, `SQUEEZE_CHANCE_MAX_PERCENT` and
  `SQUEEZE_CHANCE_MAX_AT_PERCENT` (`src/sim/short_interest_rules.gd`).
- **Value:** 4% a point since D233 (5% before); the chance 20% when the most shorted flagged company is 10% shorted, rising in a straight line to 50% at 75% shorted or more (D272;
  a flat 25% before).
- **Sweeps:** `--squeeze-size=N` (percent a point), `--squeeze-chance=N`,
  `--no-squeeze`, and (D271) `--squeeze-chance-curve=P1:C1,P2:C2`, the chance by
  how shorted the most shorted flagged company is.

| Setting | Seeds | Leader | LOWPE | FOLLOW | Squeezes / match | Contenders | P3 | P4 |
|---|---|---|---|---|---|---|---|---|
| 5% a point (D213) | 4,000 | `TREND` 31.1 | 19.9 | 16.6 | 0.63 | 6 | 0.57 | fails by 1.1 |
| **4% a point (published since D233)** | 4,000 | `TREND` 30.5 | 20.1 | 16.4 | 0.63 | 6 | 0.57 | **fails by 0.5** |
| 3% a point | 1,000 | `TREND` 29.4 | 19.7 | 17.1 | 0.65 | 6 | 0.58 | — |
| 2% a point | 1,000 | `TREND` 26.6 | 20.6 | 17.7 | 0.66 | 6 | 0.59 | — |
| 1% a point | 1,000 | `TREND` 26.1 | 21.6 | 16.6 | 0.69 | 6 | 0.61 | — |
| **1% a point** | 4,000 | `TREND` 28.1 | 21.7 | 15.9 | 0.68 | 6 | 0.61 | **holds by 1.9** |
| chance 10% | 1,000 | `TREND` 26.9 | 21.3 | 17.0 | 0.26 | 6 | 0.61 | — |
| no squeeze | 1,000 | `TREND` 24.7 | 23.0 | 16.1 | 0 | 6 | 0.64 | — |
| **no squeeze** | 4,000 | `TREND` 26.5 | 22.1 | 15.6 | 0 | 7 | 0.63 | **holds by 3.5** |

**What it says.** The squeeze is the whole of P4's failure. Smaller or rarer, it
passes. At 2% a point or less it costs about two points; at 3% or 4% it costs most
of what 5% does. **Decided (D233):** the owner's rule was to take 4% if it measured
lower than 5% over the same 4,000 seeds. It did, by 0.6, so the squeeze is 4% a
point. P4 still fails by 0.5.

**Does a more shorted company get squeezed more often?** (D271, 2026-11-29). No: the
chance is a flat 25% in any year something is flagged, at 10% shorted or at 75%. Only
which company is hit (the most shorted) and how far it jumps depend on the short
percent. Measured on `main` at `d8bb548`, which had moved on since S9 (the published
row differs from §1), 4,000 ten-year seeds, the default ten:

| Squeeze chance | Leader | LOWPE | FOLLOW | Squeezes / match | Contenders | P3 | P4 |
|---|---|---|---|---|---|---|---|
| flat 25% (published before D272) | `TREND` 29.6 | 21.3 | 16.2 | 0.88 | 6 | 0.58 | holds by 0.4 |
| **20% at 10% shorted, rising to 50% at 75% or more (published since D272)** | `TREND` 29.1 | 21.3 | 16.0 | 0.91 | 7 | 0.58 | holds by 0.9 |
| 25% at 10% shorted, rising to 50% at 75% or more (`10:25,75:50`) | `TREND` 29.6 | 20.8 | 16.0 | 1.04 | 7 | 0.58 | holds by 0.4 |
| the short percent: 10% at 10%, 50% at 50% (`10:10,100:100`) | `TREND` 28.0 | 21.1 | 16.2 | 0.87 | 7 | 0.58 | holds by 2.0 |

- **The ramp** adds squeezes (1.04 a match from 0.88) and changes nothing else:
  `TREND` is the same 29.6.
- **The chance as the short percent** squeezes about as often overall (0.87), but
  fewer lightly shorted companies and more heavily shorted ones. `TREND` drops 1.6
  points, more than the noise (about ±0.7). Nothing else moves.
- **Decided (D272):** the owner chose a ramp from 20% at 10% shorted to 50% at 75%.
  `TREND` 29.1%, seven contenders, a few more squeezes than the flat 25% (0.91 a
  match from 0.88).

### Lever 1 — the slope of the income trade-off (design §3.10a) — **closed by D235: kept at 1**

- **What it is.** A company that pays out more grows more slowly:
  `retention = 1 + slope * (35 - policy) / 100`, on positive growth only.
- **Where:** `DividendRules.retention_factor` (`src/sim/dividend_rules.gd`).
- **Value:** slope 1 (one point of growth per point of policy).
- **Sweep:** `--retention-slope=F` (D232). 0 removes the trade-off, 0.5 halves it.
- **Why it was open:** §2.6 found income "a niche rather than a route", its median barely
  above the bond's, and named halving the slope as the first thing to try.

| Slope | Leader | LOWPE | INCOME | INCOME median | Contenders | Splits | P3 |
|---|---|---|---|---|---|---|---|
| 0 (no trade-off) | `TREND` 29.5 | 18.2 | **13.4** | 16,831 | 6 | 2.06 | 0.56 |
| 0.5 (half) | `TREND` 30.4 | 19.2 | 11.2 | 15,916 | 6 | 1.88 | 0.56 |
| **1 (published)** | `TREND` 29.4 | 19.3 | 9.1 | 14,834 | 6 | 1.71 | 0.56 |
| 1.5 | `TREND` 32.7 | 21.6 | 7.6 | 13,936 | 6 | 1.58 | 0.55 |

The bond's median is 13,426 in every row.

**What it says.**

- **Lowering the slope is safe.** At 0 or 0.5 the leader stays within noise of the
  published one. **Raising it to 1.5 hurts P4** (+3.3 to TREND): slow payers make fast
  growers' trends steadier.
- **Halving it is worth about two points of INCOME** (9.1 → 11.2) and 1,100 of
  median. Removing it is worth four (13.4%) and 2,000.
- **Income is a route already.** INCOME's median beats the bond's by about 1,400 at
  the published slope. It pays steadily and rarely wins.
- **The real question is a play one**: does holding a payer *feel* worth it?
  Sheet line **f** of manual section AD.

### Lever 2 — flattening long matches toward parity (design §1, §13.2, §14 q13) — **closed by D235: not flattened**

- **What it is.** Any real per-year edge, reinvested, dominates a long enough
  match. §1 argues this is the mode working; q13 asks whether to flatten it
  anyway, and was deferred to after first play.
- **Where:** no single place. Candidates are the flow clamp scaled by length, the
  long-match damping ladder (`RegimeRules.growth_damping`: ×0.80 over 19 years,
  ×0.50 over 49), the squeeze, and the regime premium.
- **Value:** no flattening beyond the damping ladder.
- **Sweeps:** `--flow-limit-99=F` (scale the clamp from 5% at ten years to F at 99,
  D232), `--flow-limit=F`, `--flow=none` and `--no-squeeze` at a given `--years`;
  `--premium-scale=F` at a given `--years` for the premium. No argument yet damps
  the premium *only* in long matches.

400 seeds from 0:

| Length | Setting | Leader | TREND | LOWPE | FOLLOW | P3 |
|---|---|---|---|---|---|---|
| 25 | **published** | `LOWPE` 37.5 | 27.5 | 37.5 | 24.8 | 0.24 |
| 25 | no squeeze | `LOWPE` 46.8 | 26.5 | 46.8 | 16.5 | 0.21 |
| 25 | clamp 2.5% | `TREND` 46.5 | 46.5 | 21.5 | 18.0 | 0.23 |
| 25 | no flow | `TREND` 49.8 | 49.8 | 16.8 | 17.3 | 0.21 |
| 50 | **published** | `LOWPE` 60.5 | 20.0 | 60.5 | 18.8 | 0.02 |
| 50 | clamp to 0 at 99 years (2.2% at 50) | `LOWPE` 41.0 | 32.0 | 41.0 | 22.8 | 0.08 |
| 50 | no flow | `TREND` 44.8 | 44.8 | 30.5 | 20.5 | 0.07 |

**What it says.**

- **Two edges pull against each other in long matches.** Flow feeds LOWPE (the
  VALUE traders buy what it buys); the squeeze feeds TREND, but also breaks up
  LOWPE's run. Remove either and the other wins by more: at 25 years, no squeeze
  gives LOWPE 46.8%, and no flow gives TREND 49.8%. **The published market, with
  both, is the flattest 25-year match measured.**
- **Scaling the clamp with length helps at 50 years** (60.5% → 41.0%), by balancing
  the two edges, not by removing them.
- **No lever measured gets a 25-year match under 30%.** Parity would need something
  new, such as damping the premium in long matches. That is a design question first.
- **The owner's call first**: should a 25-year match reward the best reader
  decisively? Manual section AD3.

### Lever 3 — how often the short-interest flag shows (D165, D170, D213)

- **What it is.** A company is flagged when the desk's short interest reaches a
  share of its shares outstanding, unless it is already in a squeeze. A squeeze can
  only fire in a flagged year, so the flag also sets how often squeezes happen.
- **Where:** `ShortInterestRules.FLAG_AT_PERCENT` (`src/sim/short_interest_rules.gd`).
- **Value:** 10%. Some company is flagged in about a quarter of years.
- **Sweep:** `--flag-at=N` (D232).

| Flag at | Seeds | Years flagged | Squeezes / match | Leader | LOWPE | FOLLOW | P3 |
|---|---|---|---|---|---|---|---|
| **10% (published)** | 1,000 | 24.9% | 0.63 | `TREND` 29.4 | 19.3 | 18.5 | 0.56 |
| 15% | 1,000 | 14.2% | 0.37 | `TREND` 28.1 | 20.3 | 17.6 | 0.58 |
| 20% | 1,000 | 9.2% | 0.26 | `TREND` 27.5 | 21.3 | 16.8 | 0.59 |
| 25% | 1,000 | 6.4% | 0.18 | `TREND` 27.5 | 21.3 | 16.3 | 0.60 |
| **20%** | 4,000 | 9.1% | 0.23 | `TREND` 29.0 | 20.9 | 15.9 | 0.59 |

**What it says.** A higher flag means fewer, bigger squeezes, since only heavily
shorted companies qualify. It passes P4 at 20% over 4,000 seeds, but only by 1.0
point: fewer squeezes help less than smaller ones (lever 0). Its main effect is how
the flag reads on screen. At 10% a company is flagged one year in four; at 20%, one
year in eleven.

### Lever 4 — the margin flow leaves (design §3.10, D170, D172)

- **What it is.** Net shares traded last year push this year's price, clamped to a
  share of fair value. It is what makes reading the desk pay (FOLLOW).
- **Where:** `PriceIdentity.FLOW_LIMIT_FRACTION` (`src/sim/price_identity.gd`).
- **Value:** 5% of fair value.
- **Sweeps:** `--flow-limit=F` (D232); `--flow=none` or `--flow=desk`.

| Clamp | Leader | TREND | LOWPE | FOLLOW | INCOME | BOND | Contenders | P3 |
|---|---|---|---|---|---|---|---|---|
| 0% (`--flow=none`, 4,000 seeds) | `TREND` 31.9 | 31.9 | 10.5 | 12.2 | 12.8 | 7.3 | 8 | 0.58 |
| 2.5% | `TREND` 30.8 | 30.8 | 13.6 | 13.4 | 11.7 | 4.1 | 8 | 0.56 |
| 3.5% | `TREND` 31.9 | 31.9 | 15.1 | 13.1 | 10.3 | 3.7 | 7 | 0.55 |
| **5% (published)** | `TREND` 29.4 | 29.4 | 19.3 | 18.5 | 9.1 | 2.2 | 6 | 0.56 |
| 7.5% | `LOWPE` 30.4 | 30.1 | 30.4 | 16.8 | 6.3 | 1.3 | 6 | 0.57 |
| 2.5% with the squeeze at 1% a point | `TREND` 29.5 | 29.5 | 13.5 | 12.9 | 12.6 | 5.1 | 8 | 0.60 |

**What it says.** **This lever has turned round since D170.** Flow used to be what
P4 hung on; now it costs nothing, because the leader is TREND and flow feeds LOWPE.
Tightening the clamp no longer helps P4 and makes FOLLOW worse (18.5 → 13%), so the
desk is less worth reading. Widening it to 7.5% makes LOWPE and TREND level at 30%.
**Leave it at 5%** unless the squeeze changes.

### Lever 5 — what reading the whispers is worth (design §8.4, D234)

- **What it is.** At the end of each year from year 1, two whispers about next year
  for each player (a company or an industry, from a rated source): one shared by
  every player and one the player's own (D245), plus a squeeze or crash whisper
  when one applies (D214). They move no price; a player who believes them can trade
  on them.
- **Where:** `WhisperRules.ODDS` (each source's chance of telling the truth),
  `NewsSelector.SHARED_WHISPERS_PER_YEAR` (1) and `PERSONAL_WHISPERS_PER_YEAR` (1;
  before D245, two shared), `NewsSelector.SQUEEZE_WHISPER_SOURCE`
  (Questionable), `WhisperRules.SOURCE_WEIGHTS` (how often each source is heard).
  Since D304 a source's odds and weight are those of its current word, which
  `SourceReputation` moves during a match (see "Source reputation" below).
- **Value:** Rock Solid 65% true (35% one band off, never further), Credible
  40, Hit-or-miss 30, Questionable 20, Gossip 10; two whispers a year; sources
  heard 5/10/25/30/30 (D253; before it 85/60/40/30/20 and 15/15/25/25/20, D238;
  evenly before that).
- **Sweeps:** `--strategies=...,WHISPER` adds the WHISPER player (D234), which reads
  the whispers and nothing else: what each tells, weighted by its source's odds, a
  squeeze coming as a strong buy, the bond when nothing is worth buying. Then
  (D236) `--whispers=N` (ordinary whispers a round), `--whisper-odds=A,B,C,D,E`
  (each source's chance of the truth, Rock Solid to Gossip),
  `--no-squeeze-whisper`, and (D237) `--whisper-sources=A,B,C,D,E` (how often each
  source is heard, as weights; published 5,10,25,30,30 since D253). These change only what WHISPER
  hears: whispers move no price. Since D248 `--whispers=N` is the shared ordinary
  whispers (published 1), `--personal-whispers=N` each reader's own (published 1),
  and `WHISPER2` is a second reader with personal whispers of its own.

**Shared and personal whispers** (D248; 4,000 ten-year seeds on the W1 code):

| Run | WHISPER | WHISPER median | TREND | Leader |
|---|---|---|---|---|
| Before D245: two shared (`--whispers=2 --personal-whispers=0`) | 37.5% | 25,902 | 17.4 | WHISPER |
| **W1 as shipped: one shared, one personal** | **37.2%** | 25,991 | 16.9 | WHISPER |
| Shared only (`--personal-whispers=0`) | 32.1% | 23,434 | 19.0 | WHISPER |
| Two readers, WHISPER and WHISPER2 | 24.7% and 25.5% | 26,596 and 26,623 | 13.1 | WHISPER2 |

The personal whisper is worth about five points to a perfect reader, as the shared
one is; W1 leaves a lone reader where it was. D238's 35.5% reads 37.5% on this code
with the old setup: something merged since moved it, not W1 (D248).

**Whispers about how next year moves** (D249; same setup, on the W1b code):
WHISPER **45.0%** (median 31,560, TREND 14.1), from 37.2%; two readers 28.8% and
30.6% (TREND 9.9). An honest whisper now points the price's way 93% of the time,
not 67%. Nothing retuned: the owner expects the source weights and odds above to
need adjusting next.

**Named sources** (D250; same setup, W2 code): WHISPER_TOLD 45.9%, the learning
WHISPER 45.2%, WHISPER_BLIND 44.7%; drift 0% 44.7%, 25% 45.5%; 30 years 53.6%
learning against 54.8% told. Hiding the rating is worth about a point to this
reader: the levers are still the odds and weights. (D252 reversed named sources: the rating is shown again, and `--source-drift`,
WHISPER_TOLD and WHISPER_BLIND are gone. Since told and learning readers measured
within a point, the sweep below holds for the shown rating.)

The older tables below are as measured at the time.

WHISPER is **not** one of the default ten, so the baseline in §1 is unchanged (and
D238 left it unchanged: whispers move no price). With it as an eleventh player:

| Run | Seeds | WHISPER | WHISPER median | TREND | LOWPE | FOLLOW | Contenders | P3 |
|---|---|---|---|---|---|---|---|---|
| **eleven strategies, 10 years, sources 15/15/25/25/20 (D238)** | 4,000 | **35.5%** | 24,375 | 18.8 | 13.3 | 13.1 | 6 of 11 | 0.52 |
| eleven strategies, 10 years, sources even (before D238) | 4,000 | 38.2% | 26,096 | 18.2 | 13.1 | 12.9 | 6 of 11 | 0.48 |
| sources 12.5/15/25/25/22.5 (`25,30,50,50,45`) | 4,000 | 35.6% | 24,412 | 18.4 | 13.6 | 13.3 | 6 of 11 | 0.51 |
| sources 10/20/25/25/20 | 4,000 | 35.0% | 24,087 | 18.9 | 13.5 | 13.1 | 6 of 11 | 0.52 |

The last two were the owner's final checks on 2026-11-28: both within noise (about
±0.7 points) of D238's 35.5%, so small moves around 15/15/25/25/20 change nothing.
| WHISPER, TREND, RANDOM, BOND only | 4,000 | 51.6% | 26,199 | 32.7 | — | — | 3 of 4 | 0.50 |
| eleven, no squeeze | 1,000 | 30.5% | — | 17.4 | 16.2 | 12.6 | 7 of 11 | 0.60 |
| eleven, no flow | 1,000 | 39.9% | — | 19.8 | 5.7 | 8.3 | 7 of 11 | 0.48 |
| eleven, 25 years | 1,000 | 43.1% | — | 15.1 | 24.3 | 13.2 | 4 of 11 | 0.15 |

**What it says.**

- **Reading the whispers is the strongest edge in the game.** WHISPER wins 38% of
  ten-year matches against ten other strategies, and its *median* is the highest of
  all (26,096 against TREND's 21,898), so it is not luck from holding fewer stocks.
  Counted as a strategy, P4 fails by 8.2 points.
- **About eight of those points are the squeeze whisper.** With no squeeze WHISPER
  falls to 30.5%. A "squeeze coming" whisper lets a reader buy before a jump of up to
  150%, and the source's 30% odds do not stop that paying.
- **Flow is not part of it** (39.9% with none).
- **What it means for play:** a player who acts on every whisper should beat one who
  reads the board. That may be what the owner wants, or too much. It also bears on
  shared and personal whispers (design §14): a personal whisper would be a private
  edge of this size.

**The whisper sweep** (D236): ten years, 1,000 seeds, eleven players. Compare with
the published row, measured on the same seeds.

| Setting | WHISPER | WHISPER median | Leader | TREND | LOWPE | FOLLOW | Contenders | P3 |
|---|---|---|---|---|---|---|---|---|
| **published** (2 a round, 85/60/40/30/20, squeeze whisper on) | **39.7** | 27,375 | WHISPER | 18.0 | 12.2 | 13.0 | 6 | 0.46 |
| 3 a round | 42.9 | 29,106 | WHISPER | 14.8 | 12.4 | 12.5 | 6 | 0.43 |
| 1 a round | 30.9 | 23,129 | WHISPER | 19.3 | 14.4 | 13.6 | 7 | 0.54 |
| no squeeze whisper | 31.9 | 21,991 | WHISPER | 19.7 | 13.6 | 13.7 | 7 | 0.58 |
| odds 60/45/30/20/15 | 27.7 | 20,163 | WHISPER | 19.9 | 15.1 | 14.6 | 7 | 0.62 |
| **odds halved** (43/30/20/15/10) | 20.2 | 17,250 | `TREND` 22.1 | 22.1 | 16.7 | 14.9 | 7 | 0.57 |
| **1 a round, no squeeze whisper** | 20.2 | 17,880 | `TREND` 22.9 | 22.9 | 15.9 | 15.0 | 7 | 0.58 |
| every source 20% | 20.1 | 16,535 | `TREND` 23.5 | 23.5 | 16.3 | 14.8 | 7 | 0.58 |
| only the squeeze whisper (0 a round) | 18.5 | 19,044 | `TREND` 23.0 | 23.0 | 16.4 | 16.2 | 7 | 0.58 |
| nothing heard (it holds the bond) | 2.0 | 13,426 | `TREND` 28.8 | 28.8 | 19.0 | 18.1 | 6 | 0.57 |

**What the sweep says.**

- **The squeeze whisper alone is worth a lot**: with no ordinary whisper at all,
  WHISPER still wins 18.5%, buying whatever is flagged. That company is also shown
  as FLAGGED on the DESK page, so this part of the edge is reading short interest,
  which any player can do; the whisper only points at it.
- **Each lever takes WHISPER from dominant to a contender.** Halving every source's
  odds, or one whisper a round with no squeeze whisper, puts it at about 20%, just
  behind TREND, with seven strategies in contention.
- **Making every source 20% also gets it to 20%,** but then the source names mean
  nothing, which is the point of §8.4's sources.
- **A third whisper a round makes it stronger** (42.9%).
- WHISPER's presence costs the other strategies; with nothing heard it holds the bond
  and the table is close to the ten-strategy baseline.
- **A caveat on lower odds:** WHISPER weighs each source by its *published* honesty,
  so with lower odds it believes labels that are now wrong. A real player would learn
  to trust them less. Lower odds would probably mean renaming the sources.

**How often each source is heard** (D237): the same run with the source picked by
weight instead of evenly. Weights are Rock Solid, Credible, Hit-or-miss,
Questionable, Gossip; each source keeps its honesty.

| Source weights | WHISPER | WHISPER median | TREND | LOWPE | FOLLOW | Contenders | P3 |
|---|---|---|---|---|---|---|---|
| evenly (published before D238); `1,1,1,1,1` gives the same | 39.7 | 27,375 | 18.0 | 12.2 | 13.0 | 6 | 0.46 |
| 15, 20, 25, 25, 20 | 36.4 | 24,966 | 18.1 | 13.9 | 12.9 | 6 | 0.50 |
| **15, 15, 25, 25, 20 (published since D238)** | **32.3** | 23,477 | 18.6 | 13.9 | 14.5 | 7 | 0.55 |
| 10, 15, 25, 25, 25 | 29.0 | 22,478 | 19.5 | 14.5 | 15.0 | 7 | 0.58 |
| 5, 15, 25, 30, 25 | 28.5 | 21,254 | 19.5 | 15.1 | 14.9 | 7 | 0.60 |
| 2, 8, 20, 35, 35 | 27.7 | 19,889 | 19.9 | 15.0 | 14.7 | 7 | 0.64 |
| 0, 20, 25, 30, 25 (no Rock Solid) | 28.1 | 21,600 | 19.6 | 15.2 | 14.7 | 7 | 0.60 |
| 0, 0, 20, 40, 40 | 26.0 | 19,191 | 20.5 | 15.8 | 14.5 | 7 | 0.66 |
| 5, 15, 25, 30, 25, no squeeze whisper | 24.2 | 18,695 | 21.7 | 14.6 | 15.4 | 7 | 0.68 |

- **Making good sources rarer takes WHISPER from about 40% to 26-29%**, under P4's
  30% ceiling, and adds a seventh contender. WHISPER still leads in every row.
- **The exact weights matter little.** Anything that makes Rock Solid and Credible
  rarer lands at 28-29%; even with no Rock Solid at all it is 28.1%. Most of the gain
  is from not hearing a good source every round, not from removing one.
- **Unlike lower odds, the names stay true.** A Rock Solid whisper is still right 85%
  of the time; it is just heard less, so WHISPER's trust in the labels is correct
  here.
- **With no squeeze whisper too**, 24.2%, close to TREND's 21.7%.
- **The owner chose 15/15/25/25/20 (D238)**, a smaller step. Over 4,000 seeds it
  is 35.5%, against 38.2% evenly: 2.7 points, less than the 1,000-seed run's 7.4.
  WHISPER still leads and is over the 30% ceiling.

### Other things the design leaves to S9 or to after first play

These are not numbers to sweep but features to add or not, each waiting on play:

| # | What | Where it is written | What would decide it |
|---|---|---|---|
| 6 | **Market news amounts.** At D209 no shipped market news moved a price; six lines now do, by 5 to 20 dollars (D301 measured the effect as small). More lines with amounts would put event noise back into prices | `src/data/news/market.tres` | The owner's writing. Re-run section 1 when lines with amounts are added: the event noise was worth about two points to LOWPE before D209 |
| 7 | **The VALUE cohort.** D170 named it the second lever after the clamp. With TREND leading it is no longer the problem | `src/data/traders/` | Only if LOWPE leads again |
| — | **Dividend smoothing**: boards holding a dividend flat through a bad year | design §3.10a, "considered and left out" | Whether a dividend cut reads as too sudden in play |
| — | **A capped short for players** | §14 q10 | Whether players ask to bet against a company directly |
| — | **A cheap/expensive marker** on the board | §14 q9 | Whether reading P/E proves too hard in play |
| — | **A "flatten groups" toggle** on the Exchange | §14 q12 | Whether players ask for it |
| — | **Pace**: four tabs in a party game | §12.2, §13.2 risk 2 | Manual section AD2, sheet line **i** |
| — | **Shared and personal whispers** in multiplayer | §14 | Built: one shared and one personal whisper a round (D245, D248) |

Key personnel, prices within the year and NPC thoughts are separate tasks (§14,
"Still open") and are not part of this agenda.

---

## 3. Decided by the owner

**Decided on 2026-11-27 ([D235](decisions.md)):** P4's half-point miss stands; the
flag stays at 10%; the income slope stays at 1; long matches are not flattened (the
longer the match, the more the best reader is rewarded). Levers 1 to 4 need nothing
further.

1. **Whispers (lever 5). Decided 2026-11-28 ([D238](decisions.md)):** sources
   heard 15/15/25/25/20. Reading the whispers now wins 35.5% of ten-year matches
   (4,000 seeds), from 38.2%. The owner has said a perfect whisper reader doing
   well is acceptable; further steps are in lever 5's tables. Retuned since:
   D253 (odds 65/40/30/20/10, sources 5/10/25/30/30) and D304 (reputation).
2. **Play reports.** Still open after S9: section AD of manual-testing.md. Sheet
   line **k** is about whispers. A report that a lever reads badly on screen is a
   reason to reopen it here.

## Rounds

| Date | What changed | Decision | Baseline after |
|---|---|---|---|
| 2026-11-23 | S9 opened on `5835de9`: baseline `LOWPE` 27.7% (identical to D172); four levers added to the tool | D232 (tool only) | superseded the same week |
| 2026-11-27 | Rebased onto `29ab7a9` (market news, meme-stock squeeze, squeeze of no fixed length). Every figure re-measured; the first round's sweeps are void | — | `TREND` 31.1%, P4 fails |
| 2026-11-27 | The squeeze from 5% to 4% a point. The sweeps in §2 were measured at 5% and are not re-run | D233 | §1: `TREND` 30.5%, P4 fails by 0.5 |
| 2026-11-27 | The owner kept P4's miss, the flag, the income slope and long matches as they are. WHISPER added to the tool and measured (lever 5) | D234, D235 | §1, unchanged |
| 2026-11-27 | Whisper levers added to the tool and swept (lever 5) | D236 (tool only) | §1, unchanged |
| 2026-11-27 | Source weights added to the tool and swept (lever 5) | D237 (tool only) | §1, unchanged |
| 2026-11-28 | Whisper sources heard 15/15/25/25/20 instead of evenly | D238 | §1 unchanged (`TREND` 30.5%); WHISPER 35.5% |
| 2026-11-28 | Two last source weightings checked at 4,000 seeds, both within noise. **S9 closed** | — | as above |
| 2026-11-29 | A squeeze chance by short percent added to the tool and measured (lever 0) | D271 (tool only) | `TREND` 29.6% on `d8bb548`, P4 holds |
| 2026-11-29 | The squeeze chance from a flat 25% to 20% at 10% shorted rising to 50% at 75% | D272 | `TREND` 29.1%, P4 holds by 0.9 |
| 2026-11-29 | Whisper odds and source weights retuned after D249 (Option A of an eight-run sweep) | D253 | WHISPER 45.0% to 30.1%; `TREND` 19.2%, `LOWPE` 16.3% |
| 2026-11-29 | Trading on margin modelled in the tool and measured, phase M0 ("Trading on margin, phase M0" below) | D266 (tool only) | unchanged; TREND borrowing alone 28.8% against 29.1% (after D272) |
| 2026-12-02 | Whisper sources earn their word (falls fast, climbs slowly; odds and weights follow the word) | D304 | WHISPER 31.4% to 28.6%; P4 holds |
| 2026-12-06 | A whisper never tells holds ("Whispers never say holds" below) | D364 | WHISPER 29.6% to 24.9%; P4 holds |

## Whisper retune after D249 (2026-11-29, D253)

D249 (whispers about value) lifted WHISPER from about 37% to 45.0% and was never
rebalanced. Eight runs, 4,000 ten-year seeds, the default ten strategies plus
WHISPER (odds are the true chance, Rock Solid to Gossip; "as now" is
85,60,40,30,20 and 15,15,25,25,20):

| Run | Odds | Weights | WHISPER |
|---|---|---|---|
| s1 | as now | 5,10,25,30,30 | 39.9% |
| s2 | as now | 0,10,20,35,35 | 37.4% |
| s3 | 75,50,35,25,15 | as now | 39.4% |
| s4 | 65,40,30,20,10 | as now | 32.8% |
| s5 | 75,50,35,25,15 | 5,10,25,30,30 | 34.5% |
| s6 | 65,40,30,20,10 | 10,15,25,25,25 | 31.7% |
| s7 | 55,35,25,20,10 | as now | 30.3% |
| s8 | 65,40,30,20,10 | 5,10,25,30,30 | 29.8% |

**Shipped: s8 with Rock Solid never two bands off** (`--whisper-near=35,35,35,35,30`):
WHISPER 30.1% (base on the same code 45.0%), `TREND` 19.2%, `LOWPE` 16.3%, 6 of 11
strategies winning at least 4%, `RANDOM` to the leader 0.59.

## Whispers never say holds (2026-12-06, D364)

4,000 ten-year seeds, the default ten strategies plus WHISPER, main at `bfea136`
against the same code with D364's change to `WhisperRules.distort`:

| Run | WHISPER | `TREND` | `LOWPE` | Winning 4%+ | RANDOM/leader |
|---|---|---|---|---|---|
| Before | 29.6% | 18.7% | 17.9% | 6 of 11 | 0.62 |
| **After** | **24.9%** | 20.2% | 18.9% | 6 of 11 | 0.72 |

A whisper about a subject that ends the year flat is now always wrong, so
following whispers wins less often. WHISPER still leads; P4 holds with more
room. Splits, bankruptcies, squeezes and the bull-year rate did not move.

## Trading on margin, phase M0 (2026-11-29, D266)

The balance tool's own model of the accepted margin rules (margin-trading-study.md
§5 (b) and §11 M0; development.md lists the options): leverage 1.5, interest 8% a year,
a call below 30% of holdings at year end, a call not cleared sold for at the next
year's start back to 40%, and a player at 0 equity or below wiped out. The game had no
margin account yet when this was measured (built since, M1-M5). 4,000 seeds a row, the default ten strategies, flow from the desk
and the players. The rows in each table were run on the same code, so they compare
with each other.

**Ten years, after D272** (the squeeze chance by short interest)

| Run | Who borrows | Leader | TREND | LOWPE | FOLLOW | RANDOM | BOND | Borrowers wiped out |
|---|---|---|---|---|---|---|---|---|
| base | nobody | `TREND` 29.1% | 29.1 | 21.3 | 16.0 | 10.1 | 2.8 | — |
| trend | `TREND` | `TREND` 28.8% | 28.8 | 21.9 | 15.0 | 9.7 | 3.9 | 0.1% |
| random | `RANDOM` | `TREND` 27.9% | 27.9 | 21.4 | 15.9 | 10.1 | 3.5 | 0.4% |
| all | everyone | `TREND` **31.2%**, P4 fails | 31.2 | 19.0 | 11.8 | 9.7 | 4.8 | 2.4% (FOLLOW 18.1%) |

The same four runs just before D272 gave 29.6, 29.2, 28.3 and 31.1: D272 moved the
baseline and left every difference within the noise.

**25 years, before D272**

| Run | Who borrows | Leader | TREND | LOWPE | FOLLOW | Borrowers wiped out |
|---|---|---|---|---|---|---|
| base | nobody | `LOWPE` 41.8% | 30.7 | 41.8 | 17.6 | — |
| trend | `TREND` | `LOWPE` 40.1% | 33.0 | 40.1 | 16.0 | 0.2% |
| all | everyone | `TREND` 41.2% | 41.2 | 34.3 | 9.4 | 12.1% (HOLD 79.8%, FOLLOW 32.9%) |

**What it says.**

- **The M0 gate passes.** The leading reader borrowing alone wins 28.8% against
  29.1% without borrowing, within the noise (about ±0.7 points at 4,000 seeds). 8% is
  the rate at which 1.5x gives the leader nothing, as the 1,000-seed probe found
  (29.1% against 29.0%).
- **Borrowing does not help the player who reads nothing.** RANDOM borrowing alone
  stays at 10.1%, and its median falls from 12,650 to 8,205: more often ruined,
  occasionally lucky.
- **When everyone borrows, TREND gains 2.1 points and P4 fails, at 31.2%.** Every
  strategy's median falls (TREND 21,784 to 18,701, FOLLOW 10,944 to 2,751), so those
  who borrow worst drop out of contention and the best reader inherits their wins.
  That is a field of ten identical borrowers, which no real match is; it is recorded,
  not acted on.
- **The bond bought on margin loses**: 10,503 against 13,426. The rate above the
  bond's 3% yield holds (study §5 (b) rule 11).
- **Calls are rare for a player who trades.** A borrowing strategy re-borrows to 1.5x
  every year, which always clears a call, so only HOLD, which never trades after year
  1, is ever sold for (0.33 forced sales a match at ten years). At 25 years HOLD on
  margin is wiped out in 79.8% of matches: interest compounding for 24 years on a debt
  it never repays. A player who borrows and walks away loses everything, slowly.

## Source reputation (2026-12-02, D304)

4,000 ten-year seeds, the default ten strategies plus WHISPER:

| Run | WHISPER | `TREND` | `LOWPE` | Winning 4%+ | RANDOM/leader |
|---|---|---|---|---|---|
| `--reputation=off` | 31.4% | 18.0% | 16.8% | 6 of 11 | 0.56 |
| On, as shipped | 28.6% | 18.9% | 16.9% | 6 of 11 | 0.60 |
| `--rep-heard=person` | 28.4% | 19.2% | 16.9% | 6 of 11 | 0.60 |

Measured on main as of D301, where the game before this change scores WHISPER 31.4% (D253 measured 30.1% before D254-D301). Hearing a source by its word or its starting word is within noise here. Balance matches have eleven
players, so the record hears twelve whispers a year; a smaller game moves words
more slowly. Levers: `--reputation`, `--rep-climb`, `--rep-drop`, `--rep-heard`.


## The investor crowd, "the Street" — a study (2026-12-06, not adopted)

**Nothing here is a game number.** The game has no crowd and the flow gain is
still `PriceIdentity.FLOW_GAIN` = 0.55. These are the balance tool's own levers
(`tools/balance/lever_crowd.gd`, `--crowd*`, `--flow-gain`), added to measure
whether a crowd of investors beyond the NPC desk can drive prices without
breaking P4.

**The crowd.** One cohort per desk strategy, as a pool of money rather than a
list of agents (the price reads only net shares traded). Each cohort holds its
strategy's top 4 companies weighted by rank, keeps 20% off-strategy (half in
the index, half in a neighbor strategy's picks), moves half of the way to its
target each year, and 10% of the crowd's money is handed out again each year by
last year's return rank. No random draws. It trades after the desk, and its
trades are next year's flow. It does not count in short interest.

**`--flow-gain`** multiplies every recorded net share before the year prices
it, which is the same as scaling `FLOW_GAIN`, which has no seam.

### How often the flow cap is full today

Company-years where flow sits on the ±5% cap. 1,000 seeds, published values.

| Flow from | 10 years | 25 years |
|---|---|---|
| The desk only (`--flow=desk`) | 25.0% capped; 44.8% have any trading | 33.8% capped |
| The desk and the tool's 10 players | 45.0% capped; 90.3% have any trading | 57.8% capped |

When the desk trades a company at all, the cap is full more often than not:
three traders of one strategy put about 10,800 into one target. The tool's
players rebalance everything every year, so the second row overstates real
players.

### The sweep, 10 years

| Run | Seeds | Leader | LOWPE | FOLLOW | Contenders | Capped | Mean fill | Crowd's share of flow |
|---|---|---|---|---|---|---|---|---|
| Published | 2,000 | TREND 28.1 | 23.4 | 16.2 | 6 | 45.0% | 63.7% | — |
| Gain ×0.3, no crowd | 2,000 | TREND 27.4 | 22.4 | 15.3 | 7 | 25.5% | 41.9% | — |
| Crowd 3× desk, gain ×0.3 | 2,000 | TREND 27.6 | 23.2 | 15.1 | 7 | 35.9% | 53.6% | 47.6% |
| **Crowd 6× desk, gain ×0.15** | 2,000 | **TREND 26.4** | 23.0 | 15.1 | 7 | 31.1% | 48.5% | 65.3% |

At 400 seeds, also P4-safe (24.5-30.0): crowd 3× at gain ×1 and ×0.5; with no
hedge; with a full move each year; with no fashion; and desk-like cohorts (one
pick, no hedge, full move, no fashion).

**Desk and crowd only** (`--flow=desk`, 400 seeds): the crowd spreads flow from
44.7% of company-years to about 88%. The cap fills in 29-38% instead of 25%,
now where many investors agree, not where three desk traders piled in.

### 25 years, 400 seeds

| Run | Leader | Capped |
|---|---|---|
| Published | LOWPE 49.5 | 57.9% |
| Gain ×0.5 / ×0.25 | LOWPE 42.3 / 44.0 | 46.6% / 36.2% |
| Crowd 3× gain ×0.5 / ×0.3 | LOWPE 46.3 / 43.3 | 60.3% / 51.1% |
| Crowd 6× gain ×0.15 | LOWPE 43.8 | 46.8% |

The crowd does not make long matches worse, and does not fix them: the
long-match failure is mostly not flow.

### Reading

- **The crowd is balance-neutral at 10 years.** Every setting is within about
  two points of the published market (about ±1 point of noise at 2,000 seeds).
- **No feedback runaway.** MOMENTUM wins 4.8-6.0% in every run; nothing climbs.
- **Fashion is weak at 10%.** Cohort money ends between 8% (SHORT) and 17%
  (VALUE) of the crowd. A visible fashion needs a larger switch, which was not
  swept.
- **Crowd 6× with gain ×0.15 is the gain scaled by money in the market.** The
  desk is 1/7 of a market with a 6× crowd, and ×0.15 is about 1/7. The whole
  market agreeing pushes about as hard as the desk alone does today, and one
  player's dollar pushes about a seventh as hard as it does today. It is the
  setting the study recommends.

Measured in round 2 below: the pump, fashion above 10%, crowd shorts and the
wire. Not measured: any screen.

### Round 2: a larger cap, a pump, fashion, crowd shorts, wire size

10 years, 1,000 seeds each (about ±1.4 points of noise). "Crowd" is 6× the
desk at gain ×0.15. Published at 2,000 seeds: TREND 28.1%.

**A larger flow cap fails P4, with or without the crowd.**

| Cap | No crowd: leader | With crowd: leader |
|---|---|---|
| 5% (published) | TREND 28.1 | TREND 26.4 |
| 7% | LOWPE 32.7 | LOWPE 30.3 |
| 10% | LOWPE 46.1 | LOWPE 38.5 |
| 15% | LOWPE 61.8 | LOWPE 51.3 |
| 20% | LOWPE 65.8 | LOWPE 56.8 |

- At 7% with gain ×0.3: LOWPE 30.8.
- At 10% with gain ×0.08, where the cap fills in only 17% of company-years:
  LOWPE 34.4. So the size of the push that is allowed matters, not how often
  the cap fills.
- This is design §2.4's finding again (18% gave 61.3%). VALUE money, desk and
  crowd alike, buys what LOWPE holds, and a larger push pays LOWPE. The crowd
  softens it, because its other cohorts push elsewhere, but not enough.
- **About 5% is the ceiling** for how far investors can move a price in this
  market, unless what VALUE money amplifies is weakened first.

**The pump is worth about 4 points today and under 1 with the crowd.** PUMP
plays as TREND, then puts everything into one company in the last window. It
is an eleventh player, so these runs are not comparable with the ten-player
ones.

| Run | PUMP wins | PUMP median |
|---|---|---|
| 5% cap, own trades priced | 25.4% | 22,771 |
| 5% cap, own trades never priced | 21.6% | 21,667 |
| With crowd, priced | 23.2% | 20,329 |
| With crowd, never priced | 22.6% | 19,999 |
| 20% cap, priced / not | 6.0% / 5.1% | 35,321 / 31,161 |

- Most of PUMP's wins are the luck of one concentrated bet (21.6% with no
  pump at all).
- Its own buying adds 3.8 points and 5% of median today. With the crowd and
  the gain at ×0.15, that falls to 0.6 points and 2%. At a 20% cap it adds
  13% of median.

**Fashion is weak at any switch tried.**

| Switch | Leader | Cohort money at the end |
|---|---|---|
| 10% | TREND 26.4 | 8-17% |
| 25% | TREND 25.4 | 9-16% |
| 50% | TREND 23.7 | 10-15% |

Money is handed out by last year's rank, and ranks reshuffle every year, so a
cohort never stays in fashion. A visible fashion needs a longer memory, such as
a three-year return. That is not built.

**Crowd shorts fail P4.** With the SHORT cohort counted in short interest:

- TREND wins 36.8%.
- A company is flagged in 87% of years, against 34%.
- There are 2.8 squeezes a match, against 0.9.

The cohort is short about 40% of a company's shares. It would have to be much
smaller, or the flag threshold much higher, before it could count.

**Wire size.** The crowd's books are 1,484 bytes in a snapshot: 8 cohorts ×
(cash, last worth, one share count per board row), in Godot's Variant encoding.
Today's StalkleHeads snapshot is 2.5-6.6 KB plus about 1.6 KB of rows (D178),
so this adds about 20%. The year record needs only the crowd's net shares,
which already travel in `net_shares_priced`, plus 8 money shares if the
screens show fashion: about 100 bytes a year.

### Round 3: fashion with a longer memory

`--crowd-memory=N`: fashion ranks cohorts by their return over the last N
years, compounded, measured before fashion moves money, so a transfer never
counts as a gain. Crowd 6× at gain ×0.15. 10 years at 1,000 seeds; 25 years at
400.

The report now measures fashion per match, not money averaged across matches:
the largest and smallest cohort's share of the crowd's money, averaged over
years 3 onward (an even split is 12.5%), and which cohort held the most for the
most years.

| Memory | Switch | Largest | Smallest | Most often largest | Leader |
|---|---|---|---|---|---|
| 1 year | 10% | 17.5% | 7.9% | VALUE 39% | TREND 25.4 |
| 1 year | 25% | 18.2% | 7.1% | VALUE 41% | TREND 25.4 |
| 3 years | 10% | 18.2% | 7.2% | VALUE 36% | TREND 26.1 |
| 3 years | 25% | 19.5% | 5.9% | VALUE 37% | TREND 25.4 |
| 3 years | 50% | 20.6% | 4.5% | VALUE 37% | TREND 23.9 |
| 5 years | 25% | 20.0% | 5.4% | VALUE 33% | TREND 25.3 |
| 25 yrs: 1 year | 10% | 21.0% | 6.7% | VALUE 82% | LOWPE 43.8 |
| 25 yrs: 3 years | 25% | 21.4% | 5.3% | VALUE 84% | LOWPE 44.5 |

- **A three-year memory helps a little.** The largest cohort goes from 17.5%
  to 19.5-20.6%.
- **Balance is unaffected.** P4 holds at every setting, at 23.9-26.1%.
- **Fashion is real within a match.** One cohort leads for most of it. VALUE is
  most often in fashion, and almost always at 25 years.
- **Why it stays small: the handout itself caps it.** Money is handed out by
  rank, 8:7:...:1, so the best cohort gets 22% of each handout and the worst
  2.8%. If one cohort stayed best forever, its share would settle at 22%: that
  is the ceiling, whatever the memory or switch.
- **A visible fashion needs a steeper handout,** such as weights by rank
  squared, or money in proportion to return. Not tried.

### Round 4: a steeper fashion handout

`--crowd-handout`: how each year's pool is shared out by place, best first.

| Handout | Weights | Best group's share of a handout |
|---|---|---|
| `rank` (as before) | 8:7:...:1 | 22% |
| `rank2` | squares | 31% |
| `rank3` | cubes | 40% |
| `return` | each group's 3-year growth minus the worst group's | varies |

All runs: crowd 6×, gain ×0.15, a 3-year memory. 10 years at 1,000 seeds;
25 years at 400.

| Handout | Switch | Largest | Smallest | Leader | MOMENTUM |
|---|---|---|---|---|---|
| rank (round 3) | 25% | 19.5% | 5.9% | TREND 25.4 | — |
| rank (round 3) | 50% | 20.6% | 4.5% | TREND 23.9 | — |
| rank2 | 25% | 23.6% | 4.3% | TREND 24.5 | 7.1% |
| rank2 | 50% | 26.6% | 2.3% | TREND 26.1 | 5.7% |
| rank3 | 25% | 26.9% | 3.6% | TREND 26.8 | 6.3% |
| **rank3** | **50%** | **31.5%** | **1.6%** | **TREND 25.3** | 5.4% |
| return | 25% | 21.6% | 4.6% | TREND 25.3 | 6.4% |
| return | 50% | 23.9% | 2.6% | TREND 25.4 | 6.3% |
| 25 yrs: rank3 | 50% | 32.4% | 1.4% | LOWPE 49.8 | 1.3% |
| 25 yrs: return | 50% | 26.0% | 2.5% | LOWPE 49.5 | 0.5% |

- **Rank cubed at 50% is a visible fashion.** On average one group holds a
  third of the crowd's money, 2.5 times an even share, and the smallest is
  nearly empty.
- **The fashionable group varies.** VALUE is in fashion in about 40% of
  10-year matches; INCOME, GROWTH, SHORT and MOMENTUM share most of the rest.
- **10-year balance is unaffected.** P4 holds in every run, at 24.5-26.8%.
  MOMENTUM does not climb.
- **25 years gives back the crowd's small gain.** LOWPE leads at 49.5-49.8%,
  against 43.8-44.5% with the round-3 fashion. That is today's game's 49.5%
  without any crowd. At 25 years VALUE is in fashion in 84-85% of matches, so
  more of the crowd's money backs what LOWPE holds. This is within reach of
  400-seed noise (about ±2.5 points), but the direction fits the cause.
- **`return` is weaker than `rank2`.** The groups' 3-year returns are close
  together, so shares by return come out nearly even.

## Price impact — a study (2026-12-09, not adopted)

**Dropped by the owner on 2026-12-09.** It taxes every player, the richest
most, without changing how prices move or what a pump can do, which were the
reasons to look at it. The lever stays in the tool so the result can be
re-measured.

**Nothing here is a game rule.** The game trades every order at the posted
price, whatever its size. These are the balance tool's own levers
(`tools/balance/lever_impact.gd`, `--impact`, `--impact-limit`,
`--net-trades`), on the current game: the NPC desk, the 5% flow cap, no
crowd.

**Why it was studied.** A purchase moves next year's price through flow, which
is capped at 5% of fair value. In a real match (seed 0, pgenron at 100 at the
end of year 5, 1,000 shares, no desk trading), 10,000 shares took the next
price from 123 to 129, and about 112 shares would have done the same.
Anything past the cap moves nothing, and big orders cost nothing extra per
share. Price impact makes size cost money instead.

**The rule studied.** The q-th share one trader trades of one company in one
window moves its price against that trader by `2 × S × q / shares
outstanding`, at most `L` (0.5). Over a whole order the average is
`S × fraction traded`: at S = 0.10, trading 10% of a company costs about 1%
above the posted price. Buys pay more, sells get less, and the difference goes
to nobody. Counted per trader, so one trader's size never changes another's
price. The bond and the index trade at the posted price. The players and the
desk both pay it.

With impact, the tool's players trade only the difference between what they
hold and what they want. Without it, the tool sells everything and buys it back
every year, which would pay for size nobody needed. Trading the difference
alone changes no result: `--net-trades` gives exactly the published match
(`test_balance_smoke.gd`).

**What it costs, real numbers.** pgenron at 100, 1,000 shares:

| Strength | 112 shares (fills the cap) | 10,000 shares |
|---|---|---|
| 0.05 | +63 (0.6%) | +375,000 (38%) |
| 0.10 | +126 (1.1%) | +437,500 (44%) |
| 0.20 | +251 (2.2%) | +468,750 (47%) |

Most of the 10,000-share cost is the 0.5 limit: past 2,500 shares at 0.10,
every share costs 150.

### The sweep, 10 years, 1,000 seeds

Seeds 0-999, about ±1.4 points of noise. The baseline is the published game
on today's content; news added since round 2 moved it from TREND 28.1 at 2,000
seeds.

| Strength | Leader | LOWPE | FOLLOW | INCOME | BOND | Contenders | Players' extra on value traded | Orders over 1% extra | Desk's extra | Capped |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 (published) | TREND 27.5 | 22.3 | 16.2 | 9.9 | 1.9 | 6 | — | — | — | 45.0% |
| 0.02 | TREND 26.5 | 21.3 | 15.1 | 10.9 | 2.8 | 7 | 0.48% | 2.7% | 0.54% | 44.9% |
| 0.05 | TREND 27.0 | 19.7 | 13.4 | 12.2 | 3.4 | 7 | 0.87% | 7.3% | 1.03% | 44.7% |
| 0.10 | TREND 28.9 | 16.5 | 12.6 | 13.0 | 4.0 | 8 | 1.32% | 15.0% | 1.60% | 44.4% |
| 0.20 | TREND 29.1 | 12.4 | 9.4 | 16.7 | 6.2 | 8 | 1.97% | 32.2% | 2.43% | 43.8% |
| 0.50 | TREND 24.0 | 5.5 | 7.0 | 21.0 | 16.2 | 8 | 3.35% | 68.3% | 4.12% | 42.3% |

Median net worth at the end, three strategies:

| Strength | TREND | LOWPE | INCOME |
|---|---|---|---|
| 0 | 21,479 | 16,941 | 15,697 |
| 0.05 | 19,966 | 14,841 | 15,201 |
| 0.10 | 18,862 | 12,941 | 15,004 |
| 0.20 | 16,891 | 10,461 | 14,385 |
| 0.50 | 13,752 | 6,997 | 12,893 |

What each strategy paid over a match, against its own mean net worth, at
0.10: FOLLOW 42%, LOWPE 27%, CONTRARIAN 15%, RANDOM 15%, TREND 9%, HIGHPE 5%,
MOMENTUM 4%, INCOME 4%, HOLD 0.2%.

### 25 years, 1,000 seeds

| Strength | Leader | TREND | LOWPE | INCOME | Players' extra |
|---|---|---|---|---|---|
| 0 (published) | LOWPE 46.9 | 28.1 | 46.9 | 1.4 | — |
| 0.05 | TREND 44.8 | 44.8 | 29.5 | 9.3 | 3.41% |
| 0.10 | TREND 46.3 | 46.3 | 18.0 | 15.1 | 3.66% |
| 0.20 | TREND 37.1 | 37.1 | 10.2 | 23.8 | 4.03% |

### The pump with impact

PUMP is an eleventh player (plays as TREND, everything into one company in the
last window), so these are not comparable with the ten-player runs. "Own flow"
is the difference between its own trades priced and never priced, on the same
seeds.

| Strength | PUMP wins, priced | Never priced | Own flow worth |
|---|---|---|---|
| 0 | 22.5% | 22.3% | +0.2 points |
| 0.10 | 23.4% | 20.8% | +2.6 points |
| 0.20 | 22.4% | 20.1% | +2.3 points |

Round 2 measured +3.8 points at 0 on the content of that day. On today's
content it is +0.2. Every figure here is within about 1-3 points of noise:
the pump is small with or without impact.

### Reading

- **P4 holds at every strength at 10 years**, 24.0-29.1%. Impact moves wins
  from concentrated, high-turnover strategies (LOWPE, FOLLOW, CONTRARIAN) to
  ones that trade little (INCOME, BOND). More strategies reach 5% of wins: 8 at
  0.10 against 6 today.
- **It costs everybody, and the biggest players most.** At 0.10 the median
  TREND player ends 12% poorer and the median LOWPE player 24% poorer. The
  cost grows with wealth: a player worth 100,000 trading a 1,000-share
  company at 30 is trading three times its shares.
- **The cost is overstated for real players.** The tool's players rebalance to
  equal weights every year. A real player who buys and holds pays it once.
- **0.50 is too strong.** BOND, which holds the bond and never trades, wins
  16.2%; two-thirds of all orders pay more than 1%.
- **It does not change how prices move.** The desk pays 1.6% at 0.10 and still
  fills the cap almost as often (44.4% against 45.0%): impact taxes trading,
  it does not shrink it much.
- **It does not change pumping.** A cap-filling pump costs 1% extra at 0.10,
  and it was already worth little. What impact removes is the free
  over-spending: 10,000 shares of pgenron cost 437,500 more instead of
  nothing.
- **25 years:** LOWPE's lead goes, and TREND takes it at 44.8-46.3%, or 37.1%
  at 0.20. Impact does not fix the long match.

**Not studied:** whether one player's size raises the price another pays in
the same window (it does not here), and how splitting an order would be
stopped in the game (here, size is counted for the whole window). Both are
design questions, and both would show on the trade screen.

## Market news coverage — does part-written content skew the balance runs? (2026-12-09)

**The question.** Market news (D209) is the written news that adds or takes
dollars from a company's or an industry's price; one line is drawn a year. The
content is being written company by company, so on this day six companies had
a full set and most had none. Every balance run plays the shipped content. Does
that skew the results, and should the tool ignore market news or assume it
even?

**The skew is real.** 78 market news lines. Over 300 ten-year matches, desk
only:

| Companies | Lines each | Hit in | Net dollars per match |
|---|---|---|---|
| ginkgo_pals, farmsplus, chichen, boobtube, electro_moto, easy-breezy-air | 9 | 13-18% of years | +2.7 to +8.7 |
| submissives, pillows, seed_genes, meowly, videochrome | 0-1, plus industry lines | 2-7% | -0.8 to +4.8 |
| pgenron, springfield, stryker, landlords, mafia, teamsters, monorail | none, plus industry lines | 0-1.2% | -0.8 to +0.6 |

**The lever.** `--market-news=shipped|none|even` (`Levers.market_news`,
`BalanceMatch._news_with`). `even` gives every company the same five lines and
nothing else: bear crash -10, bear down -5, flat +5, bull up +10, bull surge
+15, the base amounts the finished content is planned to have. No stories, no
industry lines. Squeezes are not market news lines and are untouched. With
`even`, a line moves a price in 98.9% of years and each company is hit in
5.1-6.0% of them.

### Results, 1,000 seeds (about ±1.4 points of noise)

| Market news | 10 years: leader | LOWPE | FOLLOW | INCOME | Bankruptcies | Squeezes | 25 years: leader | TREND | LOWPE |
|---|---|---|---|---|---|---|---|---|---|
| Shipped | TREND 27.5 | 22.3 | 16.2 | 9.9 | 0.26 | 0.86 | LOWPE 46.9 | 28.1 | 46.9 |
| Even | TREND 28.3 | 23.2 | 15.1 | 9.9 | 0.25 | 0.99 | LOWPE 48.6 | 25.8 | 48.6 |
| None | **TREND 32.7** | 19.9 | 14.9 | 9.5 | 0.15 | 0.60 | TREND 36.4 | 36.4 | 34.8 |

The pump with even news (PUMP as an eleventh player): 25.8% with its own
trades priced, 23.2% never priced, so +2.6 points. That figure has been +3.8
(the content of 2026-12-06), +0.2 (2026-12-09 shipped) and +2.6 (even): it is
small and it moves with the content.

### Reading

- **The skew does not matter.** Shipped and even agree within noise at 10 and
  25 years, strategy by strategy. Results measured on the part-written content
  stand.
- **Ignoring market news would be wrong.** With none, TREND wins 32.7% and P4
  fails; at 25 years the leader changes. Market news is part of what keeps the
  market balanced. A likely reason, not tested: a line arrives whatever the
  company's earnings did, which blunts the strategy that reads earnings
  growth. `none` also changes the
  random draws, so it plays different matches, but 5 points is well past
  noise.
- **News causes bankruptcies and feeds squeezes.** 0.26 bankruptcies a match
  with it, 0.15 without.
- **For future studies, use `--market-news=even`** until the content is
  finished: it is the nearest thing to the finished game, and it does not move
  when a batch of news is written. Fine measurements (the pump) should be
  compared only on the same news.
- **Assumed:** five base lines a company. The six finished companies have nine
  each (four more that any year can draw, +10, +5, -5 and -10 or close to it).
  Not measured with nine.

## Market-wide swings — a study (2026-12-09; the walk adopted by D387)

**Why.** Companies move almost independently: in a typical year 62.6% of the
ones that moved went the same way, where coin flips would give about 59%. The
game announces a bull or bear year, but the board does not show one. This
study asks whether a market-wide swing can be added without breaking the
balance target or handing players a way to time the market. It is a
balance-tool study only; the game had none of these levers. The walk was
later adopted as the market tide (D387, `ValuationRules.TIDE_SWING`,
`TIDE_LIMIT`).

**The levers** (`tools/balance/levers.gd`, options in
[development.md](development.md)):

- **A tide** (`--tide=N`): one figure for the whole market, added to the
  industry performance every company is valued on. 15 points is 0.9 turns of
  multiple, about 7% of a price. Each year it moves by a roll of ±N from its
  own generator.
  - *Walk* (`--tide-keep=1`): a year's move stays. Next year cannot be read
    from this one.
  - *Cycle* (`--tide-keep=0.4`) and *fresh each year* (`--tide-keep=0`): the
    tide falls back toward 0, so a high market is likelier to fall.
- **A stronger sentiment** (`--sentiment-gain=F`): last year's market move
  carried into this year's prices F times as strongly.
- **Two market timers** to test for an exploit: `DIPPER` holds the index
  after a down year and the bond after an up year; `RIDER` the opposite.

**Results.** 1,000 matches (seeds 0-999), 10 years, even market news. "Same
way" is the share of moving companies on the larger side in a typical year;
"broad years" is the share of years where three-quarters or more moved
together. The timers' columns come from a second run with both added: win
share, then median net worth (the bond's is 13,426).

| Variant | Leader | Bond wins | Bull years | Bankruptcies a match | Same way | Broad years | Mean index move | DIPPER | RIDER |
|---|---|---|---|---|---|---|---|---|---|
| published | TREND 28.3% | 1.7% | 57.4% | 0.25 | 62.6% | 11.6% | 10.2% | 0.2% / 12,436 | 1.9% / 15,438 |
| walk ±25 | TREND 26.6% | 3.2% | 56.3% | 0.32 | 64.6% | 18.0% | 12.2% | 0.2% / 12,202 | 3.9% / 15,589 |
| walk ±50 | LOWPE 24.7% | 4.7% | 54.3% | 0.45 | 69.4% | 34.5% | 17.3% | 0.7% / 12,060 | 2.7% / 15,277 |
| walk ±80 | LOWPE 24.5% | 7.7% | 53.3% | 0.61 | 74.1% | 48.6% | 24.1% | 2.2% / 12,151 | 6.4% / 15,574 |
| cycle ±50 | LOWPE 25.0% | 2.7% | 53.9% | 0.36 | 70.3% | 37.5% | 18.0% | 2.9% / 14,226 | 2.1% / 13,050 |
| cycle ±80 | LOWPE 26.9% | 4.3% | 52.7% | 0.48 | 76.0% | 55.0% | 27.1% | 8.2% / 16,157 | 2.3% / 11,236 |
| fresh ±50 | LOWPE 27.7% | 2.7% | 54.2% | 0.37 | 71.3% | 41.1% | 19.1% | 6.8% / 15,966 | 1.4% / 11,474 |
| sentiment ×4 | TREND 26.9% | 2.4% | 57.3% | 0.27 | 65.3% | 20.9% | 13.0% | 0.0% / 10,803 | 4.1% / 17,869 |
| sentiment ×8 | LOWPE 24.2% | 3.5% | 55.8% | 0.38 | 70.4% | 37.4% | 19.2% | 0.0% / 8,663 | 14.8% / 22,402 |

The walk limits were 60, 120 and 160 for ±25, ±50 and ±80; the cycle and
fresh runs used the same limits as the walk of their size.

**What it shows.**

- The balance target holds in every variant (leader under 30%).
- A walk makes the market move together without a way to time it. At ±50,
  broad years go from 11.6% to 34.5%, and neither timer gains: DIPPER's
  median stays under the bond's and RIDER's is unchanged.
- A cycle or a fresh roll can be timed. DIPPER's median passes the bond's
  and its wins reach 6.8-8.2%. This is the design doc's §2.2 warning,
  measured.
- A stronger sentiment can be timed the other way. At ×8 RIDER wins 14.8%
  with a median of 22,402, above every standard strategy's.
- Every variant raises bankruptcies, the walk most (0.25 to 0.45 at ±50).

**Not measured.** 25-year matches. Whether a player would feel the
difference. Any way of showing a tide on screen.

**Caution.** These runs sit on top of the index distortion found by the
market audit ([stalkleheads-market-audit.md](stalkleheads-market-audit.md),
finding 1). "Same way" and "broad years" count companies and are not
affected. The index move, bull years and both timers are.

**Status.** Not adopted as measured here; the walk was adopted later (D387).
Measured again on the game as built after D383 to D386: see "Market-wide swings, measured again" at the end of this document,
which replaces the table above.

## The DISTRESS loss (2026-12-10, adopted at 3)

`RegimeRules.DISTRESS_LOSS` is 3: a year in DISTRESS costs a company 3 dollars
of its price, as a cut to revenue ([decisions.md](decisions.md) D384). The
size was chosen by the owner from a sweep of the built rule at 0 to 4, which
is tabled in [stalkleheads-market-audit.md](stalkleheads-market-audit.md)
under "Step 2: a loss in DISTRESS". To measure another size, pass
`--distress-loss=N` to `tools/balance_report.gd` or `tools/market_audit.gd`.

**Every figure above this section was measured without the loss** and
without the index by value (D383). The baselines have not been run again;
that is step 4 of the audit's build plan. Known already: at 3, `TREND` wins
35.8% of 25-year matches on the even news set, over the 30% ceiling.

## The baseline after the three market rules (2026-12-10, D383 to D385)

The game as built with the index by value (D383), the DISTRESS loss of 3
(D384) and dividends in tenths paid on the holding (D385). **Superseded the
same day by "The baseline after growth +1" below,** which is now the figure
to compare a later change against. Section 1 and
every study above were measured before these rules and are kept as the
record of their time.

`tools/balance_report.gd --seeds=1000 --market-news=<set>` at 10 and 25
years; 1,000 seeds is about 1.4 points of noise either way. The shipped news
set is the game's; the even set is the one the studies used.

### Ten years

| Strategy | Median net, shipped news | Win share, shipped | Median net, even news | Win share, even |
|---|---|---|---|---|
| HOLD | 10,786 | 0.0% | 10,909 | 0.0% |
| LOWPE | 12,798 | 17.6% | 12,900 | 17.8% |
| HIGHPE | 13,089 | 3.9% | 12,654 | 3.4% |
| **TREND** | 21,177 | **26.3%** | 21,302 | **29.3%** |
| MOMENTUM | 14,995 | 5.8% | 15,246 | 6.5% |
| CONTRARIAN | 6,428 | 2.2% | 6,182 | 2.5% |
| INCOME | 16,601 | 16.1% | 16,332 | 13.9% |
| FOLLOW | 8,631 | 14.7% | 8,297 | 13.5% |
| RANDOM | 12,494 | 10.4% | 12,190 | 9.6% |
| BOND | 13,426 | 3.1% | 13,426 | 3.5% |

| Measure | Shipped news | Even news | Section 1 (4,000 seeds) |
|---|---|---|---|
| **P4: leading strategy** | **`TREND` 26.3%, holds** | `TREND` 29.3%, holds | `TREND` 30.5%, failed by 0.5 |
| Strategies winning at least 4% | 6 of 10 | 6 of 10 | 6 |
| P3: RANDOM's median over the leader's | 0.59 | 0.57 | 0.57 |
| Bull-year rate | 49.2% | 49.8% | 55.6% |
| Mean size of an index move | 8.7% | 8.8% | not recorded |
| Splits / bankruptcies per match | 1.67 / 1.06 | 1.66 / 1.03 | 1.69 / 0.14 |
| Short squeezes per match | 0.86 | 1.05 | 0.63 |

### Twenty-five years

P4 is scoped to ten years (section 1), so the leader here is recorded, not
judged.

| Measure | Shipped news | Even news | Before the three rules, shipped news |
|---|---|---|---|
| Leading strategy | `TREND` 36.8% | `TREND` 37.7% | `LOWPE` 46.9% |
| `LOWPE` / `INCOME` / `FOLLOW` win share | 24.9 / 13.4 / 14.5% | 25.7 / 13.0 / 13.3% | not recorded here |
| Strategies winning at least 4% | 5 of 10 | 5 of 10 | 4 |
| P3 | 0.23 | 0.20 | 0.16 |
| Bull-year rate | 47.8% | 48.5% | 62.0% |
| Splits / bankruptcies per match | 3.34 / 4.17 | 3.33 / 4.03 | not recorded / 1.01 |
| Short squeezes per match | 2.65 | 3.05 | 2.46 |

### With the index-only and penny-stock players added

`--strategies=HOLD,LOWPE,HIGHPE,TREND,MOMENTUM,CONTRARIAN,INCOME,FOLLOW,RANDOM,BOND,INDEX,PENNY,PENNY10`,
shipped news.

| Player | 10 y median | 10 y wins | 10 y p10 / p90 | 25 y median | 25 y wins |
|---|---|---|---|---|---|
| `INDEX` | 11,086 | 0.0% | 7,208 / 16,906 | 11,465 | 0.0% |
| `PENNY` (buys only at 1 to 5) | 6,586 | 14.7% | 0 / 73,767 | 0 | 4.9% |
| `PENNY10` (buys only at 1 to 10) | 9,831 | 14.1% | 0 / 69,908 | 165 | 9.2% |
| `BOND` | 13,426 | 2.4% | 13,426 / 13,426 | 20,893 | 0.7% |
| `TREND` (the leader) | 20,887 | 19.1% | 9,338 / 43,417 | 71,986 | 32.0% |

### The market itself

`tools/market_audit.gd --seeds=300 --market-news=shipped`.

| Measure | 10 years | 25 years |
|---|---|---|
| Bankruptcies per match | 1.14 | 4.17 |
| Companies alive at the end, of 18 | 16.9 | 13.8 |
| A company priced 1 to 5, the next year: failed / doubled | 26.2% / 23.9% | 22.0% / 20.1% |
| A company priced 6 to 10, the next year: failed / doubled | 1.4% / 13.5% | 1.0% / 10.4% |
| Bankruptcies from a price over 10 the year before, per match | 0.10 | 0.34 |
| Dividends paid, of what the policies owe | 98.1% | 97.8% |
| Company-years owed a dividend and paid none | 0.9% | 2.3% |
| Median dividend yield of a company owing one (the bond pays 3%) | 2.3% | 2.3% |
| Index, price alone: mean / median over the match | -2% / -6% | -11% / -27% |
| Index, price and dividends: mean / median | +17% / +13% | +30% / +15% |

### Reading

- **The ten-year balance target holds** on both news sets, where it failed
  by half a point before.
- **Penny stocks are a gamble.** A company priced 1 to 5 fails about as
  often as it doubles. The penny-only player wins about one match in seven
  and typically ends with about two thirds of its starting cash.
- **Bankruptcies happen:** about one in a ten-year match and four in a
  25-year match, with 14 of 18 companies still alive after 25 years.
- **Dividends are paid:** 98% of what is owed, against 81% before D385.
- **The index does not beat the bond.** Its holder ends a ten-year match on
  about 11,100 against the bond's 13,426. The owner judged this not an
  issue; raising growth was measured in the audit document and not adopted.
- **Long matches are less balanced than short ones, as before.** `TREND`
  wins about 37% of 25-year matches. Before the three rules `LOWPE` won 47%
  of them on the shipped news, so this is narrower than it was, and it is
  outside P4's scope. Not addressed.

## The baseline after growth +1 (2026-12-10, D386)

The game as built with every growth band a point higher (D386), on top of
D383 to D385. **This is the figure to compare a later change against.** Same
commands and seed counts as the section above.

### Ten years

| Strategy | Median net, shipped news | Win share, shipped | Median net, even news | Win share, even |
|---|---|---|---|---|
| HOLD | 11,935 | 0.0% | 11,974 | 0.0% |
| LOWPE | 14,696 | 18.3% | 14,512 | 18.2% |
| HIGHPE | 14,161 | 3.9% | 13,863 | 4.1% |
| **TREND** | 23,574 | **27.3%** | 23,681 | **28.7%** |
| MOMENTUM | 16,397 | 7.5% | 16,823 | 7.1% |
| CONTRARIAN | 7,166 | 2.0% | 6,829 | 1.7% |
| INCOME | 17,966 | 14.1% | 17,759 | 14.3% |
| FOLLOW | 9,588 | 14.8% | 9,599 | 13.6% |
| RANDOM | 14,207 | 10.1% | 13,741 | 9.4% |
| BOND | 13,426 | 2.0% | 13,426 | 2.9% |

| Measure | Shipped news | Even news | Before D386, shipped |
|---|---|---|---|
| **P4: leading strategy** | **`TREND` 27.3%, holds** | `TREND` 28.7%, holds | `TREND` 26.3% |
| Strategies winning at least 4% | 6 of 10 | 7 of 10 | 6 |
| P3: RANDOM's median over the leader's | 0.60 | 0.58 | 0.59 |
| Bull-year rate | 53.5% | 53.6% | 49.2% |
| Mean size of an index move | 8.7% | 8.8% | 8.7% |
| Splits / bankruptcies per match | 2.07 / 0.94 | 2.06 / 0.88 | 1.67 / 1.06 |
| Short squeezes per match | 0.83 | 1.00 | 0.86 |

### Twenty-five years

P4 is scoped to ten years, so the leader here is recorded, not judged.

| Measure | Shipped news | Even news | Before D386, shipped |
|---|---|---|---|
| Leading strategy | `TREND` 36.9% | `TREND` 39.3% | `TREND` 36.8% |
| `LOWPE` / `INCOME` / `FOLLOW` win share | 26.8 / 13.6 / 12.0% | 25.0 / 12.7 / 13.4% | 24.9 / 13.4 / 14.5% |
| Strategies winning at least 4% | 5 of 10 | 5 of 10 | 5 |
| P3 | 0.26 | 0.22 | 0.23 |
| Bull-year rate | 51.4% | 51.7% | 47.8% |
| Splits / bankruptcies per match | 4.40 / 3.61 | 4.33 / 3.46 | 3.34 / 4.17 |
| Short squeezes per match | 2.42 | 2.76 | 2.65 |

### With the index-only and penny-stock players added

Shipped news, thirteen strategies.

| Player | 10 y median | 10 y wins | 10 y p10 / p90 | 25 y median | 25 y wins |
|---|---|---|---|---|---|
| `INDEX` | 12,343 | 0.1% | 8,133 / 18,624 | 14,448 | 0.0% |
| `PENNY` (buys only at 1 to 5) | 10,981 | 14.0% | 0 / 66,486 | 0 | 3.6% |
| `PENNY10` (buys only at 1 to 10) | 11,116 | 15.5% | 0 / 75,632 | 3 | 8.6% |
| `BOND` | 13,426 | 2.3% | 13,426 / 13,426 | 20,893 | 0.8% |
| `TREND` (the leader) | 23,232 | 18.8% | 10,691 / 47,167 | 90,174 | 31.2% |

### The market itself

`tools/market_audit.gd --seeds=300 --market-news=shipped`.

| Measure | 10 years | 25 years |
|---|---|---|
| Bankruptcies per match | 0.97 | 3.80 |
| Companies alive at the end, of 18 | 17.0 | 14.2 |
| A company priced 1 to 5, the next year: failed / doubled | 25.8% / 24.5% | 22.8% / 20.1% |
| A company priced 6 to 10, the next year: failed / doubled | 1.1% / 14.1% | 1.3% / 11.6% |
| Bankruptcies from a price over 10 the year before, per match | 0.05 | 0.26 |
| Dividends paid, of what the policies owe | 98.2% | 97.9% |
| Median dividend yield of a company owing one (the bond pays 3%) | 2.3% | 2.3% |
| Index, price alone: mean / median over the match | +9% / +5% | +18% / -3% |
| Index, price and dividends: mean / median | +29% / +24% | +62% / +39% |

### Reading

- **The built game matches the study:** the thirteen-strategy run is
  figure for figure the `--growth-shift=1` run made before the change.
- **Bull years are 53.5% at ten years and 51.4% at 25,** inside the 50 to
  55% the owner asked for.
- **The ten-year balance target still holds** on both news sets (27.3% and
  28.7% against a 30% ceiling), a point or so nearer the ceiling than
  before on the shipped news, which is inside the noise of 1,000 seeds.
- **The index holder is still behind the bond** at both lengths.
- **Long matches:** `TREND` wins 37 to 39% of 25-year matches, as before.

## Market-wide swings, measured again (2026-12-10; the walk adopted by D387)

The study above, run again on the game as built after the index by value
(D383), the DISTRESS loss (D384), dividends in tenths (D385) and growth +1
(D386). Same nine variants, same levers and limits. 1,000 matches (seeds
0-999), 10 years, **shipped** market news (the first study used the even
set). The timers' columns come from a second run with `DIPPER` and `RIDER`
added: win share, then median net worth (the bond's is 13,426).

| Variant | Leader | Bond wins | Bull years | Bankruptcies a match | Squeezes a match | Splits a match | Same way | Broad years | Mean index move | DIPPER | RIDER |
|---|---|---|---|---|---|---|---|---|---|---|---|
| as built | TREND 29.2% | 1.9% | 53.3% | 0.93 | 0.79 | 2.03 | 62.2% | 11.1% | 8.6% | 0.3% / 12,098 | 1.4% / 14,432 |
| walk ±25 | TREND 26.4% | 2.9% | 51.9% | 1.04 | 0.85 | 2.16 | 64.4% | 18.0% | 10.5% | 0.2% / 11,971 | 1.3% / 14,405 |
| walk ±50 | TREND 25.2% | 5.0% | 50.8% | 1.22 | 0.85 | 2.54 | 69.2% | 33.6% | 15.3% | 0.1% / 11,376 | 3.0% / 14,869 |
| walk ±80 | TREND 22.6% | 6.9% | 50.3% | 1.42 | 0.91 | 3.05 | 74.0% | 48.6% | 22.0% | 0.9% / 11,381 | 5.0% / 14,798 |
| cycle ±50 | TREND 25.0% | 2.2% | 50.5% | 1.04 | 0.79 | 2.23 | 70.0% | 36.1% | 16.0% | 1.7% / 13,615 | 1.4% / 12,608 |
| cycle ±80 | TREND 24.8% | 3.7% | 50.6% | 1.23 | 0.81 | 2.51 | 75.7% | 54.1% | 24.5% | 5.6% / 15,719 | 1.6% / 10,886 |
| fresh ±50 | TREND 26.7% | 2.2% | 51.3% | 1.05 | 0.80 | 2.24 | 70.9% | 39.9% | 17.2% | 5.1% / 15,555 | 0.8% / 11,027 |
| sentiment ×4 | TREND 27.0% | 2.3% | 53.4% | 1.00 | 0.81 | 2.20 | 64.9% | 19.4% | 11.0% | 0.0% / 10,596 | 3.6% / 16,421 |
| sentiment ×8 | TREND 26.8% | 3.4% | 54.2% | 1.08 | 0.79 | 2.67 | 69.8% | 35.9% | 16.7% | 0.0% / 8,619 | 11.0% / 20,610 |

**What it shows.** The conclusions of the first study stand on the built
game.

- **The balance target holds in every variant,** and every variant lowers
  the leader.
- **A walk makes the market move together and cannot be timed.** At ±50,
  broad years go from 11.1% to 33.6%; `DIPPER` stays under the bond and
  `RIDER` is level with where it was (14,869 against 14,432).
- **A cycle or a fresh roll can be timed** by buying after a down year:
  `DIPPER`'s median passes the bond's (15,555 to 15,719 at the larger
  sizes).
- **A stronger sentiment can be timed the other way:** at ×8 `RIDER` wins
  11.0% with a median of 20,610.
- **A walk costs bull years and adds bankruptcies.** At ±50, bull years
  fall from 53.3% to 50.8% and bankruptcies rise from 0.93 to 1.22 a match;
  at ±80, to 50.3% and 1.42. Splits rise with it. Squeezes hardly move.
- **The bond wins more under a walk** (1.9% to 5.0% at ±50), because some
  matches are now bad for every stock at once.

**The "as built" row is not the baseline section's.** It reads 29.2% for
the leader where "The baseline after growth +1" reads 27.3%. The shipped
news gained 21 lines between the two runs, and 1,000 seeds is about 1.4
points of noise either way.

**Not measured.** 25-year matches. The even news set. Whether a player would
feel the difference. Any way of showing a tide on screen.

**Status.** The walk ±50 (limit 120) was adopted with one more point of
growth as the market tide (D387); the other variants were not. The tool's
`--tide*` options now override the game's tide.

### The walk at 25 years, and with more growth (2026-12-10)

The two things the table above left out. Walk ±50 (limit 120), shipped
news, 1,000 matches. "Growth +1 more" is `--growth-shift=1` on top of the
built game, which would be two points over the first-published bands. The
bond ends on 13,426 at ten years and 20,893 at 25.

| Variant | Leader | LOWPE | Bond wins | Bull years | Bankruptcies | Squeezes | Splits | Broad years | Mean index move | TREND median | RANDOM median | DIPPER | RIDER |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 10 y, as built | TREND 29.2% | 18.3% | 1.9% | 53.3% | 0.93 | 0.79 | 2.03 | 11.1% | 8.6% | 23,574 | 14,207 | 0.3% / 12,098 | 1.4% / 14,432 |
| 10 y, walk | TREND 25.2% | 17.9% | 5.0% | 50.8% | 1.22 | 0.85 | 2.54 | 33.6% | 15.3% | 21,300 | 13,204 | 0.1% / 11,376 | 3.0% / 14,869 |
| 10 y, walk, growth +1 more | TREND 25.8% | 20.0% | 3.9% | 53.1% | 1.11 | 0.80 | 2.98 | 33.6% | 15.4% | 23,665 | 15,060 | 0.2% / 12,076 | 2.7% / 15,650 |
| 10 y, growth +1 more alone | TREND 29.3% | 18.5% | 1.1% | 57.5% | 0.84 | 0.75 | 2.47 | 11.1% | 8.7% | 25,712 | 15,144 | not run | not run |
| 25 y, as built | TREND 39.1% | 25.5% | 0.3% | 51.2% | 3.60 | 2.35 | 4.45 | 12.6% | 9.4% | 100,880 | 23,569 | 0.0% / 13,231 | 0.3% / 24,208 |
| 25 y, walk | TREND 31.2% | 26.8% | 1.0% | 50.3% | 4.36 | 2.52 | 4.99 | 34.7% | 16.2% | 82,701 | 23,390 | 0.1% / 12,283 | 1.7% / 26,329 |
| 25 y, walk, growth +1 more | TREND 31.8% | 28.2% | 0.5% | 51.7% | 3.90 | 2.25 | 6.16 | 34.2% | 16.3% | 105,149 | 28,711 | 0.0% / 13,327 | 0.4% / 28,852 |
| 25 y, growth +1 more alone | TREND 36.8% | 26.7% | 0.2% | 54.5% | 3.12 | 2.15 | 5.67 | 12.2% | 9.4% | 123,168 | 30,744 | not run | not run |

**What it shows.**

- **The walk does not run away in a long match.** Broad years are 34.7% at
  25 years against 33.6% at ten, and the mean index move 16.2% against
  15.3%.
- **It narrows the long match.** `TREND` wins 31.2% of 25-year matches under
  the walk against 39.1% without, the nearest a 25-year leader has come to
  the 30% ceiling, which is scoped to ten years.
- **It still cannot be timed at 25 years.** `DIPPER` stays under the bond.
  `RIDER` is above the bond with or without the walk (24,208 without,
  26,329 with) and wins under 2% either way.
- **One more point of growth pays the walk's bull-year cost back:** 53.1% at
  ten years against 53.3% as built, and 51.7% against 51.2% at 25. The
  leader stays near 26% and 32%, and bankruptcies come most of the way back
  (1.11 against 0.93 at ten years).
- **The price of that pairing is splits and money:** 2.98 splits in a
  ten-year match against 2.03, 6.16 against 4.45 at 25, and every stock
  strategy ends about as rich as it does today or richer.

**An idea tabled by the owner (2026-12-10): the bond's rate as the walk's
face.** The bond pays a fixed 3 a share (design §3.8), and that 3% is the
rate the base multiple is derived from. A rate that moved, pulling every
valuation with it and paying the bond more or less, is the same walk with a
visible cause, and gives the bond a reason to be held in a bad stretch.
Measured below.

**Status.** The walk with one more point of growth was adopted as the market
tide (D387); the bond's rate below was adopted as D389.

### The bond's rate as the walk's face (2026-12-10; adopted by D389)

**The lever** (`--bond-rate=F`, `Levers.bond_rate_swing`): the bond's coupon
moves F dollars a share from its 3 when the tide is at its limit, down when
the tide is up (valuations lifted) and up when it is down, in a straight
line between and kept in tenths. At F = 2 the bond pays between 1 and 5. The
coupon a year pays is the one the tide stood at while that year's trading
was open, so a player sees it before buying. When measured it was paid by
the tool, and the NPC desk's own bond holding was still paid 3. D389 then
built it into the game at F = 2 (`EarningsMarket.bond_coupon_tenths_at`),
the desk paid at the same rate; the lever now overrides the game's rate.

**Two players who read the rate** (`tools/balance/balance_match.gd`):
`SAVER` holds the bond when it pays more than 3 and the index otherwise;
`TSAVER` holds `TREND`'s picks and moves to the bond when it pays 4 or more.

**Results.** Walk ±50 (limit 120) with growth +1 more, shipped news, 1,000
matches, the ten standard strategies plus `INDEX`, `SAVER` and `TSAVER`.
Median net worth, with the worst and best tenth for the bond.

| Length | Coupon range | BOND median (p10 - p90) | INDEX | SAVER | TREND | TSAVER | TSAVER wins |
|---|---|---|---|---|---|---|---|
| 10 y | 3, fixed | 13,426 (13,426 - 13,426) | 13,318 | 13,318 | 24,518 | 24,518 | same as TREND |
| 10 y | 2 to 4 | 13,397 (12,774 - 14,091) | 13,405 | 13,256 | 24,629 | 23,811 | 27.1% |
| 10 y | 1 to 5 | 13,374 (12,164 - 14,801) | 13,315 | 13,572 | 24,518 | 22,183 | 22.7% |
| 10 y | 0 to 6 | 13,346 (11,570 - 15,502) | 13,280 | 13,869 | 24,270 | 20,667 | 19.3% |
| 25 y | 3, fixed | 20,893 (20,893 - 20,893) | 17,826 | 17,826 | 110,237 | 110,237 | same as TREND |
| 25 y | 2 to 4 | 20,948 (18,150 - 23,966) | 17,826 | 18,106 | 108,305 | 93,499 | 29.4% |
| 25 y | 1 to 5 | 20,986 (15,759 - 27,496) | 17,702 | 19,591 | 107,530 | 70,410 | 21.8% |
| 25 y | 0 to 6 | 21,047 (13,668 - 31,524) | 17,826 | 20,906 | 110,891 | 60,718 | 18.4% |

With only the ten standard strategies and a coupon of 1 to 5: the leader is
`TREND` at 25.4% (10 y) and 31.7% (25 y), the bond wins 5.0% and 0.6%, bull
years are 53.1% and 51.6%, bankruptcies 1.11 and 3.91. Against the same
walk with a fixed coupon (25.8%, 3.9%; 31.8%, 0.5%) that is no change beyond
noise.

**What it shows.**

- **The rate is not an exploit.** Leaving `TREND`'s picks for the bond when
  it pays 4 or more costs money at every size and both lengths (24,518 to
  22,183 at ten years with a coupon of 1 to 5), because under a walk a low
  market is no likelier to stay low and stocks earn more than 5% a year.
- **It gives the cautious player a small edge and a safer floor.** `SAVER`
  ends a little above the index (13,572 against 13,315 at ten years, 19,591
  against 17,702 at 25, coupon 1 to 5), and its worst tenth is much better
  (9,085 against 6,783 at ten years).
- **The bond's typical result does not move; its range does.** With a
  coupon of 1 to 5 the middle bond holder still ends on about 13,400, and
  the worst and best tenths on 12,164 and 14,801. The bond stops being one
  number.
- **Nothing else moves.** Prices do not depend on the coupon, so bull years,
  bankruptcies, squeezes and the leader are the walk's.

**Not measured.** The even news set. The NPC desk's bond holding at the
moving rate. A coupon tied to the tide by anything but a straight line. Any
way of showing the rate on screen.

## The baseline after the market tide (2026-12-10, D387)

The game as built with the market tide (a walk of ±50 held within ±120) and
every growth band a second point higher. This replaces "The baseline after
growth +1" as the figures to compare a change against. Shipped news, 1,000
matches (seeds 0-999), the ten standard strategies, all flow.

**Measured on the built game** (shipped news, 1,000 matches, ten standard
strategies; the study's figure in brackets, which drew the tide from a
separate generator, so the matches are not the same ones):

| Measure | 10 years | 25 years |
|---|---|---|
| Bull years | 53.0% (53.1%) | 52.4% (51.7%) |
| TREND's share of wins | 25.4% (25.8%) | 32.4% (31.8%) |
| Bankruptcies a match | 1.11 (1.11) | 3.83 (3.90) |
| Splits a match | 3.06 (2.98) | 6.48 (6.16) |
| Squeezes a match | 0.78 | 2.24 |
| Years three-quarters of companies move together | 33.9% | 33.7% |
| Bond's share of wins | 3.7% | 0.3% |

The tool's `--tide*` options are overrides of the game's tide from here on,
so a figure in an earlier section given as "`--tide=50 --tide-limit=120
--growth-shift=1`" is this game with no option at all.

## The baseline after build plan 3 (2026-12-10, D387 and D389)

**Out of date.** This baseline predates D401 (the index's crash and surge
bands, which re-pinned the StalkleHeads golden record), D412 (the squeeze in the ledger)
and D429 (a company's crash and surge bands), and has not been re-measured
since. By the rule at the top of this document, re-run it before comparing
a change against it.

The game as built with the market tide, the second growth point and the
bond's rate following the tide (1 to 5). **This is the baseline to compare a
change against**; it replaces "The baseline after the market tide" above,
which was measured before the bond's rate was built. Nothing in the tool is
overridden: `levers: published values`.

`tools/balance_report.gd`, 1,000 matches (seeds 0-999), the ten standard
strategies, all flow:

| Measure | 10 y, shipped news | 10 y, even news | 25 y, shipped | 25 y, even |
|---|---|---|---|---|
| Leading strategy, share of wins | TREND 25.4% | TREND 25.2% | TREND 32.4% | LOWPE 30.8% (TREND 29.5%) |
| LOWPE / INCOME / FOLLOW share | 18.6 / 15.4 / 14.7% | 18.7 / 15.2 / 14.2% | 30.8 / 15.1 / 12.1% | 30.8 / 18.2 / 12.1% |
| Bond's share of wins | 3.9% | 4.2% | 0.3% | 0.7% |
| Bull years | 53.0% | 52.9% | 52.4% | 52.4% |
| Bankruptcies a match | 1.11 | 1.07 | 3.82 | 3.71 |
| Splits a match | 3.06 | 3.04 | 6.50 | 6.49 |
| Squeezes a match | 0.78 | 0.96 | 2.23 | 2.63 |
| Years three-quarters of companies move together | 33.9% | 34.7% | 33.7% | 34.5% |
| TREND, median end worth | 24,222 | 24,888 | 110,291 | 101,836 |
| BOND, median (p10 to p90) | 13,331 (12,147 to 14,821) | 13,355 (12,131 to 14,799) | 20,543 (15,531 to 27,915) | 20,615 (15,633 to 27,637) |

The bond no longer ends every match on one figure; its median is within 1%
of the fixed-coupon figure (13,426 at ten years).

`tools/market_audit.gd`, 300 matches, the desk only:

| Measure | 10 y, shipped | 10 y, even | 25 y, shipped | 25 y, even |
|---|---|---|---|---|
| A company priced 1-5: fails next year | 22.9% | 24.7% | 23.3% | 21.3% |
| A company priced 1-5: doubles or more | 28.2% | 29.1% | 24.1% | 26.3% |
| Company-years doubling / losing half | 2.86% / 10.07% | 2.93% / 9.85% | 3.52% / 9.95% | 3.71% / 9.82% |
| Dividends paid of what is owed | 98.2% | 98.2% | 98.0% | 98.0% |
| Index total return, mean / median | +41% / +30% | +41% / +27% | +83% / +52% | +87% / +61% |
| Index as posted, mean / median | +21% / +12% | +21% / +6% | +37% / +2% | +41% / +18% |

**The players who read the rate or time the market** (shipped news, fifteen
strategies in one match, so the shares are not comparable with the table
above):

| Strategy | 10 y median | 10 y wins | 25 y median | 25 y wins |
|---|---|---|---|---|
| TREND | 25,378 | 26.8% | 116,118 | 30.7% |
| TSAVER (TREND, bond when it pays 4 or more) | 22,538 | 22.1% | 78,308 | 20.7% |
| INDEX | 13,562 | 0.0% | 18,678 | 0.0% |
| BOND | 13,331 | 2.2% | 20,693 | 0.2% |
| SAVER (bond when it pays over 3, else index) | 13,361 | 0.9% | 19,350 | 0.0% |
| DIPPER (buys after a fall) | 12,121 | 0.4% | 13,765 | 0.0% |
| RIDER (rides last year's move) | 15,449 | 2.4% | 29,026 | 0.9% |

Reading the rate wins nothing: SAVER ends where the bond and the index do,
and TSAVER does worse than plain TREND. Neither timing player comes near the
leaders. The walk and its visible rate give a mechanical player nothing to
exploit, as the study found.

**Still true and not addressed here:** at 25 years the leader holds about
31-32% of wins (30% is the ten-year ceiling; 25 years is recorded, not
asserted), and FOLLOW's tenth-percentile result is ruin at any length.

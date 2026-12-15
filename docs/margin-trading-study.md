# Trading on margin in StalkleHeads — a study

**Status: built, 2026-11-29: phases M0-M5 done, in every StalkleHeads match with Loans on. The rules as built are [game-rules.md §9.7](game-rules.md); where this study and that section differ, the section is right (D273 and D274 changed a few details: a call is a stored flag, selling settles it, and the call flag travels). Added since: READY's call question lists the sale holding by holding (D311, mockup D), and a SOLD FOR THE MARGIN CALL panel follows a year with a forced sale (D312, beside mockup E). Open: nothing; §11 "What is deliberately left out" still stands.** Written 2026-11-29 for the owner, who asked
whether StalkleHeads should do trading on margin properly. The loans were always meant
to stand in for it. On the same day the owner accepted option (b), a margin account at
1.5x and 8%, replacing the loans in StalkleHeads ([decisions.md](decisions.md) D265,
D266), and then D267-D270 as recommended. §11 is the build plan.

The base game is not touched by anything here. Its loans stay exactly as
[game-rules.md §9](game-rules.md) describes, and the golden-history test
(`tests/unit/test_golden_history.gd`, decisions.md D127) must not move.

**Contents**

1. [The owner's three questions, answered short](#1-the-owners-three-questions-answered-short)
2. [How real margin works](#2-how-real-margin-works)
3. [What the game has now](#3-what-the-game-has-now)
4. [Side by side](#4-side-by-side)
5. [Options](#5-options)
6. [Balance: what leverage does to P4](#6-balance-what-leverage-does-to-p4)
7. [Short selling](#7-short-selling)
8. [Recommendation](#8-recommendation)
9. [What must be redesigned](#9-what-must-be-redesigned)
10. [Can the loans interface carry it?](#10-can-the-loans-interface-carry-it)
11. [Build plan](#11-build-plan)
12. [Mockups](#12-mockups)
13. [Open questions for the owner](#13-open-questions-for-the-owner)

---

## 1. The owner's three questions, answered short

**How does trading on margin differ from the loans the game has now?** The loans are a
*personal loan*: a fixed sum, a ten-year repayment schedule, a minimum payment every
year, and penalties for missing a payment. Nothing about them cares what you bought.
Margin is a *line of credit secured by what you hold*: no schedule and no minimum,
interest only, and the danger comes from **prices**, not from forgetting to pay. If
your holdings fall far enough that the debt is no longer safely covered, that is a
**margin call**, and if you do not fix it your stalks are sold for you.

**What, if anything, needs to change?** To feel like margin, four things: the borrowing
limit has to follow what you own; the penalty has to follow falling prices instead of
missed payments; the repayment schedule has to go; and a forced sale has to replace
seizure. Option (b) in §5 does all four. Leverage also has to be **capped harder than
it looks it needs to be**, because §6 measures that leverage pays in a winner-takes-all
ranking even when it loses money on average. The cap that works is the interest rate:
at 8% a 1.5x limit leaves P4 where it is; at today's 6% even the current loans are
worth about three points to the leading reader.

**What would need redesigning?** In the rules, the StalkleHeads loan section (one new
section in [game-rules.md](game-rules.md)). In the code, one new pure class
(`MarginRules`), one new field on `PlayerState`, one new step in the StalkleHeads year,
and a margin branch in the buy path. On screen, the loan dialog, the bottom bar's loan
corner, three lines of the side panel, a confirmation on READY and one section of the
year in review. On the wire, one integer per player and one list in the year result.
§9 lists it all. **The loans interface can carry it**, renamed; §10 says why.

---

## 2. How real margin works

For a newcomer. These are the real-world mechanics, simplified only where a real broker
has rules this game has no use for.

**Margin account.** An ordinary brokerage account holds your cash and your shares. A
*margin account* is one where the broker will also lend you money, using the shares and
cash in the account as security. You do not take out a loan of a fixed size; you simply
spend more than the cash you have, and the shortfall is borrowed. What you owe the
broker is called the **debit balance** (in this document, **margin owed**).

**Equity.** What would be left if you sold everything and repaid the broker: cash, plus
the market value of your shares, minus the margin owed. It is the same figure the game
already calls **net worth**.

**Collateral.** What secures the loan: the shares and cash in the account. The broker
does not care what else you own; if prices fall, the collateral falls with them. Not
every share is accepted: very cheap shares, newly listed ones and very concentrated
positions are often worth less as collateral, or nothing.

**Initial margin.** The share of a purchase you must pay for yourself. In the United
States the legal floor (Regulation T) is **50%**: to buy $10,000 of shares you need
$5,000 of equity, and you may borrow the other $5,000. Put the other way round, you
may hold shares worth up to **twice** your equity. That multiple is the **leverage**.

**Buying power.** How much you could buy right now: your cash plus whatever you could
still borrow. With 50% initial margin and $10,000 of cash and no shares, it is $20,000.

**Margin interest.** The broker charges interest on what you owe, at a rate it sets
(usually a published base rate plus a spread). There is no repayment schedule and no
minimum payment. Unpaid interest is simply added to what you owe. You repay when you
like, by depositing cash or selling shares.

**Maintenance margin.** After the purchase, your equity must stay above a smaller
share of your holdings' value: the legal floor is **25%**, and most brokers ask
**30%** or more. While prices rise nothing happens. When prices fall, your equity falls
faster than your holdings do (because the debt does not shrink), and the ratio drops.

**Margin call.** When equity falls below maintenance, the broker demands that you fix
it: deposit cash, or sell shares and use the money to repay, until the ratio is back
above maintenance. Brokers usually give a few days.

**Forced liquidation.** If you do not meet the call, the broker sells your shares
itself, choosing which ones, at whatever the price is then. It may even sell without
waiting if prices are falling fast. If prices fall so far that your shares are worth
less than you owe, selling everything still leaves a debt, and you owe the broker the
difference. That is how margin can lose you more than you put in.

**A worked example** with 50% initial and 30% maintenance. You have $10,000 and buy
$20,000 of shares, owing $10,000.

| Holdings fall by | Holdings | Owed | Equity | Equity as % of holdings | What happens |
|---|---|---|---|---|---|
| 0% | 20,000 | 10,000 | 10,000 | 50% | Nothing |
| 20% | 16,000 | 10,000 | 6,000 | 37.5% | Nothing, but you cannot borrow more |
| 28.6% | 14,286 | 10,000 | 4,286 | 30% | The edge of a margin call |
| 35% | 13,000 | 10,000 | 3,000 | 23% | **Margin call**: sell about $3,000 and repay to get back to 30% |
| 50% | 10,000 | 10,000 | 0 | 0% | **Wiped out**: everything sold, nothing left |
| 60% | 8,000 | 10,000 | -2,000 | — | Wiped out **and** $2,000 still owed |

Without margin, a 35% fall would have cost 35% of the $10,000. With it, 70%.

**Short selling** needs a margin account too: you borrow shares, sell them, and must
buy them back later. It is covered separately in §7.

---

## 3. What the game has now

The full rules are [game-rules.md §9](game-rules.md); the short version:

- **Up to 25% of net worth**, from year 2, minimum 100.
- **Ten years at 6%**, compound, with an annuity minimum payment (§9.2). The first
  year is free.
- **Missed payments** add 10%, then 15%, and the third seizes everything and makes the
  player bankrupt (§9.3).
- **One loan per match** in the base game (D27). StalkleHeads turns on
  `GameSettings.multiple_loans_enabled`: once a loan is settled another may be taken,
  still one at a time (D159, D171).
- **The balance is subtracted from net worth.** The loan is processed in the shared
  back half of the year, `YearSettlement` (D152), step 11 of the StalkleHeads year
  ([stalkleheads-design.md §4](stalkleheads-design.md)).
- **The interface:** the **LOANS** / **PAY LOAN** button in the bottom bar with the
  minimum under it and a reminder beside it, the loan dialog (`LoanPanel`) with a
  BORROW half and a MAKE A PAYMENT half, a confirmation on READY with a payment due
  (D53), and a LOAN line in the StalkleHeads side panel.

**The balance tool has never modelled them.** Every StalkleHeads balance figure,
including the P4 baseline in [stalkleheads-tuning.md §1](stalkleheads-tuning.md), was
measured with no borrowing at all ([stalkleheads-design.md Appendix A](stalkleheads-design.md)
lists this as a known gap). §6 below is the first measurement of what borrowing does.

---

## 4. Side by side

| | Real margin | Current loans | Captured? |
|---|---|---|---|
| Borrow to buy more than your cash | Yes | Yes | **Yes** |
| Interest on what you owe | Yes, variable | 6% compound, fixed | **Yes** |
| Debt subtracted from your worth | Yes | Yes | **Yes** |
| Can lose everything | Yes, from prices | Yes, from missed payments | Partly: the right ending, the wrong cause |
| Limit follows what you own | Yes: 50% of what you buy | 25% of last year's net worth, fixed when borrowed | **No**: the limit never moves with prices after you borrow |
| How much leverage | Up to 2x | Up to 1.25x | Much less than real |
| Repayment schedule | None | Ten years, minimum every year | **No** |
| What triggers trouble | Prices falling (maintenance) | Not paying (missed payments) | **No** |
| What trouble costs | A forced sale of just enough | +10%, +15%, then seizure of everything | **No** |
| A crash on borrowed money | Margin call, perhaps a forced sale | Nothing, until you miss a payment | **No** |
| Borrow again, repay any time | Yes, a line of credit | One loan at a time; settle before borrowing again | Partly |
| Collateral | The holdings | Nothing in particular | **No** |
| Short selling | Needs it | Players cannot short | n/a |
| A player who is away | Forced sale only if prices fall | Every year away is a missed payment; three years away seizes everything ([game-rules.md](game-rules.md) §4.6) | **No** |

**What the loans capture** is the cost of borrowing and the risk of ruin. **What they
miss** is the thing that makes margin margin: the risk comes from the market, so the
decision to borrow becomes a bet on prices that can be read from the same information
as every other decision in StalkleHeads. Under the loans, a player who borrows and
always pays the minimum can never be hurt by a crash except through their net worth.

---

## 5. Options

All three options are StalkleHeads only. They are switched on by a `GameSettings`
toggle that `MatchSetup` sets for the mode, the same pattern as
`multiple_loans_enabled` (D159), so the base game cannot reach them and the golden hash
does not move. None of them adds a random draw.

### (a) Keep the loans; tie the limit to holdings

**The feel.** The same loans, but the offer reads "up to half of what your stalks are
worth" instead of "up to a quarter of your net worth". Borrowing feels attached to
your portfolio. Once borrowed, nothing changes: a crash does not matter unless you then
miss payments.

**The rules.** `max_loan = 50% of holdings value` at the moment of borrowing (cash does
not count). Everything else in game-rules.md §9 stays: ten years, minimum payment,
10% / 15% / seizure, one at a time.

**Edge cases.**
- *A price crash:* no effect on the existing loan; it lowers the next offer.
- *A split:* none; holdings value is unchanged by a split.
- *A held stalk going bankrupt:* its value leaves the collateral, but nothing is
  checked, so nothing happens.
- *The squeeze:* players cannot short, so it only affects holders as a price move.
- *Cash only, no stalks:* cannot borrow at all, which is new and surprising: a player
  must buy first, then borrow, then buy again, and each round adds only half.

**Host authority and determinism.** `LoanRules.max_loan_for` already runs on the host
and is shared with the client's pre-check; only its formula changes, behind the
toggle. No draws.

**The wire and rejoin.** Nothing new travels: the loan is already in the snapshot.

**Build size.** Small: one function, its tests, the dialog's wording. A day.

**Verdict.** Cheap and honest about being a loan, but it does not feel like margin,
because the one thing margin is about, falling prices forcing your hand, is still
absent.

### (b) A margin account: maintenance and margin calls at year end

**The feel.** Your borrowing power rises and falls with your stalks. Borrowing is
cheap and has no schedule, so it is tempting. A bad year can put you in a **margin
call**, which you see the moment the year in review closes, with the exact amount
needed to fix it. You then have the whole next trading window to choose *which* stalks
to sell. If you ready without fixing it, the bank sells your largest holding for you,
at the prices you saw. A crash big enough can wipe you out in one year.

**The rules** (with the numbers from §8; all accepted, D265-D270):

1. **Margin owed** is one whole number per player, starting at 0. There is no term and
   no minimum payment.
2. **Equity** = cash + holdings value − margin owed. It is net worth.
3. **Borrowing limit:** margin owed may not exceed **50% of equity** after borrowing.
   So holdings can reach 1.5 times equity. **Buying power** = cash + (50% of equity −
   margin owed), never below cash.
4. **Borrowing happens two ways:** a BUY that costs more than your cash borrows the
   difference, if it is within buying power, **only once the player has switched on
   Buy on margin** in the dialog (off at the start of every match), and the first such
   BUY asks, with a Don't show again box (D268); and the dialog's BORROW box takes cash
   explicitly. A BUY within cash never asks, and **Max** stays at what cash buys (*changed after AU: with the switch on it counts margin, D268 addendum*).
5. **Repaying** any amount up to cash, at any time, from the dialog. Selling does not
   repay by itself.
6. **Year end, step 11** (where loans are processed now): interest, **8%** of margin
   owed, truncated, is added to it. Then the **maintenance check**: if margin owed is
   above 0 and equity is below **30%** of holdings value, the player is **in a margin
   call**.
7. **In a margin call**, through the next trading window: buying is refused (selling
   and repaying are not). *Built in M1 (D273):* the call is open while the player was
   called at the year end **and** equity is still below 40%. Selling the amount settles
   it, since sale money counts in equity and not in holdings; repaying then only lowers
   what is owed. Once settled, a BUY that would go back below 40% is refused. The amount to fix it is shown and never changes during the
   window, because prices do not move between year ends.
8. **A call is cleared at 40%, not 30%.** The amount shown is what must be sold and
   repaid to bring equity back to **40%** of holdings. Clearing only to 30% would put
   the player straight back into a call the next year from interest alone, because
   interest raises what is owed and nothing else moves. The rendered prototype
   showed exactly that ("MARGIN CALL again" in its year in review), which is why this
   rule exists.
9. **When the next year advances**, before anything else (a new step 0), any player
   still in a margin call has stalks sold at the current prices until equity is back
   to 40% of holdings, and the money repays margin owed. **Largest holding by value
   first**, then the next; ties by board order; whole shares, rounded up. The sale is
   a trade like any other, so it enters the year's order flow (D171).
10. **Wiped out:** if at step 11 equity is 0 or less, everything is sold at once at the
   year's closing prices and the money repays what it can. The player is bankrupt,
   exactly as a third missed loan payment makes them now (game-rules.md §9.3), and any
   remaining debt is written off.
11. **The rate is above the bond's yield** (8% against BERRY BONDS' 3%), and must stay
    so. Otherwise borrowing to hold the bond is free money.
12. **Margin replaces loans in StalkleHeads.** The lobby's loans switch turns the
    margin account on or off. `LoanState` is not used in this mode.

**Edge cases.**
- *A price crash:* the whole point. Take a player fully invested at the 1.5x limit:
  holdings H, owed H/3, equity 2H/3 (67% of holdings). They are called when
  (H' − H/3) < 0.3 H', that is when holdings fall below 0.476 H, **a fall of 52%**
  in one year; and wiped out when holdings fall below H/3, **a fall of 67%**. A player
  who borrowed less, or whose stalks have risen since, has a wider cushion. So a call
  at these numbers is a crash event, not a routine one; §6 counts how often.
- *A split:* nothing. Shares double, price halves; the value and every ratio stay put
  (to within the split's rounding).
- *A held stalk going bankrupt:* its value is gone from the holdings at once, and the
  debt is not. With three equal holdings at the limit and the other two flat, losing
  one leaves holdings 2H/3, owed H/3, equity H/3: 50% of holdings, so **no call**.
  Losing one while the other two also fall by a quarter does call. This is exactly the
  gap risk real margin has, and it is why the limit has to be modest.
- *The squeeze:* players hold, never short, so a squeeze is a price rise for a holder.
  Its end, when "the jump comes off all at once" (D220), is a crash that can call a
  leveraged holder. That is fair and readable: short interest is published.
- *Dividends:* paid as cash at step 10, before the check, so they count toward equity.
- *An away player* (D110): cannot fix a call, so the sale happens for them, and only
  as much as needed. Compare the loans, where every year away is a missed payment and
  three years away seize everything. **This is strictly kinder to a dropped player.**
- *The final year:* the check runs at the last year end, but there is no next window,
  so no forced sale follows; net worth already subtracts what is owed. A player cannot
  escape a call by the match ending, because equity is what is ranked either way.
- *A promoted host* (D104): ~~a call is not stored, it is worked out (below)~~
  *superseded by D273: the call flag is stored and travels in the snapshot,* so a new
  host sees the same calls.

**Host authority and determinism.** Every figure is integer arithmetic on state the
host already owns: cash, share counts, prices and margin owed. **Whether a player is in
a call is a readout plus one flag** (D273, which replaced the first idea of a pure
readout): the flag says the player was called at the last year end, and the readout
says whether equity is still below 40%. The flag travels in the snapshot with
`margin_owed`.
The forced sale's order is fixed (largest value, then board order), so it needs no
draw. Every request — borrow, repay, a buy that borrows — is validated on the host by
the same `MarginRules` functions the client uses for its instant pre-check, as
`TradeRules` and `LoanRules` already are.

**The wire and rejoin.** One integer per player, `margin_owed`, in the snapshot beside
cash. One list in the year result: per player, interest added, any forced sale (which
stalk, how many shares, at what price) and whether they were wiped out, so a client's
year in review can show it. The setting itself travels with the other settings, as
`multiple_loans_enabled` does. A rejoining player receives the snapshot, so their call
arrives with it (*D273: the flag travels; the study first said it was recomputed*). A few dozen bytes a year (compare the measured payloads in
[stalkleheads-design.md §9.2](stalkleheads-design.md)).

**Build size.** Medium: about the size of phase 2's loans. A new pure class with full
tests, one field, a step in each of two places in the StalkleHeads year, the buy path,
two RPCs or two reused ones, the dialog, four small screen changes, the digest section,
and the balance tool learning to borrow. §11 breaks it into phases.

**Verdict.** This is margin. It is the only option where a player reads the board,
decides how much risk to carry, and is hurt by the market rather than by a calendar.

### (c) Something simpler that still feels like margin

**The feel.** Buying power on the board, and BUY simply lets you spend it. No dialog
needed. At each year end, if you are over the limit, the bank quietly sells the
excess for you and the year in review says so. There is never a "margin call" state to
deal with; there is only the sale.

**The rules.**
1. One number: **margin owed may not exceed 50% of equity**, the same limit for buying
   and for the year-end check (no separate maintenance level).
2. BUY borrows any shortfall automatically within buying power. Repaying is from cash,
   any amount.
3. Interest 8% at step 11. Then, if margin owed is above 50% of equity, stalks are
   sold at once, largest first, until it is not.
4. Wiped out as in (b).

**Edge cases.** The same as (b), except that with no cushion between the buying limit
and the check, **any fall at all** on a portfolio held at the limit triggers a sale.
A player at the limit is forced to deleverage every bad year, a little at a time.
That is less dramatic and more frequent than a margin call; it reads as the bank
rebalancing you rather than as a crisis.

**Host authority and determinism.** As (b), simpler: there is no state between years
at all.

**The wire and rejoin.** As (b).

**Build size.** Small to medium: about two thirds of (b). No call state, no cure
window, no READY confirmation, no buy refusal.

**Verdict.** Feels like leverage, and costs less, but the margin call — the moment
that makes margin a story — never happens to the player; it happens to their
portfolio while they are not looking. It also takes the decision of *what to sell* away
from them every single time.

---

## 6. Balance: what leverage does to P4

P4 ([stalkleheads-design.md §1](stalkleheads-design.md)) says no single strategy may win
30% or more of ten-year matches. It already fails by half a point, and the owner has
accepted that (D235). The margin is thin.

### The probe

A throwaway script, not committed, ran the balance tool's own match loop
(`tools/balance/balance_match.gd`'s strategies, the real `EarningsYearResolver`, the
real desk, flow from the desk and the players) with borrowing added **in the tool only**,
as D150 requires for any lever not yet decided:

- A strategy at leverage **L** sells everything each year, as the tool's strategies
  do, works out its equity, borrows `equity × (L − 1)` (or repays down to it), and
  spends everything on its picks. L = 1 is no borrowing, which reproduces the tool's
  published table exactly (checked over 200 seeds: identical to the digit).
- At each year end, interest is added to the debt; if equity is 0 or less the player
  is wiped out (net worth 0 for the rest of the match). A maintenance check at 25% is
  counted as "calls"; because the strategies rebalance completely every year, a forced
  sale and the next year's rebalance at the same prices are the same thing.
- L = 1.25 is roughly the current loans (25% of net worth) without the schedule.
  L = 1.5 is option (b) as recommended. L = 2 is real-world Regulation T.

This exaggerates every edge in the same way the balance tool already does (Appendix A
of the design): rebalancing completely every year at no cost is not how people play.
It does **not** model the ten-year schedule, missed payments, or a cure window. It is
enough to see the shape. 1,000 seeds per row, so sampling noise is about ±1.4 points.

### What it found

**Finding 1 — when every strategy borrows the same amount, P4 does not move.**
The ranking is relative, and leverage multiplies everyone's result.

| Everyone at | Leader | TREND | LOWPE | FOLLOW | FOLLOW wiped out | BOND |
|---|---|---|---|---|---|---|
| 1 (no borrowing) | TREND **29.0** | 29.0 | 21.0 | 17.0 | 0% | 2.9 |
| 1.25 | TREND **29.5** | 29.5 | 19.2 | 15.4 | 2.8% | 3.6 |
| 1.5 | TREND **29.4** | 29.4 | 18.5 | 13.9 | 16.7% | 4.3 |
| 2 | TREND **29.3** | 29.3 | 17.5 | 9.5 | 57.7% | 9.3 |
| 2, at 10% interest | TREND **29.5** | 29.5 | 16.8 | 9.1 | 60.5% | 9.9 |
| 3 | TREND **24.8** | 24.8 | 9.6 | 5.8 | 82.3% | 20.3 |

But medians collapse: at 2x the median LOWPE player ends with 4,517 instead of 17,188,
because one bad year wipes out a leveraged concentrated portfolio. FOLLOW, which
copies one trader's holdings and is often in a single company, is wiped out in more
than half of matches at 2x. At 3x the bond starts winning simply because everyone else
has blown up.

**Finding 2 — one player borrowing while the others do not gains a great deal.** This
is the case that matters, because in a real match borrowing is a choice and the
strategies are people. Below, a copy of one strategy that borrows (shown as `+`) joins
the usual ten.

| Added player | Its win share | The same strategy unlevered | Both together | Leader of the match |
|---|---|---|---|---|
| none (baseline) | — | TREND 29.0 | — | TREND 29.0 |
| TREND at 1.25 | **29.3** | 5.9 | 35.2 | TREND+ |
| TREND at 1.5 | **31.9** | 6.4 | 38.3 | TREND+ |
| TREND at 2 | **31.7** | 9.1 | 40.8 | TREND+ |
| TREND at 2, 10% interest | 17.4 | 17.3 | 34.7 | LOWPE 20.3 |
| LOWPE at 2 | 15.7 | 12.0 | 27.7 | TREND 25.9 |
| FOLLOW at 2 | 11.9 | 7.3 | 19.2 | TREND 28.0 |
| RANDOM at 2 | **12.4** | 8.7 | 21.1 | TREND 23.4 |
| RANDOM at 3 | 11.0 | 8.8 | 19.8 | TREND 23.6 |
| HOLD at 2 | 0.0 | 0.0 | 0.0 | TREND 27.3 |
| BOND at 2 | 0.0 | 2.9 | 2.9 | TREND 29.0 |

Two things in that table matter more than the rest:

- **The levered TREND takes almost every win the unlevered TREND would have had, and
  more**: a 1.25x TREND alone wins 29.3%, and the reading it represents (TREND, with or
  without borrowing) goes from 29% to 35-41%. Two copies of one reading overstate
  it, so the clean figure is in "Driven by the leader alone" below: about three
  points for today's loans, five for 2x, at 6%.
- **Leverage helps the player who reads nothing.** RANDOM at 2x wins 12.4% against
  8.7% unlevered, while its median net worth halves (5,162 against 12,050). That is the
  lottery effect of a winner-takes-all ranking: borrowing makes your result more
  spread out, and only the top of the spread counts. It touches P2 (reading should pay)
  and P3 (not reading should not be ruinous).

**Finding 3 — the interest rate is the strongest cap.** At 10%, a 2x TREND wins 17.4%
and splits the reading with plain TREND (17.3%); together they are 34.7%, against
40.8% at 6%. Borrowing at 10% costs more than an average company earns, so only a
confident read is worth leveraging.

**Finding 4 — the bond cannot be gamed** while the rate is above its 3% yield: a 2x
bond holder ends exactly where it started (2 × 3% − 6% = 0) and never wins.

### Driven by the leader alone

The table in Finding 2 adds an eleventh player, which changes the market a little (the
players' trades are part of the flow). To measure P4 directly, the runs below make
**one of the usual ten borrow** and leave the field at ten. This is the clean answer
to "what does leverage do to P4": the best reader, choosing to borrow.

| The one that borrows | Leverage | Interest | Its win share | Leader of the match | P4 (ceiling 30%) |
|---|---|---|---|---|---|
| nobody | — | — | — | TREND **29.0** | holds |
| TREND | 1.25 (about today's loans) | 6% | **32.1** | TREND | fails by 2.1 |
| TREND | 1.25 | 10% | 27.7 | TREND | holds |
| TREND | 1.5 | 6% | **33.7** | TREND | fails by 3.7 |
| TREND | 1.5 | **8%** | **29.1** | TREND | **holds, level with no borrowing** |
| TREND | 1.5 | 10% | 25.2 | TREND | holds; borrowing now hurts |
| TREND | 1.5 | 12% | 22.6 | LOWPE 22.9 | holds |
| TREND | 2 | 6% | **34.3** | TREND | fails by 4.3 |
| TREND | 2 | 10% | 23.1 | TREND | holds |
| TREND | 3 | 6% | 30.0 (wiped out in 23%) | TREND | fails, at the ceiling |
| LOWPE | 2 | 6% | 17.5 (from 21.0; wiped out in 17%) | TREND 30.0 | — |
| INCOME | 2 | 6% | 13.6 (from 8.8) | TREND 26.5 | — |
| FOLLOW | 1.5 | 6% | 15.9 (from 17.0; wiped out in 17%) | TREND 28.4 | — |
| RANDOM | 1.5 | 6% | **11.3** (from 9.7) | TREND 27.2 | — |
| RANDOM | 2 | 6% | **13.0** (from 9.7; median 5,066) | TREND 26.3 | — |
| BOND | 2 | 6% | 0.2 | TREND 29.4 | — |

**What it says.**

- **At 6%, today's loans are already worth about three points of P4 to the leader**
  (32.1% at 1.25x). P4 is measured without them, so the published half-point miss
  (D235) is in practice nearer three. Doubling the limit to 1.5x at the same rate
  adds two more.
- **At 8%, 1.5x leverage gives the leader nothing** (29.1% against 29.0%). The rate is
  then about what the leading reader's companies earn, so borrowing only pays on an
  unusually good read and costs on a bad one. Above 8% the leader does better **not**
  borrowing, so a rational leader would not, and P4 is untouched.
- **The lottery effect needs the rate too.** At 6% a borrowing RANDOM gains (9.7% →
  11.3% at 1.5x, 13.0% at 2x) while its median falls; at 10% a 2x RANDOM drops to
  6.6% (Finding 2's table). A rate high enough to stop the leader profiting also stops
  a non-reader buying lottery tickets.
- **How often a call happens.** With everyone at 1.5x and maintenance counted at 40%
  (a stricter line than the recommended 30%), calls come about 0.04 times a match for
  TREND, 0.3 for LOWPE and 0.8 for FOLLOW, the strategy that holds one company. At
  30% they are rarer still. **A call is a crash event**, not a yearly chore, and it
  falls hardest on concentrated holders, as it does in real markets.
- **Long matches.** Over 25 years with nobody borrowing, LOWPE leads at 42.7% and
  TREND wins 29.0%. With TREND alone at 2x and 6%, TREND rises to 36.7% and LOWPE
  falls to 39.8%. With every strategy at 2x, TREND wins 46.2% and 81% of FOLLOW players
  are wiped out. P4 is scoped to ten years (design §1), so these are recorded, not
  judged; M0 of the build plan repeats them at 4,000 seeds.

### Phase M0: the same questions at 4,000 seeds (2026-11-29)

The balance tool now models the accepted rules itself (§11 M0): the call at 30%, the
forced sale back to 40% at the next year's start, wipe-out, all at 1.5x and 8%. Full
tables in [stalkleheads-tuning.md](stalkleheads-tuning.md), "Trading on margin, phase
M0".

| Ten years, 4,000 seeds, after D272 | Leader | TREND |
|---|---|---|
| Nobody borrows | `TREND` 29.1% | 29.1 |
| TREND alone borrows | `TREND` 28.8% | 28.8 |
| RANDOM alone borrows | `TREND` 27.9% | 27.9 (RANDOM 10.1 to 10.1) |
| Everyone borrows | `TREND` 31.2%, P4 fails | 31.2 |

**The gate passes:** the leading reader gains nothing from borrowing alone (−0.3,
within the ±0.7 noise), so the build goes on to M1 with the numbers unchanged. The
everyone-borrows row is a field of ten identical borrowers, recorded and not acted on.
At 25 years a borrower who never trades again (HOLD) is wiped out in 80% of matches by
compounding interest.

### What has to cap leverage

Leverage multiplies whatever is already dominant, and it rewards variance in a game
that ranks only first place. Nothing in StalkleHeads currently caps it except the
25% limit and the schedule. In order of strength:

1. **The interest rate.** Strongest per point. Above the typical company's return,
   leverage only pays on a good read.
2. **The borrowing limit.** 1.5x rather than real-world 2x.
3. **Maintenance and the forced sale.** They cap the *damage* (no player falls far
   below zero), and they make concentrated positions expensive, which is what bit
   FOLLOW.
4. **Wiping out.** Being bankrupt is the price of the lottery ticket. It is already the
   base game's price for defaulting.

Two caps were considered and are not recommended: a **per-stalk collateral haircut**
(a flagged or distressed company counting for less), which is realistic but adds a
readout to every row; and **margin calls being public**, which adds pressure but no cap.
Both are noted in §13.

---

## 7. Short selling

Players cannot short (design §14 q10, D164); only the desk's SHORT traders do. In real
markets a short sale needs a margin account, so the question is fair.

**Recommendation: keep players unable to short**, even with margin.

- **The squeeze is built for holders.** D213 and D220 made the squeeze a meme stock
  that rises for years in a row. A player short a squeezed company, checked only at
  year end, could be wiped out in one step with no chance to act, because prices only
  move when everyone has readied. Real short sellers are protected by being able to
  buy back during the day; this game has no "during".
- **Losses are unlimited.** A holder can lose what they hold. A short can lose any
  amount, which is a much larger change to the game than margin is.
- **It would multiply the P4 question.** Shorting the highest P/E is exactly what the
  desk's SHORT traders do, and they finish as the desk's best trader in about 1.5% of
  matches. A player copying them is not obviously strong, but it would need its own
  probe.

**What option (b) would make possible later.** A short is a negative holding inside the
same margin account: the sale's money is held as collateral, the short's value counts
against equity, and maintenance covers it at a higher rate (real brokers ask 30% or
more of the short's value, and 150% initial). If the owner ever wants it, (b) is the
foundation; (a) and (c) are not. It should be its own study.

---

## 8. Recommendation

**Option (b), the margin account, with conservative numbers, replacing the loans in
StalkleHeads only.**

| Lever | Recommended | Real world | Why |
|---|---|---|---|
| Borrowing limit | margin owed ≤ **50% of equity** (1.5x) | 100% (2x) | §6: at the same rate 2x pays the leader more than 1.5x (34.3% against 33.7% at 6%), and it wipes out concentrated holders far more often (LOWPE 17%, FOLLOW 58%) |
| Maintenance | **30%** of holdings value | 25-30%+ | The common broker figure. Fully invested at the limit, a call needs a 52% fall and a wipe-out a 67% fall |
| Interest | **8%** a year, on margin owed, at year end | variable | §6: the rate at which 1.5x gives the leading reader nothing (29.1% against 29.0%), and it is above the bond's 3% |
| Call cleared at | **40%** | maintenance or a little above | Clearing only to 30% re-calls the next year on interest alone |
| A call | at year end; fix it during the next window; else sold at those prices, largest first | days | The fair version of "never penalize what was hidden" (game-rules.md §9.5) |
| Wiped out | bankrupt, the rest written off | you still owe | The base game's existing ruin, rather than a negative net worth |
| BUY | borrows any shortfall once the player switches on Buy on margin (off by default); the first time asks (D268) | borrows without asking | Makes buying power mean something, without debt by surprise |
| Shorting | still not allowed | needs margin | §7 |
| Loans in StalkleHeads | replaced by the margin account | — | Two ways to borrow would be one too many |

**Why not 6%, the base game's rate.** It would read as familiar, but §6 measures that
at 6% leverage pays the leading reader: 1.25x (about today's loans) takes P4 to 32.1%
and 1.5x to 33.7%. At 8% the same 1.5x gives 29.1%, level with no borrowing. **If P4
is not a concern for margin, 6% at 1.25x is the closest to today**; the owner may
prefer that, and it is an option in D266.

---

## 9. What must be redesigned

**Rules** — [game-rules.md](game-rules.md): a new section, "Margin (StalkleHeads)",
beside §9, written as the rules in §5 (b) above with their numbers; §9 says it does
not apply in StalkleHeads. [stalkleheads-design.md §4](stalkleheads-design.md): step 11
reads "margin" in this mode; a new step 0 for forced sales. The "every year away is a
missed loan payment" line in game-rules.md §4.6 gains its StalkleHeads counterpart.

**Simulation (`src/sim/`, pure, no nodes)**

| Class | Change |
|---|---|
| `MarginRules` (new) | All static and pure: equity, borrowing limit, buying power, the call test, the amount to fix it, `validate_borrow`, `borrow`, `validate_repay`, `repay`, `validate_buy_on_margin` (built as `validate_buy`), `year_end` (interest and wipe-out), `forced_sale_plan` (the deterministic order) |
| `MarginYearChange` (new) | What happened to one player's account in a year, for the year result and the digest |
| `PlayerState` | `margin_owed: int = 0`; `owes()` adds it, so net worth subtracts it with no other change |
| `GameSettings` | `margin_enabled: bool = false`, plus the three numbers if the owner wants them in the lobby |
| `MatchSetup` | StalkleHeads with loans switched on sets `margin_enabled` instead of `multiple_loans_enabled` |
| `YearSettlement` | `process_margin` beside `process_loans`, behind the toggle (a toggle is allowed there; a mode check is not, D152) |
| `EarningsYearResolver` | Step 0, forced sales, before the event is drawn; recorded as trades for flow |
| `MatchAuthority` | Borrow and repay requests; a buy that costs more than cash goes through `MarginRules` when the toggle is on. `TradeRules` itself is unchanged |
| `YearDigest` | The player's margin lines |
| `LoanRules`, `LoanState`, `YearResolver` | **Unchanged.** The golden hash is the proof |

**Interface (`src/ui/`)**

| Where | Change |
|---|---|
| `LoanPanel` | A margin mode: title, terms, a two-line status, the cushion or the call on the warning line, BORROW kept, MAKE A PAYMENT becomes REPAY with no minimum, "Pay minimum" becomes "Repay all" or "Repay the call" |
| Bottom bar | Button **MARGIN**; the line under it shows the year's interest; the reminder shows a call |
| Side panel, HOLDINGS | LOAN becomes MARGIN OWED; new BUYING POWER and EQUITY % lines, EQUITY % turning into MARGIN CALL in red; later (D343) a STALKS line while owing, in the order CASH, STALKS, MARGIN OWED, NET, EQUITY %, BUYING POWER |
| Exchange board | BUY's pre-check uses buying power when Buy on margin is on, cash when off; the first borrowing BUY asks (D268); **Max** stays at cash |
| READY | The confirmation (D53) asks when a call is open, saying what will be sold |
| Year in review | A YOUR MARGIN ACCOUNT section when there is anything to say |

**Wire (`src/net/`)** — `StateSync`: `margin_owed` per player and `margin_enabled` in
the settings; the year result's margin changes. Two requests from client to host
(borrow, repay), or the existing loan requests reused with the mode deciding.
`tools/wire_report.gd` re-measured.

**Balance tool** — `tools/balance/levers.gd` gains `--margin=L` and `--margin-rate=F`;
`balance_match.gd` gains the borrowing loop from the probe. A new row in
[stalkleheads-tuning.md](stalkleheads-tuning.md).

**Docs** — this document marked built; game-rules.md, stalkleheads-design.md §4, §7
and §9, architecture.md (the new class and step), decisions.md (D265-D270 accepted or
changed), glossary.md, testing.md, manual-testing.md (a new section), porting-plan.md
or the design's §11 build table.

**Tests** — see §11.

---

## 10. Can the loans interface carry it?

**Yes, renamed "Margin account", with three changes of meaning and none of layout.**

The dialog already has the right shape. It is: terms at the top; a status line; a
warning line; a BORROW half with an amount, **Max** and **Borrow**; a payment half with
an amount, **Pay** and one big button; **Close**. Margin needs exactly those boxes:

| Box | Loans | Margin |
|---|---|---|
| Terms | ten years, 6%, 25%, one at a time | the limit, the rate, no schedule, what a call is |
| Status | owed, minimum, years, misses | owed, equity, holdings, equity %; buying power and how much more can be borrowed |
| Warning | what missing a payment costs | how far holdings can fall before a call, or the call and its amount |
| BORROW | shown only before borrowing | **always** shown, except in a call |
| Pay half | MAKE A PAYMENT, never below the minimum | REPAY, any amount |
| Big button | Pay minimum | Repay all, or Repay the call |

The bottom bar's corner keeps its three fixed lines (D175): the button, the figure under
it, the reminder beside it. The side panel already has a LOAN line in the right place.

**What the interface would not carry, and why it does not need to.** Under option (b) a
player can do everything without opening the dialog: BUY borrows, SELL raises cash,
and the side panel shows buying power and the call. The dialog becomes where you read
the terms, repay and borrow cash explicitly. That is a smaller role than the loans
dialog has today, not a larger one, so nothing is inadequate.

**When it would become unsuitable.** If shorting were added (§7), each short needs its
own line with what it would cost to buy back, which is a list, not a dialog. That
would want a new HOLDINGS section, not a bigger loan dialog. Not recommended now.

---

## 11. Build plan

**Approved 2026-11-29.** The owner accepted option (b) with the recommended numbers,
replacing the loans in StalkleHeads (D265, D266), and D267-D270 as recommended. The
build follows the rules of §5 (b). The **Needs** column below says which decision
each phase rests on.

### Ground rules for every phase

- **The base game does not move.** `test_golden_history.gd` runs in every phase and
  its hash must not change. `LoanRules`, `LoanState`, `LoanYearChange` and
  `YearResolver` are not edited.
- **One toggle, no mode checks.** Everything new runs only when
  `GameSettings.margin_enabled` is true. `YearSettlement` may read the toggle, never the
  mode (D152, as D159 does). Only `MatchSetup` decides that StalkleHeads sets it.
- **No new random draws.** The forced sale's order is fixed (largest value, then board
  order), so a StalkleHeads match in which nobody borrows draws exactly the same
  stream as today. The balance smoke test and the resolver tests prove it.
- **Integers only.** Every figure is `int`; every division says which way it rounds.
- **The whole suite is green at the end of every phase**, and the test count is
  reported.
- **Each phase is one commit,** rebase-merged to `main`, so any one can be reverted
  alone.

### The phases

| Phase | Needs | Delivers | Tests | Done when |
|---|---|---|---|---|
| **M0 — Measure** (**done** 2026-11-29: gate passed, §6) | D266 | The balance tool learns to borrow, as tool-only overrides (D150): `--margin=L` (leverage, 1 = off), `--margin-rate=F`, `--margin-call=F`, `--margin-clear=F`, `--margin-who=S` (one strategy, or all). The probe's loop moves into `tools/balance/balance_match.gd` and `levers.gd`, now with the call at 30%, cleared at 40%, and the call window as one year's delay before the sale. Runs at 4,000 seeds: the baseline, TREND alone and everyone at 1.5x and 8%, at ten and 25 years | `test_balance_smoke.gd`: `--margin=1` plays exactly the matches it plays today; a levered match is reproducible from its seed | A new row in stalkleheads-tuning.md. **Stop and report to the owner** if TREND alone at 1.5x and 8% wins more than 1 point above the baseline at 4,000 seeds |
| **M1 — Rules** (**done** 2026-11-29; `MatchSetup` moved to M4, the call flag D273) | D267, D268 | `src/sim/margin_rules.gd` (static, pure): `equity`, `owed_limit` (planned as `borrow_limit`), `buying_power`, `is_in_call`, `call_amount`, `validate_borrow` / `borrow`, `validate_repay` / `repay`, `validate_buy` / `buy` (planned as `buy_on_margin`), `year_end` (interest, the check, wipe-out), `forced_sale_plan`. The numbers are constants beside the rules, as `LoanRules` holds its own. `src/sim/margin_year_change.gd`. `PlayerState.margin_owed: int = 0`, added in `owes()`. `GameSettings.margin_enabled: bool = false`. `MatchSetup`: StalkleHeads with loans on sets `margin_enabled` and no longer sets `multiple_loans_enabled` (D159 superseded in part) | New `tests/unit/test_margin_rules.gd`: each formula against the figures worked in §12 (A, C, E); the call exactly at 30% and one below; the clear amount reaching exactly 40%; the sale's order, ties by board order, shares rounded up; a split changes no ratio; a held company going bankrupt; wipe-out at exactly 0 and below; interest truncated; 8% above the bond's 3%. The setup test for the toggle. Golden hash | Every rule in §5 (b) has a test that names it |
| **M2 — The year and the actions** (**done** 2026-11-29; tests in `test_margin_year.gd`) | D267, D268, D270 | `YearSettlement.process_margin` beside `process_loans`, behind the toggle: interest, the check, wipe-out. Step 0 in `EarningsYearResolver.advance_year`, before the year opens: forced sales for players still in a call, at the current prices, recorded with `record_trade` so they enter this year's flow like any trade in the window. Wipe-out sales recorded after the settlement, as the desk's trades are. `MatchAuthority`: `borrow` and `repay`; `buy` takes the margin branch only when the toggle is on, cash is short and the request says the player allows borrowing (D268); BUY refused in a call; `TradeRules` unchanged. `MarginYearChange` in the year result. `YearDigest`'s margin lines (pure, so testable here) | `test_earnings_year_resolver.gd`, seeded: a borrower called, then cured in the window; called and not cured (the sale, its price, its flow); wiped out; an away player sold for; a call at the final year end with no sale after it; nobody borrowing gives today's results exactly. Authority tests: a buy that borrows, the same buy refused when the request does not allow borrowing, one over buying power, buying in a call, repaying more than cash. The D152 scan in `test_conventions.gd` still passes | A full seeded StalkleHeads match with a borrower runs headless to the end |
| **M3 — The wire** (**done** 2026-11-29; the call flag travels, per D273, instead of being recomputed) | D270 | `StateSync`: `margin_owed` per player, `margin_enabled` in the settings, the year result's margin changes. Two client requests, borrow and repay, through `ClientSession`, `HostSession`, `LocalSession` and `NetworkedSession`, with explicit `@rpc` modes and the authority check first. Away handover and a promoted host (D104) carry `margin_owed` and the call flag (D273). `tools/wire_report.gd` re-measured; the figures are in stalkleheads-design.md §9.2 | `test_state_sync.gd`: the account round-trips field by field. `test_wire.gd`: a client's account and call equal the host's; a rejoining client sees its call; a promoted host enforces the same sale; a client's pre-check refuses exactly what the host refuses | The measured bytes are written into stalkleheads-design.md §9.2 |
| **M4 — The interface** (**done** 2026-11-29; tests in `test_margin_screen.gd`, the call worded "sell" and the other choices in D274; manual section AU) | the labels (§13) | `LoanPanel` margin mode (§12 B, B2). Bottom bar: **MARGIN**, the year's interest under it, the call on the reminder line (`gameplay_screen.gd`). StalkleHeads side panel: MARGIN OWED, BUYING POWER, EQUITY % turning into MARGIN CALL in `Danger` (§12 A, C). The dialog's **Buy on margin** switch, off at match start; the Exchange's BUY pre-check from it; **Max** at cash; the first-time confirmation with **Don't show again**, kept as a local setting (D268). READY's confirmation in a call (§12 D). YOUR MARGIN ACCOUNT in the year in review (§12 E). `tools/loan_shot.gd` gains a margin mode for screenshots | `test_stalkleheads_screen.gd`: every new line fits the grid; the panel's states (nothing owed, owed, at the limit, in a call); BUY refused in a call with its reason; with the switch off a BUY over cash is refused as today; on, the first one asks, borrows nothing on **Go back**, and asks no more once Don't show again is ticked; the confirmations' text. A new manual section in manual-testing.md: local exports, numbered steps | Screenshots of every state, checked against §12 |
| **M5 — Docs** (**done** 2026-11-29) | — | The per-phase gate of CLAUDE.md: game-rules.md gains "Margin (StalkleHeads)" and §9 says it does not apply there; stalkleheads-design.md §4 (step 0, step 11), §7, §9 and §11; architecture.md; decisions.md (D265-D270 marked built); glossary.md (the margin terms no longer "not built"); testing.md; this document marked built | `test_conventions.gd` | A reader with only `docs/` can explain a margin call and find its code |

M0 can run first and alone: it changes only `tools/`. M1 to M4 run in order, each
needing the one before.

**`MatchSetup` turns margin on in M4, not M1.** Every phase is merged to `main`, and a
StalkleHeads match with margin on but no margin screen would be unplayable. So until
M4 the setting exists and is off everywhere, and M2 and M3 test it by setting it
directly. M5's updates are written as each phase lands; M5 itself is the
check that none was missed. *(M4 has turned it on: D274.)*

### What is deliberately left out

- **Shorting** (D269). Option (b) is its foundation; it would be its own study.
- **Margin numbers in the lobby.** They are constants, like the loans' 6% and 25%.
  Lobby settings could be added later as a small change.
- **Public calls.** Private to the player (D270). If holdings become public, revisit. **Revisited and built 2026-12-04 (D339): announced to everyone in the year in review.**
- **The loan dialog's second-loan gap** (D265, "Also found"). Moot in StalkleHeads
  once margin replaces loans there, and the base game allows only one loan.

### Risks

- **The balance tool and the game must measure the same rules.** M0's borrowing is the
  tool's own approximation. After M2 the tool calls `MarginRules` and the real step 0
  instead, and M2 repeats M0's runs. If the figures differ by more than the noise, the
  build's are the true ones and stalkleheads-tuning.md is updated.
- **Rejoin and host promotion** are where the loans needed fixes before (D104, D110).
  M3 tests both explicitly.

Size: about phase 2 (the loans) plus a balance pass.

---

## 12. Mockups

Character grids at the game's 640 x 360 picture: **106 columns × 30 rows** at font
size 12 ([ui-reference.md](ui-reference.md), design §7.1). Every figure is worked out
from the recommended numbers. Words that would be new on screen are explanation, not
flavor text; the owner may want to reword any of them.

A throwaway prototype also rendered these screens in the real game, by relabelling the
real loan widgets over a seeded StalkleHeads match. Those pictures were shown to the
owner in the session that wrote this study and are not in the repository (the
prototype drew 2x leverage figures from an earlier draft; the grids below are the
recommendation). The prototype was not merged.

### A. The Exchange with a margin account

The side panel's HOLDINGS page gains two lines and renames one. Nothing else on the
board changes; with Buy on margin switched on, BUY can spend buying power. The player started year 6 with 10,000
of equity, borrowed to the limit and bought MAFIA, FARM and GINK.

```
 Year: 6/10  | (the year's event)                                             | Can I Get a Yeehaw?
  BULL!!! +5%| (its effect)                                                   | needs other players

 EXCHANGE  MARKET  INDUSTRIES  COMPANY  MESSAGES                          HOLDINGS  RANKINGS  DESK
  SYM   NAME              PRICE  CHG   EPS   P/E  DIV HELD  [qty] BUY SELL     | CASH              $210
 - CONSUMER GOODS                +3%         15.2                              | NET            $10,000
  GINK  GinkgoPals           45   -9  3.84  11.7   0   30  [   ] BUY SELL      | MARGIN OWED     $5,000
  PLLW  My Pillow, Your     116  +52  5.29  21.9   2    0  [   ] BUY SELL      | BUYING POWER      $210
  SUBS  Unionized Submis     44  -15  3.65  12.1   0    0  [   ] BUY SELL      | EQUITY %           67%
 - ENERGY                        -7%         12.2                              | YOUR STALKS
  PGEN  PG&Enron             95   -6  7.78  12.2   3    0  [   ] BUY SELL      | SYM    HELD       SELL
  SPNG  Springfield Nucl     91    -  7.65  11.9   4    0  [   ] BUY SELL      | MAFIA   120 [ 120] SELL
  STRYK strYker!!!           40  +13  3.21  12.5   0    0  [   ] BUY SELL      | FARM     60 [  60] SELL
 - FINANCIAL SERVICES           -15%          9.5                              | GINK     30 [  30] SELL
  LORD  Landlords United     21  -75  2.60   8.1   0    0  [   ] BUY SELL      |
  MAFIA Mafia HUD Scam       76   +3  6.58  11.6   1  120  [   ] BUY SELL      |
  TEAM  Teamsters Pensio     35  -33  3.90   9.0   1    0  [   ] BUY SELL      |
 - FOOD                          +9%         12.7                              |
  FARM  Farm Fresh Fin...    72   +6  6.10  11.8   2   60  [   ] BUY SELL      |
  ...                                                                          |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
----------------------------------------------------------------------------------------------------------

 [ MARGIN   ]  Split: Video Chrome                                                  [Ready for New Year]
    Int $400
```

- **NET stays NET.** It is equity; the rankings already call it that.
- **MARGIN OWED** is the LOAN line renamed, still red, still hidden at 0.
- **BUYING POWER** is cash plus what could still be borrowed. Here the player is at the
  limit (5,000 owed is 50% of 10,000 of equity), so it equals cash.
- **EQUITY %** is equity as a share of holdings value (10,000 / 14,790), the number a
  call is about. Its tooltip says when a call comes and what clears one.
- **The bottom bar** keeps its three fixed lines: **MARGIN** on the button, the year's
  interest under it (8% of 5,000), the reminder line blank.

### B. The margin account dialog

The loan dialog, renamed, with the same boxes.

```
+-- Margin account ------------------------------------------------------------+
| Borrow against everything you own, up to 50% of your equity, so you can buy  |
| up to $150 of stalks for every $100 you own. Interest 8% a year, added to    |
| what you owe at year end. No minimum payment and no term. If your equity     |
| falls below 30% of your stalks' value at year end, that is a margin call:    |
| sell and repay until it is back to 40% by the next year end, or stalks are   |
| sold for you.                                                                |
|------------------------------------------------------------------------------|
| Owed $5,000 . equity $10,000 . stalks $14,790 . equity 67% (call below 30%)  |
| Buying power $210 . you may borrow $0 more                                   |
| Your stalks can fall to $6,843 before a margin call.                         |
| BORROW                                                                       |
| [                                    max 0 ]  [  Max  ]  [    Borrow      ]  |
| REPAY                                                                        |
| [                               any amount ]  [         Repay              ] |
| [                           Repay all ($210)                               ] |
|                                                          [     Close      ]  |
+------------------------------------------------------------------------------+
```

The last status line is the cushion. With 5,000 owed and 210 of cash, a call comes
when holdings fall below (5,000 − 210) / 0.7 = 6,843, a fall of 54% from 14,790.

### C. A margin call, on the board

After a crash in year 7: the player's three companies fell by 51-76%, and holdings
are worth 6,510 (MAFIA 120 × 34, FARM 60 × 35, GINK 30 × 11). The side panel's
EQUITY % line turns into **MARGIN CALL** in red (the theme's `Danger`), and the
reminder beside the button says what to do.

```
 Year: 7/10  | (the year's event)                                             | Can I Get a Yeehaw?
  bear... -31%| (its effect)                                                  | needs other players

 EXCHANGE  MARKET  INDUSTRIES  COMPANY  MESSAGES                          HOLDINGS  RANKINGS  DESK
  SYM   NAME              PRICE  CHG   EPS   P/E  DIV HELD  [qty] BUY SELL     | CASH              $390
 - CONSUMER GOODS               -38%          9.4                              | NET             $1,500
  GINK  GinkgoPals           11  -34  0.98  11.2   0   30  [   ] BUY SELL      | MARGIN OWED     $5,400
  ...                                                                          | BUYING POWER      $390
 - FINANCIAL SERVICES           -41%          8.0                              | MARGIN CALL        23%
  MAFIA Mafia HUD Scam       34  -42  3.01  11.3   0  120  [   ] BUY SELL      | YOUR STALKS
  ...                                                                          | SYM    HELD       SELL
 - FOOD                         -44%          9.9                              | MAFIA   120 [ 120] SELL
  FARM  Farm Fresh Fin...    35  -37  3.55   9.9   1   60  [   ] BUY SELL      | FARM     60 [  60] SELL
  ...                                                                          | GINK     30 [  30] SELL
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
                                                                               |
----------------------------------------------------------------------------------------------------------
  MARGIN CALL: repay $2,760 by READY, or stalks are sold.
 [ MARGIN   ]  Dividends $180 . Margin interest $400                                [Ready for New Year]
    Int $432
```

The figures: owed 5,000 plus 400 of interest is 5,400; cash 210 plus 180 of dividends
is 390; equity is 390 + 6,510 − 5,400 = 1,500, which is 23.0% of holdings (shown
truncated). To clear the call the player must sell S of stalks and repay S, where
(6,510 − S) × 0.4 = 1,500, so S = 2,760. The amount never changes during the window,
because prices do not move until the year ends.

BUY is refused while the call is open, with the reason "You have a margin call. Sell
and repay first." on the error line.

### B2. The dialog in a margin call

BORROW is hidden (nothing can be borrowed in a call), and the big button repays
exactly what the call needs, once the player has raised the cash by selling.

```
+-- Margin account ------------------------------------------------------------+
| (terms, as in B)                                                             |
|------------------------------------------------------------------------------|
| Owed $5,400 . equity $1,500 . stalks $6,510 . equity 23% (call below 30%)    |
| Buying power $390 . you may borrow $0 more                                   |
| MARGIN CALL. Sell stalks and repay $2,760 by the end of this year, to bring  |
| your equity back to 40%. If you do not, stalks are sold for you at this      |
| year's prices, largest holding first.                                        |
| REPAY                                                                        |
| [                               any amount ]  [         Repay              ] |
| [          Repay the call ($2,760)  (greyed until you have the cash)       ] |
|                                                          [     Close      ]  |
+------------------------------------------------------------------------------+
```

### D. READY with a call open

The existing confirmation (D53, `ConfirmPanel`), asked instead of the loan one. Never
a block: "Ready anyway" goes ahead, as the loan reminder does (game-rules.md §9.5).
As built it also lists the sale, one line per holding, from
`MarginRules.forced_sale_plan` (D311).

```
+------------------- ARE YOU SURE? -------------------+
| You have a margin call: your equity is 23% of your |
| stalks, and a call comes below 30%.                |
| If you ready now, $2,760 of stalks will be sold at |
| today's prices, largest holding first, and the     |
| money repays your margin, bringing your equity     |
| back to 40%.                                       |
| [      Go back       ]  [     Ready anyway       ] |
+----------------------------------------------------+
```

### E. The forced sale in the year in review

The player readied without selling. A new section at the foot of THE YEAR IN REVIEW,
under a bright rule (D254's `Dividers.major`), only when the player's account had
anything happen: a sale, a call, a wipe-out, or interest. Private: each player sees
their own.

```
  THE YEAR IN REVIEW                                                                    Year 8
  The Market: -4%  -> bear...      Market P/E 11.2   Year 9 sentiment -4%
  ----------------------------------------------------------------------------------------------
  (industries, as now)
  ----------------------------------------------------------------------------------------------
  (earnings surprise, disappointment, dividend cut, the desk, as now)
  ==============================================================================================
  YOUR MARGIN ACCOUNT
  Sold for the margin call    MAFIA  82 at 34         = $2,788
  Margin owed                 $5,400 -> $2,612        + interest $208
  Equity at year end          33% of your stalks      no margin call
  (the year's event and its effect, as now)
                                     [x] Don't show again
                                           Close
```

The sale is MAFIA, the largest holding (4,080 at year 7's prices), and 82 shares
because 2,760 / 34 = 81.2 rounds up to 82. That brought equity to 40% at year 7's
prices; year 8's interest (8% of 2,612) and a small fall left it at 33%, above the
call. Had the player been wiped out, the section reads "Wiped out: everything sold,
$N written off" and the player is bankrupt.

The bottom bar's message line after the year carries the same in one line, as it does
for loan interest now: "Margin call sale $2,788 . Margin interest $208".

---

## 13. Open questions for the owner

Each is an entry in [decisions.md](decisions.md) with the recommendation. All six were
accepted as recommended on 2026-11-29.

| # | Question | Recommended | Decision |
|---|---|---|---|
| 1 | Which option: (a) loans against holdings, (b) a margin account with calls, (c) automatic deleveraging, or none? And does it replace the loans in StalkleHeads? | (b), replacing the loans in StalkleHeads only | D265, **accepted** |
| 2 | The numbers: borrowing limit, maintenance, interest rate | 50% of equity (1.5x); call below 30%, cleared at 40%; 8% | D266, **accepted** |
| 3 | When a call is enforced, what is sold, and what being wiped out means | Fixed in the next window or sold at those prices, largest holding first; wiped out is bankrupt | D267, **accepted** |
| 4 | Does BUY borrow automatically, or only the dialog? | BUY borrows within buying power; the dialog can borrow too | D268, **accepted, amended**: off by default, switched on in the dialog; the first borrowing BUY asks |
| 5 | Should players be able to short? | No; (b) is the foundation if ever wanted, as its own study | D269, **accepted** |
| 6 | Are margin calls and forced sales announced to everyone, and do forced sales move prices through order flow? | Private to the player; yes, they enter flow like any sale | D270, **accepted** |

The pictures and grids use the words "Margin account", **MARGIN**, MARGIN OWED,
BUYING POWER, EQUITY % and MARGIN CALL. They are labels, not flavor, but they are new
on screen and the owner may prefer others.

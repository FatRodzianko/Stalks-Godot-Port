# UI Reference

## The target: a pixel-art terminal

> **On reference images.** Screenshots and photographs used while designing this
> are kept locally in `reference-images/` and are **deliberately not committed**:
> they came from image searches and the project does not hold the rights to
> republish them. Nothing here links to them, and nothing should — the look is
> described in words below and in decisions.md D40 precisely so that a fresh
> clone loses nothing it needs. If a reference ever becomes load-bearing, write
> down what it shows rather than committing the file.

The interface is a **pixel-art Bloomberg terminal**: dense monospace text on dark
panels, color-coded fields, everything on a character grid.

That is not a decoration choice, it is what makes the layout tractable. On a fixed
grid every layout question is *"how many characters wide?"* rather than *"how many
pixels?"*, which removes the whole class of proportional-width fitting problems.

| | |
|---|---|
| Reference resolution | **640 × 360** |
| Stretch | drawn into a 640 × 360 `SubViewport` in `Stage` (`src/ui/stage.gd`), enlarged by a whole number (decisions.md D96) |
| Font | **Terminus TTF** (OFL 1.1), `assets/fonts/` |
| Cell | **6 × 12 px** at font size 12 → a **106 × 30 character grid** |
| Headings | font size 24 → a 12 × 24 cell, exactly 2× |

640×360 scales by whole numbers to every common 16:9 resolution — ×2 to 720p, ×3 to
1080p, ×4 to 1440p, ×6 to 4K — so the art is never resampled. See decisions.md D40.

**Every dimension in the scenes is a whole number of pixels at this resolution**, and
most are multiples of 6. A `custom_minimum_size` of 30 is five characters. When
changing a column, think in characters and multiply by 6.

### Stalk names scroll rather than abbreviate

The name column holds about twelve characters and eight of the ten names are longer
than that. The board still shows the **full name**: the names are the funniest thing
in the game, so they are not abbreviated away.

A name that does not fit **scrolls on hover**, and **clicking pins the scroll** so it
can be read without holding the mouse still. Clicking again releases it. A name that
fits never moves, so most of the board is still. This is `MarqueeLabel`
(`src/ui/widgets/marquee_label.gd`), and it scrolls by whole characters — authentic
to a ticker display, and exact on a monospace grid with no sub-pixel blur.

`StalkDefinition` also carries a **`ticker`** field (`BERRY`, `STRYK`, `PGEN`). The
base game's board does not display it; the StalkleHeads screens do (EXCHANGE,
COMPANY, the side panel's compact holding rows). Populated for all ten stalks.

---

# The original's layout

Read out of the original Unity project: `Scenes/Gameplay.unity`,
`OfflinePrefabs/GameplayPrefabs/StalkListItem.prefab`,
`Resources/Prefabs/PlayerPrefabs/StalksOwnedListItem.prefab` and
`PlayerRankingsListItem.prefab`.

**Why this exists.** The port follows the original's *layout decisions* — what
information exists and where it sits — because those came from designing and playing
the game. It does not follow its *construction*: managers reaching directly into text
fields, prefabs wired by dragging, UI state duplicated from game state. See
decisions.md D39.

This file is the answer to "what goes where". Consult it instead of guessing.

---

## The playing screen

```
┌─ TopBarPanel ─────────────────────────────────────────────────────────────┐
│  YearText          SpecialEventPanel                     YeehawButtonPanel│
│  "Year: 0/10"      ├ SpecialEventText  (flavour)         └ YeehawButton   │
│  BearOrBullText    └ SpecialEffectText (which stalk,        "Can I Get a  │
│                                         how much)            Yeehaw?"     │
├─ MainGameplayPanel ───────────────────────────────────────────────────────┤
│ AvailableStalksPanel      │ StalksOwnedPanel         │ PlayerRankingsHolder│
│ "Available Stalks"        │ "Your Stats"             │ "Player Rankings"   │
│                           │  Cash on Hand: N         │                     │
│ StalkBoardHeader          │  Networth: N             │ PlayerRankingsHeader│
│  Name of Stalk            │                          │  Player Name        │
│  Price Per Share          │ "Your Stalks"            │  Player Networth    │
│  Bull Dividend            │ StalksOwnedPanelHeader   │  Ready Status       │
│  Bear Dividend            │  Name of Stalk           │                     │
│  Yearly Change            │  # Owned                 │ PlayerRankingsContent│
│  (buy area)               │  Sell Stalks             │  rows               │
│                           │                          │                     │
│ StalkListContent (rows)   │ StalksOwnedContent (rows)│                     │
├─ BottomBarPanel ──────────────────────────────────────────────────────────┤
│  (empty)   │ DontForgetText        │ GoalOfGameText      │ Ready button    │
│            │ "Don't forget to pay  │ "This is Year 0…"   │ "Ready for New  │
│            │  your loan!"          │ ErrorMessageText    │  Year"          │
└───────────────────────────────────────────────────────────────────────────┘
```

Proportions from the original: the stalk board is the widest column, the middle is
narrower, player rankings is narrowest.

---

## Row structures

**Available Stalks row** (`StalkListItem`):

| Node | Shows |
|---|---|
| `StalkName` | Display name |
| `PricePerShare` | Current price |
| `BullDividendPerShare` | Dividend in a bull year |
| `BearDividendPerShare` | Dividend in a bear year |
| `YearlyChange` + `YearlyChangeArrowImage` | The base move, with a direction arrow |
| `BuyInputField` + `BuyButton` | The buy control |
| `BankruptPanel` > `BankruptText` | Overlay reading "bankrupt!!!" |

Note the yearly change has **a number and an arrow image** beside it.

**Your Stalks row** (`StalksOwnedListItem`):

| Node | Shows |
|---|---|
| `StalkOwnedListNameOfStalkText` | Display name |
| `StalkOwnedListNumberOwned` | How many held |
| `SellStalkInput` + `SellButton` | The sell control |

No price column — the price is on the Available Stalks board.

**Player Rankings row** (`PlayerRankingsListItem`):

| Node | Shows |
|---|---|
| `PlayerRankingsName` | Player name |
| `PlayerRankingsNetworthText` | Net worth |
| `PlayerReadyStatusImage` | A colored dot: ready or not |

**Port addition (D336):** hovering a ranking row's name or net worth shows the
name and tags, then which stalks the player owns - full names in the base game,
tickers in StalkleHeads - never how many shares. The same `RankingRow` is used on
the board, the StalkleHeads side panel's RANKINGS and the game-over rankings, so
all three show it. The original had no such tooltip.


---

## The StalkleHeads playing screen (port only)

**Not in the original.** StalkleHeads is the port's second mode
([stalkleheads-design.md](stalkleheads-design.md) §7). Its playing screen is the base
one above with the three panels of `MainGameplayPanel` replaced by tabs (four, then PERFORMANCE, D458, MESSAGES, D192, and MUSIC, D291); the top
and bottom bars hold what the base game's hold (decisions.md D180), set out so
the two mirror each other (D371, "The bars" below).

```
┌ top bar, as above ─────────────────────────────────────────────────────────┐
│ [EXCHANGE] [MARKET] [INDUSTRIES] [COMPANY] [PERFORMANCE] [MESSAGES ■] [MUSIC] [HOLDINGS] │
│ EXCHANGE:                                                                  │
│  SYM  NAME      PRICE  CHG   EPS  P/E  DIV HELD [qty] BUY SELL ║CASH $9,467 ║
│  - CONSUMER GOODS       +3%       14.2                         ║YOUR STALKS ║
│  CONA Consumer G  136    +7 10.26 13.3    3    0 [   ] BUY SELL ║FODB 5 [] SELL║
│  ...                                                           ║ (bright frame)║
├ bottom bar, as above ──────────────────────────────────────────────────────┤
```

**Column widths on the EXCHANGE board**, in characters of the 6 x 12 grid:
SYM 6, NAME 16 (scrolls on hover), PRICE 7, CHG 5, EPS 7, P/E 6, DIV 5, HELD 6, then
the trade box: quantity 5, BUY 5, SELL 6. An industry heading starts with a marker,
2 characters, `-` open or `+` closed; a company line has no marker column (D371).
SELL is grayed, not hidden, when nothing is held. HELD shortens a count too long
for it ("12.3K") and its hover gives the whole number. The sorted column heading
carries the sort mark, a small white triangle, after its caption, in a space a
right-aligned heading always keeps, so nothing moves. Each heading is drawn as a cell
with a faint line down its right edge and 2 pixels of margin either side of its
caption, lit under the mouse (decisions.md D186). A header, a
group line and a company row are one scene (`CompanyRow`), so the columns line up.
A bankrupt row hides CHG and writes BANKRUPT across PRICE and CHG.

**The side panel** is 27 characters wide, 174 px with its padding, frame and scroll
bar, **the same on all three pages** (D371), in a bright one-pixel frame:

- **HOLDINGS**: cash, net, loan, then one line per company held under the headings
  (move), SYM, HELD: the year's move mark 2, ticker 6, count 6, a box 7 and SELL 6.
  The mark is a large triangle for a surge or crash, a small one for an ordinary
  move, a bar for a flat year; green and up, red and pointing down. Listed in the
  order bought; a click on a heading sorts, a third click returns to that order.
  The first heading is a three-part sprite (up, flat, down) until the list is
  sorted by move, and then the ordinary sort mark alone (D372).
- **RANKINGS**: PLAYER (what is left), NET WORTH 11, READY 6. PLAYER and NET WORTH
  sort.
- **DESK**: THE DESK under STRATEGY 12 and RETURN 15, SHORT INTEREST under SYM 7
  and SHORT 20, both striped and sortable, then CHATTER: an entry per desk
  when its three traders said the same line, its role over the line, and
  otherwise an entry per trader, its name over its line. Every ticker in a
  line is a link to its company (D442).

Money and counts too long for their cell are shortened to K, M, B, T or Q, cut and never
rounded up, with the whole figure in the hover. Open on EXCHANGE always, in a column the board leaves free; on the
other tabs only after one of its buttons is pressed, **over** the tab's right-hand
side, and closed again by the same button or a change of tab (decisions.md D183,
D184). On DESK a bright rule sits over SHORT INTEREST and over CHATTER, and a dark
one between two chatter entries (D254). Its three buttons, HOLDINGS, RANKINGS and
DESK, span the panel's width exactly, each widened in proportion to its own width
(D340).

**MARKET**, in two halves (decisions.md D189). Left: mood and bull years, index
level and move, market P/E and its change, breadth, the bond's rate and its change under the caption "BERRY BONDS" with the note "FROM DIE HARD" (D397; D392,
D393; ruled and striped lines with no heading line, D394; columns 12, 7, 6 characters, a 1-character gap, then the note); the index by year (a drawn line, at least 38 characters wide and 7 tall,
D188). Right, scrolling on its own: the year's news; the mood of each year as B
(bull) or b (bear); the year in review, laid out narrow - next year's momentum alone under the title (D396),
the industries in two columns, each outlier's caption above its company and figure.
Bright green rules (`SectionRule`) divide the three sections; ordinary, not tight,
line spacing (D190). A bright rule also divides the left half's figures from INDEX,
BY YEAR (D254).

**INDUSTRIES**: one line per industry (this year, three years, standing, average
P/E, revenue share and a bar, member count), striped, under headings that each
sort the table; MARKET SHARE is one heading over the percentage and the bar
(D371). Column widths: 19, 9, 7, 10, 9, 7 + 11, 11. Click a line for its by-year chart (22
wide, signed: bars green above zero and red below, decisions.md D187) and its companies' shares, each with a trade box.
A bright rule divides the table from the chart and the industry below it. **Only
the right-hand column scrolls**, from WITHIN THE INDUSTRY down; the table and the
chart stay put (D254). In that column a dark rule sits over FROM THE HEADLINES and
over INDUSTRY REPORT.

**COMPANY**: the title line (COMPANIES, `<`, the name, `>`) is pinned; the rest
scrolls. **COMPANIES** opens the list of every company over the tab's left side,
below the title line (SYM 6, NAME (* OWNED) with `*` before each company you own,
NPC 5: how many desk traders hold it; click a heading to sort); `<` and
`>` walk the companies in the match's order; ticker (6), industry (20) and earnings
regime ("SLOWING, 1st year"), then "HELD N" and a trade box; the company's description,
whole, however many lines it takes; buttons TABLE, PRICE, SALES, MARGIN, PER SHARE,
P/E choosing what the earnings area shows (D188): five years of revenue, expenses,
profit, margin, earnings per share, price and P/E, with `^split` under a year it split
(TABLE, the default, drawn as a lined, striped grid, D307), or a drawn chart of the whole match the same size - price
candles without wicks, revenue and profit bars, a margin line, earnings and dividend
per share bars, P/E against the industry's; per-share charts split-adjusted; each
year as wide as with the whole match drawn (at most 20 years), so the chart grows
rightward rather than stretching its first years, its bottom line ending at the
latest year and on the same pixel row as the line under the ledger's Total (D264), its
axes written as text like the industry chart's, `|`, `+` and `-` with the values beside them (D338); the ledger
"why the price moved", whose first line gives the price move as a percentage; earnings yield against BERRY BONDS' rate (D395); investors by name; which
of the desk's traders traded it last year, as a table (TRADER 30, LAST YEAR 10,
NOW 10, framed heading; TRADER and NOW sort); its short interest. Bright rules divide the sections:
under the pinned title line, under the name line and description, under the
earnings, ledger and yield, and under NEWS; a dark rule divides two traders in the
NPC table (D254).

**A failed company's page** (D405) stops at the year it failed. Its name on the
title line reads "NAME - BANKRUPT" in `DangerHeading`, the Theme's red heading, in
place of `SubHeading`. It has no trade box; the line keeps its height. The table,
the charts and the ledger are the failure year's in every later year.

**The BERRY BONDS page** (D403) is the same page with the bond's own content. Its
buttons are TABLE and RATE. TABLE is the same grid, headed BERRY BONDS, with two
lines, Rate and Paid/stalk, for the last five years it paid; RATE is the rate as a
line over the whole match. Where the ledger stands is THE RATE: Last year, This
year and Change as three lines of the ledger's striped table, then one faint
sentence saying what the rate follows. It has no yield line and no NEWS.

**The My Mutuals page** (D406) is built the same way. Its buttons are TABLE and
PRICE. TABLE is the grid, headed MY MUTUALS, with three lines, Price, Change and
Dividend, for the last five years, and `^split` under a year its price split;
PRICE is the price as a line over the whole match, adjusted for the fund's own
splits (D409); in a split year THE PRICE's "This year" is the price before the
split. Where the ledger stands is THE
PRICE: Last year, This year and Change, then one faint sentence. Under them is
COMPANIES IN THE FUND, a table of every living company (SYM 6, SHARE 10, PRICE 10,
the last two right-aligned, a dark rule between two lines), the largest share
first. Its three headings sort by a click (D408), and SHARE is marked as it
opens.

NPC ACTIVITY is filled on both of those pages as on a company's (D407): the
Indexer traders pick the fund, the Panic traders the bond in a bear year. The
short interest line under it is a company's only.

**Tables** (D371). Every table on these tabs has a heading line, and every line
of a table is one widget, `CellRow`, given the table's column widths in
characters. Three things are the same on all of them:

- **Padding.** A heading, a plain line, a selected line and a striped line all
  have 2 px left and right, so a heading's cells stand exactly over the lines'
  cells and selecting a line moves nothing.
- **Headings.** Each caption is a cell with a faint line down its right edge. One
  that sorts lights under the mouse and says "Click to sort." in its tooltip.
  It shows the plain cursor, not the pointing hand (decisions.md D423). The sorted one is bright and carries the sort mark: the
  small white triangle, pointing up for smallest first and down for largest
  first. A figure column's first click puts the largest first; a name column's,
  A to Z.
- **Lines.** Plain, or (INDUSTRIES, THE MARKET's five lines (D394), the MUSIC list, THE DESK, SHORT INTEREST,
  the COMPANIES list (D373), the ledger "why the price moved" with its Total, and the news panel's year
  in review, D372) ruled and striped: a dark line under each and every other one shaded, the
  Company tab's earnings grid colors. A selected line is a solid band.

**Under the mouse** (D423 to D427). Two rules, for every screen:

- **Anything that takes a click lights while the mouse is on it, and shows the
  plain cursor.** A row, an industry line, a track in the MUSIC list, a line
  under YOUR STALKS and the event box at the top fill with the band a selected
  line has. A sortable heading lights green. The light covers the whole row or
  box, and shows only while the mouse is on the part a click acts on: an
  Exchange company row lights over its SYM and NAME, which open the company,
  and not over its figures or its trade box.
- **The pointing hand is for links only:** underlined text that opens
  something, made with `CellRow.set_cell_link`. Nothing else sets it, and
  `tests/unit/test_row_hover.gd` fails if another file does.

Two things do not light, on purpose: a selected line, and a bankrupt company's
red row. Over a term the glossary has, the cursor is the system's help cursor
(D423).

A new clickable row gets this by being a `CellRow` with `set_clickable(true)`.
The hover styles are `TableLineHover`, `TableRowHover`, `CardHover`,
`HeaderCardHover` and `PanelHover`; each is its rest style with the fill
added and the same padding, so lighting a row moves nothing.

To change how tables look, change the Theme's `TableRow`, `TableRowSelected`,
`TableLine`, `TableLineStripe`, `TableLineSelected`, `HeaderCard` and
`HeaderCell` variations, the hover styles above, or `CellRow`; never one
table.

**The bars** (D371, and D381 for the base game). In both games the top and bottom bars are set out
to the same three widths, so their dividers line up: the year box over the loan
box (94 px), the event strip over the messages box (404 px), the YEEHAW box over
READY (128 px). The year is written at 16 px and its box is sized for "Year:
99/99", so it never changes width. The heights differ, 47 px above and 60 below,
because the bottom bar reserves room for the loan box (D63). In a match with
no loans and no margin the bottom-left box is empty.

**Dividers** (D254) are two `HSeparator` theme type variations, never a color on a
node: `SectionRule`, bright green, 13 px tall, between sections; `MinorRule`, dark
green, 2 px, between the items of one list. A rule built in code comes from
`src/ui/dividers.gd`.

**PERFORMANCE** (decisions.md D458, figures in game-rules.md §17): the player's own
stalks, what they cost and what they made. Top line: NET WORTH, RETURN, MARKET and
DIFFERENCE, captions `Faint`, and the buttons BY STALK and BY INDUSTRY, which choose
the table. Both tables are striped lines under sortable headings, opening by WORTH,
largest first. Their last nine columns are the same: COST 10, WORTH 10, GAIN 10, % 7,
SOLD 9, DIV 8, THIS YR 10, TOTAL 10, WEIGHT 8. BY STALK has SYM 6, HELD 6 and AVG
PAID 10 before them, BY INDUSTRY one of 22. Six lines show and the rest scroll; Total
stays under them, drawn as the next line. A stalk sold out keeps its line: HELD 0, AVG
PAID to % blank. Clicking a stalk's line opens its Company page; an industry's does
nothing. Below a bright rule: a line chart (NET WORTH: You, Market; or PAID VS WORTH:
Worth, Paid), the signed bars STALK GAINS, BY YEAR (a bar's hover splits it into prices and
dividends), and SUMMARY (15, 7, 11): Largest,
Industries, Best, Worst, and Interest paid once there is some. Side panel shut, and
over the tab when opened.

**MESSAGES** (decisions.md D192): private messages between the players. The tab's
button ends in a 6 x 6 square, the rankings' ready-dot shape: gray with nothing
unread, yellow while any conversation has an unread line. On the right, 128 px
wide so it stands over the READY box (D372), PLAYERS: every player including you ("(you)" after your name,
"(away)" after a player who has dropped), each a button ending in the same square
for messages from that player. Under the players come **CHAT ROOMS** (D279-D286)
and the **DESK** traders (D261). Clicking a name opens its chat on the left: a bar
across its top (D275) with a framed square (a Steam portrait, a first letter, "A"
for ALL PLAYERS and rooms, or the desk's robot), the name, and a faint word such as
"(blocked)" ("Notes - only you see these" for your own name), then the history in a
dark bordered box (D276), oldest first, "Name: text" per line with your own lines muted and written "You",
scrolling to the newest; then the message box and SEND. After Enter or SEND the
cursor stays in the box (D198). A refusal shows in red under
the box as "Not sent: " and the reason, and the text stays. A second name opens a
second chat beside the first; a third replaces whichever was used less recently.
With no chat open, a faint line says how to open one. Text is plain printable ASCII,
200 characters at most (D193).

**ALL PLAYERS** (D195) heads the list whenever anybody else is in the match: a
chat whose every message goes to everybody else, with its own square and the
name "All players" on its bar. **Blocking** (D196, D284): a chat with one other
player has **BLOCK** on its bar, and **UNBLOCK** once pressed; a right-click on the
player's name offers Block or Unblock too. A blocked player's name in the list is
gray (theme variation `BlockedName`) with "(blocked)" after it, and their chat's
bar says "(blocked)". Notes, traders and rooms have no BLOCK; a room's bar has
LEAVE instead. **Chat rooms** are made and managed from a right-click menu on the
list (Create Chat Room, Members..., Leave Room); offline there are none.

**Capitals.** Captions and phrases on the StalkleHeads screens start with a capital
("Index level", "Year 2", "Biggest profit growth"); all-capital headings and
buttons stay so; the mood words keep the original's `BULL!!!` and `bear...`
(decisions.md D185).

**The year's news has one set of colors everywhere it shows** (the top strip, the Market tab's THIS YEAR'S NEWS and the news panel; D398): the headline red (`EventFlavour`), the news text under it the ordinary white, and each line or part that says what something did green for a rise and red for a fall (`Palette.for_change`). A short squeeze's sentence is the color of its lift, and each squeeze line (fires, "Short squeeze over", "Short squeeze holds") is the color of its own figure. Where effects are lines one under another they are a `ColoredLines` (`src/ui/widgets/colored_lines.gd`); the strip's one line, cut with "…", is an `EffectLine` (`src/ui/widgets/effect_line.gd`), one `Label` a part with no gap. Do not join effects into one `Label`: it has one color. On the Market tab and in the news panel the company such a line names is a link to its page, underlined in the line's own color (`NewsEffectLine`, D444); in the panel the click also closes the news. The strip has no links: the whole of it opens the panel.

**The news panel** gains the year in review above the event, with a line between its
sections, and widens to 480 px. The market line and the industries share a three-column grid (D344). Under the market line a second line says what carries into next year: "Year 7:", the momentum under the move, and BERRY BONDS' rate from last year's to this year's under the P/E (D396). The outliers, under
their own title STALKS IN FOCUS and a bright rule, and YOUR MARGIN ACCOUNT are striped
sentences off that grid: caption, colon, then each part right after the last (D372). On the Market tab's narrow copy each outlier is two lines, the caption and then the name with its figure two spaces after it; a name too long for the line is shortened with "…" (D375). Clicking the year's event in the top strip opens it. A dark rule parts the news from Don't show again (D379).

**Tooltips** on every financial term (column headings, the Market figures, the
Company lines, the ledger) give a short definition (`src/ui/term_tips.gd`), wrapped
at 36 characters, on an opaque panel with a bright border, its corner under the
pointer. Since D309 every tooltip in `src/`, in both games, is wrapped the same way
by `TermTips.fit`, and a test checks it. Hovering a holding row shows the
company's full name and its move over the last year, in both games (D310, D314),
then what was paid each and the gain or loss, colored by its sign (D458).

---

### The margin dialogs scroll when they must

The news panel (D379), the wipe-out report, the report of what a margin call
sold, and the ARE YOU SURE? question each hold a `FittedScroll` (`src/ui/widgets/fitted_scroll.gd`):
the list of holdings, the list of sales, or the list under the question is as
tall as its content until the picture has no more room, then scrolls, with the
words above it, the totals and the buttons still in view. The wipe-out
report's holdings are striped, and its totals start under a bright rule. The
sale report's lines are centered, as the same lines are under READY's question. The MARGIN dialog's eight figures are striped by
turns with the table kit's line styles. decisions.md D376.

The wipe-out report is 436 px wide: 430 px of words over a table of a 90 px
name column, two 60 px money columns and a 66 px change. A figure too long for
its column is shortened with `Palette.short_money` ("$24.3M"), a share count
over 99,999 with `Palette.short_number` ("x69.0B"). The name column widens,
in every row alike, when a holding carries a note ("x96, x192 after split").
decisions.md D377. The words above the table shorten their figures by the same
rule, and anything shortened, in the words or the table, gives the whole
figure on its hover (D378).

## Loans

Loans live in `LoanArea`, an overlay, plus a persistent nag in the bottom bar.

- **Bottom bar:** `DontForgetText` — *"Don't forget to pay your loan!"*
- **`WouldYouLikeALoanPanel`** — *"Would you like to learn about our loans?"*, with
  `LearnAboutLoanButton`, `TakeOutLoanButton` and `EnterLoanAmountPanel`
- **`LoanInfoPanel`** — the terms, verbatim from the original:
  - *"Loan Terms:"*
  - *"You can take out a loan up 25% of your net worth. The minimum loan is $100.
    Terms are 10 years and 6% interest…"*
  - *"Penalties for missed payments: 1st missed payment: 10% added to loan balance…"*
  - `MaxLoanText` — *"The max loan you can take out is: "*
  - `MinPaymentText` — *"The minimum payment for the loan would be: "*
  - `ClosePanelButton`
- **`LoanTakenOutText`** — *"Congratulations on your loan of: "*
- **`LoanBalanceArea`** — *"The remaining balance on the loan is X with Y…"*
- **`LoanPaymentPanel`** — `CurrentMinPaymentText` (*"Your minimum payment is: "*),
  `PayLoanInput`, `PayLoanButton`, `PenaltiesText`, and `DidNotPayLoanText`
  (*"You haven't paid your loan yet. If you do not pay, you will be penalized."*)

---

## The title screen

Four buttons across the top, and **one fixed panel size behind all of them** so
that the heading, the tab bar and the quit button never move as you click
between them (decisions.md D86).

| Tab | Holds |
|---|---|
| **SINGLE PLAYER** | Your name, game, years, starting cash, loans (margin in StalkleHeads), seed, **START** |
| **HOST ONLINE** | Game name, game, years, starting cash, max players, loans (margin in StalkleHeads), invite only, seed, **HOST ONLINE** |
| **JOIN GAME** | The lobby list, with a search box and REFRESH. Loads when the tab is opened |
| **SETTINGS** | Sound, music, resolution, fullscreen, CRT, Colorblind Mode, Jiggle Physics, news, margin |

Single Player and Host Online are **one panel**, not two. Years, starting cash,
loans and seed are settings of the match and identical either way; what differs
is hidden. An online game takes your display name from Steam (D66), so the name
field is single-player only; a solo game has no second player, so the limit and
the privacy toggle are online only.

`QUIT TO DESKTOP` sits below the panel, outside it, as the original's did.

The version number (`v1.0.0`) is in the bottom right corner, in the `Faint` style
(D445).

**The development overlay** (`DevOverlay`) is pinned to the top-left corner in
debug builds only, and holds the direct host/join form that used to be on the
Join panel: Host (address), Port, a button naming the game HOST opens (Stalks
Stalks Stalks or StalkleHeads, switched by clicking it, D194), then HOST and JOIN.

## The icon

`icon.svg` at the project root: a green line graph on a dark rounded square,
hand-written, three elements. The stroke is `#6ee7a0`, the same bull green the
board uses for a price that went up, so it belongs to the palette rather than
sitting beside it. Change one and change the other.

It becomes the `.exe` icon through `config/icon` in `project.godot`; see
[exporting.md](exporting.md).

## Other screens

- **`GameOverPanel`** — `GameWinnerText`, `DidLocalPlayerWinText`,
  `EndGameMessageText`, `BackButton`. The port has a fuller result screen with
  final standings and a year-by-year history (D73), and a button that plays a
  finished match on: JUST ONE MORE TURN alone (D308); online the host decides,
  and a client may Request to Play On (D332)
- **`EscMenuPanel`** — `ResumeGame`, `SettingsButton`, `ExitToDesktop`, and a
  settings menu with a fullscreen toggle, resolution, and a volume slider.
  **Built 2026-11-16** as `PauseMenu`, showing the same `SettingsPanel` widget
  the title screen does, exactly as the original reused its settings panel

---

## Where the port differs

Three places. **Two were chosen; the first was not** — it is here because this is
where a reader looks for it, not because anybody decided it.

1. **Resizable — but by accident, not by choice.** The original explicitly disabled
   window resizing (`resizableWindow: 0`). The port's window resizes because `true` is
   Godot's default for `window/size/resizable` and nothing ever set it; there is no
   decision behind it and `project.godot` does not mention it. An earlier version of
   this list presented it as a deliberate improvement, which was wrong. The layout
   *does* survive resizing, because it is built from containers on a character grid —
   but that is a property of the layout, not evidence that anybody chose the policy.
   **Decided 2026-11-16: fix the window, as the original had it**, with a resolution
   dropdown instead. Done: `project.godot` sets `window/size/resizable=false`
   (decisions.md D83, D85); see original-game-audit.md §17.3 and §17.10 for the
   reasoning.
2. **Rejections are visible.** The original showed
   *"You do not have enough cash for this purchase."* in the bottom bar but also let
   a purchase fail silently in some paths. The port disables the control as you type
   and always gives a reason (game-rules.md §11).
3. **No duplicated state.** The original's UI held its own copies of values that the
   network layer pushed into it. The port's widgets render from the simulation and
   own nothing.

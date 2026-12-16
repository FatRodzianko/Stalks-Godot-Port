# Text slots: the `{words}` the game fills in

Some of the words the game shows are written ahead of time with gaps in them:
`Bought {shares} shares of {company}.` The word in braces is a **slot** (the
news code calls it a **token**, which means the same thing). When the line is
shown, the game replaces the slot with a fact from the match, so the player
reads `Bought 40 shares of My Pillow.`

This page lists **every slot, in every kind of text that has them**, what each
one becomes, and the traps. Everything here is StalkleHeads; the base game's
text has no slots.

## Rules that hold everywhere

- **Type a slot exactly**: lower case, braces, no spaces. `{Company}`,
  `{compnay}` or `{ company }` is not a slot.
- **Use only the slots that kind of text fills** (the tables below). A slot it
  does not fill would reach the screen as written, braces and all, so the
  tests refuse it and name the line. A StalkleHeads match leaves out a news or
  chat line with this mistake, and when the game is run from Godot it lists the
  line on screen as the match starts (decisions.md D439, D440).
- **A slot with nothing to fill it comes out empty.** For example, chatter's
  `{bought}` in a year the trader bought nothing. The notes under each table
  say when that happens. Write those lines so they still read well, or avoid
  the slot there.
- **Nothing a player typed is ever put in a slot.** Every value comes from the
  game.
- **Money and percents arrive already formatted** (`$1,234`, `+7%`). Do not
  add a `$` or a `%` yourself.

## Where each kind of text lives

| Text | File | Field | Code that fills it |
|---|---|---|---|
| Market news | `src/data/news/market.tres`, list **Market News** | `text` (the `headline` takes no slots) | `YearEventText.of` |
| Industry headlines | one file per industry in `src/data/news/` (`tech.tres` and so on), **Industry Reports** | `text` | `NewsSelector._select_reports` |
| Company news | `market.tres` and `companies.tres`, **Company News** | `text` | `NewsSelector` |
| Whispers | `market.tres`, **Whispers** | `text` | `NewsSelector` (the whisper round) |
| NPC chatter | each trader's own file in `src/data/traders/` (`chatter_bought` and the other `chatter_` fields); a news file's **Chatter** list can also hold lines for every trader of a strategy (none ships) | `chatter_` fields, or `text` | `NewsSelector._select_chatter` |
| The short squeeze | `src/data/squeeze/short_squeeze.tres` | `flavour_text` | `YearEventText.of` |
| Desk-trader chat replies | `src/data/chat/*.tres` | `text` | `NpcChatResponder` |

How to edit these files is in [development.md](development.md), under "Writing
StalkleHeads news" and "Desk-trader chat replies".

---

## News

The slot names are constants in `src/sim/news_selector.gd` (`COMPANY_TOKEN`
and the others). The check is `ContentLibrary._validate_news`.

| Slot | Becomes |
|---|---|
| `{company}` | A company's name, as on the board: `My Pillow` |
| `{industry}` | An industry's name. In a line about a company, that company's industry |
| `{trader}` | A desk trader's name: `A. Value` |
| `{bought}` | The tickers a trader bought that year, in board order, joined by `, `: `GNKO, PILW` |
| `{sold}` | The tickers it sold |
| `{shorted}` | The tickers it sold short (short sellers only) |
| `{covered}` | The tickers it bought back to close a short (short sellers only) |

Which kinds of text take which slots:

| Text | Slots | Notes |
|---|---|---|
| Market news, `text` | `{company}`, `{industry}` | Filled from the line's **target**. With a target company, `{company}` is its name and `{industry}` its industry. With a target industry, only `{industry}` is filled: `{company}` would show as written. With no target, neither is filled. **The tests do not catch these two cases yet**, so only use a slot the line's target fills. |
| Market news, `headline` | none | |
| Industry headline | `{industry}` | The industry the headline is about |
| Company news | `{company}`, `{industry}` | The company the line was drawn for, and its industry. A line for "any company of an industry" gets the company it was drawn for |
| Whisper about an industry | `{industry}` | Optional. The words need not name the industry: resting the mouse on a whisper always shows a plain sentence naming what it is about, such as "Energy will fall sharply" (decisions.md D319) |
| Whisper about a company, a squeeze or a crash | `{company}`, `{industry}` | The company the rumor is about, and its industry |
| NPC chatter | `{trader}`, `{company}`, `{bought}`, `{sold}`, `{shorted}`, `{covered}` | `{company}` is the company the trader's rule picked that year, and is empty when it picked nothing. Each ticker slot is empty when the trader did nothing of that kind. A short seller's `{bought}` and `{sold}` are always empty: use `{shorted}` and `{covered}` instead (D255) |
| The short squeeze, `flavour_text` | `{company}` | The squeezed company |

Examples:

- Company news: `{company} beats its numbers again.`
- Industry headline: `{industry} has its worst year in a decade.`
- Chatter: `Sold {sold}, bought {bought}.` shows as "Sold GNKO, bought PILW."

---

## Desk-trader chat replies

Which slots a reply may use depends on its **topic**, the kind of question
it answers. The code's list is `NpcChatLine.slots_for` in
`src/data/npc_chat_line.gd`, and `NpcChatContent.validate` checks it.

A chat line's **conditions** (`mood=bear` and the like, D368) are not slots:
they decide whether the line is said, and never appear in it. They are in
npc-chat-feasibility.md §5.6.

| Slot | Becomes | Topics |
|---|---|---|
| `{trader}` | The trader's name | every topic |
| `{player}` | The name of the player who sent the message | every topic |
| `{company}` | A company's name. LAST MOVE: the company it traded. HOLDINGS: its largest position by value. COMPANY: the company asked about. TIP: what its own rule would buy. MY TRADES: the player's latest trade this year | LAST MOVE, HOLDINGS, COMPANY, TIP, MY TRADES |
| `{shares}` | A number of shares, as a bare number (`40`) | LAST MOVE, HOLDINGS |
| `{industry}` | The company's industry | COMPANY, TIP |
| `{price}` | The company's price, written as money (`$1,234`) | COMPANY |
| `{mood}` | The last year's mood: `bull` or `bear` | MARKET |
| `{move}` | How much the market index moved in the last year, signed: `+7%`, `-12%`, `0%` | MARKET |
| `{gainer}` | The company whose price rose the most in the last year | MARKET |
| `{gainer_move}` | How much it moved: `+38%` | MARKET |
| `{loser}` | The company whose price fell the most in the last year | MARKET |
| `{loser_move}` | How much it moved: `-61%` | MARKET |

GREETING, WHO ARE YOU, STRATEGY, SIGN OFF, NOT UNDERSTOOD and OFF TOPIC take
only `{trader}` and `{player}`.

### MARKET's year slots

`{mood}`, `{move}`, `{gainer}`, `{gainer_move}`, `{loser}` and `{loser_move}`
describe **the last year played**, the same year the trader's mood answer is
about. Added on 2026-12-01 (decisions.md D298).

- **The case already tells you the mood.** A Bull line is only said after a
  bull year and a Bear line after a bear year, so `{mood}` is rarely needed.
  It is there for a line that wants to say the word.
- **Gainer and loser** are chosen from the companies that were trading at the
  start of that year. A company that went bankrupt during the year counts as
  `-100%`, so it is the loser. When two companies tie, the one higher on the
  board wins. In a year when every company fell, the "gainer" is the one that
  fell least, so `{gainer_move}` can be negative. Write gainer lines so they
  still make sense then (for example "best of a bad lot").
- **The moves are price moves** over the year, measured before any split that
  year, the same figure the company news is chosen by
  (`NewsSelector.company_move_percent`). Dividends are not included. `{move}`
  is the index's move (`EarningsYearResult.index_move_percent`): the change
  in the total value (price times shares) of those companies, before splits
  (decisions.md D383), which is also what decides bull or bear.
- **Before year 1 has been played there is no last year.** A player can still
  ask about the market, and the answer is a Bull line, as with the market news
  in year 1. In that case **any line using a year slot is skipped**, so the
  trader says one of its Bull lines that has none. **If it has no such line,
  it answers with a STRATEGY line** (how it trades) instead (decisions.md
  D438), so every MARKET line, Bull or Bear, may use year slots.

Examples:

- MARKET, Bull: `Index up {move}. {gainer} led at {gainer_move}.`
- MARKET, Bear: `Down {move}. Stay away from {loser}.`
- MARKET, Bull, with no year slot: `Early days. Looks good.` Optional. It can
  be said before year 1, and also after any bull year.

### The other chat slots

- **A slot with no value is never shown as written.** The line is left out, and
  the trader uses another, or its STRATEGY line if there is none (D439).
- **LAST MOVE with case Held**: `{company}` and `{shares}` are its largest
  holding, long or short. When it holds nothing they have no value.
- **A trader that switched** (sold one company and bought another) is given a
  Bought line, with `{company}` the one it bought. A short seller that covered
  one and shorted another is given a Shorted line (D258).
- **HOLDINGS with case Holds None** has no company either.
- **TIP** falls back to a STRATEGY line when the trader's rule would pick
  nothing, so a TIP line always has its `{company}`.
- **MY TRADES with case No Trades** has no company.

---

## Adding a new slot

A slot is code, not content. To add one:

1. Fill it where that kind of text is filled (the table at the top).
2. Add it to the list the checks use: `NpcChatLine.slots_for` for the chat,
   `NewsSelector.CHATTER_TOKENS` or the lists in
   `ContentLibrary._validate_news` for the news.
3. Add a test that it is filled with the right value.
4. Add it to this page, and record why in [decisions.md](decisions.md).

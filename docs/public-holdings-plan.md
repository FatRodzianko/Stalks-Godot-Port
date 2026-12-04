# Public holdings — plan

**Status: plan only, awaiting the owner's approval (2026-12-04). Nothing here is
built.** Implementation starts after the open decisions at the end are answered.

**What is asked for.** Let every player see **which** stalks or companies each
human player owns — never **how many** shares.

- **Base game:** hovering a player in the rankings shows a tooltip listing the
  names of the stalks they own.
- **StalkleHeads:** the same tooltip on the side panel's RANKINGS page, with
  **tickers** instead of names; and the Company tab lists the players invested in
  the company shown.

"Owns" means holds at least one share: `PlayerState.invests_in(stalk_id)`.

---

## 1. What already exists

Read before building. Two of the three pieces are partly there already.

| Piece | State today | File |
|---|---|---|
| The data on every client | **Done.** Every player's holdings travel to every client (D105, for host migration). `StateSync.encode_player` writes `holdings` for every player and `apply_player` reads them back for every player. **No wire or protocol change is needed.** | `src/net/state_sync.gd` (lines 29-44, `encode_player`, `apply_player`) |
| "Does this player own any?" | **Done.** `PlayerState.invests_in(stalk_id)`, true at one share or more. | `src/sim/player_state.gd` |
| Base game: who owns a stalk | **Done (D103).** Clicking a board row opens the details panel, whose **Investors** list names holders without amounts. BERRY BONDS always says **Anonymous.** | `src/ui/widgets/stalk_panel.gd`, `gameplay_screen.gd` `show_stalk_details` |
| StalkleHeads: who owns a company | **Mostly done (D103).** The Company tab already has an **INVESTORS** section, players by name, no amounts. Two gaps, below. | `src/ui/screens/stalkleheads/company_tab.gd` `_show_investors`, `company_tab.tscn` `InvestorsBox` |
| Rankings tooltip, either mode | **Not built.** The row's tooltip is the player's name and tags only. | `src/ui/widgets/ranking_row.gd` |

So the real new work is the **rankings tooltip**. The Company tab needs two fixes,
not a new list.

### 1.1 Gaps found in the Company tab's INVESTORS

1. **It leaks BERRY BONDS.** `_show_investors` shows `(anonymous)` only when somebody
   holds it, and `None` when nobody does — so the wording tells you whether anyone is
   in the bond. The base game's panel already avoids this and says why in its comment
   (`stalk_panel.gd` `_investor_lines`): an anonymous stalk says so whether or not
   anybody holds it. Fix: match the base game.
2. **Its wording differs from the base game:** `None` / `(anonymous)` against
   `Nobody owns any yet.` / `Anonymous.`. Fix: use the base game's two constants
   (`StalkPanel.NOBODY`, `StalkPanel.ANONYMOUS`) so both modes say the same thing.

The brief described the Company tab's NPC column and the company list's `*` as the
only ownership signals. Both are as described, and neither changes (§4).

---

## 2. Screens touched

| Screen | Mode | Scene / script | Change |
|---|---|---|---|
| Player Rankings (board's right column) | Base | `ranking_row.tscn` / `ranking_row.gd`, filled by `gameplay_screen.gd` `_refresh_rankings` | Tooltip lists owned stalks by name |
| Side panel, RANKINGS page | StalkleHeads | same `RankingRow`, filled by `side_panel.gd` `_refresh_rankings` | Tooltip lists owned companies by ticker |
| Final rankings (game over) | Both | same `RankingRow`, filled by `game_over_screen.gd` | Gets the tooltip for free unless turned off — decision Q5 |
| Company tab, INVESTORS | StalkleHeads | `company_tab.gd` `_show_investors` | Fix the anonymous leak; shared wording; "(you)" tag — Q4 |

**One widget serves both modes.** `RankingRow` is the row in the base game's Player
Rankings, in the StalkleHeads side panel and on the game-over screen. The change is
one new argument to `RankingRow.display` — the lines to list — so the row stays a
dumb widget and each screen decides names or tickers.

### 2.1 Where the list is built

A small pure helper, `src/ui/holdings_text.gd` (`class_name HoldingsText`,
`RefCounted`, all static), in the style of `TermTips`:

```gdscript
## The stalks `player` owns, in `order`, as the rankings tooltip lists them:
## display names, or tickers when `use_tickers`. Anonymous stalks are left out.
static func owned(state: GameState, player: PlayerState,
		order: Array[StringName], use_tickers: bool) -> PackedStringArray
```

- Takes no node, so it is unit-tested without a scene tree.
- Never reads a share count except through `invests_in`, so it cannot leak one.
- Not in `src/sim`: which stalks to *list* is a display choice, not an economy rule.

### 2.2 Hover target

Today only the **Name** label has a tooltip (`mouse_filter = 0`); the ready dot has
its own. The new tooltip goes on the Name label **and** on the row itself, so hovering
the net worth shows it too. Hovering the dot still shows the ready status.

---

## 3. Mockups

Layouts are copied from the current scenes. **Every word on these mockups that is not
already in the game — "Owns:", "Nothing to show." — is placeholder wording for the
owner to approve or replace.**

### 3.1 Base game — Player Rankings tooltip

The right-hand column of the board (`gameplay_screen.tscn` `Root/Boards/Rankings`):
title, the PLAYER / NETWORTH / READY header row, then one card per player.

```
          Player Rankings
 PLAYER          NETWORTH   READY
+--------------------------------+
| Ann (Host)        $4,210     ●  |
+--------------------------------+
| Cal (you)         $3,980     ●  |   <- pointer here
+--------------------------------+    +------------------------------+
| Bea               BANKRUPT   ●  |    | Cal (you)                    |
+--------------------------------+    | Owns:                        |
                                      | Mafia HUD Scam               |
                                      | North Haverbrook MONORAIL    |
                                      | My Pillow, Your Pillow,      |
                                      |   We're All Pillows!         |
                                      | Teamsters Pension Fund       |
                                      +------------------------------+
```

- **First line** is today's tooltip: the full name and tags, unchanged.
- **One stalk per line**, full display name, in board order.
- **A name longer than the tooltip width** (36 characters, `TermTips.MAX_CHARS`)
  wraps with its continuation indented two spaces, so it cannot be read as a second
  stalk. Only "My Pillow, Your Pillow, We're All Pillows!" (42) does today.
- **Longest possible list:** nine lines (ten stalks, minus BERRY BONDS), which fits.

Nothing to show:

```
+------------------------------+
| Bea                          |
| Owns: Nothing to show.       |
+------------------------------+
```

### 3.2 StalkleHeads — RANKINGS tooltip

The side panel (`side_panel.tscn`), 26 characters wide, with the HOLDINGS /
RANKINGS / DESK buttons above it (owned by `MarketTabs`). Same `RankingRow`.

```
[HOLDINGS][RANKINGS][DESK]
 RANKINGS
 PLAYER     NETWORTH READY
+------------------------+
| Ann (Host)  $12,480  ● |   <- pointer here
+------------------------+    +----------------------------------+
| Cal (you)   $11,905  ● |    | Ann (Host)                       |
+------------------------+    | Owns:                            |
| Bea          $9,330  ● |    | CHPZ, EZBA, MAFIA, MONO, PGEN,   |
+------------------------+    | SGNX, TEAM, VDEO                 |
                              +----------------------------------+
```

- **Tickers, comma-separated**, wrapped at 36 characters by `TermTips.fit`.
- **Order:** the Exchange's current row order (`board_order`), which the HOLDINGS
  page already follows. Q3.
- **Longest possible list:** every ticker held (18 companies today, BERRY left out)
  wraps to about four lines.

### 3.3 StalkleHeads — Company tab INVESTORS

Already on screen. The lower row of the Company tab, under NEWS: INVESTORS (132 px
wide) beside NPC ACTIVITY, LAST YEAR (`company_tab.tscn` `Scroll/Body/Lower`).

Today:

```
 INVESTORS              NPC ACTIVITY, LAST YEAR
  Ann                    TRADER     LAST YEAR       NOW
  Cal                    Value      bought 120      120
                         Short      short 240       short 240
```

After (only changes: "(you)" on your own name, Q4; base-game wording when empty or
anonymous):

```
 INVESTORS              NPC ACTIVITY, LAST YEAR
  Ann                    TRADER     LAST YEAR       NOW
  Cal (you)              Value      bought 120      120
```

```
 INVESTORS                       INVESTORS  (BERRY BONDS, held or not)
  Nobody owns any yet.            Anonymous.
```

- **Players only.** The desk's NPC traders stay in their own table; they are not
  investors in this list (they are not in `state.players`).
- **Longest possible list:** ten names, one per line. The section scrolls with the
  tab, so no cap is needed.

---

## 4. Rules for every case

| Case | Rankings tooltip | Company tab INVESTORS |
|---|---|---|
| Player owns nothing | Name line, then "Owns: Nothing to show." (placeholder) | Not listed |
| Player owns only BERRY BONDS | Same as owns nothing — Q1 | n/a |
| **Bankrupt player** (third missed loan payment) | Their holdings were wiped (game-rules §9.3), so the empty state. The row already says BANKRUPT. | Not listed |
| **Bankrupt stalk / company** | The bankruptcy pass zeroes every holding in it (game-rules §7), so it drops out of every tooltip that year | Its page shows "Nobody owns any yet." |
| A delisted company | StalkleHeads has no delisting separate from bankruptcy; same as bankrupt | same |
| BERRY BONDS (anonymous) | Never listed — Q1 | Always "Anonymous.", held or not (fix §1.1) |
| Away player (D110) | Listed as normal; their holdings still count | Listed as normal |
| Yourself | Your own row gets the tooltip too | Listed, tagged "(you)" — Q4 |
| Shares bought on margin | Shares are shares: listed | Listed |
| Mid-year trades | **Live**: rows are rebuilt on every `refresh`, so a rival's buy shows as soon as its snapshot arrives — Q2 | Already live |
| Share counts | **Never shown.** Only `invests_in` is asked. | Never shown |

### 4.1 What does not change

- **Margin visibility (D270).** Margin calls and forced sales stay shown only to their
  own player. A forced sale can make a ticker vanish from someone's tooltip, but
  nothing says why. **Recommendation: no change.**
- **Shorts.** Players cannot short (D269, D335); only the desk shorts, and the desk's
  shorts already show on the Company tab and the DESK page. No change.
- **The company list's `*`** (`company_picker.gd`, "NAME (* OWNED)") keeps meaning
  *you* own it. Not asked for; no change.
- **The Company tab's NPC column** keeps counting the desk's traders only.
- **The wire.** No new field, no protocol change.

---

## 5. Multiplayer and single player

| | Behavior |
|---|---|
| Networked (host or client) | Identical. Every client already holds every player's holdings (D105), and `invests_in` answers the same everywhere. |
| Single player, base game | One human, no CPU opponents — the base game has none. The tooltip on your own row lists your stalks. |
| Single player, StalkleHeads | One human plus the desk's NPC traders. The traders are not players, are not in RANKINGS, and are not INVESTORS. |
| Host migration | Nothing extra: the new host already has every holding. |

---

## 6. Docs to fix during the build

The glossary still describes the redacted wire that D105 removed:

- **Replica** (`docs/glossary.md`, ~line 621): says other players "carry only their
  public figures". Now: a complete copy of the match.
- **Snapshot**: says "redacted, built per recipient". Now: the same full copy for
  everybody.
- **Redaction**: says a rival's cash, holdings and loan schedule are never put on the
  wire. No longer true; mark it historical or remove it.

Also the per-phase gate in CLAUDE.md: `decisions.md` (new D-entry: holdings shown by
name, never amount; BERRY BONDS stays anonymous; the Company tab leak fix),
`architecture.md` §5.3 (check its wording against D105), `ui-reference.md` (the
rankings tooltip), `testing.md`, `manual-testing.md` (new section), `porting-plan.md`,
`README.md` (index entry for this file).

---

## 7. Tests

**Unit, no scene tree** — `tests/unit/test_holdings_text.gd` (new):

1. Lists display names of held stalks, in the given order.
2. Lists tickers when asked.
3. Leaves out an anonymous stalk (BERRY BONDS).
4. Empty for a player who holds nothing.
5. A stalk sold down to zero drops out.
6. A stalk bankrupted by the year drops out.
7. Never contains a share count (buy 37 shares; "37" is not in the text).

**Scene tree (GUT)**:

8. `test_gameplay_screen.gd`: a rival's ranking row tooltip names the stalk they
   bought; the row's own tooltip equals the Name label's.
9. `test_gameplay_screen.gd`: a long name wraps with an indented continuation.
10. `test_stalkleheads_screen.gd`: the side panel's ranking row tooltip lists tickers,
    in board order.
11. `test_client_board.gd`: **over the wire**, a client's ranking tooltip names the
    host's holding (the D103 regression — rivals arriving with empty lists — is the
    reason this one exists).
12. `test_stalkleheads_screen.gd`: the Company tab says "Anonymous." for BERRY BONDS
    when **nobody** holds it (regression for §1.1).
13. `test_stalkleheads_screen.gd`: your own name on INVESTORS carries "(you)" (if Q4
    is yes). Update `test_the_company_tab_lists_its_investors_by_name`, which asserts
    "None".
14. `test_screens.gd` (where the game-over screen is tested): the final rankings row carries the tooltip, or does not, per Q5.

---

## 8. Phases

| Phase | Work | Estimate |
|---|---|---|
| P1 | `HoldingsText` + unit tests 1-7 | 30 min |
| P2 | `RankingRow` tooltip; wire it in `gameplay_screen.gd`, `side_panel.gd`, `game_over_screen.gd`; scene tests 8-11, 14 | 60 min |
| P3 | Company tab: anonymous fix, shared wording, "(you)"; tests 12-13 | 30 min |
| P4 | Docs (§6), manual test section | 45 min |

**Total: about 3 hours. Full test-suite runs: 2** (after P3, and once after P4).
Game-code impact: four UI scripts and one new helper; no simulation, network or
scene-structure change.

---

## 9. Open decisions for the owner

Each has a recommendation; answer "yes to all" to take them.

| # | Question | Recommendation | Why |
|---|---|---|---|
| Q1 | Leave BERRY BONDS out of the rankings tooltip? | **Yes, leave it out.** | D103 made its investors anonymous on the owner's instruction. Listing it in the tooltip would undo that. The empty-state wording must then not claim the player owns nothing, hence "Nothing to show." rather than "Owns nothing." |
| Q2 | Tooltip live during the year, or frozen at year start? | **Live.** | It is what the data already gives, matches the Company tab, and makes watching rivals the point. |
| Q3 | StalkleHeads ticker order: the Exchange's current sort, or alphabetical? | **Exchange order.** | The HOLDINGS page already follows it. |
| Q4 | Tag your own name "(you)" on the Company tab's INVESTORS? | **Yes.** | Same tag as RANKINGS; in a networked game your Steam name alone is easy to miss. You stay in the list either way. |
| Q5 | Show the tooltip on the game-over rankings too? | **Yes.** | Same widget, no extra work, and "who held what at the end" is worth a look. |
| Q6 | Wording: "Owns:" heading and "Nothing to show." empty state | **Placeholder — owner's words.** | Not mine to write. Any short text works; an empty heading with no empty-state line also works. |

# Development

How to get this project running on a machine that has never seen it, and how to work
on it afterwards.

Written to be followed by someone with no prior context. If a step does not work as
described, that is a bug in this document worth fixing.

---


## 1. What you need

| Requirement | Version | Notes |
|---|---|---|
| **Godot** | **4.7.2 stable** | The *standard* build, **not** the .NET/Mono build. See §2. |
| **git** | any recent | For the repository. |
| Nothing else | | No .NET SDK, no Node, no Python, no build system. |

**You do not need:**

- The .NET build of Godot — this project is GDScript (see decisions.md D1).
- The original Unity project — it is not in this repository and is not required. Every
  value extracted from it is written into [game-rules.md](game-rules.md).
- Steam, or a Steam developer account — only to test online play over Steam
  ([steam-integration.md](steam-integration.md)).
- An AI assistant.

### Why the version is exact

Do not substitute a different Godot 4.x release. GUT's compatibility is pinned to the
Godot minor version, and Godot 4.7 changed internals that break other addons. See
decisions.md D2.

---

## 2. Get Godot

Godot needs no installer — it is a single executable.

1. Download **Godot 4.7.2 stable**, standard (not .NET) build, for your platform,
   from <https://godotengine.org/download/archive/> (look under 4.7.2).
2. Extract the zip somewhere sensible. It contains two executables:
   - `Godot_v4.7.2-stable_<platform>` — the **GUI editor**.
   - `Godot_v4.7.2-stable_<platform>_console` — the **command-line** version, which
     prints to stdout. *This is the one you want for tests and scripts.*
3. Note where you put it. These docs call the console executable **`<godot>`**.

> **Watch out:** on Windows, extracting the zip may produce a *folder* whose name ends
> in `.exe`, with the real executables inside it. That is a quirk of the archive, not
> a problem — just be aware the path has an extra level.

### Optional: make `<godot>` a real command

Life is easier if you do not retype the path. On Windows PowerShell:

```powershell
Set-Alias godotc "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
```

On macOS or Linux:

```bash
alias godotc="/path/to/Godot_v4.7.2-stable_linux.x86_64"
```

Add it to your shell profile to make it permanent. Everywhere below, `<godot>` means
this executable.

### Paths on the original author's machine

Recorded only so existing notes make sense. **This is one machine's layout and need
not match yours.** The engine folder sits beside the project folder, so commands in
these docs that start `& "..\Godot_v4.7.2-stable_win64\..."` and are run from the
project root find it with no change:

```
<any folder>\
  Godot_v4.7.2-stable_win64\
    Godot_v4.7.2-stable_win64.exe           (editor)
    Godot_v4.7.2-stable_win64_console.exe   (CLI — this is <godot>)
  Stalks-Godot-Port\                        (this repository)
```

The original Unity project is kept elsewhere on that machine and is not in git.

An automated assistant needs a literal path rather than a placeholder, so one is
kept in `CLAUDE.local.md` — a file beside `CLAUDE.md` that is loaded with it and is
deliberately not committed, because it is about one machine rather than about the
project. Every document, `CLAUDE.md` included, uses `<godot>`.

---

## 3. Get the code and run it

```bash
git clone https://github.com/FatRodzianko/Stalks-Godot-Port.git
cd Stalks-Godot-Port
```

**Import the assets first.** A fresh clone has no `.godot/` cache, and most commands
fail or behave oddly without it:

```
<godot> --headless --path . --import
```

**Then run the test suite.** If this passes, your setup is correct:

```
<godot> --headless --path "$PWD" -s res://addons/gut/gut_cmdln.gd
```

You should see something shaped like this. The figures are an example from a
run on 2026-12-04; yours will be higher, because the counts grow as tests are
added:

```
Totals
------
Scripts              86
Tests              2311
Passing Tests      2310
Risky/Pending         1
Asserts           70683
Time              527.98s

---- All tests passed! ----
```

What matters is the last line, **All tests passed!**, and that Passing Tests
equals Tests minus Risky/Pending.

That is the whole verification. There is no build step.

**The music is not in the clone.** The soundtrack's MP3s are gitignored (they
are the owner's, all rights reserved, and about 300 MB; see `NOTICE.md` and
decisions.md D287). Without them the game runs normally and the MUSIC tab lists
the tracks but plays nothing, and one catalog test reports *pending*. With them:

1. Put the MP3s in `assets/audio/soundtracks/`, named like `01 Frail Noise.mp3`.
2. Run `<godot> --headless --path . --import` again.
3. If you added, removed or renamed a track, rebuild the list and commit it:
   `<godot> --headless --path . --script res://tools/build_soundtrack_catalog.gd`

**To open the editor**, launch the GUI executable, click *Import*, select this
folder's `project.godot`, and click *Import & Edit*. First-time users should read
[godot-editor-guide.md](godot-editor-guide.md), which walks through the whole
interface.

---

## 4. The verification loop

Four commands cover everything. Learn these and you can work without the editor at
all.

| Purpose | Command |
|---|---|
| Import assets (first in a fresh clone; re-run after adding asset files) | `<godot> --headless --path . --import` |
| Parse and typecheck one script, without running it | `<godot> --headless --path . --check-only --script res://path/to/file.gd` |
| Run a one-off script headlessly | `<godot> --headless --path . --script res://path/to/file.gd` |
| Run the test suite | `<godot> --headless --path "$PWD" -s res://addons/gut/gut_cmdln.gd` |
| Run the game | `<godot> --path .` |

`--check-only` is the fastest feedback available — under a second — and because of
decisions.md D18 it catches untyped declarations as hard errors, not warnings.

A one-off script must extend `SceneTree` and do its work in `_initialize()`, calling
`quit()` when finished. Useful for probing a formula before committing to it.

More test-running options are in [testing.md](testing.md).

---

## 5. Project layout

```
addons/gut/      The test framework. Committed deliberately (decisions.md D17).
addons/godotsteam/
                 The Steam plugin, GodotSteam GDExtension 4.24. Committed
                 (decisions.md D58); the Steamworks SDK never is.
addons/news_flow_chart/
                 Ours: the News Flow Chart, an editor tool for writing news
                 (news-flow-chart.md). Not part of the game. Adds the
                 News Flow tab; core/ logic, ui/ screens, check/ validator run,
                 editor/ hooks into the Godot editor (Inspector, smoke check).
assets/
  themes/        Shared Theme resources. All colours and fonts belong here.
  fonts/         Terminus, regular and bold, with its license (Terminus-OFL.txt).
  palettes/      stalks_theme.gpl, the game's colors as a GIMP palette for
                 drawing sprites. Copied from src/ui/palette.gd by hand.
  sprites/
  audio/
docs/            All documentation. Start at docs/README.md.
src/
  data/          Authored content and settings. Resource classes, saved as .tres.
  sim/           The entire economy. No nodes, no networking. See architecture.md.
  net/           Sessions (local, host, client), the ENet and Steam transports,
                 state sync, host migration, messages. See architecture.md.
  audio/         AudioService, the one autoload (`Audio` in project.godot).
  autoload/      Empty. Kept for future global services.
  ui/
    screens/     One folder per screen, scene and script together.
    widgets/     Reusable UI pieces.
tests/
  fixtures/      Shared test helpers. Not scanned for tests.
  unit/          Everything GUT runs.
tools/           Headless scripts a developer runs by hand: network checks,
                 screenshots, and the StalkleHeads balance tool (balance_report.gd,
                 with its pieces in tools/balance/), plus measure_loudness.gd
                 and level_sounds.gd, which measure and level the sounds in
                 assets/audio/ (run both before adding a sound, D221).
                 Also: the *_shot.tscn render tools; news_inbox/ (the phone
                 news editor and its workflow scripts) and content_coverage/
                 (the coverage report); open_project.ps1 and .cmd (pull, then
                 open the editor); steam_upload.ps1 (publishing.md);
                 build_soundtrack_catalog.gd (rebuild the soundtrack list);
                 build_license_file.gd (rebuild THIRD_PARTY_LICENSES.txt after
                 changing the engine, the Steam plugin or the font, D445);
                 fixed_content_snapshot.gd (refresh the tests' fixed
                 copy of the content, D461). architecture.md §9 describes most of them.
                 Nothing in src/ uses them.
project.godot    Engine configuration. Edited directly; see decisions.md D19.
.gutconfig.json  Test runner configuration.
CLAUDE.md        Coding standards. Addressed to an AI, but applies to everyone.
CLAUDE.local.md  Not committed. One machine's paths and personal preferences.
```

The single most important structural rule: **`src/sim` never depends on anything above
it.** No nodes, no scene tree, no network. See decisions.md D3 — this is not a
preference, it is what makes the game testable.

---

## 6. How to do common things

### Add a new stalk

A stalk and all its events are **one file**, so this is a single-file change
(decisions.md D29). The easiest route is to copy an existing one.

1. Copy any file in `src/data/stalks/` — `mafia.tres` is a good, ordinary example —
   and rename it.
2. Open it in the Godot editor (double-click it) and edit it in the Inspector, or
   edit the text directly; `.tres` is plain text.
3. Set a unique **`id`** (a `StringName`, never the display name — decisions.md D9)
   and a `display_name`.
4. Set `starting_price` (100 for every shipped stalk), `bear_change`, `bull_change`,
   and the two dividends. `bear_change` and `bull_change` are `(min, max)` magnitudes
   and are **always stored positive** — the bear one is applied negatively. The
   shipped values for all ten existing stalks are in
   [game-rules.md §3](game-rules.md).
5. Under **Special Events**, fill in `bull_events` and `bear_events`. Each entry is a
   `SpecialEventDefinition` with a unique `id`, a `target_stalk_id` **matching this
   stalk's id**, the matching `mood`, `flavour_text`, and a non-zero `price_change`
   (positive in the bull list, negative in the bear list by convention, though a
   negative bull event is legal).
6. For a static-price instrument like BERRY BONDS, set `is_price_static` and leave
   both event lists empty — it cannot be moved by anything.
7. Run the suite. `ContentLibrary` validates the whole directory and will name
   anything wrong.

No code change is needed. If you find yourself writing one, something has been
hardcoded that should be data.

**The validator is your friend here.** It catches the mistake that is otherwise
invisible: an event whose `target_stalk_id` has a typo will never fire, and without
validation nothing would tell you. It reports every problem in one run rather than
stopping at the first, so you can fix a new stalk in one pass. See decisions.md D31
for the full list of checks.

### Where the shipped content came from

The ten stalks and ninety events were imported from the original Unity source by a
one-off script that parsed `StalkManager.CreateSpecialEvents()` and wrote the `.tres`
files via `ResourceSaver`, rather than being retyped. That importer has been deleted:
the `.tres` files are the source of truth now. If you ever need to re-derive them,
the method is in the git history for the Phase 3 commit.

### Writing StalkleHeads news

Every news line in StalkleHeads - market news, industry headlines, company news,
whispers and NPC chatter - is a short piece of text in a `.tres` file. **Writing
them needs no code change.** Until somebody writes them they are placeholders that
say which slot they fill, like `IN THE NEWS: {company}, crash`, so one that turns
up on screen tells you exactly which line is missing. To find every line still to
write, search `src/data/` for `IN THE NEWS:` and `EVENT:`; trader names and
chatter have no prefix since D255 (they read `A. Value` and `Bought {bought}`),
and are in `src/data/traders/`; whispers have no prefix (D218), and are the `whispers` list in
`src/data/news/market.tres`.

**Two things on screen are not lines and cannot be written here:** the Company
tab's EARNINGS report and the Industries tab's INDUSTRY REPORT. Code writes both
from the numbers each year (`src/sim/report_writer.gd`, decisions.md D215), so
there is nothing to fill in. To change their wording, edit that file.

What the game does with them - which line is chosen when, where it shows - is in
[game-rules.md](game-rules.md) §5.1 and decisions.md D199-D215.

**To see the news as chains**, open the **News Flow** tab at the top of the
editor, beside **2D**, **3D**, **Script** and **AssetLib**. It is the News Flow
Chart ([news-flow-chart.md](news-flow-chart.md)). It shows the chains, every
line with a search box, and the validator's news errors under **Problems**, and
it can make a new line of any kind (**+ New news item**), change any field of
a line, and draw an arrow from one line to another, which is the `requires`
list. Click **Save** when done (Ctrl+S saves it too). It cannot delete a line
yet; for that, and for anything else, the Inspector works as described below. If the tab is missing, switch the plugin on:
**Project > Project Settings > Plugins**, tick **Enable** on the **News Flow
Chart** row. Then close and reopen the project.

#### Where each kind of line lives

| Kind | File | One line per |
|---|---|---|
| Market news (headline, event text, effect) | `src/data/news/market.tres`, the `market_news` list | **last year's** mood and index move band |
| Company news (IN THE NEWS) | `src/data/news/companies.tres` for the ported events; the general ones in `market.tres`; the `company_news` list | the company's own price move band |
| Whisper | `src/data/news/market.tres`, the `whispers` list | outcome it foretells, for a company or for an industry; or a squeeze or a crash |
| Industry headline (FROM THE HEADLINES) | `src/data/news/<industry>.tres` (`energy.tres` and so on), the `industry_reports` list | move band |
| The short squeeze's words | `src/data/squeeze/short_squeeze.tres`, `flavour_text` | (one line; `{company}` is the squeezed company) |
| NPC name and chatter | `src/data/traders/<trader>.tres`: `display_name` and `chatter_bought`, `chatter_sold`, `chatter_shorted`, `chatter_covered`, `chatter_held`, `chatter_switched`, `chatter_covered_and_shorted` | trader |

The game loads **every** `.tres` in `src/data/news/`, so a new file there (made as
below) is picked up too, and a line can sit in any of them. Its own fields say what
it is about, not the file it is in.

#### Rewrite a placeholder in a text editor (the quickest way)

A `.tres` file is plain text. Each line is a block like this:

```
[sub_resource type="Resource" id="Resource_12cwi"]
script = ExtResource("4_qenhj")
id = &"ind_energy_down_1"
industry_id = &"energy"
moves = 2
text = "INDUSTRY REPORT: energy, down"
```

1. Close the Godot editor if it is open (it can overwrite a file you changed
   outside it).
2. Open the file in any text editor (Notepad, VS Code).
3. Find the placeholder, for example search for `energy, down`.
4. Replace only what is between the quotes after `text =`. Keep the quotes. To put
   a `"` inside the text, write `\"`.
5. Save the file.
6. Run the tests (§4 of this file). `test_news.gd` and `test_content_library.gd`
   fail with a message naming anything wrong.

Leave every other line alone. In particular, **never change an `id`** to reword a
line: the id is how the game remembers which lines it has shown this match.

**Deleting a line by hand?** Add its id to `src/data/news_retired_ids.txt`, on a
line of its own, so it is never given to a new line. The tests refuse a line whose
id is on that list (decisions.md D223).

**Tokens.** Some lines may contain words in braces, which the game fills in.
**[text-slots.md](text-slots.md) is the full list**, for every kind of text,
with what each becomes and when it comes out empty. In short:

| Token | Becomes | Allowed in |
|---|---|---|
| `{company}` | the company's name | market news event text (its target company), company news, company, squeeze and crash whispers, chatter (the company the trader picked), the short squeeze's words |
| `{industry}` | the industry's name (for a company line, the company's industry) | industry headlines, company news, whispers, market news event text |
| `{trader}` | the trader's name | chatter |
| `{bought}`, `{sold}`, `{shorted}`, `{covered}` | the tickers the trader traded that way that year | chatter |

A token a kind of line does not fill (or a misspelt one, like `{compnay}`) is an
error the tests report.

#### Rewrite a placeholder in the Godot editor

Godot can edit the same files through its Inspector, which shows the conditions as
named choices instead of numbers.

1. Open the project in the Godot editor.
2. In the **FileSystem** panel (bottom left), open `src` > `data` > `news`.
3. Double-click `market.tres`. The **Inspector** panel (right) shows its lists:
   **Market News**, **Industry Reports**, **Company News**, **Whispers**, **Chatter**.
4. Click a list's name, for example **Market News**, to open it. It shows its
   entries, numbered from 0.
5. Click an entry's box (it reads **MarketNews**) to open it. Its fields show:
   **Id**, **Mood**, **Move**, **Headline**, **Text**, **Target Company**,
   **Target Industry**, **Amount**, **Requires**.
6. Click in **Headline** (market news) or **Text** (every other kind) and type the
   new words.
7. At the top of the Inspector, click the floppy-disk icon, then click **Save** in
   the menu that opens.
8. Run the tests.

#### Add a new line

More lines for one slot means it repeats less: the game shows every line that fits a
slot once before showing any of them again.

**In a text editor**, copy an existing block in the same file, including its
`[sub_resource ...]` header, and paste it below. Then:

1. Change the header's `id="..."` to something not used anywhere else in the file,
   for example `Resource_energy_down_2`.
2. Change `id = &"..."` to a new id used by no other news line anywhere, for example
   `&"ind_energy_down_2"`.
3. Change `text`.
4. At the bottom of the file, find the list the block belongs to (for example
   `industry_reports = Array[...]([SubResource("..."), ...])`) and add
   `, SubResource("Resource_energy_down_2")` before its closing `])`. A block that
   is not in a list is ignored.
5. Save and run the tests.

**In the Godot editor:**

1. Open the file and the list as above.
2. At the bottom of the list, click **+ Add Element**. A new empty entry appears.
3. Click the new entry's **<empty>** box and pick **New MarketNews** (or
   whichever kind the list holds) from the menu.
4. Click the new entry to open it, and fill in **Id**, the conditions and **Text**.
5. Save as above, and run the tests.

#### The conditions, and what the numbers in a file mean

A condition left out of a block means **ANY**: the line fits whatever that
condition is. In the Inspector they are named; in the text they are numbers:

| Field | 0 | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| `mood` | ANY | BULL | BEAR | | | |
| `move` | ANY | CRASH | DOWN | FLAT | UP | SURGE |
| `regime` | ANY | GROWTH | STEADY | SLOWING | DECLINE | DISTRESS |
| `surprise` | ANY | MUCH_WORSE | WORSE | AS_EXPECTED | BETTER | MUCH_BETTER |

`about` (whispers): 0 COMPANY, 1 INDUSTRY, 2 SQUEEZE, 3 CRASH. `outlook` and
`last_move` (the industry report) use the `move` numbers.

**`moves` and `outcomes` are sets** (decisions.md D242): a line can fit more than
one. In the Inspector and the News Flow tab each is a row of checkboxes. In the
text it is one number, the sum of the bands ticked:

| Band | Crash / Falls sharply | Down / Falls | Flat / Holds | Up / Rises | Surge / Rises sharply |
|---|---|---|---|---|---|
| Adds | 1 | 2 | 4 | 8 | 16 |

So `moves = 3` is Crash or Down, and `moves = 4` is Flat alone. `moves` left out
(0) means any move; so does 31, all five. Market news, industry headlines and
company news have `moves`; whispers have `outcomes`, which a company or industry
whisper must have (never 0: a whisper must foretell something), and a squeeze or
crash whisper leaves out.

#### Market news: the headline, the event text and the effect

A market news line is what the top strip and THIS YEAR'S NEWS show, once a year.

- **`headline`**: the line itself.
- **`text`**: optional words under it. May use `{company}` for its target company.
- **`target_company` or `target_industry`**: what it moves, if anything - a company
  id (`stryker`) or an industry id (`energy`), never both.
- **`amount`**: dollars added to the price (negative to take off). An industry target
  gives this **same** amount to every living member. An amount needs a target.
  Leave the amount 0 for a line that only says something.
- **`mood` and `moves`** are about **last year**: a BEAR, CRASH line comes up the year
  after the market crashed.

A line aimed at a company that has gone bankrupt is not drawn.

#### Follow-ups: `requires`

Every kind of line has a **`requires`** list: ids of other news lines, of any kind.
The line can only be shown once every one of them has been shown in an **earlier
year**. When it can be, and has not been shown yet, it is chosen ahead of every
other line that fits, so a follow-up comes the first year it can. After that it is
an ordinary line.

In a text editor, a block that requires two lines has:

```
requires = Array[StringName]([&"mkt_bear_crash_1", &"whisp_squeeze_1"])
```

In the Inspector: open the entry, click **Requires**, click **+ Add Element**, and
type the id. The tests report an id that is not a news line, a line that
requires itself, and lines that wait for each other in a loop (A requires B, B
requires A), since none of them could ever be shown.

#### Same-year links: `requires_same_year`

Industry headlines, company news and chatter also have a **`requires_same_year`**
list (decisions.md D244): ids of lines that must be drawn **in the same year**.
In every year all of them are drawn, the line comes first for its slot, if its
own conditions fit that year; in other years it is never drawn. Market news,
then headlines, then company news, then chatter are drawn in that order, so only
an earlier kind may be on the list: market news for a headline, market news or a
headline for company news, any of those three for chatter. A whisper has no such
list and cannot be on one.

A line that names no subject of its own (a headline for any industry, company
news for any company or any company of one industry) is drawn for its market
news's **Target Industry** or **Target Company**. If none of what it requires
names one, the tests refuse it; give it its own industry or company instead.

```
requires_same_year = Array[StringName]([&"mkt_bull_flat_1"])
```

In the News Flow tab, drag from the leader's **right** dot to the follower's
**left** dot. A loop through either kind of link, or a mix of both, is refused.

`situation` (chatter): 0 BOUGHT, 1 SOLD, 2 SHORTED, 3 COVERED, 4 HELD,
5 SWITCHED, 6 COVERED_AND_SHORTED.
`strategy` (chatter): 0 VALUE, 1 MOMENTUM, 2 CONTRARIAN, 3 INCOME, 4 INDEXER,
5 PANIC, 6 GROWTH, 7 SHORT.

**Lines for one thing beat general ones.** An industry headline with an
`industry_id`, company news with a `company_id`, and a trader's own chatter are
preferred over lines that leave that field empty. So the shipped general company
news (`IN THE NEWS: {company}, ...`) covers every company, and a line written for
one company replaces it for that company, in the years it fits.

**A line for any company of one industry** (decisions.md D243): company news with
`company_id` empty and `industry_id` set, such as `industry_id = &"energy"`, fits
any Energy company and no other. It comes between the two: a company's own line
first, then one for its industry, then one for any company. In the News Flow tab
it is **Any Energy company** in the **Company** dropdown; it goes in that
industry's book (`energy.tres`) with an id such as `cnews_in_energy_up_1`.

#### Whispers

A whisper is a rumor about **next year**, heard at the end of this one. The game
already knows next year's earnings (it draws them a year early), works out how a
company or industry will really do against what everyone expects, then lets a
**source** - Rock Solid down to Gossip - bend that, and shows a line written for
whatever the source told. So:

- **Write each line as if it were certain.** How far to trust it is the source's
  job, and the game shows the source's name beside the line.
- **Source names** (decisions.md D252, D304, D305) go in one book's **Whisper
  Source Names** group in the Inspector: five boxes labeled **Rock Solid**,
  **Credible**, **Hit Or Miss**, **Questionable** and **Gossip**, each the name
  of the person who starts every match at that rating. A name is not a rating:
  the game shows the person's current rating under the name, and since D304 it
  can move during a match. A blank box shows its placeholder, `A. Whisper` (Rock
  Solid) to `E. Whisper` (Gossip). Only the first book that names any is read.
  Each box has a **Full Name** box under it (D306): the person's full name,
  shown when the mouse rests on the short name beside a whisper, with the
  person's rating under it ("Rock Solid -> Credible" once it has moved); blank
  shows the rating alone. To set them: in the **FileSystem** panel open
  `src/data/news/market.tres`; in the **Inspector** click **Whisper Source
  Names** to open the group; type each name in its box; press **Ctrl+S**.
- **`outcomes` is what the line means**, not what it says: how next year will
  move - for a company its value, for an industry its year - falls sharply, falls,
  holds, rises or rises sharply (decisions.md D249; before it, against what was
  expected). "The CEO has been at the golf course more than the board room" is a
  FALLS line; "the sales team all have new Mercedes" a RISES one. Write as many
  lines for each of the five outcomes as you like; more means fewer repeats. A line
  ticked for two outcomes, such as Falls sharply and Falls, can be heard for
  either. **Avoid the word "expected"** in a line: the outcome is a rise or a fall,
  not a beat.
- **`about`** says whether the line is about a company (`{company}`, and `{industry}`
  for its industry) or about an industry (`{industry}` only), such as a rumor of new
  regulation.
- Leave **`subject`** empty for a line that fits any company (or any industry). Set
  it to one company's or industry's id for a line that only fits that one; it is
  then used for that subject in preference to the general lines.
- A company whisper (and a squeeze or crash one) with `subject` empty can set
  **`subject_industry`** to an industry's id, such as `energy`: it is then said
  only of that industry's companies, ahead of the lines for any company and behind
  a line for the company itself (D243). In the News Flow tab it is **Any Energy
  company** in the **Subject** dropdown. An industry whisper leaves it empty.
- Every combination of `about` and outcome needs at least one general line, or a
  whisper that comes up there is not heard; the tests check the shipped set has
  them.

#### NPC names and chatter

Each trader is one file in `src/data/traders/`, for example `value_1.tres`.

1. Open it in a text editor (or double-click it in the Godot editor's FileSystem
   panel and use the Inspector).
2. Replace `display_name` with the trader's name. The placeholder is a letter
   and its desk role, such as `A. Value`. The screens add the role in
   brackets themselves ("A. Value (Value)"), so do not write it into the name.
3. Replace each `chatter_...` line with what it says after that action. A line left
   empty (`""`) shows nothing. The name is shown above the line, so a line need
   not repeat it. A line may use `{trader}` (its name), `{company}` (what its
   rule picked), and `{bought}`, `{sold}`, `{shorted}`, `{covered}`: the tickers
   it traded that way that year, comma-separated. The placeholder for buying is
   `Bought {bought}`, which shows as "Bought GNKO". `chatter_bought` is only for
   buying more of what it already held. When its pick changed it sold the old
   holding and bought the new one, and `chatter_switched` is used instead
   (placeholder `Sold {sold}, bought {bought}`). The short seller's version is
   `chatter_covered_and_shorted` (`Covered {covered}, shorted {shorted}`)
   (decisions.md D258).
4. Save and run the tests.

Never change `id`, `strategy`, `starting_cash` or `conviction` to rename a trader:
those decide how it trades, and changing them changes the balance.

A chatter line for **every trader of a strategy** can also go in a news book's
`chatter` list, with `npc_id` left empty and `strategy` and `situation` set. A
trader's own line, when it has one, is preferred.

#### Desk-trader chat replies

These are what a desk trader says when a player messages it on the MESSAGES
tab (game-rules.md §5.2, decisions.md D240, D256-D262). Every one ships as a
placeholder. They are loaded and checked with the rest of StalkleHeads'
content (D259), so a broken reply is reported the same way a broken news line
is. A chat mistake does not stop the game: the line is left out (decisions.md
D439). To see a reply in the game, start a
StalkleHeads match, click **MESSAGES**, click a trader's name under **DESK**,
and type a message. What each kind of reply is
for, and how many are worth writing, is in
[npc-chat-feasibility.md](npc-chat-feasibility.md) §5.

The replies are in `src/data/chat/`, one file per strategy (`value.tres`,
`panic.tres` and so on). Each placeholder says what it is for:
`LAST MOVE (PANIC, sold): placeholder` is what a PANIC trader says when asked
what it did, in a year it sold. Search the folder for `: placeholder` to find
every one still to write.

The easiest way to write them is the news page's **Chat** tab, on a phone or a
PC: it says what each kind is for, with an example and its slots ("Writing chat
replies", under "Writing news from a phone" below; decisions.md D441).

To rewrite one in a text editor:

1. Open the strategy's file, for example `src/data/chat/panic.tres`.
2. Find the block whose `text` is the placeholder you want.
3. Replace the words between the quotes after `text = `. Keep the quotes.
4. Use only the `{slots}` that topic fills (the table below); `{trader}`
   and `{player}` work everywhere.
5. Save, then run the tests. `test_npc_chat.gd` names any line with a problem.

**The slots each topic fills.** A slot is a word in braces that the game
replaces with a fact when the reply is shown. Type it exactly, lower case; the
Inspector does not suggest them. The code's copy of this table is
`NpcChatLine.slots_for` in `src/data/npc_chat_line.gd`;
[text-slots.md](text-slots.md) has every slot in full, with examples.

| Topic | Slots you can use |
|---|---|
| Every topic | `{trader}` (the trader's name), `{player}` (the name of the player talking to it) |
| LAST MOVE | `{company}` (what it traded), `{shares}` (how many) |
| HOLDINGS | `{company}` (its largest position), `{shares}` |
| COMPANY | `{company}` (the one asked about), `{industry}`, `{price}` |
| TIP | `{company}` (what its rule would pick), `{industry}` |
| MY TRADES | `{company}` (the player's latest trade) |
| MARKET | `{mood}` (`bull` or `bear`), `{move}` (the index's move, `+7%`), `{gainer}` and `{gainer_move}` (the company that rose most, and by how much), `{loser}` and `{loser_move}` (the one that fell most) - all for the last year played |
| GREETING, WHO ARE YOU, STRATEGY, SIGN OFF, NOT UNDERSTOOD, OFF TOPIC | only `{trader}` and `{player}` |

Example, for LAST MOVE with case Bought: `Bought {shares} shares of {company}.`

- **A slot the topic does not fill** (say `{price}` in a LAST MOVE line) is
  reported by the tests and the news editor page, and the line is never said:
  the trader uses another line for that question, or its STRATEGY line if there
  is none (decisions.md D439). The same goes for a misspelled slot and a `{`
  with no `}`.
- **LAST MOVE lines with case Held** (it traded nothing) may use `{company}`
  and `{shares}`: its largest holding. When it holds nothing, as before year 1,
  such a line is left out.
- **HOLDINGS / Holds None and MY TRADES / No Trades** have no company. A line
  there using `{company}` or `{shares}` is never said, and the tests report it.
- **MY TRADES / Agrees and Disagrees cover selling as well as buying.** Agrees
  is also a player who sold what the trader is against; Disagrees is also one
  who sold what the trader holds.
- **A reply is cut at 200 characters** once its slots are filled
  (`MessageRules.MAX_LENGTH`). The longest company name is 42.
- **A trader that switched** (sold one company and bought another) is given a
  Bought line, with `{company}` the one it bought.
- **`{price}` is already written as money** ("$1,234"); do not add a `$`.
  The MARKET moves already have their `%` and sign ("+7%").
- **MARKET lines may all use the year slots.** Before year 1 is played there
  is no last year to describe, so a line using `{move}`, `{gainer}` and the
  rest is skipped then. A trader with no other Bull line answers with its
  STRATEGY line instead (decisions.md D438).
- **Npc ID** left empty makes a line apply to every trader of its strategy.
  Fill it in (for example `contrarian_1`) only for a line one trader alone
  should say.

To add a second line for the same slot (so it repeats less), copy a whole
block from its `[sub_resource ...]` line down to its `text` line, paste it
below, give the copy a new `id` (change `_1` to `_2`) and a new
`[sub_resource ... id="..."]` (any letters, different from the others), then
add `SubResource("...")` with that new `[sub_resource]` id to the
`lines = Array[...]([...])` list at the bottom of the file, after a comma, in
the same form as the others. In the Godot editor instead: double-click the file in the
**FileSystem** panel, then in the **Inspector** click **Lines** to open the
list, click **Add Element**, click the new empty slot and choose
**New NpcChatLine**, and fill in its fields.

**A line for a special case (optional; none ship).** A line can carry
**Conditions** that say when it applies, such as only in a bear year, or only
when this player has asked before. When they all hold, it is said instead of
the ordinary lines for its slot; when they do not, the ordinary lines are
said as before. Nothing needs one: every slot's ordinary line is the
fallback, and lines with conditions never count towards a slot being written.
The rule and every fact are in npc-chat-feasibility.md §5.6 (decisions.md
D368).

To give a new line conditions in the Godot editor:

1. Add the line as above (a second line for the slot), with its own text.
2. With that line open in the **Inspector**, click **Conditions**.
3. Click **Add Element**.
4. Click the new empty box and type one condition, `fact=value`, with no
   spaces, for example `mood=bear`. Press **Enter**. Hover over
   **Conditions** to see every fact and value as a tooltip.
5. Repeat steps 3 and 4 for each further condition. All of them must hold.
6. Save with **Ctrl+S**, then run the tests. `test_npc_chat.gd` names a
   condition that is misspelled or not allowed on that topic.

In a text editor, add a line under the copy's `text` line:
`conditions = PackedStringArray("mood=bear", "asked_before=yes")`.

| Fact | Values | Means |
|---|---|---|
| `stage` | `opening`, `middle`, `final`, `over` | before year 1; an ordinary year; the last year of the match; after the match has ended |
| `mood` | `bull`, `bear` | the latest year's mood (`bull` before year 1) |
| `asker_leads` | `yes`, `no` | the player asking is first, or tied first, in the standings (never true or false before year 1) |
| `asked_before` | `yes`, `no` | this player has asked this trader this kind of question before, since the game was opened |
| `company_move` | `up`, `down`, `flat` | how the company the reply is about moved in the latest year; only on LAST MOVE, HOLDINGS, COMPANY, TIP and MY TRADES |

If several lines could be said, the one with the most conditions wins. A
trader's own lines (**Npc ID** filled in) still come before its strategy's.

Never change `topic`, `case` or `strategy` to reuse a line for something else
without checking the feasibility doc's table: those decide when it is said.

Write replies in **plain keyboard characters only**: straight quotes (`'` and
`"`), no curly quotes, accents or emoji. Chat shows anything else as `?`, so
the tests refuse it and name the line.

**Which words mean which question** are in `src/data/chat/keywords.tres`, one
list per topic (the table is in npc-chat-feasibility.md §5.4). Add a word to a
topic's `words` to make the traders understand it; each word lower-case, one
word only, and in one topic only. A company's name and ticker need no keyword.
Each block in the file is named after its topic (`[sub_resource ... id="tip"]`),
and its `topic` line is the topic's number in `NpcChatLine.Topic`
(`src/data/npc_chat_line.gd`): 0 is GREETING, 1 WHO_ARE_YOU and so on. GREETING
has no `topic` line because Godot leaves out a value that equals its default.
Saving the file from the editor may rename the blocks; that changes nothing.

#### Add a news file

1. In the Godot editor's **FileSystem** panel, right-click the `news` folder and
   click **Create New** > **Resource...**.
2. In the window that opens, type `NewsBook` in the search box, click
   **NewsBook**, then click **Create**.
3. Type a file name ending `.tres`, for example `extra.tres`, and click **Save**.
4. Add lines to its lists as in "Add a new line".

#### Add a company, an industry or a trader

Each is one file. Copy an existing one in `src/data/companies/`,
`src/data/industries/` or `src/data/traders/`, rename it, and give it a new `id`
(and a company a new `ticker`). An industry needs at least two companies and the
validator warns below three (design §3.2.3); a company's `industry` must be an
industry's `id`. A company's numbers are balance, not words: change them only with
the balance tool (§6, "Measure StalkleHeads balance"). Every file a match loads is
listed in `EarningsMarket.content_key`, so every player in an online match needs the
same set.

### Add a test

1. Put it in `tests/unit/`, in the file matching the unit under test, named
   `test_<what_it_checks>`.
2. Extend `GutTest`.
3. Use `StalksFixture` for content and state, and `FixedPriceModelStub` when you need
   prices to hold still so you can isolate one rule.
4. **Seed every generator** via `StalksFixture.rng(seed)`. A test that depends on
   unseeded randomness is a bug (decisions.md D5).

Conventions and current coverage are in [testing.md](testing.md).

### Add a rule to the year pipeline

Rules go in `YearResolver.advance_year()`, in the correct position in the ordered
sequence. **The order is load-bearing** — see [game-rules.md §4.1](game-rules.md) and
the two order traps described there. Record the new step in `YearResult` so the UI and
the tests can see it happened.

### Change how prices move

Write a new `PriceModel` subclass rather than editing `RandomRangePriceModel`. That is
what the interface is for (decisions.md D6).

### Change a game rule

1. Update [game-rules.md](game-rules.md) first, including *why*.
2. Add an entry to [decisions.md](decisions.md) if it is a divergence or a reversal.
3. Change the code.
4. Add or update a test that pins the new behavior.

### Measure StalkleHeads balance

The balance tool plays hundreds of seeded StalkleHeads matches with ten scripted
player strategies and prints how each did. Run it after any change to a StalkleHeads
number: a regime, a band, a multiple term, a company profile. What it measures, and
what it cannot, is in [testing.md](testing.md); how it is built is
[architecture.md §9](architecture.md).

From the project root:

```
<godot> --headless --path . --script res://tools/balance_report.gd
```

That is the default: 10-year matches, 400 seeds, every strategy, flow from the NPC
desk and the players, the short squeeze on. It plays the game's own StalkleHeads
year (`EarningsYearResolver`) and the game's own NPC desk, and takes about 15
seconds for 400 matches. To change
any of it, put a lone `--` after the script and the options after that. The `--` tells
Godot that what follows is for the script, not for the engine:

```
<godot> --headless --path . --script res://tools/balance_report.gd -- --years=25 --seeds=1000
```

| Option | Meaning | Default |
|---|---|---|
| `--years=N` | Match length in years | 10 |
| `--seeds=N` | How many matches to play | 400 |
| `--first-seed=N` | The first seed; the rest follow on from it | 0 |
| `--strategies=A,B,...` | Which strategies play, from `HOLD`, `LOWPE`, `HIGHPE`, `TREND`, `MOMENTUM`, `CONTRARIAN`, `INCOME`, `FOLLOW`, `RANDOM`, `BOND`, and `WHISPER`, which reads only the whispers and plays only when named (D234) | the ten, without `WHISPER` |
| `--flow=MODE` | What feeds the price's flow term. `all`: the NPC desk's trades and the players', as in the game. `desk`: the desk's only, so the players never move the market. `none`: nothing; the desk still trades and `FOLLOW` still copies it, but no price moves because of its trading | `all` |

**Balance levers, for a sweep.** These change a published balance number for one run
only. The real values in `src/sim/` never change; when the owner adopts a setting,
it is changed there as an ordinary code change (decisions.md D150).

| Option | Meaning | Published value |
|---|---|---|
| `--premium=G,S,L,D,X` | The regime premiums in turns of multiple, GROWTH, STEADY, SLOWING, DECLINE, DISTRESS | `1.2,0,0.24,-0.6,-1.4` |
| `--premium-scale=F` | The published premiums all multiplied by F. 2.5 is the first draft's wider spread | 1 |
| `--growth-stay=N` | GROWTH's chance of staying GROWTH, in percent. The rest of its row is respread in proportion (D150) | 42 |
| `--ageing=N` | Points a year added to the regime roll in GROWTH and SLOWING | 10 |
| `--no-squeeze` | No short squeeze can fire (design §5.3) | squeeze on |
| `--squeeze-chance=N` | A flat chance of a squeeze in a year when a company's short interest is flagged, in percent, in place of the published ramp. Still 0 when nothing is flagged | 20 rising to 50 (D272) |
| `--squeeze-chance-curve=P1:C1,P2:C2` | The chance by how shorted the most shorted flagged company is: C1 at P1% shorted or less, C2 at P2% or more, a straight line between. `10:25,75:50` rises from 25 to 50; `10:10,100:100` makes the chance the short percent. Still 0 when nothing is flagged (D271). `10:20,75:50` is the published rule | `10:20,75:50` (D272) |
| `--squeeze-size=N` | The squeeze's jump, in percent of the price for every point of short interest (capped at 150%) | 5 |
| `--short-target=T` | What the NPC desk's SHORT traders bet against: `highpe` (the highest P/E, the published rule) or `slowest` (the company whose earnings grew slowest, S4's first rule). The squeeze lands on that company | `highpe` |
| `--retention-slope=F` | The slope of the income trade-off (design §3.10a): retention is `1 + F * (35 - policy) / 100`. 0.5 halves it, 0 removes it, 0 to 2 allowed. Applied by rescaling the growth roll to a whole number, so a value other than 1 is accurate to about half a point of growth (D232) | 1 |
| `--flow-limit=F` | The flow clamp, as a fraction of fair value (design §3.10). 0 is the same as no flow reaching any price | 0.05 |
| `--flow-limit-99=F` | Scales the flow clamp with match length: unchanged at 10 years or fewer, moving in a straight line to F at 99 years (design §13.2's first long-match lever) | no scaling |
| `--flag-at=N` | The short-interest flag threshold, in percent of shares outstanding (design §5.3). A squeeze can only fire in a year when something is flagged | 10 |
| `--whispers=N` | Ordinary whispers a round. This and the next two change only what the `WHISPER` player hears, since whispers move no price, so they mean nothing unless `WHISPER` plays (D236) | 2 |
| `--whisper-odds=A,B,C,D,E` | Each source's chance of telling the true band, in percent, Rock Solid, Credible, Hit-or-miss, Questionable, Gossip. Each source's one-band-off chance is kept | `65,40,30,20,10` |
| `--no-squeeze-whisper` | No squeeze or crash whisper is heard | heard |
| `--reputation=on\|off` | Whisper-source reputation (D304). `off` is every source at its starting word all match, the game before D304 | `on` |
| `--rep-climb=N` | The meter at which a source climbs a word, in tenths (40 = +4) | `40` |
| `--rep-drop=N` | How far below 0 the meter goes before a source drops a word, in tenths | `20` |
| `--rep-heard=word\|person` | How often a source is heard: by its word now, or by the word it started with | `word` |
| `--whisper-sources=A,B,C,D,E` | How often each source is heard, as weights, in the same order. `5,15,25,30,25` makes Rock Solid one whisper in twenty. Each source keeps its honesty (D237). `1,1,1,1,1` is the even pick the game had before D238 | `5,10,25,30,30` |

**Trading on margin** (margin-trading-study.md, phase M0). These are not overrides
of a published number: they are the tool's own model of the accepted rules
(decisions.md D266), kept in `balance_match.gd` and written before the game had a
margin account. The game's own rules are `src/sim/margin_rules.gd`, with the same
default numbers; the tool does not call them. A
borrowing strategy re-borrows to its leverage every time it rebalances, which always
clears a call, so the strategy a call can actually catch is `HOLD`, which never trades
after year 1. A wiped-out strategy ends at 0 and plays no more.

| Option | Meaning | Default |
|---|---|---|
| `--margin=L` | Leverage a borrowing strategy rebalances to: holdings up to L times equity. 1 is no borrowing; 1.5 is the accepted limit, owing half of equity | 1 |
| `--margin-rate=F` | Yearly interest on what is owed, added at year end and truncated | 0.08 |
| `--margin-call=F` | A call when equity is below this share of holdings at year end | 0.30 |
| `--margin-clear=F` | A call not cleared is sold for at the next year's start, largest holding first, back to this share | 0.40 |
| `--margin-who=A,B` | Which strategies borrow; each must be playing | every strategy playing |

With `--margin` above 1 the report adds a table of the borrowers' calls, forced sales,
wipe-outs and what they still owed at the end, and the `summary:` line gains the
margin numbers and the share of borrowers wiped out.

**The investor crowd options** belong to a study, not to the game: the game has
no crowd ("the Street", docs/stalkleheads-tuning.md, "The investor crowd"). Each
defaults to off or to the study's starting value.

| Option | Meaning | Default |
|---|---|---|
| `--flow-gain=F` | Every recorded net share times F before the year prices it; the same as scaling `PriceIdentity.FLOW_GAIN` | 1 |
| `--crowd=F` | An investor crowd with F times the desk's starting money | 0 (none) |
| `--crowd-picks=N` | Companies each crowd cohort holds | 4 |
| `--crowd-hedge=F` | Share of a cohort's money kept off its strategy | 0.2 |
| `--crowd-speed=F` | Share of the way to its target a cohort moves each year | 0.5 |
| `--crowd-switch=F` | Share of the crowd's money handed out again each year by recent results ("fashion") | 0.1 |
| `--crowd-memory=N` | Years of return fashion ranks the cohorts by | 1 |
| `--crowd-handout=H` | How fashion's handout is weighted: `rank` (8:7:...:1), `rank2`, `rank3` or `return` | `rank` |
| `--crowd-shorts` | The crowd's shorts count in short interest | off |
| `--no-pump-flow` | The optional `PUMP` player's own trades never reach a price | off |

**The price-impact options** belong to a study, not to the game: the game trades
every order at the posted price whatever its size (docs/stalkleheads-tuning.md,
"Price impact"). Off by default.

| Option | Meaning | Default |
|---|---|---|
| `--impact=S` | Trading a fraction f of a company's shares in one window costs about S × f above the posted price (sells get that much less), for the players and the desk | 0 (none) |
| `--impact-limit=L` | The most one share's price can move for size | 0.5 |
| `--net-trades` | The players trade only the difference between what they hold and what they want; always on with `--impact` | off |

**`--market-news=M`** chooses the market news a match draws from: `shipped`
(the default, the content as it is), `none`, or `even`, where every company has
the same five lines and nothing else (bear crash -10, bear down -5, flat +5, bull
up +10, bull surge +15). While the content is part-written only some companies
have market news; `even` stands in for the finished set
(docs/stalkleheads-tuning.md, "Market news coverage"). Every run prints a
`market news:` line: how often a line moved a price, and the most-hit and
least-hit company.

**The market audit** is a second tool, `tools/market_audit.gd`. It plays
desk-only matches and prints the figures in docs/stalkleheads-market-audit.md:

```
<godot> --headless --path . --script res://tools/market_audit.gd -- --seeds=300 --years=10
```

Its options are `--seeds=N`, `--years=N` and `--market-news=shipped|even|none`
(default `even`). About 3 minutes at 10 years, 8 at 25.

**The cheap-stock options** belong to the audit's study of fixes
(docs/stalkleheads-market-audit.md, "The fixes, measured"), and both tools
take them. Off by default; the game has none of them.

| Option | Meaning | Default |
|---|---|---|
| `--news-percent` | A market news line's amount is a percent of its company's price, not dollars | off |
| `--fail-below=N` | A company fails when its price ends a year below N, not only at 0 | 0 |
| `--distress-margin=F` | The profit margin DISTRESS pulls toward (`RegimeRules.MARGIN_TARGET`) | 1 |
| `--reverse-split-below=N` | A company whose price ends a year above 0 and below N swaps ten shares for one at ten times the price | 0 (never) |
| `--distress-years-fail=N` | A company fails in its Nth year in a row in DISTRESS | 0 (never) |
| `--distress-loss=N` | What a year in DISTRESS costs a company, in dollars of its price, in place of the game's size (`RegimeRules.DISTRESS_LOSS`, D384). 0 switches the rule off | the game's |
| `--distress-drain=N` | N dollars off the price for each year in a row in DISTRESS, given back when the company leaves it. Kept only to reproduce a rejected result | 0 |
| `--collapse-chance=N` | A percent chance of failing outright, N for each year in a row in DISTRESS | 0 |
| `--growth-shift=N` | Points added to every company's revenue growth roll | 0 |
| `--distress-shift=N` | Points added to a growth roll drawn in DISTRESS only | 0 |

All of these are also options of `tools/market_audit.gd`, which prints a
"the next year for a cheap company" table: what a company priced 1-5, or
6-10, did the year after (failed, fell, held, rose, doubled or more). It also
takes `--tide=N` (the market tide's swing; 0 is no tide), and prints two
more tables: the share of years whose index move falls in each news band
(crash, down, flat, up, surge), and the phrase a company in DISTRESS gets on
its EARNINGS line, before and after D391.

`INDEX` holds only the index all match. `PENNY` buys every company priced 1
to 5 and holds the bond when there is none; `PENNY10` the same up to 10. Name
them in `--strategies` (stalkleheads-market-audit.md, "Other ways out").
The strategy table's `p10` and `p90` columns are the end worth in a bad and a
good match, one in ten each way.

**The market-swing options** belong to a study, not to the game
(docs/stalkleheads-tuning.md, "Market-wide swings"). Off by default.

| Option | Meaning | Default |
|---|---|---|
| `--tide=N` | The market tide (the game's since D387) moves by a roll of ±N a year in place of the game's 50; 0 is no tide | the game's |
| `--tide-keep=F` | Share of the tide kept each year: 1 is the game's walk, less fades toward 0 | 1 |
| `--tide-limit=F` | The tide's limit either way, in place of the game's 120 | the game's |
| `--bond-rate=F` | The bond's coupon moves F dollars a share from 3 when the tide is at its limit, down when the tide is up, in place of the game's 2 (D389); 0 is a fixed coupon. The strategies `SAVER` and `TSAVER` read the rate | the game's |
| `--sentiment-gain=F` | Sentiment's gain, as a multiple of `ValuationRules.SENTIMENT_GAIN` | 1 |

`DIPPER` and `RIDER` (name them in `--strategies`) time the whole market: the
index or the bond, by whether last year's market fell or rose. `REBOUND` buys
the companies with the most bad news still in their price
(stalkleheads-market-audit.md, finding 6). Every run prints
a `together:` line: how many companies moved the same way in a typical year.

With either set, the report prints an `impact:` line (the extra paid, players
and desk) and what each strategy paid over a match.

`PUMP` (name it in `--strategies`) plays as `TREND`, then puts everything into one
company in the last window. Every run also prints a `flow cap:` line: how often
flow sat on its cap. With a crowd, it prints a `crowd:` and a `fashion:` line.

The output's `levers:` line says what was overridden, and its last line, starting
`summary:`, has every figure a sweep compares on one line, for searching.

An unknown option prints the list above and exits with code 1.

**How long it takes**, measured on the original author's machine: about 15 seconds
for the default and six to ten minutes for 4,000 ten-year seeds. Several runs at
once share the processor, so four 4,000-seed runs side by side take longer each. Time grows
in step with years × seeds. The last line of the output says how long the run took.

**Reading the output.** The top lines are about the market: splits and bankruptcies
per match, the average yearly price move, how often a year was a bull year, and the
spread of closing prices. Then one row per strategy: its median and mean final net
worth, and its **win share**, the fraction of matches where it finished first (a tie
counts as a win for each). The last line names the leading strategy and compares its
win share with the 30% ceiling of property P4 (design §1). Two lines above the table
are about the NPC desk: how many short squeezes a match had and how often a company
was flagged, and which strategy the desk's richest trader followed at the end. The verdict only says
HOLDS or FAILS at 10 years, because P4 is defined for the default length only.

**The same seed always gives the same numbers.** If a change moves a figure, the
change did it.

### Checking what is left to write

StalkleHeads needs several hundred news lines, whispers and desk-trader chat
replies, one for each company, industry and move. The **content coverage page**
shows which are written and which are still to write. You can look up one
company or one industry, and there is an overall total. It is generated from the
content files every time, so it is never out of date and nobody keeps it by hand
(decisions.md D346).

**On the web.** The phone news page's **Coverage** tab is the same report
(D366): the overall percentage at the top (tap it for each kind), the grid
for one company, industry or Other in the middle, and **Every company** at
the bottom (tap it, then tap a row to open that company or industry in the
grid). Tap a column's name in **Every company** to sort by it: most written
first, then fewest, then back by industry (D367). A company's
**Description**, the paragraph the game's Company tab shows, sits under the
picker; tap its name to close or open it. Desk-trader chat replies
are under **Other**. Its numbers are as of
the last phone save or push to `main` that changed the content (tap ⟳ to
load them), not of your folder.

**Run it.** From the project root, in PowerShell:

```
<godot> --headless --path . --script res://tools/content_coverage.gd
```

If it prints `Identifier "CoveragePage" not declared in the current scope`
instead, Godot has not yet registered the tool's scripts. That happens the
first time after the files arrive, for example after pulling. Run the import
once, then run the command again:

```
<godot> --headless --import
```

It prints a line such as `Content coverage: 107 of 715 required slots written,
608 pending.` and writes **`content_coverage.html`** in the project folder.
Double-click that file in File Explorer to open it in your web browser. Run the
command again after writing lines; the page is replaced. The page is gitignored,
so it is never committed.

**Or from the editor** (D348):

1. Open the project in the Godot editor.
2. Click **News Flow** at the top of the editor.
3. Click **Save** in the tab's toolbar if the status line says **Unsaved**. The
   report reads the news files as saved, so unsaved edits are not in it.
4. Click **Update report** in the toolbar.
5. The status line shows the totals. The first time, the page opens in your web
   browser.
6. After writing more lines, click **Save**, then **Update report** again, then
   refresh the page in the browser. Only the first click opens the page, so
   each click does not open another browser tab.

**It also updates itself when the editor opens** (D363). If any content file is
newer than `content_coverage.html` (after running `pull.ps1`, say), the editor
writes the page again in the background a few seconds after it opens, and a
notice at the bottom right of the editor says **News Flow: the content changed
since content_coverage.html was written**. Refresh the page in the
browser to see it. Edits saved while the editor is open still need **Update
report**.

**Read it.**

1. **Overall**, at the top: the total, then a table with one row for each kind
   of line.
2. **Look up**: click **Company** or **Industry**, then pick one from the list.
   The grid has one row for each kind of line it needs and one column for each
   move: Crash, Down, Flat, Up, Surge. For whispers, the columns are the
   outcomes, Falls sharply to Rises sharply. Tick **Pending only** to hide rows
   that are finished.
3. **Every company**: every company with its count for each kind. Click a row to
   open it in Look up.
4. **Not tied to a company or industry**: the generic squeeze whispers and the
   chat replies of each desk role.

Each cell is one **slot**, which needs one line:

| Cell | Meaning |
|---|---|
| **✓ 1** (green) | Written. The number is how many lines fill it. Rest the mouse on it to see their ids. |
| **generic** (yellow) | Nothing written for this company or industry, but a line for *any* company or industry fits. The game would show that line, but it does not count. |
| **placeholder** (striped) | A line exists, but it still holds its placeholder text (`IN THE NEWS: {company}, crash`, `GREETING (VALUE): placeholder`). |
| **missing** (red outline) | No line at all. |
| **—** (dash) | Not needed, and not counted. Two cases: the Flat cell of **Market news · its own move** (D355), and the Holds cell of **Whisper · next year's outcome** (D364: a whisper never says holds). |

**What each company and industry needs.** These come from the owner's list.
`tools/content_coverage/requirements.cfg` says which rows count:

| Row | For | What fills it |
|---|---|---|
| Market news · market move | each company and industry | Market news aimed at it (`target_company` or `target_industry`), with the market's mood and move ticked: bear:crash, bear:down, any:flat, bull:up, bull:surge. A line whose mood is any fits every one of them. |
| Market news · its own move | each company and industry | Market news aimed at it, mood and moves left on any, with a movement condition on itself (Its subject, or its own name) for that move. Crash, Down, Up and Surge only: Flat is not needed (D355) |
| Company news · its own move | each company | Company news for it, with that move ticked |
| Industry news · its own move | each industry | An industry report for it, with that move ticked |
| Industry news · a company's move | each company | An industry report for the company's industry, with a movement condition naming the company (Company, its id) for that move |
| Whisper | each company and industry | A whisper about it (`subject`), with that outcome ticked. Falls sharply, Falls, Rises and Rises sharply only: Holds is not needed (D364) |
| Squeeze / squeeze-ends whispers | five of each | Any squeeze (or squeeze-ends) whisper |
| Chat replies | each desk role | One reply for each topic and case its role uses, 20 a role (19 for the short seller) |

Three rows are shown grayed as **optional** and do not count:
- company news paired with each market news line (see below);
- company news paired with each own-move market news line;
- company news with a movement condition on its industry.

To make one of them required, open `requirements.cfg` in a text editor, change
its `false` to `true`, save, and run the command again.

**A line that leaves the move on any fills no move slot.** Every slot is about
one move. A line ticked for any move is not written for any one of them.

**Chains are left out.** Any line joined to another by `requires` or
`requires_same_year`, at either end, belongs to a story of its own and counts
nowhere. The page's header says how many lines that is.

**Except a pair.** A company news line joined by Requires Same Year to one market
news line for the same company is that market line's **pair**. The market news
line must have no `requires` of its own, and nothing else may link to it. Both
then count: the market line in its slot, the company line in the optional paired
row. Anything more joined than that is a chain.

**If the content has a problem**, for example a line naming a company that does
not exist, the page says so in red at the top. The numbers may then be wrong.
Fix the problem first; the test suite names it too.

### Finding a news or chat line with a mistake

A line with a mistake (a misspelled slot, a company that does not exist, no
text, an id used twice) does not stop a StalkleHeads match. The match leaves it
out, and any news line that requires it (decisions.md D439, D440). To see
whether there is one:

1. In Godot, press **F5**, or click the **Play** button (the triangle) at the
   top right.
2. Start a single player StalkleHeads match, or host one.
3. If any line has a mistake, a box titled **NEWS AND CHAT PROBLEMS** opens over
   the match. It gives each line's id and what is wrong with it.
4. If no box opens, no line has a mistake.

The box is in development builds only, so a player never sees it. Joining
somebody else's match does not show it. The same list is on the news editor's
page after a push, and the news half is in the **News Flow** tab's **Problems**
strip after a save. None of them reports a line that is right but is hardly
ever shown, because its conditions are rare.

A mistake in a company, industry, trader or stalk file still stops the match.

### Writing news from a phone

The **remote news editor** is a web page that shows the same grid as the
content coverage page, on a phone or any browser. Tap a missing cell, write
the line, save it. Saved lines wait on the phone until **Send all**. GitHub
then writes them into the game's files with the game's own code, checks each
one, and commits the ones that pass to `main` (decisions.md D356, D357). No
Godot and no PC are needed to write a line; the PC only pulls them in later.

New lines go into their own book, `src/data/news/news_inbox.tres`, and stay
there until **File away inbox** in the editor moves each one to the book it
belongs in. That keeps phone commits out of the books you are editing on the
PC.

**What it writes.** One line for one coverage cell: market news, industry
news, company news or a whisper. The cell fixes every field except the words
(and, for market news, the effect amount and **Plays once**). A new market
line's amount starts at the cell's move: Crash -10, Down -5, Flat 5, Up 10,
Surge 15; change it before saving if you want another (D369). It can also
change the words of any line already written (D360), and write the paired
company news rows (D361). Its **Chat** tab writes the desk traders' chat
replies (D441; "Writing chat replies" below). Anything else, such as chains and
chatter, is done in the editor's News Flow tab.

**Who can save.** Only somebody whose GitHub account can push to this
repository, with a token made for it. The page is public but holds no data and
no secret: without a token it shows only the sign-in form.

#### One-time setup

Done once, on a PC, in a web browser signed in to GitHub. Code cannot do it,
because it is GitHub's own settings.

1. Push `main` to GitHub. The workflows in `.github/workflows/` only run once
   they are on GitHub.
2. On the repository's GitHub page, click **Settings** (top row, right).
3. In the left column, click **Pages**.
4. Under **Build and deployment**, set **Source** to **GitHub Actions**.
5. Click **Actions** (top row).
6. In the left column, click **News page**, then **Run workflow** (right),
   then the green **Run workflow** button. This publishes the page.
7. In the left column, click **News inbox**. Check it has a run named
   **News page data** with a green tick. The push in step 1 started it; it
   writes the data the page reads, on a branch of its own called `news-data`.
   If there is no run, push any change under `src/data/` or wait for the next.
8. Wait for both to finish (a green tick, a minute or two).

Then make the token the page signs in with:

1. On GitHub, click your picture (top right), then **Settings**.
2. In the left column, at the bottom, click **Developer settings**.
3. Click **Personal access tokens**, then **Fine-grained tokens**.
4. Click **Generate new token**.
5. **Token name**: anything, for example `news page`.
6. **Expiration**: 90 days.
7. **Repository access**: **Only select repositories**, then pick this
   repository.
8. Under **Permissions**, **Repository permissions**:
   - **Actions**: **Read and write** (to start a save and follow it);
   - **Contents**: **Read-only** (to read the page data).
   Leave everything else at **No access**. **Metadata: Read-only** is added by
   itself.
9. Click **Generate token**, then copy the token (it starts `github_pat_`). It
   is shown once.
10. On the phone, open `https://<your GitHub name>.github.io/<repository name>/`.
11. Paste the token into **Access token** and tap **Sign in**. Leave
    **Remember on this device** unticked unless typing the token each time is
    too much (below).

The token is kept in that phone's browser only, and by default only until the
tab is closed. **Remember on this device** keeps it after that. Tick it only
if this GitHub account has no other GitHub Pages site: every Pages site of one
account is the same origin to a browser (`<name>.github.io`), shares this
page's storage, and could read a remembered token (D358). **It cannot push code**: with
Actions and Contents read-only it can only start the repository's own
workflows, and the News inbox workflow writes nothing but news lines it has
checked. If the phone is lost, delete the token: steps 1 to 3 above, then
**Delete** beside it. When it expires, make a new one the same way and sign in
again.

#### Writing lines

1. Open the page and pick **Company**, **Industry** or **Other**, then a
   company or industry.
2. Tap a cell marked **missing**, **generic** or **placeholder**.
3. Tap **Write this line**, or **Replace placeholder** for a placeholder.
4. The gray pills say what the cell fixes. Type the words. The dashed buttons
   under the text put a `{company}` or `{industry}` token in at the cursor.
5. Tap **Save to send later**. The cell turns blue: a line is waiting.
6. Repeat for as many lines as you like. Each is kept on the phone, also if
   the page is closed. A half-written form is kept too.
7. Tap **Sync** (bottom), then **Send all**.
8. The page follows the run. Each line gets a tick or a reason. Usually a few
   minutes; the page can be closed meanwhile.

Tapping any cell shows the words of the lines already in it (D359), each with
**Edit** (D360). An edit changes the line where it is, in its own book. While
an edit is ready or sending, its cell is blue and reads **✓ 1 · edit**.

**Paired rows** (D361): a paired cell offers **Write a line paired with "…"**
for each market news line in the cell above it that can take one: aimed at
this company, and with no paired line yet. The form shows that market line.
The new line is shown only in a year that market line is. A market line takes
one paired line; once it has one, or one is ready to send, it is not offered
again. With none to offer, the cell says to write the market line first.

An edit is refused if the line changed after the page loaded it, for example
an edit made on the PC and pushed since. The page says so; tap ⟳ at the top,
check the line, and edit it again. Nothing is written over.

A line that fails its check goes back on the ready list with the reason. Tap
**Change**, fix it, save, and send again. Nothing that failed is committed.
**Nothing to save** means an edit has the same words as the line already in the
game: tap **Change**, then **Remove from ready**.

**See the run on GitHub** opens the run's page. The reason is under
**Annotations**, and every line of the batch is in the summary below it. GitHub
also writes "Process completed with exit code 1" there; that only says the run
failed, not why (D460).

**If `main` changes during a batch** (a push from the PC while the page is
waiting), nothing is committed and every line goes back to the ready list with
"main changed… Send again". Tap **Send all** again.

**One batch at a time.** **Send all** waits while a batch is still being
written. GitHub keeps only one waiting run of a workflow and cancels an older
waiting one, so the page never queues a second (D357). Up to 60 lines go in one
batch; any more stay ready for the next.

#### Writing chat replies

1. Tap **Chat** (bottom).
2. Pick a trader type in the list at the top. Under it is what that trader does
   each year. **How a reply is picked** opens the rules for matching a message
   to a reply.
3. Tap a kind of reply, for example **LAST MOVE · bought**. Untick **Pending
   only** to see the kinds already written too.
4. Read **What it is for**, **When** and the **Example**. The example shows what
   kind of answer fits; it is not proposed wording.
5. Type the reply. Under **Slots you can use here** is every slot this kind can
   use, with what it becomes; tap one to put it in at the cursor.
6. The line under the box shows how the reply reads in the game. A mistake, such
   as a slot this kind cannot use, is named there and **Save to send later**
   stays off until it is fixed. A warning about length can be ignored: the game
   cuts a reply at 200 characters, and the warning assumes the longest names.
7. Tap **Save to send later**, then send it from **Sync** as a news line.

The first reply for a kind takes the placeholder's place. Open the same kind
again to add another; several lines for one kind take turns. **Lines here** lists
what is written, each with **Edit**.

Curly quotes, long dashes and the one-character "..." a phone keyboard types are
turned into plain ones, because the game cannot show them.

The page cannot give a reply `conditions` or make it one trader's own
(`npc_id`): do that in the editor. Editing such a line from the phone keeps both.

Chat replies go straight into `src/data/chat/<type>.tres`, not into an inbox.
If that file has changes on the PC that are not committed, the pull stops and
names it; commit them and pull again.

The page's explanations and examples are in `tools/news_inbox/chat_help.gd`. The
kinds, the slots and the keywords come from the game's own code.

#### Bringing the lines to the PC

The lines are committed to `main` on GitHub. The easy way to have them in the
editor is to open the project with the launcher (next section), which does
steps 1 to 3 below for you. By hand:

1. Close Godot if it has this project open. The pull changes `.tres` files
   under it, and an open editor would reload them and drop unsaved work. A
   Godot with a different project open can stay open.
2. In PowerShell, in the project folder, run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\tools\news_inbox\pull.ps1
   ```

   It refuses, and changes nothing, if Godot has this project open, if the
   folder is not on `main`, or if `news_inbox.tres` has changes not yet
   committed. It tells which project a Godot has open from the command line
   Windows keeps for it; a Godot started with no project folder named (from a
   PowerShell window opened in the project folder, say) cannot be told apart,
   so it refuses for that one too and shows its command line (D362). It lists the
   commits it brought in.

   It also stops if a commit from the workflow changes a file that is not a
   news or chat book, or adds a section to a book that is not a news or chat
   block. Godot
   reads those files the moment the project opens, and a script section in one
   would run (D358). If it says **Do not open the project until this is
   understood**, don't: look at the commit it names on GitHub, and revert it
   there if it is not yours.
3. Open the project again.
4. Click **News Flow** at the top of the editor. The new lines are there, with
   ids marked `p` (`mkt_bear_crash_p1`), so they never clash with ids made on
   the PC.
5. Click **File away inbox** in the tab's toolbar. Each line moves to its own
   book.
6. Click **Save**, then commit.

An edited line, or a replaced placeholder, is not in the inbox: it was
changed where it was, so the commit touches that line's own book. `pull.ps1`
lists each line as `<id> (<book>)` under its commit.

**To keep clashes rare:** run `pull.ps1` before you start editing news on the
PC, and commit when you finish. A clash then needs the same line changed on
the phone and on the PC between two pulls.

#### Opening the project with the launcher

`tools\open_project.cmd` opens the project in the Godot editor after
running `pull.ps1`, so phone news is always in before the editor opens
(decisions.md D362). It is optional: opening Godot any other way still works,
and it opens only this project.

Make a desktop shortcut to it, once:

1. Open **File Explorer** and go to the project folder.
2. Double-click the **tools** folder.
3. Right-click **open_project.cmd** (its type column says *Windows Command
   Script*).
4. Click **Send to**, then **Desktop (create shortcut)**.

Then, each time you want to work on the project:

1. Double-click **open_project.cmd - Shortcut** on the desktop. A black
   window opens.
2. The first time only, a window titled **Pick
   Godot_v4.7.2-stable_win64.exe** opens. Go to the folder you extracted
   Godot into (section 2), click **Godot_v4.7.2-stable_win64.exe**, and click
   **Open**. The launcher keeps that path in `tools\godot_path.local.txt`,
   which git ignores. To pick again (after moving Godot), delete that file.
3. The black window shows what `pull.ps1` says.
   - If it brought lines in, it lists them, opens Godot, and waits: read the
     list, then press **Enter** to close the window.
   - If there was nothing new, it opens Godot and closes by itself.
   - If `pull.ps1` stopped, its message stays on screen and the window asks
     **Open Godot anyway? (y/n)**. Type `n` and press **Enter** to sort the
     problem out first (the message says how), or `y` to work without the new
     lines for now.
   - If Godot already has this project open, it says so and opens nothing.

#### When pull.ps1 stops on a clash

If a book has changes here that are not committed, `pull.ps1` stops and says
**Commit your work on those files**. Commit them, run it again.

If the same lines changed here and on GitHub, it stops with **these files
changed both here and on GitHub**, lists each file, and under it the lines
the phone changed in it (`from the phone: mkt_bear_crash_3 (market.tres)`).
Nothing has changed in the folder. Then either:

**Keep one side of that book whole** (no file editing):

1. Decide whose version of the book to keep: the PC's or the phone's.
2. In PowerShell, in the project folder, run `git merge origin/main`.
3. To keep the PC's version, run
   `git checkout --ours src/data/news/<book>.tres`; to keep the phone's, the
   same with `--theirs`.
4. Run `git add src/data/news/<book>.tres`.
5. Run `git commit --no-edit`.
6. Open the project, click **News Flow**, and check the book shows no errors.
7. Make the other side's change again by hand, in the editor or on the phone.

This throws away the other side's changes to that whole book, not only the
clashing line.

**Or keep both, line by line:**

1. Run `git merge origin/main`. Git writes both versions into the book,
   between `<<<<<<<`, `=======` and `>>>>>>>` marker lines.
2. Open the book in a text editor. VS Code shows **Accept Current**,
   **Accept Incoming** and **Accept Both** above each clash.
3. For each, keep the lines you want and delete the marker lines.
4. Run `git add src/data/news/<book>.tres`, then `git commit --no-edit`.
5. Open the project, click **News Flow**, and check the book shows no errors.

Until step 4, `git merge --abort` puts everything back as it was.

## 6a. Playing a networked match yourself

Multiplayer needs two copies of the game running. **You do not need to export a
build for this** — the editor can launch several instances at once, and that is
the fastest loop by a wide margin.

In the Godot editor:

1. In the top menu bar, click **Debug**.
2. Choose **Customize Run Instances...** (on Godot versions before 4.2 this is
   **Run Multiple Instances** with a submenu instead).
3. Tick **Enable Multiple Instances** and set the number to **2**.
4. Click **OK**.
5. Press **F5** (or the play button, top right). Two windows open.

Then use the **DEV** panel in the top-left corner of each window: click **HOST**
in one window and **JOIN** in the others. The address and port are pre-filled for
the same machine, so neither needs typing. The title screen itself has no direct
host or join; the DEV panel is the only way in, and only a debug build has it
(decisions.md D86). To host StalkleHeads, click the button under
Port until it reads **StalkleHeads**, then **HOST** (decisions.md D194). Up to ten
windows can join one host.

### Skipping the menu with flags

Clicking through the menu in two windows gets old fast, so the game reads a few
command-line flags and goes straight into a match. In the **Customize Run
Instances** dialog each instance has its own arguments field:

- instance 1: `--host`
- instance 2: `--join`

Press **F5** and you are in a lobby with two players, nothing typed. The host is
named "Host" and the joiner "Guest" so the windows are told apart at a glance.

| Flag | Meaning |
|---|---|
| `--host` | Open a local lobby immediately |
| `--join` | Join `127.0.0.1` immediately |
| `--join=<address>` | Join a specific host |
| `--port=<n>` | Listen on, or connect to, this port (default 42420) |
| `--name=<name>` | Play under this name |
| `--seed=<n>` | Host with a fixed match seed, to reproduce a bug |
| `--ready` | Ready up as soon as the lobby is joined |
| `--autostart` | Host: start the match as soon as everybody is ready |
| `--game=stalkleheads` | Host a StalkleHeads match instead of the base game (decisions.md D192) |

They work from a terminal too, in either form:

```
<godot> --path . --host
```

```
<godot> --path . -- --join --name=Ada
```

`--autostart` with `--ready` on the other instance takes two windows from launch
to a running match with no input at all:

```
<godot> --path . --host --autostart --port=44701
```

```
<godot> --path . --join --ready --port=44701
```

Worth knowing about: this is how the "client didn't load anything" bug was found.
The suite could not reach it, because two `Main` instances cannot coexist in one
process, and reproducing it by hand meant clicking through two windows every
attempt. With these flags it is two commands and a log file.

A flag-launched host turns **loans on** and uses a ten-year match. That is
deliberately not the same as `GameSettings`' own defaults: these flags exist for
testing the game, and the loan panel is part of it.

If the auto-host or auto-join fails — a busy port, no host to connect to — the
game falls back to the menu with the reason on it rather than sitting on a blank
screen.

**These are debug-build only.** `LaunchArgs.from_command_line()` returns "show
the menu" in an exported release build, so a shipped game cannot be made to
auto-host by a stray argument. The parsing itself is pure and always works, which
is what makes it testable — see `tests/unit/test_launch_args.gd`.

### Without the editor

Run the project twice from a terminal, from the project root:

```
<godot> --path .
```

Use the **console** executable so you see `print` output. Running one instance
this way and one from the editor works too, which is handy when you want the
editor's debugger attached to only one side.

### Why not an exported build?

You can, but exporting needs the **export templates** for your exact Godot
version — a separate download of several hundred megabytes, matched to
4.7.2.stable. Worth doing when you want to test the real shipped artifact, and a
waste of time for everyday multiplayer work. [exporting.md](exporting.md) covers
the templates and the export presets.

### What the automated tests can and cannot cover

The suite runs a real host and client over real ENet in a single process, so the
handshake, the economy and the disconnect behavior are all tested without any of
this (see [testing.md](testing.md)). What it cannot test is two *processes*:
`Main` uses the scene tree's single default `MultiplayerAPI`, so two `Main`
instances in one process overwrite each other's peer. Anything about the real
two-window experience has to be checked by hand, the way described above.

---

## 6b. Playing across two machines, without Steam

Direct connection is the **fast path for testing**, and it stays that way after
Steam exists. No accounts, no store, no second Steam install, and it is what
the automated suite uses. Save Steam for testing Steam.

On the machine that will host, find the address to give out:

```
<godot> --headless --script res://tools/lan_check.gd
```

It prints the best candidate and the alternatives. More than one is normal: a
developer machine is usually on several networks and most of them are virtual.
On the machine this was written on, Godot reported nine addresses and the real
one was eighth — WSL, Hyper-V and VirtualBox all offer plausible-looking
addresses no other computer can reach.

Then:

1. On the host machine: click **HOST** on the **DEV** panel (top-left corner).
   The lobby names the address, which is the same one the tool printed.
2. On the other machine: type that address into the DEV panel's **Host** box,
   then click **JOIN**.

The port is 42420 on both by default. The host listens on every network
interface, so there is nothing to configure beyond the address.

If they cannot see each other, it is nearly always the wrong address of the
several, or Windows Firewall quietly refusing — see
[exporting.md section 5](exporting.md).

Running a build rather than the editor on the far machine is covered in
[exporting.md](exporting.md), but note you do not need one: Godot and a copy of
the project work just as well for testing gameplay.

---

## 7. Conventions

Full detail in [../CLAUDE.md](../CLAUDE.md). The ones that bite most often:

- **Everything is typed.** Untyped declarations are a *parse error*, not a warning.
  `var x := 5` (inferred) is fine; `var x = 5` will not load.
- **All money is `int`.** Never a float for cash, prices, dividends or balances.
- **Randomness is injected**, never global `randi()`. `Array.shuffle()` and
  `pick_random()` are banned in all of `src/` for the same reason, and
  `test_conventions.gd` checks it.
- **`snake_case`** files and functions, **`PascalCase`** classes and nodes,
  **`CONSTANT_CASE`** constants, **past-tense** signal names (`year_advanced`, not
  `advance_year`).
- **Connect signals in code**, not in the editor's Signal panel, so connections appear
  in diffs.
- **Nodes never reach into parents or siblings.** They emit; listeners decide.
- **No per-node color overrides.** Colors live in the shared `Theme`.

---

## 8. Committing

- Run the suite before committing. It takes several minutes (about nine on a
  busy machine, December 2026).
- `.godot/` is generated and gitignored. Never commit it.
- The Steamworks SDK is **not redistributable** and must never be committed, even to
  a private repository. `.gitignore` already blocks the usual paths.
- `.uid` files next to scripts are generated by Godot 4.4+ and *should* be committed —
  they keep resource references stable.
- Opening the project in the editor rewrites `project.godot`: it reorders keys and
  **deletes any comments you put in it**. That is Godot tidying its own file, not a
  problem — but it means **`project.godot` cannot hold documentation**. Reasoning for
  a setting belongs in [decisions.md](decisions.md), which is exactly why
  `untyped_declaration=2` is explained there (D18) and not in a comment beside the
  setting. The same applies to `export_presets.cfg`.
- A phase is not complete until its documentation is updated (decisions.md D20). The
  checklist is in `CLAUDE.md`.

---

## 9. Troubleshooting

**"Tests fail immediately" / "GUT doesn't know where to find the tests"**
You are probably missing `--path .` or running from the wrong directory. GUT reads
`.gutconfig.json` from the project root.

**Scripts fail to load with "has no static type"**
That is decisions.md D18 working as intended. Add the type annotation.

**No GUT tab in the editor**
*Project → Project Settings → Plugins* and tick *Gut*, then restart Godot. The plugin
is already enabled in `project.godot`, so this is rarely needed.

**Weird import errors, or classes not found**
Delete the `.godot/` folder and re-run `--headless --path . --import`. It is a cache
and is safe to discard.

**`godot` not recognized**
It is not on PATH by design. Use the full path to the console executable, or set up
the alias in §2.

**An exported build reports a content error the tests do not**
Godot's export cache kept an old copy of a `.tres` file. See
[exporting.md](exporting.md), "The build has content the files do not".

**An exported build's volume sliders do nothing, or the music is too loud**
The editor exported with an old copy of the audio bus layout. Reload the
project before exporting; see [exporting.md](exporting.md), "Reload the
editor after a pull".

**A test passes locally but behaves oddly in the editor**
The editor's GUT panel and the CLI use the same runner, but the editor keeps scripts
loaded between runs. Restart the editor if results look stale.

---

## 10. Where the game writes its log

Godot writes a log file for an exported build, which is the quickest way to see
what a player's copy actually did. On Windows:

```
%APPDATA%\Godot\app_userdata\Stalks Stalks Stalks\logs\
```

`godot.log` is the current run. Older runs sit beside it with the date and time
in the name, five of them before the oldest is dropped. The folder is the
project's `user://` directory, so it is also where the settings file lives.

This is on by default for PC exports and nothing in `project.godot` changes it.
Editor and `--headless` runs write there too, which means **a test run will
push a real session's log out of the window** - copy a log worth keeping before
running the suite.

A build also prints to a terminal if it is started as
`StalksStalksStalks.console.exe` rather than the plain `.exe`, which is the
same distinction as the two Godot executables described above.

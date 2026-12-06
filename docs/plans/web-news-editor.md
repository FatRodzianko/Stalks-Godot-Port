# Plan: one web app for news content

**Status, 2026-12-06: agreed for Phases 0 and 1 only.**
- Phase 0 (the filter fix) is built, as decisions.md D365.
- Phase 1 (the report and the phone page become one page) is built, as
  decisions.md D366. It folds the report into the existing Coverage tab
  rather than a tab of its own, and shares the sums, not a renderer.
- Phases 2-5 (News Flow on the web) are **parked** by the owner's choice.
  They are feasible: the costs are in §8, not a blocker. News Flow stays a
  tab in the Godot editor. The rest of this document is kept so the work can
  be picked up later.

Goal: the StalkleHeads news page on GitHub Pages
(`tools/news_inbox/web/`) becomes the one place to write news. It covers:

1. The content coverage report (`content_coverage.html`).
2. The phone news writer and editor (the page as it is today).
3. Everything the News Flow tab (`addons/news_flow_chart/`) does.

Read first: decisions.md D346, D355-D364; news-flow-chart.md;
development.md, "Writing news from a phone".

---

## 1. What exists today

| Piece | Where it runs | What it decides |
|---|---|---|
| Coverage report | `tools/content_coverage.gd` writes one HTML file; the PC writes it locally (D363) and the workflow publishes it (D362) | `ContentCoverage` (GDScript) |
| Phone page | Pages; reads `coverage.json` from the `news-data` branch | Nothing. It shows data and sends requests (D356) |
| Write path | `news-inbox.yml`: `check` (Godot, read-only) → `commit` (pushes, no Godot) → `publish` (data) | `NewsRequest`, `SlotTemplates`, `NewsIdMaker`, `NewsBookTextWriter`, the validator |
| News Flow tab | Godot editor only | `NewsGraph`, `NewsBookEditor`, `NewsFilter`, `NewsLayout`, `NewsChainNames`, `NewsProblems` |

What the phone path can write today:

- New line: one coverage cell only (slot-bound), saved into `news_inbox.tres`.
- Edit: only the owner's fields (`headline`, `text`, `amount`, `plays_once`).
- Pair: one `requires_same_year` link from company news to market news (D361).

It cannot write any of these:

- `requires`;
- other same-year links;
- `move_conditions`;
- mood or moves;
- subject fields;
- deletes;
- chain names;
- an item that fills no coverage cell.

Content today: 9 books, about 200 news items. 3 use `requires`. About 25 use
`move_conditions`. One chain is named.

---

## 2. Design rules this plan keeps

- **Godot decides, the page shows** (D356). Every rule that changes a book
  runs in the game's own GDScript, in the workflow. The page never writes
  `.tres` text.
- **Book text is written as the editor writes it** (D356,
  `NewsBookTextWriter`). An editor save afterwards is byte-identical.
- **Security layers from D358 stay**:
  - the job that runs Godot cannot push;
  - the commit job checks the patch as text;
  - every name is checked against `NAME_PATTERN`.
- **No silent overwrite** (D360). Every edit carries `seen`, the values the
  page showed when it opened the item.
- **No build step, no npm packages, no CDN.** The page's CSP stays as it is
  (D358). The JS is plain files a stranger can read.

---

## 3. How edits get from the browser into `src/data/news/*.tres`

### 3.1 Verdict: the same pipeline, widened. No new design.

The inbox pipeline already does the hard parts:

- token and auth;
- batches;
- the check/commit split;
- the stale check;
- the result per line;
- `pull.ps1`'s clash report.

A graph edit is one more kind of request. It goes through the same three
jobs. What has to change:

| Change | Where | Why |
|---|---|---|
| New request actions: `link`, `unlink`, `link_same_year`, `unlink_same_year`, `set_conditions`, `set_fields` (all fields, not only the owner's), `add_free` (any kind, not slot-bound), `remove_from_tree`, `delete`, `rename_chain`, `file_away` | `news_request.gd`, `apply_request.gd` | Each one calls the same `NewsBookEditor` method the News Flow tab calls. One rule, two front ends. |
| Writer can change array fields and add or remove a `MoveCondition` sub-resource, and remove an item block | `news_book_text_writer.gd` | Today it appends a block and sets scalar fields only. **This is the riskiest piece** (§6, Phase 3). |
| A line may change **more than one book** | `check_batch.sh`, `verify_request.gd` | Delete and remove-from-tree cut arrows in other books. The check changes from "exactly one book" to "exactly the books this action names, and no others". |
| Two non-book files allowed | `commit_batch.sh`, `pull.ps1` | `src/data/news_chains.cfg` (rename) and `src/data/news_retired_ids.txt` (delete). Each is checked as text: `id = "name"` lines and id-per-line, both against `NAME_PATTERN`. No other file. |
| Verify step widened | `verify_request.gd` | Check 2 ("reloads with the fields meant") covers `requires`, `requires_same_year` and conditions. Check 3 ("every other line unchanged") allows exactly the arrows a delete cuts. Check 4 (coverage cell DONE) applies to slot adds only. |

**Spike first** (Phase 3 starts with it). Saving from a headless *editor*
(`<godot> --headless -e`) keeps `uid` lines (news-flow-chart.md §1.1,
finding 2). It may also be byte-stable now that the books are in editor
order. If it is, the workflow could save through the editor. That would
mean no new writer code. It would also mean running the editor in CI,
which is slower and less predictable. Decide after the probe, not before.

### 3.2 Latency is the cost of this design

Every send is one Actions run, about 2 to 4 minutes. That is fine for
writing words. For drawing ten arrows in a row it is not. So:

- **Edits queue locally**, the same way phone lines do now (D357).
- **The chart shows queued edits at once**:
  - a dashed arrow for a pending link;
  - a struck-through arrow for a pending unlink;
  - a badge on the box.
- **Send all** sends the batch.
- **Discarding a queued edit is the undo.** After a commit, the undo is
  `git revert`. This is weaker than the editor's Ctrl+Z, and the plan does
  not pretend otherwise.
- The batch limit (60 lines, 65,535 characters) holds. A typical chain
  session is well under it.

### 3.3 Conflicts with editing in the Godot editor at the same time

Possible clashes:

| Case | What happens | Covered by |
|---|---|---|
| PC change **pushed**, then a web edit to the same item | Refused: "changed after this page loaded it" | `seen`, extended to `requires`, `requires_same_year`, `move_conditions` |
| Web commit, then PC opens Godot without pulling | `pull.ps1` refuses while Godot has the project open (D362) | Already |
| PC change **not pushed**, web edit to the same item | Git clash on pull. `requires` is one line per item, so two sides changing one item's links clash, and different items do not | `pull.ps1` names the web's lines under the clashing book (D360) |
| Web delete of an item the PC just linked to | The validator, run after the pull on the PC, reports a `requires` naming a missing item | Problems strip, and the test suite |

**The real fix is one editing place, not more checks.** Once the web page
does everything the tab does, freeze the tab's editing (§5). Then only one
place writes chains, and the last row cannot happen.

### 3.4 Validation: where each check runs

| Check | Today | In the web app |
|---|---|---|
| Content validator (`ContentLibrary.validate`) | Godot only | Still Godot only, in the `check` job. Its news errors also go into `coverage.json` (`problems`), written by `write_news_problems.gd` in the `publish` job. This becomes the web Problems list. |
| Loop in `requires` | `NewsGraph.would_loop` | **JS too, as a hint.** It is a 15-line graph walk. Refusing before Send saves a 3-minute round trip. Godot still decides. |
| Same-year allowed pairs | `NewsBookEditor.same_year_refusal` | **Exported as data**: a kind-to-kind table in `coverage.json`. JS only looks up the table. |
| Id generation | `NewsIdMaker` | Godot only. The page shows "new item" until the commit names it. |
| Filter subjects | `NewsFilter` | Exported as data (§4). |
| Coverage states | `ContentCoverage` | Exported as data, as now. |
| Chart layout | `NewsLayout` | **Ported to JS.** It has to run on whatever set of boxes is on screen, so it cannot be precomputed. It is pure (290 lines), and a shared-fixture test keeps the two in step (§7). |

The rule: **JS may hint, never decide.** Anything JS checks, Godot checks
again. Anything JS computes that is a game or content rule comes from data
Godot exported. The one exception is layout, which is presentation, not a
rule.

### 3.5 Rules that live only in GDScript

| GDScript | What happens to it |
|---|---|
| `NewsFilter` | Stays the one source. `export_page_data.gd` writes each item's filter facts: `subjects` (named), `could_be` (the (any) matches), `mood`, `moves`. The JS filter becomes set lookups. |
| `content_coverage.gd` | Unchanged. Its output is already data. |
| `slot_templates.gd` | Unchanged, for slot adds. Free adds (`add_free`) use `NewsBookRouter` and `NewsIdMaker` in the workflow. |
| The Problems check | Runs in the `publish` job. The result goes into `coverage.json`. |
| `NewsGraph` (chains, roots) | Exported: `chains: [{root, name, ids}]`. Chain names follow their root in GDScript, so JS never moves a name. |
| `NewsLayout` | Ported (presentation; see §3.4). |
| `NewsItemSummary` (box text) | Exported per item (`summary`), so a box reads the same in both places. |

---

## 4. The filter, and the known bug

**The bug.** `NewsFilter._subject_matches` checks only an item's own subject
field.

- An industry headline never matches a company subject. It returns false
  whenever `subject_is_industry` is false.
- `move_conditions` are never read.

Example: `ind_tech_any_p5` (in `news_inbox.tres`) has the condition
"Company: BoobTube, Flat". With Subject set to BoobTube it is not listed,
and the list shows nothing.

**Proposed rule.** It applies to both the tab and the web, because the web
uses the tab's rule through exported data. An item matches a subject when
either of these holds:

1. Its own subject field names it (unchanged); **or**
2. any of its `move_conditions` reads that subject:
   - a `COMPANY` condition matches when `target_id` is the company;
   - an `INDUSTRY` condition matches when `target_id` is the industry.

`ITS_SUBJECT` and `ITS_INDUSTRY` conditions add nothing. They resolve to
the item's own subject, which rule 1 already covers.

Not added, on purpose:

- **An industry headline under a company subject without a condition naming
  that company.** A Tech headline is not about BoobTube unless it says so.
  It could come in under **Include (any)**, as a Tech company's industry.
  That is a choice for the owner (open question Q1).

**Where it is fixed.** In `NewsFilter`, with tests in
`tests/unit/test_news_filter.gd`. It is Phase 0: shippable alone, needed
whether or not anything else here is built. The web filter then gets it for
free from the exported `subjects`.

---

## 5. What becomes of the News Flow plugin

**Recommendation: keep, then freeze editing, then decide on retiring.**

| Stage | When | What the tab does |
|---|---|---|
| Kept | Phases 0-3 | Everything, as now. It is still the only place for delete, rename, free adds and File away inbox. |
| Frozen | After Phase 4 reaches parity and the web has been the main tool for a few weeks | Read-only chart, Problems, Update report. Editing controls hidden behind a project setting. No new features. Its `core/` stays, because the workflow calls `NewsBookEditor`, `NewsGraph` and `NewsFilter`. |
| Retired (optional) | Only by a decision of its own | Delete `ui/` and `editor/`. **`core/` is never retired**: it is the rule engine for the web. It would move to `tools/news_core/` or `src/tools/`. |

Why not retire early:

- The tab works offline.
- It has real undo.
- It is the fallback if GitHub Actions or Pages changes under us.

---

## 6. Phases

Each phase ships alone. Each phase meets the CLAUDE.md doc gate: porting
plan, architecture, decisions, testing, glossary, README, and
development.md for how-to.

Effort is in working sessions (one session is about an afternoon).

### Phase 0: fix the News Flow subject filter — **done 2026-12-06** (D365)

- **What:** the rule in §4, in `NewsFilter`.
- **Test:** GUT, new cases in `test_news_filter.gd`:
  - a company condition matches;
  - an industry condition matches;
  - `ITS_*` conditions change nothing;
  - the `ind_tech_any_p5` case.
- **Effort:** under one session.
- **Risk:** low. Tool-only, no game rule touched.

### Phase 1: the report and the page become one

- **What:**
  - **Report** becomes a tab of the page, not a separate file. It shows
    the totals, the per-company and per-industry tables, and "Every
    company".
  - The report's **Look up** is dropped. The page's own grid is that look-up.
  - Every cell in the report tables links to the grid with that subject and
    cell open, where **Write** or **Edit** is.
  - The **Pending only** and kind choices filter the report too: "what
    fits this news type".
  - `page_template.html`'s script moves to a shared `report.js`. The web
    page loads it as a file (CSP). `coverage_page.gd` inlines it into the
    local file. **One renderer, two places.**
  - The standalone `content_coverage.html` is still published, for one
    phase, then dropped from Pages. The local copy (D363) stays.
  - Text areas get `spellcheck="true"` (the browser's own spellcheck; free).
- **Test:**
  - GUT for `coverage_page.gd` inlining the script and keeping the escapes
    (`test_the_page_data_cannot_close_its_script`);
  - JS unit tests for `report.js` (§7);
  - the in-app browser, against a stand-in API, as D359-D362 were.
- **Effort:** 1-2 sessions.
- **Risk:** low. No write path changes.

### Phase 2: News Flow on the web, read-only

- **What:**
  - A **Flow** tab, aimed at a desktop browser (the phone gets a list
    view only):
    - chains list (with names);
    - news item list with search;
    - the filter strip (Kind, Subject, Mood, Move, Include (any));
    - **Show all on chart**;
    - an SVG chart with boxes, `requires` arrows and same-year arrows;
    - **Arrange**, plus pan, zoom and scroll-into-view;
    - a details panel showing every field;
    - **Problems**.
  - New data in `coverage.json`, all from GDScript:
    - per-item filter facts;
    - `summary`;
    - every field;
    - `chains`;
    - `problems`;
    - the same-year table.
  - `NewsLayout` is ported to `layout.js`.
- **Test:**
  - GUT: `export_page_data` writes the new fields. A fixture test makes
    Godot write filter and layout cases to `tests/fixtures/web_cases.json`,
    and both the GUT test and the JS test read it, so the two cannot drift
    (§7).
  - JS: filter lookups, layout, loop hint.
  - Browser: the manual steps, plus screenshots at desktop width.
- **Effort:** 2-3 sessions.
- **Risk:** moderate. SVG chart interaction (drag, pan, zoom) is
  hand-written UI with no library. Layout must match the tab's.

### Phase 3: graph edits from the web

- **What:**
  - Starts with the §3.1 spike: writer extension vs. a headless-editor save.
  - Then the edits:
    - draw and remove `requires` arrows (drag between boxes, or a picker
      in the details panel);
    - same-year arrows;
    - **Move Conditions** rows (add, tick moves, remove);
    - **Requires**;
    - **Requires Same Year**;
    - **Plays Once**;
    - every field of an existing item: mood, moves, subject, text,
      headline, amount.
  - Queued locally with pending marks on the chart (§3.2).
  - The workflow's new actions, the widened verify, and `seen` on every
    field.
- **Test:**
  - GUT for every new `NewsBookTextWriter` operation on strings: set an
    array; add, change and remove a condition. Each is checked for an
    editor-identical layout against fixtures cut from the real books.
  - GUT for `NewsRequest` parsing and refusal of each action.
  - Linux runs of the three jobs against a local bare repository, as D360
    and D361 were: a link, a loop (refused), a stale edit (refused), a
    condition added and removed, and a tampered patch (refused).
  - **By hand, once per writer change:** the editor re-saves a
    web-written book byte-identical.
- **Effort:** 3-4 sessions. The spike may move this by a session either way.
- **Risk:** **high**.
  - The writer touches `.tres` structure (sub-resources, the list line),
    not just values.
  - The security allow-list (D358) has to be re-reviewed for the wider
    request.
  - A mistake here is a broken book on `main`. It can be reverted, but it
    stops the game loading until it is.

### Phase 4: parity: create, delete, rename, file away

- **What:**
  - **+ New news item** of any kind, not slot-bound (router and id maker
    in the workflow).
  - **Remove from tree** and **Delete resource**, with the same
    confirmation that names linked items (D231).
  - Retired ids written.
  - **Rename chain** (`news_chains.cfg`).
  - **File away inbox** (moves lines between books; multi-book).
- **Test:**
  - GUT for the writer's block removal and the multi-book verify;
  - Linux job runs: delete with arrows, rename, file away of a mixed
    inbox;
  - `pull.ps1` against a bare repository with the two new files.
- **Effort:** 2-3 sessions.
- **Risk:** moderate to high.
  - Multi-book commits.
  - Two non-book files are let past the commit job, and that widens the
    attack surface.

### Phase 5: freeze the tab

- **What:**
  - hide the tab's editing;
  - development.md switches its how-to to the web;
  - a decision records the freeze.
- **Test:** the editor smoke check (D300) still passes; manual steps.
- **Effort:** under one session.
- **Risk:** low.

**Total:** about 10-14 sessions for the full port. About 4-6 for the smaller
version (§9).

---

## 7. Testing JavaScript

There is no JS test setup today. The page was tested by hand in a browser
with a stand-in API (testing.md, "Remote news editor").

Proposal:

- **Node's built-in test runner** (`node --test tools/news_inbox/web/tests/`).
  - No npm packages and no `package.json` dependencies, so there is
    nothing to install or update but Node itself.
  - Pure logic (filter lookups, layout, loop hint, report rendering,
    queue) lives in modules with no DOM access, the same split as
    simulation and nodes in CLAUDE.md.
- **Shared fixtures keep GDScript and JS in step.**
  - A GUT test writes `tests/fixtures/web_cases.json` from the real rule
    (`NewsLayout`, `NewsFilter` export) and fails if the committed file
    is out of date.
  - The JS tests read the same file.
  - If the GDScript rule changes and the JS does not, a test fails
    (D60's rule: checked, not trusted).
- **CI:** a small workflow runs `node --test` on pushes that touch
  `tools/news_inbox/web/`. GUT stays local, as now.
- **DOM and UI:** by hand in the in-app browser, as numbered steps in
  manual-testing.md. No browser automation framework: that would be one
  more dependency for a successor.
- **The cost:** Node becomes a second toolchain. development.md must say
  how to install it on Windows and how to run the tests in PowerShell.

---

## 8. Reasons not to combine these

These carry real weight. Read them before approving Phase 2 onward.

1. **Two front ends for one rule set.**
   - Data export keeps the *rules* in GDScript.
   - The chart, filter UI, details panel and queue are still a second UI,
     about 1,300 lines of `news_chart.gd` and 540 of `details_panel.gd` to
     match in JS.
   - A new news field, past its data class (needed in any design), is added
     in these places:
     - the tab's details panel, until the tab is frozen;
     - `export_page_data.gd`, so it reaches the page;
     - `NewsRequest` / `apply_request.gd`, which check each field by name;
     - the page's JS.
   - `NewsBookTextWriter` writes plain fields generically. It needs a
     change only for a new structure: a new list, or a new kind of
     sub-resource like move conditions.
   - So a plain field is 4 places while the tab is kept and 3 once it is
     frozen. A structural one is 5, then 4.
   - The phone page already pays this for the fields it edits. Chain
     editing on the web extends it to every field.
2. **`.tres` written from outside Godot.**
   - `NewsBookTextWriter` is already a hand-written serializer that must
     match Godot's own output byte for byte.
   - Phase 3 extends it from "append a block, set a value" to structural
     edits.
   - Godot's `.tres` layout is not a documented format. A Godot upgrade
     that changes it breaks the writer silently. The editor re-save check
     is manual.
3. **Every edit is a commit through CI.**
   - About 3 minutes per batch.
   - No real undo.
   - Every graph tweak ends up in `git log`.
   - Chain design is the most iterative work there is, and this is the
     slowest place to do it.
   - The editor tab saves in under a second.
4. **GitHub Pages is static.**
   - Writes depend on Actions, a token, and the `news-data` branch.
   - If any of them changes (pricing, limits, token rules), the editor
     stops.
   - The tab does not depend on the network at all.
5. **Security surface grows.**
   - D358 was reviewed for owner fields on one book.
   - Phase 3 and 4 add structural edits, multi-book commits and two
     non-book files.
   - Each widening needs the same attacker review again.
6. **Single maintainer.** Every hour spent on tooling is an hour not spent
   writing news or the game. About 10-14 sessions is a lot of tooling for
   about 200 news items, of which only a handful are chained today.
7. **The docs bar.**
   - A successor without AI help would need to understand all of these:
     - GDScript;
     - GUT;
     - three bash scripts;
     - a GitHub Actions security model;
     - a hand-written `.tres` serializer;
     - a hand-written SVG graph editor in JS;
     - Node's test runner.
   - Each one is documentable. Together they are a lot of surface to keep
     alive.
8. **The phone is the wrong screen for a chart.** Most of the gain from
   "everything on the web" is on the phone. The chart is the part the
   phone shows worst.

What makes it worth it anyway:

- writing is already happening on the web;
- one place to look beats three;
- spellcheck and the browser's text tools;
- the filter and Problems in the same place as the words.

---

## 9. Recommendation

**Build Phases 0, 1 and 2 now. Build Phase 3 only for links and move
conditions. Stop and look before Phase 4.**

- **Phase 0** is a bug fix, wanted either way.
- **Phase 1** gives most of the "one place" benefit:
  - report and editor merged;
  - click-through from any gap to writing it;
  - spellcheck.
  - Low risk.
- **Phase 2** puts chains, the filter and Problems on the web, read-only.
  You can see and plan a chain anywhere, with no write-path risk.
- **Phase 3, cut down.** Only:
  - `requires`;
  - `requires_same_year`;
  - `move_conditions`;
  - Plays Once.

  These are the edits that matter for chains. They are also the writer
  changes that can be tested on strings.
- **Phase 4 waits.** Delete, rename, free adds and File away stay in the
  tab, which keeps working. They are rare actions, and they are where the
  security and multi-book risk is. Revisit after a few weeks of using
  Phase 3.

**The smaller version, if even that is too much:** Phases 0 and 1 only,
plus a read-only chain list (no chart) in the page. About 2-3 sessions.
Chains stay in the editor tab.

---

## 10. Open questions for the owner

- **Q1.** Under a company subject with **Include (any)** ticked, should
  headlines for that company's industry come in (a Tech headline under
  BoobTube)? Recommended: yes. Without the box: no.
- **Q2.** Is a desktop-only Flow tab acceptable, with the phone getting a
  list view of chains and items rather than the chart? Recommended: yes.
- **Q3.** Is Node acceptable as a second toolchain, for the JS tests only?
  Recommended: yes, with no npm packages.
- **Q4.** Should the standalone `content_coverage.html` stop being published
  once the Report tab exists? The local copy stays either way. Recommended:
  yes, after one phase.

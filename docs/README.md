# Documentation

Everything written down about **Stalks Stalks Stalks**, a port of a Unity
stock-trading game to Godot 4.7. The port is built and playable, alone or
over Steam, and has been on a Steam beta branch since 2026-11-20. StalkleHeads,
a second game mode, is built and tuned.

These documents are written to stand alone. You do not need the original Unity
project, access to anyone who worked on this, or an AI assistant to continue the
work. If you find a place where that is not true, that is a documentation bug worth
fixing.

---

## Start here

**New to the project?** Read in this order:

1. **[game-rules.md](game-rules.md)** — what the game actually is. Start here even if
   you only care about the code; the rules explain why the code is shaped as it is.
2. **[architecture.md](architecture.md)** — how the code is organised, and the one
   rule that everything else follows from.
3. **[decisions.md](decisions.md)** — *why* it is organised that way. Read this
   before changing anything structural, or you will undo a deliberate choice.
4. **[development.md](development.md)** — get the toolchain working and run the
   tests.
5. **[porting-plan.md](porting-plan.md)** — what is done, what is next.

**Planning the remaining work?** Read
**[original-game-audit.md](original-game-audit.md)**. It inventories the shipped
Unity game's functionality — not just its economy — and §17 is the list of things the
original did that the port does not yet. The scope of a port comes from the original
game, not from the rules document.

**Playing a match on past its end?**
**[one-more-turn-plan.md](one-more-turn-plan.md)**: the design, the overflow
measurements, and the networked design, all built.

**Never used Godot before?** Read
**[godot-editor-guide.md](godot-editor-guide.md)** after step 4.

**Hit an unfamiliar word?** **[glossary.md](glossary.md)**.

---

## The documents

| Document | What it is | Read it when |
|---|---|---|
| [game-rules.md](game-rules.md) | The authoritative game specification. Every rule, every number, every formula, plus the bugs in the original and what was decided about them. | You need to know what the game does, or are implementing any rule |
| [original-game-audit.md](original-game-audit.md) | A functional inventory of the shipped Unity game — screens, controls, settings, lobby flow, feedback, failure modes — each marked ported, changed or missing, with the gap list in §17 | You are planning work, or need to know whether the port still does something the original did |
| [architecture.md](architecture.md) | The four layers, the simulation's internals, the year pipeline, the network design, and the determinism contract | You are writing or reading code |
| [decisions.md](decisions.md) | A dated log of every significant decision, with the reasoning and what it rules out | You are about to change something structural, or wondering "why on earth is it like this" |
| [development.md](development.md) | Toolchain setup on a fresh machine, the verification loop, how to add content (also from a phone: "Writing news from a phone"), and project conventions | You are setting up, or doing the work |
| [exporting.md](exporting.md) | Export templates, presets, and getting a build onto a second computer | You need a runnable build rather than the editor |
| [publishing.md](publishing.md) | Uploading a release build to a Steam branch with SteamPipe, and the two tests that needs | You are putting a build on Steam |
| [steam-integration.md](steam-integration.md) | The Phase 6 plan, which GodotSteam build to use and why, and the owner's setup steps | You are working on Steam, or about to download anything for it |
| [manual-testing.md](manual-testing.md) | What a person has to check by hand, in order, with expected outcomes and failure signs | You are about to test a build, or two machines |
| [testing.md](testing.md) | How to run the suite, how it is organised, testing conventions, and current coverage | You are writing or running tests |
| [test-audit.md](test-audit.md) | **Audit of 2026-12-03; all eight fix categories applied (D316-D326), follow-ups in D327-D331.** Every test in `tests/unit/` and `tests/fixtures/` checked for what it guards, whether it can fail, whether it still targets shipped code, and whether it duplicates another; findings by area with evidence and severity, and the untested behavior ranked by risk | You are about to trust a green suite, fix a test, or decide what to test next |
| [porting-plan.md](porting-plan.md) | The seven phases, what each delivers, and the pass/fail criteria for each | You want to know status, or what to do next |
| [godot-editor-guide.md](godot-editor-guide.md) | A first-time walkthrough of the Godot editor for this project, written for a complete beginner | You have never opened Godot |
| [glossary.md](glossary.md) | Domain and technical terms used throughout | Something is unexplained |
| [ui-reference.md](ui-reference.md) | The pixel grid and the original's layout read from its scenes, and the UI standard: the StalkleHeads screens, the table kit, the bars, the hover and cursor rules, and the dividers | Before changing anything under `src/ui` or the Theme |
| [stalkleheads-design.md](stalkleheads-design.md) | The approved design for StalkleHeads, an additional game mode in which prices come from a simulated market of earnings, industries and NPC traders. Phases S0 to S9 are done (the base-game guard, the market fundamentals, the balance tool, the year pipeline, the NPC desk, the mode and lobby, the wire, the interface, the content, the balance tuning); §11 tracks the phases | You are building StalkleHeads, or changing anything it says must not change in the base game |
| [news-flow-chart.md](news-flow-chart.md) | The design and build plan for the News Flow Chart, a Godot editor tool for writing StalkleHeads news as connected chains. Phases 1-8 built: the **News Flow** tab shows the chains and creates, edits, links and deletes news items, with undo; the Inspector gets the same dropdowns | You are building that tool, or wondering whether news can be authored outside the Inspector |
| [text-slots.md](text-slots.md) | Every `{word}` the game fills into written text - news, whispers, chatter, the short squeeze and trader chat replies: what each becomes, where it is allowed, and when it comes out empty | You are writing any of that text, or adding a slot |
| [npc-chat-feasibility.md](npc-chat-feasibility.md) | Messaging the StalkleHeads desk traders: what the owner asked for, the options compared, why every reply is an authored line, the content the owner writes, and how it was built (decisions.md D240, D256-D263). Most replies are still placeholders for the owner to write | You are working on trader chat or writing its lines |
| [plans/web-news-editor.md](plans/web-news-editor.md) | **Phases 0-1 built (D365, D366); News Flow on the web parked.** Turning the StalkleHeads news web page into the one place for news: the coverage report, the phone writer and the News Flow tab. How web edits reach the books, where each check runs, phases, costs, and the reasons not to | You are deciding whether news tooling moves to the web |
| [messages-chatrooms-plan.md](messages-chatrooms-plan.md) | **Built (D275-D286).** Part 1, the bar, and part 2, chat rooms, are both done; R4 (admins, traders in rooms) is not planned. A top bar for each MESSAGES chat (avatar and name) and named chat rooms: today's MESSAGES architecture, both designs, a phased build plan with tests, and the owner's answers | You are building the chat top bar or chat rooms |
| [music-player-plan.md](music-player-plan.md) | **Built 2026-12-01 (D287-D297, D331); manual test BB passed 2026-12-02.** The MUSIC tab for StalkleHeads: the soundtrack, played on every machine and controlled by anybody through the host, with a level meter and an equalizer. The design, the wire messages, the phased build with what was actually built, and the owner's answers | You are building the MUSIC tab or anything that plays music |
| [one-more-turn-plan.md](one-more-turn-plan.md) | **Built: single player 2026-12-02 (D308), networked 2026-12-03 (D332).** Playing a finished match on past its last year: how a match ends, the single-player design, the overflow measurements, and the networked design in which the host decides | You are changing how a match ends, or playing on |
| [margin-trading-study.md](margin-trading-study.md) | A study, approved and built (the rules as built are game-rules.md §9.7): should StalkleHeads replace its loans with real trading on margin? How margin works, a comparison with the loans, three options, a leverage probe on the balance tool, a recommendation, character-grid mockups, and the build plan. Option (b) and every recommendation accepted (decisions.md D265-D270); §11 is the build plan, phases M0-M5 | You are deciding on, or building, margin or player shorting in StalkleHeads |
| [player-shorting-study.md](player-shorting-study.md) | **A study, declined for now (2026-12-04, D335); not built.** Should StalkleHeads players be able to sell stalks short? What it would look like, whether player shorts count in short interest and squeezes, what protects a player from the unlimited loss (a short limit, a capped short, margin calls that count shorts), what must be taught, balance measured with a probe on the balance tool, an implementation plan in phases X0-X5, a recommendation, and the owner's open decisions | You are deciding on, or building, player shorting |
| [stalkleheads-tuning.md](stalkleheads-tuning.md) | Phase S9's record: the StalkleHeads balance baseline, every balance lever with its value, its measured figures and the tool argument that sweeps it, and what the owner decided | You are tuning StalkleHeads, or about to change one of its numbers |
| [stalkleheads-market-audit.md](stalkleheads-market-audit.md) | An audit of how StalkleHeads prices behave over hundreds of matches (2026-12-09): what looks unbelievable or unfair to a player, with the figures and the tool that measures them. Build plans 2 and 3 built (D383-D389); the rest measured, not adopted | You are about to change how prices, news dollars, dividends or the index work |

There is also **[../CLAUDE.md](../CLAUDE.md)** in the repository root. It holds the
coding standards and conventions. It is addressed to an AI assistant, but the
standards in it apply to anyone working on this project, so read it as a style guide
regardless of whether you use AI.

It may refer to a `CLAUDE.local.md` beside it. That file is **not committed** and you
are not missing anything by not having it: it holds one machine's paths and one
person's working preferences, never a rule about the code. Anything that turns out to
be a rule about the code belongs in `CLAUDE.md` where everyone can see it. See
decisions.md D95.

---

## How this documentation is maintained

A phase is not complete until its documentation is updated. The checklist is in
[../CLAUDE.md](../CLAUDE.md) under "Documentation", and
[porting-plan.md](porting-plan.md) repeats it as a gate on each phase.

The markdown in this folder is the **authoritative** copy — it versions with the code
and is what a successor will actually read. Visual code maps published as shareable
pages are useful summaries, but they are derived from these files, not the other way
round.

---

## Conventions used in these documents

- **`<godot>`** means the Godot 4.7.2 console executable. Where it comes from is in
  [development.md](development.md).
- Rules are cited by section, e.g. *game-rules.md §4.1*, so references stay valid as
  documents grow.
- **[OPEN]** marks something genuinely undecided. If you resolve one, replace it with
  the decision and add an entry to [decisions.md](decisions.md).
- Original Unity source files are sometimes cited (e.g. `StalkManager.cs`) to show
  where a value came from. **That project is not in this repository** and you do not
  need it — every extracted value is reproduced here. The citations exist so the
  provenance of a number is traceable, not because the source is a dependency.

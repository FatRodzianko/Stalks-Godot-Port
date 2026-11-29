# Messaging the desk traders: feasibility and content plan

**Status (2026-11-29): phases C1 to C4 of the build are done (§8.4): the
MESSAGES tab lists the desk traders, and a message to one gets its reply. Every
reply is still a placeholder for the owner to write.**
What exists is the content it will need: a resource for one reply
(`NpcChatLine`), placeholder replies for every slot in `src/data/chat/`, and a
validator with tests. Nothing in a match reads them. The proposed decision is
[decisions.md](decisions.md) D240, **open** for the owner.

The question: can a StalkleHeads player send a private message to an NPC desk
trader on the MESSAGES tab and get an automatic reply, **without** having to
declare "AI-generated content during gameplay" on Steam?

Short answer:

- **Yes, very probably**, if every reply is a line the developer wrote, picked
  and filled in by ordinary code from the game's state. That is not what
  Valve's disclosure is about. §2 gives the reasoning and where the doubt is.
- **Recommended:** a deliberately small, rule-based bot (option A, §3): the
  player types, simple keyword matching picks one of twelve topics, and the
  reply is an authored line for that topic, the trader's strategy and one fact
  about the game. §4 says why.
- **The owner writes every reply.** 159 slots, one placeholder each, ship now;
  about 365 lines makes them feel varied (§5.3).

**This is not legal advice.** It is one developer's reading of Valve's public
documentation on one date. Valve decides what its rules mean.

---

## Contents

1. [What the feature would be](#1-what-the-feature-would-be)
2. [The Steam disclosure](#2-the-steam-disclosure)
3. [The options](#3-the-options)
4. [Recommendation](#4-recommendation)
5. [Content plan](#5-content-plan)
6. [How it would be built](#6-how-it-would-be-built)
7. [Open questions for the owner](#7-open-questions-for-the-owner)
8. [Build plan for option A](#8-build-plan-for-option-a)

---

## 1. What the feature would be

The owner's idea, in summary: the desk traders are simple chat bots in the
spirit of SmarterChild, the AOL Instant Messenger bot of the early 2000s.
Their replies change with the game, but they are obviously bots. They should be
simpler and more restricted than SmarterChild was. They talk only about things
in the game (stalks, the market, industries), and each trader's personality
comes from its desk strategy, so a PANIC trader and a VALUE trader answer the
same question differently.

If the disclosure could not be avoided any other way, the owner's fallback was
fixed lines picked by what the trader is doing: a heavy buyer saying it loves
a company, a short seller saying a company is a disaster. Lines written by the
owner and picked by code are acceptable to the owner in any case.

What already exists that this builds on:

- **The MESSAGES tab** (decisions.md D192-D198): private, text-only messages
  between players, relayed by the host, kept in memory on each machine
  (`MessageBook`), cleaned to printable ASCII and 200 characters
  (`MessageRules`), with a block button. **Messages are not part of the game**:
  never in `GameState`, never in a snapshot, never touching the seeded random
  stream.
- **The desk** (stalkleheads-design.md §5): 24 traders, three for each of
  eight published strategies, one `.tres` each in `src/data/traders/`. Every
  machine has the whole desk's state, because the client replays each year
  from the host's draws (D178).
- **NPC chatter** (S8, design §8.1): one line per trader per year about what it
  did, already written as placeholders on each trader's file
  (`chatter_bought` and so on). Option C below is mostly this.

---

## 2. The Steam disclosure

### 2.1 What was read, and when

All read on **2026-11-28**.

| Source | URL | Read? |
|---|---|---|
| Steamworks documentation, "Content Survey" | https://partner.steamgames.com/doc/gettingstarted/contentsurvey | **Yes**, in full; no login needed. No date shown on the page |
| Valve's announcement "AI Content on Steam", January 2024 | https://store.steampowered.com/news/group/4145017/view/3862463747997849618 | **No.** The page builds itself with JavaScript and an automated fetch got only its navigation. Its content is known from the documentation above and from press |
| The survey form itself, in the Steamworks partner site | (inside the partner site) | **No**; it needs a developer login. The question the owner pasted is taken from it |
| Video Games Chronicle, 17 January 2026, on Valve's rewrite of the form | https://videogameschronicle.com/news/valve-has-significantly-rewritten-steams-rules-for-how-developers-much-disclose-ai-use | Yes (press, not Valve) |
| GamingOnLinux, 17 January 2026 | https://www.gamingonlinux.com/2026/01/valve-tweak-steam-ai-disclosure-form-for-developers-to-clarify-its-for-content-consumed-by-players/ | Yes (press, not Valve) |

The wording the owner pasted ("Content Generated During Gameplay ... guard
rails ... Does this game use artificial intelligence to generate content or
code during gameplay?") is the survey form's. It could not be read here, so
it is taken as pasted.

### 2.2 What Valve's documentation says

Short excerpts from the Steamworks Content Survey page:

- The section is headed **"Generative Artificial Intelligence Content"**.
- It is concerned with AI used in creating "content that ships with your game,
  and is consumed by players".
- On tools used behind the scenes: "Efficiency gains through the use of these
  tools is not the focus of this section." (Added in January 2026, per the
  press above.)
- **Pre-Generated**: content that ships with the game and was made "with the
  help of AI tools during development".
- **Live-Generated**: "content created with the help of AI tools while the game
  is running".
- For live generation, the developer must say "what kind of guardrails you're
  putting on your AI" so it does not generate illegal content.

What the page **does not** say:

- It never defines "AI". It says "AI", "AI tools" and "AI services", under a
  heading that says *generative*.
- It never mentions procedural generation, rule-based systems, algorithms,
  machine learning or NPCs, either to include or to exclude them.

The reason Valve gives for the live category, in the owner's paste, is that
live generation "can produce novel images, audio, text and other content which
neither the developer, nor the Steam review process, can verify".

### 2.3 The verdict

**A rule-based responder whose every reply is an authored line with game
values in its slots does not fall under "Live-Generated" AI content, on the
most natural reading of Valve's text.** Three reasons:

1. **It is not generative AI.** There is no model, no training, no learned
   weights, nothing that produces text that was not written. The section's own
   heading is "Generative Artificial Intelligence Content", and every rule in it
   hangs on "AI tools" or "AI services".
2. **Its output is not novel.** Valve's stated worry is content "neither the
   developer, nor the Steam review process, can verify". Every reply this bot
   can give is a line in a `.tres` file, with a company name, a share count or
   a player's name in a slot. The complete set can be listed, read and
   reviewed before release, like any other text in the game. That is exactly
   what the validator does.
3. **It is the oldest technique in games.** Choosing an authored line by
   matching what the player typed against keywords is how text adventures
   have worked since the 1970s, and picking a line from game state is how every
   sports commentator and shopkeeper in a game works. If that were generative
   AI, nearly every game on Steam would need the disclosure.

**Where the doubt is.** Valve does not define "AI", and players and developers
loosely call any scripted character "AI" ("the enemy AI"). Read with no
context, "content created ... while the game is running" could cover any text
assembled at run time. And a feature presented as "chat with the traders" looks
like an LLM feature to a reviewer skimming a store page, whatever it is
underneath. So the risk is not that the rule plainly covers this. It is that
somebody reads it that way.

### 2.4 Where the line falls

From clearly outside the disclosure to clearly inside it:

| Technique | What it is | Disclosure? |
|---|---|---|
| **Authored lines picked by state** | The owner's fallback: one written line per situation, chosen by code | No. Indistinguishable from any game's dialogue |
| **Templates with slots** | Authored lines with `{company}`, `{shares}` filled from game values | No. The words are all written; the values are the game's |
| **Keyword or intent matching** | The player's text is matched against word lists to pick which authored line to show | No, in this document's reading. The player's text only chooses; it is never answered by new text |
| **Procedural grammars** (Tracery-style) | Authored fragments combined by rules into sentences nobody wrote whole | Probably not, since every fragment is authored and the grammar is reviewable, but it produces sentences the author never read, which is the start of Valve's concern. Not needed here |
| **Markov chains** | Text produced by statistics over a body of example text | Uncertain, leaning yes. Statistical, novel, and impossible to review in advance. Avoid |
| **A small local language model** | A model shipped inside the game, generating replies | **Yes.** Generative AI, live. Needs the disclosure and guardrails |
| **A cloud language model** (an LLM over the network) | Replies generated by a service | **Yes**, plus a network dependency, running costs, and the content being out of the developer's control |

### 2.5 What a cautious developer would do

1. **Keep every reply authored.** No grammar that combines fragments, no
   Markov text, no model of any size. The validator lists every line, so the
   whole output can be shown to anyone who asks.
2. **Never repeat the player's words.** A reply contains only authored text and
   game values: company names, numbers, the trader's name, the player's display
   name. Then nothing typed can come back out of a bot's mouth.
3. **Do not call the traders "AI"** on the store page, in the game, or in
   marketing. "Desk traders" or "bots" is accurate and does not invite the
   question.
4. **Answer "no" to live-generated content**, and keep a short written
   description of how replies are chosen (§6 of this document will do), in
   case Valve asks.
5. **If certainty is wanted before release, ask Steam Partner support**,
   through the Steamworks partner site, describing the feature as in §6. It
   costs nothing but a short wait, and Valve's answer is the only one that
   settles it.

---

## 3. The options

Every option uses lines the owner writes; none composes text.

### Option A: a small rule-based bot (SmarterChild-style)

The player types a message to a trader as they would to a player. The game
lower-cases it, splits it into words and looks for:

1. a company's name or ticker, which makes it a COMPANY question;
2. otherwise, a word from one topic's keyword list (§5.4);
3. otherwise, NOT_UNDERSTOOD.

The reply is a line for that topic, the trader's strategy, and one fact (what
it did last year, whether it holds the company, the market's mood), with its
slots filled.

### Option B: a menu of questions

The chat with a trader has no text box. Instead, a row of buttons: "What did
you do last year?", "What do you own?", "What should I buy?" and so on; a
COMPANY question needs a company picked as well. The trader answers as in A.

### Option C: the owner's fallback, unprompted lines

The player cannot write to a trader at all. Each year, a trader's chat gets
one line about what it did, picked by its situation ("I love {company}!" for a
buyer). This is almost exactly the S8 chatter, which already exists, already
has one placeholder per trader per situation, and is already chosen once a
year; option C only shows it in the MESSAGES tab as well.

### Option D: other approaches

- **Procedural grammar (Tracery-style).** Variety from fragments. Rejected:
  more disclosure doubt (§2.4) for variety that more authored lines give
  anyway, and fragments are much harder to write well than whole lines.
- **A hybrid of A and B.** A text box plus buttons for the common questions.
  Viable later; it is A plus B's buttons, using the same content.
- **Any language model, local or cloud.** Rejected: needs the disclosure the
  owner wants to avoid, needs guardrails, adds hundreds of megabytes or a
  network service, and cannot promise the trader stays on topic.

### Compared

| | A: rule-based bot | B: question menu | C: unprompted lines | D: grammar | D: language model |
|---|---|---|---|---|---|
| **Disclosure risk** | Very low; small doubt from the look of a chat box (§2.3) | Lowest; plainly a dialogue menu | Lowest; plainly game dialogue | Low to uncertain | Certain |
| **Moderation risk** | Very low: what a player types to a trader never leaves their machine and is never echoed | None: nothing is typed | None | As A | High: the model can be led off topic |
| **Fit with MESSAGES and multiplayer** | Good: runs only on the asking player's machine; no host work, nothing on the wire (§6) | Good, same | Best: chatter is already chosen deterministically on every machine | As A | Poor: network and timing on every reply |
| **Build size** | Medium: matcher, reply chooser, a trader list in the tab | Small to medium: buttons and a company picker instead of the matcher | Small: show existing chatter in the tab | Larger than A | Large |
| **Writing for the owner** | Most: 12 topics, 159 slots, about 365 lines for variety | 10 of A's topics (no NOT_UNDERSTOOD, no OFF_TOPIC) plus button labels: about 315 lines | Already listed: 5 chatter lines per trader, 120 in all, already placeholders | Many fragments, hard to write | None, and no control over the voice |
| **Feels like the owner's idea** | Yes | Partly; no typing | Not really; traders cannot be spoken to | Yes | Yes, but not "obviously a bot" |

---

## 4. Recommendation

**Option A, kept small:** twelve topics, keyword matching only, every reply
authored, nothing echoed.

- **It is what the owner described**: a bot to type at, obviously a bot,
  restricted to the game, with a personality per strategy.
- **The disclosure answer is the same for A and B.** Both pick authored lines
  with code; the menu changes how the topic is chosen, not where the words come
  from. So there is nothing to gain on that front by giving up typing.
- **Moderation is contained by design, not by a word list.** A player's message
  to a trader is never sent to the host or anyone else, is never stored past the
  match, and is never repeated in a reply. A player who types abuse to a bot
  sees an authored NOT_UNDERSTOOD line on their own screen. No profanity filter
  is needed, and none is proposed.
- **B is a cheap fallback, not a rewrite.** The content is organised by topic,
  not by keyword, so if A's matching feels poor in play, buttons for the same
  topics can replace or join the text box with the same lines.
- **C is worth doing anyway**, separately: a trader's yearly chatter could open
  its chat, so a trader with nothing asked of it still says something. That is
  a few lines of UI on content that exists.

---

## 5. Content plan

### 5.1 How a reply is written

A reply is an `NpcChatLine` (`src/data/npc_chat_line.gd`) with:

- **`topic`**: what the player asked (§5.2).
- **`case`**: the fact the reply is written for, where the topic has one: what
  the trader did last year, its stance on a company, the market's mood.
- **`strategy`**: whose personality it is. A line is written for **all three
  traders of a strategy**. Optionally, **`npc_id`** names one trader instead,
  and that trader then uses its own line in preference, as with chatter.
- **`text`**: the words, with slots (§5.3).

**Personality comes from the strategy.** The eight strategies are the eight
personalities: whatever the owner decides a PANIC trader sounds like, every
PANIC line is written in that voice. The three traders of a strategy share
lines unless given their own.

**Placeholders** follow the news style (design §8.3): the topic in capitals,
then the strategy and the case it is for, then `: placeholder`:

```
GREETING (VALUE): placeholder
LAST MOVE (PANIC, sold): placeholder
COMPANY (SHORT, dislikes): placeholder
```

To find every reply still to write, search `src/data/chat/` for
`: placeholder`.

### 5.2 The message types

Twelve topics. "Cases" are the facts a topic's lines are written for; each
strategy needs at least one line for each case.

| Topic | The player asked | Cases | When each case applies |
|---|---|---|---|
| `GREETING` | Hello | — | |
| `WHO_ARE_YOU` | Who or what the trader is | — | The reply should make plain it is a bot |
| `STRATEGY` | How it trades | — | Its rule is published (design §5.1), so it can say it |
| `LAST_MOVE` | What it did last year | `bought`, `sold`, `held`; for SHORT `shorted`, `covered`, `held` | The trader's action in the last year, as the desk records it (`NpcDeskYear.actions`) |
| `HOLDINGS` | What it owns | `holds some`, `holds none` | Whether it has any position, long or short |
| `COMPANY` | About a named company | `likes`, `neutral`, `dislikes` (no `likes` for SHORT) | `likes`: holds it long. `dislikes`: is short it, or sold all of it last year. `neutral`: neither |
| `MARKET` | How the market is | `bull`, `bear` | The mood of the last year |
| `TIP` | What to buy | — | `{company}` is what its own rule would pick now. If the rule picks nothing, a STRATEGY line is used instead |
| `MY_TRADES` | What it thinks of the player's trades | `agrees`, `disagrees`, `no trades` | `agrees`: the player's last trade this year bought what the trader holds or sold what it is short. `disagrees`: the reverse. `no trades`: the player has not traded this year |
| `SIGN_OFF` | Goodbye or thanks | — | |
| `NOT_UNDERSTOOD` | Nothing recognised | — | Also what abuse and gibberish get |
| `OFF_TOPIC` | About something outside the game | — | Used only once OFF_TOPIC has keywords (§5.4); until then off-topic messages get NOT_UNDERSTOOD |

Why two cases are missing: a SHORT trader never holds a company long, so it
has no COMPANY `likes`; and it shorts and covers where other traders buy and
sell (`NpcDesk._trade_short`).

**Considered and left out**, to stay simpler than SmarterChild: questions
about an industry (the COMPANY topic covers a named company in it), how well
the trader is doing (the DESK page shows each strategy's return), and rumors
(the desk does not hear whispers, and a trader that hinted at them would
change the balance S9 measured). Each could be a topic later; adding one is a
code change to the `Topic` enum and new lines.

**Unprompted reactions** to the player's trades (a trader messaging first)
are left out too: prompted MY_TRADES covers the idea, and unprompted messages
turn into noise across 24 traders. Option C's yearly chatter is the one
unprompted line proposed.

### 5.3 Slots and line counts

Slots are filled by code from the game; a slot a topic does not fill is
refused by the validator, so it can never reach the screen as written.

| Slot | Is | Topics |
|---|---|---|
| `{trader}` | The trader's display name | all |
| `{player}` | The display name of the player talking to it | all |
| `{company}` | A company's display name: the one it traded (LAST_MOVE; empty for `held`), its largest position (HOLDINGS), the one asked about (COMPANY), its rule's pick (TIP), the player's last trade (MY_TRADES) | LAST_MOVE, HOLDINGS, COMPANY, TIP, MY_TRADES |
| `{shares}` | A share count, as the game formats numbers | LAST_MOVE, HOLDINGS |
| `{industry}` | The company's industry name | COMPANY, TIP |
| `{price}` | The company's price, as the game formats money | COMPANY |

**How many lines.** "Slots" is topics × cases × eight strategies; one
placeholder ships for each. "For variety" is a suggestion: the reply chooser
would draw without replacement (the bag pattern, design §8.2), so a slot with
three lines repeats only every fourth time it comes up. Topics a player will
hit often get three.

| Topic | Slots | Lines each for variety | Lines for variety |
|---|---|---|---|
| GREETING | 8 | 3 | 24 |
| WHO_ARE_YOU | 8 | 2 | 16 |
| STRATEGY | 8 | 2 | 16 |
| LAST_MOVE | 24 | 2 | 48 |
| HOLDINGS | 16 | 2 | 32 |
| COMPANY | 23 | 3 | 69 |
| MARKET | 16 | 2 | 32 |
| TIP | 8 | 2 | 16 |
| MY_TRADES | 24 | 2 | 48 |
| SIGN_OFF | 8 | 2 | 16 |
| NOT_UNDERSTOOD | 8 | 3 | 24 |
| OFF_TOPIC | 8 | 3 | 24 |
| **Total** | **159** | | **365** |

The validator requires one general line per slot; the rest are optional and
can come over time. The owner can also write any line for a single trader
(`npc_id`) to give it its own voice within its strategy.

For option B, NOT_UNDERSTOOD and OFF_TOPIC are not needed (16 slots, 48 lines
fewer), and each topic needs a button label instead.

### 5.4 Keywords (shipped in phase C1, 2026-11-29)

Option A needs a word list per topic. Keywords are matching data, not the
game's voice, so they were drafted by whoever built the chat, and the owner can
change them like any content. They are in `src/data/chat/keywords.tres`, one
`NpcChatKeywords` per topic:

| Topic | Words |
|---|---|
| GREETING | hi, hello, hey, hiya, yo, howdy, sup |
| WHO_ARE_YOU | who, bot, robot, human, real, name |
| STRATEGY | strategy, rule, rules, plan, style, approach |
| LAST_MOVE | did, doing, trade, traded, buy, buying, bought, sell, selling, sold, last |
| HOLDINGS | own, have, hold, holding, holdings, portfolio, position, positions |
| MARKET | market, bull, bear, index, mood, economy |
| TIP | tip, tips, should, recommend, advice, suggest, pick |
| MY_TRADES | my, mine |
| SIGN_OFF | bye, goodbye, thanks, thank, thx, ty, later, cya |
| OFF_TOPIC | (none yet: words the owner considers outside the game) |

"me" was dropped from MY_TRADES while building: "tell me what you own" is a
HOLDINGS question, not one about the player's trades.

**How a message is read** (`NpcChatResponder.understand`):

1. Split into lower-case words, apostrophes dropped ("what's" is `whats`),
   anything else that is not a letter or digit a break.
2. **A company named wins.** A company is named by its ticker, its whole name,
   or one word of its name at least five letters long that no other company's
   name has ("pillows" names the pillow company; "your" and "from" name
   nothing). No keyword counts as a name. The whole name beats a single word.
   So "should I buy GINK?" is a COMPANY question, and a new company needs no
   new keyword.
3. Otherwise the first topic, in this order, with one of its words:
   TIP, MY_TRADES, LAST_MOVE, HOLDINGS, MARKET, STRATEGY, WHO_ARE_YOU,
   OFF_TOPIC, SIGN_OFF, GREETING (`NpcChatKeywords.ORDER`). Questions come
   before greetings, so "hi, what do you own?" is about holdings.
4. Otherwise NOT_UNDERSTOOD.

### 5.5 Where the lines live

`src/data/chat/`, one `NpcChatBook` per strategy: `value.tres`,
`momentum.tres`, `contrarian.tres`, `income.tres`, `indexer.tres`,
`panic.tres`, `growth.tres`, `short.tres`. Every `.tres` in the folder is
loaded, so the split is only for convenience; a line's own fields say what it
is for.

How to rewrite one is in [development.md](development.md) §6, "Desk-trader chat
replies".

---

## 6. How it would be built

Not built. This is the shape proposed, so the content above fits it.

**It runs on the asking player's machine only.** A message to a trader is not
a message to a player: there is nobody to relay it to. So it never reaches
`_rpc_send_message`, the host, or the wire. The asking machine decides the
reply from its own copy of the match, which is identical on every machine
because each year is replayed from the host's draws (D178). That means:

- **No host authority is needed**, because nothing about the game changes:
  messages are outside the game (D192), and a trader's reply moves no number.
- **No replay is needed**, for the same reason. Two players asking the same
  trader the same question might get different lines from the bag; nothing
  depends on them matching.
- **The reply must not touch the match's random stream.** Choosing a line uses
  the chat's own `RandomNumberGenerator`, created by the chat and seeded from
  nothing the match uses, as CLAUDE.md requires of all randomness. A test
  should prove asking a trader never moves the match, as `test_news.gd` does
  for the news.
- **A trader may say only what the player's own machine already knows.** The
  host holds next year's draws a year early (whispers, D205); a client does
  not. Building the reply from the client-side readouts (`MarketReadouts`, the
  desk's replayed state) makes a leak impossible rather than merely avoided.

**On the MESSAGES tab**, the desk would appear below the players in the list,
each trader with its name; clicking one opens a chat in the same `ChatPanel`.
The typed text goes through `MessageRules.clean` and the 200-character limit
like any message, and the local rate limit too, so a trader's chat cannot be
used to flood the book. A trader has no BLOCK? button (it cannot send
unprompted, beyond option C's one line a year).

**Code, roughly:** a pure `NpcChatResponder` in `src/sim/` (topic from words,
case from state, line from the bag, slots filled), tested without a scene;
`NpcChatContent` moved into `ContentLibrary`; and a small amount of UI in the
MESSAGES tab.

---

## 7. Open questions for the owner

Recorded in [decisions.md](decisions.md) D240.

1. **Which option**: A (recommended), B, C, or A with C's yearly line?
   *2026-11-28: the owner asked for A to be planned (§8).*
2. **May a trader say what it holds?** Every machine already has the desk's
   positions, and the screens already show part of them: the Company tab lists
   each trader that picked the company last year with what it holds now
   (`MarketReadouts.desk_activity`), and the company list counts the traders
   holding each company. HOLDINGS and COMPANY `likes` would show a trader's
   whole book, which no screen does today. (Holdings becoming public is a
   direction the owner has mentioned before.)
3. **Ask Steam Partner support before release?** §2.5 point 5.
4. **The topics.** Are twelve right? Too many to write, or one missing?

---

## 8. Build plan for option A

**Status (2026-11-29): C1 to C4 built** (decisions.md D256, D259, D260, D261); C5 not started.
The owner asked for option A to be planned on 2026-11-28. D240's other questions (§7) are still open; the ones the build
needs answered are marked **[OPEN]** where they come up.

### 8.1 The shape

```
player types to a trader
        |
MessagesTab -> GameSession.send_message(trader_id, text)
        |   (a trader is not a player: no host, no RPC)
        |-- MessageBook.record_sent(you, trader_id, text)
        |-- NpcChatResponder.reply(...)          pure, in src/sim/
        |       1. topic  from the words    (keywords, company names)
        |       2. case   from the state    (desk, market, your trades)
        |       3. line   from the content  (trader's own, else strategy's; bag)
        |       4. slots  filled            ({company}, {shares}, ...)
        '-- MessageBook.record_received(trader_id, reply)
```

Three rules hold the shape in place:

- **The responder is pure.** It reads the `GameState` it is given and writes
  nothing to it. It lives in `src/sim/`, has no node dependencies, and is tested
  without a scene, like every other rule in the game.
- **It has its own random generator.** Choosing among a slot's lines uses a
  `RandomNumberGenerator` the session creates for the chat and hands in, never
  the match's. A test proves that asking every trader every topic leaves the
  match exactly as it was, as `test_news.gd` does for the news.
- **It only knows what this machine knows.** Every input is client-side state
  the screens already read (`MarketReadouts`, the replayed desk, this player's
  own holdings). The host's early draws for next year (D205) are never reached,
  so a trader cannot leak them.

### 8.2 How each step works

**1. Topic, from the words.**

1. Clean the text as any message is cleaned (`MessageRules.clean`),
   lower-case it, drop apostrophes (so "what's" is `whats`), and split it into
   words on anything that is not a letter or a digit (so "hi!!" is `hi`).
2. **A named company wins.** Each company's ticker (as a whole word) and
   display name (its words, in order) are looked for; the longest match wins,
   so a company whose name contains another's is found correctly. My Mutuals
   and Me Inc. and BERRY BONDS count, since a player can trade them. A message
   naming a company is a COMPANY question whatever else it says.
3. Otherwise, the first topic in table order (§5.4) with a keyword among the
   words.
4. Otherwise, NOT_UNDERSTOOD.

**2. Case, from the state.** One small function per topic, each tested on its
own:

| Topic | Case is read from |
|---|---|
| LAST_MOVE | `latest.desk.actions[trader_id]` (HELD before the desk has acted) |
| HOLDINGS | the trader's `held_ids()` and `shorted_ids()` |
| COMPANY | the trader's shares and short in that company, and last year's action and target |
| MARKET | the mood of the latest year; before any year is played there is none, and BULL is used, as market news does in year 1 |
| MY_TRADES | this player's trades this year (below) against the trader's positions |

**This player's trades this year.** Nothing in `GameState` records them per
player; the market keeps only the total flow. So the chat keeps its own short
record: the gameplay screen tells it about each of this player's buys and
sells as they are confirmed, and it forgets them when a year is played. It is
local and outside the game, like the rest of the chat. A rejoin starts it
empty, so MY_TRADES says NO_TRADES until the player trades again: the same
known limit as the book (D192).

**3. Line, from the content.** The trader's own lines for the slot (`npc_id`)
if there are any, else its strategy's. Chosen by the news's bag rule (design
§8.2): without replacement, so a slot with three lines repeats only after all
three have been said, kept per trader and slot. TIP has one extra rule: when
the trader's own rule picks nothing, or picks by a random draw the chat cannot
repeat (PANIC in a bull year), it answers with a STRATEGY line instead.

**4. Slots, filled.** From the state, by the table in §5.3. `{player}` is
this player's display name. Money must go through the game's one formatting
helper, `Palette.format_money`, which lives in the UI layer where a `src/sim/`
class may not reach; C1 settles whether the responder is handed a formatter or
the helper moves somewhere both layers can use. **Nothing the player typed is ever put in a slot.** A test feeds the
responder random strings and checks that every reply is an authored line with
game values in it.

### 8.3 What changes outside `src/sim/`

| Where | Change |
|---|---|
| `src/data/chat/keywords.tres` | New: one keyword list per topic (`NpcChatKeywords`, a resource with `topic` and `words`), filled from §5.4. Validated: lower-case words only, no word in two topics |
| `NpcChatContent.validate` | Also refuses a line that is not plain printable ASCII (`MessageRules.clean(text) == text`), because `record_received` turns anything else into `?` on screen. Curly quotes or accented letters in a line would otherwise show as question marks |
| `ContentLibrary` | Loads the chat with the rest of StalkleHeads' content and adds its problems to `validate()`. **Not** in `EarningsMarket.content_key_of`: the chat moves nothing, so two players with different chat files can still play together. A test pins that the key ignores it, and the golden hash must not move |
| `GameSession` | Holds the responder and its generator beside the book. `send_message` to a trader takes the local path: the same cleaning and send limit, then the reply, with no relay. A trader is recognised by its id being on the desk; no trader id can look like a player's (`p0`-`p9`) or the room's (`*all`) |
| `MessagesTab` | Under the players, a heading and one button per desk trader, in desk order. A trader's chat has no BLOCK? button. The chat header gives the trader's name and its strategy, so the player knows which personality they are talking to. `ChatPanel` needs only the traders' names added to the names it is given |
| `GameplayScreen` | Tells the chat about this player's confirmed buys and sells, and that a year was played |

A host migration keeps trader chats for free: they are in the book, which the
next session adopts (D197). A rematch clears them with the book.

**[OPEN] The heading over the traders.** The side panel already has a page
called DESK, so reusing that word is the obvious choice, but the heading is the
owner's to name.

### 8.4 Phases

Each phase ends with the suite green and the golden hash unchanged.

| Phase | Delivers | Tests |
|---|---|---|
| **C1. Responder** (done 2026-11-29, D256) | `NpcChatResponder` and `NpcChatKeywords`; the keyword file; the ASCII check. Nothing on screen | Each topic from the words; a company beating a keyword, the longest name winning, a ticker only as a whole word; each case from the state, for each strategy; the bag, and a trader's own lines first; TIP falling back; no echo, by fuzz; **asking never moves the match** |
| **C2. Content in the library** (done 2026-11-29, D259) | The chat loaded and validated with the StalkleHeads content | The shipped chat clean; the content key ignoring it; the base game loading none of it |
| **C3. Session** (done 2026-11-29, D260) | `send_message` to a trader; the trade record | A reply landing in the book as from the trader; the send limit applying; nothing sent over ENet (a test host receives no message); a migrated book keeping a trader chat |
| **C4. The tab** (done 2026-11-29, D261) | Traders in the list, their chats, the header | Scene tests on the real `messages_tab.tscn`: the list, opening a trader, a reply drawn, no BLOCK? |
| **C5. Docs and manual test** | architecture.md (the chat, outside the game), decisions.md (C1-C4's choices), game-rules.md §5.1, testing.md, the glossary, and a manual-testing.md section that types to each topic | none |

**Size, roughly:** the responder about 250 lines and 30 tests; the session and
tab about 100 lines; C5 is writing. One session's work.

### 8.5 Not in this build

- **Option C's yearly line in a trader's chat.** Better decided after C4 has
  been played: 24 chats each gaining a line a year may be noise. **[OPEN]**
- **A delay before a reply**, so it feels typed. A presentation detail for C4,
  cheap to add if the instant reply feels wrong in play.
- **OFF_TOPIC keywords.** The list ships empty (§5.4); until the owner adds
  words, off-topic messages get NOT_UNDERSTOOD, which the validator allows.
- **Buttons for the common questions (option B)**, unless typing proves poor.

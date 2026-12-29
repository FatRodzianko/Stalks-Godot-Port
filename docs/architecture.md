# Architecture

How the port is structured, and why. Rules live in `game-rules.md`; the phased
schedule lives in `porting-plan.md`.

The driving constraint: **the economy must be a pure, deterministic, testable
simulation that knows nothing about nodes, networking, or Steam.** Everything else
follows from that.

---

## 1. Layers

```
┌─────────────────────────────────────────────────────────┐
│  src/ui/          Control nodes. Presentation + input.  │
│                   Reads state, emits intent. No rules.  │
├─────────────────────────────────────────────────────────┤
│  src/net/         Session + transport. Who is allowed   │
│                   to do what, and how it travels.       │
├─────────────────────────────────────────────────────────┤
│  src/sim/         Pure simulation. RefCounted only.     │
│                   No nodes. No RNG of its own. No I/O.  │
├─────────────────────────────────────────────────────────┤
│  src/data/        Resource definitions (.tres).         │
│                   Content, not behaviour.               │
├─────────────────────────────────────────────────────────┤
│  src/audio/       The Audio autoload and the music      │
│                   deck. Sound only; no rules.           │
└─────────────────────────────────────────────────────────┘
```

Dependencies point **downward only**. `sim` never references `net` or `ui`. `ui`
never computes a rule. If a change would make `sim` depend on a node, the change is
wrong — see `CLAUDE.md`.

Why this matters here specifically: this game *is* its RNG. If the economy can only
be exercised by clicking buttons in a window with two Steam clients running, it will
never be properly tested, and subtle rule bugs (the kind the original shipped with)
will survive the port.

---

## 2. Data layer — content as resources

Authored as `.tres`, one file per stalk and one per event pool. No hardcoded arrays.

```gdscript
class_name StalkDefinition extends Resource

@export var id: StringName                  # stable key — NEVER the display name
@export var display_name: String
@export var starting_price: int = 100
@export var bear_change: Vector2i           # min/max magnitude, applied negative
@export var bull_change: Vector2i
@export var bear_dividend: int
@export var bull_dividend: int
@export var is_price_static: bool = false   # BERRY BONDS: never moves
@export var industry: StringName = &""      # unused for now; see §7
```

```gdscript
class_name SpecialEventDefinition extends Resource

@export var id: StringName
@export var target_stalk_id: StringName
@export var mood: MarketMood.Value          # which pool it belongs to
@export var flavour_text: String
@export var price_change: int
```

Events are **bundled onto their stalk**, in `StalkDefinition.bull_events` and
`bear_events`, rather than living in separate pool files. So one `.tres` per stalk
holds the stalk and all ten of its events, and adding a stalk is a single-file change.
That matches the planned custom-stalk feature, where a submitted stalk carries its own
events (decisions.md D29).

### Loading and validating

```gdscript
class_name ContentLibrary extends RefCounted   # src/data/content_library.gd

static func load_from(dir_path := "res://src/data/stalks") -> ContentLibrary
func is_valid() -> bool
func validate() -> Array[String]
func build_stalk_states() -> Array[StalkState]
func build_event_pool() -> EventPool
```

`ContentLibrary` is the only thing that reads the content directory. It sorts by `id`
so load order is identical on every machine (determinism, §8), validates everything,
and hands back factories for a fresh market.

It **always returns a library** — callers check `is_valid()` — and collects *every*
problem rather than stopping at the first, so an author adding a stalk sees all their
mistakes in one run.

Validation is not ceremony. Ninety events reference ten stalks by id, and a single
typo in a target id produces an event that can never fire and reports nothing. The
original shipped with exactly that class of bug. See decisions.md D31.

Two deliberate choices:

**Identity is an `id`, not a display name.** The original matched stalks by comparing
display strings, which is why BERRY BONDS needed a hardcoded name check and why an
event could silently fail to find its target. An `id` makes renaming safe and makes
JSON-authored content possible.

**Behavior comes from flags, not special cases.** `is_price_static` replaces
`stalkName != "BERRY BONDS FROM DIE HARD"`.

```gdscript
class_name GameSettings extends Resource

@export var starting_cash: int = 10000
@export var max_years: int = 10
@export var player_count: int = 10          # the lobby's seat limit
@export var loans_enabled: bool = false
@export var rng_seed: int = 0               # 0 = pick one and record it
@export var bull_weight: int = 7            # 7/12 bull, 5/12 bear
@export var bear_weight: int = 5
# abridged: also game_name, mode, invite_only, multiple_loans_enabled,
# margin_enabled, contrarian_chance_percent and the long-game softening values
```

Two smaller classes in `src/data/` are not content but sit beside it.
`Achievements` (`src/data/achievements.gd`) lists every Steam achievement id and
what unlocks it; the ids must match the Steam backend exactly (D57).
`AchievementRules` (§3) decides when one is earned and
`src/net/achievement_reporter.gd` tells Steam. `ConfigValues`
(`src/data/config_values.gd`) reads one value from a `ConfigFile` as the type it
should be, or a default, so a hand-edited settings or last-match file with a bad
value costs only that setting (`UserSettings`, `LastMatch`; D352).

---

## 3. Simulation layer — state and the year pipeline

State objects are plain `RefCounted`: no nodes, no signals to UI, no awaits.

```
GameState
 ├── settings: GameSettings
 ├── year: int
 ├── history: Array[YearResult]     # every year so far, from Year 0
 ├── is_over, continued: bool       # match ended; played on past its end (D308)
 ├── yeehaw_requested_by, hosted_by: StringName
 ├── stalks:  Array[StalkState]     # id, price, last_yearly_change, is_bankrupt,
 │                                  #   did_split
 ├── market:  EarningsMarket        # StalkleHeads only; null in the base game (§9)
 └── players: Array[PlayerState]    # id, cash, holdings, loan, margin_owed,
                                    #   net_worth, is_ready, is_away, ...
                                    #   holdings: Dictionary[StringName, int]
                                    #   loan: LoanState or null
LoanState                           # balance, min_payment, years_remaining,
                                    #   missed_payments, paid_this_year,
                                    #   is_paid_off, is_defaulted
```

A note on `PlayerState.loan`: a non-null loan means the player **has ever borrowed**,
not that they currently owe money — in the base game a player may only take one loan
per game, so the object's presence is what blocks a second (decisions.md D27). With
`GameSettings.multiple_loans_enabled` on (StalkleHeads, D159), a *settled* loan no
longer blocks a new one, which replaces it; it is still one loan at a time. Use
`PlayerState.owes()` for the amount outstanding, which is zero once the loan is paid
off or written off by a default.

The rules themselves are stateless classes of static functions in `src/sim/`:
`TradeRules` (buying, selling, net worth, standings), `LoanRules`, `MarginRules`,
`MoneyRules` (the ceiling, §8), `YeehawRules` (who may ask for or give a yeehaw;
no economic effect) and `AchievementRules` (read only by
`src/net/achievement_reporter.gd`). `MatchAuthority` calls the others; so do the
sessions' `why_not_*` pre-checks (§5.1). `EventPool` draws the base game's special
event from a per-mood bag.

**Bots** (D462 to D465) are more pure classes. `BotPlayer.play_year` is called by the
session as each year opens; it makes every `PlayerState` with `is_bot` trade through
`MatchAuthority` and ready up. `BotView` is everything a bot may know, and `BotPersonality`
is what one bot likes in the base game. In StalkleHeads those are `BotStyle` and
`BotInvestor`, which says what to hold; `BotPlayer` turns that into trades in both modes.
`BotPlayer.ready_up` is for a loaded match, whose bots had traded
before it was saved. `GameState.people` and `people_present` are the players who are not
bots, for the few questions that need a person. Online only the host runs any of this:
`HostSession._advance` plays the bots between recording the year and sending the snapshot.

**The one autoload is `Audio`** (`src/audio/audio_service.gd`, registered in
`project.godot`): sound effects, the four yeehaw clips (D333) and the music player
the shared `MusicDeck` drives (§5.9). It holds no rules.

### The year advance is one function

```gdscript
func advance_year(state: GameState, rng: RandomNumberGenerator) -> YearResult:
```

It is declared on `YearPipeline` (`src/sim/year_pipeline.gd`), which the base game's
`YearResolver` and StalkleHeads' `EarningsYearResolver` both extend; `MatchSetup`
builds one when the match starts (D171). `YearResolver.advance_year` runs the ten steps in `game-rules.md` §4.1 in order, mutates `state`, and returns
an **immutable record of everything that happened**. Steps 8-10 (loans, net worth and
standings, game end) and closing the year (ready flags, history) are not in
`YearResolver` itself: they are `YearSettlement.settle`, a stateless class both year
pipelines end with (decisions.md D152, and §9 below for the second pipeline):

```gdscript
class_name YearResult extends RefCounted

var year: int
var mood: MarketMood.Value
var event: SpecialEventDefinition          # may be null
var stalk_changes: Array[StalkYearChange] # per stalk: price_before, base_delta,
                                           #   event_delta, price_after, did_split,
                                           #   went_bankrupt (see split_ids(), bankrupt_ids())
var dividends: Dictionary[StringName, int] # player id -> amount
var loan_changes: Array[LoanYearChange]    # penalties, interest, defaults
var margin_changes: Array[MarginYearChange]
var net_worths: Dictionary[StringName, int]
var rankings: Array[StringName]
var winners: Array[StringName]
var is_final_year: bool
```

`YearResult` is the keystone of the design. It serves four jobs at once:

1. **The UI animates from it** — it already knows what changed and in what order, so
   presentation never has to re-derive or guess.
2. **The network sends it** — the host resolves the year and broadcasts one result;
   clients never compute economics.
3. **Tests assert on it** — a year's entire outcome is one inspectable value.
4. **Charts and history read a list of them** — see §7.

### RNG is injected, never ambient

`advance_year` takes an `RandomNumberGenerator`. Nothing in `sim` ever calls global
`randi()`. The seed lives in `GameSettings` and is part of match state, so any game
can be replayed exactly — which is what makes an RNG-driven game testable at all.

---

## 4. The price model — the main extensibility seam

This is the single most important design decision for where the game is going.

Price movement is **a strategy, not a hardcoded formula**:

```gdscript
class_name PriceModel extends RefCounted

## Returns this year's base price delta for one stalk.
## `state` is the whole market, read-only, so a model may consider other stalks.
func next_change(
    stalk: StalkState,
    mood: MarketMood.Value,
    state: GameState,
    rng: RandomNumberGenerator,
) -> int:
    push_error("abstract")
    return 0
```

Two implementations were planned:

| Implementation | When | What it does |
|---|---|---|
| `RandomRangePriceModel` | Now — the faithful port | Per-stalk random range by mood, 10% contrarian roll, long-game softening |
| `EarningsPriceModel` | Never built | StalkleHeads needed its own year pipeline instead, `EarningsYearResolver` (§9) |

Because `next_change` receives the **whole market**, a future model can do things the
current one cannot — notably make *My Mutuals and Me Inc.* behave as a genuine index
of the other stalks, which is on the wishlist.

Getting this interface in on day one costs almost nothing. Retrofitting it after the
rules are threaded through the UI and the network layer would be a rewrite.

---

## 5. Network layer — session abstraction

The game must run **truly single-player with no Steam and no peer**, which the
original could not do. So "who is playing" and "how messages travel" are separate
from both the rules and each other.

```gdscript
class_name GameSession extends Node          # interface

signal year_resolved(result: YearResult)
signal player_changed(player_id: StringName)
signal action_rejected(player_id: StringName, reason: String)
signal ready_state_changed(player_id: StringName, is_ready: bool)
signal game_over(winners: Array[StringName])
signal yeehaw_requested(player_id: StringName)
signal yeehaw_given(giver_id: StringName, receiver_id: StringName, clip: int)  # clip: D333
signal rematch_offered                       # rematch, D124 (§6)
signal rematch_requested(player_id: StringName)
signal rematch_joined
signal match_continued                       # played on past its end, D308 / D332
signal play_on_requested(player_id: StringName)
signal music_changed                         # shared music deck, §5.9

func state() -> GameState                    # read to render; never write
func local_player_id() -> StringName
func controls(player_id: StringName) -> bool

func request_buy(player_id: StringName, stalk_id: StringName, shares: int, allow_borrow: bool = false) -> void
func request_sell(player_id: StringName, stalk_id: StringName, shares: int) -> void
func request_loan(player_id: StringName, amount: int) -> void
func pay_loan(player_id: StringName, amount: int) -> void
func request_margin_borrow(player_id: StringName, amount: int) -> void
func request_margin_repay(player_id: StringName, amount: int) -> void
func set_ready(player_id: StringName, is_ready: bool) -> void
func request_yeehaw(player_id: StringName) -> void
func give_yeehaw(giver_id: StringName) -> void

# Pre-checks for live UI feedback. Presentation only — see §5.1.
func why_not_buy(player_id: StringName, stalk_id: StringName, shares: int, allow_borrow: bool = false) -> String
func why_not_sell(player_id: StringName, stalk_id: StringName, shares: int) -> String
func why_not_loan(player_id: StringName, amount: int) -> String
func why_not_margin_borrow(player_id: StringName, amount: int) -> String
func why_not_margin_repay(player_id: StringName, amount: int) -> String
func why_not_request_yeehaw(player_id: StringName) -> String
func why_not_give_yeehaw(giver_id: StringName) -> String
func max_affordable(player_id: StringName, stalk_id: StringName) -> int

# Also on the interface, described where they are used: messages and chat rooms
# (§5.8), the music deck (§5.9), rematch and play-on (can_continue_match,
# continue_match, ask_to_play_on, offer_rematch, ask_for_rematch, join_rematch).
```

It is a **Node**, not a `RefCounted`: the later `HostSession` and `ClientSession` need
to issue `@rpc` calls, which requires being in the scene tree. Making the base class a
Node now means the UI's contract does not change when multiplayer arrives
(decisions.md D32). `src/sim` remains node-free; this is the layer above, where nodes
are allowed.

```
GameSession              interface; a Node, so the two networked sides can use @rpc
├── LocalSession         offline; owns a MatchAuthority, no MultiplayerAPI at all
└── NetworkedSession     declares every @rpc, for both sides, in one script
    ├── HostSession      owns a MatchAuthority; validates, applies, broadcasts
    └── ClientSession    holds a replica; asks, and computes nothing
```

| Implementation | Role |
|---|---|
| `LocalSession` | Single player. Owns a `MatchAuthority` and turns its answers into signals. |
| `HostSession` | The same `MatchAuthority`, plus peer-to-player mapping and broadcast. |
| `ClientSession` | Sends requests, applies snapshots. Holds no authority object at all. |

**Presentation picks have their own random numbers.** Shuffle's next track
(`_music_rng`, D289) and which yeehaw clip plays (`_yeehaw_rng`, D333) are
drawn in `GameSession` from unseeded generators of their own, never from the
match's seeded one, so they can never move a price. The host picks and sends
the result; a client only plays what it is sent.

The roster is built from arrivals rather than declared in advance: a host opens a
lobby as the only player, each joiner is seated when it introduces itself with
its chosen name, and the roster is fixed when the host presses Start. Declaring
the size up front left unclaimed slots that the ready gate waited on forever
(D48). One consequence worth knowing: **only one `Main` can hold a peer per
process**, because `Main` uses the tree's single default `MultiplayerAPI` — two
instances in one process overwrite each other's peer.

**Before it introduces itself, a client says hello as raw bytes** (D351). Godot
sends an RPC as a number, its place in the sorted list of RPCs, so two builds
with different RPCs misroute each other's calls. The hello carries
`NetworkedSession.wire_fingerprint()`, a hash of every RPC's name, mode and
argument types and of `WIRE_RULES` (a word to change when the rules of a match differ
and the RPCs do not, D464), and goes by `SceneMultiplayer.send_bytes`, which has no number
to misroute. The host refuses a peer whose hello is wrong or missing with a raw
packet the client reads as `WRONG_VERSION`, and believes nothing else it sends.
The same fingerprint is published in the Steam lobby data, so the browser marks
another build's lobby "Different version" before anybody tries it.

### The rules are not in the session

`MatchAuthority` (`src/sim`, a `RefCounted`) is the single place a match may change.
It validates an action, applies it, and returns a rejection reason or an empty
string. It emits nothing and knows nothing about peers.

Both `LocalSession` and `HostSession` own one. That is what makes "hosted and
offline play cannot diverge" a structural fact rather than a promise: there is one
implementation of what happens when somebody buys, and both sessions call it.

The sessions are left with one job each — turning answers into signals, and (on
the host) putting them on the wire. This also restores the rule from `CLAUDE.md`
that the economy must not depend on the scene tree: before the extraction, the
validate-and-apply logic lived in `LocalSession`, which is a Node. See D43.

### The authority line

**A client-to-host RPC carries no player id.** Who is acting is derived from
`multiplayer.get_remote_sender_id()`, which a client cannot forge. So a client has
no way to even *express* "act as somebody else" — the attack is removed rather
than validated against. See D45.

On top of that, every `any_peer` entry point re-validates through
`MatchAuthority`: sufficient cash, loan eligibility, correct phase. The original
validated on the server too; the port keeps that and makes it structural.

**Every RPC is declared in `src/net/networked_session.gd`**, all `reliable` and
`call_remote`, so the full wire is one file:

| Direction | RPCs |
|---|---|
| Client to host (`any_peer`) | `_rpc_introduce`, `_rpc_buy`, `_rpc_buy_on_margin`, `_rpc_sell`, `_rpc_take_loan`, `_rpc_pay_loan`, `_rpc_margin_borrow`, `_rpc_margin_repay`, `_rpc_set_ready`, `_rpc_ask_yeehaw`, `_rpc_give_yeehaw`, `_rpc_ask_for_rematch`, `_rpc_ask_to_play_on`, `_rpc_want_rematch`, `_rpc_send_message`, `_rpc_create_room`, `_rpc_invite_to_room`, `_rpc_kick_from_room`, `_rpc_leave_room`, `_rpc_restore_room`, `_rpc_music_request` |
| Host to client (`authority`) | `_rpc_welcome`, `_rpc_match_started`, `_rpc_turned_away`, `_rpc_state`, `_rpc_rejected`, `_rpc_year`, `_rpc_ready_changed`, `_rpc_yeehaw_asked`, `_rpc_yeehaw_given`, `_rpc_rematch_offered`, `_rpc_match_continued`, `_rpc_rematch_joined`, `_rpc_message`, `_rpc_room`, `_rpc_room_gone`, `_rpc_room_event`, `_rpc_music_state`, `_rpc_music_order` |

### 5.1 Responsiveness without prediction

This game does not depend on reaction time. The only requirement is that clicking
**Buy** or **Sell** never feels like the game ignored you. That is a UI-feedback
problem, not a netcode problem, and it does **not** need client-side prediction,
optimistic state mutation, or reconciliation.

The host stays the only source of truth for every number. What the client does
locally is cheap and does not touch state:

1. **Acknowledge the input immediately** — the button reacts, a click sound plays,
   and the control enters a brief in-flight state. This is what makes it feel
   responsive, and it costs nothing.
2. **Pre-check obviously invalid actions locally** and reject them on the spot: a
   purchase the player cannot afford shows red feedback at once and **is never
   sent**. No round trip, no waiting, and no state was changed.
3. **Send valid requests** to the host, which validates authoritatively and
   broadcasts the resulting state.
4. **Apply the host's numbers when they arrive.** Over LAN or Steam relay that is
   tens of milliseconds for a turn-based game — imperceptible once the click itself
   has already been acknowledged.

Deliberately **not** doing optimistic mutation buys a lot: no divergence between
predicted and authoritative state, no rollback path, no reconciliation code, and no
class of bug where a client briefly believes it owns shares it does not. The cost
would only be worth paying in a game with real latency pressure, and this is not one.

The local pre-check in step 2 is a **presentation** concern, not a second authority.
It reuses the same validation function from `src/sim` that the host calls for
enforcement, so the two can never disagree about what is legal — one implementation,
called from two places. That reuse is a direct payoff of keeping rules out of the
node layer.

`LocalSession` needs none of this: it is already authoritative in-process, so
single-player is instant by construction.

### 5.2 Testing two peers in one process

Verified by spike before any of Phase 5 was built, because the whole testing
approach depended on it: **a host and a client can run in a single headless
process and exchange RPCs both ways.** Networked behavior is therefore testable
in the normal suite, with no second process and no manual two-window dance.

Three things make it work, and all three are easy to get wrong:

1. **Each side needs its own subtree and its own `MultiplayerAPI`**, registered
   with `SceneTree.set_multiplayer(api, subtree_path)`. The nodes must already be
   in the tree when that is called — doing it from `_initialize()` fails with
   "Cannot get path of node as it is not in a scene tree".
2. **The session node's path must be identical on both sides.** Godot resolves an
   RPC by node path, so a host node at `HostWorld/Session` can only reach a client
   node at `ClientWorld/Session` — the part below the subtree root has to match.
   This is why the session node is named consistently rather than after its class.
3. **A non-default `MultiplayerAPI` must be polled by hand.** In a real game there
   is one API and Godot polls it; a test harness holding two must call `poll()` on
   each itself.

### 5.3 What a client is told

**Revised 2026-11-18 (D105): everything.** The host sends every client a
complete snapshot of the match - every player's cash, share counts and loan
schedule, not only their own. This section described a partial replica until
that date; the history is in D103 and D105.

A client therefore holds a **full replica**. `StateSync.encode_state` takes no
recipient, and the host builds one snapshot and sends the same one to everybody.

| | Sent |
|---|---|
| Cash | yes |
| Holdings, with amounts | yes |
| Loan balance, schedule, missed payments | yes |
| Net worth | yes |
| Display name, ready flag, bankruptcy, Steam ID, away flag | yes |
| Margin owed and margin call, when either is set | yes |
| Year, `is_over`, `continued`, `hosted_by`, `yeehaw_requested_by`, the match settings | yes |
| How far the match's random stream has run | yes |
| The base game's event bags (`draws`, D454), so a client can save or take over without dealing an event again early | yes |
| In StalkleHeads: the market's state - companies (with any squeeze in their price), industries, the desk's books, the flow input (§9, D176, D213); the event bags until D209 replaced special events with market news | yes |

**Two reasons, and the second is the one that decided it.** There was never
much worth protecting - the board already publishes net worth, which is the
figure players watch, and nobody plays a game of bets on a random number
generator differently for knowing a rival's cash. And **host migration needs
it**: when the host leaves, one of the remaining players continues the match
from the copy they already hold (§5.5), and a redacted copy is not a match.

**This is about visibility, not authority.** The host owns every rule. A client
sends requests - "buy 5 of X" - and the host validates them against its own
state and applies them; no client writes anybody's position, its own included.
That line did not move, and it is the one the owner cared about: secrecy is not
important in this game, integrity is.

Consequences worth knowing:

- `apply_player` **overwrites** the recipient's values. A snapshot is complete,
  so there is no "was this field withheld" case to reason about, and the
  tiptoeing the old partial entries required is gone.
- A client can answer any question about any player locally, which is what the
  Investors panel reads (`PlayerState.invests_in`), and what the rankings
  tooltip reads through `RankingHoldings` (src/sim/ranking_holdings.gd, D336):
  which stalks a player owns, never how many.
- The rules are asserted in `tests/unit/test_state_sync.gd` and, end to end
  over a real connection, in `tests/unit/test_networked_session.gd`.

### 5.4 Transport is a choice, not a migration

A `Transport` answers one question: how is this match carried? It hands back a
`MultiplayerPeer` and nothing above it knows which kind.

```
Transport                 abstract
├── EnetTransport         direct IP; what the tests run on
└── SteamTransport        Steam's relay, via a lobby
```

`HostSession.host()` and `ClientSession.join()` take one and never build one.
Each transport is constructed with what *it* needs — a port for ENet, a lobby for
Steam — because the two disagree about what "where" even means, so `open_server`
and `open_client` take no arguments. Even the lobby screen stays ignorant: it
asks for a `joining_hint()` and prints it, rather than branching on whether to
show a port or an invite. See decisions.md D56 and
[steam-integration.md](steam-integration.md).

Steam needed one thing the interface does not provide: creating or joining a
lobby is asynchronous. Rather than make every transport asynchronous for one
implementation, the waiting lives in `SteamService` and the lobby browser — a
UI flow, where a human is already waiting — and `SteamTransport` is built only
once a lobby exists. Turning a lobby into a peer is immediate. See D59.

### Transport is separate again

`HostSession`/`ClientSession` talk through Godot's `MultiplayerAPI`. What carries it
is swappable:

- `ENetMultiplayerPeer` (`EnetTransport`) — works offline, two windows on one
  machine, no Steam, no accounts, fully scriptable in tests.
- GodotSteam's `SteamMultiplayerPeer` (`SteamTransport`) — lobbies, invites, relay.

Because Godot's high-level multiplayer sits on top of a `MultiplayerPeer`, Steam is a
transport swap plus a lobby UI, not a rewrite of game code. That is the whole reason
Steam is deferred to a late phase.

### 5.5 When the host leaves

A Steam lobby outlives its owner, and Steam hands ownership to another member
by itself (D68, D104). So migration is not an election: every client asks Steam
who owns the lobby now and acts on the answer.

**Two things say the host has gone, and either one starts it** (D449): Steam's
report that the host left the lobby (`_on_steam_lobby_member_left`), or the
host's connection closing on a client it had welcomed
(`ClientSession.host_went_away`, checked in `_on_connection_ended`). Whichever
arrives second is ignored. Over Steam's relay the closed connection usually
arrives first.

- `LobbyMigration` (src/net/lobby_migration.gd) is that decision with no Steam
  in it - `WAITING`, `BECOME_HOST`, `JOIN_NEW_HOST`, `GAVE_UP` - and is the
  part that can be tested without two Steam accounts.
- `Main` polls Steam once a second (`MIGRATION_POLL_SECONDS`), holds on to the match while it waits,
  and ignores the dying session's own `connection_ended` meanwhile. If Steam
  still lists the departed host after `LobbyMigration.STILL_LISTED_SECONDS`,
  the host never left: this player's own connection dropped, and it gives up
  with the session's own reason instead of waiting the full twenty seconds.
- While it waits, `Main` puts `MigrationNotice` (src/ui/widgets/) over the frozen
  screen: the owner's "Migrating to new host..." until Steam answers, then the new
  host's name, read from the client's own copy of the match by
  `LobbyMigration.new_host_name`. `_end_migration` takes it down (D337).
- The new owner calls `HostSession.take_over`, which wraps its own `GameState`
  in a `MatchAuthority`, adopts the random stream's position and closes the
  lobby. In a lobby that had not started, it re-hosts instead: there is no
  position to preserve.
- Everybody else reconnects and **reclaims their own slot**, matched by Steam
  ID. Their `PlayerState` was never removed from the match at all - they are
  marked away and keep being paid while they reconnect (§5.6, D110).

**The lobby itself has to be told what it now is** (D106). Steam offers two
separate switches and this game uses them separately: the `state` key decides
whether the browser *lists* a lobby, and `setLobbyJoinable` decides whether
anybody can get in at all.

| | Listed | Joinable |
|---|---|---|
| Lobby, waiting to start | yes | yes |
| Match under way | no | yes |
| Host left, nobody else there | no | no |

A match under way stays joinable because the host is the gatekeeper, not Steam:
an arrival is matched against the roster by Steam ID and either reclaims a seat
or is turned away with a reason. The ID is the one Steam gives for the connection
(`Transport.account_of`), not the one the arriving game sends (D447). That is also the only way back for a player
whose connection dropped, and REJOIN GAME (§5.7) is built on it. And a host
leaving is two different events - the last player out is a lobby dying, and is
shut down; a host leaving others behind is a lobby changing hands, and is left
alone.

What cannot be verified here: all of the Steam plumbing. See
docs/manual-testing.md.

### 5.6 A player who is away is still in the match

`PlayerState.is_away` is the whole of it: one flag, set when a peer drops and
cleared when they come back.

An away player stays in `state.players`, which is the list `YearResolver`
walks, so the year pays them their dividends, splits and bankrupts their stalks,
charges their loan and ranks them. The **only** thing the flag changes is
`GameState.all_players_ready()`, which skips them, so one dropout cannot hold
the year for everybody else. `players_present()` is the list every "is
everybody done?" question asks, and `all_players_ready()` is false when nobody
is present, so a deserted match does not play itself out.

This replaced taking the player out of `state.players` altogether (D47), which
fixed the same deadlock by removing them from the economy. Two consequences
worth knowing:

- **`HostSession` has one roster, not two.** It used to keep `_roster` (every
  slot) alongside `state.players` (that list minus the dropouts), rebuilt on
  every arrival and departure. The difference between them was this flag.
  `roster()` now returns `state.players`.
- **`state.players` is not ordered by anything meaningful about roles.** The
  host who walked out is still first in it. Read `hosted_by` (D109).

The flag travels in the snapshot, so a client can mark who is absent - the
rankings show `(away)` and gray the ready dot - and so that a client promoted to
host inherits it. See D110 and docs/game-rules.md §4.6.

### 5.7 Getting back into a match you dropped out of

REJOIN GAME on the title screen. The mechanism is a lobby id written down, and
nothing else:

- `Main._show_gameplay` writes the current Steam lobby to
  `user://last_match.cfg` (`src/data/last_match.gd`). Every route onto the
  board passes through there, so hosting, joining, both halves of a migration
  and a rejoin are all covered by one call. `Main._on_match_finished` deletes
  it.
- `show_menu` hides the button and asks Steam whether that lobby is still a
  game: `request_lobby_details` wraps `requestLobbyData`, which answers for a
  lobby this process is **not** in. The button appears only on a good answer,
  the question is re-asked every five seconds while the menu is up, and a
  definite no throws the record away. Steam not answering is not a no — the
  button stays off and the record stays put (D115).
- Pressing it calls the existing `join_online_game`, then `_rejoin_the_match`,
  which joins as a client **without swapping the screen** - the same treatment
  a migration's reconnect attempts get, because a half-built session would
  otherwise put an empty market on screen. `_on_rejoin_landed` shows the board
  when the welcome arrives.
- The host decides whether they get their seat. `why_not_rejoin` is that rule,
  pure and testable: having a seat is checked first and lets the player in even
  when the match has finished, and a Steam ID that is not on the roster gets one
  of two sentences depending on whether that match is running or over. A
  returning seat-holder whose match ended lands on the result screen, which is
  what D122 amended D111 to allow.

A record is **not** deleted when a rejoin fails or when Steam is silent, so a
bad minute on the relay does not destroy the only route back. It *is* deleted
when the answer is definite: the lobby is gone, or its `state` key reads
`over`, which the host writes when the match finishes so that a player who was
away can learn it ended. See D111 and D115.

The lobby's `state` key now carries three values, and the table in §5.5 gains a
row:

| | Listed | Joinable | Offered as a rejoin |
|---|---|---|---|
| Lobby, waiting to start (`open`) | yes | yes | no record yet |
| Match under way (`playing`) | no | yes | **yes** |
| Match finished (`over`) | no | yes | no |
| Host left, nobody else there | no | no | no, the lobby is gone |

### 5.8 Private messages: a relay beside the game

Players can message each other privately, talk to everybody in the ALL PLAYERS
room, block a player, and write themselves notes (decisions.md D192, D193, D195,
D196). None of it is part of the match: no `GameState`, no RNG, no snapshot.

```
ChatPanel (Label lines)  --message_submitted-->  MessagesTab --> MarketTabs
  --> GameplayScreen._on_message_submitted --> session.send_message(to, text)

GameSession.send_message      clean, check, own rate limit (5 / 10 s),
                              to a desk trader: _message_trader - record,
                              NpcChatResponder.reply, record the reply as
                              received; nothing leaves the machine (D260)
                              otherwise record in this machine's MessageBook,
                              then _deliver_message:
  LocalSession                nowhere (a note never gets this far)
  ClientSession               _rpc_send_message.rpc_id(host, to, text)
  HostSession                 _route_message(host player, to, text)

HostSession._on_message_sent  sender from the peer id; why_not_relay;
                              clean again; relay limit (8 / 10 s per sender);
                              _route_message: host's own book, or
                              _rpc_message.rpc_id(recipient's peer) - one peer;
                              to ALL_PLAYERS, _route_to_room: one rpc_id per
                              present peer but the sender's, chat id *all;
                              to a chat room (#r1), _route_to_chat_room: one
                              rpc_id per present member but the sender (D280)
ClientSession._on_message_pushed   sender must be in the match and not itself;
                              MessageBook.record_received drops a blocked
                              sender, cleans a third time, and files the line
                              under the sender, ALL_PLAYERS, or a chat room
                              its own copy holds the sender in
```

**The files**, all in `src/net/` except the screen's: `message_rules.gd`
(`MessageRules`: `clean`, `why_not_relay`, the limits), `message_limiter.gd`
(`MessageLimiter`, a sliding window with the clock passed in), `message_book.gd`
(`MessageBook`, conversations, unread counts and blocks; `changed` fires when a
line is added or a block changes), `chat_rooms.gd` (`ChatRooms`, D279: the
host's named chat rooms, who is in each and who runs it, and every check on
creating, inviting, removing and leaving; `why_not_relay` lets a message to a
`#` room id through only from a member. On screen since D281 and D282: `MessagesTab` lists them under CHAT ROOMS, after
the players; a right-click opens `RoomMenu`; `RoomCreatePanel` stands in for the
chats, and `RoomMembersPanel` is a small box pinned to the top right of a room's
lines, opened by MEMBERS; LEAVE is on the room's bar; the tab emits `room_*_requested` and `GameplayScreen` puts each to the
session). Over the wire (D280) the
host sends a room only to its members: the whole room on every change
(`_rpc_room`), `_rpc_room_gone` to whoever left or was taken out, and one
`_rpc_room_event` per event; requests come in as `_rpc_create_room`,
`_rpc_invite_to_room`, `_rpc_kick_from_room` and `_rpc_leave_room`, and a refusal
goes back as a rejection. Each machine's `MessageBook` keeps a copy of its rooms
(`set_room`, `forget_room`, `record_event`), which is what survives a migration:
the new host restores its own, and each client sends its copies
(`_rpc_restore_room`) when it adopts its old book; the creator's copy is kept,
or the first other member's when the creator was the host who left. The screen: `src/ui/screens/stalkleheads/messages_tab.gd`,
`src/ui/widgets/chat_panel.gd` and `src/ui/status_dot.gd`.

**Desk traders answer on the machine that asked** (trader chat C3, D260). A
trader is recognized by its id being on the desk (`GameSession.is_trader`). The
session makes an `NpcChatResponder` from its library's chat on the first such
message, with its own randomly seeded generator, and the reply goes into the
book as a received line. The responder lives as long as the session, so its
memory (each line's bag, and which topics each player has asked each trader,
for the `asked_before` condition of D368) lasts until the game is closed or
the player rejoins. The host never sees these messages, so they work the
same offline, hosting or joined, and a client cannot make the host do anything
with one: `why_not_relay` refuses a trader id like any other non-player. Two
things the responder needs come from outside the session: the money and
percent formatters, which are the UI's (`use_money_format` and
`use_percent_format`, from `Main`), and this player's latest
trade this year (`note_own_trade`, from the gameplay screen, which compares
this player's holdings each time the player changes and again after each year,
D261). On the tab, the traders are listed under the players beneath a DESK
heading; a trader's chat has no BLOCK and its header names the trader's role. The session
keeps the library as `_library`, set by each kind of session when it is made;
a joining client's is topped up in place, so the chat is read from it when a
trader is first messaged. A reply is held back for a typing pause the screen
host sets (`Main.TRADER_*`, D262): the book marks the trader as typing
(`MessageBook.is_typing`), the chat panel draws its name with moving dots, and
a `SceneTreeTimer` puts the reply in the book.

**The bar over each chat** (D275): `MessagesTab._heading_for` builds a
`ChatHeading` (`src/ui/widgets/chat_heading.gd`: name, a faint detail, the letter
for the square), and `ChatPanel` draws it as a 16 x 16 square in an `AvatarFrame`
(a theme variation: 1 px `ACCENT` border), a `MarqueeLabel` for the name, the
detail in `Faint`, and BLOCK. The square holds the name's first letter; its
`Avatar` `TextureRect` shows a picture instead when the heading has one: a
Steam portrait from the shared `AvatarCache` (`src/ui/avatar_cache.gd`, D277),
which `Main` makes once Steam exists and hands to the lobby and, through
`GameplayScreen` and `MarketTabs.set_avatars`, to this tab. A desk trader's chat
shows the owner's robot, `assets/sprites/bot_avatar.png` (D278). Below the bar, the lines
sit in a `MessageBox` (D276): a dark, bordered `PanelContainer` around the
chat's `Scroll`.

**The book lives on the session**, because the session is what receives. The
screen listens to `messages().changed` and redraws the tab and its dot. A session
replaced by a host migration is handed the old one's book
(`GameSession.adopt_messages`, from `Main`, D197); one replaced by a rejoin starts
an empty book: a known limit.

**What was considered, and how each is handled:**

| Threat | Handling | Tested in |
|---|---|---|
| BBCode or other markup injection | Lines are plain `Label`s, which parse nothing; markup is drawn as text | `test_messages.gd`: `test_every_line_is_a_plain_label`, `test_no_rich_text_anywhere_on_the_tab`, `test_markup_is_kept_as_literal_text` |
| Clickable links (`https://`, `file://`) | No control on the tab can open a URL; text is inert | as above |
| UNC / SMB auto-fetch (`\\server\share`) | Nothing resolves or fetches text; drawn as characters | `test_a_network_path_is_kept_as_literal_text`, `test_every_line_is_a_plain_label` |
| Control characters, newlines, escape codes | Tab/newline/CR to a space; other C0 and DEL removed | `test_newlines_and_tabs_become_spaces`, `test_other_control_characters_are_removed` |
| Bidi overrides, zero-width and other non-ASCII | Replaced with `?` | `test_bidirectional_overrides_are_replaced`, `test_zero_width_characters_are_replaced`, `test_anything_beyond_ascii_is_replaced` |
| Oversize message | Cut to 200 before the character loop; send box capped | `test_a_message_is_cut_to_the_maximum_length`, `test_the_send_box_is_capped_at_the_message_length`, `test_the_host_cleans_what_a_client_sends` |
| Flood | 5 per 10 s on the sender's machine, 8 per 10 s per sender on the host | `test_your_own_send_limit_refuses_with_a_reason`, `test_the_host_limits_a_client_that_ignores_its_own_limit` |
| Spoofed sender | No sender in the packet; the host uses the peer id | `test_messages_wire.gd`: `test_the_sender_is_the_peer_not_anything_in_the_packet` |
| Recipient not in the match, or yourself over the wire | `why_not_relay` refuses; long ids dropped unread | `test_a_recipient_not_in_the_match_gets_nothing_and_nothing_breaks`, `test_a_client_addressing_itself_over_the_wire_is_not_bounced_back` |
| A client relaying to another client | `_rpc_send_message` acts only on the server | `test_only_the_host_relays` |
| A bad host, or a fault on the way | The receiver cleans again and ignores senders not in the match | `test_a_client_cleans_what_arrives_again`, `test_a_client_ignores_a_message_from_somebody_not_in_the_match` |
| Delivery to the wrong machine | One `rpc_id` to the recipient's peer; never broadcast | `test_a_message_between_clients_reaches_only_its_recipient`, `test_a_note_never_leaves_the_machine` |
| A room message echoed to its sender | `_route_to_room` skips the sender's peer by name | `test_a_room_message_reaches_everybody_but_its_sender`, `test_the_hosts_room_message_reaches_every_client_and_not_the_host_twice` |
| A blocked player learning they are blocked | Blocks are never sent anywhere; their sends succeed and are dropped on arrival | `test_blocking_is_silent_and_drops_what_the_blocked_player_sends` |

### 5.9 The shared music player: a deck beside the game

A StalkleHeads match has one music player that every player hears and anybody
can control (docs/music-player-plan.md, decisions.md D287 to D293). Like
messages it is never part of the match: no `GameState`, no seeded RNG, no
snapshot, and nothing it does can change a price.

```
SoundtrackCatalog (.tres)   track ids (file names) and lengths; the MP3s are
                            gitignored (D287)
MusicDeck (RefCounted)      the order, current track, PLAYING/PAUSED/STOPPED,
                            position as a sum over a clock it is handed,
                            shuffle with its own RNG (D289)

GameSession.music()         this machine's deck
GameSession.request_music   PLAY PAUSE STOP NEXT BACK SELECT SHUFFLE MOVE
  LocalSession, HostSession   applied to the deck at once; music_changed;
                              the host then _publish_music to everybody
  ClientSession               _rpc_music_request.rpc_id(host); a MOVE is also
                              shown at once (the host's order replaces it)
GameSession._process        host and solo only: advance_if_ended - the host
                            ends tracks by the deck's clock, not the speakers

HostSession._on_music_requested   seated player; 10 per 10 s; applied; pushed
                                  to all. Refused or over the limit: the asker
                                  is sent the host's order and state (snap back)
_rpc_music_state(track, status, position, shuffle)   host -> clients
_rpc_music_order(ids)                                host -> clients
welcome / rejoin            the host sends the order and the state at once

Main._follow_the_music      on every music_changed: Audio.follow_music(path,
                            status, position). Main mutes the music each time
                            a match is shown (_show_gameplay), stops it on the
                            title screen, and hands a new host its old mirror
                            (adopt_music) after a migration.
AudioService                one AudioStreamPlayer on the Music bus; volume
                            saved, mute not (D288)
```

The page (D291):

```
MarketTabs                  last tab, MUSIC, after MESSAGES; side panel open on
                            it; the button's icon (a MusicIcon sprite) is the
                            deck's status, gray when muted, and a click on it
                            mutes
  MusicTab                  draws the deck; every control -> music_requested
    MusicTrackRow (x N)     mark sprite, MarqueeLabel name, length; double-click
                            -> play_requested; drag/drop -> dropped_on
GameplayScreen              music_requested -> session.request_music;
                            session.music_changed -> MarketTabs.set_music
```

**The symbols are the owner's sprites** (D431, D432), in
`assets/sprites/ui/music-player/`, used as drawn. `MusicIcon`
(`src/ui/music_icon.gd`) hands them to the buttons and the tab's icon as white
textures tinted by the theme; a track row's play and pause marks are sprites of
their own (`play_track-list.png`, `pause_track-list.png`).

The middle column (D292, D293, D296, D297), this machine's only:

```
Music bus:  AudioEffectEQ10 (off until ON) -> AudioEffectSpectrumAnalyzer
LO-FI on:   track file -> mix_audio (Audio._process) -> LoFiCrusher (hold,
            round) -> AudioStreamGenerator -> the music player -> Music bus
MusicMeter        each frame: Audio.music_levels(bands) -> MeterLevels.step
                  -> _draw. Zeros when stopped, paused, muted or at 0%
MusicEqualizer    ON, presets, ten drawn bands -> Audio.set_music_equalizer_*
                  -> the effect, and UserSettings (saved)
MusicLoFi         LO-FI, bits and rate readouts with arrows
                  -> Audio.set_music_lofi_* -> LoFiCrusher, and UserSettings
EqualizerCurve, MeterLevels, LoFiRules   pure rules: ranges, presets, the
                  meter's scale (measured, D295), heights, motion, bit steps
```

Volume and the speaker button on the page go straight to `Audio`, as the
Settings row does; the tab's icon, the speaker and Settings all listen to
`Audio`'s signals, so they
agree without knowing of each other.

**Why the deck keeps its own clock.** The position is "where it was at the
last change plus the time since". The speakers are not consulted: the headless
test driver plays nothing, a muted host must still end tracks on time, and a
client's copy must be able to say where the host is. `Audio.follow_music`
leaves a track alone that is within 750 ms of where the deck says, so a push
about something else does not jump it.

**Who advances.** Only the host (or a solo game). A client whose track ends
first goes quiet until the host's push arrives.

### 5.10 Saved games (D452)

SAVE GAME on the escape menu writes the match to a file, and LOAD GAME on the
title screen carries it on: a game played alone (D452), or a hosted game,
whose host holds each player's seat in a new lobby (D453). A client saves
its own copy too (D454): the host's snapshot carries the event bags, so a
client holds the whole match.

**A save is a migration written to disk.** A host taking a match over
rebuilds it from three things, and a save is the same three:

| Part | From | Back with |
|---|---|---|
| The match: players, board, market, settings, year, played-on flag | `StateSync.encode_state`, with `MatchAuthority.rng_state()` | `StateSync.apply_state` |
| Every year so far | `StateSync.encode_history` | `StateSync.apply_history` (StalkleHeads years are replayed) |
| What the year pipeline keeps between years | `MatchAuthority.draw_record()`: the base game's event bags, nothing in StalkleHeads | `YearPipeline.restore_draw_record` |

Plus a few settings the wire never sends (`SaveGame.EXTRA_SETTINGS`), the
saving player's seat id, the save's name, kind and time, and a `format` number.

**The pieces.**
- `SaveGame` (`src/data/save_game.gd`): builds the record, writes and reads
  files, lists saves, and restores a `GameState` from a record. Pure apart from
  its file access. `SaveGame.folder` is the test run's seam, as
  `LastMatch.file_path` is.
- `YearPipeline.draw_record` / `restore_draw_record`, overridden by
  `YearResolver` to save `EventPool`'s bags by event id. Anything a pipeline
  keeps between years must go here, or loaded games stop being the same game.
- `LocalSession.from_save` and `resume_authority`: a fresh pipeline with its
  bags put back, a generator seeded from the match seed and moved to the saved
  position. `open_match` is not called; the match is already open.
- `Main.load_saved_game`, `_on_save_requested`, and the replace and delete
  prompts. `PauseMenu` has the save page; `MainMenu` has LOAD GAME and the
  `SaveList` of `SaveRow`s.

**A loaded hosted game** (D453). `HostSession.from_save` is `take_over`
with a lobby: the same resumed authority, the host's seat present, every
other seat away and held for the Steam account saved with it.
`_seat_to_take` decides where an arrival sits: their own seat by account
(`_slot_to_reclaim`, D447), or one the host freed (`free_seat`, which clears
its account). Nobody new is created. `_resumed` changes three things: an
arrival is seated by that rule even while the lobby is open, a player leaving
the lobby is held rather than forgotten, and a stranger is turned away. The
lobby screen draws held seats faint with SEAT HELD / SEAT FREE and AWAY, and
gives the host FREE SEAT and MAKE PUBLIC. `Main._host_loaded_online` asks
Steam for an invite-only lobby and continues in `_on_steam_lobby_created`, as
HOST ONLINE does. `GameSession.can_save` and `save_record` are how the escape
menu asks any session to save.

**Not saved:** whispers and news, which every machine works out from the
record; chat, NPC chat and the music deck, which belong to one machine and
change nothing in the market.

---

## 6. UI layer

All `Control` nodes, laid out with containers — never hardcoded pixel positions.

### The screen host

`Main` (`src/ui/screens/main/`) holds exactly one screen at a time and moves between
them: menu → play → result → menu or play again. It also **owns the session**, so a
finished match's state outlives the screen that displayed it long enough for the
result screen to read it.

This exists so screens stay ignorant of each other. The menu emits
`start_requested(settings)`; the playing screen emits `match_finished(winners)`; the
result screen emits `play_again_requested` or `menu_requested`. None of them knows
what comes next.

**A screen that can lose its connection emits `connection_ended(reason)`**, and
`Main` turns that into a return to the title screen carrying the reason. The
lobby and the playing screen both do. This is a separate signal from
`match_finished` because the two mean opposite things — one is a game that
reached its end, the other is a game that stopped — and only one of them has a
result worth showing. See decisions.md D61 for how the playing screen came to be
the one screen that had not connected it.

**After a handover, the screen is derived from the match, not from the screen
before it.** `_show_the_screen_for(state, match_is_on)` is the single place that
decides, and it is a three-way: a match that is over shows the result screen, a
match the host has said is on shows the board, anything else shows the lobby.
Both halves of a migration end there, and neither consults what the player was
looking at a moment ago — the new host serves whatever *it* holds, which need
not be the same thing.

`match_is_on` is `ClientSession.match_is_on()`, the host's own statement that
the lobby is closed (D116), remembered rather than only re-emitted. The state
cannot stand in for it: year 0 is a real year, so a lobby and a match that has
just begun look identical. The third branch cannot be reached by playing today
and is written out regardless — see decisions.md D122 for why, and for the fault
a two-way answer caused.

**Anything `Main` owns on a screen's behalf is put away when that screen goes.**
The pause menu and both confirmation prompts are children of `Main`, not of the
screen that asked, so `_swap` closes all three. A screen no longer changes only
because the player pressed something — a host walking out changes it too — so a
question left open would otherwise sit over the next screen with its yes still
wired to the last one (D123).

**A rematch is the host reopening the lobby.** On a finished match the host can
call `offer_rematch`, which rebuilds the authority from the same settings with a
cleared seed, reopens the lobby, clears and re-seats the peer maps, and tells
every client. A client that takes up the offer is seated by the ordinary
`_seat_new_player` — with the name and Steam ID it played the finished match
under, captured before the reset — and welcomed, then told by `_rpc_rematch_joined`
that it is in a lobby rather than a match. From the host pressing Play onwards
nothing is new: it is `_on_play_requested` and the path every match takes.

Both the result screen and the final board show where a rematch stands, and the
sentence is `RematchNotice` (`src/ui/rematch_notice.gd`) rather than either
screen's own: a player can be reading the standings or looking the market over,
and the news is the same.

The line under the result screen's verdict comes from `ResultLines`
(`src/ui/result_lines.gd`): a pool for a win and a pool for a loss, the owner's
text, picked from the match seed and the player's id (D451). It is presentation
only: it draws nothing from the match RNG and nothing in the simulation reads it.

The roster is built from arrivals rather than inherited, so a player who never
answers is not in the next match and nothing waits on them (D48). Who wants a
rematch is therefore never shared state — the asks are host-local and advisory,
and the lobby itself is what shows who is coming. See decisions.md D124.

**`Main` also owns Escape.** Backing out means going to whatever is behind the
current screen, and only the screen host knows what that is. Overlays inside a
screen — the loan panel, the confirmation — take Escape first, because Godot
delivers unhandled input from the deepest node upwards. See decisions.md D64.

**A panel the player can change the contents of has its size decided up
front.** The result card holds both its tabs in one fixed-height wrapper, the
lobby's roster is a fixed window with a scrollbar, and a label that wraps reserves its full height through
`ReservedLines` (`src/ui/reserved_lines.gd`) rather than growing a line at a
time. Sizing to content is Godot's default and it makes panels jump while
somebody is reading them; `tests/unit/test_panel_sizes.gd` holds the rule. See
decisions.md D125.

**Every screen's root is a container**, not an anchored `Control` — see
decisions.md D35. The first version anchored a Control and produced dead space at the
top and bottom of the window.

- **Screens** in `src/ui/screens/<name>/`, scene and script together. A
  *screen* is this project's word, not Godot's: a top-level scene that fills
  the window and is swapped in and out by `Main`. Godot's own unit is a
  *scene*, and a widget is a scene too — the distinction is what owns the
  whole window. See the glossary.
- The screens are: the **splash screen**; the **title screen** (`main_menu`),
  which is Create Game and Join Game, whose list of online games is the
  `LobbyBrowser` widget; the **lobby**; the **playing screen**; and the
  **result screen** (`game_over`). Every match
  setting lives on Create Game, whatever kind of game it turns into — see
  decisions.md D65.
- **Widgets** in `src/ui/widgets/` — one reusable scene per repeated row (stalk
  board row, holdings row, ranking row, lobby member). Instantiated into containers,
  never duplicated by hand.
- A widget **emits intent outward** (`buy_requested(stalk_id, shares)`) and knows
  nothing about the screen holding it, or about the session.
- A screen translates widget signals into `GameSession` calls, and `YearResult` into
  display updates.
- All colors, fonts and styleboxes come from **one shared `Theme`** in
  `assets/themes/`, applied once at the screen root and inherited. Components pick a
  look with `theme_type_variation` (`Heading`, `Numeric`, `Bull`, `Bear`, `Card`,
  `PrimaryButton`, …) rather than setting their own colors.
- `Palette` (`src/ui/palette.gd`) holds the color constants. Nothing generates
  the Theme (`assets/themes/stalks_theme.tres`) from them: the two are kept in
  step by hand, so a color changed in one must be changed in the other. Scripts use `Palette` directly only
  for genuinely **dynamic** color — a price change is green or red depending on its
  sign, which no stylebox can express. That is not the same thing as a per-node
  override in a scene file, which stays banned.
- Currency and signed-change formatting live in `Palette.format_money()` and
  `format_change()`, so every figure on screen is written the same way.

### The splash is a screen like any other

`SplashScreen` is swapped in by `Main` exactly as the menu or the board is, and
emits `finished` when it is over. It knows nothing about what comes next, so
the question of whether the game was launched into a lobby, into a development
flag or into the menu stays where it already lived - `Main._open_first_screen`
answers it either immediately or when the logo is done.

What it is launched to do is read once, in `_ready`, and held in
`_pending_invite` and `_pending_launch` while the logo plays. Reading the
command line again afterwards would work too, and would be a second place for
the answer to come from.

### Widgets shared between screens

These are shown in more than one place and are therefore widgets rather
than parts of a screen:

- **`SettingsPanel`** — sound, resolution, fullscreen. The title screen's
  Settings tab and the in-match `PauseMenu` both instantiate it, as the
  original reused one settings panel in both places. Its `preview_volume`
  export is the only difference between them: the pause menu turns the volume
  audition off, because a bull-market clip arriving mid-match in a bear year,
  heard by one player, is worse than silence.
- **`GlossaryList`** (`src/ui/glossary_list.gd`) — not a widget but a static
  filler, like `YearHistory`: it puts the glossary of financial terms into a
  list. The `PauseMenu`'s GLOSSARY page is the only place that shows it
  (D415). Its words repeat `docs/glossary.md`, "Financial terms".
- **`GlossaryPointer`** (`src/ui/widgets/glossary_pointer.tscn`) and
  **`GlossaryLinks`** (`src/ui/glossary_links.gd`) — Windows' help cursor over a
  glossary term (D416, D423). `Main` owns the pointer, above every
  screen. It finds the term by asking Godot which control is under the
  pointer and looking that control's tooltip up in `GlossaryLinks`; a
  right-click emits `term_requested`, and `Main` opens the pause menu's
  glossary at the term. Nothing that sets a tooltip knows about either.
- **`LobbyBrowser`** — the list of online games, inside the title screen's Join
  Game panel. It was a screen of its own until 2026-11-16 (D86).
- **`ConfirmPanel`** — any yes/no question, including the display revert
  countdown. `ask_with_emphasis` shows one phrase of the question in red.
- **`WipeOutPanel`** — YOU WERE WIPED OUT, after a margin wipe-out (D274): one
  `WipeOutRow` per holding, then cash, the total, what was owed and the equity, from
  the year's `MarginYearChange`. The row shortens a figure too long for its
  column; the panel sets one name-column width for every row (D377).
- **`MarginSalePanel`** — SOLD FOR THE MARGIN CALL, after a year whose forced sale
  sold for the local player (D312). Its lines come from `MarginSaleText`
  (`src/ui/margin_sale_text.gd`), which also words READY's preview of the same
  sale (D311). It has its own Don't show again, kept in `UserSettings.show_margin_sales`;
  the MARGIN dialog (`LoanPanel`) has the switch that turns it back on.

Two development-only pieces belong to `Main` rather than to any screen.
**`DevOverlay`** (`src/ui/widgets/dev_overlay.gd`) is a small panel pinned to the
top-left corner for hosting and joining over a direct connection; `Main` adds it
only when `OS.is_debug_build()` is true, and F1 hides it. **`LaunchArgs`**
(`src/net/launch_args.gd`) reads command-line flags (`--host`, `--join`, `--seed`,
...) that skip the menu and go straight into a match; it ignores everything in a
release build. See [development.md](development.md) §6a.

A widget knows nothing about the screen holding it: each emits what was asked
for and the owner decides. `SettingsPanel` is the one exception, and knowingly
so — it applies and saves its own settings, because nothing above it should
have to know that volume goes to a bus and resolution goes to a window.

### Display settings are split the same way as everything else

The resolution a player picks is handled by two pieces that do not know about
each other, for the same reason the economy is kept out of the scene tree.

- **`DisplaySettings`** (`src/data/`) is arithmetic. Hand it a monitor size as
  a `Vector2i` and it answers with the list of resolutions worth offering, the
  one a first run should get, and how much bigger a chosen one is than the
  640x360 layout grid. It never touches a window, so the whole list is testable
  for monitors nobody owns.
- **`DisplayMode`** (`src/ui/`) is the only place in the project that sets a
  window size or asks `DisplayServer` anything. It resolves a request through
  `DisplaySettings` and puts the answer on a real `Window` — and does nothing
  at all under the headless driver, which is what keeps the test suite from
  resizing the runner.

`Main` applies the stored settings before the first screen is shown; the title
screen's Settings tab changes them.

**What the resolution setting actually does is pick the size of the window.**
The game is always drawn at 640x360 and `Stage` enlarges it by a whole number,
so every rung of the ladder fills its window exactly. In fullscreen the
monitor's own size is the window, so the setting does nothing there and the
panel grays it out rather than letting a player change a number and watch
nothing happen. See decisions.md D96, and D85 for the arrangement it replaced.

### The game is drawn into a viewport, and the window shows that picture

`Stage` (`src/ui/stage.gd`) is the root scene and the only thing that knows how
big the monitor is. It holds a `SubViewport` of exactly 640x360 with `Main`
inside it, and shows that picture through a `SubViewportContainer` enlarged by
the largest whole number that fits the window, centered, with black around the
rest.

```
Stage                        the window
 ├─ Bars                     black, behind everything
 ├─ Screen                   SubViewportContainer, enlarges by a whole number
 │   └─ GameViewport         SubViewport, always 640x360
 │       └─ Main             the screen host, and every screen under it
 └─ CrtOverlay               hangs the effect's material on Screen
```

**Nothing below `Stage` knows it exists.** `Main` and every screen lay
themselves out on the 640x360 grid exactly as they always did; being in a
viewport rather than in the window is invisible to them. That is why this
change touched no screen, no widget, no theme and no layout file.

Three properties carry the whole design, and each is asserted in
`test_stage.gd` because getting one wrong is invisible until a player finds it:

- **`stretch` on the container.** It is what makes the container do the
  enlargement, and it is also what makes Godot transform mouse coordinates into
  the viewport for us. Without it the game would need its own pointer math.
- **`gui_embed_subwindows` on the viewport.** Dropdowns and tooltips are
  `Window`s, not `Control`s. Without this they are drawn in the window around
  the picture instead of in it.
- **Nearest filtering on the container.** The game is pixel art and the
  enlargement is a whole number, so there is nothing to interpolate. That is
  the path with the CRT effect **off**; with it on, the shader does its own
  sampling, because a bent picture does need interpolating and neither nearest
  nor plain linear is right for it. See decisions.md D96.

**Godot's own `stretch` settings are off**, and must stay off. A stretch
happens after everything is drawn, where nothing can reach it — which is both
why the CRT effect could not run at the monitor's resolution and why the
resolution setting did nothing for weeks. See decisions.md D96, and D85 for
the fault that preceded it.

**The cost is black bars on windows that are not a whole multiple of 640x360.**
It is the width that decides, so 1280, 1920, 2560 and 3840 are all exact; a
1366-wide laptop gets a border. The resolution ladder was trimmed to match.

### The CRT effect is a material on that picture, not a layer over the game

The optional CRT look (decisions.md D94) is a `ShaderMaterial` on `Screen`, the
control that draws the game's picture. `CrtOverlay` is a bare `Node` whose only
job is to put that material on and take it off.

Nothing else in the game knows it exists. No screen, no widget and no
simulation code mentions it; `Stage` builds it at startup and switches it to
whatever was saved.

- **It covers the picture, not the window.** That is the whole reason it is a
  material rather than a rectangle in front of everything. It used to read the
  screen, which was the same thing while the game filled the window — once the
  picture could be letterboxed, the tube's edge and its vignette would have
  been out in the black bars.
- **A material cannot swallow a click.** The previous version was a full-screen
  rectangle that had to be told not to take mouse input, and getting that wrong
  eats every press in the game including the one that turns the effect off.
- **The settings panel reaches it through a group, not a signal chain.** The
  panel appears in two places and is several nodes deep in both; bubbling a
  signal to the root from each would mean two new signals and two new handlers
  in scenes with no other reason to know. Volume goes to the `Audio` autoload
  and resolution goes to `DisplayMode`; `CrtOverlay.apply(tree, on)` is the
  same idea, reached by group so nothing has to know where in the tree it was
  put.

**The shader runs at the monitor's resolution**, because that is what the
control it sits on is drawn at, while the picture it reads stays 640x360. Every
distance in it is therefore expressed in *source* pixels and stepped in
`TEXTURE_PIXEL_SIZE`, so the effect is the same size on a 720p window and a 4K
one with nothing to rescale.

**The development overlay is inside the picture**, not above the effect. With
the effect on it is warped and scanlined like everything else. It is a
debug-only panel in a debug-only build and a second viewport to keep it crisp
was not worth it.

**It carries "Jiggle Physics" too** (decisions.md D433), because the control
has one material slot and `CrtOverlay` already owns it. A mouse press or a
scroll, watched in `_input` and never taken, starts a wobble that dies away in
half a second. What sways is the control under the pointer, asked of the
game's viewport, whose rect goes to the shader in picture pixels; the
elements near the click sway too, each as one piece, picked by
`JiggleNeighbors` (D434, D435). `Stage` has the CRT
effect drawn for one frame at launch and then the wobble, still, for one, so
the first use of either does not freeze while the driver compiles it (D436,
D437). With the CRT effect on, the wobble is part of the CRT shader; with it off, a small jiggle-only material goes on for the wobble and comes off
after it, so between wobbles there is no material and no cost. The wave lives
once, in `src/ui/jiggle.gdshaderinc`, included by both shaders. Like the CRT,
it moves the finished picture and never a control, so layout is untouched.

**And "Colorblind Mode"** (decisions.md D456), a third shader for the same slot
that swaps the reds in `Palette` for magentas. With neither of the others drawing
it goes straight on `Screen`. With one of them drawing, it is drawn into a
640x360 `SubViewport` that `CrtOverlay` builds the first time it is needed, and
the CRT and wobble shaders read that picture instead of the game's. Which colors
are swapped, and for what, is `ColorblindColors`.

### A Godot gotcha worth knowing

`queue_free()` is **deferred to the end of the frame**. Emptying a container with it
alone leaves the freed nodes as children for the rest of the current call, so
anything that then counts or searches that container sees rows which are logically
gone — a sold-out position stayed visible on the holdings board because of exactly
this. Remove from the tree first, then free:

```gdscript
for child: Node in container.get_children():
    container.remove_child(child)
    child.queue_free()
```

This was caught by a scene test asserting the board after a sale, not by reading the
code.

### A second one: scroll containers and column alignment

A list's column header has to sit **outside** its `ScrollContainer` to stay put while
the list scrolls — which also means it is not narrowed by the scrollbar the list
reserves. The result is a header that lines up only when no scrollbar is showing.

Two things fix it together: every list reserves its vertical bar's width whether or
not the bar is showing (`vertical_scroll_mode = 4`, `SCROLL_MODE_RESERVE`: the bar
appears only when the rows overflow, D174), and each header is inset on the right by exactly that
bar's width, read from `scroll.get_v_scroll_bar()` at runtime rather than guessed.

Related, and the reason this was worth solving properly: a hand-built header will
drift out of alignment with its rows the moment a column changes. The headers here
*are* the row widgets in header mode, so the columns are literally the same columns.
See decisions.md D36.

**Diagnose layout by measuring it, not by reading it.** Both of these were found by
a throwaway script that instantiated the screen headlessly, forced a size, and printed
every node's computed rect at 1024×600, 1280×720 and 1920×1080. That turned "the
layout looks wrong" into "the name column has 199px and needs 289px" in one run.

---

## 7. Designed for where the game is going

The future ideas were read before fixing this structure. Four of them changed
decisions that would be expensive to retrofit; the rest already fit.

| Future feature | Plugs into | Decision taken **now** |
|---|---|---|
| StalkleHeads earnings model | New `PriceModel` | **`PriceModel` interface exists from day one.** StalkleHeads turned out to need its own year pipeline rather than a new price model (stalkleheads-design.md §10.2); its pieces are in §9 |
| Mutual fund as a real index | `PriceModel` | **`next_change` receives the whole market, not just one stalk** |
| Charts, YoY, P/E history | `YearResult` list | **Year history recorded from Year 0** — cheap now, impossible to backfill |
| Custom stalks from JSON | `StalkDefinition` | **`id`-based identity, no engine-only types in definitions** |
| Industries, sector performance | `StalkDefinition.industry` + year context | Field added now, unused. **Superseded for StalkleHeads**: industries are `IndustryDefinition` content named from `CompanyProfile.industry`, and the field on the stalk stays unused (D128, §9) |
| Momentum / earnings building over years | Price model reading history | History is available, so a model can be stateful across years |
| Industry news hinting at events | Event pool selection | Events are data with a pluggable pool selector, not a hardcoded list |
| Meme stalk / short squeeze | A price model + event type | Both are already data-driven seams |

**Year history** deserves emphasis. Keeping `Array[YearResult]` from the first year
costs one append per year and makes charts, year-over-year figures, replays and
determinism checks all possible later. Not recording it would make every one of those
features a retrofit.

---

## 8. Determinism contract

Non-negotiable, and the thing most worth protecting:

1. All money is `int`. Never `float` for cash, prices, dividends, or balances.
2. All randomness comes from an injected `RandomNumberGenerator`.
3. Given the same `GameSettings` (seed included), the same sequence of player
   actions must produce an identical sequence of `YearResult`s.
4. Integer rounding is specified, not incidental — splits round **up**, the loan
   minimum payment **truncates**. Both are tested.
5. Range endpoints are **inclusive**, a deliberate divergence from the original's
   max-exclusive C# behavior. See `game-rules.md` §4.5.
6. **Money stops at a ceiling** (`MoneyRules.CEILING`, 4e18) rather than wrapping.
   - The products and sums that grow with wealth go through `MoneyRules.times`
     and `plus`: net worth, holdings value, trade costs and proceeds, and
     dividends.
   - Below the ceiling they are exact, so nothing a capped match produces is
     affected.
   - See decisions.md D308.
7. **Playing a match on past its end** ("just one more turn",
   `MatchAuthority.continue_match`) only adds years to the end of the same
   random stream.
   - The years before it are the same as if the match had stopped.
   - The same seed always plays on the same way.
   - See decisions.md D308 and [one-more-turn-plan.md](one-more-turn-plan.md).
   - **Networked** (D332): only the host calls `continue_match`, then sends
     `_rpc_match_continued(snapshot)` to every client. A client's
     `continue_match` does nothing; its copy is already played on, and Play On
     is a change of screen in `Main`. `_rpc_ask_to_play_on` is advisory, like
     the rematch ask. The snapshot carries `continued`.
8. **A saved game, loaded, plays on exactly as it would have had nobody
   saved** (§5.10, decisions.md D452). That holds because everything the
   future depends on is in the snapshot, the record or the pipeline's
   `draw_record`. `test_save_load.gd` plays both copies on and compares them.

---

## 9. StalkleHeads: fundamentals, its year, the NPC desk, the mode, the wire, the screen and the news (phases S1-S8)

StalkleHeads is an optional second game mode in which prices come from simulated
earnings instead of random rolls. Its design is
[stalkleheads-design.md](stalkleheads-design.md); this section is how the code built
so far is laid out. **Nothing here is reachable from the base game.** No base-game
code path builds an `EarningsMarket` or an `EarningsYearResolver`,
`ContentLibrary.load_from()` does not load its content, and `test_golden_history.gd`
(D127) proves the base game is unchanged. Since S5 the title screen picks the mode,
and `MatchSetup` is the only code that reads it (D171).

Phase S1 built the pieces of a StalkleHeads year. Phase S3 built the year itself,
`EarningsYearResolver`, and the state it runs on, `EarningsMarket`. Phase S4 built
the NPC desk, which trades after every year settles and whose trading is next year's
flow, and short interest, which makes a short squeeze possible. Phase S5 made the
mode selectable: the title screen, the lobby, and `MatchSetup` choosing the board and
the year at match start. Phase S6 put the market on the wire, so a client holds the
whole match, can rejoin it and can take it over. Phase S7 put it on screen. Phase S8
added the news: market news, industry headlines, company news, whispers and NPC
chatter, as content, chosen each year by a pure selector, with the EARNINGS and
INDUSTRY REPORT written by `ReportWriter` from the numbers (D215). Its whispers foretell next year, from next year's
draws made a year early (D205); since W1 each player hears one shared whisper and one
of their own, worked out on every peer from the same draws and the player's id
(design §8.5, D245-D247). After S8's play the market news replaced the
special events in this mode, and the short squeeze became a meme stock (D209-D214).

### The files

| Layer | File | What it is |
|---|---|---|
| data | `earnings_regime.gd` | `EarningsRegime.Value`: GROWTH, STEADY, SLOWING, DECLINE, DISTRESS. An enum because code branches on each |
| data | `industry_definition.gd` + `industries/*.tres` | An industry as content: `id` and `display_name`. Six of them |
| data | `company_profile.gd` + `companies/*.tres` | A company's authored fundamentals: industry, opening EPS, margin, shares, quality, beta, payout policy. Eighteen of them, placeholder values from §3.2.4 |
| data | `npc_strategy.gd` | **S4.** `NpcStrategy.Value`: the eight published trading rules. An enum because the desk branches on each |
| data | `npc_trader_definition.gd` + `traders/*.tres` | **S4.** An NPC trader as content: id, name, strategy, starting cash, conviction, and a chatter line per `Situation`. Twenty-four of them, names and chatter placeholders (D162) |
| data | `squeeze/short_squeeze.tres` | **S4.** The short-squeeze template: a `SpecialEventDefinition` with no target and placeholder text. Since D213 only its words are read; the size comes from the short interest |
| data | `content_library.gd` | `load_fundamentals()` loads companies, industries, traders, the squeeze template and the news; `validate()` checks them, the transition matrix included (D128, D162, D204). A news line with a problem goes into `news_problems`, not `errors`. **Anything that plays a match reads `playable_news()`**, which leaves those lines out; `news` is every line as written, for the tools (D440) |
| sim | `regime_rules.gd` | The transition matrix and every per-regime table; the regime roll; the damping ladder |
| sim | `company_state.gd` | One company during a match: accounts, regime, valuation, the three price terms, the posted price. Earnings season (`replay_earnings`) includes the cut to revenue for a year in DISTRESS, and `is_worthless` is the one test of whether a company fails this year (D384) |
| sim | `industry_state.gd` | One industry during a match, and its persistent yearly roll |
| sim | `valuation_rules.gd` | The multiple and fair value; the market tide's size and how it moves (D387) |
| sim | `price_identity.gd` | Event carry, flow, the price, the split threshold and the split price |
| sim | `price_ledger.gd` | Why a price moved, in whole dollars that sum to the move |
| sim | `dividend_rules.gd` | Payout ratio, the dividend per share in tenths of a dollar, what a holding of it is paid (D385), the retention factor |
| sim | `earnings_market.gd` | **S3.** `GameState.market`: the companies, industries, sentiment, last year's mood, the fund's level (`fund_level`: My Mutuals and Me Inc.'s unrounded price, not the market index, D410), the flow input. Builds a match's board. The bond's yardstick readouts (D160, D156) |
| sim | `earnings_year_result.gd` | **S3.** `YearResult` plus the ledgers, the index move, the sentiment used, industry figures and every row's dividend per share; since D209 the market news, and since D213 the squeeze's spike and moves, and since D220 its end, drift and cover rolls and drift moves |
| sim | `market_news_rules.gd` | **D209.** Draws the year's market news (this year's mood and move without it, D301; its chain, D347; follow-ups first, the bag), and what it hits |
| sim | `chain_rules.gd` | **D347.** Chained news: whether a line may be drawn this year (a follower once per showing of what it requires, a line held while its story is unfinished, `plays_once`), whether it is a waiting follow-up, and the bag's fewest-drawn lines with a freed start never behind. Built from the content and `NewsSelector.shown_through` (id to the last year shown); used by the market news draw and by every `NewsSelector.Pick` |
| sim | `moves_before_news.gd` | **D301.** This year's company moves, index move and mood as they stand without the market news: what the news is chosen by. Worked out on copies by `EarningsYearResolver.moves_before_news`. Since D302 it also carries the industries' moves |
| sim | `news_moves.gd` | **D302.** The industry and company moves a news line's movement conditions read, and the check (`allows`): this year's for what is shown this year (market news before its dollars), the year just played for a whisper |
| sim | `earnings_year_resolver.gd` | **S3.** The StalkleHeads year, §4 steps 1-10, ending in `YearSettlement` |
| sim | `year_settlement.gd` | **S3.** The back half both pipelines share: loans, net worth and standings, game end, closing the year (D152) |
| sim | `npc_trader_state.gd` | **S4.** One trader during a match: cash, shares held, shares short, and its worth at the posted prices |
| sim | `npc_desk.gd` | **S4.** `EarningsMarket.desk`: every trader in id order; `act()` (§4 step 13), each strategy's pick, short interest, the flagged companies, and what bankruptcy, splits and dividends do to traders (D162-D164, D169) |
| sim | `npc_desk_year.gd` | **S4.** What the desk did in a year: each trader's appetite, target and action, and the net shares traded |
| sim | `short_interest_rules.gd` | **S4.** The flag threshold and the squeeze chance (D165); since D213 the spike, the hold and how fast shorts cover |
| data | `game_mode.gd` | **S5.** `GameMode.Value`: BASE or STALKLEHEADS. Each mode's name and lobby word (D171) |
| sim | `year_pipeline.gd` | **S5.** The base class of `YearResolver` and `EarningsYearResolver`: `advance_year` and `record_trade` (D171); since D205 also `open_match` |
| sim | `match_setup.gd` | **S5.** The one place the mode is read: content, board, pipeline, forced settings, take-over refusal (D171) |
| net | `market_sync.gd` | **S6.** The StalkleHeads half of the wire: the market block of a snapshot, and a year as its draws, both as packed rows; called only by `StateSync` (D176-D178). Since D304 a year also carries the whisper sources' reputation, ten integers |
| tools | `wire_report.gd` | **S6.** Measures the snapshot, the year packet and the welcome in both modes, in bytes (D178) |
| data | `news_bands.gd` | **S8.** `NewsBands`: the named conditions news is chosen by - mood, move, regime, surprise - and whether a whisper is about a company or an industry. Enums, `ANY` first (§8.1). Since D242 a line's `moves` and a whisper's `outcomes` are sets of bands, one bit each (`bit`, `fits`) |
| data | `market_news.gd`, `industry_report.gd`, `company_news.gd`, `whisper.gd`, `npc_chatter.gd` | **S8.** One resource type per news category: an id, its conditions, its text and its `requires` (D199, D209-D212). Since D302 each also has `move_conditions` |
| data | `move_condition.gd` | **D302.** `MoveCondition`: one movement condition on a news line - whose move (a named industry or company, or the line's own subject or its industry) and the moves that satisfy it. Kept inside its line in the book |
| data | `news_book.gd` + `news/*.tres` | **S8.** A file of news lines of any category. Every `.tres` in `src/data/news/` is loaded; nine ship, one per industry plus `market.tres`, `companies.tres` and `news_inbox.tres` (where lines written on the phone page wait, D356), and their lines are written, not placeholders |
| data | `news_content.gd` | **S8.** Every news line, one sorted list per category, the traders' own chatter turned into `NpcChatter` lines. `ContentLibrary.news`, `EarningsMarket.news` |
| data | `npc_chat_line.gd`, `npc_chat_keywords.gd`, `npc_chat_book.gd` + `chat/*.tres` | **Trader chat (D240, D256).** One reply a desk trader can give, by topic, strategy and case; the words that make a message one topic; a file holding either. Every `.tres` in `src/data/chat/` is loaded; all replies are placeholders |
| data | `npc_chat_content.gd` | **C1-C2 (D256, D259).** Every chat reply and keyword list, and the check that they are fit to use. Loaded by `ContentLibrary.load_fundamentals` into `ContentLibrary.chat`, checked by its `validate()`. Its problems go into `ContentLibrary.chat_problems`, not `errors`, so they do not stop a match (D439). **Not** in `EarningsMarket` or its content key: the chat moves nothing |
| sim | `npc_chat_responder.gd` | **C1 (D256).** Works out a trader's reply to a typed message: the topic from keywords or a company's name, the case from the match, a line from a bag on its own generator. Reads the match, never changes it. Called by the session (C3, D260) |
| sim | `npc_chat_suggestions.gd` | **D263.** The messages offered in a trader's chat by `/?` or its ? button, one per topic, each checked against the shipped keywords. The chat panel lists them; choosing one fills the box |
| sim | `news_selector.gd` | **S8.** Chooses a year's news from the history (bands, the bag), and each round of whispers: the shared round (`shared_whispers_for`), each player's personal round (`personal_whispers_for`, its own generator seeded with the player's id), and what one player hears (`whispers_for(state, year, player_id)`, D245, D246). Its own seeded generators, never the match's (D200, D205). Since D244 a line whose `requires_same_year` were all drawn this year comes first for its slot |
| sim | `same_year_rules.gd` | **D244.** `SameYearRules`: which kind of news line may require which in the same year (market news, then headlines, then company news, then chatter), and the subject an "(any)" follower is drawn for. Shared by the selector, the validator and the News Flow tab |
| sim | `year_news.gd` | **S8.** One year's chosen lines with their tokens filled in, kept on `EarningsYearResult.news` |
| sim | `kept_draws.gd` | **S8.** Next year's industry swings, regimes, growth rolls and the market tide's roll (D387), drawn a year early by `EarningsYearResolver.draw_ahead` and kept on `EarningsMarket.next_draws`; in the snapshot (D205) |
| sim | `whisper_rules.gd` | **S8.** A whisper's true outcome and its five sources' odds (D205). Since D249 the outcome is next year's move: a company's change in value, worked out by the real earnings and valuation code on a copy (`company_change_percent`), or an industry's performance, in `NewsBands.Outlook` bands (`band_for`). Each rating's name: `source_name` (D252) |
| sim | `source_reputation.gd` | **W3.** Each whisper source's word now and its meter (D304): `fresh`, `after` (a round's whispers settle), `weights_by_person`, `word_of`, `moved_from`. `ENABLED` is the off switch. The host works the next table out in `EarningsYearResolver.advance_year` (`NewsSelector.reputation_after`) and it travels on `EarningsYearResult.source_reputation` |
| sim | `whisper_round.gd` | **S8.** The whispers heard at one year's end, with source, told outcome and true outcome; cached on `EarningsMarket.whisper_rounds`, and a player's personal round on `EarningsMarket.personal_whisper_rounds`, never sent (D205, D245). A personal round's `place` is where its whisper goes among the shared ones (D246) |
| ui | `widgets/chatter_line.gd` | **D442.** One line of the DESK page's chatter: a `RichTextLabel` in the `TableRich` style with every ticker its trader traded a link, `company_requested`, passed on by `SidePanel` to open the Company tab. It takes the gap a `RichTextLabel` puts under its last line off its own height, so it stands as tall as the `TableText` label it replaced, except the last line of the list, which keeps it so its underline stays clear of the panel's frame. `SidePanel` folds a desk whose traders said the same line into one entry under its role |
| ui | `widgets/news_effect_line.gd` | **D444.** One line of what the year's news did, on the Market tab and in the news panel: a `ChatterLine` in the `WhisperRich` style, colored by its direction, its company a link. The markup comes from `YearEventText`, built from the company's id. It keeps only a click on the link; one beside it goes on to the news panel, which closes. `MarketTab` and `NewsPanel` pass `company_requested` on, and the playing screen closes the panel first. `ColoredLines` is made of these |
| ui | `widgets/whisper_row.tscn` | **S8.** One whisper as shown: faint source column, words, and in the history its outcome (D206). Its words' tooltip is the plain claim, `WhisperRow.plain_claim` (D239). Its company's name in the words is a link, `company_requested`, passed on by `MarketTab` to open the Company tab (D299) |
| ui | `year_event_text.gd` | **D209.** The year's market news and squeeze as words - headline, event text, effect - for the top strip, the news panel, THIS YEAR'S NEWS and the game-over history, so they never disagree |
| tests | `fixtures/wire_match.gd` | **S6.** A seeded StalkleHeads match with scripted players, and every field of a match or a year written as lines, so two copies compare field by field |

`CompanyState` pairs with `CompanyProfile` the way `StalkState` pairs with
`StalkDefinition`, and `IndustryState` with `IndustryDefinition`: the resource is
immutable content, the `RefCounted` is what changes during a match. The `*Rules`
classes are static functions with no state, like `TradeRules` and `LoanRules`.

**Trading on margin (phase M1 of margin-trading-study.md; in every StalkleHeads match with Loans on since M4).**
`MarginRules` is one more of those: the borrowing limit, buying power, the margin
call, interest, the forced sale and being wiped out, all on two fields of
`PlayerState`, `margin_owed` and `margin_call` (D273). `owes()` adds `margin_owed`
to the loan balance, so `TradeRules.net_worth` subtracts it with no other change.
`MarginYearChange` records what a year did to one account. Everything is behind
`GameSettings.margin_enabled`, which nothing set until phase M4; since then only
`MatchSetup.apply_mode_rules` sets it, for a StalkleHeads match with Loans on, so
the base game never reaches any of it.

Since phase M2 the year runs it: `YearSettlement.process_margin`, beside
`process_loans` and behind the same kind of setting (D152), charges interest and
makes the call or the wipe-out; `EarningsYearResolver` sells for unsettled calls at
step 0 and records the sales as flow; `MatchAuthority` has `borrow_on_margin`,
`repay_margin`, and a `buy` that borrows only when the request's `allow_borrow` says
the player switched it on (D268). The year's records are `YearResult.margin_changes`,
and `YearDigest.margin_for(player_id)` gives a player their own (D270). Every player's
calls, forced sales and wipe-outs are announced to all in the year in review's MARGIN
CALLS section, worded by `MarginAnnouncementText` (`src/ui/margin_announcement_text.gd`,
presentation only) from the same records (D339).

Since phase M3 it crosses the wire. `StateSync` sends `margin_owed` and the call flag
with each player, `margin_enabled` with the settings and `margin_changes` with the
year, sales as `[stalk id, shares, price]` triples. **Each only when there is
something to say**, so the base game's snapshot and year record are the bytes they
were (a test pins it); an absent field reads back as nothing owed, no call, margin
off. Because the flag travels, a promoted host makes the same forced sale and a
rejoining player sees their own call. The requests are `request_margin_borrow`,
`request_margin_repay` and `request_buy(..., allow_borrow)`; a client sends a BUY
with the switch on as its own RPC, `_rpc_buy_on_margin`, so the base game's
`_rpc_buy` is unchanged. `why_not_buy` takes the same margin branch the authority
takes, so a client's pre-check is the host's verdict.

Since phase M4 it is on screen and in play. `MatchSetup.apply_mode_rules` turns
`margin_enabled` on, and the loans off, for a StalkleHeads match created with Loans
on (D274). `LoanPanel` has a margin mode chosen by that setting, with the **Buy on
margin** switch; the switch itself is a variable of `GameplayScreen`, reset whenever
the screen attaches to a session, and sent with each BUY as `allow_borrow`. A BUY
that would borrow asks first through a second `ConfirmPanel` with a Don't show again
box (`UserSettings.confirm_margin_buys`; Settings turns it back on). READY in a call
asks through the first one. `SidePanel` shows MARGIN OWED, BUYING POWER and EQUITY %
(MARGIN CALL in a call), and under them a REPAY line that emits `repay_requested`,
relayed by `MarketTabs` to the screen's repay errand; the bottom bar shows **MARGIN**, the year's interest and the
call; `YearDigestPanel.show_digest` takes the viewer's id and adds YOUR MARGIN ACCOUNT
for that player only. Every figure on screen is a `MarginRules` readout:
`holdings_at_call`, `interest_due` and `forced_sale_value` were added for these lines.

### One year: `EarningsYearResolver.advance_year`

**Two halves since S6 (D178).** Everything up to step 4 is the year's *draws*, made
only on the host and written into the result as inputs. Everything from steps 3 and
5 to 10 is `_settle_prices`, arithmetic on those inputs. `advance_year` is
draw-then-settle; `replay_year`, which a client runs, takes the host's draws and
settles with the same code.

```
0   if margin_enabled: each player called at the last year end -> MarginRules.apply_forced_sale
    (no draw; the sales go to market.record_trade, so they are this year's flow)
shown = NewsSelector.shown_through(state, year)   # id -> last year shown; only when a market line is in a chain or plays once (D210, D347)
year += 1; open a StalkYearChange per row; copy() every living company
market.sentiment_used = market.sentiment       # what this year is valued on

1   industry.replay(draws.industry_rolls[id], market.sentiment)   # last year's kept draws (D205)
2   company.replay_earnings(draws.regimes[id], draws.growth_rolls[id], ...)  # kept too
4   roll = rng.randi_range(1, 100)                                # the squeeze roll, every year
    end = rng.randi_range(1, 100)                                 # the squeeze's end, drift and cover
    drift = rng.randi_range(-15, 15)                              #   rolls, every year (D220)
    cover = rng.randi_range(20, 50)
    flagged = desk.flagged_companies(state)                       # short interest, as last year left it
    if template and roll <= squeeze_chance(flagged): squeezed = flagged[0], spike = spike_for(price, short %)
    result.net_shares_priced[id] = market.net_shares_traded[id]  # last year's flow
--- _end_or_hold_squeezes: draws nothing; replay_year runs it too ---
    a running squeeze ends (squeeze_moves = -premium) or holds and drifts (D220)
    before = moves_before_news(...)                               # every company priced on a copy, no news dollars (D301)
    event_bag = before.mood                                       #   replay_year works this out too
    market_news = MarketNewsRules.draw(state, shown, rng, before) # this year's mood and move; one draw if any fits
--- _settle_prices: everything below draws nothing, and replay_year runs it too ---
3,5 company.reprice(market.sentiment, performance, news amount,   # no draws; adds any squeeze premium
                    result.net_shares_priced[id])
    the squeezed company: premium = spike + whatever the year took off; price += premium
    ledger = PriceLedger.between(copy, company); row.price = company.price
6   index move = % change in the companies' total value, pre-split (bankrupt this year = worth 0; D383)
    fund_level *= (100 + move) / 100
7   mood = BULL if move > 0 else BEAR; market.sentiment = clamp(move, -20, 20)
8   bankruptcy, one pass: price <= 0 -> row bankrupt, holders wiped out (traders' too),
    company.fail() clears its valuation readouts (D176)
9   splits above 300: company.split_if_above(), holders' shares doubled; the fund (My Mutuals) too, the market index never (D410)
10  dividends: company from earnings, bond its coupon, index the mean of its constituents'
    (traders are paid on what they hold and pay on what they are short)
--- end of _settle_prices; replay_year stops here ---
YearSettlement.settle(state, result)                              # loans, margin, net worth, game end
    market.record_trade(id, -shares) for each margin wipe-out's sales # next year's flow, like the desk's
13  result.desk = desk.act(state, rng, cover roll)                # two draws per trader, id order
    market.record_trade(id, net) for each of the desk's trades    # next year's flow input
14  market.next_draws = draw_ahead(state, rng)                    # one draw per industry, two per company
```

**How the board and the market stay in step (D160).** The board is still
`GameState.stalks`, a `StalkState` per row, so `TradeRules`, `LoanRules` and
`YearSettlement` work on it unchanged. The fundamentals sit beside it in
`GameState.market`. Every time the resolver changes a company's price it copies it to
that company's row; the bankrupt flag lives on the row. A company the base game does
not ship gets a row definition built in memory from its profile.

**The flow input.** `market.net_shares_traded` is filled through
`EarningsMarket.record_trade`, and the next advance reads the companies' entries,
then clears it. Two things fill it: the NPC desk at step 13 of every advance, and
the players' trades during the trading phase that follows. Since S5 the second
arrives through `MatchAuthority`: every accepted buy and sell calls the pipeline's
`record_trade`, which in this mode is `EarningsMarket.record_trade` (D163, D171). The
balance tool records its own players' trades the same way.

**Four seams, for the balance tool only.** `draw_company_earnings`,
`valuation_performance` and `squeeze_chance_percent` are public methods that
`tools/balance/lever_year.gd` overrides to apply its levers (D150, D161, D166), and
`NpcDesk.choose_target` is one that `tools/balance/lever_desk.gd` overrides (D168).
The game never overrides them.

**The squeeze template is passed in.** `EarningsYearResolver.new(squeeze)` takes
`ContentLibrary.short_squeeze`; without it no squeeze can fire, and both rolls are
drawn anyway so the stream is the same (D165, D213). `MatchSetup.new_pipeline`
passes it (S5, D171). There is no event pool in this mode since D209: the market
news comes from `state.market.news`. `squeeze_spike` is a fifth balance seam, and
S9 added a sixth, `flow_limit_fraction` (D232).

**Whisper levers are trailing arguments, not seams** (S9, D236, D237). Whispers are
chosen by static functions, so the tool cannot override them. Instead
`NewsSelector.select_whispers` takes the count, the odds table, whether a squeeze
whisper is heard and the source weights, and `WhisperRules.distort` and
`roll_source` the odds and the weights, each defaulting to the game's constant
(`WhisperRules.ODDS`, `WhisperRules.SOURCE_WEIGHTS`). The game passes none of them.
`select_personal_whispers` takes the same trailing arguments, its count among them,
for `--personal-whispers=N` (D248). The tool's WHISPER and WHISPER2 hear the shared
round and each its own personal one, by player id, as players do.

### The NPC desk (phase S4)

The desk is `EarningsMarket.desk`, an `NpcDesk` of twenty-four `NpcTraderState`s
built from `ContentLibrary.traders`. It acts once a year, at §4 step 13, after the
settlement, on the published state, so its trading can only move the next year
(design §4). Traders are not players: they are never in `GameState.players`, never
ranked, never in the ready gate.

**How a trader decides** (`NpcDesk.target_for`, pure): each strategy reads the board
and picks one id, ties to the lowest. **How it trades:** every strategy but SHORT
sells everything except its target at the posted price, then spends
`cash * conviction * appetite / 10000` on the target, rounding down to whole shares.
SHORT keeps real short accounting: selling short adds the proceeds to its cash, its
worth subtracts what buying back would cost, it pays dividends on what it is short,
and a bankruptcy closes the short at zero in its favor (D164).

**Determinism (§5.4, D163).** Traders act in sorted id order. Each draws exactly
twice a year, appetite then pick, before deciding anything. A decision reads only
the state and those two draws.

**Short interest is not stored.** `NpcDesk.short_interest(id)` sums the traders'
short positions, which are the state. A company is flagged at 10% of its shares
outstanding (`ShortInterestRules`).

### Choosing the mode (phase S5)

A match is the base game or StalkleHeads, chosen before it starts:
`GameSettings.mode`, a `GameMode.Value`, `BASE` by default. **One class reads it**,
`src/sim/match_setup.gd`, once, when the match is built (D171):

```
title screen (Game row) -> GameSettings.mode
Main._loaded_library(mode) -> MatchSetup.load_library   base content, + fundamentals for StalkleHeads
LocalSession.build_authority
    MatchSetup.apply_mode_rules(settings)               StalkleHeads: multiple_loans_enabled on;
                                                        Loans on means margin on, loans off (D274)
    MatchSetup.new_game_state(settings, library)        the board (and the market)
    MatchSetup.new_pipeline(settings, library)          YearResolver or EarningsYearResolver
    pipeline.open_match(state, rng)                     StalkleHeads draws year 1 ahead (D205)
    MatchAuthority.new(state, pipeline, rng)
```

`HostSession.host` and the rematch go through `build_authority` too, so offline,
hosted and rematched matches are built identically. `HostSession.take_over` builds
its pipeline with `MatchSetup.new_pipeline`, and first asks
`MatchSetup.why_not_take_over`, which refuses a StalkleHeads match without its market.
Since S6 a client's copy has one, so only a snapshot from an older build is refused.

**`YearPipeline`** (`src/sim/year_pipeline.gd`) is the base class of both resolvers:
`advance_year`, `open_match` (called once by `LocalSession.build_authority` on a
fresh match; only StalkleHeads draws ahead in it, D205), and `record_trade`, which
`MatchAuthority` calls after every accepted trade. The base game's `record_trade` does nothing. That is how a player's trade
becomes flow in StalkleHeads without `MatchAuthority` knowing the mode.

**Reaching the client.** The mode travels in the snapshot's settings. A joining
client loads the base content, then `StateSync.apply_state` tops its library up with
`MatchSetup.prepare_library` once the settings say StalkleHeads, and resolves a
company the base game does not ship with `MatchSetup.board_definition`. The
market follows it in the same snapshot (next section).

**The lobby.** `SteamService` publishes `mode` (`KEY_MODE`) as `GameMode.lobby_value`,
a word, beside years, cash and loans (D88). `SteamLobbyRow.describe` puts
`GameMode.label_for_lobby_value` first, and leaves it out for a lobby that published
none.

### Reaching the client (phase S6)

Design §9.1's rule, **inputs travel, readouts are derived**, applied twice
(`src/net/market_sync.gd`, D176-D178). `StateSync` calls `MarketSync` only when a
match has a market, so the base game's wire is unchanged.

```
host                                         client
StateSync.encode_state                       StateSync.apply_state
  + "market": MarketSync.encode_market         board and players as before, then
      packed rows of the market's STATE          MarketSync.apply_market
      (no profit, multiple, fair value...)         content_key must match its own
                                                   CompanyState.derive_readouts per company

StateSync.encode_year_result(result, state)  StateSync.decode_live_year   (BEFORE the snapshot)
  - stalk_changes, - mood                      EarningsMarket.replay_state(state)   a copy
  + "inputs": the year's DRAWS                 EarningsYearResolver.replay_year(copy, result)
      and the desk's record                       -> row changes, ledgers, mood, dividends

StateSync.encode_history                     StateSync.apply_history
  every year as above                          a fresh year-0 match, replayed year by year
```

**Why the client can trust its own numbers.** Every readout comes from the same
`sim` code the host ran: `derive_readouts` mirrors `reprice`, and `replay_year`
*is* the host's year after its draws. Both are integer arithmetic and IEEE floats
with no transcendental functions (D130), so two machines on the same build compute
the same bits. `test_wire.gd` checks that over whole matches.

**Order matters on a live year.** The replay needs the market as it was before the
year, and the snapshot that comes with the year replaces it, so `ClientSession`
decodes the year first and applies the snapshot second.

**Migration** needs nothing new: the promoted host's `GameState` already holds the
whole market, including next year's kept draws (D205), and `take_over` builds the
pipeline as before. The event bags it carried until D209 are gone with the event pool.

### On screen (phase S7)

The base playing screen, with the boards swapped out (D180). Nothing below draws a
number it worked out: every figure comes from `src/sim/` (D179).

```
GameplayScreen (base game's, unchanged around the boards)
  %Boards          hidden in StalkleHeads
  %MarketSlot      MarketTabs, built the first time state.market exists
    TopRow           tab strip, then HOLDINGS / RANKINGS / DESK buttons
    ExchangeTab      CompanyRow per board row, under group CompanyRows
    MarketTab        two halves: CellRow lines and DrawnChart index line; a
                     scrolling right half with the whispers (WhisperRows,
                     VIEW HISTORY over the half), the headline, the event,
                     mood row and a narrow YearDigestPanel (D189, D206)
    IndustriesTab    CellRow table, signed TextChart, members as TradeLines,
                     the selected industry's report
    CompanyTab       pinned title line (COMPANIES < name >), then a scroll:
                     identity line with a TradeBox, CellRow earnings table,
                     LedgerWidget, its news, investors, NPC ACTIVITY (the
                     desk table) with each trader's chatter under its line.
                     BERRY BONDS and My Mutuals and Me Inc. have pages of
                     their own: the bond's rate, or the fund's price, move
                     and dividend, by year, then NPC ACTIVITY; the fund's
                     page also lists COMPANIES IN THE FUND, sortable
                     (D403, D406-D409)
    PerformanceTab   the player's own stalks: two CellRow tables (by stalk, by
                     industry), two DrawnCharts, the SUMMARY lines (D458)
    MessagesTab      two ChatPanels side by side and the player list, each
                     name a Button with a StatusDot icon, then DESK and
                     CHAT ROOMS (§5.8, D192, D281)
    MusicTab         the shared music player (§5.9, D291)
    Body (MarginContainer: every child over the same rectangle)
      PagesRow       Pages (the seven tabs above), and SideSpace (a free column
                     on EXCHANGE)
      PickerLayer    CompanyPicker in an OverlayFrame, over the Company tab
      SideLayer      SidePanel in an OverlayFrame: HOLDINGS (compact
                     HoldingRows), RANKINGS, DESK (with CHATTER) - over the tab
  NewsPanel        + YearDigestPanel in its %DigestSlot; its TitleRow moved to
                     %HeaderSlot, above a ScrollContainer that holds the
                     digest and the event, fitted to the screen (D342)
  WipeOutPanel, MarginSalePanel, ConfirmPanel
                     each holds a FittedScroll (fitted_scroll.gd): the list
                     (never the question above it) scrolls when taller than the
                     screen, and the buttons stay in view (D376)

src/sim/ MarketReadouts   every derived figure: P/E, shares, averages, breadth...
src/sim/ YearDigest       the year in review's picks
src/sim/ NewsSelector     the year's news lines (S8)
EarningsYearResult.companies_after / fund_level_after   the per-year record
MarketReadouts.market_index_levels   the index, which never splits (D410); fund_level is the fund's price
```

**What a player paid and made** (D458, rules in game-rules.md §17):

```
HoldingRecord          one stalk's figures for one player; PlayerState.records
PerformanceRules       when each is booked. Called by whatever moves stalks or
                       money: TradeRules, MarginRules, LoanRules, YearResolver,
                       EarningsYearResolver; YearSettlement closes the year last
YearResult.stalks_years   each player's gain, cost and worth that year (StalksYear)
PerformanceReadouts    everything shown, read from those; books nothing
StateSync              `records` a player, `stalks_years` a year, both optional
```

Anything new that takes stalks from a player or gives them must book it here, before
it changes the holding. `test_performance_rules.gd` fails if the totals stop adding up
to net worth.

**Where the history comes from.** `_settle_prices`, the half of the year a client
replays (D178), copies every company into `EarningsYearResult.companies_after`. So a
client's Company tab shows the same five years as the host's without anything new
on the wire; `test_stalkleheads_screen.gd` compares all four tabs line by line.

**The widgets.** `CellRow` is one line of a text table, its columns a whole number of
characters wide (D181), and since D371 it is the **table kit**: the same widget is a
table's heading line (`show_as_header`, with `set_cell_sortable`, `show_sort` and
`set_cell_span`), a plain or selected line (`show_as_row`) and a ruled, striped line
(`show_as_line`), all with the same padding, so a table is one list of widths and a
change to how tables look is made once. Three small classes go with it:
`SortMark` (`src/ui/widgets/sort_mark.gd`) places the triangle sprite on a sorted
heading; `TableSort` (`src/ui/table_sort.gd`) holds which column a table is sorted
by and what a click on a heading does to that; `ListOrder` (`src/sim/list_order.gd`,
pure) returns the order to show rows in, stable, with missing values last. A tab
keeps its rows' values, asks `TableSort.order` for the positions and lays its lines
out in them; the sort never leaves the node. `CompanyRow` is a board row, an industry header or the column
headings, in one scene so the three line up. `ChartWidget` shows a `TextChart`
string (the industry chart, its bars a fixed width, as many of the latest years as
fit its width, D218); `DrawnChart` draws line, candle and bar charts, placed
by the pure `ChartGeometry` (D188: the index line and the Company tab's charts;
the Company tab's write their axes as text characters, D338);
`LedgerWidget` the price ledger, `YearDigestPanel` the year in review. Each
emits signals with ids and knows nothing of the tab holding it.

**Row hover** (D424-D427). A row that takes a click lights while the mouse is on
it, and its cursor stays the plain one; the pointing hand is for underlined links
(`CellRow.set_cell_link`) only. The lit look is a Theme type variation with the
rest style's padding, so nothing moves: `TableLineHover`, `TableRowHover`,
`CardHover`, `HeaderCardHover` and `PanelHover`, all filled with the selected
line's band. `CellRow.HOVER_LOOKS` and `CompanyRow.HOVER_LOOKS` say which rest
style takes which hover style; an Exchange company row lights whole, but only
while the mouse is on its SYM or NAME. `MusicTrackRow` draws its own line, so it
draws the hover style itself. A selected line and a bankrupt company's red row do
not light. `tests/unit/test_row_hover.gd` covers it.

**Trading** goes through the base game's handlers: `MarketTabs.buy_requested` is
connected to the same `_on_buy_requested` as a base `StalkRow`. Every company shown
on its own has a `TradeBox` (quantity, BUY, SELL): a board row, an industry's member
line (`TradeLine`, a `CellRow` and a box) and the Company tab. A holding is the base
game's `HoldingRow` script on the side panel's own scene (`SideHoldingRow`,
`side_holding_row.tscn`, D371), sell only (D184); the rankings are `RankingRow` the
same way (`SideRankingRow`). The base game's own scenes are not touched. Each refresh
`MarketTabs` builds one `TradeContext` from the screen's two checks
(`set_trade_checks`, the session's `why_not_buy`/`why_not_sell`), and every box is
prepared and checked through it (D183).

**The side panel's width is fixed** (D371): 27 characters, every table in it adding
up to that and every cell clipping, with figures shortened by
`Palette.short_number` and `short_money` when they do not fit. `MarketTabs` holds
the Exchange's right margin to the panel's frame (`_match_side_width`). **The
bars** of both games are set to three shared widths by
`GameplayScreen._mirror_bars`, run once from `setup` (D381); three
`PanelContainer` wrappers in the bottom bar (`LoanFrame`, `MessagesFrame`,
`ReadyFrame`, theme variation `Unframed` in the scene) take the widths and the
ordinary frame.

**The side panel** is open on EXCHANGE always and on the other tabs only when one
of its buttons is pressed; changing tab closes it (D183). Elsewhere it lies over the
tab; on EXCHANGE the board leaves it a column (D184). The board's column and the
row of its three buttons both take the framed panel's width (`_set_side_open`), so
the buttons line up with its edges (D340). Holdings follow
`ExchangeTab.board_order()`. The Company tab's arrows and its list of companies
follow `state.stalks`, the match's own order.

**Definitions** of financial terms, used as tooltips, are constants in
`src/ui/term_tips.gd`, so a definition is written once. `TermTips.fit` wraps any
tooltip to `MAX_CHARS`; `CellRow.set_cell_tooltip` calls it, so every table cell's
tooltip is wrapped without the caller remembering (D184).
`CellRow.set_cell_tooltip_when_clipped` gives a cell its whole text as a tooltip
only while the text is cut off, and `CellRow.set_cell_link` makes a cell an
underlined link that emits `cell_pressed`: the year in review's companies use
both (D345).

**Dividers** between sections and between the items of a list are two theme type
variations, `SectionRule` and `MinorRule`; a rule built in code comes from
`src/ui/dividers.gd` (`Dividers.major()`, `Dividers.minor()`), so no tab sets a
color of its own (D254). The Industries tab is a `VBoxContainer` whose news column
alone is a `ScrollContainer`.

**The look lock** (D390, D402, D404). `tests/unit/test_look_lock.gd` opens every
StalkleHeads tab, each side panel page, the NEWS panel and the base game's board
on the real playing screen, writes down each control's Theme style, place and
size (and, for headings and buttons, their words and color), and compares that
with the record in `tests/fixtures/look_lock.txt`. It reads two matches and keeps
only what both give, and reads its own fixed copy of the news, companies and
traders (`tests/fixtures/fixed_content/`), so writing content does not fail
it. A deliberate change to the look rewrites the record, as the test's header
says. See [testing.md](testing.md) and `CLAUDE.md`, "Before touching any UI".

**Collapse and sort** are held in `ExchangeTab` only (D182): the viewer's, not the
match's.

### The news (phase S8)

```
src/data/news/*.tres ──┐                 (NewsBook files, words only)
src/data/traders/*.tres ┤ chatter_* fields
                        ▼
ContentLibrary.load_fundamentals → NewsContent.build → validate()
                        │
EarningsMarket.news ────┘
                        │   a screen asks
NewsSelector.news_for(state, year)
   ├─ earlier years first (their draws are this year's bag counts)
   ├─ rng seeded from the year's own draws (D200)
   ├─ headline per industry, company news, chatter per trader
   ├─ ReportWriter: EARNINGS per company, INDUSTRY REPORT per industry
   └─ YearNews, kept on EarningsYearResult.news

NewsSelector.whispers_for(state, year)          heard at year's end, about year + 1
   ├─ that year's draws: its record if played, else market.next_draws
   ├─ rng seeded from those draws; two subjects, true outcome, a source,
   │  the outcome it tells, a line for that outcome
   └─ WhisperRound, cached on EarningsMarket.whisper_rounds
                        │
MarketTab / IndustriesTab / CompanyTab / SidePanel
```

**Next year, drawn early (D205).** `EarningsYearResolver` no longer draws a year's
industry swings and earnings in that year. It uses the ones it drew at the end of
the year before (step 14, `draw_ahead`; for year 1, `open_match` from
`LocalSession.build_authority`), kept on `EarningsMarket.next_draws`, which the
snapshot carries. That is the one change to state and the wire the news made: it is
what lets a whisper foretell next year honestly, and it changes no odds.

**A readout, not state.** Apart from that, the selector reads only the year records every peer
already holds - mood, index move, industry performance, each company as the year
left it (`companies_after`), the regimes, the flagged short interest, what the desk
did - and the content. It writes nothing back to the market and sends nothing, so
the wire, the snapshot and the match's random stream are exactly what S6 left
(D200). A client works out the host's news; `test_news.gd` checks that, a rejoiner
and a promoted host over thirty years.

**Adding content is adding lines**, to an existing book or a new `.tres` in the
folder. [development.md](development.md) "Writing StalkleHeads news" is the
step-by-step; [game-rules.md](game-rules.md) §5.1 is what each condition means.

### The News Flow Chart (an editor tool, D223)

`addons/news_flow_chart/` is a Godot editor tool for writing the news above as
chains. It is not part of the game: nothing in `src/` depends on it, it depends
on `src/data`, and it is left out of exported builds. Its `core/` is pure logic
on `NewsBook` objects:

```
NewsBookEditor.load_books(news dir) -> books by path
   |- NewsGraph         arrows from requires, chains, roots, would_loop
   |- NewsIdMaker       the id of a new item, never a taken or retired one
   |- NewsBookRouter    which book a new item goes in
   |- add / set_field / link / unlink / delete -> save_changed, save_retired_ids
   |- snapshot / restore   every book and item as it is, for undo (D230)
   |- NewsChainNames    src/data/news_chains.cfg: names only, never links
   `- NewsFieldChoices  what each dropdown lists, from ContentLibrary
```

The one change it made to the game's own code is the validator's: a `requires`
loop of any length (`NewsContent.requires_loops`) and a retired id
(`ContentLibrary.retired_news_ids`) are errors.
[news-flow-chart.md](news-flow-chart.md) is the design and the plan.

**The News Flow tab (Phases 2 and 3, D224, D225)** shows the chains and edits
them:

```
plugin.gd (EditorPlugin, main screen "News Flow")
   |  Ctrl+S / Save All -> NewsChart.save; asks before closing with unsaved news
   `- ui/news_chart.tscn  NewsChart: reload_from_project on every opening
        |- toolbar: + New news item, Arrange, Rename chain, Save, status line
        |- Filter strip (NewsFilter, D241) -> narrows both lists;
        |     Show all on chart puts every listed item on the chart
        |- chain list, news item list + search   (NewsGraph, NewsChainNames)
        |- NewsChartCanvas (a GraphEdit): one NewsItemBox per item shown,
        |     an arrow per requires; arrow_drawn -> link, a selected arrow
        |     + Delete -> unlink; right-click -> a new item there
        |- NewsLayout: Arrange, top to bottom as a tree; a free spot for a new box
        |- NewsDetailsPanel: every field as a control; says what changed
        |     through signals; dropdowns from NewsFieldChoices
        |- every change -> NewsBookEditor (in memory) -> Save writes the books
        `- Problems strip   <- NewsProblems.run_check (on opening and after Save)
                                 `- headless Godot: check/write_news_problems.gd
                                      runs ContentLibrary.load_fundamentals
```

Inside the editor the news items are **placeholders**: their scripts are not
`@tool` scripts, so their fields can be read but their methods cannot run. The
tab therefore never calls a method on an item, and the validator, which does,
runs in a headless process of its own and hands back its news errors through a
file under `user://`. The dropdowns' companies, industries and traders are read
from their files by `NewsFieldChoices.library_from_files`, for the same reason.
`NewsChart.show_content` takes a `NewsBookEditor` directly, which is what the
scene-tree tests drive, with books under `user://`.

Chains read top to bottom (D226, D227), but `GraphNode` only has connection
dots on its left and right. So `NewsItemBox` draws its own dots at its top and
bottom middle instead, and `NewsChartCanvas` tells `GraphEdit` that is where the
mouse can press (`_is_in_input_hotzone`, `_is_in_output_hotzone`).
`_get_connection_line` draws each finished arrow from the bottom middle of one
box to the top middle of the other, finding the two boxes from the side-dot
positions Godot still hands it. The box pressed first is the one required,
whichever dot it was: the canvas notes where each drag started and reports
every drawn arrow as `arrow_drawn(from, to)`. A clicked arrow is selected, and
Delete reports it as `arrow_delete_requested`.

**Phase 4 (D230)** adds deleting, undo and the Inspector:

```
plugin.gd
   |- NewsChart.record_edit = _record_edit -> EditorUndoRedoManager (global
   |     history): do = apply_snapshot(after), undo = apply_snapshot(before)
   `- add_inspector_plugin(editor/id_dropdown_inspector.gd)
        `- a news item in the Inspector: dropdowns from NewsFieldChoices,
              requires as ids with Remove and an add dropdown

NewsChart
   |- every edit: _snapshot() before, the edit, _record(name, before)
   |     -> record_edit when the plugin set it, else NewsEditHistory (tests)
   |- right-click a box (NewsItemBox.menu_requested) -> its menu (D231):
   |     Delete resource -> delete_item: NewsDeleteConfirm always asks
   |     Remove from tree -> remove_from_tree: NewsBookEditor.detach and the
   |        box off the chart; NewsDeleteConfirm asks when it has arrows
   |- the Delete key (canvas boxes_delete_requested) -> remove_from_tree
   `- Save also writes the retired ids when a delete changed them
```

A snapshot is a plain `Dictionary`: each book's lists (the item objects
themselves), each item's stored fields, the retired ids, the chain names, and
the boxes on the chart with their places. `NewsBookEditor.restore` sets the
lists and fields back through `set`, which placeholders allow, so undo needs
no inverse written for each kind of edit. The editor's own history holds the
two snapshots of each edit as the arguments of its do and undo calls.

### The rules that hold it together

- **Draw counts are fixed** (D131): an industry is one draw, earnings season two,
  valuation and pricing none. So the random stream never depends on what happened,
  which multiplayer and the golden-history style of test both need.
- **Two truncations per company** (D130, D138): `PriceIdentity.price_of` and
  `DividendRules.dividend_tenths` (`dividend_per_share` until D385). Revenue, profit, margin, EPS, the multiple,
  fair value, event carry and flow are all floats. The index adds two of its own, its
  posted price `int(fund_level)` and its averaged dividend (D157).
- **The ledger balances by construction** (D133), and a test checks it over forty
  seeded 30-year runs of all eighteen companies.

### The balance tool (phases S2 and S3)

The balance tool plays many seeded StalkleHeads matches and prints how each player
strategy did (design §2.6, §12.1). It is a tool, not game code: everything is in
`tools/`, and nothing in `src/` refers to it.

| File | What it is |
|---|---|
| `tools/balance_report.gd` | The command-line entry point: reads arguments, runs the matches, prints the table |
| `tools/balance/balance_match.gd` | One match: a real `GameState` from `EarningsMarket.new_game_state`, the ten strategies as real `PlayerState`s (FOLLOW copies the desk's richest trader since S4), their trading, the flow mode, net worth at the end |
| `tools/balance/lever_year.gd` | `EarningsYearResolver` with the sweep's levers applied through its seams: `draw_company_earnings`, `valuation_performance`, `squeeze_chance_percent`, `squeeze_spike`, `flow_limit_fraction` (D161, D232) |
| `tools/balance/levers.gd` | Balance overrides for a sweep (premium, GROWTH stay chance, aging; since S4 the squeeze on or off, its chance and its size, and the SHORT traders' target; since S9 the income slope, the flow clamp and its long-match scale, the flag threshold, and the whisper count, odds, squeeze whisper and source weights), applied without touching `src/sim/` (D150, D166, D168, D232, D236, D237) |
| `tools/balance/lever_desk.gd` | `NpcDesk` with the SHORT-target lever applied through its one seam, `choose_target`: the old slowest-grower rule, since the game's desk bets against the highest P/E (D168, D169); since S9 also the flag threshold, through `flagged_companies` (D232) |
| `tests/unit/test_balance_smoke.gd` | 30 fixed-seed matches with loose bands, in the GUT suite |

S2 drove the year with a stand-in, `tools/balance/stand_in_year.gd` (D144). S3 deleted
it: the tool now plays the game's own year, so dividends, splits, bankruptcies, the
index, the derived mood and the event pool are all the pipeline's (D161).

**Two random streams** (D145): the market, the desk included, draws from a generator
seeded with the match seed, and only the RANDOM strategy draws from a second one. So
which strategies run never changes the market they run on, unless their own trades
feed the flow term (`--flow=all`, the default since S4), which is the game's rule.

**What it leaves out:** loans, and Mutuals as something a player strategy buys (the
INDEXER traders do buy it).

### The content coverage page (D346)

Which StalkleHeads lines are written and which are still to write, as a page. It
is a tool beside the game, like the balance tool: everything is in `tools/`, and
nothing in `src/` refers to it. It reads the content through
`ContentLibrary` and only reads it.

| File | What it is |
|---|---|
| `tools/content_coverage.gd` | The command-line entry point: loads the content, writes `content_coverage.html`, prints the totals |
| `tools/content_coverage/content_coverage.gd` | `ContentCoverage`: decides every slot from the lines. Pure: no nodes, no file access |
| `tools/content_coverage/coverage_page.gd` | `CoveragePage`: reads `requirements.cfg`, turns the result into the page's data, puts it into the template |
| `tools/content_coverage/page_template.html` | The page: layout, styling and its script. The data goes in at its marker |
| `tools/content_coverage/requirements.cfg` | Which rows count toward the totals |
| `addons/news_flow_chart/core/news_coverage_report.gd` | `NewsCoverageReport`: the News Flow tab's **Update report** button. Starts `tools/content_coverage.gd` in a headless Godot process of its own, as the Problems check does (D348) |

### The remote news editor (D356, D357, D358)

A phone page that writes news lines for coverage cells, and the desk traders'
chat replies (D441, straight into `src/data/chat/`), and the GitHub
workflow behind it. Like the coverage page it is a tool beside the game:
nothing in `src/` refers to it. Its one mark on the content is a book of its
own, `src/data/news/news_inbox.tres`, where its new lines wait until **File
away inbox** in the News Flow tab moves them.

How a save flows:

1. The page (`tools/news_inbox/web/index.html`, on GitHub Pages) reads
   `coverage.json` from the `news-data` branch and keeps saved lines in the
   browser.
2. **Send all** starts `.github/workflows/news-inbox.yml` with the batch as
   JSON.
3. The **check** job, with no write access and no token in its checkout,
   runs `check_batch.sh`: for each line, `apply_request.gd` (build and write)
   then `verify_request.gd` (check, in a fresh process). It keeps the lines
   that pass and hands on a patch, not a commit (D358). It looks only at the
   news and chat books: other files that differ from `main`, such as those
   Godot's import makes, are ignored (D460).
4. The **commit** job runs no Godot. `commit_batch.sh` checks the patch again
   as text (news books only, no section but a news block, made on the `main`
   it is going onto), then commits and pushes it.
5. The **publish** job's `publish_data.sh` puts the batch's result and a
   fresh `coverage.json` on `news-data`. A push to `main` that touches the
   content runs this job too. `coverage.json` carries the coverage report's
   sums (`kinds`, `chat`, `chained`), which the page's Coverage tab shows
   (D366); the report is not published as a page of its own.
6. On the PC, `pull.ps1` checks the workflow's commits the same way, then
   brings them in while no Godot has this project open.
   `tools/open_project.ps1`, the launcher, runs it and then opens the editor.

| File | What it is |
|---|---|
| `tools/news_inbox/news_inbox.gd` | `NewsInbox`: the inbox book's path, the `p` id marker, the longest text accepted |
| `tools/news_inbox/slot_templates.gd` | `SlotTemplates`: for one coverage cell, the new line that fills it, with every field but the words. The inverse of `ContentCoverage`'s rules. Pure |
| `tools/news_inbox/news_request.gd` | `NewsRequest`: one request from the page, parsed and checked; sets only the owner's fields. Pure |
| `tools/news_inbox/chat_request.gd` | `ChatRequest`: the same for a desk trader's chat reply from the Chat tab; sets only the words (D441). Pure |
| `tools/news_inbox/chat_help.gd` | `ChatHelp`: what each kind of chat reply is for, when it is said, an example and its slots (D441). Prose following `NpcDesk.target_for` and `NpcChatResponder`: read it again when they change. Pure |
| `tools/news_inbox/chat_page_data.gd` | `ChatPageData`: the Chat tab's part of `coverage.json` (D441) |
| `tools/news_inbox/news_book_text_writer.gd` | `NewsBookTextWriter`: adds a line to, or changes fields in, a book's `.tres` text, laid out as the editor writes it. Pure: text in, text out |
| `tools/news_inbox/news_snapshot.gd` | `NewsSnapshot`: every news line as text, so the check can say a line changed |
| `tools/news_inbox/news_inbox_result.gd` | `NewsInboxResult`: one line's result file |
| `tools/news_inbox/apply_request.gd`, `verify_request.gd` | The two headless steps for one line |
| `tools/news_inbox/export_page_data.gd` | Writes `coverage.json`: the grid, each cell's fixed fields and tokens, the placeholders and inbox lines |
| `tools/news_inbox/check_batch.sh`, `commit_batch.sh`, `publish_data.sh` | The workflow's three jobs (bash, GitHub's Linux machine only) |
| `tools/news_inbox/run_page.sh` | Shared by the first two: puts the reason a line was not saved on the run's page (D460) |
| `tools/news_inbox/test_check_batch.sh`, `.github/workflows/news-tools-test.yml` | Tests of those scripts with a stand-in for Godot, run on GitHub when they change (D460) |
| `tools/news_inbox/web/index.html`, `app.js`, `app.css` | The page. Script and styles are files of their own so its Content Security Policy can refuse any inline script (D358) |
| `tools/news_inbox/pull.ps1` | The PC's pull, refusing while Godot has this project open or when a workflow commit holds anything but news |
| `tools/news_inbox/godot_processes.ps1` | Which running Godot has this project open, read from each process's command line (D362) |
| `tools/open_project.ps1`, `open_project.cmd` | The launcher: `pull.ps1`, then the editor on this folder. Where Godot is lives in the gitignored `tools/godot_path.local.txt` (D362) |
| `.github/workflows/news-inbox.yml`, `news-page.yml` | The save workflow, and the one that publishes the page; the coverage report is the page's Coverage tab (D366) |
| `addons/news_flow_chart/core/news_book_editor.gd` | `file_away_inbox`, behind the News Flow tab's **File away inbox** button |

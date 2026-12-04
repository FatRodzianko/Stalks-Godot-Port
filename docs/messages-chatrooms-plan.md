# MESSAGES: a top bar per chat, and chat rooms (plan)

**Status (updated 2026-12-04): built.**

- **Built:** part 1, the top bar: T1 (D275), the message box (D276), T2 Steam
  portraits (D277), T3 the traders' robot (D278), 2026-11-30. Part 2, chat
  rooms: R1 (D279) 2026-11-30, R2 (D280) and R3 (D281, revised in D282 and
  D283) 2026-12-01. Block and Unblock in the right-click menu (D284, D285).
  Manual sections AV to BA passed.
- **Open:** nothing. Every question in §5 is answered; the last answers are
  D286.
- **Not planned:** R4 (admins chosen by hand, desk traders in rooms), D286.

Written 2026-11-30 for the owner to approve before any code changes; §1 to §3
describe the game as it was then, with corrections where the build differed.
Decision numbers run D275 to D286.

Read first, if you are new: `docs/architecture.md` §5.8 (private messages), and
decisions D192 (the relay), D193 (what a message may contain), D195 (ALL
PLAYERS), D196 (blocking), D197 (host migration keeps the book) and D260 to D263
(desk trader chat).

---

## Contents

1. [How MESSAGES works today](#1-how-messages-works-today)
2. [Part 1: a top bar for each chat](#2-part-1-a-top-bar-for-each-chat)
3. [Part 2: chat rooms](#3-part-2-chat-rooms)
4. [Build plan](#4-build-plan)
5. [Open questions for the owner](#5-open-questions-for-the-owner)
6. [Mockups](#6-mockups)

---

## 1. How MESSAGES works today

As of 2026-11-30, before the build. Since then the header is the bar (part 1),
`_rpc_message`'s third argument is `chat_id: String`, not `in_room` (R2), and
BLOCK? reads BLOCK (D285).

**Messages are not part of the game.** They are never in `GameState`, never use
the seeded random stream and never travel in a snapshot (D192). The host is a
relay and nothing more.

| Piece | File | Job |
|---|---|---|
| `MessagesTab` | `src/ui/screens/stalkleheads/messages_tab.gd` | The tab: two `ChatPanel`s side by side and the list on the right (ALL PLAYERS, every player, then a DESK heading and the 24 desk traders). Decides which chats are open; a third replaces the one used less recently. |
| `ChatPanel` | `src/ui/widgets/chat_panel.gd` | One chat. Today's header is a `Label` (`%Title`, "Chat with Ann") with BLOCK? at its right. Lines are plain `Label`s (D193), a typing line for traders, the `/?` suggestions, the send box. |
| `MessageBook` | `src/net/message_book.gd` | This machine's conversations, keyed by the other party's id (a player, `*all` for the room, a trader id, or your own id for notes). Unread counts, blocks, "trader is typing". In memory only. |
| `MessageRules` | `src/net/message_rules.gd` | `clean` (printable ASCII only, 200 characters), `why_not_relay`, the limits (5 sends / 10 s on your machine, 8 relays / 10 s per sender on the host). |
| `MessageLimiter` | `src/net/message_limiter.gd` | A sliding-window rate limit. |
| `GameSession.send_message` | `src/net/game_session.gd` | Cleans, checks, records in the book, then `_deliver_message`. A message to a desk trader never leaves the machine: `NpcChatResponder` answers it locally after a typing pause (D260, D262). |
| `HostSession._route_message` | `src/net/host_session.gd` | Takes the sender from the peer id, checks, cleans again, rate-limits, and sends one `rpc_id` per recipient. ALL PLAYERS goes one `rpc_id` per present peer except the sender (D195). |
| RPCs | `src/net/networked_session.gd` | `_rpc_send_message(recipient_id, text)` client to host; `_rpc_message(sender_id, text, in_room)` host to client. |

**Known limits, already accepted:** a rejoining player starts with an empty book;
a host migration hands each machine its own book (D197); a rematch clears it.

**What already exists for part 1:**

- **The ticker scroller** is `MarqueeLabel` (`src/ui/widgets/marquee_label.gd`),
  used for stalk names on the board. Hover scrolls a too-long text one character
  at a time, pauses 1 s at the start and 2 s at the end, and passes clicks
  through. The bar reuses it as it is; no second scroller.
- **Steam avatars** are already fetched for the lobby:
  `SteamService.request_avatar(steam_id)` asks Steam, and
  `SteamService.avatar_ready(steam_id, texture)` answers later (Steam downloads
  portraits asynchronously). `LobbyScreen` keeps a cache keyed by Steam id and
  hands each arriving texture to every `LobbyRow`, which shows it in a 16 x 16
  `TextureRect`. Steam's small portrait (`AVATAR_SIZE = 1`) is 32 x 32, drawn at
  half size.
- **Every player's Steam id is already synced:** `PlayerState.steam_id`
  (`state_sync.gd`). It is 0 for anybody not on Steam: every local export, every
  ENet game, every test.

---

## 2. Part 1: a top bar for each chat

### 2.1 What it looks like

Taken from the owner's mockup (`owner-proposed-messages-top-bar.webp`):

```
[avatar] Name                                [BLOCK?]
```

- **The avatar is 16 x 16 game pixels**, the same as a lobby row's (the owner's
  instruction, 2026-11-30), inside a 1 px bright green frame (`AvatarFrame`,
  2.4), so 18 x 18 in all. **The bar is that tall**: two pixels more than a line
  of text, so the chat loses almost nothing.
- **The name** is a `MarqueeLabel` in the `SubHeading` style, filling the space
  between the avatar and the buttons.
- **What sits after the name** depends on the chat:

| Chat | Avatar | Name | After the name |
|---|---|---|---|
| Another player | Their Steam avatar (or the fallback, 2.3) | Their name | `(blocked)` / `(away)` in `Faint` when true; BLOCK? / UNBLOCK |
| Desk trader | Robot (2.4) | "B. Contrarian" | The desk role, `Faint` ("Contrarian"); no BLOCK? |
| Your notes | Your own avatar | "Notes - only you see these" (today's words) | nothing |
| ALL PLAYERS | none: the square is left empty | "All players" (today's "Chat with all players", shortened) | nothing |
| A room (part 2) | The member count in the square | The room's name | "N members", `Faint`; MEMBERS button |

"Chat with" is dropped: with a face beside the name it says nothing.

### 2.2 Long names

**A player's name never needs cutting.** The host trims names to 16 characters
(`HostSession.MAX_NAME_LENGTH`), and a split pane holds about 30 characters
after the avatar and BLOCK?. So the marquee is there for **room names** (up to
24 characters, plus a count and a MEMBERS button, which does overflow: mockup 05)
and as a safety net if the pane ever narrows.

The behaviour is exactly the board's: cut at the edge, scroll to the end on
mouse-over, hold, jump back. Clicks pass through.

### 2.3 Human players: Steam avatars, and a local build

**Fetching:** the avatar cache moves out of `LobbyScreen` into a small shared
`AvatarCache` (`src/ui/avatar_cache.gd`, `RefCounted`), owned by `Main` next to
the `SteamService` it already holds. It has one method, `texture_for(steam_id)`,
which returns the cached texture or null and asks Steam if it has not yet, and one
signal, `avatar_arrived(steam_id)`. The lobby and the MESSAGES tab both use it, so
a portrait fetched in the lobby is already there when the match starts. `Main`
hands it to `GameplayScreen`, which hands it to `MarketTabs` and the tab, the
same path the message book takes.

**Without Steam** (local export, ENet, tests): `steam_id` is 0, there is nothing
to fetch, and the square shows **the first letter of the name** on the `Card`
background (mockup 04). The same square stands in while a Steam portrait is
still downloading, and for an account with no portrait, so the bar never changes
width when the picture arrives. A blank square is the alternative (question Q2).

### 2.4 Bots: two options

| | A. ASCII `[o_o]` | B. The owner's sprite, recolored |
|---|---|---|
| Looks like | Five characters of the font, in the theme green (mockup 03, left) | The owner's robot from another of their games, shrunk to 16 x 16 and recolored to the theme's dark greens (mockup 03, right; 11 is it enlarged 8x) |
| Width | 5 characters, about 30 px: wider than a portrait, so trader names start further right than player names | 16 px, the same as a portrait |
| Fits beside Steam photos | Reads as text, not a picture | Reads as a picture |
| Asset work | None | One 16 x 16 PNG, drawn by the owner |
| At 16 px | Crisp, it is the font | **Loses its face.** The source is 25 x 25 with very little contrast between face and body; shrunk to 16 the eyes and mouth blur into one tone (mockup 11) |

**Decided by the owner (2026-11-30): B, redrawn by the owner, the third
version (`Bot-icon_alt2.png`).** The shrunk and recolored original looked bad at
16 px, in both the bright and the dark greens (mockups 03 and 11). The owner then
drew three 16 x 16 versions in the theme's colors (`src/ui/palette.gd`; the
Aseprite palette is `assets/palettes/stalks_theme.gpl`) and chose the third after
seeing all three in the bar (mockups 17 to 22). It goes into the repo as
`assets/sprites/bot_avatar.png` and is used as drawn: **no conversion script**,
since nothing is converted. `docs/decisions.md` records that the icon is the
owner's own work, first made for another of their games.

**Every avatar has a 1 px bright green border** (the owner's request,
2026-11-30): `Palette.ACCENT` around the 16 x 16 picture, making the square
18 x 18. It is a theme type variation (`AvatarFrame`, a `PanelContainer` style
with a 1 px `ACCENT` border and 1 px content margin), not a per-node override.
The bar grows by those 2 px. Without the frame the dark icon disappeared into the
panel.

### 2.5 What the bar replaces in code

`ChatPanel`'s `Header` gets an `Avatar` slot and a `MarqueeLabel` in place of the
`Title` label. `show_chat` takes a small `ChatHeading` value (name, after-name
text, avatar kind, Steam id) built by `MessagesTab`, instead of a title string.
The tests that read `title_text()` keep working through it.

---

## 3. Part 2: chat rooms

### 3.1 What a room is

A named chat with a chosen set of players: more than two people, less than
everybody. Like ALL PLAYERS it is **a recipient, not a new channel** (D195): a
message to a room goes through the same `_rpc_send_message`, the same cleaning
and the same rate limits.

- **Room ids** are host-made: `#r1`, `#r2`, ... A `#` can never begin a player
  id (`p0` to `p9`), the room (`*all`) or a trader id, and they fit the existing
  8-character id limit.
- **Unlike ALL PLAYERS, a room has state:** a name, a creator and a member list.
  Somebody has to hold it, and in a host-authoritative game that is the host.

### 3.2 The flow (the owner's)

1. **Right-click** a name in the list on the right (or the list's empty space).
2. A small menu: **Open Chat**, **Create Chat Room** (mockup 07). Right-clicking a
   room instead offers **Members...** and **Leave Room**.
3. **Create Chat Room** opens a panel over the chats (mockup 08): a name box (up
   to 24 characters) and a tick box for every other player, away players
   included. The player right-clicked is already ticked. CREATE and CANCEL.
4. **CREATE** asks the host. The room appears in everybody's list under a
   **CHAT ROOMS** heading (the owner's words, Q7), between ALL PLAYERS and the players (mockup 09), and opens
   in a pane for its creator.

The menu and the panel are built as widgets (like `ConfirmPanel`, D40), not as
Godot `PopupMenu` / dialog windows, so they stay inside the 640 x 360 picture
and take the shared theme.

**Invite and kick** (mockup 10): the room's bar has a **MEMBERS** button. It opens
a panel listing the members (KICK beside each, for whoever may kick), the players
not in the room (INVITE beside each), and LEAVE ROOM.

**Joining:** an invited player is **in the room at once**, with no
accept/decline step. They see it appear with its dot lit, and can leave. That is
the simplest version, and the owner chose it (Q6).

**What the room says when its members change**, as a line in `Faint`, written
by the host's event and not by any player, so nothing can be forged: "Ann
created the room.", "Ann invited Bob.", "Bob has joined.", "Bob left.", "Ann
removed Bob.". The owner kept them and chose "invited" and "has joined" (Q10):
an invite is two lines, the invite and the join. Players in the room from the
start get only "has joined." after "created the room.", so a room made with
nine players is not eighteen lines of invites.

### 3.3 Permissions: options

| | Who invites | Who kicks | Extra UI | Notes |
|---|---|---|---|---|
| **1. Creator only** | creator | creator | none | The owner's suggestion. If the creator leaves, the room passes to the member who joined earliest. |
| **2. Anyone invites, creator kicks** | any member | creator | none | Friendlier for a room of friends; one flag different from 1. |
| **3. Creator plus admins** | creator and admins | creator and admins; an admin cannot kick the creator | MAKE ADMIN / REMOVE ADMIN per member, an "(admin)" mark | More state to sync and test, more for players to learn. Mostly matters in groups larger than ten players can make. |

**Recommendation: 1.** At most ten players are in a match, so a room has at most
ten members, and a creator kicking is enough to keep one in order. Admins can be
added later without changing anything in 1: the member list gains a flag. **The
owner chose 1** (Q5, D279).

### 3.4 How rooms travel (host-authoritative)

**The host holds the rooms.** A new pure class, `ChatRooms`
(`src/net/chat_rooms.gd`, `RefCounted`, no nodes), lives on `HostSession`. Every
change is a request from a client, checked on the host, as every economy action
is:

| Request, client to host | Checked on the host |
|---|---|
| `_rpc_create_room(name, invitees)` | name cleaned (`MessageRules.clean`) and 1 to 24 characters; each invitee is a player in the match and not the sender; the room limits (3.7); the room-change rate limit |
| `_rpc_invite_to_room(room_id, player_id)` | the room exists; the sender may invite (3.3); the player exists and is not a member |
| `_rpc_kick_from_room(room_id, player_id)` | the sender may kick; the target is a member and not the sender |
| `_rpc_leave_room(room_id)` | the sender is a member |

As with messages, a request carries no sender: the host takes it from the peer
id (D45). Every `any_peer` RPC checks `multiplayer.is_server()` first.

| Push, host to client | Sent to |
|---|---|
| `_rpc_room(room_id, name, creator_id, members)` | every member, each time anything about the room changes. The whole room each time: it is at most ten ids, and a whole copy cannot drift. |
| `_rpc_room_gone(room_id)` | a player who left or was removed |
| `_rpc_room_event(room_id, kind, actor_id, target_id, unread)` | every member, for the faint "Ann invited Bob." lines |

**Messages to a room** use the existing `_rpc_send_message(room_id, text)`.
`MessageRules.why_not_relay` learns one more case: a `#` recipient must be a room
the sender is in. The host relays one `rpc_id` per present member except the
sender, exactly as `_route_to_room` does for ALL PLAYERS. `_rpc_message`'s
`in_room: bool` becomes `chat_id: String` (empty for a private message, `*all`,
or a room id), so the receiver files the line under the right chat.

**Players who are not members never hear of the room:** not its name, not who is
in it. Only members are sent anything.

**Each machine keeps a copy of its own rooms** next to its conversations, in the
`MessageBook` (a `Room` record per room id), so a host migration hands it over
with the book, as D197 does for conversations.

### 3.5 Disconnects, rejoins and host migration

| Event | What happens |
|---|---|
| A member drops (away) | Stays a member, listed with "(away)". Misses what is said while gone: the same known limit as private messages and ALL PLAYERS (D192). |
| They come back (REJOIN GAME) | The host pushes them every room they are in. The rooms reappear with no history, as their private chats do today (a rejoin starts an empty book). |
| The creator drops | Keeps the room and their powers. Nobody can kick until they are back; anyone can still leave. |
| The creator leaves the room | The member who joined earliest becomes creator; a faint line says so. |
| The last member leaves | The host forgets the room. |
| **The host leaves (migration)** | The departed host's `ChatRooms` is gone. **Each member still has their copy**, so on joining the new host **each room's creator re-registers the rooms they created** (`_rpc_restore_room`), checked like a create. Since a creator could have created that room and invited those players anyway, nothing new is trusted. A room whose creator was the departed host passes to its earliest member's claim. Ids are kept, so every member's history still matches. |

### 3.6 Desk traders in rooms

**Recommendation: not invitable, for now.** A trader's reply is worked out on the
machine of the player who asked (D260), from that player's own trades and with
its own random generator. In a room, several machines would each answer
differently, or one machine would have to answer for everybody.

If the owner wants traders in rooms later, the way that fits D260 is: the
**host** answers room messages addressed to a trader by name ("A. Value, what
do you hold?"), using the asking player's trades, which the host knows, and
relays the reply as a line from the trader id. That needs addressing rules,
host-side typing pauses, and its own tests: a phase of its own (question Q8).
The tick list in the create panel and the invite list leave traders out.

### 3.7 Limits

| Limit | Value | Why |
|---|---|---|
| Room name | 1 to 24 characters, after `MessageRules.clean` (printable ASCII). Names need not be unique. | 24 matches the lobby name box; long enough for a phrase, and the bar scrolls what does not fit. |
| Rooms a player may have created and still own | 10 (was 3; D286) | Stops one player filling everybody's list. |
| Rooms in a match | 20 (was 10; D286) | Left at 10, one player could use up every room. The list scrolls. |
| Members | 1 to everyone in the match (10). A room may be created with just the creator; it is dissolved when the last member leaves. | |
| Room changes (create, invite, kick, leave) | 5 per 10 s per player, on the host, using `MessageLimiter` | Stops add/remove spam. Separate from the message limit. |
| Messages in a room | The existing message limits | Same path as any message. |

### 3.8 Across years, and after the match

**A room lasts the whole match.** Messages are outside the game, so a new year
changes nothing about them. A rematch clears rooms with the book, for the same
reason it clears conversations (D192: the seats need not be the same people).

### 3.9 Blocking inside a room

Unchanged: a blocked player's lines are dropped on your machine wherever they
arrive (D196), rooms included. You can still be in a room with them, and they
are not told. Blocking does not stop them inviting you; you can leave.

---

## 4. Build plan

Each phase ends with the full GUT suite passing, `test_golden_history.gd`
untouched, a render from `tools/messages_shot.gd` looked at, the docs gate from
`CLAUDE.md`, a manual-testing section, and a merge to `main`.

### Part 1: the top bar

**T1. The bar, without pictures. Done 2026-11-30 (D275), manual section AV.** The `AvatarFrame` theme variation;
`ChatPanel` header becomes framed avatar slot +
`MarqueeLabel` + after-name text + buttons; `ChatHeading` value; every chat kind
in the table in 2.1; the initial-letter square for everybody.
- Tests (`test_messages.gd`): each chat kind shows the right name, after-name
  text and buttons; the bar is no taller than the old header; a 24-character
  name overflows and `is_scrolling()` after `start_scrolling()`; a 16-character
  player name in a split pane does not overflow; the square shows the first
  letter; no `RichTextLabel` on the tab (existing test still passes).

**Done between T1 and T2 (D276), manual section AW:** the lines of a chat sit in
a dark, bordered `MessageBox`, the owner's mockup.

**T2. Steam avatars. Done 2026-11-30 (D277), manual section AX.** `AvatarCache`; the lobby moved onto it; `Main` to
`GameplayScreen` to `MarketTabs` to `MessagesTab`.
- Tests (`test_avatar_cache.gd`, new): `texture_for(0)` is null and asks nothing;
  a fake service's `avatar_ready` fills the cache and fires `avatar_arrived`; a
  second ask is served from the cache. Tab test: a texture arriving after the
  chat is open replaces the letter. Lobby tests unchanged and passing.

**T3. The bot avatar. Done 2026-11-30 (D278), manual section AY.** The owner's `Bot-icon_alt2.png` as
`assets/sprites/bot_avatar.png`, imported with nearest filtering; the provenance
decision. (The `AvatarFrame` border is part of T1, since every avatar has it.)
- Tests: the asset loads and is 16 x 16; a trader's chat shows it and a player's
  does not.

### Part 2: chat rooms

**R1. Rooms on the host, no wire. Done 2026-11-30 (D279); no manual section, since nothing shows yet.** `ChatRooms` (pure): create, invite, kick,
leave, creator hand-over, dissolve, limits, the permission rule chosen in Q5;
`MessageRules.why_not_relay` for `#` ids.
- Tests (`test_chat_rooms.gd`, new): every refusal has a reason; name cleaning
  and length; 3-owned and 10-total limits (now 10 and 20, D286); only the creator kicks; the creator
  cannot be kicked; leaving passes the room on in join order; the last leave
  dissolves it; a trader id is refused as an invitee.

**R2. Rooms over the wire. Done 2026-12-01 (D280); no manual section, since nothing shows yet.** The wire tests are in their own file, `test_chat_rooms_wire.gd`. The RPCs in 3.4; the host relay to members;
`_rpc_message` carries a chat id; rooms in `MessageBook`; rejoin push;
migration re-registration.
- Tests (`test_messages_wire.gd`, in its two-session style): a non-member never
  receives a room message, a room push, or the room's name; a client cannot
  invite or kick without the right; a request naming another sender is ignored;
  a client relaying to another client does nothing; a rejoining member gets
  their rooms back; after a migration every room is back with the same id and
  members; the room-change limit refuses the sixth change in 10 s.

**R3. Rooms on screen. Done 2026-12-01 (D281, revised after the owner's reviews in D282 and D283), manual section AZ.** Creating stands in for the chats; MEMBERS opens a small box pinned to the top right of the room's lines; LEAVE is on the bar. CHAT ROOMS heading and buttons in the list; the right-click
menu; the create panel; MEMBERS panel with INVITE / KICK / LEAVE ROOM; the room
bar; faint event lines; dots.
- Tests (scene tests in `test_messages.gd`): right-click opens the menu at the
  name with the right items; the create panel ticks the right-clicked player,
  refuses an empty name, leaves traders out; KICK shows only for whoever may kick;
  a kicked player's pane closes; event lines are plain `Label`s; frames added to
  `tools/messages_shot.gd`.

**R4: not planned** (D286): the owner keeps admins as they are and traders out of rooms. Was: admins (permission option 3), traders in rooms
(3.6).

---

## 5. Open questions for the owner

| # | Question | Recommendation |
|---|---|---|
| Q1 | Robot: **decided**, the owner redraws the sprite at 16 x 16 in theme colors (2.4). | |
| Q2 | Without Steam: **decided**, the first letter (taken as recommended when the owner said to start T1; D275). | |
| Q3 | **Decided** (D286): the letter A, in the ALL PLAYERS bar and every room's bar. Was: ALL PLAYERS' bar, a blank square, as built in T1. | Blank |
| Q4 | Words in the bar: **decided** as recommended (D275). | |
| Q5 | **Decided** (2026-11-30): the creator invites and kicks, for now (D279). Permissions: 1 creator invites and kicks, 2 anyone invites / creator kicks, or 3 creator plus admins (3.3)? | 1 |
| Q6 | **Decided:** join at once. Invited players join at once and can leave, or must accept first? | Join at once |
| Q7 | **Decided:** heading **CHAT ROOMS**, menu **Create Chat Room**, the button names as listed. The heading over rooms: ROOMS? And the menu words "Open Chat", "Create Chat Room", "Members...", "Leave Room", buttons MEMBERS, INVITE, KICK, LEAVE ROOM? | Your words; these are placeholders |
| Q8 | **Decided** (D286): left out for now. Desk traders in rooms: leave them out for now (3.6)? | Leave out |
| Q9 | **Decided** (D286): 10 rooms per creator, so 20 per match. Limits: 24-character names, 3 rooms per creator, 10 per match (3.7)? | As listed |
| Q10 | **Decided:** keep, as "X invited Y." and "Y has joined." (3.2). The faint lines ("Ann added Bob.") in a room: keep, reword, or none? | Keep |

---

## 6. Mockups

Rendered from the real game and theme with Movie Maker (a throwaway scene, not
committed). The copies the owner reviews are in the session notes folder, under
`chatrooms\`. The avatars in them are drawn stand-ins, not real Steam portraits.

| File | Shows |
|---|---|
| `01-top-bar-single-pane.png` | One chat, with a Steam avatar |
| `02-top-bar-split-steam-and-bot.png` | Two panes: a player, and a trader with the sprite |
| `03-bot-avatar-ascii-left-sprite-right.png` | The two robot options side by side |
| `04-local-build-no-steam-initials.png` | A local build: initial letters |
| `05-long-name-before-scroll.png` | A 24-character room name, cut off |
| `06-long-name-after-scroll.png` | The same, scrolled to its end on hover |
| `07-right-click-menu.png` | The right-click menu on a player |
| `08-create-room-dialog.png` | The create-room panel |
| `09-room-with-four-members.png` | A room with four members, ROOMS in the list (now CHAT ROOMS, Q7) |
| `10-members-invite-kick.png` | The MEMBERS panel: KICK, INVITE, LEAVE ROOM |
| `11-bot-sprite-16px-enlarged-x8.png` | The recolored sprite at 16 x 16, enlarged 8x |
| `12` to `16` | The owner's first two 16 x 16 drawings in the bar, unframed |
| `17-bordered-bot-icon.png` to `19-bordered-bot-icon-alt2.png` | All three drawings in the bar with the green frame; 19 is the chosen one |
| `20` to `22` | The three framed, enlarged 8x |

The room chat in 05 and 06 is drawn over another conversation's lines; only its
bar matters there.

extends GutTest
## Private messages between players (decisions.md D192, D193), without a
## network: the sanitiser, the rate limit, the relay rules, the message book,
## the session's send path, and the MESSAGES tab on the real playing screen.
##
## The wire - that a message reaches its one recipient and nobody else, and
## that a client cannot lie about who sent it - is in test_messages_wire.gd.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

## The longest a test waits for a trader's reply to land before failing. Far
## longer than any delay a test sets, so it is never what decides a pass.
const REPLY_WAIT_LIMIT_SEC: float = 5.0


# ------------------------------------------------------------- the sanitiser
#
# One test per thing in the security list in docs/architecture.md (Messages).

func test_printable_ascii_passes_untouched() -> void:
	var every: String = ""
	for code: int in range(0x21, 0x7F):
		every += char(code)
	assert_eq(MessageRules.clean(every), every)


func test_old_school_emoticons_survive() -> void:
	assert_eq(MessageRules.clean("<(' ')>"), "<(' ')>")
	assert_eq(MessageRules.clean(":-) ;-) \\o/ <3"), ":-) ;-) \\o/ <3")


func test_markup_is_kept_as_literal_text() -> void:
	# Cleaning does not strip markup: it is harmless as text, because nothing
	# that shows a message parses it (see the screen tests below).
	var markup: String = "[url=https://example.com]click[/url] [b]x[/b] [img]a.png[/img]"
	assert_eq(MessageRules.clean(markup), markup)


func test_a_network_path_is_kept_as_literal_text() -> void:
	assert_eq(MessageRules.clean("\\\\server\\share\\x"), "\\\\server\\share\\x")
	assert_eq(MessageRules.clean("file://c:/windows"), "file://c:/windows")


func test_newlines_and_tabs_become_spaces() -> void:
	# One paragraph per message, so a message cannot fake lines of its own.
	assert_eq(MessageRules.clean("one\ntwo\r\nthree\tfour"), "one two  three four")


func test_other_control_characters_are_removed() -> void:
	assert_eq(MessageRules.clean("a" + char(1) + "b" + char(7) + "c" + char(0x1B) + "[31md"), "abc[31md")
	assert_eq(MessageRules.clean("del" + char(0x7F) + "ete"), "delete")


func test_bidirectional_overrides_are_replaced() -> void:
	# U+202E would make the rest of a line read right to left.
	assert_eq(MessageRules.clean("abc" + char(0x202E) + "def"), "abc?def")
	assert_eq(MessageRules.clean(char(0x2066) + "x" + char(0x2069)), "?x?")


func test_zero_width_characters_are_replaced() -> void:
	assert_eq(MessageRules.clean("a" + char(0x200B) + "b" + char(0xFEFF) + "c"), "a?b?c")


func test_anything_beyond_ascii_is_replaced() -> void:
	assert_eq(MessageRules.clean("caf" + char(0xE9)), "caf?")
	assert_eq(MessageRules.clean("hi " + char(0x1F600)), "hi ?")
	assert_eq(MessageRules.clean(char(0x85) + "x"), "?x")


func test_a_message_is_cut_to_the_maximum_length() -> void:
	var long: String = "x".repeat(MessageRules.MAX_LENGTH * 50)
	assert_eq(MessageRules.clean(long).length(), MessageRules.MAX_LENGTH)


func test_leading_space_does_not_use_up_the_length() -> void:
	var padded: String = " ".repeat(500) + "x".repeat(MessageRules.MAX_LENGTH)
	assert_eq(MessageRules.clean(padded), "x".repeat(MessageRules.MAX_LENGTH))


func test_whitespace_and_control_only_is_empty() -> void:
	assert_eq(MessageRules.clean("   \n\t  "), "")
	assert_eq(MessageRules.clean(char(1) + char(2)), "")


# ------------------------------------------------------------- the rate limit

func test_the_limit_allows_up_to_its_count_then_refuses() -> void:
	var limiter: MessageLimiter = MessageLimiter.new(3, 1000)
	assert_true(limiter.allow(&"p1", 0))
	assert_true(limiter.allow(&"p1", 10))
	assert_true(limiter.allow(&"p1", 20))
	assert_false(limiter.allow(&"p1", 30), "the fourth inside the window is refused")


func test_the_window_slides() -> void:
	var limiter: MessageLimiter = MessageLimiter.new(2, 1000)
	limiter.allow(&"p1", 0)
	limiter.allow(&"p1", 500)
	assert_false(limiter.allow(&"p1", 999))
	assert_true(limiter.allow(&"p1", 1000), "the first send has left the window")
	assert_false(limiter.allow(&"p1", 1001), "but the second has not")


func test_each_sender_has_their_own_limit() -> void:
	var limiter: MessageLimiter = MessageLimiter.new(1, 1000)
	assert_true(limiter.allow(&"p1", 0))
	assert_true(limiter.allow(&"p2", 0))
	assert_false(limiter.allow(&"p1", 1))


func test_the_hosts_limit_is_looser_than_a_players() -> void:
	# An honest client must never be dropped by the host (MessageRules).
	assert_gt(MessageRules.RELAY_LIMIT, MessageRules.SEND_LIMIT)


# ---------------------------------------------------------- the relay rules

func _three_players() -> GameState:
	var state: GameState = GameState.new(GameSettings.new())
	for index: int in 3:
		state.players.append(PlayerState.new(StringName("p%d" % index), "P%d" % index, 1000))
	return state


func test_a_message_to_another_player_may_be_relayed() -> void:
	assert_eq(MessageRules.why_not_relay(&"p1", &"p2", _three_players()), "")


func test_a_recipient_not_in_the_match_is_refused() -> void:
	assert_ne(MessageRules.why_not_relay(&"p1", &"p7", _three_players()), "")
	assert_ne(MessageRules.why_not_relay(&"p1", &"", _three_players()), "")


func test_a_sender_not_in_the_match_is_refused() -> void:
	assert_ne(MessageRules.why_not_relay(&"p9", &"p1", _three_players()), "")
	assert_ne(MessageRules.why_not_relay(&"", &"p1", _three_players()), "")


func test_a_note_to_yourself_is_never_relayed() -> void:
	assert_ne(MessageRules.why_not_relay(&"p1", &"p1", _three_players()), "")


# ---------------------------------------------------------- the message book

func test_a_received_message_is_unread_until_marked() -> void:
	var book: MessageBook = MessageBook.new()
	book.record_received(&"p1", "hello")
	assert_eq(book.unread_from(&"p1"), 1)
	assert_true(book.has_unread())
	assert_true(book.mark_read(&"p1"))
	assert_eq(book.unread_from(&"p1"), 0)
	assert_false(book.has_unread())
	assert_false(book.mark_read(&"p1"), "nothing left to mark")


func test_what_you_send_is_never_unread() -> void:
	var book: MessageBook = MessageBook.new()
	book.record_sent(&"p0", &"p1", "hi")
	book.record_sent(&"p0", &"p0", "a note")
	assert_false(book.has_unread())
	assert_eq(book.lines(&"p1").size(), 1)
	assert_eq(book.lines(&"p0")[0].text, "a note")


func test_both_directions_are_one_conversation_in_order() -> void:
	var book: MessageBook = MessageBook.new()
	book.record_sent(&"p0", &"p1", "first")
	book.record_received(&"p1", "second")
	book.record_sent(&"p0", &"p1", "third")
	var texts: PackedStringArray = []
	for line: MessageBook.Line in book.lines(&"p1"):
		texts.append("%s:%s" % [line.from_id, line.text])
	assert_eq(texts, PackedStringArray(["p0:first", "p1:second", "p0:third"]))


func test_the_book_cleans_what_arrives_a_second_time() -> void:
	# Defence in depth: whatever the host did, the screen gets clean text.
	var book: MessageBook = MessageBook.new()
	book.record_received(&"p1", "a\nb" + char(0x202E) + "[url]x[/url]")
	assert_eq(book.lines(&"p1")[0].text, "a b?[url]x[/url]")


func test_an_empty_arrival_is_not_recorded() -> void:
	var book: MessageBook = MessageBook.new()
	book.record_received(&"p1", "\n" + char(1))
	assert_eq(book.lines(&"p1").size(), 0)
	assert_false(book.has_unread())


func test_a_conversation_keeps_only_its_newest_lines() -> void:
	var book: MessageBook = MessageBook.new()
	for index: int in MessageBook.MAX_LINES + 25:
		book.record_received(&"p1", "line %d" % index)
	var kept: Array[MessageBook.Line] = book.lines(&"p1")
	assert_eq(kept.size(), MessageBook.MAX_LINES)
	assert_eq(kept.back().text, "line %d" % (MessageBook.MAX_LINES + 24))


func test_clearing_forgets_everything() -> void:
	var book: MessageBook = MessageBook.new()
	book.record_received(&"p1", "hi")
	book.clear()
	assert_eq(book.lines(&"p1").size(), 0)
	assert_false(book.has_unread())


# ------------------------------------------------------ the session's send path

func _local(names: Array[String] = ["You", "Ann", "Bob"]) -> LocalSession:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = names.size()
	settings.rng_seed = 4242
	var session: LocalSession = LocalSession.create(
		settings, MatchSetup.load_library(settings.mode), names
	)
	add_child_autofree(session)
	return session


func test_a_note_to_yourself_stays_in_your_own_book() -> void:
	var session: LocalSession = _local()
	assert_eq(session.send_message(&"p0", "remember this"), "")
	var notes: Array[MessageBook.Line] = session.messages().lines(&"p0")
	assert_eq(notes.size(), 1)
	assert_eq(notes[0].text, "remember this")
	assert_false(session.messages().has_unread(), "a note is never unread")


func test_notes_are_not_rate_limited() -> void:
	var session: LocalSession = _local()
	for index: int in MessageRules.SEND_LIMIT * 3:
		assert_eq(session.send_message(&"p0", "note %d" % index), "")


func test_sending_cleans_the_text_first() -> void:
	var session: LocalSession = _local()
	session.send_message(&"p1", "  hi\nthere" + char(0x200B) + "  ")
	assert_eq(session.messages().lines(&"p1")[0].text, "hi there?")


func test_sending_nothing_is_refused() -> void:
	var session: LocalSession = _local()
	assert_ne(session.send_message(&"p1", "  \n "), "")
	assert_eq(session.messages().lines(&"p1").size(), 0)


func test_sending_to_somebody_not_in_the_match_is_refused() -> void:
	var session: LocalSession = _local()
	assert_ne(session.send_message(&"p7", "hello?"), "")


func test_sending_to_an_away_player_is_refused() -> void:
	var session: LocalSession = _local()
	session.state().player_by_id(&"p2").is_away = true
	assert_string_contains(session.send_message(&"p2", "hi"), "not here")


func test_your_own_send_limit_refuses_with_a_reason() -> void:
	var session: LocalSession = _local()
	for index: int in MessageRules.SEND_LIMIT:
		assert_eq(session.send_message(&"p1", "m%d" % index), "")
	assert_string_contains(session.send_message(&"p1", "one more"), "Too many")
	assert_eq(session.messages().lines(&"p1").size(), MessageRules.SEND_LIMIT)


func test_messages_are_not_part_of_the_match() -> void:
	# Never in GameState, so never in a snapshot or the seeded stream.
	var session: LocalSession = _local()
	var before: Dictionary = StateSync.encode_state(session.state(), 0)
	session.send_message(&"p1", "hello")
	session.send_message(&"p0", "note")
	assert_eq(StateSync.encode_state(session.state(), 0), before)


# --------------------------------------------- messages to desk traders (C3, D260)

func _trader(session: GameSession) -> NpcTraderState:
	return session.state().market.desk.traders[0]


## The shipped lines a trader may answer with for one slot: its own lines for
## it if it has any, else its strategy's, as `NpcChatResponder` draws them.
## Tests check a reply is one of these, so they test which slot was picked and
## keep passing as the lines are written (they once compared against the
## placeholder, and failed the day real lines replaced it).
static func _slot_texts(
	trader: NpcTraderState, topic: NpcChatLine.Topic, value: NpcChatLine.Case
) -> PackedStringArray:
	var chat: NpcChatContent = MatchSetup.load_library(GameMode.Value.STALKLEHEADS).chat
	var own: PackedStringArray = PackedStringArray()
	var general: PackedStringArray = PackedStringArray()
	for line: NpcChatLine in chat.lines:
		if line.topic != topic or line.case != value:
			continue
		if line.npc_id == trader.id:
			own.append(line.text)
		elif line.npc_id == &"" and line.strategy == trader.strategy:
			general.append(line.text)
	if own.is_empty():
		return general
	return own


func _play_a_year(session: LocalSession) -> void:
	for player: PlayerState in session.state().players:
		session.set_ready(player.id, true)


func test_a_message_to_a_trader_gets_its_reply() -> void:
	var session: LocalSession = _local()
	var trader: NpcTraderState = _trader(session)
	assert_eq(session.send_message(trader.id, "hi there"), "")
	var chat: Array[MessageBook.Line] = session.messages().lines(trader.id)
	assert_eq(chat.size(), 2, "what was sent, then the reply")
	assert_eq(chat[0].from_id, &"p0")
	assert_eq(chat[0].text, "hi there")
	assert_eq(chat[1].from_id, trader.id)
	var greetings: PackedStringArray = _slot_texts(trader, NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY)
	assert_false(greetings.is_empty(), "set-up: the slot has lines")
	assert_has(greetings, chat[1].text, "a greeting for this trader")
	assert_eq(session.messages().unread_from(trader.id), 1, "the reply is unread until the chat is opened")


func test_a_trader_reply_waits_for_its_pause() -> void:
	var session: LocalSession = _local()
	session.trader_reply_delay_sec = 0.2
	var trader: NpcTraderState = _trader(session)
	assert_eq(session.send_message(trader.id, "hi"), "")
	assert_eq(session.messages().lines(trader.id).size(), 1, "only what was sent, at first")
	assert_true(session.messages().is_typing(trader.id), "typing meanwhile")
	# Waits for the reply rather than for a fixed time, so a slow run cannot
	# assert before it lands (docs/test-audit.md FN12). The limit only stops a
	# reply that never comes from hanging the run.
	await wait_until(_has_lines.bind(session.messages(), trader.id, 2), REPLY_WAIT_LIMIT_SEC)
	var chat: Array[MessageBook.Line] = session.messages().lines(trader.id)
	assert_eq(chat.size(), 2, "the reply arrives after the pause")
	assert_eq(chat[1].from_id, trader.id)
	assert_false(session.messages().is_typing(trader.id), "and the typing stops")


func test_a_trader_types_until_its_last_reply_is_in() -> void:
	var book := MessageBook.new()
	book.set_typing(&"t", true)
	book.set_typing(&"t", true)
	book.set_typing(&"t", false)
	assert_true(book.is_typing(&"t"), "one reply still to come")
	book.set_typing(&"t", false)
	assert_false(book.is_typing(&"t"))


func test_an_adopted_book_forgets_replies_that_will_never_come() -> void:
	var book := MessageBook.new()
	book.set_typing(&"t", true)
	var session: LocalSession = _local()
	session.adopt_messages(book)
	assert_false(book.is_typing(&"t"))


func test_a_longer_reply_takes_longer_to_type_up_to_a_cap() -> void:
	var short: float = GameSession.typing_seconds(10, 0.5, 0.1, 3.0)
	var long: float = GameSession.typing_seconds(20, 0.5, 0.1, 3.0)
	assert_almost_eq(short, 1.5, 0.001)
	assert_almost_eq(long, 2.5, 0.001)
	assert_almost_eq(GameSession.typing_seconds(500, 0.5, 0.1, 3.0), 3.0, 0.001, "capped")


func test_the_game_gives_traders_a_pause() -> void:
	assert_gt(Main.TRADER_REPLY_DELAY_SEC, 0.0)
	assert_gt(Main.TRADER_TYPING_SEC_PER_CHARACTER, 0.0)
	assert_gt(Main.TRADER_TYPING_MAX_SEC, Main.TRADER_REPLY_DELAY_SEC)


func test_a_trader_is_told_apart_from_players_and_the_room() -> void:
	var session: LocalSession = _local()
	assert_true(session.is_trader(_trader(session).id))
	assert_false(session.is_trader(&"p1"))
	assert_false(session.is_trader(MessageRules.ALL_PLAYERS))
	assert_false(session.is_trader(&"nobody"))


func test_a_base_game_has_no_traders() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.player_count = 2
	settings.rng_seed = 4242
	var session: LocalSession = LocalSession.create(
		settings, MatchSetup.load_library(settings.mode), ["You", "Ann"] as Array[String]
	)
	add_child_autofree(session)
	assert_false(session.is_trader(&"value_1"))
	assert_ne(session.send_message(&"value_1", "hi"), "", "refused: not a player in this match")


func test_messages_to_traders_count_against_the_send_limit() -> void:
	var session: LocalSession = _local()
	var trader_id: StringName = _trader(session).id
	for index: int in MessageRules.SEND_LIMIT:
		assert_eq(session.send_message(trader_id, "m%d" % index), "")
	assert_string_contains(session.send_message(trader_id, "one more"), "Too many")
	assert_eq(session.messages().lines(trader_id).size(), MessageRules.SEND_LIMIT * 2, "nothing for the refused one")


func test_a_message_to_a_trader_is_cleaned_first() -> void:
	var session: LocalSession = _local()
	var trader_id: StringName = _trader(session).id
	assert_eq(session.send_message(trader_id, "   "), "Nothing to send.")
	assert_eq(session.messages().lines(trader_id).size(), 0)


func test_money_in_a_reply_uses_the_format_handed_in() -> void:
	var session: LocalSession = _local()
	var trader: NpcTraderState = _trader(session)
	# The lines belong to the shipped book, which load() caches: edit copies.
	var lines: Array[NpcChatLine] = session._library.chat.lines
	for index: int in lines.size():
		if lines[index].topic == NpcChatLine.Topic.COMPANY:
			var copy: NpcChatLine = lines[index].duplicate()
			copy.text = "{price}"
			lines[index] = copy
	session.use_money_format(Palette.format_money)
	var row: StalkState = session.state().stalks[0]
	session.send_message(trader.id, "what about %s" % row.definition.display_name)
	var reply: String = session.messages().lines(trader.id)[1].text
	assert_eq(reply, Palette.format_money(row.price))


func test_my_trades_reads_the_trade_noted_this_year_and_forgets_it_after() -> void:
	var session: LocalSession = _local()
	var trader: NpcTraderState = _trader(session)
	var no_trades: PackedStringArray = _slot_texts(
		trader, NpcChatLine.Topic.MY_TRADES, NpcChatLine.Case.NO_TRADES
	)
	assert_false(no_trades.is_empty(), "set-up: the slot has lines")
	session.send_message(trader.id, "what about my trades")
	assert_has(no_trades, session.messages().lines(trader.id)[1].text, "nothing noted yet")

	session.note_own_trade(session.state().stalks[0].id, 5)
	session.send_message(trader.id, "what about my trades")
	assert_does_not_have(no_trades, session.messages().lines(trader.id)[3].text, "the noted trade is read")

	_play_a_year(session)
	session.send_message(trader.id, "what about my trades")
	assert_has(no_trades, session.messages().lines(trader.id)[5].text, "forgotten once a year is played")


func test_messaging_traders_leaves_the_match_as_it_was() -> void:
	var session: LocalSession = _local()
	_play_a_year(session)
	var before: Dictionary = StateSync.encode_state(session.state(), 0)
	for trader: NpcTraderState in session.state().market.desk.traders:
		for text: String in ["hi", "what did you do", "what do you own", "any tips", "market", "bye", "zqxjv"]:
			session.send_message(trader.id, text)
		session._send_limit = MessageLimiter.new(MessageRules.SEND_LIMIT, MessageRules.WINDOW_MSEC)
	assert_eq(StateSync.encode_state(session.state(), 0), before)


func test_an_adopted_book_keeps_a_trader_chat_and_takes_new_replies() -> void:
	# A host migration hands the book to the next session (D197); a trader
	# chat is in it like any other.
	var first: LocalSession = _local()
	var trader_id: StringName = _trader(first).id
	first.send_message(trader_id, "hi")
	var next: LocalSession = _local()
	next.adopt_messages(first.messages())
	assert_eq(next.messages().lines(trader_id).size(), 2)
	next.send_message(trader_id, "bye")
	assert_eq(next.messages().lines(trader_id).size(), 4)


# ------------------------------------------------------------ the MESSAGES tab

var _screen: GameplayScreen
var _session: LocalSession


func _show(names: Array[String] = ["You", "Ann", "Bob"]) -> MessagesTab:
	_session = _local(names)
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	if _screen.news_panel() != null:
		_screen.news_panel().close()
	return _screen.market_tabs().messages_tab()


func _tab_button() -> Button:
	return _screen.market_tabs().tab_button(MarketTabs.Tab.MESSAGES)


func test_the_tab_is_on_the_strip() -> void:
	_show()
	assert_eq(_tab_button().text, "MESSAGES")


func test_the_tab_dot_is_grey_with_nothing_unread_and_yellow_with_something() -> void:
	_show()
	assert_eq(_tab_button().icon, StatusDot.unread(false))
	_session.messages().record_received(&"p1", "psst")
	assert_eq(_tab_button().icon, StatusDot.unread(true))


func test_the_dots_are_the_ready_marks_size_and_the_palettes_colours() -> void:
	assert_eq(StatusDot.unread(true).get_size(), Vector2(StatusDot.SIZE, StatusDot.SIZE))
	assert_eq(StatusDot.unread(true).get_image().get_pixel(0, 0), Palette.UNREAD)
	assert_eq(StatusDot.unread(false).get_image().get_pixel(0, 0), Palette.TEXT_FAINT)


func test_every_player_is_listed_including_yourself() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	assert_not_null(tab.player_button(&"p0"))
	assert_not_null(tab.player_button(&"p1"))
	assert_not_null(tab.player_button(&"p2"))
	assert_string_contains(tab.player_button(&"p1").text, "Ann")


func test_each_name_has_its_own_unread_dot() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	_session.messages().record_received(&"p2", "from Bob")
	assert_eq(tab.player_button(&"p2").icon, StatusDot.unread(true))
	assert_eq(tab.player_button(&"p1").icon, StatusDot.unread(false))


func test_opening_a_chat_reads_it_and_puts_the_tab_dot_out() -> void:
	var tab: MessagesTab = _show()
	_session.messages().record_received(&"p1", "hello")
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.player_button(&"p1").pressed.emit()
	assert_eq(_session.messages().unread_from(&"p1"), 0)
	assert_eq(tab.player_button(&"p1").icon, StatusDot.unread(false))
	assert_eq(_tab_button().icon, StatusDot.unread(false))


func test_a_message_arriving_in_an_open_chat_is_read_at_once() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	_session.messages().record_received(&"p1", "while you watch")
	assert_false(_session.messages().has_unread())
	assert_eq(_tab_button().icon, StatusDot.unread(false))


func test_a_message_arriving_on_another_tab_stays_unread() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	_screen.market_tabs().select_tab(MarketTabs.Tab.EXCHANGE)
	_session.messages().record_received(&"p1", "while you trade")
	assert_true(_session.messages().has_unread())
	assert_eq(_tab_button().icon, StatusDot.unread(true))


func test_the_chat_header_says_who_it_is_with() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	assert_eq(tab.chat_with(&"p1").title_text(), "Ann")
	assert_eq(tab.chat_with(&"p1").detail_text(), "")
	assert_eq(tab.chat_with(&"p1").avatar_letter(), "A")
	tab.open_chat(&"p0")
	assert_eq(tab.chat_with(&"p0").title_text(), MessagesTab.NOTES_CAPTION)
	assert_eq(tab.chat_with(&"p0").avatar_letter(), "Y", "your own letter")


func test_send_puts_the_line_in_the_chat_and_empties_the_box() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	var chat: ChatPanel = tab.chat_with(&"p1")
	chat.field().text = "hello Ann"
	chat.send_button().pressed.emit()
	assert_eq(chat.line_texts(), PackedStringArray(["You: hello Ann"]))
	assert_eq(chat.field().text, "")
	assert_eq(chat.refusal_text(), "")


func _press_enter() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	get_viewport().push_input(key)
	key = key.duplicate()
	key.pressed = false
	get_viewport().push_input(key)


func test_enter_sends_and_leaves_the_cursor_in_the_box() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	var chat: ChatPanel = tab.chat_with(&"p1")
	chat.field().grab_focus()
	chat.field().edit()
	chat.field().text = "first"
	_press_enter()
	await wait_process_frames(2)
	assert_eq(chat.line_texts(), PackedStringArray(["You: first"]))
	assert_true(chat.field().has_focus(), "the box keeps focus")
	assert_true(chat.field().is_editing(), "and can be typed in at once")


func test_send_puts_the_cursor_back_in_the_box() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	var chat: ChatPanel = tab.chat_with(&"p1")
	chat.field().text = "first"
	chat.send_button().pressed.emit()
	assert_true(chat.field().has_focus())
	assert_true(chat.field().is_editing())


func test_a_refused_send_keeps_the_text_and_says_why() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	_session.state().player_by_id(&"p1").is_away = true
	var chat: ChatPanel = tab.chat_with(&"p1")
	chat.field().text = "are you there"
	chat.field().text_submitted.emit(chat.field().text)
	assert_eq(chat.field().text, "are you there")
	assert_string_contains(chat.refusal_text(), "not here")


func test_the_send_box_is_capped_at_the_message_length() -> void:
	var tab: MessagesTab = _show()
	tab.open_chat(&"p1")
	assert_eq(tab.chat_with(&"p1").field().max_length, MessageRules.MAX_LENGTH)


func test_two_chats_open_side_by_side_and_a_third_replaces_the_less_recent() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	tab.open_chat(&"p2")
	assert_eq(tab.open_chats(), [&"p1", &"p2"] as Array[StringName])
	# Ann's chat is used again, so Bob's is the one to go.
	tab.open_chat(&"p1")
	tab.open_chat(&"p0")
	assert_eq(tab.open_chats(), [&"p1", &"p0"] as Array[StringName])


func test_typing_in_a_chat_makes_it_the_one_kept() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	tab.open_chat(&"p2")
	tab.chat_with(&"p1").field().focus_entered.emit()
	tab.open_chat(&"p0")
	assert_eq(tab.open_chats(), [&"p1", &"p0"] as Array[StringName])


func test_every_line_is_a_plain_label() -> void:
	# The security property the screen owns (decisions.md D193): a Label has no
	# markup, no links and no meta handling, so nothing in a message can be
	# clicked open. A RichTextLabel here would need BBCode off and meta
	# ignored; not having one at all is simpler to keep true.
	var tab: MessagesTab = _show()
	_session.messages().record_received(&"p1", "[url=https://example.com]x[/url]")
	_session.messages().record_received(&"p1", "\\\\server\\share")
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	var chat: ChatPanel = tab.chat_with(&"p1")
	for line: Control in chat.line_controls():
		assert_true(line is Label, "a line must be a Label")
		assert_false(line is RichTextLabel)
	assert_eq(chat.line_texts(), PackedStringArray([
		"Ann: [url=https://example.com]x[/url]",
		"Ann: \\\\server\\share",
	]))


func test_no_rich_text_anywhere_on_the_tab() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	tab.open_chat(&"p2")
	assert_eq(tab.find_children("*", "RichTextLabel", true, false).size(), 0)


func test_a_solo_game_lists_only_your_notes() -> void:
	var tab: MessagesTab = _show(["You"])
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	assert_not_null(tab.player_button(&"p0"))
	assert_eq(tab.player_button(&"p0").text, "You", "not 'You (you)'")
	assert_null(tab.player_button(&"p1"))


func test_a_base_game_screen_has_no_messages_tab() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.BASE
	settings.player_count = 1
	settings.rng_seed = 4242
	var session: LocalSession = LocalSession.create(settings, MatchSetup.load_library(settings.mode))
	add_child_autofree(session)
	var screen: GameplayScreen = ScreenScene.instantiate()
	screen.setup(session)
	add_child_autofree(screen)
	assert_null(screen.market_tabs())


# ------------------------------------------- the ALL PLAYERS room (D195)

func test_the_room_may_be_relayed_to() -> void:
	assert_eq(MessageRules.why_not_relay(&"p1", MessageRules.ALL_PLAYERS, _three_players()), "")


func test_the_room_id_can_never_be_a_players() -> void:
	assert_true(String(MessageRules.ALL_PLAYERS).begins_with("*"))
	assert_null(_three_players().player_by_id(MessageRules.ALL_PLAYERS))


func test_a_room_arrival_goes_into_the_room_not_the_senders_chat() -> void:
	var book: MessageBook = MessageBook.new()
	book.record_received(&"p1", "to everyone", MessageRules.ALL_PLAYERS)
	assert_eq(book.lines(MessageRules.ALL_PLAYERS).size(), 1)
	assert_eq(book.lines(MessageRules.ALL_PLAYERS)[0].from_id, &"p1")
	assert_eq(book.lines(&"p1").size(), 0)
	assert_eq(book.unread_from(MessageRules.ALL_PLAYERS), 1)
	assert_eq(book.unread_from(&"p1"), 0)


func test_sending_to_the_room_keeps_your_copy_in_the_room() -> void:
	var session: LocalSession = _local()
	assert_eq(session.send_message(MessageRules.ALL_PLAYERS, "hello all"), "")
	var room: Array[MessageBook.Line] = session.messages().lines(MessageRules.ALL_PLAYERS)
	assert_eq(room.size(), 1)
	assert_eq(room[0].from_id, &"p0")
	assert_false(session.messages().has_unread())


func test_sending_to_the_room_is_rate_limited() -> void:
	var session: LocalSession = _local()
	for index: int in MessageRules.SEND_LIMIT:
		assert_eq(session.send_message(MessageRules.ALL_PLAYERS, "m%d" % index), "")
	assert_ne(session.send_message(MessageRules.ALL_PLAYERS, "one too many"), "")


# ------------------------------------------------------ blocking (D196)

func test_a_blocked_players_messages_are_dropped() -> void:
	var book: MessageBook = MessageBook.new()
	book.set_blocked(&"p1", true)
	book.record_received(&"p1", "direct")
	book.record_received(&"p1", "in the room", MessageRules.ALL_PLAYERS)
	assert_eq(book.lines(&"p1").size(), 0)
	assert_eq(book.lines(MessageRules.ALL_PLAYERS).size(), 0)
	assert_false(book.has_unread())


func test_blocking_one_player_leaves_the_others_heard() -> void:
	var book: MessageBook = MessageBook.new()
	book.set_blocked(&"p1", true)
	book.record_received(&"p2", "still here")
	book.record_received(&"p2", "and here", MessageRules.ALL_PLAYERS)
	assert_eq(book.lines(&"p2").size(), 1)
	assert_eq(book.lines(MessageRules.ALL_PLAYERS).size(), 1)


func test_blocking_marks_their_chat_read_and_keeps_what_was_said() -> void:
	var book: MessageBook = MessageBook.new()
	book.record_received(&"p1", "before")
	book.set_blocked(&"p1", true)
	assert_eq(book.unread_from(&"p1"), 0)
	assert_eq(book.lines(&"p1").size(), 1)


func test_unblocking_hears_them_again_but_not_what_was_dropped() -> void:
	var book: MessageBook = MessageBook.new()
	book.set_blocked(&"p1", true)
	book.record_received(&"p1", "dropped")
	book.set_blocked(&"p1", false)
	book.record_received(&"p1", "heard")
	assert_false(book.is_blocked(&"p1"))
	assert_eq(book.lines(&"p1").size(), 1)
	assert_eq(book.lines(&"p1")[0].text, "heard")


func test_blocking_fires_changed() -> void:
	var book: MessageBook = MessageBook.new()
	watch_signals(book)
	book.set_blocked(&"p1", true)
	assert_signal_emitted(book, "changed")


func test_clearing_forgets_blocks() -> void:
	var book: MessageBook = MessageBook.new()
	book.set_blocked(&"p1", true)
	book.clear()
	assert_false(book.is_blocked(&"p1"))


# ------------------------------------------- the room and blocking on screen

func test_the_room_is_listed_first() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	var room: Button = tab.player_button(MessageRules.ALL_PLAYERS)
	assert_not_null(room)
	assert_eq(room.text, "ALL PLAYERS")
	assert_eq(room.get_index(), 0)


func test_a_solo_game_has_no_room() -> void:
	var tab: MessagesTab = _show(["You"])
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	assert_null(tab.player_button(MessageRules.ALL_PLAYERS))


func test_the_room_has_its_own_unread_dot_and_header() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	_session.messages().record_received(&"p1", "hi all", MessageRules.ALL_PLAYERS)
	assert_eq(tab.player_button(MessageRules.ALL_PLAYERS).icon, StatusDot.unread(true))
	assert_eq(tab.player_button(&"p1").icon, StatusDot.unread(false))
	tab.open_chat(MessageRules.ALL_PLAYERS)
	assert_eq(tab.chat_with(MessageRules.ALL_PLAYERS).title_text(), MessagesTab.ALL_PLAYERS_TITLE)
	assert_eq(tab.chat_with(MessageRules.ALL_PLAYERS).avatar_letter(), "A", "A in the room's square (Q3)")
	assert_eq(tab.chat_with(MessageRules.ALL_PLAYERS).line_texts(), PackedStringArray([
		"Ann: hi all",
	]))
	assert_false(_session.messages().has_unread())


func test_a_chat_with_a_player_has_a_block_button() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	var button: Button = tab.chat_with(&"p1").block_button()
	assert_true(button.visible)
	assert_eq(button.text, "BLOCK")


func test_notes_and_the_room_have_no_block_button() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p0")
	tab.open_chat(MessageRules.ALL_PLAYERS)
	assert_false(tab.chat_with(&"p0").block_button().visible)
	assert_false(tab.chat_with(MessageRules.ALL_PLAYERS).block_button().visible)


func test_pressing_block_blocks_and_marks_the_name() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p2")
	tab.chat_with(&"p2").block_button().pressed.emit()

	assert_true(_session.messages().is_blocked(&"p2"))
	var chat: ChatPanel = tab.chat_with(&"p2")
	assert_eq(chat.block_button().text, "UNBLOCK")
	assert_eq(chat.title_text(), "Bob")
	assert_eq(chat.detail_text(), "(blocked)")
	var listed: Button = tab.player_button(&"p2")
	assert_string_contains(listed.text, "(blocked)")
	assert_eq(listed.theme_type_variation, &"BlockedName")
	assert_eq(tab.player_button(&"p1").theme_type_variation, &"")


func test_pressing_unblock_undoes_it() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p2")
	tab.chat_with(&"p2").block_button().pressed.emit()
	tab.chat_with(&"p2").block_button().pressed.emit()

	assert_false(_session.messages().is_blocked(&"p2"))
	assert_eq(tab.chat_with(&"p2").block_button().text, "BLOCK")
	assert_eq(tab.chat_with(&"p2").title_text(), "Bob")
	assert_eq(tab.chat_with(&"p2").detail_text(), "")
	assert_false(tab.player_button(&"p2").text.contains("(blocked)"))
	assert_eq(tab.player_button(&"p2").theme_type_variation, &"")


func test_the_blocked_look_is_in_the_theme() -> void:
	var theme: Theme = load("res://assets/themes/stalks_theme.tres")
	assert_eq(theme.get_type_variation_base(&"BlockedName"), &"Button")
	assert_true(theme.get_color(&"font_color", &"BlockedName").is_equal_approx(Palette.TEXT_FAINT))


# ------------------------------------------------- the bar over a chat (D275)

const ChatPanelScene: PackedScene = preload("res://src/ui/widgets/chat_panel.tscn")

## About the width of one of two chats side by side at 640 x 360.
const SPLIT_WIDTH: float = 245.0


func test_the_avatar_frame_is_in_the_theme() -> void:
	var theme: Theme = load("res://assets/themes/stalks_theme.tres")
	assert_eq(theme.get_type_variation_base(&"AvatarFrame"), &"PanelContainer")
	var style: StyleBoxFlat = theme.get_stylebox(&"panel", &"AvatarFrame") as StyleBoxFlat
	assert_not_null(style)
	assert_true(style.border_color.is_equal_approx(Palette.ACCENT), "bright green")
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		assert_eq(style.get_border_width(side), 1)


func _split_panel(heading: ChatHeading, with_block: bool) -> ChatPanel:
	var panel: ChatPanel = ChatPanelScene.instantiate()
	# The game's theme is set on the stage, which a lone panel is not under.
	panel.theme = load("res://assets/themes/stalks_theme.tres")
	add_child_autofree(panel)
	panel.size = Vector2(SPLIT_WIDTH, 200)
	var lines: Array[MessageBook.Line] = []
	var names: Dictionary[StringName, String] = {}
	panel.show_chat(&"p1", heading, false, lines, names, &"p0")
	if with_block:
		panel.show_block_state(false)
	return panel


# ------------------------------------------------ drawing only what is new
#
# D354, from the code audit of 2026-12-05. Every line was freed and drawn again
# for each new message: about 100 ms a message in a full conversation.

func test_a_new_message_adds_one_line_and_keeps_the_rest() -> void:
	var panel: ChatPanel = _split_panel(ChatHeading.new("Ann", "", "A"), false)
	var book: MessageBook = MessageBook.new()
	book.record_sent(&"p0", &"p1", "one")
	book.record_sent(&"p1", &"p1", "two")
	_show_book(panel, book)
	var before: Array[Control] = panel.line_controls()

	book.record_sent(&"p0", &"p1", "three")
	_show_book(panel, book)

	assert_eq(panel.line_texts(), PackedStringArray(["You: one", "Ann: two", "You: three"]))
	var after: Array[Control] = panel.line_controls()
	assert_same(after[0], before[0], "the first line is the same Label")
	assert_same(after[1], before[1], "and so is the second")


func test_a_full_conversation_drops_its_oldest_line_and_keeps_the_rest() -> void:
	var panel: ChatPanel = _split_panel(ChatHeading.new("Ann", "", "A"), false)
	var book: MessageBook = MessageBook.new()
	for index: int in MessageBook.MAX_LINES:
		book.record_sent(&"p0", &"p1", "line %d" % index)
	_show_book(panel, book)
	var second: Control = panel.line_controls()[1]

	book.record_sent(&"p0", &"p1", "newest")
	_show_book(panel, book)

	var texts: PackedStringArray = panel.line_texts()
	assert_eq(texts.size(), MessageBook.MAX_LINES)
	assert_eq(texts[0], "You: line 1", "the oldest has gone")
	assert_eq(texts[-1], "You: newest")
	assert_same(panel.line_controls()[0], second, "and the rest were kept, not redrawn")


func test_lines_that_are_not_simply_added_to_are_drawn_again_correctly() -> void:
	var panel: ChatPanel = _split_panel(ChatHeading.new("Ann", "", "A"), false)
	var book: MessageBook = MessageBook.new()
	book.record_sent(&"p0", &"p1", "one")
	book.record_sent(&"p0", &"p1", "two")
	book.record_sent(&"p0", &"p1", "three")
	_show_book(panel, book)

	var lines: Array[MessageBook.Line] = book.lines(&"p1")
	var gapped: Array[MessageBook.Line] = [lines[0], lines[2]]
	panel.show_chat(&"p1", ChatHeading.new("Ann", "", "A"), false, gapped, _two_names(), &"p0")
	assert_eq(panel.line_texts(), PackedStringArray(["You: one", "You: three"]))

	var renamed: Dictionary[StringName, String] = {&"p0": "Me", &"p1": "Annie"}
	book.record_sent(&"p1", &"p1", "four")
	panel.show_chat(&"p1", ChatHeading.new("Ann", "", "A"), false, book.lines(&"p1"), renamed, &"p0")
	assert_eq(panel.line_texts()[-1], "Annie: four", "new names, every line drawn again")

	panel.show_chat(&"p1", ChatHeading.new("Ann", "", "A"), false, [] as Array[MessageBook.Line], renamed, &"p0")
	assert_eq(panel.line_texts(), PackedStringArray(), "an emptied conversation shows no lines")


func _show_book(panel: ChatPanel, book: MessageBook) -> void:
	panel.show_chat(&"p1", ChatHeading.new("Ann", "", "A"), false, book.lines(&"p1"), _two_names(), &"p0")


func _two_names() -> Dictionary[StringName, String]:
	return {&"p0": "Me", &"p1": "Ann"}


func test_the_bar_is_as_tall_as_the_framed_square() -> void:
	var panel: ChatPanel = _split_panel(ChatHeading.new("Ann", "", "A"), true)
	await wait_process_frames(2)
	var frame: Control = panel.get_node("%AvatarFrame") as Control
	assert_eq(frame.size, Vector2(18, 18), "16 x 16 inside a 1 px frame")
	var header: Control = frame.get_parent() as Control
	assert_lte(header.size.y, 18.0, "no taller than the square")


func test_a_full_length_player_name_fits_a_split_chat() -> void:
	# The host cuts names to 16 characters, so a name with one mark after it
	# is not cut. Away and blocked at once can be; the bar then scrolls it.
	var longest: String = "W".repeat(HostSession.MAX_NAME_LENGTH)
	var panel: ChatPanel = _split_panel(ChatHeading.new(longest, MessagesTab.BLOCKED_MARK, "W"), true)
	await wait_process_frames(2)
	assert_false(panel.title_label().overflows())


func test_a_name_too_long_for_the_bar_is_cut_and_scrolls_on_hover() -> void:
	var long_name: String = "A name far too long for one half of the tab"
	var panel: ChatPanel = _split_panel(ChatHeading.new(long_name, "", "A"), true)
	await wait_process_frames(2)
	var label: MarqueeLabel = panel.title_label()
	assert_true(label.overflows())
	assert_eq(panel.title_text(), long_name, "kept whole, only drawn cut")
	label.mouse_entered.emit()
	assert_true(label.is_scrolling(), "hovering scrolls it, as on the board")
	label.mouse_exited.emit()
	assert_false(label.is_scrolling())


func test_an_away_player_is_marked_in_the_bar() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	_session.state().player_by_id(&"p1").is_away = true
	tab.open_chat(&"p1")
	assert_eq(tab.chat_with(&"p1").detail_text(), MessagesTab.AWAY_MARK)


func test_the_bar_does_not_say_chat_with() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(&"p1")
	tab.open_chat(MessageRules.ALL_PLAYERS)
	for id: StringName in [&"p1", MessageRules.ALL_PLAYERS]:
		assert_false(tab.chat_with(id).title_text().begins_with("Chat with"))


func test_the_message_box_is_dark_and_bordered_in_the_theme() -> void:
	var theme: Theme = load("res://assets/themes/stalks_theme.tres")
	assert_eq(theme.get_type_variation_base(&"MessageBox"), &"PanelContainer")
	var style: StyleBoxFlat = theme.get_stylebox(&"panel", &"MessageBox") as StyleBoxFlat
	assert_not_null(style)
	assert_true(style.draw_center)
	assert_true(style.bg_color.is_equal_approx(Palette.BACKGROUND), "the darkest color")
	assert_true(style.border_color.is_equal_approx(Palette.BORDER_STRONG))
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		assert_eq(style.get_border_width(side), 1)


func test_the_lines_are_inside_the_message_box_between_bar_and_send_box() -> void:
	var panel: ChatPanel = _split_panel(ChatHeading.new("Ann", "", "A"), true)
	await wait_process_frames(2)
	var box: PanelContainer = panel.get_node("%MessageBox") as PanelContainer
	assert_eq(box.theme_type_variation, &"MessageBox")
	assert_true(box.is_ancestor_of(panel.get_node("%Lines")), "every line is in the box")
	var frame: Control = panel.get_node("%AvatarFrame") as Control
	var field: Control = panel.field()
	assert_gt(box.global_position.y, frame.global_position.y + frame.size.y - 1, "below the bar")
	assert_lt(box.global_position.y + box.size.y, field.global_position.y + 1, "above the send box")
	assert_gt(box.size.y, 100.0, "takes the room the chat has")


func _portrait() -> Texture2D:
	return ImageTexture.create_from_image(Image.create(32, 32, false, Image.FORMAT_RGBA8))


## The tab with a cache that has no Steam behind it, so portraits only come
## from `store`. Ann plays on Steam account 501; Bob has none.
func _show_with_portraits() -> AvatarCache:
	_show()
	_session.state().player_by_id(&"p1").steam_id = 501
	_session.state().player_by_id(&"p0").steam_id = 500
	var cache: AvatarCache = AvatarCache.new(null)
	_screen.market_tabs().set_avatars(cache)
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	return cache


func test_a_steam_portrait_in_hand_is_shown_in_place_of_the_letter() -> void:
	var cache: AvatarCache = _show_with_portraits()
	var picture: Texture2D = _portrait()
	cache.store(501, picture)
	var tab: MessagesTab = _screen.market_tabs().messages_tab()
	tab.open_chat(&"p1")
	assert_eq(tab.chat_with(&"p1").avatar_picture(), picture)


func test_a_portrait_arriving_while_the_chat_is_open_replaces_the_letter() -> void:
	var cache: AvatarCache = _show_with_portraits()
	var tab: MessagesTab = _screen.market_tabs().messages_tab()
	tab.open_chat(&"p1")
	assert_null(tab.chat_with(&"p1").avatar_picture(), "the letter until it arrives")
	assert_eq(tab.chat_with(&"p1").avatar_letter(), "A")
	var picture: Texture2D = _portrait()
	cache.store(501, picture)
	assert_eq(tab.chat_with(&"p1").avatar_picture(), picture)


func test_your_notes_show_your_own_portrait() -> void:
	var cache: AvatarCache = _show_with_portraits()
	var picture: Texture2D = _portrait()
	cache.store(500, picture)
	var tab: MessagesTab = _screen.market_tabs().messages_tab()
	tab.open_chat(&"p0")
	assert_eq(tab.chat_with(&"p0").avatar_picture(), picture)


func test_a_player_without_steam_keeps_the_letter() -> void:
	var cache: AvatarCache = _show_with_portraits()
	cache.store(501, _portrait())
	var tab: MessagesTab = _screen.market_tabs().messages_tab()
	tab.open_chat(&"p2")
	assert_null(tab.chat_with(&"p2").avatar_picture())
	assert_eq(tab.chat_with(&"p2").avatar_letter(), "B")


func test_the_bot_icon_is_a_16_pixel_square() -> void:
	var icon: Texture2D = load("res://assets/sprites/bot_avatar.png")
	assert_not_null(icon)
	assert_eq(icon.get_size(), Vector2(16, 16), "the lobby avatar's size, drawn 1:1")


func test_a_trader_chat_shows_the_bot_icon_and_a_player_chat_does_not() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	var trader: NpcTraderState = _first_trader()
	tab.open_chat(trader.id)
	tab.open_chat(&"p1")
	assert_eq(tab.chat_with(trader.id).avatar_picture(), MessagesTab.BOT_AVATAR)
	assert_null(tab.chat_with(&"p1").avatar_picture(), "no Steam here: the letter")


func test_letter_of_takes_the_first_character_upper_case() -> void:
	assert_eq(ChatHeading.letter_of("ann"), "A")
	assert_eq(ChatHeading.letter_of("  bob"), "B")
	assert_eq(ChatHeading.letter_of("<(' ')>"), "<")
	assert_eq(ChatHeading.letter_of(""), "")


# ------------------------------------------- the desk traders on the tab (C4, D261)

func _first_trader() -> NpcTraderState:
	return _session.state().market.desk.traders[0]


func test_the_traders_are_listed_under_the_desk_heading_after_the_players() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	var traders: Array[NpcTraderState] = _session.state().market.desk.traders
	assert_eq(traders.size(), 24)
	var heading: Label = tab.desk_heading()
	assert_not_null(heading)
	assert_eq(heading.text, MessagesTab.DESK_CAPTION)
	var last_player: int = tab.player_button(&"p2").get_index()
	assert_gt(heading.get_index(), last_player, "after every player")
	for index: int in traders.size():
		var button: Button = tab.player_button(traders[index].id)
		assert_not_null(button, String(traders[index].id))
		assert_eq(button.get_index(), heading.get_index() + 1 + index, "in desk order")
		assert_eq(button.text, traders[index].definition.display_name)


func test_a_trader_chat_names_the_trader_and_its_role_and_has_no_block_button() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	var trader: NpcTraderState = _first_trader()
	tab.player_button(trader.id).pressed.emit()
	var chat: ChatPanel = tab.chat_with(trader.id)
	assert_not_null(chat)
	assert_eq(chat.title_text(), trader.definition.display_name)
	assert_eq(chat.detail_text(), SidePanel.trader_role(trader.definition))
	assert_eq(chat.avatar_letter(), ChatHeading.letter_of(trader.definition.display_name))
	assert_false(chat.block_button().visible)


func test_a_message_to_a_trader_draws_its_reply_and_leaves_no_dot() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	var trader: NpcTraderState = _first_trader()
	tab.open_chat(trader.id)
	var chat: ChatPanel = tab.chat_with(trader.id)
	chat.field().text = "hi"
	chat.send_button().pressed.emit()
	var lines: PackedStringArray = chat.line_texts()
	assert_eq(lines.size(), 2, "what was sent, then the reply")
	assert_eq(lines[0], "You: hi")
	var said: String = lines[1].trim_prefix("%s: " % trader.definition.display_name)
	assert_ne(said, lines[1], "the reply is the trader's")
	assert_has(_slot_texts(trader, NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY), said)
	assert_eq(chat.field().text, "")
	assert_eq(_session.messages().unread_from(trader.id), 0, "read as it was drawn in the open chat")
	assert_eq(tab.player_button(trader.id).icon, StatusDot.unread(false))


func test_a_trader_chat_shows_the_trader_typing_with_moving_dots() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	var trader: NpcTraderState = _first_trader()
	_session.trader_reply_delay_sec = 1.0
	tab.open_chat(trader.id)
	var chat: ChatPanel = tab.chat_with(trader.id)
	chat.field().text = "hi"
	chat.send_button().pressed.emit()
	var name: String = trader.definition.display_name
	assert_eq(chat.typing_text(), name + ".")
	# Each wait is for the thing itself, not a fixed time (docs/test-audit.md
	# FN12). The reply takes a full second, so the dots are seen moving first.
	await wait_until(_typing_is_not.bind(chat, name + "."), REPLY_WAIT_LIMIT_SEC)
	assert_ne(chat.typing_text(), name + ".", "the dots move")
	assert_true(chat.typing_text().begins_with(name + "."))
	await wait_until(_typing_is.bind(chat, ""), REPLY_WAIT_LIMIT_SEC)
	assert_eq(chat.typing_text(), "", "gone once the reply is in")
	assert_eq(chat.line_texts().size(), 2)


## For `wait_until`: whether `book` holds at least `count` lines with `id`.
func _has_lines(book: MessageBook, id: StringName, count: int) -> bool:
	return book.lines(id).size() >= count


## For `wait_until`: whether the chat's typing line reads `text`.
func _typing_is(chat: ChatPanel, text: String) -> bool:
	return chat.typing_text() == text


## For `wait_until`: whether the chat's typing line has stopped reading `text`.
func _typing_is_not(chat: ChatPanel, text: String) -> bool:
	return chat.typing_text() != text


func _open_trader_chat() -> ChatPanel:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(_first_trader().id)
	return tab.chat_with(_first_trader().id)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func test_a_trader_chat_offers_suggestions_and_a_player_chat_does_not() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	tab.open_chat(_first_trader().id)
	tab.open_chat(&"p1")
	assert_true(tab.chat_with(_first_trader().id).suggest_button().visible)
	assert_false(tab.chat_with(&"p1").suggest_button().visible)
	assert_string_contains(tab.chat_with(_first_trader().id).field().placeholder_text, "/?")
	assert_eq(tab.chat_with(&"p1").field().placeholder_text, "Type a message")
	tab.chat_with(&"p1").field().text = ChatPanel.SUGGESTIONS_COMMAND
	tab.chat_with(&"p1").field().text_changed.emit(ChatPanel.SUGGESTIONS_COMMAND)
	assert_false(tab.chat_with(&"p1").suggestions_open(), "/? is only text in a player chat")


func test_the_question_button_opens_and_closes_the_suggestions() -> void:
	var chat: ChatPanel = _open_trader_chat()
	assert_false(chat.suggestions_open())
	chat.suggest_button().pressed.emit()
	assert_true(chat.suggestions_open())
	var texts: PackedStringArray = []
	for button: Button in chat.suggestion_buttons():
		texts.append(button.text)
	assert_eq(texts, NpcChatSuggestions.for_board(_session.state()))
	chat.suggest_button().pressed.emit()
	assert_false(chat.suggestions_open())


func test_typing_the_command_opens_the_suggestions_and_other_text_closes_them() -> void:
	var chat: ChatPanel = _open_trader_chat()
	chat.field().text = "/?"
	chat.field().text_changed.emit("/?")
	assert_true(chat.suggestions_open())
	chat.field().text = "/?x"
	chat.field().text_changed.emit("/?x")
	assert_false(chat.suggestions_open())


func test_clicking_a_suggestion_fills_the_box_and_sends_nothing() -> void:
	var chat: ChatPanel = _open_trader_chat()
	chat.suggest_button().pressed.emit()
	chat.suggestion_buttons()[4].pressed.emit()
	assert_eq(chat.field().text, "what do you own")
	assert_false(chat.suggestions_open())
	assert_eq(_session.messages().lines(_first_trader().id).size(), 0, "nothing sent yet")
	chat.send_button().pressed.emit()
	assert_eq(_session.messages().lines(_first_trader().id).size(), 2, "sent, and answered")


func test_arrow_keys_and_enter_choose_a_suggestion_without_sending() -> void:
	var chat: ChatPanel = _open_trader_chat()
	chat.field().grab_focus()
	chat.field().text = "/?"
	chat.field().text_changed.emit("/?")
	var viewport: Viewport = chat.get_viewport()
	viewport.push_input(_key(KEY_DOWN))
	viewport.push_input(_key(KEY_DOWN))
	viewport.push_input(_key(KEY_UP))
	assert_true(chat.suggestion_buttons()[1].button_pressed, "the second is reached")
	viewport.push_input(_key(KEY_ENTER))
	assert_eq(chat.field().text, NpcChatSuggestions.TEXTS[1])
	assert_eq(_session.messages().lines(_first_trader().id).size(), 0, "Enter chose; it did not send")
	viewport.push_input(_key(KEY_ENTER))
	assert_eq(_session.messages().lines(_first_trader().id).size(), 2, "the next Enter sends")


func test_escape_closes_the_suggestions_and_clears_the_command() -> void:
	var chat: ChatPanel = _open_trader_chat()
	chat.field().grab_focus()
	chat.field().text = "/?"
	chat.field().text_changed.emit("/?")
	chat.get_viewport().push_input(_key(KEY_ESCAPE))
	assert_false(chat.suggestions_open())
	assert_eq(chat.field().text, "")


func test_a_solo_game_lists_your_notes_and_the_traders() -> void:
	var tab: MessagesTab = _show(["You"])
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	assert_null(tab.player_button(MessageRules.ALL_PLAYERS), "nobody else to talk to in the room")
	assert_not_null(tab.desk_heading())
	assert_not_null(tab.player_button(_first_trader().id))


func test_the_screen_tells_the_chat_about_a_confirmed_trade() -> void:
	_show()
	_play_a_year(_session)
	var row: StalkState = _session.state().stalks[1]
	_session.request_buy(&"p0", row.id, 3)
	assert_eq(_session._own_trade_id, row.id)
	assert_eq(_session._own_trade_shares, 3)
	_session.request_sell(&"p0", row.id, 1)
	assert_eq(_session._own_trade_shares, -1, "a sale is negative")


func test_a_year_is_not_told_to_the_chat_as_a_trade() -> void:
	_show()
	_play_a_year(_session)
	var row: StalkState = _session.state().stalks[1]
	_session.request_buy(&"p0", row.id, 3)
	_play_a_year(_session)
	_session.request_yeehaw(&"p0")
	assert_eq(_session._own_trade_shares, 3, "nothing new noted, whatever the year did to the holding")


# ------------------------------------------------------- chat rooms on screen
#
# D281. A local game has no rooms, so these put rooms straight into the book,
# as the host's pushes would, and turn the controls on as a networked game
# does. What the requests do on the host is test_chat_rooms_wire.gd's.

func _show_rooms() -> MessagesTab:
	var tab: MessagesTab = _show()
	tab.set_rooms_enabled(true)
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	return tab


func _put_room(room_id: StringName, creator_id: StringName, members: Array[StringName], room_name: String = "Desk") -> void:
	var room := ChatRooms.Room.new()
	room.id = room_id
	room.name = room_name
	room.creator_id = creator_id
	room.members = members
	_session.messages().set_room(room)


func _right_click() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	return click


func _right_click_on(tab: MessagesTab, chat_id: StringName) -> void:
	tab._on_list_button_gui_input(_right_click(), chat_id, tab.player_button(chat_id))


func test_offline_a_right_click_offers_nothing() -> void:
	var tab: MessagesTab = _show()
	_screen.market_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	_right_click_on(tab, &"p1")
	assert_false(tab.room_menu().visible)


func test_rooms_are_listed_under_their_heading_after_the_players_and_before_the_desk() -> void:
	var tab: MessagesTab = _show_rooms()
	assert_null(tab.rooms_heading(), "no heading with no rooms")
	_put_room(&"#r1", &"p1", [&"p0", &"p1"] as Array[StringName], "Bull pen")
	var heading: Label = tab.rooms_heading()
	assert_not_null(heading)
	assert_eq(heading.text, "CHAT ROOMS")
	var order: Array[Node] = heading.get_parent().get_children()
	var room_button: Button = tab.player_button(&"#r1")
	assert_eq(room_button.text, "Bull pen")
	assert_lt(order.find(tab.player_button(MessageRules.ALL_PLAYERS)), order.find(tab.player_button(&"p0")))
	assert_lt(order.find(tab.player_button(&"p2")), order.find(heading), "the players stay under PLAYERS")
	assert_eq(order.find(room_button), order.find(heading) + 1)
	assert_lt(order.find(room_button), order.find(tab.desk_heading()))


func test_a_rooms_dot_lights_for_an_unread_line() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p0", &"p1"] as Array[StringName])
	assert_eq(tab.player_button(&"#r1").icon, StatusDot.unread(false))
	_session.messages().record_received(&"p1", "psst", &"#r1")
	assert_eq(tab.player_button(&"#r1").icon, StatusDot.unread(true))


func test_a_right_click_on_a_name_offers_a_chat_and_a_room() -> void:
	var tab: MessagesTab = _show_rooms()
	_right_click_on(tab, &"p1")
	assert_true(tab.room_menu().visible)
	assert_eq(tab.room_menu().captions(), PackedStringArray(["Open Chat", "Create Chat Room", "Block"]))
	assert_eq(tab.room_menu().chat_id(), &"p1")


func test_a_right_click_on_a_room_offers_its_members_and_leaving() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p0", &"p1"] as Array[StringName])
	_right_click_on(tab, &"#r1")
	assert_eq(tab.room_menu().captions(), PackedStringArray(["Open Chat", "Members...", "Leave Room"]))


func test_a_right_click_on_the_lists_empty_space_offers_a_room() -> void:
	var tab: MessagesTab = _show_rooms()
	tab._on_player_column_gui_input(_right_click())
	assert_eq(tab.room_menu().captions(), PackedStringArray(["Create Chat Room"]))


func test_open_chat_in_the_menu_opens_the_chat() -> void:
	var tab: MessagesTab = _show_rooms()
	_right_click_on(tab, &"p2")
	tab.room_menu().choose("Open Chat")
	assert_false(tab.room_menu().visible)
	assert_true(tab.open_chats().has(&"p2"))


func test_the_create_panel_offers_the_other_players_and_ticks_the_one_clicked() -> void:
	var tab: MessagesTab = _show_rooms()
	_right_click_on(tab, &"p2")
	tab.room_menu().choose("Create Chat Room")
	var panel: RoomCreatePanel = tab.create_panel()
	assert_true(panel.visible)
	assert_eq(panel.offered_ids(), [&"p1", &"p2"] as Array[StringName], "not you, and no desk traders")
	assert_eq(panel.ticked_ids(), [&"p2"] as Array[StringName])
	assert_false(tab.chat_with(&"p2") != null and tab.chat_with(&"p2").visible, "it stands in for the chats")


func test_the_create_panel_refuses_an_empty_name_without_asking() -> void:
	var tab: MessagesTab = _show_rooms()
	tab.show_create_room(&"p1")
	watch_signals(tab)
	tab.create_panel().create_button().pressed.emit()
	assert_ne(tab.create_panel().refusal_text(), "")
	assert_signal_not_emitted(tab, "room_create_requested")


func test_create_asks_with_the_name_and_the_ticked_players() -> void:
	var tab: MessagesTab = _show_rooms()
	tab.show_create_room(&"p1")
	tab.create_panel().box_for(&"p2").button_pressed = true
	tab.create_panel().name_field().text = "Bull pen"
	watch_signals(tab)
	tab.create_panel().create_button().pressed.emit()
	assert_signal_emitted_with_parameters(
		tab, "room_create_requested", ["Bull pen", [&"p1", &"p2"] as Array[StringName]]
	)


func test_offline_the_sessions_refusal_shows_on_the_create_panel() -> void:
	# The screen wiring end to end: a local session has no rooms.
	var tab: MessagesTab = _show_rooms()
	tab.show_create_room(&"p1")
	tab.create_panel().name_field().text = "Bull pen"
	tab.create_panel().create_button().pressed.emit()
	assert_eq(tab.create_panel().refusal_text(), GameSession.NO_ROOMS_OFFLINE)
	assert_true(tab.create_panel().visible, "kept open with what was typed")


func test_cancel_puts_the_chats_back() -> void:
	var tab: MessagesTab = _show_rooms()
	tab.open_chat(&"p1")
	tab.show_create_room(&"p1")
	assert_false(tab.chat_with(&"p1").visible)
	tab.create_panel().cancel_button().pressed.emit()
	assert_false(tab.create_panel().visible)
	assert_true(tab.chat_with(&"p1").visible)


func test_a_room_made_here_opens_when_it_arrives() -> void:
	var tab: MessagesTab = _show_rooms()
	tab.show_create_room(&"p1")
	assert_true(tab.show_room_result(""))
	assert_false(tab.create_panel().visible)
	_put_room(&"#r3", &"p1", [&"p1", &"p0"] as Array[StringName], "Somebody else's")
	assert_false(tab.open_chats().has(&"#r3"), "not one this player made")
	_put_room(&"#r4", &"p0", [&"p0", &"p1"] as Array[StringName], "Mine")
	assert_true(tab.open_chats().has(&"#r4"))


func test_a_room_chat_has_members_and_no_block_and_an_a_in_its_square() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p0", &"p1"] as Array[StringName], "Bull pen")
	tab.open_chat(&"#r1")
	var panel: ChatPanel = tab.chat_with(&"#r1")
	assert_eq(panel.title_text(), "Bull pen")
	assert_true(panel.members_button().visible)
	assert_true(panel.leave_button().visible)
	assert_eq(panel.leave_button().get_index(), panel.leave_button().get_parent().get_child_count() - 1, "on the far right")
	assert_false(panel.block_button().visible)
	assert_eq(panel.avatar_letter(), "A")
	tab.open_chat(&"p1")
	assert_false(tab.chat_with(&"p1").members_button().visible, "a player's chat has none")
	assert_false(tab.chat_with(&"p1").leave_button().visible)


func test_a_rooms_events_are_faint_plain_labels_in_the_owners_words() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0", &"p2"] as Array[StringName])
	var book: MessageBook = _session.messages()
	book.record_event(&"#r1", ChatRooms.Event.new(ChatRooms.EventKind.CREATED, &"p1"), false)
	book.record_event(&"#r1", ChatRooms.Event.new(ChatRooms.EventKind.INVITED, &"p1", &"p2"), false)
	book.record_event(&"#r1", ChatRooms.Event.new(ChatRooms.EventKind.JOINED, &"p2"), false)
	book.record_received(&"p1", "hello", &"#r1")
	tab.open_chat(&"#r1")
	var panel: ChatPanel = tab.chat_with(&"#r1")
	assert_eq(panel.line_texts(), PackedStringArray([
		"Ann created the room.", "Ann invited Bob.", "Bob has joined.", "Ann: hello",
	]))
	var controls: Array[Control] = panel.line_controls()
	for control: Control in controls:
		assert_true(control is Label, "every line a plain Label")
	assert_eq(controls[0].theme_type_variation, &"Faint")
	assert_ne(controls[3].theme_type_variation, &"Faint")


func test_every_event_kind_has_words() -> void:
	var names: Dictionary[StringName, String] = {&"p0": "Ann", &"p1": "Bob"}
	for kind: int in ChatRooms.EventKind.size():
		var text: String = ChatPanel.event_text(ChatRooms.Event.new(kind, &"p0", &"p1"), names)
		assert_true(text.ends_with("."), "kind %d: %s" % [kind, text])
		assert_false(text.contains("%"), "kind %d filled in" % kind)
	assert_eq(ChatPanel.event_text(ChatRooms.Event.new(ChatRooms.EventKind.REMOVED, &"p0", &"p1"), names), "Ann removed Bob.")
	assert_eq(ChatPanel.event_text(ChatRooms.Event.new(ChatRooms.EventKind.LEFT, &"p1"), names), "Bob left.")
	assert_eq(ChatPanel.event_text(ChatRooms.Event.new(ChatRooms.EventKind.HANDED_OVER, &"p0", &"p1"), names), "Bob is the Admin now.")


func test_the_members_panel_gives_the_creator_kick_and_invite() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p0", [&"p0", &"p1"] as Array[StringName])
	tab.open_chat(&"#r1")
	tab.chat_with(&"#r1").members_button().pressed.emit()
	var panel: RoomMembersPanel = tab.members_panel()
	assert_true(panel.visible)
	assert_true(tab.chat_with(&"#r1").visible, "a small box, not in place of the chat")
	var members: Array[RoomMemberRow] = panel.member_rows()
	assert_eq(members.size(), 2)
	assert_eq(members[0].action_text(), "", "nobody kicks themself")
	assert_eq(members[0].mark_text(), "Admin")
	assert_eq(members[1].action_text(), "KICK")
	assert_eq(members[1].mark_text(), "", "nobody else is marked")
	var others: Array[RoomMemberRow] = panel.other_rows()
	assert_eq(others.size(), 1)
	assert_eq(others[0].player_id(), &"p2")
	assert_eq(others[0].action_text(), "INVITE")


func test_a_member_who_is_not_the_creator_sees_no_kick_or_invite() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	tab.show_members(&"#r1")
	var rows: Array[RoomMemberRow] = tab.members_panel().member_rows()
	assert_eq(rows.size(), 2)
	for row: RoomMemberRow in rows:
		assert_eq(row.action_text(), "")
	assert_eq(rows[0].mark_text(), "Admin")
	assert_eq(rows[1].mark_text(), "", "not (you)")
	assert_eq(tab.members_panel().other_rows().size(), 0, "nobody to invite")


func test_kick_invite_and_leave_room_ask_for_the_right_room_and_player() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p0", [&"p0", &"p1"] as Array[StringName])
	tab.show_members(&"#r1")
	watch_signals(tab)
	tab.members_panel().member_rows()[1].action_button().pressed.emit()
	tab.members_panel().other_rows()[0].action_button().pressed.emit()
	tab.chat_with(&"#r1").leave_button().pressed.emit()
	assert_signal_emitted_with_parameters(tab, "room_kick_requested", [&"#r1", &"p1"])
	assert_signal_emitted_with_parameters(tab, "room_invite_requested", [&"#r1", &"p2"])
	assert_signal_emitted_with_parameters(tab, "room_leave_requested", [&"#r1"])


func test_the_members_panel_follows_the_room_as_it_changes() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p0", [&"p0", &"p1"] as Array[StringName])
	tab.show_members(&"#r1")
	_put_room(&"#r1", &"p0", [&"p0", &"p1", &"p2"] as Array[StringName])
	assert_eq(tab.members_panel().member_rows().size(), 3)
	assert_eq(tab.members_panel().other_rows().size(), 0)


func test_leaving_or_being_removed_closes_the_rooms_chat_and_panel() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	tab.open_chat(&"#r1")
	tab.show_members(&"#r1")
	_session.messages().forget_room(&"#r1")
	assert_false(tab.open_chats().has(&"#r1"))
	assert_false(tab.members_panel().visible)
	assert_null(tab.player_button(&"#r1"))
	assert_null(tab.rooms_heading())


func test_leave_room_in_the_menu_asks_to_leave() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	_right_click_on(tab, &"#r1")
	watch_signals(tab)
	tab.room_menu().choose("Leave Room")
	assert_signal_emitted_with_parameters(tab, "room_leave_requested", [&"#r1"])


func test_members_lights_while_its_box_is_open() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	tab.open_chat(&"#r1")
	var button: Button = tab.chat_with(&"#r1").members_button()
	assert_false(button.button_pressed)
	button.pressed.emit()
	assert_true(button.button_pressed)
	tab.members_panel().close_button().pressed.emit()
	assert_false(tab.members_panel().visible)
	assert_false(button.button_pressed)


func test_a_click_outside_the_members_box_closes_it() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	tab.show_members(&"#r1")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	tab.members_panel()._on_gui_input(click)
	assert_false(tab.members_panel().visible)
	assert_false(tab.chat_with(&"#r1").members_button().button_pressed)


func test_members_from_the_menu_opens_the_rooms_chat_with_the_box_under_it() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	_right_click_on(tab, &"#r1")
	tab.room_menu().choose("Members...")
	assert_true(tab.open_chats().has(&"#r1"))
	assert_true(tab.members_panel().visible)
	assert_true(tab.chat_with(&"#r1").members_button().button_pressed)


func test_a_right_click_on_a_rooms_bar_offers_leaving() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	tab.open_chat(&"#r1")
	tab.chat_with(&"#r1")._on_header_gui_input(_right_click())
	assert_true(tab.room_menu().visible)
	assert_eq(tab.room_menu().captions(), PackedStringArray(["Leave Room"]))
	watch_signals(tab)
	tab.room_menu().choose("Leave Room")
	assert_signal_emitted_with_parameters(tab, "room_leave_requested", [&"#r1"])


func test_a_right_click_on_a_players_bar_offers_nothing() -> void:
	var tab: MessagesTab = _show_rooms()
	tab.open_chat(&"p1")
	tab.chat_with(&"p1")._on_header_gui_input(_right_click())
	assert_false(tab.room_menu().visible)


func test_the_members_boxs_buttons_are_one_width() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p0", [&"p0", &"p1"] as Array[StringName])
	tab.show_members(&"#r1")
	var buttons: Array[Button] = tab.members_panel().buttons()
	assert_eq(buttons.size(), 3, "CLOSE, KICK and INVITE")
	for button: Button in buttons:
		assert_eq(button.get_combined_minimum_size().x, buttons[0].get_combined_minimum_size().x, button.text)


func test_a_rooms_leave_button_says_leave() -> void:
	var tab: MessagesTab = _show_rooms()
	_put_room(&"#r1", &"p1", [&"p1", &"p0"] as Array[StringName])
	tab.open_chat(&"#r1")
	assert_eq(tab.chat_with(&"#r1").leave_button().text, "LEAVE")


func test_block_and_unblock_in_a_players_menu() -> void:
	var tab: MessagesTab = _show_rooms()
	_right_click_on(tab, &"p1")
	tab.room_menu().choose("Block")
	assert_true(_session.messages().is_blocked(&"p1"))
	_right_click_on(tab, &"p1")
	assert_eq(tab.room_menu().captions(), PackedStringArray(["Open Chat", "Create Chat Room", "Unblock"]))
	tab.room_menu().choose("Unblock")
	assert_false(_session.messages().is_blocked(&"p1"))


func test_no_block_in_the_menu_for_yourself_or_a_trader() -> void:
	var tab: MessagesTab = _show_rooms()
	_right_click_on(tab, &"p0")
	assert_eq(tab.room_menu().captions(), PackedStringArray(["Open Chat", "Create Chat Room"]))
	var trader_id: StringName = _session.state().market.desk.traders[0].id
	_right_click_on(tab, trader_id)
	assert_false(tab.room_menu().captions().has("Block"))
	_right_click_on(tab, MessageRules.ALL_PLAYERS)
	assert_false(tab.room_menu().captions().has("Block"))

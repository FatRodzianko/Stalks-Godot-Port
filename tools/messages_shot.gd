extends Control
## Renders the StalkleHeads MESSAGES tab (decisions.md D192) so its layout can
## be looked at: a seeded three-player local match - "You", "Ann" and "Bob" -
## with messages written straight into this machine's book, since a local game
## has nobody else to send them.
##
## Runs the real game with Movie Maker, as tools/loan_shot.gd explains. From
## the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     $dir = "$env:TEMP\messages_frames"
##     New-Item -ItemType Directory -Force $dir | Out-Null
##     & $g --path . res://tools/messages_shot.tscn --write-movie "$dir\f.png" `
##          --quit-after 75 --fixed-fps 10
##
## Frames: 6, the Exchange tab with the MESSAGES dot lit; 11, the Messages tab
## with no chat open; 16, the chat with Ann (long enough to scroll, and lines
## that look like markup and a network path, drawn as plain text); 21, Ann and
## your notes side by side; 26, Bob opened, replacing the notes because Ann was
## used more recently; 31, Bob blocked (BLOCK? pressed); 36, the ALL PLAYERS room
## opened in place of Bob; 41, the first desk trader's chat after two
## questions, its replies drawn and no BLOCK?, with the DESK heading and the
## traders under the players (D261); 46, that chat's suggested messages open
## (D263); 51, a chat room (D281) in the list under CHAT ROOMS and open, with
## its event lines and MEMBERS; 56, the right-click menu on Bob; 61, the
## create panel from it, Bob ticked; 66, the room's MEMBERS box, lit; 71,
## the menu from a right-click on the room's bar. A local
## game has no rooms, so the room is written into the book as the host would
## send it, and the controls are turned on by hand. A developer tool:
## `tools/` is not exported.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

var _stage: Stage
var _frames: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage = StageScene.instantiate()
	add_child(_stage)

	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 3
	settings.rng_seed = 777
	var main: Main = _stage.game()
	var library: ContentLibrary = MatchSetup.load_library(settings.mode)
	main._mount_session(LocalSession.create(settings, library, ["You", "Ann", "Bob"]))
	main.session().trader_reply_delay_sec = 0.0
	main.session().trader_typing_sec_per_character = 0.0
	main._show_gameplay()


func _process(_delta: float) -> void:
	_frames += 1
	var screen: GameplayScreen = _stage.game().current_screen() as GameplayScreen
	if screen == null:
		return
	var session: GameSession = _stage.game().session()
	var tabs: MarketTabs = screen.market_tabs()
	if tabs == null:
		return
	var book: MessageBook = session.messages()
	match _frames:
		3:
			if screen.news_panel() != null:
				screen.news_panel().close()
			for index: int in 14:
				book.record_received(&"p1", "Line %d of a long conversation." % (index + 1))
				book.record_sent(&"p0", &"p1", "Reply %d." % (index + 1))
			book.record_received(&"p1", "[url=https://example.com]click me[/url] [b]bold?[/b]")
			book.record_received(&"p1", "\\\\server\\share\\file.txt and file://c:/windows")
			book.record_received(&"p1", "<(' ')>  :-)  " + "x".repeat(60))
			book.record_received(&"p2", "Selling everything next year.")
			book.record_received(&"p1", "Anyone buying the index?", MessageRules.ALL_PLAYERS)
			book.record_received(&"p2", "Not me.", MessageRules.ALL_PLAYERS)
		8:
			tabs.select_tab(MarketTabs.Tab.MESSAGES)
		13:
			tabs.messages_tab().open_chat(&"p1")
		18:
			tabs.messages_tab().open_chat(&"p0")
			session.send_message(&"p0", "Buy the bakery if it dips.")
			tabs.messages_tab().open_chat(&"p1")
		23:
			tabs.messages_tab().open_chat(&"p2")
		28:
			tabs.messages_tab().chat_with(&"p2").block_button().pressed.emit()
		33:
			tabs.messages_tab().open_chat(&"p1")
			tabs.messages_tab().open_chat(MessageRules.ALL_PLAYERS)
		38:
			var trader_id: StringName = session.state().market.desk.traders[0].id
			tabs.messages_tab().open_chat(trader_id)
			session.send_message(trader_id, "hi")
			session.send_message(trader_id, "what do you own?")
		43:
			var first_id: StringName = session.state().market.desk.traders[0].id
			tabs.messages_tab().chat_with(first_id).open_suggestions()
		48:
			var room := ChatRooms.Room.new()
			room.id = &"#r1"
			room.name = "Bakery watchers"
			room.creator_id = &"p0"
			room.members = [&"p0", &"p1"] as Array[StringName]
			book.set_room(room)
			book.record_event(&"#r1", ChatRooms.Event.new(ChatRooms.EventKind.CREATED, &"p0"), true)
			book.record_event(&"#r1", ChatRooms.Event.new(ChatRooms.EventKind.JOINED, &"p1"), true)
			book.record_received(&"p1", "It dipped. Buying.", &"#r1")
			var tab: MessagesTab = tabs.messages_tab()
			tab.set_rooms_enabled(true)
			tab.open_chat(&"p1")
			tab.open_chat(&"#r1")
		53:
			var bob: Button = tabs.messages_tab().player_button(&"p2")
			var at: Vector2 = bob.get_global_rect().get_center()
			tabs.messages_tab().open_room_menu(&"p2", at)
		58:
			tabs.messages_tab().room_menu().choose("Create Chat Room")
			tabs.messages_tab().create_panel().name_field().text = "Index fund club"
		63:
			tabs.messages_tab().create_panel().cancel_button().pressed.emit()
			tabs.messages_tab().show_members(&"#r1")
		68:
			tabs.messages_tab().members_panel().close()
			var bar: ChatPanel = tabs.messages_tab().chat_with(&"#r1")
			var on_bar: Vector2 = bar.title_label().get_global_rect().get_center()
			bar.room_menu_requested.emit(&"#r1", on_bar)

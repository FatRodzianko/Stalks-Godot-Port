class_name GameplayScreen
extends MarginContainer
## The playing screen.
##
## Layout follows the original game — three columns of Available Stalks, Your
## Stats + Your Stalks, and Player Rankings, with the year and special event
## across the top and messages plus the ready control along the bottom. See
## docs/ui-reference.md, which is read from the original's scene and prefabs.
##
## Construction does NOT follow the original: this holds no rules and owns no
## state. It reads from a GameSession to render and turns clicks into `request_*`
## calls. See docs/architecture.md §6.
##
## Tests inject a session with `setup()`. Run directly it builds a default solo
## game so the screen is never empty.


const StalkRowScene: PackedScene = preload("res://src/ui/widgets/stalk_row.tscn")
const HoldingRowScene: PackedScene = preload("res://src/ui/widgets/holding_row.tscn")
const RankingRowScene: PackedScene = preload("res://src/ui/widgets/ranking_row.tscn")
const LoanPanelScene: PackedScene = preload("res://src/ui/widgets/loan_panel.tscn")
const ConfirmPanelScene: PackedScene = preload("res://src/ui/widgets/confirm_panel.tscn")
const NewsPanelScene: PackedScene = preload("res://src/ui/widgets/news_panel.tscn")
const StalkPanelScene: PackedScene = preload("res://src/ui/widgets/stalk_panel.tscn")
const MarketTabsScene: PackedScene = preload("res://src/ui/screens/stalkleheads/market_tabs.tscn")
const YearDigestScene: PackedScene = preload("res://src/ui/widgets/year_digest_panel.tscn")
const WipeOutPanelScene: PackedScene = preload("res://src/ui/widgets/wipe_out_panel.tscn")
const MarginSalePanelScene: PackedScene = preload("res://src/ui/widgets/margin_sale_panel.tscn")

const MESSAGE_SECONDS: float = 5.0

## The widest the year can read, which the year box is made to hold
## (`_mirror_bars`).
const WIDEST_YEAR: String = "Year: 99/99"

## The words READY's wipe-out question shows in red (owner, manual run of AU).
const WIPED_OUT_WARNING: String = "You will be wiped out"

## The greyed BUY's tooltip with margin on and the switch off: the cost, then cash.
const SWITCH_HINT: String = (
	"This BUY costs %s, but you only have %s in cash. "
	+ "Tick the \"Buy on margin\" option in the MARGIN menu to enable buying on margin."
)

signal match_finished(winners: Array[StringName])

## The player is done looking at the finished board and wants the result
## screen back. Only ever emitted while `show_as_final_board` is in force.
signal results_requested

## The connection ended while the match was running - the host quit, or this
## client was dropped. Carries text to show the player on the way out.
signal connection_ended(reason: String)

@onready var _year_label: Label = %YearLabel
@onready var _mood_label: Label = %MoodLabel
@onready var _event_flavour: ScrollingLabel = %EventFlavour
@onready var _event_panel: PanelContainer = %EventPanel
@onready var _event_effect: EffectLine = %EventEffectLine
@onready var _yeehaw_button: Button = %YeehawButton
@onready var _yeehaw_note: Label = %YeehawNote
@onready var _cash_label: Label = %CashLabel
@onready var _net_worth_label: Label = %NetWorthLabel
@onready var _loan_row: HBoxContainer = %LoanRow
@onready var _loan_owed_label: Label = %LoanOwedLabel
@onready var _board_header_slot: MarginContainer = %BoardHeaderSlot
@onready var _holdings_header_slot: MarginContainer = %HoldingsHeaderSlot
@onready var _ranking_header_slot: MarginContainer = %RankingHeaderSlot
@onready var _stalk_scroll: ScrollContainer = %StalkScroll
@onready var _holding_scroll: ScrollContainer = %HoldingScroll
@onready var _ranking_scroll: ScrollContainer = %RankingScroll
@onready var _stalk_list: VBoxContainer = %StalkList
@onready var _holding_list: VBoxContainer = %HoldingList
@onready var _holdings_empty: Label = %HoldingsEmpty
@onready var _ranking_list: VBoxContainer = %RankingList
@onready var _info_label: Label = %InfoLabel
@onready var _error_label: Label = %ErrorLabel
@onready var _loan_box: VBoxContainer = %LoanBox
@onready var _year_panel: PanelContainer = %YearPanel
@onready var _year_box: VBoxContainer = %YearBox
@onready var _yeehaw_panel: PanelContainer = %YeehawPanel
@onready var _bottom_bar: PanelContainer = %BottomBar
@onready var _loan_frame: PanelContainer = %LoanFrame
@onready var _messages_frame: PanelContainer = %MessagesFrame
@onready var _ready_frame: PanelContainer = %ReadyFrame
@onready var _loan_button: Button = %LoanButton
@onready var _loan_min_label: Label = %LoanMinLabel
@onready var _loan_nag: Label = %LoanNag
@onready var _boards: HBoxContainer = %Boards
@onready var _market_slot: VBoxContainer = %MarketSlot
## True when this screen is being shown *after* the match, as something to
## look over rather than play. See `show_as_final_board`.
var _viewing_final_board: bool = false

@onready var _ready_button: Button = %ReadyButton
@onready var _message_timer: Timer = %MessageTimer

var _session: GameSession

## Steam portraits for the MESSAGES tab's bars (D277). Null without Steam.
var _avatars: AvatarCache

## The same session, narrowed. Both may be null in a solo game; at most one is
## ever set. They exist only for the two things that differ between the ends of
## a connection - being dropped, and being told somebody else was.
var _host: HostSession
var _client: ClientSession

var _stalk_rows: Dictionary[StringName, StalkRow] = {}
## The HOLDINGS rows, by stalk id. Kept between refreshes, like `_stalk_rows`,
## so a quantity half-typed into SELL survives somebody else's trade (D54, D349).
var _holding_rows: Dictionary[StringName, HoldingRow] = {}
var _loan_panel: LoanPanel
var _confirm_panel: ConfirmPanel

## The question a BUY that would borrow on margin asks first (decisions.md
## D268). Its own panel rather than `_confirm_panel`, whose two answers already
## mean "ready" and "pay first".
var _margin_buy_confirm: ConfirmPanel

## **Buy on margin**, the switch in the margin account dialog (D268). Off at
## the start of every match, whatever was chosen in the last one: it lives on
## this screen, which every match builds afresh, and nowhere else. Sent with
## each BUY as `allow_borrow`; the host never borrows without it.
var _buy_on_margin: bool = false

## The BUY waiting on `_margin_buy_confirm`'s answer.
var _pending_margin_buy_id: StringName = &""
var _pending_margin_buy_shares: int = 0

## The year's news, put in front of the player when the year turns.
var _news_panel: NewsPanel

## The direction the strip's effect line is colored by, 0 for none. Kept so
## the news panel colors its effect line the same way (decisions.md D398).
var _event_change: int = 0
## The parts of the event box the mouse is on now: the box, the text in it.
## The box is lit while there is any (D426).
var _event_parts_under_mouse: Dictionary[Control, bool] = {}

## YOU WERE WIPED OUT (D274). Built the first time it is needed, so it is
## added after the news and sits in front of it.
var _wipe_out_panel: WipeOutPanel

## What a margin call sold for the player, after the year (D312). Built the
## first time it is needed.
var _margin_sale_panel: MarginSalePanel

## A company's details, opened by clicking its row.
var _stalk_panel: StalkPanel

## **A StalkleHeads match's four tabs, in place of the three boards**, or null in
## a base-game match. Built the first time the state has a market, and never in
## a match without one, so the base game's screen is exactly what it was
## (docs/stalkleheads-design.md section 7, decisions.md D180).
var _market_tabs: MarketTabs

## The year in review, shown inside the news panel in a StalkleHeads match
## (design section 6.3). Null in a base-game match.
var _year_digest: YearDigestPanel

## Whether the transient message line is currently showing a refusal rather than
## a piece of news. Only a refusal is cleared by a state change.
## Which year's event the strip is currently showing, or -1 for none.
##
## **The strip is rebuilt from state, so it needs to know when not to be.**
## `refresh()` runs on every broadcast - every trade anybody makes - and
## re-setting the text would snatch a long description back to its first line
## under a player in the middle of reading it. The year is what changes when
## there is genuinely something new to show. See docs/decisions.md D121.
var _shown_event_year: int = -1

var _message_is_error: bool = false

## What the player last asked the loan panel to do, while the answer is still
## outstanding. Empty when nothing is pending. A client waits a round trip for
## this, which is why it is a flag rather than a return value.
var _pending_loan_action: StringName = &""

## This player's holdings as last seen, so a change can be told to the trader
## chat as a trade (`GameSession.note_own_trade`, D261). Taken again after every
## year, so a split or a bankruptcy is never mistaken for a trade.
var _my_shares: Dictionary[StringName, int] = {}


func _ready() -> void:
	_ready_button.pressed.connect(_on_ready_pressed)
	_loan_button.pressed.connect(_on_loan_button_pressed)
	_yeehaw_button.pressed.connect(_on_yeehaw_pressed)
	_message_timer.timeout.connect(_clear_error)
	_message_timer.wait_time = MESSAGE_SECONDS
	_message_timer.one_shot = true

	_build_headers()
	_reserve_bottom_bar_height()
	_reserve_yeehaw_note_height()
	_reserve_event_flavour_height()

	if _session == null:
		_session = _build_default_session()
	_attach(_session)


## `avatars` is the shared Steam portrait cache (D277), null without Steam and
## in tests; only the MESSAGES tab uses it.
func setup(session: GameSession, avatars: AvatarCache = null) -> void:
	_session = session
	_avatars = avatars
	_host = session as HostSession
	_client = session as ClientSession
	if is_node_ready():
		_attach(session)


func session() -> GameSession:
	return _session


## Shows this board as a finished one: something to look over rather than play.
##
## The original let you dismiss its winner panel and study the final board —
## prices, your holdings, the rankings as they ended — and the port's result
## screen had replaced that with a summary (audit 17.9). This is how the board
## comes back.
##
## Nothing is disabled here, because nothing needs to be: trading is already
## refused once the year counter passes the limit, and the loan panels hide
## themselves at game over. The only change is that the bottom bar's button
## becomes the way back instead of saying "Game Over" at you.
func show_as_final_board() -> void:
	_viewing_final_board = true
	if is_node_ready():
		refresh()


func _build_default_session() -> GameSession:
	var library: ContentLibrary = ContentLibrary.load_from()
	if not library.is_valid():
		for error: String in library.errors:
			push_error("Content error: %s" % error)

	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true

	var session: LocalSession = LocalSession.create(settings, library)
	add_child(session)
	return session


func _attach(session: GameSession) -> void:
	if session == null:
		return
	if not session.year_resolved.is_connected(_on_year_resolved):
		session.year_resolved.connect(_on_year_resolved)
		session.player_changed.connect(_on_player_changed)
		session.action_rejected.connect(_on_action_rejected)
		session.game_over.connect(_on_game_over)
		session.yeehaw_requested.connect(_on_yeehaw_requested)
		session.yeehaw_given.connect(_on_yeehaw_given)
		# Without this the board does not move when anybody readies up. In a solo
		# game the year advances instantly so it never showed; in a networked one
		# it made the whole screen look dead while it waited.
		session.ready_state_changed.connect(_on_ready_state_changed)
		# **The final board is a place a finished match is read from too.** A
		# player who pressed View board would otherwise be the one person not
		# told that somebody wants another game. See decisions.md D124.
		session.rematch_offered.connect(refresh)
		# A final board on a client turns out to be a match being played on
		# (D332): the bar says so and its button still leads back to Play On.
		session.match_continued.connect(refresh)
		session.play_on_requested.connect(_on_play_on_requested)
		session.rematch_requested.connect(_on_rematch_requested)
		_remember_my_shares(session)

	# Losing the host mid-match used to show nothing at all: the screen stayed
	# up and every button answered "Not connected." See docs/decisions.md D61.
	if _client != null and not _client.connection_lost.is_connected(_on_connection_lost):
		_client.connection_lost.connect(_on_connection_lost)
	if _host != null and not _host.player_left.is_connected(_on_player_left):
		_host.player_left.connect(_on_player_left)
	# **And the other direction.** A player coming back is as much a change to
	# the board as one leaving, and the host hears about it only through this
	# signal: `_broadcast_state` skips the host's own peer, so nothing else
	# redraws its rankings. See docs/decisions.md D120.
	if _host != null and not _host.player_joined.is_connected(_on_player_joined):
		_host.player_joined.connect(_on_player_joined)

	_build_stalk_rows()
	_buy_on_margin = false
	_build_loan_panel()
	_loan_panel.set_buy_on_margin(false)
	_build_confirm_panel()
	_build_news_panel()
	_build_stalk_panel()
	_mirror_bars()
	_ensure_market_tabs()
	_event_flavour.more_requested.connect(_on_more_requested)
	_reset_event_panel()
	refresh()



## Stops listening the moment this screen leaves the tree.
##
## The same crash fix as on the lobby screen, for the same reason: `Main` swaps
## screens with `remove_child` plus a deferred `queue_free`, so without this a
## replaced screen still reacts to the next session signal and rebuilds rows
## outside the tree, where their `@onready` nodes stay null. The lobby hit this
## for real; this screen has the identical exposure when the match ends.
func _detach() -> void:
	if _session == null:
		return
	if not _session.year_resolved.is_connected(_on_year_resolved):
		return
	_session.year_resolved.disconnect(_on_year_resolved)
	_session.player_changed.disconnect(_on_player_changed)
	_session.action_rejected.disconnect(_on_action_rejected)
	_session.game_over.disconnect(_on_game_over)
	_session.yeehaw_requested.disconnect(_on_yeehaw_requested)
	_session.yeehaw_given.disconnect(_on_yeehaw_given)
	_session.ready_state_changed.disconnect(_on_ready_state_changed)
	_session.rematch_offered.disconnect(refresh)
	_session.match_continued.disconnect(refresh)
	_session.play_on_requested.disconnect(_on_play_on_requested)
	_session.rematch_requested.disconnect(_on_rematch_requested)
	if _session.messages().changed.is_connected(_on_messages_changed):
		_session.messages().changed.disconnect(_on_messages_changed)
	if _session.music_changed.is_connected(_on_music_changed):
		_session.music_changed.disconnect(_on_music_changed)
	if _client != null and _client.connection_lost.is_connected(_on_connection_lost):
		_client.connection_lost.disconnect(_on_connection_lost)
	if _host != null and _host.player_left.is_connected(_on_player_left):
		_host.player_left.disconnect(_on_player_left)
	if _host != null and _host.player_joined.is_connected(_on_player_joined):
		_host.player_joined.disconnect(_on_player_joined)


func _exit_tree() -> void:
	_detach()


# ----------------------------------------------------------------- construction

## Each board's column header is its row widget in header mode, so the columns
## cannot drift out of alignment. See docs/decisions.md D36.
func _build_headers() -> void:
	var stalk_header: StalkRow = StalkRowScene.instantiate()
	_board_header_slot.add_child(stalk_header)
	stalk_header.configure_as_header()

	var holding_header: HoldingRow = HoldingRowScene.instantiate()
	_holdings_header_slot.add_child(holding_header)
	holding_header.configure_as_header()

	var ranking_header: RankingRow = RankingRowScene.instantiate()
	_ranking_header_slot.add_child(ranking_header)
	ranking_header.configure_as_header()

	# Headers sit outside their scroll containers so they stay put while the list
	# scrolls, which also means they are not narrowed by the scrollbar the list
	# reserves. Every scroll reserves its bar's width even while the bar is hidden
	# (SCROLL_MODE_RESERVE, D174) and each header is inset by exactly that width.
	_inset_header_for_scrollbar(_board_header_slot, _stalk_scroll)
	_inset_header_for_scrollbar(_holdings_header_slot, _holding_scroll)
	_inset_header_for_scrollbar(_ranking_header_slot, _ranking_scroll)


## Pins the bottom bar to one height for the whole match.
##
## It used to grow and shrink. The year-0 explanation is long enough to wrap
## onto a second line, later messages fit on one, and the loan reminder came
## and went - so the bar changed height several times a game and dragged the
## boards above it up and down with it.
##
## The fix is to reserve the tallest it can ever be: the reminder keeps its line
## whether or not it has anything to say, and the message label keeps room for
## both of the lines it is allowed. The refusal line below them is capped at one
## line already, so with those two pinned the total cannot move.
##
## The number comes from the theme rather than being written down as a pixel
## count, so changing the font cannot quietly break this again.
## Holds the note's line under the yeehaw button whether or not it says
## anything.
##
## The note is blank in a one-player game, says "needs other players" when
## there are not enough, and carries the asker's name when somebody wants one.
## Without a reserved line the top bar changes height as those come and go,
## which is the same fault as the corner changing width - just in the other
## axis.
##
## Computed from the theme rather than written down, like
## `_reserve_bottom_bar_height` above it, so changing the font does not quietly
## reintroduce the jump.
## Holds three lines for the special event's description, always.
##
## **Three, not two, and the number came from counting.** Measured across all
## ninety events in the content: twenty-one need one line, forty-nine need two,
## seventeen need three, two need four and one needs five. At two the longest
## fifth of the game's writing was being cut off mid-sentence, which is what
## was reported from play on 2026-11-17.
##
## Three covers eighty-seven of the ninety. The remaining three are still
## clipped, which is a content question rather than a layout one - the texts
## are 170 characters and up.
##
## **Reserved rather than allowed to grow**, for the reason D63 gives about the
## bottom bar: a panel that is tall only when it has a lot to say shoves
## everything below it up and down as the years pass. D63 also says what to do
## instead, and this is it - raise the reserve, do not make it conditional.
func _reserve_event_flavour_height() -> void:
	var line_height: int = _event_flavour.get_theme_font("normal_font").get_height(
		_event_flavour.get_theme_font_size("normal_font_size")
	)
	var spacing: int = 0
	if _event_flavour.has_theme_constant("line_separation"):
		spacing = _event_flavour.get_theme_constant("line_separation")
	_event_flavour.custom_minimum_size.y = (
		(line_height + spacing) * _event_flavour.max_lines_visible
	)


func _reserve_yeehaw_note_height() -> void:
	ReservedLines.reserve(_yeehaw_note)


func _reserve_bottom_bar_height() -> void:
	ReservedLines.reserve(_info_label)


func _inset_header_for_scrollbar(slot: MarginContainer, scroll: ScrollContainer) -> void:
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var width: int = int(bar.get_combined_minimum_size().x) if bar != null else 0
	slot.add_theme_constant_override("margin_right", width)


func _build_stalk_rows() -> void:
	_clear_children(_stalk_list)
	_stalk_rows.clear()

	for stalk: StalkState in _session.state().stalks:
		var row: StalkRow = StalkRowScene.instantiate()
		_stalk_list.add_child(row)
		row.display(stalk)
		row.buy_requested.connect(_on_buy_requested)
		row.amount_changed.connect(_on_buy_amount_changed)
		row.info_requested.connect(show_stalk_details)
		_stalk_rows[stalk.id] = row


## The confirmation overlay, used for ending a year with a loan payment due.
## Built once and reused; it holds no state of its own between questions.
## The news panel is built once and reused, and added last so it sits in front
## of the board and the loan panel alike.
func _build_news_panel() -> void:
	if _news_panel != null:
		return
	_news_panel = NewsPanelScene.instantiate()
	add_child(_news_panel)


## The year's news. For tests.
func news_panel() -> NewsPanel:
	return _news_panel


## The year the local player was wiped out on margin: say so, in front of the
## news, with the figures that did it (D274). A bare "WIPED OUT" in the news
## left the player blind to why.
func _report_a_wipe_out(result: YearResult) -> void:
	var change: MarginYearChange = result.margin_change_for(_session.local_player_id())
	if change == null or not change.wiped_out:
		return
	if _wipe_out_panel == null:
		_wipe_out_panel = WipeOutPanelScene.instantiate()
		add_child(_wipe_out_panel)
	move_child(_wipe_out_panel, -1)
	_wipe_out_panel.show_report(change, _session.state())


## The year a margin call the local player did not cover sold stalks for them:
## say what, in front of the news (D312). From the year's record as it reached
## this machine, so a client shows the host's sale, never one of its own. Before
## the wipe-out report, so a year that does both puts the wipe-out in front.
func _report_a_margin_sale(result: YearResult) -> void:
	var change: MarginYearChange = result.margin_change_for(_session.local_player_id())
	if change == null or change.forced_sales.is_empty():
		return
	if not MarginSalePanel.is_wanted():
		return
	if _margin_sale_panel == null:
		_margin_sale_panel = MarginSalePanelScene.instantiate()
		add_child(_margin_sale_panel)
	move_child(_margin_sale_panel, -1)
	_margin_sale_panel.show_report(change, _session.state())


## The margin sale report, or null before one was needed. For tests.
func margin_sale_panel() -> MarginSalePanel:
	return _margin_sale_panel


## The wipe-out report, or null before one was needed. For tests.
func wipe_out_panel() -> WipeOutPanel:
	return _wipe_out_panel


## The top and bottom bars mirror each other (decisions.md D371, and D381 for
## the base game): three framed boxes each, the left ones one width and the right ones
## one width, so the middle boxes start and end together.
##
## - **The year box is a set width**, the widest year there can be at its
##   size, so the headline beside it never moves as the years pass. Its text
##   is smaller here (`YearHeading`), which gives the headline the room.
## - **The bottom bar's one frame becomes three**: the bar itself goes
##   unframed and its three parts, unframed in the scene, take the ordinary
##   frame. What is in them and the lines they reserve (D63) are
##   not touched; the heights of the two bars stay different for that reason.
##
## Both games run this, once, from `setup`. The left box holds the loan button
## and stays when the button is hidden, as it mirrors the year box above it; in
## a match with no loans and no margin it is an empty box.
func _mirror_bars() -> void:
	_year_label.theme_type_variation = &"YearHeading"
	_year_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_year_label.clip_text = true
	_year_box.alignment = BoxContainer.ALIGNMENT_CENTER
	var frame: StyleBox = _year_panel.get_theme_stylebox(&"panel")
	var font: Font = _year_label.get_theme_font(&"font")
	var font_size: int = _year_label.get_theme_font_size(&"font_size")
	var text_width: float = font.get_string_size(WIDEST_YEAR, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var left: float = ceilf(text_width) + frame.get_margin(SIDE_LEFT) + frame.get_margin(SIDE_RIGHT)
	_year_panel.custom_minimum_size.x = left
	_bottom_bar.theme_type_variation = &"Unframed"
	for panel: PanelContainer in [_loan_frame, _messages_frame, _ready_frame]:
		panel.theme_type_variation = &""
	_loan_frame.custom_minimum_size.x = left
	_loan_frame.visible = true
	_ready_frame.custom_minimum_size.x = _yeehaw_panel.custom_minimum_size.x


## Puts the StalkleHeads tabs where the boards were, the first time the match
## has a market (`GameState.market`).
##
## **Asked of the state, not of the settings**, and asked once. The market is
## what the tabs draw from, so its presence is the precise condition; and once
## the tabs exist nothing asks again, so nothing during a match keeps asking
## which game it is (decisions.md D171, D180). A client may build this screen
## before the host's first snapshot has given it a market, so `refresh` calls
## this until it has.
func _ensure_market_tabs() -> void:
	if _market_tabs != null or _session == null:
		return
	var game: GameState = _session.state()
	if game == null or game.market == null:
		return
	_boards.visible = false
	_market_slot.visible = true
	_market_tabs = MarketTabsScene.instantiate()
	_market_slot.add_child(_market_tabs)
	_market_tabs.build(game)
	_market_tabs.set_trade_checks(_why_not_buy_mine, _why_not_sell_mine)
	_market_tabs.buy_requested.connect(_on_buy_requested)
	_market_tabs.sell_requested.connect(_on_sell_requested)
	# HOLDINGS' REPAY line repays as the MARGIN dialog's Repay does (D274).
	_market_tabs.repay_requested.connect(_on_payment_requested)
	# Private messages (decisions.md D192): the tab shows the session's book
	# and hands back what the player typed.
	_market_tabs.set_message_book(_session.messages())
	_market_tabs.set_avatars(_avatars)
	_market_tabs.message_submitted.connect(_on_message_submitted)
	# Chat rooms (D281): only where there are other machines to share one.
	var messages_tab: MessagesTab = _market_tabs.messages_tab()
	messages_tab.set_rooms_enabled(_session.has_chat_rooms())
	# The shared music player (docs/music-player-plan.md, D291): the tab draws
	# the session's deck and every control goes back through the session.
	_market_tabs.set_music(_session.music(), _session.music_now_msec)
	_market_tabs.music_requested.connect(_on_music_requested)
	if not _session.music_changed.is_connected(_on_music_changed):
		_session.music_changed.connect(_on_music_changed)
	messages_tab.room_create_requested.connect(_on_room_create_requested)
	messages_tab.room_invite_requested.connect(_on_room_invite_requested)
	messages_tab.room_kick_requested.connect(_on_room_kick_requested)
	messages_tab.room_leave_requested.connect(_on_room_leave_requested)
	if not _session.messages().changed.is_connected(_on_messages_changed):
		_session.messages().changed.connect(_on_messages_changed)
	# In StalkleHeads the year in review is in the news panel, so clicking the
	# year's event always opens it, ... MORE or not (decisions.md D183).
	_event_panel.gui_input.connect(_on_event_strip_input)
	_event_flavour.gui_input.connect(_on_event_strip_input)
	_event_panel.tooltip_text = "Click for the year in review"
	# It lights under the mouse, as a clickable row does, and keeps the plain
	# cursor (D426). The text inside takes the mouse too, so both report.
	for part: Control in [_event_panel, _event_flavour]:
		part.mouse_entered.connect(_on_event_strip_mouse_entered.bind(part))
		part.mouse_exited.connect(_on_event_strip_mouse_exited.bind(part))

	if _news_panel != null and _year_digest == null:
		_year_digest = YearDigestScene.instantiate()
		_news_panel.set_digest(_year_digest)
		_news_panel.set_header(_year_digest.title_row())
		_year_digest.company_requested.connect(_on_news_panel_company_requested)
		_news_panel.company_requested.connect(_on_news_panel_company_requested)
	_tell_market_tabs_the_event()


## A company named in the news panel was clicked, in its year in review (D345)
## or in what the news did (D444): close the news and open that company's page.
func _on_news_panel_company_requested(stalk_id: StringName) -> void:
	_news_panel.close()
	if _market_tabs != null:
		_market_tabs.show_company(stalk_id)


## A message typed on the Messages tab: sent through the session, which
## answers at once whether it went.
func _on_message_submitted(recipient_id: StringName, text: String) -> void:
	var reason: String = _session.send_message(recipient_id, text)
	_market_tabs.messages_tab().show_send_result(recipient_id, reason)


func _on_room_create_requested(room_name: String, invitee_ids: Array[StringName]) -> void:
	_show_room_result(_session.create_room(room_name, invitee_ids))


func _on_room_invite_requested(room_id: StringName, player_id: StringName) -> void:
	_show_room_result(_session.invite_to_room(room_id, player_id))


func _on_room_kick_requested(room_id: StringName, player_id: StringName) -> void:
	_show_room_result(_session.kick_from_room(room_id, player_id))


func _on_room_leave_requested(room_id: StringName) -> void:
	_show_room_result(_session.leave_room(room_id))


## The answer to a room request, on the panel that asked, or on the message
## line when none did (Leave Room from the right-click menu). A refusal from
## the host arrives later, as any rejection does.
func _show_room_result(reason: String) -> void:
	if not _market_tabs.messages_tab().show_room_result(reason):
		_show_error(reason)


## A control on the Music tab, passed to the session. A refusal is not shown:
## the only ones are an empty soundtrack, where the controls are already off,
## and a move the tab worked out wrong, which the host's order puts right.
func _on_music_requested(kind: int, track_id: StringName, value: int) -> void:
	_session.request_music(kind as GameSession.MusicRequest, track_id, value)


## Hands the deck over again rather than only redrawing, because a session
## can replace its deck (`use_soundtrack`).
func _on_music_changed() -> void:
	if _market_tabs != null:
		_market_tabs.set_music(_session.music(), _session.music_now_msec)


func _on_messages_changed() -> void:
	if _market_tabs != null:
		_market_tabs.refresh_messages()


## The StalkleHeads tabs, or null in a base-game match. For tests.
func market_tabs() -> MarketTabs:
	return _market_tabs


## The year in review inside the news panel, or null in a base-game match.
func year_digest() -> YearDigestPanel:
	return _year_digest


func _build_stalk_panel() -> void:
	if _stalk_panel != null:
		return
	_stalk_panel = StalkPanelScene.instantiate()
	add_child(_stalk_panel)


## A company's details. For tests.
func stalk_panel() -> StalkPanel:
	return _stalk_panel


## Opens a company's details, with the players currently holding it.
##
## **Names only.** The panel lists who is in a company and not how much they
## hold - a choice about what it is for, since D105 put the amounts on the wire
## too. `invests_in` is the question being asked, which is also why this gives
## the same answer offline and over the wire. See decisions.md D103 and D105.
func show_stalk_details(stalk_id: StringName) -> void:
	if _stalk_panel == null or _session == null:
		return
	var game: GameState = _session.state()
	var stalk: StalkState = game.stalk_by_id(stalk_id)
	if stalk == null:
		return

	var investors: PackedStringArray = []
	for player: PlayerState in game.players:
		if player.invests_in(stalk_id):
			investors.append(player.display_name)

	_stalk_panel.show_stalk(
		stalk.definition.display_name,
		stalk.definition.description,
		investors,
		stalk.definition.investors_are_anonymous,
	)


func _build_confirm_panel() -> void:
	if _confirm_panel != null:
		return
	_confirm_panel = ConfirmPanelScene.instantiate()
	add_child(_confirm_panel)
	_confirm_panel.confirmed.connect(_on_ready_confirmed)
	# Saying "pay first" should put the player where they can pay, not just
	# close the question and leave them to find the button themselves.
	_confirm_panel.cancelled.connect(_on_pay_first_chosen)

	_margin_buy_confirm = ConfirmPanelScene.instantiate()
	add_child(_margin_buy_confirm)
	_margin_buy_confirm.confirmed.connect(_on_margin_buy_confirmed)
	_margin_buy_confirm.cancelled.connect(_on_margin_buy_cancelled)


func _build_loan_panel() -> void:
	if _loan_panel != null:
		return
	_loan_panel = LoanPanelScene.instantiate()
	add_child(_loan_panel)
	_loan_panel.setup(_session)
	_loan_panel.borrow_requested.connect(_on_borrow_requested)
	_loan_panel.payment_requested.connect(_on_payment_requested)
	_loan_panel.buy_on_margin_toggled.connect(_on_loan_panel_buy_on_margin_toggled)
	_loan_panel.hide_panel()


## Empties a container synchronously. `queue_free()` alone defers to the end of
## the frame, leaving freed rows as children for the rest of the call.
func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


# -------------------------------------------------------------------- rendering

func refresh() -> void:
	if _session == null or _session.state() == null:
		return

	var game: GameState = _session.state()
	var player: PlayerState = game.player_by_id(_session.local_player_id())
	if player == null:
		return

	_ensure_market_tabs()
	_refresh_year(game)
	_refresh_stats(player)
	if _market_tabs != null:
		_refresh_market(game, player)
	else:
		_refresh_board(game, player)
		_refresh_holdings(game, player)
		_refresh_rankings(game)
	_refresh_event(game)
	_refresh_bottom_bar(game, player)


func _refresh_year(game: GameState) -> void:
	# Past its end a match has no length left to count towards, so the owner
	# chose to drop it there: "Year: 23" (D308).
	if game.continued:
		_year_label.text = "Year: %d" % game.year
	else:
		_year_label.text = "Year: %d/%d" % [game.year, game.settings.max_years]

	var latest: YearResult = game.latest_result()
	if latest != null:
		_mood_label.text = MarketMood.label(latest.mood)
		# In StalkleHeads the mood is a report of what the index did, so the
		# move is shown with it, in the order it was decided (design 6.3).
		var earnings: EarningsYearResult = latest as EarningsYearResult
		if earnings != null:
			_mood_label.text = "%s %s" % [
				MarketMood.label(latest.mood),
				Palette.format_percent_change(earnings.index_move_percent),
			]
		_mood_label.add_theme_color_override("font_color", Palette.for_mood(latest.mood))
	else:
		_mood_label.text = ""


func _refresh_stats(player: PlayerState) -> void:
	_cash_label.text = Palette.format_money(player.cash)
	_net_worth_label.text = Palette.format_money(player.net_worth)

	var owed: int = player.owes()
	_loan_row.visible = owed > 0
	_loan_owed_label.text = Palette.format_money(owed)


## True once this player has readied up and is only waiting for the others.
##
## Their own board goes read-only at that point: the rule is enforced in
## `TradeRules`, and this is the half that greys the buttons so a player is not
## invited to press something that will be refused. See decisions.md D97.
func _is_waiting(player: PlayerState) -> bool:
	return player != null and player.is_ready


func _refresh_board(game: GameState, player: PlayerState) -> void:
	var trading: bool = game.is_trading_open() and not _is_waiting(player)
	for stalk: StalkState in game.stalks:
		var row: StalkRow = _stalk_rows.get(stalk.id)
		if row == null:
			continue
		row.display(stalk)
		row.set_affordable_hint(TradeRules.max_affordable(player, stalk))
		row.set_trading_open(trading)
		if trading:
			_validate_buy_row(row, row.shares_entered())


func _refresh_holdings(game: GameState, player: PlayerState) -> void:
	# Rows are reused, not rebuilt. Rebuilding on every refresh emptied a
	# half-typed SELL quantity whenever anybody traded or readied up - the bug
	# D54 fixed for BUY, still there for SELL until the code audit of
	# 2026-12-05 (D349). The same pattern as the StalkleHeads side panel.
	var held_ids: Array[StringName] = []
	for stalk: StalkState in game.stalks:
		if player.shares_of(stalk.id) > 0:
			held_ids.append(stalk.id)
	for stalk_id: StringName in _holding_rows.keys():
		if not held_ids.has(stalk_id):
			var gone: HoldingRow = _holding_rows[stalk_id]
			_holding_rows.erase(stalk_id)
			_holding_list.remove_child(gone)
			gone.queue_free()

	var trading: bool = game.is_trading_open() and not _is_waiting(player)
	var held_any: bool = not held_ids.is_empty()
	for index: int in held_ids.size():
		var stalk_id: StringName = held_ids[index]
		var row: HoldingRow = _holding_rows.get(stalk_id)
		if row == null:
			row = HoldingRowScene.instantiate()
			_holding_list.add_child(row)
			row.sell_requested.connect(_on_sell_requested)
			row.sell_all_requested.connect(_on_sell_all_requested)
			row.amount_changed.connect(_on_sell_amount_changed)
			_holding_rows[stalk_id] = row
		_holding_list.move_child(row, index)
		row.display(
			game.stalk_by_id(stalk_id), player.shares_of(stalk_id),
			MarketReadouts.year_move_percent(game, stalk_id),
			PerformanceReadouts.of_stalk(player, game, stalk_id),
		)
		row.set_trading_open(trading)
		# A kept quantity is checked again: the holding or the phase may have
		# changed under it. Only while trading, as the BUY board does, because
		# clearing a block would re-enable SELL on a closed board.
		if trading:
			_on_sell_amount_changed(stalk_id, row.shares_entered())

	_holdings_empty.visible = not held_any


## The standings, best first: the year's, or the opening order at year 0.
func _ranking_order(game: GameState) -> Array[StringName]:
	var latest: YearResult = game.latest_result()
	if latest != null:
		return latest.rankings
	return TradeRules.rank(game.players)


## The StalkleHeads tabs' share of `refresh`: the same facts the three boards
## are given - whether trading is open, the standings, who is host - and the
## buy and sell checks for any quantity already typed.
func _refresh_market(game: GameState, player: PlayerState) -> void:
	var trading: bool = game.is_trading_open() and not _is_waiting(player)
	_market_tabs.refresh(
		game, player, trading, _ranking_order(game),
		_session.local_player_id(), game.host_player_id(),
	)


## The StalkleHeads trade boxes' two checks (TradeContext): why this player's
## buy or sell would be refused, from the same rules the authority enforces.
## Why this player's BUY would be refused, empty when allowed. With margin on
## and the Buy on margin switch off, a BUY that borrowing would allow is refused
## with the switch named instead (D268 addendum): the button is greyed, so its
## tooltip is the only place to say the switch exists. The host's own refusal
## stays the plain one; this is wording, not a rule.
func _why_not_buy_mine(stalk_id: StringName, shares: int) -> String:
	var me: StringName = _session.local_player_id()
	var reason: String = _session.why_not_buy(me, stalk_id, shares, _buy_on_margin)
	if reason.is_empty() or _buy_on_margin or not _is_margin_match():
		return reason
	if not _session.why_not_buy(me, stalk_id, shares, true).is_empty():
		return reason
	var player: PlayerState = _session.state().player_by_id(me)
	var stalk: StalkState = _session.state().stalk_by_id(stalk_id)
	return SWITCH_HINT % [
		Palette.format_money(TradeRules.purchase_cost(stalk, shares)),
		Palette.format_money(player.cash),
	]


func _why_not_sell_mine(stalk_id: StringName, shares: int) -> String:
	return _session.why_not_sell(_session.local_player_id(), stalk_id, shares)


func _refresh_rankings(game: GameState) -> void:
	_clear_children(_ranking_list)

	var order: Array[StringName] = _ranking_order(game)

	var host_id: StringName = game.host_player_id()
	for player_id: StringName in order:
		var player: PlayerState = game.player_by_id(player_id)
		if player == null:
			continue
		var row: RankingRow = RankingRowScene.instantiate()
		_ranking_list.add_child(row)
		row.display(
			player,
			player.id == _session.local_player_id(),
			player.is_ready,
			player.id == host_id,
			RankingHoldings.tooltip_section(game, player),
		)


func _refresh_bottom_bar(game: GameState, player: PlayerState) -> void:
	# `_viewing_final_board` alone, not with `is_over`: a client looking at the
	# final board when the host plays on keeps a board to look at, whose button
	# is still the way back to the results and Play On (D332).
	if _viewing_final_board:
		# The one control on a finished board that still does anything. The
		# original put a second Quit Game button here when its winner panel was
		# dismissed, for the same reason: once the panel is gone there has to
		# be a way back out of the board.
		_ready_button.text = "BACK TO RESULTS"
		_ready_button.disabled = false
	elif game.is_over:
		_ready_button.text = "Game Over"
		_ready_button.disabled = true
	elif player != null and player.is_ready:
		# Still enabled: pressing it again un-readies.
		_ready_button.disabled = false
		_ready_button.text = "Waiting..."
	else:
		_ready_button.disabled = false
		if game.year >= game.settings.max_years and not game.continued:
			_ready_button.text = "Finish Year %d" % game.settings.max_years
		else:
			_ready_button.text = "Ready for New Year"

	# Year 0 is the opening position: prices are all at their starting value and
	# no trading is allowed until everyone readies up. Straight from the original.
	if game.year == 0:
		# Two lines is all the bar reserves (D63), and the old third clause -
		# "buy stalks and hope they go up" - was being clipped mid-sentence.
		# Better to say less and finish the thought.
		_info_label.text = (
			"Year 0. The game begins when all players are ready. "
			+ "Highest net worth after the last year wins."
		)
	elif game.is_over:
		# Two lines is all this bar reserves (D63), so the rematch news shares
		# the line the ending already uses rather than asking for a third.
		_info_label.text = "The game is over."
		var notice: String = RematchNotice.for_session(_session)
		if not notice.is_empty():
			_info_label.text = "The game is over. %s" % notice
	elif _viewing_final_board:
		# The host has played on while this player was looking at the final
		# board. Said here as well as on the results, as the rematch is.
		_info_label.text = RematchNotice.for_session(_session)

	# Once you are ready there is nothing left to do but wait, so say who for.
	# Without this the screen simply stops responding to you, which reads as
	# broken rather than as waiting.
	if player != null and player.is_ready and not game.is_over:
		var waiting: PackedStringArray = []
		for other_id: StringName in game.players_not_ready():
			var other: PlayerState = game.player_by_id(other_id)
			if other != null:
				waiting.append(other.display_name)
		if waiting.is_empty():
			_info_label.text = "Everybody is ready. Starting the year..."
		else:
			_info_label.text = "Waiting for %s." % Palette.list_names(waiting)

	_refresh_yeehaw(game)

	_refresh_loan_controls(game, player)


## One button, two jobs, exactly as the original had it: it asks for a yeehaw
## until somebody is asking, and then offers to give one instead.
##
## Why the button is enabled or not comes from the same rule the authority
## enforces, so the greyed-out state can never disagree with it
## (docs/architecture.md 5.1).
##
## **One deviation from the original**, which hid the button entirely for the
## player who asked. Hiding it would reflow the top bar every time somebody
## asked, which is the fault D37 exists to prevent. It is disabled with a
## tooltip instead, so the row keeps its shape and the reason is still available.
func _refresh_yeehaw(game: GameState) -> void:
	var me: StringName = _session.local_player_id()
	var asker_id: StringName = game.yeehaw_requested_by

	if game.is_yeehaw_pending():
		var asker: PlayerState = game.player_by_id(asker_id)
		var asker_name: String = asker.display_name if asker != null else "Somebody"
		_yeehaw_button.text = "Give Yeehaw"
		var no_give: String = _session.why_not_give_yeehaw(me)
		_yeehaw_button.disabled = not no_give.is_empty()
		_yeehaw_button.tooltip_text = TermTips.fit(no_give)
		# Just the name. The sentence version used to live here and made this
		# corner wide enough to shove the event strip along; the bottom bar
		# already announces who asked, and this is the part that has to persist
		# after that message fades. "you" rather than your own name, because
		# under a Give Yeehaw you cannot press it reads as the reason.
		_yeehaw_note.text = "you" if asker_id == me else asker_name
		_yeehaw_note.visible = true
		return

	_yeehaw_button.text = "Can I Get a Yeehaw?"
	var no_ask: String = _session.why_not_request_yeehaw(me)
	_yeehaw_button.disabled = not no_ask.is_empty()
	_yeehaw_button.tooltip_text = TermTips.fit(no_ask)
	_yeehaw_note.text = "needs other players"
	_yeehaw_note.visible = game.people().size() < YeehawRules.MIN_PLAYERS


## The loan corner of the bottom bar: the button, the minimum payment under it,
## and the reminder in the message column.
##
## The minimum is shown under the button for as long as a loan is outstanding,
## not only when a payment is due. Knowing what you will owe is part of deciding
## whether to borrow more, and the figure was previously buried inside the loan
## panel - you had to open it to find out.
##
## Nothing here is ever hidden. The reminder and the minimum keep their lines
## and go blank, so neither the bar's height nor the button's position changes.
## `test_the_message_and_both_buttons_share_the_bar_middle` keeps it honest.
func _refresh_loan_controls(game: GameState, player: PlayerState) -> void:
	if game.settings != null and game.settings.margin_enabled:
		_refresh_margin_controls(game, player)
		return
	var loans_on: bool = game.settings != null and game.settings.loans_enabled
	_loan_box.visible = loans_on and not game.is_over

	if not loans_on:
		_loan_nag.text = ""
		_loan_min_label.text = ""
		return

	var payment_due: bool = (
		player.has_outstanding_loan() and not player.loan.paid_this_year
	)
	# The original nagged in the bottom bar. It is a reminder, never a block:
	# the player may ready up with a payment due and take the penalty. The
	# amount is no longer repeated here - it is under the button, always.
	if payment_due:
		_loan_nag.text = "Don't forget to pay your loan!"
	else:
		_loan_nag.text = ""

	if player.has_outstanding_loan():
		_loan_min_label.text = "Min %s" % Palette.format_money(player.loan.min_payment)
	else:
		_loan_min_label.text = ""
	# The "Min" line always holds its place, blank or not, and a blank line of
	# the same style sits above the button to balance it. The button is the
	# middle of three fixed lines, so it never moves when a loan is taken or
	# repaid, and stays level with the message beside it (D175).

	# Short captions: the button is a few cells wide at this resolution.
	#
	# "PAY LOAN" for as long as anything is owed, not only in a year where a
	# payment is outstanding. Asked for in play: with a loan running, the button
	# should say what it is for. You can always pay more than the minimum, so it
	# is never a lie, and the reminder beside it is what says a payment is
	# actually due.
	if player.has_outstanding_loan():
		_loan_button.text = "PAY LOAN"
	else:
		_loan_button.text = "LOANS"

	if _loan_panel != null and _loan_panel.is_showing():
		_loan_panel.refresh()


## The same corner in a match with a margin account (margin-trading-study.md
## §12 A, C): **MARGIN** on the button, this year end's interest under it, and
## the call, when there is one, on the reminder line. The same three fixed
## lines (D175), so nothing moves when a call opens or closes.
func _refresh_margin_controls(game: GameState, player: PlayerState) -> void:
	_loan_box.visible = not game.is_over
	_loan_button.text = "MARGIN"
	if player == null:
		_loan_nag.text = ""
		_loan_min_label.text = ""
		return
	var interest: int = MarginRules.interest_due(player)
	_loan_min_label.text = ""
	_loan_min_label.tooltip_text = ""
	if interest > 0:
		# "Int." with its period, so it reads as short for interest: the box is
		# 84 px wide and one line tall (D175), so the word in full does not fit.
		# The tooltip says it in full.
		_loan_min_label.text = "Int. %s" % Palette.format_money(interest)
		_loan_min_label.tooltip_text = TermTips.fit(TermTips.margin_interest())
	_loan_nag.text = ""
	if MarginRules.is_in_call(player, game):
		# Short enough for the line at 640 px: the longer wording was cut off.
		_loan_nag.text = "MARGIN CALL: sell %s of stalks by READY, or they are sold." % (
			Palette.format_money(MarginRules.call_amount(player, game))
		)
	if _loan_panel != null and _loan_panel.is_showing():
		_loan_panel.refresh()


# --------------------------------------------------------------- live validation

func _validate_buy_row(row: StalkRow, shares: int) -> void:
	if shares <= 0 or row.is_bankrupt_row():
		row.set_buy_blocked("")
		return
	row.set_buy_blocked(_why_not_buy_mine(row.stalk_id(), shares))


# ------------------------------------------------------------------- UI handlers

## A click on the year's event in a StalkleHeads match opens the news panel,
## with the year in review, whether or not the event is long enough for
## ... MORE.
## Lights the event box while the mouse is inside it and a click would open
## the year in review (D426). Year 0 has no year to review, so it stays dark.
func _on_event_strip_mouse_entered(part: Control) -> void:
	_event_parts_under_mouse[part] = true
	show_event_strip_lit(_session.state().year > 0)


func _on_event_strip_mouse_exited(part: Control) -> void:
	_event_parts_under_mouse.erase(part)
	show_event_strip_lit(not _event_parts_under_mouse.is_empty() and _session.state().year > 0)


## Public for tests, which have no mouse.
func show_event_strip_lit(lit: bool) -> void:
	_event_panel.theme_type_variation = &"PanelHover" if lit else &""


func is_event_strip_lit() -> bool:
	return _event_panel.theme_type_variation == &"PanelHover"


func _on_event_strip_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	# Year 0 has no year to review.
	if _session.state().year > 0:
		_on_more_requested()


func _on_buy_amount_changed(stalk_id: StringName, shares: int) -> void:
	var row: StalkRow = _stalk_rows.get(stalk_id)
	if row != null:
		_validate_buy_row(row, shares)


func _on_sell_amount_changed(stalk_id: StringName, shares: int) -> void:
	for child: Node in _holding_list.get_children():
		var row: HoldingRow = child as HoldingRow
		if row == null or row.stalk_id() != stalk_id:
			continue
		var why_not: String = ""
		if shares > 0:
			why_not = _session.why_not_sell(_session.local_player_id(), stalk_id, shares)
		row.set_sell_blocked(why_not)


func _on_buy_requested(stalk_id: StringName, shares: int) -> void:
	if shares <= 0:
		_show_error("Enter how many stalks to buy.")
		return
	var borrowed: int = _borrowed_by(stalk_id, shares)
	if borrowed > 0 and UserSettings.load_from().confirm_margin_buys:
		_ask_about_borrowing(stalk_id, shares, borrowed)
		return
	_session.request_buy(_session.local_player_id(), stalk_id, shares, _buy_on_margin)


## What this BUY would borrow on margin: 0 unless the switch is on, the buy
## would be allowed, and it costs more than cash. A BUY that would be refused
## anyway is sent as it is, so the refusal is the host's to give.
func _borrowed_by(stalk_id: StringName, shares: int) -> int:
	if not _buy_on_margin:
		return 0
	var game: GameState = _session.state()
	var player: PlayerState = game.player_by_id(_session.local_player_id())
	var stalk: StalkState = game.stalk_by_id(stalk_id)
	if player == null or stalk == null:
		return 0
	if not _session.why_not_buy(player.id, stalk_id, shares, true).is_empty():
		return 0
	return MarginRules.borrowed_by_buy(player, stalk, shares)


## The first borrowing BUY asks (D268): how much it borrows and at what rate,
## with a Don't show again box that is kept as a local setting.
func _ask_about_borrowing(stalk_id: StringName, shares: int, borrowed: int) -> void:
	_pending_margin_buy_id = stalk_id
	_pending_margin_buy_shares = shares
	var stalk: StalkState = _session.state().stalk_by_id(stalk_id)
	var cost: int = TradeRules.purchase_cost(stalk, shares)
	_margin_buy_confirm.ask_with_dont_show_again(
		"This buy costs %s, but you only have %s in cash. You will need to borrow %s on margin, at %d%% interest per year, to complete this purchase." % [
			Palette.format_money(cost),
			Palette.format_money(cost - borrowed),
			Palette.format_money(borrowed),
			MarginRules.INTEREST_PERCENT,
		],
		"Buy on margin",
		"Go back",
	)


func _on_margin_buy_confirmed() -> void:
	if _margin_buy_confirm.dont_show_again():
		var stored: UserSettings = UserSettings.load_from()
		stored.confirm_margin_buys = false
		stored.save_to()
	var stalk_id: StringName = _pending_margin_buy_id
	var shares: int = _pending_margin_buy_shares
	_pending_margin_buy_id = &""
	_pending_margin_buy_shares = 0
	if not stalk_id.is_empty():
		_session.request_buy(_session.local_player_id(), stalk_id, shares, true)


## Go back: nothing is bought and nothing borrowed, and a ticked box is not
## kept, since the player did not go ahead.
func _on_margin_buy_cancelled() -> void:
	_pending_margin_buy_id = &""
	_pending_margin_buy_shares = 0


func _on_loan_panel_buy_on_margin_toggled(on: bool) -> void:
	_buy_on_margin = on
	if _market_tabs != null:
		_market_tabs.set_buy_on_margin(on)
	refresh()


func _on_sell_requested(stalk_id: StringName, shares: int) -> void:
	if shares <= 0:
		_show_error("Enter how many stalks to sell.")
		return
	_session.request_sell(_session.local_player_id(), stalk_id, shares)


func _on_sell_all_requested(stalk_id: StringName) -> void:
	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if player != null:
		_session.request_sell(
			_session.local_player_id(), stalk_id, player.shares_of(stalk_id)
		)


## Toggles, rather than only setting true.
##
## A player who readies by accident in a networked match would otherwise be stuck
## waiting for a year they did not want to start, with no way back. The lobby
## already works this way.
##
## Readying up with a loan payment outstanding asks first. The payment itself
## stays **advisory** — the player may still go ahead and take the penalty, which
## is the rule in docs/game-rules.md 9.5. What was missing was that the cost was
## invisible at the moment of choosing: the nag sat in the bottom bar and was
## easy to miss, so a player could lose 10% of their net worth without ever
## noticing there was a decision to make. See docs/decisions.md D53.
func _on_ready_pressed() -> void:
	# On a finished board this button is the way back to the result screen, not
	# a ready-up. Checked before anything reads the roster, because there is
	# nothing to be ready for.
	if _viewing_final_board:
		results_requested.emit()
		return

	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	var now_ready: bool = player == null or not player.is_ready

	if now_ready and _payment_is_due(player):
		_ask_about_the_unpaid_loan(player)
		return
	if now_ready and _is_in_margin_call(player):
		_ask_about_the_margin_call(player)
		return
	if now_ready and _is_wipe_out_close(player):
		_ask_about_the_wipe_out(player)
		return

	_session.set_ready(_session.local_player_id(), now_ready)


func _payment_is_due(player: PlayerState) -> bool:
	var game: GameState = _session.state()
	if game.settings == null or not game.settings.loans_enabled:
		return false
	return player != null and player.has_outstanding_loan() and not player.loan.paid_this_year


func _is_in_margin_call(player: PlayerState) -> bool:
	var game: GameState = _session.state()
	if player == null or game.settings == null or not game.settings.margin_enabled:
		return false
	return MarginRules.is_in_call(player, game)


## READY with a call open (study §12 D): never a block, as the loan reminder is
## not; it says what will be sold.
func _ask_about_the_margin_call(player: PlayerState) -> void:
	var game: GameState = _session.state()
	# What would go, holding by holding (D311): the plan the year carries out at
	# step 0, at these same prices, so this is the sale and not an estimate.
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(player, game)
	var sale_lines: PackedStringArray = MarginSaleText.lines(plan, game)
	# The owner's wording (third manual run of AU), figures from the rules.
	_confirm_panel.ask_with_details(
		"You have a margin call: Your equity is %d%% of your stalks. " % MarginRules.equity_percent(player, game)
		+ "A call comes whenever your equity drops below %d%%. " % MarginRules.CALL_BELOW_PERCENT
		+ "If you ready now and don't cover, %s of stalks will be sold at this year's prices, " % (
			Palette.format_money(MarginRules.forced_sale_value(player, game))
		)
		+ "starting with your largest holdings. "
		+ "Your stalks will be sold until your equity is back up to %d%%." % MarginRules.CLEAR_AT_PERCENT,
		sale_lines,
		"Ready anyway",
		"Go back",
	)


func _is_wipe_out_close(player: PlayerState) -> bool:
	var game: GameState = _session.state()
	if player == null or game.settings == null or not game.settings.margin_enabled:
		return false
	return MarginRules.is_wipe_out_close(player, game)


## READY below the clearing level with no call open (D274): one year's fall can
## go straight past the call to a wipe-out, and nothing else says so. Never a
## block. The owner's wording (manual run of AU), figures from the rules, with
## "You will be wiped out" in red. Both figures are "below this" lines and both
## percents are rounded down, so "more than" is exact (MarginRules).
func _ask_about_the_wipe_out(player: PlayerState) -> void:
	var game: GameState = _session.state()
	var fall: int = MarginRules.wipe_out_fall_percent(player, game)
	var call_fall: int = MarginRules.call_fall_percent(player, game)
	var question: String = "Your equity is %d%% of your stalks. " % MarginRules.equity_percent(player, game)
	# The wipe-out's figures are red too, after "You will be wiped out" (owner).
	var emphases: PackedStringArray = PackedStringArray([WIPED_OUT_WARNING])
	if fall > 0:
		var fall_text: String = "%d%%" % fall
		var line_text: String = Palette.format_money(MarginRules.holdings_at_wipe_out(player))
		question += (
			"%s if your stalks fall by more than %s, or they have a combined value below %s. " % [
				WIPED_OUT_WARNING, fall_text, line_text,
			]
			+ "Everything will be sold and you will be bankrupt."
		)
		emphases.append(fall_text)
		emphases.append(line_text)
	else:
		# Not the owner's wording: the case their sentence cannot say, where
		# prices holding is not enough.
		question += (
			"%s unless your stalks rise this year: this year's interest alone is more than your equity. " % WIPED_OUT_WARNING
			+ "Everything will be sold and you will be bankrupt."
		)
	if call_fall > 0:
		question += "\n\nThere will be a margin call if your stalks fall by more than %d%% to below %s in value." % [
			call_fall, Palette.format_money(MarginRules.holdings_at_call(player)),
		]
	elif fall > 0:
		# Prices holding is already a call once this year's interest is added,
		# so there is no fall to name; the line is above today's value.
		question += "\n\nThere will be a margin call unless your stalks rise to at least %s this year." % (
			Palette.format_money(MarginRules.holdings_at_call(player))
		)
	_confirm_panel.ask_with_emphasis(question, emphases, "Ready anyway", "Go back")


## Names the penalty, because "are you sure?" without a consequence is noise.
func _ask_about_the_unpaid_loan(player: PlayerState) -> void:
	var missed_so_far: int = player.loan.missed_payments
	var penalty: String = "Your balance will grow by %d%%." % LoanRules.next_miss_penalty_percent(
		missed_so_far
	)
	if LoanRules.next_miss_seizes(missed_so_far):
		penalty = "That would be your %s miss: your stalks are seized and you are out." % (
			Palette.ordinal_word(missed_so_far + 1)
		)
	_confirm_panel.ask(
		"You still owe %s on your loan this year. %s%s" % [
			Palette.format_money(player.loan.min_payment),
			_misses_so_far(missed_so_far),
			penalty,
		],
		"End the year anyway",
		"Pay first",
	)


## How much rope is left. A bare percentage does not tell a player whether this
## is a nuisance or the end of their game.
func _misses_so_far(missed: int) -> String:
	if missed == 0:
		return ""
	return "You have missed %d already. " % missed


## The player chose to end the year with the payment outstanding.
func _on_ready_confirmed() -> void:
	_session.set_ready(_session.local_player_id(), true)


## The player chose to pay instead. Opens the loan panel for them.
##
## Only when a payment is actually due: the panel also answers "no" to other
## questions later, and opening the loan screen out of nowhere would be strange.
func _on_pay_first_chosen() -> void:
	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if (_payment_is_due(player) or _is_in_margin_call(player) or _is_wipe_out_close(player)) and _loan_panel != null:
		_loan_panel.show_panel()


func _on_ready_state_changed(_player_id: StringName, _is_ready: bool) -> void:
	refresh()


func _on_loan_button_pressed() -> void:
	if _loan_panel != null:
		_loan_panel.show_panel()


## Asks, or answers whoever is asking. The button's label already says which.
func _on_yeehaw_pressed() -> void:
	if _session.state().is_yeehaw_pending():
		_session.give_yeehaw(_session.local_player_id())
	else:
		_session.request_yeehaw(_session.local_player_id())


func _on_borrow_requested(amount: int) -> void:
	_pending_loan_action = &"borrow"
	if _is_margin_match():
		_session.request_margin_borrow(_session.local_player_id(), amount)
		return
	_session.request_loan(_session.local_player_id(), amount)


func _on_payment_requested(amount: int) -> void:
	_pending_loan_action = &"pay"
	if _is_margin_match():
		_session.request_margin_repay(_session.local_player_id(), amount)
		return
	_session.pay_loan(_session.local_player_id(), amount)


func _is_margin_match() -> bool:
	var game: GameState = _session.state()
	return game != null and game.settings != null and game.settings.margin_enabled


## Borrowing or paying is a finished errand, so the panel gets out of the way
## and says what happened on the board behind it.
##
## Leaving it open after a successful borrow was actively confusing: the panel
## switched to its pay controls, which reads as being asked for money you have
## just this moment received.
func _finish_loan_action() -> void:
	var action: StringName = _pending_loan_action
	_pending_loan_action = &""

	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if player != null and _is_margin_match():
		_finish_margin_action(action, player)
		return
	if player == null or player.loan == null:
		return

	if action == &"borrow":
		_show_info(
			"Borrowed %s. Your first payment is due next year."
			% Palette.format_money(player.loan.balance)
		)
	elif player.loan.is_paid_off:
		_show_info("Loan paid off.")
	else:
		# Reported from state rather than from what was typed, because an
		# overpayment is clamped to the balance.
		_show_info("Payment made. %s still owed." % Palette.format_money(player.loan.balance))

	if _loan_panel != null:
		_loan_panel.hide_panel()


## The margin account's errands end the same way: the panel closes and the
## board says where the account stands.
func _finish_margin_action(action: StringName, player: PlayerState) -> void:
	if action == &"borrow":
		_show_info("Borrowed on margin. %s owed." % Palette.format_money(player.margin_owed))
	elif player.margin_owed <= 0:
		_show_info("Margin repaid. Nothing owed.")
	else:
		_show_info("Repaid. %s still owed on margin." % Palette.format_money(player.margin_owed))
	if _loan_panel != null:
		_loan_panel.hide_panel()


# -------------------------------------------------------------- session handlers

## Somebody asked. Phase 7 adds the sound; for now the message carries it.
## The button itself is updated by `refresh`, driven by the state change.
func _on_yeehaw_requested(player_id: StringName) -> void:
	var asker: PlayerState = _session.state().player_by_id(player_id)
	if asker == null:
		return
	if player_id == _session.local_player_id():
		_show_info("You asked for a yeehaw.")
	else:
		_show_info("%s wants a yeehaw!" % asker.display_name)
	refresh()


func _on_yeehaw_given(giver_id: StringName, receiver_id: StringName, clip: int) -> void:
	# Everybody hears it, not just the two involved. That is the point of it.
	# The same clip for everybody: the host picked it (D333).
	Audio.play_yeehaw(clip)

	var giver: PlayerState = _session.state().player_by_id(giver_id)
	var receiver: PlayerState = _session.state().player_by_id(receiver_id)
	if giver == null or receiver == null:
		return
	_show_info("%s gave %s a yeehaw!" % [giver.display_name, receiver.display_name])
	refresh()


## Something changed about a player — usually a trade, on any machine.
##
## Only a stale *rejection* is swept away here, and only the local player's
## typing is reset. Both used to happen on every change, which was invisible
## while hosting and wrong on a client: the host follows each broadcast with a
## state push, so a client's "Host wants a yeehaw!" was cleared in the same
## frame it appeared, and a half-typed quantity vanished whenever somebody else
## traded. See docs/decisions.md D54.
func _on_player_changed(player_id: StringName) -> void:
	var is_me: bool = player_id == _session.local_player_id()
	if is_me:
		_tell_chat_my_trade()
	if is_me and _message_is_error:
		_clear_error()
	if is_me:
		for row: StalkRow in _stalk_rows.values():
			row.clear_amount()
		for row: HoldingRow in _holding_rows.values():
			row.clear_amount()
		if _market_tabs != null:
			_market_tabs.clear_amounts()
	refresh()
	if is_me and not _pending_loan_action.is_empty():
		_finish_loan_action()
	if _loan_panel != null and _loan_panel.is_showing():
		_loan_panel.refresh()


func _on_year_resolved(result: YearResult) -> void:
	# The year's mood, and breaking glass if anything went under. Both come
	# straight from the original; see src/audio/ for what it plays and why a
	# bankruptcy sounds once a year rather than once a stalk.
	Audio.play_mood(result.mood)
	if not result.bankrupt_ids().is_empty():
		Audio.play_bankruptcy()

	_clear_error()
	_show_event(result)
	_info_label.text = _summarise(result)
	_remember_my_shares(_session)
	refresh()

	# In front of the player rather than only along the top, because the strip
	# is easy to miss and this is the one thing each year that moves the market
	# under them. Every year, including the quiet ones. See decisions.md D101.
	_announce_the_news(result)
	_report_a_margin_sale(result)
	_report_a_wipe_out(result)


## Tells the trader chat about a confirmed trade: whichever holding changed
## since last seen, by how many shares (negative for a sale). Only a trade
## changes holdings between years, so a change here is one.
func _tell_chat_my_trade() -> void:
	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if player == null:
		return
	for row: StalkState in _session.state().stalks:
		var change: int = player.shares_of(row.id) - _my_shares.get(row.id, 0)
		if change != 0:
			_session.note_own_trade(row.id, change)
	_remember_my_shares(_session)


func _remember_my_shares(session: GameSession) -> void:
	_my_shares.clear()
	if session.state() == null:
		return
	var player: PlayerState = session.state().player_by_id(session.local_player_id())
	if player == null:
		return
	for stalk_id: StringName in player.holdings:
		_my_shares[stalk_id] = player.holdings[stalk_id]


## A refusal goes wherever the player is looking. With the loan panel open that
## is the panel, not the message line it covers.
func _on_action_rejected(_player_id: StringName, reason: String) -> void:
	_pending_loan_action = &""
	if _loan_panel != null and _loan_panel.is_showing():
		_loan_panel.show_problem(reason)
		return
	_show_error(reason)


## The host went away, or this client was dropped.
##
## Before this, the screen stayed exactly as it was and every button answered
## "Not connected." - the message a client gets when it tries to act without a
## seat. The player was left looking at a board that had quietly stopped being
## connected to anything, with no way out but to kill the process.
##
## **Nothing is offered or decided here**: say what happened and hand back to
## the title screen, which is where the reason is shown. Reconnecting is a real
## thing now, but it is the title screen's REJOIN GAME button that does it
## (decisions.md D111) - this screen's job is to stop pretending it is
## connected, and the seat is waiting either way.
func _on_connection_lost(reason: String) -> void:
	if _loan_panel != null:
		_loan_panel.hide_panel()
	connection_ended.emit(reason)


## Somebody else dropped out. Only the host hears this, because only the host
## is told about other peers.
##
## Worth saying out loud: their row simply disappears from the standings
## otherwise, which looks like a fault rather than like somebody leaving. Their
## holdings are kept - see HostSession and docs/decisions.md D47 - they are just
## no longer playing.
func _on_player_left(player_id: StringName) -> void:
	if _host == null:
		return
	_show_info("%s left the game." % _name_for(player_id))
	refresh()


## Somebody who dropped out has come back and taken their seat again.
##
## **The board had no way to notice.** `_reclaim_slot` clears the away flag on
## the host's own state and `_broadcast_state` tells every client, but it skips
## the host's own peer - so the host's rankings kept the grey dot of an absent
## player until something unrelated forced a redraw, usually another player
## readying up. Reported from play: a rejoined player looked, to the host, as
## though they were still gone. See docs/decisions.md D120.
## What the bottom bar currently says, for a test. Nothing in the game reads
## it back.
func info_text_for_testing() -> String:
	return _info_label.text


## Somebody has asked the host for another game, or the host has offered one.
## The board shows it in the bottom bar, because a finished match is read from
## here as well as from the result screen. See decisions.md D124.
func _on_rematch_requested(_player_id: StringName) -> void:
	refresh()


func _on_play_on_requested(_player_id: StringName) -> void:
	refresh()


func _on_player_joined(player_id: StringName) -> void:
	if _host == null:
		return
	_show_info("%s rejoined the game." % _name_for(player_id))
	refresh()


## What to call a player in one of those messages. A player who has just left
## is off the active list, so this looks where they still exist.
func _name_for(player_id: StringName) -> String:
	var who: String = _host.display_name_of(player_id)
	return who if not who.is_empty() else "A player"


func _on_game_over(winners: Array[StringName]) -> void:
	if _loan_panel != null:
		_loan_panel.hide_panel()
	match_finished.emit(winners)


# ------------------------------------------------------------------ presentation

func _reset_event_panel() -> void:
	_event_flavour.set_full_text("")
	_event_effect.show_plain("")
	_event_change = 0
	_shown_event_year = -1


## Puts the year's event back on the strip after the screen has been rebuilt.
##
## **The strip used to be filled only by the year-resolved signal**, so it was
## written once, when a year turned, and never again. Any screen built after
## that point started blank and stayed blank until the *next* year: a player
## rejoining a match saw no event text at all, and so did a new host, because
## migrating rebuilds the board. Reported from play both ways round, and in the
## same year as the disconnect as well as years later.
##
## The year is in `state.history`, which now travels (D118), so the strip can
## simply be derived from state like everything else on the board. See
## docs/decisions.md D121.
func _refresh_event(game: GameState) -> void:
	var latest: YearResult = game.latest_result()
	if latest == null:
		# Year 0. Nothing has happened yet, and the blank strip is correct.
		return
	if latest.year == _shown_event_year:
		return
	_show_event(latest)


## Puts the year's news back up, for a player who closed it and then wanted it
## again - or who has the panel switched off entirely and reads the strip.
func _on_more_requested() -> void:
	if _news_panel == null:
		return
	_refresh_digest()
	var latest: EarningsYearResult = _session.state().latest_result() as EarningsYearResult
	if latest != null:
		_show_year_event_news(YearEventText.of(_session.state(), latest))
		return
	_news_panel.show_news(_event_flavour.full_text(), _event_effect.line_text(), "", _event_change)


## Puts the year's event in front of the player.
##
## Takes the two lines the top strip is already showing rather than reading the
## result again, so the panel and the strip can never say different things.
func _announce_the_news(result: YearResult) -> void:
	if _news_panel == null:
		return
	if not NewsPanel.is_wanted():
		return
	_refresh_digest()
	if result is EarningsYearResult:
		_show_year_event_news(YearEventText.of(_session.state(), result as EarningsYearResult))
		return
	var description: String = ""
	if result.event != null:
		description = result.event.flavour_text
	_news_panel.show_news(description, _event_effect.line_text(), "", _event_change)


## A StalkleHeads year's news in the panel: the headline, then the text under
## it below a dark rule (D344), or all of it as one block without a headline.
func _show_year_event_news(words: YearEventText) -> void:
	var description: String = words.headline
	var under: String = words.body
	if description.is_empty():
		description = under
		under = ""
	_news_panel.show_news(description, words.effect, under, words.effect_change, words.effect_markup)
	# The squeeze is its own item under the news, each line in its own color
	# (D398), as the Market tab has it.
	_news_panel.show_squeeze(words.squeeze_text, words.squeeze_change, words.squeeze_markups, words.squeeze_changes)


## The year in review, from the state as the year left it (design 6.3).
func _refresh_digest() -> void:
	if _year_digest == null:
		return
	var digest: YearDigest = YearDigest.for_latest_year(_session.state())
	if digest != null:
		_year_digest.show_digest(digest, _session.state(), _session.local_player_id())


## Two labels, matching the original: the flavour text, then what it did.
func _show_event(result: YearResult) -> void:
	_shown_event_year = result.year
	if result is EarningsYearResult:
		_show_stalkleheads_events(result as EarningsYearResult)
		return
	if result.event == null:
		_event_flavour.set_full_text("")
		_event_effect.show_plain("No special event this year.")
		_event_change = 0
		_tell_market_tabs_the_event()
		return

	var target: StalkState = _session.state().stalk_by_id(result.event.target_stalk_id)
	var target_name: String = String(result.event.target_stalk_id)
	if target != null:
		target_name = target.definition.display_name
	# Through the label rather than straight onto `text`, so a long description
	# returns to its first line instead of opening wherever the last one had
	# been scrolled to. See decisions.md D100.
	_event_flavour.set_full_text(result.event.flavour_text)
	var effect: String = "%s %s by %d" % [
		target_name,
		"increased" if result.event.price_change > 0 else "fell",
		absi(result.event.price_change),
	]
	_event_effect.show_parts([effect] as PackedStringArray, [result.event.price_change] as PackedInt32Array)
	_event_change = result.event.price_change
	_tell_market_tabs_the_event()


## A StalkleHeads year in the strip: the market news headline (or the squeeze's
## words, in a year without news), and every effect (D209, D213).
func _show_stalkleheads_events(result: EarningsYearResult) -> void:
	var words: YearEventText = YearEventText.of(_session.state(), result)
	_event_flavour.set_full_text(words.strip_text())
	if words.strip_effect().is_empty():
		# A headline that moves nothing stands alone; only a year with no news
		# at all says so, as the Market tab does.
		if words.is_empty():
			_event_effect.show_plain(MarketTab.NO_EVENT)
		else:
			_event_effect.show_plain("")
		_event_change = 0
	else:
		# Each effect in the color of its own direction (D398).
		_event_effect.show_parts(words.strip_parts(), words.strip_changes())
		_event_change = words.strip_change()
	_tell_market_tabs_the_event()


## The Market tab shows the year's news too, exactly as the strip says it.
func _tell_market_tabs_the_event() -> void:
	if _market_tabs != null:
		_market_tabs.set_event(_event_flavour.full_text(), _event_effect.line_text())


## What else happened this year. The original did not show this; splits and
## dividends simply occurred, which makes a doubled share count look like a bug.
func _summarise(result: YearResult) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var me: StringName = _session.local_player_id()

	var dividend: int = result.dividends.get(me, 0)
	if dividend > 0:
		parts.append("Dividends %s" % Palette.format_money(dividend))

	var splits: Array[StringName] = result.split_ids()
	if not splits.is_empty():
		parts.append("Split: %s" % ", ".join(_display_names(splits)))

	var bankruptcies: Array[StringName] = result.bankrupt_ids()
	if not bankruptcies.is_empty():
		parts.append("Bankrupt: %s" % ", ".join(_display_names(bankruptcies)))

	var loan_change: LoanYearChange = result.loan_change_for(me)
	if loan_change != null:
		if loan_change.defaulted:
			parts.append("LOAN DEFAULTED — assets seized")
		else:
			if loan_change.penalty_added > 0:
				parts.append("Missed payment penalty %s"
					% Palette.format_money(loan_change.penalty_added))
			if loan_change.interest_added > 0:
				parts.append("Loan interest %s"
					% Palette.format_money(loan_change.interest_added))

	var margin: MarginYearChange = result.margin_change_for(me)
	if margin != null:
		if not margin.forced_sales.is_empty():
			parts.append("Margin call sale %s" % Palette.format_money(margin.forced_sale_proceeds()))
		if margin.wiped_out:
			parts.append("WIPED OUT on margin — everything sold")
		elif margin.interest_added > 0:
			parts.append("Margin interest %s" % Palette.format_money(margin.interest_added))
		if margin.in_call:
			parts.append("MARGIN CALL")

	return " · ".join(parts)


func _display_names(ids: Array[StringName]) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for stalk_id: StringName in ids:
		var stalk: StalkState = _session.state().stalk_by_id(stalk_id)
		names.append(stalk.definition.display_name if stalk != null else String(stalk_id))
	return names


## The transient message line, under the boards. Both kinds of message use it and
## both expire after MESSAGE_SECONDS; only the colour differs, so a yeehaw is not
## dressed up as a failure.
func _show_error(text: String) -> void:
	_show_message(text, &"Danger")


func _show_info(text: String) -> void:
	_show_message(text, &"")


func _show_message(text: String, variation: StringName) -> void:
	_message_is_error = variation == &"Danger"
	_error_label.theme_type_variation = variation
	_error_label.text = text
	_message_timer.start()


func _clear_error() -> void:
	_error_label.text = ""
	_message_is_error = false
	_message_timer.stop()


# ------------------------------------------------------------------- for tests

## The confirmation overlay, for tests and for anything that needs to know
## whether a question is on screen.
func confirm_panel() -> ConfirmPanel:
	return _confirm_panel


func current_message() -> String:
	return _error_label.text


## Puts a message on the transient line as a refusal would. For tests that need
## that line occupied without arranging a real refusal.
func show_message_for_testing(text: String) -> void:
	_show_error(text)


func info_text() -> String:
	return _info_label.text


func year_summary_text() -> String:
	return _info_label.text


## Whether the reminder is saying anything. The label itself is always visible
## - it holds its line open so the bar cannot change height - so its text is
## what tells you whether there is a reminder.
func loan_nag_visible() -> bool:
	return not _loan_nag.text.is_empty()


## The minimum payment as shown under the loan button, or empty when there is
## no loan to pay.
func loan_minimum_text() -> String:
	return _loan_min_label.text


func stalk_row_for(stalk_id: StringName) -> StalkRow:
	return _stalk_rows.get(stalk_id)


func holding_row_for(stalk_id: StringName) -> HoldingRow:
	for child: Node in _holding_list.get_children():
		var row: HoldingRow = child as HoldingRow
		if row != null and row.stalk_id() == stalk_id:
			return row
	return null


func holding_row_count() -> int:
	var count: int = 0
	for child: Node in _holding_list.get_children():
		if child is HoldingRow:
			count += 1
	return count


func ranking_row_count() -> int:
	return _ranking_list.get_child_count()


## The ranking row at `index`, best first. For tests.
func ranking_row(index: int) -> RankingRow:
	return _ranking_list.get_child(index)


func loan_panel() -> LoanPanel:
	return _loan_panel


func margin_buy_confirm() -> ConfirmPanel:
	return _margin_buy_confirm


func is_buying_on_margin() -> bool:
	return _buy_on_margin


func loan_button_text() -> String:
	return _loan_button.text


func loan_nag_text() -> String:
	return _loan_nag.text

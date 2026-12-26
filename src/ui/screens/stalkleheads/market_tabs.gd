class_name MarketTabs
extends VBoxContainer
## The tabs of a StalkleHeads match, in the middle of the playing screen
## (docs/stalkleheads-design.md §7): Stalk Exchange, Market Analysis,
## Industries, Company, Performance, Messages and Music - and the side panel beside them, HOLDINGS,
## RANKINGS and THE DESK.
##
## **The base game's screen is the frame around this.** `GameplayScreen` keeps
## its top bar (year, mood, the year's event, the yeehaw corner) and its bottom
## bar (loans, messages, READY), and in a match with a market it puts this in
## place of its three boards. One row goes to the tab strip, which is what the
## design's row budget allows (§7.1). The base game's boards are untouched and
## no base-game match ever builds this (§14 q1, decisions.md D180).
##
## The tab strip is toggle buttons in one `ButtonGroup` rather than
## Godot's `TabContainer`, so it takes the shared Theme's button styles and
## needs no new theme entries.
##
## **The side panel** (decisions.md D183) is always open on EXCHANGE, showing
## whichever of its three pages was last chosen. On the other tabs it starts
## closed with its three buttons still on the strip: a button opens it on that
## page, the same button again closes it, and changing tab closes it.
##
## **Overlays, not columns** (D184). `Body` is a `MarginContainer`, which lays
## every child over the same rectangle: the row of pages first, then the
## company list's layer, then the side panel's. So the side panel opened on
## MARKET, INDUSTRIES or COMPANY covers the tab's right-hand side instead of
## squeezing it, inside the bright `OverlayFrame` that marks it as a window of
## its own. On EXCHANGE the board keeps a column free for it (`SideSpace`), so
## the board is never covered. The company list (`CompanyPicker`) opens the same
## way over the Company tab's left-hand side, below its title line so the
## COMPANIES button that opened it can close it. The layers ignore the mouse where
## they are empty, so the tab beneath still takes clicks.
##
## **Trading from anywhere.** Every company shown on its own - a board row, a
## holding, an industry's member, the Company tab - has a trade box. They all
## answer to one `TradeContext`, built here each refresh from the screen's two
## checks (`set_trade_checks`), and every buy or sell leaves through the same
## two signals.
##
## **PERFORMANCE** (decisions.md D458) is the fifth tab: what the player's own
## stalks have cost, and made or lost.
##
## **MESSAGES** (decisions.md D192) is the sixth: private messages between
## the players. Its button carries the unread dot - grey, or yellow while any
## conversation has an unread line - redrawn whenever the message book changes
## (`refresh_messages`), whichever tab is showing.
##
## **MUSIC** (docs/music-player-plan.md, decisions.md D291) is the seventh: the
## match's shared music player. The side panel stays open on it, as on
## EXCHANGE, because the player does not need the width (the owner's layout).
## Its button's icon says what the music is doing - ▷ playing, ‖ paused, ■
## stopped, gray when muted - and **a click on the icon mutes or unmutes**
## without opening the tab, like muting a browser tab (`_on_music_button_gui_input`).
##
## Holds nothing but which tab is showing and what each tab is pointed at.
## Every figure comes from the state it is handed (`refresh`).


signal buy_requested(stalk_id: StringName, shares: int)
signal sell_requested(stalk_id: StringName, shares: int)
## PAY on HOLDINGS' REPAY line (D274).
signal repay_requested(amount: int)
## The player typed a message on the Messages tab.
signal message_submitted(recipient_id: StringName, text: String)
## A control on the Music tab: `kind` is a `GameSession.MusicRequest`.
signal music_requested(kind: int, track_id: StringName, value: int)


enum Tab { EXCHANGE, MARKET, INDUSTRIES, COMPANY, PERFORMANCE, MESSAGES, MUSIC }

## The strip's captions, as the design writes them (§7.2).
const CAPTIONS: Dictionary[Tab, String] = {
	Tab.EXCHANGE: "EXCHANGE",
	Tab.MARKET: "MARKET",
	Tab.INDUSTRIES: "INDUSTRIES",
	Tab.COMPANY: "COMPANY",
	Tab.PERFORMANCE: "PERFORMANCE",
	Tab.MESSAGES: "MESSAGES",
	Tab.MUSIC: "MUSIC",
}

## How far in from the MUSIC button's right edge a click counts as on its icon:
## the icon and the button's padding, with a pixel to spare.
const MUSIC_ICON_REACH: int = MusicIcon.SIZE + 8


var _state: GameState
var _current: Tab = Tab.EXCHANGE
var _buttons: Dictionary[Tab, Button] = {}
var _pages: Dictionary[Tab, Control] = {}
var _side_buttons: Dictionary[SidePanel.Page, Button] = {}
var _side_open: bool = true
var _picker_open: bool = false

## The two checks every trade box asks, `GameplayScreen`'s (see TradeContext).
var _buy_check: Callable
var _buy_on_margin: bool = false
var _sell_check: Callable
var _context: TradeContext

## The match's music player (GameSession.music), for the MUSIC button's icon.
var _music_deck: MusicDeck = null

## This machine's messages (GameSession.messages), and whose machine it is.
var _book: MessageBook
var _local_id: StringName = &""

@onready var _strip: HBoxContainer = %TabStrip
@onready var _side_strip: HBoxContainer = %SideButtons
@onready var _exchange: ExchangeTab = %ExchangeTab
@onready var _market: MarketTab = %MarketTab
@onready var _industries: IndustriesTab = %IndustriesTab
@onready var _company: CompanyTab = %CompanyTab
@onready var _performance: PerformanceTab = %PerformanceTab
@onready var _messages: MessagesTab = %MessagesTab
@onready var _music: MusicTab = %MusicTab
@onready var _side: SidePanel = %SidePanel
@onready var _side_frame: PanelContainer = %SideFrame
@onready var _side_space: Control = %SideSpace
@onready var _picker_frame: PanelContainer = %PickerFrame
@onready var _picker_top: Control = %PickerTop
@onready var _picker: CompanyPicker = %CompanyPicker


func _ready() -> void:
	_pages = {
		Tab.EXCHANGE: _exchange,
		Tab.MARKET: _market,
		Tab.INDUSTRIES: _industries,
		Tab.COMPANY: _company,
		Tab.PERFORMANCE: _performance,
		Tab.MESSAGES: _messages,
		Tab.MUSIC: _music,
	}
	var group: ButtonGroup = ButtonGroup.new()
	for tab: Tab in CAPTIONS:
		var button: Button = Button.new()
		button.text = CAPTIONS[tab]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_tab_button_pressed.bind(tab))
		_strip.add_child(button)
		_buttons[tab] = button
	_buttons[Tab.MESSAGES].icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_buttons[Tab.MESSAGES].icon = StatusDot.unread(false)
	_buttons[Tab.MUSIC].icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_buttons[Tab.MUSIC].gui_input.connect(_on_music_button_gui_input)
	_draw_music_icon()
	for page: SidePanel.Page in SidePanel.CAPTIONS:
		var button: Button = Button.new()
		button.text = SidePanel.CAPTIONS[page]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_side_button_pressed.bind(page))
		_side_strip.add_child(button)
		_side_buttons[page] = button
		# Each widens by the same proportion of its own width, so the row
		# spans the panel below it edge to edge (decisions.md D340).
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_stretch_ratio = button.get_combined_minimum_size().x

	_exchange.buy_requested.connect(_on_page_buy_requested)
	_exchange.sell_requested.connect(_on_page_sell_requested)
	_industries.buy_requested.connect(_on_page_buy_requested)
	_industries.sell_requested.connect(_on_page_sell_requested)
	_company.buy_requested.connect(_on_page_buy_requested)
	_company.sell_requested.connect(_on_page_sell_requested)
	_side_frame.minimum_size_changed.connect(_match_side_width)
	_side.sell_requested.connect(_on_page_sell_requested)
	_side.repay_requested.connect(_on_side_repay_requested)
	_exchange.company_requested.connect(show_company)
	_industries.company_requested.connect(show_company)
	_side.company_requested.connect(show_company)
	_market.company_requested.connect(show_company)
	_performance.company_requested.connect(show_company)
	_industries.selection_changed.connect(_on_industries_selection_changed)
	_company.company_changed.connect(_on_company_changed)
	_company.picker_requested.connect(_on_company_picker_requested)
	_picker.company_chosen.connect(_on_picker_company_chosen)
	_messages.message_submitted.connect(_on_messages_message_submitted)
	_messages.lines_read.connect(_draw_unread_dot)
	_music.music_requested.connect(_on_music_music_requested)
	Audio.music_mute_changed.connect(_on_audio_music_mute_changed)
	select_tab(Tab.EXCHANGE)


## The screen's checks for a buy and a sell: (stalk_id, shares) -> the reason
## it would be refused, or empty. Set once, before the first refresh.
func set_trade_checks(buy_check: Callable, sell_check: Callable) -> void:
	_buy_check = buy_check
	_sell_check = sell_check


## The player's Buy on margin switch, for the quantity boxes' hint. Takes
## effect at the next refresh.
func set_buy_on_margin(on: bool) -> void:
	_buy_on_margin = on


## The book the Messages tab shows. Set once, before the first refresh.
func set_message_book(book: MessageBook) -> void:
	_book = book


## The music player the Music tab draws, and the clock its position is read
## by (`GameSession.music_now_msec`). Set once.
func set_music(deck: MusicDeck, clock: Callable) -> void:
	_music_deck = deck
	_music.set_music(deck, clock)
	_draw_music_icon()


## The music changed. Redraws the Music tab and the button's icon.
func refresh_music() -> void:
	_music.refresh()
	_draw_music_icon()


## The Steam portraits the Messages tab's bars show (D277). Null without Steam.
func set_avatars(avatars: AvatarCache) -> void:
	_messages.set_avatars(avatars)


## The message book changed: a line arrived or was sent. Redraws the Messages
## tab if it is showing, and the tab's dot either way.
func refresh_messages() -> void:
	if _current == Tab.MESSAGES:
		_refresh_page(Tab.MESSAGES)
	_draw_unread_dot()


## Builds the board for `state`'s market. Once per match.
func build(state: GameState) -> void:
	_state = state
	_exchange.build(state)


## Redraws whatever needs it. The board and the side panel are always redrawn,
## seen or not, because their trade boxes must be right the moment they show;
## of the analysis tabs, only the one on show (§6.2).
func refresh(
	state: GameState,
	player: PlayerState,
	trading: bool,
	ranking_order: Array[StringName],
	local_id: StringName,
	host_id: StringName,
) -> void:
	_state = state
	_local_id = local_id
	_context = TradeContext.new(state, player, trading, _buy_check, _sell_check)
	_context.on_margin = _buy_on_margin
	_exchange.refresh(_context)
	_side.refresh(_context, ranking_order, local_id, host_id)
	_refresh_page(_current)
	if _picker_open:
		_picker.refresh(_context, _company.shown_id())
	_draw_unread_dot()


## The year's event has been shown in the top strip. The Market tab reads the
## same words from the state (`YearEventText`), so it only needs redrawing.
func set_event(_text: String, _effect: String) -> void:
	if _current == Tab.MARKET and _state != null:
		_refresh_page(Tab.MARKET)


func select_tab(tab: Tab) -> void:
	_current = tab
	for each: Tab in _pages:
		_pages[each].visible = each == tab
		# Without the signal the ButtonGroup does not release the others, so
		# opening a company from a click would leave two tabs lit.
		_buttons[each].set_pressed_no_signal(each == tab)
	# Always open on the board and the music; on the others, closed until
	# asked for.
	_set_side_open(_keeps_side_open(tab))
	_set_picker_open(false)
	_refresh_page(tab)


## Opens a company on the Company tab: what clicking a company anywhere does.
func show_company(stalk_id: StringName) -> void:
	if _state == null:
		return
	_company.show_company(stalk_id)
	select_tab(Tab.COMPANY)


## Empties every quantity box: after a trade, or when the player changes.
func clear_amounts() -> void:
	_exchange.clear_amounts()
	_side.clear_amounts()
	_industries.clear_amounts()
	_company.clear_amount()


func current_tab() -> Tab:
	return _current


func exchange() -> ExchangeTab:
	return _exchange


func market_tab() -> MarketTab:
	return _market


func industries_tab() -> IndustriesTab:
	return _industries


func company_tab() -> CompanyTab:
	return _company


func performance_tab() -> PerformanceTab:
	return _performance


func messages_tab() -> MessagesTab:
	return _messages


func music_tab() -> MusicTab:
	return _music


func side_panel() -> SidePanel:
	return _side


func is_side_open() -> bool:
	return _side_open


func is_picker_open() -> bool:
	return _picker_open


func company_picker() -> CompanyPicker:
	return _picker


func tab_button(tab: Tab) -> Button:
	return _buttons[tab]


func side_button(page: SidePanel.Page) -> Button:
	return _side_buttons[page]


func _set_side_open(is_open: bool) -> void:
	_side_open = is_open
	_side_frame.visible = is_open
	_match_side_width()
	_side_space.visible = is_open and _keeps_side_open(_current)
	for page: SidePanel.Page in _side_buttons:
		_side_buttons[page].set_pressed_no_signal(is_open and page == _side.current_page())


## The board's free column, and the HOLDINGS, RANKINGS and DESK buttons above
## the panel, are exactly as wide as the framed panel (D340). **Kept so, not
## copied once** (D371): this also runs whenever the frame's width changes, so
## the panel can never come to stand over the board's edge.
func _match_side_width() -> void:
	var width: float = _side_frame.get_combined_minimum_size().x
	if _side_space.custom_minimum_size.x != width:
		_side_space.custom_minimum_size.x = width
	if _side_strip.custom_minimum_size.x != width:
		_side_strip.custom_minimum_size.x = width


func _refresh_page(tab: Tab) -> void:
	if _state == null or _context == null:
		return
	match tab:
		Tab.MARKET:
			_market.refresh(_state, _local_id)
		Tab.INDUSTRIES:
			_industries.refresh(_context)
		Tab.COMPANY:
			_company.refresh(_context)
		Tab.PERFORMANCE:
			_performance.refresh(_context)
		Tab.MESSAGES:
			_messages.refresh(_state, _local_id, _book)
			_draw_unread_dot()


## The MESSAGES button's dot: yellow while anything is unread.
func _draw_unread_dot() -> void:
	var unread: bool = _book != null and _book.has_unread()
	var button: Button = _buttons[Tab.MESSAGES]
	button.icon = StatusDot.unread(unread)
	if unread:
		button.tooltip_text = "Unread messages"
	else:
		button.tooltip_text = "No unread messages"


## The tabs the side panel is always open on, beside the page rather than over
## it: the board, and the music player (the owner's layout, D291).
func _keeps_side_open(tab: Tab) -> bool:
	return tab == Tab.EXCHANGE or tab == Tab.MUSIC


## The MUSIC button's icon: what the music is doing, gray when muted.
func _draw_music_icon() -> void:
	var button: Button = _buttons.get(Tab.MUSIC, null)
	if button == null:
		return
	var muted: bool = Audio.is_music_muted()
	var status: MusicDeck.Status = MusicDeck.Status.STOPPED
	if _music_deck != null:
		status = _music_deck.status()
	button.icon = MusicIcon.texture(music_icon_shape(status), music_icon_color(status, muted))
	var words: String = "Music stopped"
	if status == MusicDeck.Status.PLAYING:
		words = "Music playing"
	elif status == MusicDeck.Status.PAUSED:
		words = "Music paused"
	if muted:
		words += ", muted"
	button.tooltip_text = TermTips.fit(words + ". Click the symbol to mute or unmute.")


## ▷ playing, ‖ paused, ■ stopped (the owner's states).
static func music_icon_shape(status: MusicDeck.Status) -> MusicIcon.Shape:
	match status:
		MusicDeck.Status.PLAYING:
			return MusicIcon.Shape.PLAY
		MusicDeck.Status.PAUSED:
			return MusicIcon.Shape.PAUSE
	return MusicIcon.Shape.STOP


## White while it can be heard; gray when muted, and always gray when stopped.
static func music_icon_color(status: MusicDeck.Status, muted: bool) -> Color:
	if muted or status == MusicDeck.Status.STOPPED:
		return Palette.TEXT_FAINT
	return Palette.TEXT


## Whether a point in the MUSIC button, in its own coordinates, is on the icon.
func is_on_music_icon(at: Vector2) -> bool:
	var button: Button = _buttons[Tab.MUSIC]
	return at.x >= button.size.x - MUSIC_ICON_REACH and at.x <= button.size.x


## A click on the MUSIC button's icon mutes or unmutes; anywhere else on the
## button it is an ordinary tab click. The button's `gui_input` signal is
## emitted before the button handles the event itself, so accepting the press
## here means the tab never sees it and does not open.
func _on_music_button_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_on_music_icon(click.position):
		return
	_buttons[Tab.MUSIC].accept_event()
	if click.pressed:
		Audio.set_music_muted(not Audio.is_music_muted())


func _on_audio_music_mute_changed(_muted: bool) -> void:
	_draw_music_icon()


func _on_music_music_requested(kind: int, track_id: StringName, value: int) -> void:
	music_requested.emit(kind, track_id, value)


func _on_tab_button_pressed(tab: Tab) -> void:
	select_tab(tab)


## On the board a button only changes the page. Elsewhere it opens the panel on
## its page, or closes it if that page is already showing.
func _on_side_button_pressed(page: SidePanel.Page) -> void:
	var closing: bool = not _keeps_side_open(_current) and _side_open and _side.current_page() == page
	_side.show_page(page)
	_set_side_open(not closing)


func _on_page_buy_requested(stalk_id: StringName, shares: int) -> void:
	buy_requested.emit(stalk_id, shares)


func _on_page_sell_requested(stalk_id: StringName, shares: int) -> void:
	sell_requested.emit(stalk_id, shares)


func _on_side_repay_requested(amount: int) -> void:
	repay_requested.emit(amount)


func _on_messages_message_submitted(recipient_id: StringName, text: String) -> void:
	message_submitted.emit(recipient_id, text)


func _on_industries_selection_changed(_industry_id: StringName) -> void:
	_refresh_page(Tab.INDUSTRIES)


func _set_picker_open(is_open: bool) -> void:
	_picker_open = is_open
	_picker_frame.visible = is_open
	# Below the Company tab's title line, so COMPANIES stays clickable.
	_picker_top.custom_minimum_size.y = _company.title_height()
	_company.pick_button().set_pressed_no_signal(is_open)
	if is_open and _context != null:
		_picker.refresh(_context, _company.shown_id())


func _on_company_changed(_stalk_id: StringName) -> void:
	_refresh_page(Tab.COMPANY)
	if _picker_open:
		_picker.refresh(_context, _company.shown_id())


func _on_company_picker_requested() -> void:
	_set_picker_open(not _picker_open)


## A company picked from the list: the list closes and the tab shows it.
func _on_picker_company_chosen(stalk_id: StringName) -> void:
	_set_picker_open(false)
	show_company(stalk_id)

class_name MarginSalePanel
extends Control
## SOLD FOR THE MARGIN CALL: shown over the board after a year in which the
## player readied with a margin call open, did not cover it, and had stalks sold
## for them at the year's start (decisions.md D312). The year in review has a
## one-line version of the same sale, but the news panel that holds it can be
## switched off, and one line is easy to miss.
##
## The lines are `MarginSaleText`'s, the same wording READY's question used to
## say what would be sold, so the player can hold the two side by side. They
## are centered, as that question shows them, and scroll when there are more
## than the screen has room for (D376).
##
## Every figure comes from the year's `MarginYearChange`, which reached this
## machine in the year's record from the host (`StateSync`); nothing here
## works a sale out.
##
## Laid out as the news panel is: the box centered on its own line, Close
## centered under it.
##
## **Don't show again** is unticked whenever the panel appears (it only appears
## while the setting is on) and is saved the moment it is ticked, as the news
## panel's is. The MARGIN dialog has the switch that turns it back on.


## The player closed it.
signal closed


## Plain explanation, not the owner's wording: what happened and where the
## money went (D312).
const WHY_TEXT: String = (
	"Your margin call was not covered when the year ended, so these stalks were sold for you, "
	+ "at the prices you saw, until your equity was back up to %d%%. "
	+ "The money repaid what you owed on margin first."
)


@onready var _why: Label = %Why
@onready var _sales: Label = %Sales
@onready var _total: Label = %Total
@onready var _dialog: PanelContainer = %Dialog
@onready var _scroll: FittedScroll = %Scroll
@onready var _dont_show_again: CheckBox = %DontShowAgain
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	_close_button.pressed.connect(hide_panel)
	_dont_show_again.toggled.connect(_on_dont_show_again_toggled)
	_scroll.setup(_dialog, self)
	visible = false


## Whether the player still wants to see this. Read from the settings file, as
## the choice outlives the match.
static func is_wanted() -> bool:
	return UserSettings.load_from().show_margin_sales


## Shows what one year's forced sale sold.
func show_report(change: MarginYearChange, state: GameState) -> void:
	_why.text = WHY_TEXT % MarginRules.CLEAR_AT_PERCENT
	_sales.text = "\n".join(MarginSaleText.lines(change.forced_sales, state))
	_total.text = "Total: %s" % Palette.format_money(MarginSaleText.total(change.forced_sales))
	_dont_show_again.set_pressed_no_signal(not is_wanted())
	visible = true
	# The list scrolls when it is longer than the screen has room for; the
	# total and Close stay in view (D376).
	_scroll.fit_soon()
	_close_button.grab_focus()


func hide_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_showing() -> bool:
	return visible


## Saved at once, not on closing, as the news panel does: a player who ticks it
## and quits another way still gets what they asked for.
func _on_dont_show_again_toggled(dont: bool) -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.show_margin_sales = not dont
	stored.save_to()


## Escape closes it, as it closes every overlay, and goes no further.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_ESCAPE:
		return
	accept_event()
	hide_panel()


# ------------------------------------------------------------------- for tests

func why_text() -> String:
	return _why.text


func sales_lines() -> PackedStringArray:
	return _sales.text.split("\n", false)


func total_text() -> String:
	return _total.text


func dont_show_again_box() -> CheckBox:
	return _dont_show_again


## The scrolling list of sales.
func scroll() -> FittedScroll:
	return _scroll


func close_button() -> Button:
	return _close_button

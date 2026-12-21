extends Control
## Plays a match to its end and photographs the result screen: the FINAL
## STANDINGS tab, then the YEAR BY YEAR tab, so the layout can be looked at
## rather than only asserted about.
##
## Run with Godot's Movie Maker; see tools/loan_shot.gd for the command, with
## `res://tools/history_shot.tscn` and `--quit-after 12`. Frame 6 is FINAL
## STANDINGS and frame 11 is YEAR BY YEAR.
##
## After `--quit-after 12 --fixed-fps 10`, optional arguments pick the
## picture: `-- --case win|loss|tie` and `--mode stalkleheads`. Without
## `--case` it is the solo match as played (a solo player always wins). With
## one, a second player is put into the finished match beside you, worth more
## (loss), less (win) or the same (tie), so the multiplayer verdicts can be
## seen without a network. The same seeded match is played either way.
## `--line N` shows line N of the pool instead of the seed's pick.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

## The frame on which the screen switches to YEAR BY YEAR. Movie Maker's files
## trail `_frames` by a little, so this shows from `f00000011.png`; FINAL
## STANDINGS is `f00000006.png`.
const HISTORY_FRAME: int = 9

var _stage: Stage
var _frames: int = 0
var _case: String = ""

## `--line N`: show line N of the pool this case picks from (ResultLines)
## instead of the one the seed picks, to see a long line wrap. -1 is the seed's.
var _line: int = -1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage = StageScene.instantiate()
	add_child(_stage)

	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = 555
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size() - 1:
		if args[index] == "--case":
			_case = args[index + 1]
		elif args[index] == "--line":
			_line = int(args[index + 1])
		elif args[index] == "--mode" and args[index + 1] == "stalkleheads":
			settings.mode = GameMode.Value.STALKLEHEADS
	_stage.game().start_match(settings)


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == 8:
		_measure()
	if _frames == HISTORY_FRAME:
		(_stage.game().current_screen() as GameOverScreen).show_history()
	if _frames != 3:
		return

	var screen: GameplayScreen = _stage.game().current_screen()
	var ready_button: Button = screen.get_node("%ReadyButton")
	while not _stage.game().session().state().is_over:
		ready_button.pressed.emit()

	var over: GameOverScreen = _stage.game().current_screen()
	if not _case.is_empty():
		_add_rival(over)
	if _line >= 0:
		var pool: Array[String] = ResultLines.LOST if _case == "loss" else ResultLines.WON
		(over.get_node("%ResultLine") as Label).text = pool[_line]
	over.show_standings()


## Seats a second player in the finished match, so the screen reads as a
## two-player game seen by the first. Only the result is staged: the rival
## played no years, so the year rows are still the solo match's.
func _add_rival(over: GameOverScreen) -> void:
	var state: GameState = _stage.game().session().state()
	var me: PlayerState = state.players[0]
	me.display_name = "Player 1"
	var rival: PlayerState = PlayerState.new(&"rival", "Player 2", me.cash)
	rival.cash = me.cash
	match _case:
		"win":
			rival.net_worth = me.net_worth - 1250
		"loss":
			rival.net_worth = me.net_worth + 1250
		_:
			rival.net_worth = me.net_worth
	state.players.append(rival)

	var result: YearResult = state.final_result()
	var winners: Array[StringName] = [me.id]
	var rankings: Array[StringName] = [me.id, rival.id]
	if _case == "loss":
		winners = [rival.id]
		rankings = [rival.id, me.id]
	elif _case == "tie":
		winners = [me.id, rival.id]
	result.winners = winners
	result.rankings = rankings
	over.display(state, me.id)


## Measured several frames later: containers lay out at the end of a frame, so
## asking in the frame that built them gives every control its minimum size at
## the origin, which is what the first attempt at this measured.
func _measure() -> void:
	var over: GameOverScreen = _stage.game().current_screen() as GameOverScreen
	if over == null or over.history_rows().is_empty():
		return
	var card: Control = over.get_node("Centre/Card")
	print("card   y=%d h=%d (the screen is 360 high)" % [
		int(card.global_position.y), int(card.size.y)
	])
	var header: Node = over.get_node("%HistoryHeaderSlot").get_child(0)
	var first: Node = over.history_rows()[0]
	for pair: Array in [["header", header], ["row", first]]:
		var row: Node = pair[1]
		var line: PackedStringArray = []
		for column: String in ["%Year", "%Mood", "%NetWorth", "%Summary"]:
			var label: Control = row.get_node(column)
			line.append("%s x=%d w=%d" % [
				column.substr(1), int(label.global_position.x), int(label.size.x)
			])
		print("%-7s %s" % [pair[0], " | ".join(line)])

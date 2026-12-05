extends GutTest
## The rankings' "what they own" hover text (decisions.md D336): the pure list
## in RankingHoldings, and the RankingRow that shows it.
##
## The screens that pass it in are tested where they live -
## test_gameplay_screen.gd, test_stalkleheads_screen.gd, test_screens.gd (the
## game-over rankings) and test_client_board.gd (a client seeing the host's).

const RowScene: PackedScene = preload("res://src/ui/widgets/ranking_row.tscn")

## A share count no stalk name or ticker contains, so finding it in the text
## can only mean the count leaked.
const TELLTALE: int = 4817


## A base-game match with BERRY BONDS anonymous, as its shipped resource is.
func _base_state() -> GameState:
	var state: GameState = StalksFixture.make_state(10, 2)
	state.stalk_by_id(&"berry_bonds").definition.investors_are_anonymous = true
	return state


## The same match dressed as StalkleHeads: a market, and a ticker on every
## stalk. `owned_labels` asks only whether there is a market.
func _stalkleheads_state() -> GameState:
	var state: GameState = _base_state()
	state.market = EarningsMarket.new()
	var tickers: Dictionary[StringName, StringName] = {
		&"berry_bonds": &"BERRY", &"mutuals": &"MUTL", &"springfield": &"SPNG",
		&"pillows": &"PLLW", &"mafia": &"MAFIA", &"submissives": &"SUBS",
		&"monorail": &"MONO", &"pgenron": &"PGEN", &"teamsters": &"TEAM",
		&"stryker": &"STRYK",
	}
	for stalk: StalkState in state.stalks:
		stalk.definition.ticker = tickers[stalk.id]
	return state


## What a player with nothing to list reads: the heading, then "None".
func _none(heading: String) -> String:
	return heading + "
" + RankingHoldings.NOTHING


# ------------------------------------------------------------ base game

func test_the_base_game_lists_full_names_in_board_order() -> void:
	var state: GameState = _base_state()
	var player: PlayerState = state.players[0]
	# Bought in the opposite order to the board's, so the order is the board's.
	player.set_shares(&"stryker", 1)
	player.set_shares(&"monorail", 2)
	player.set_shares(&"mutuals", 3)

	assert_eq(
		RankingHoldings.owned_labels(state, player),
		PackedStringArray([
			"My Mutuals and Me Inc.", "North Haverbrook MONORAIL", "strYker!!!",
		]),
	)
	assert_eq(
		RankingHoldings.tooltip_section(state, player),
		"%s\nMy Mutuals and Me Inc.\nNorth Haverbrook MONORAIL\nstrYker!!!"
			% RankingHoldings.HEADING,
	)


func test_one_share_is_enough_to_be_listed() -> void:
	var state: GameState = _base_state()
	state.players[0].set_shares(&"mafia", 1)
	assert_eq(
		RankingHoldings.owned_labels(state, state.players[0]),
		PackedStringArray(["Mafia HUD Scam"]),
	)


func test_a_player_who_owns_nothing_says_so() -> void:
	var state: GameState = _base_state()
	assert_eq(RankingHoldings.tooltip_section(state, state.players[0]), _none(RankingHoldings.HEADING))


func test_selling_out_takes_a_stalk_off_the_list() -> void:
	var state: GameState = _base_state()
	var player: PlayerState = state.players[0]
	player.set_shares(&"mafia", 5)
	player.set_shares(&"mafia", 0)
	assert_eq(RankingHoldings.tooltip_section(state, player), _none(RankingHoldings.HEADING))


## Another player's holdings are answered the same way: nothing here is about
## the local player.
func test_each_player_gets_their_own_list() -> void:
	var state: GameState = _base_state()
	state.players[0].set_shares(&"mafia", 5)
	state.players[1].set_shares(&"pgenron", 5)
	assert_eq(
		RankingHoldings.owned_labels(state, state.players[1]),
		PackedStringArray(["PG&Enron"]),
	)


# --------------------------------------------------------- BERRY BONDS

## Left out, not shown as "(anonymous)": a line in somebody's tooltip would
## name who is in the safe haven, which the Investors lists never do (D103).
func test_berry_bonds_is_never_listed() -> void:
	var state: GameState = _base_state()
	var player: PlayerState = state.players[0]
	player.set_shares(&"berry_bonds", 50)
	player.set_shares(&"mafia", 1)

	var text: String = RankingHoldings.tooltip_section(state, player)
	assert_false(text.contains("BERRY"), "got: %s" % text)
	assert_false(text.containsn("anonymous"), "got: %s" % text)


func test_owning_only_berry_bonds_reads_as_owning_nothing() -> void:
	var state: GameState = _base_state()
	state.players[0].set_shares(&"berry_bonds", 50)
	assert_eq(RankingHoldings.tooltip_section(state, state.players[0]), _none(RankingHoldings.HEADING))


## The flag decides, not the id: a stalk that is not anonymous is listed.
func test_the_anonymous_flag_decides_not_the_id() -> void:
	var state: GameState = _base_state()
	state.stalk_by_id(&"berry_bonds").definition.investors_are_anonymous = false
	state.players[0].set_shares(&"berry_bonds", 50)
	assert_eq(
		RankingHoldings.owned_labels(state, state.players[0]),
		PackedStringArray(["BERRY BONDS FROM DIE HARD"]),
	)


# ---------------------------------------------------------- StalkleHeads

func test_stalkleheads_lists_tickers_alphabetically_on_one_line() -> void:
	var state: GameState = _stalkleheads_state()
	var player: PlayerState = state.players[0]
	# Board order would be MUTL, MAFIA, STRYK; alphabetical is not.
	player.set_shares(&"mutuals", 1)
	player.set_shares(&"mafia", 1)
	player.set_shares(&"stryker", 1)

	assert_eq(
		RankingHoldings.owned_labels(state, player),
		PackedStringArray(["MAFIA", "MUTL", "STRYK"]),
	)
	assert_eq(
		RankingHoldings.tooltip_section(state, player),
		"%s\nMAFIA, MUTL, STRYK" % RankingHoldings.STALKLEHEADS_HEADING,
	)


func test_stalkleheads_leaves_berry_bonds_out_too() -> void:
	var state: GameState = _stalkleheads_state()
	state.players[0].set_shares(&"berry_bonds", 9)
	assert_eq(RankingHoldings.tooltip_section(state, state.players[0]), _none(RankingHoldings.STALKLEHEADS_HEADING))


## The real StalkleHeads content: every listed label is an authored ticker.
func test_a_real_stalkleheads_match_lists_real_tickers() -> void:
	var match_: WireMatch = WireMatch.start(77, 2)
	var state: GameState = match_.state
	var player: PlayerState = state.players[0]
	var expected: PackedStringArray = []
	for stalk: StalkState in state.stalks:
		if stalk.definition.investors_are_anonymous or stalk.definition.ticker == &"":
			continue
		player.set_shares(stalk.id, TELLTALE)
		expected.append(String(stalk.definition.ticker))
		if expected.size() == 3:
			break
	expected.sort()
	assert_eq(expected.size(), 3, "the content should have tickered companies")

	assert_eq(RankingHoldings.owned_labels(state, player), expected)
	assert_false(
		RankingHoldings.tooltip_section(state, player).contains(str(TELLTALE)),
		"never how many",
	)


# ------------------------------------------------------- never how many

## The whole rule. Every stalk held in a distinctive amount, in both modes.
func test_no_share_count_ever_appears() -> void:
	for state: GameState in [_base_state(), _stalkleheads_state()]:
		var player: PlayerState = state.players[0]
		for stalk: StalkState in state.stalks:
			player.set_shares(stalk.id, TELLTALE)
		var text: String = RankingHoldings.tooltip_section(state, player)
		assert_false(text.contains(str(TELLTALE)), "got: %s" % text)
		assert_false(text.contains("4,817"), "nor formatted: %s" % text)


## Each mode's own word: OWNED in the base game, HOLDINGS in StalkleHeads (D336).
func test_each_mode_heads_the_list_with_its_own_word() -> void:
	var base: GameState = _base_state()
	base.players[0].set_shares(&"mafia", 1)
	assert_true(RankingHoldings.tooltip_section(base, base.players[0]).begins_with("Owned:\n"))
	var heads: GameState = _stalkleheads_state()
	heads.players[0].set_shares(&"mafia", 1)
	assert_true(RankingHoldings.tooltip_section(heads, heads.players[0]).begins_with("Holdings:\n"))


# ------------------------------------------------------------ the row

func _row() -> RankingRow:
	var row: RankingRow = RowScene.instantiate()
	add_child_autofree(row)
	return row


func test_the_row_puts_the_list_under_the_name() -> void:
	var state: GameState = _base_state()
	var player: PlayerState = state.players[0]
	player.display_name = "Pat"
	player.set_shares(&"mafia", TELLTALE)

	var row: RankingRow = _row()
	row.display(player, false, false, true, RankingHoldings.tooltip_section(state, player))

	assert_eq(row.tooltip(), "Pat (Host)\n%s\nMafia HUD Scam" % RankingHoldings.HEADING)
	assert_false(row.tooltip().contains(str(TELLTALE)))


## Hovering the net worth answers the same, so the whole row does.
func test_the_net_worth_gives_the_same_tooltip() -> void:
	var state: GameState = _base_state()
	var player: PlayerState = state.players[0]
	player.set_shares(&"pgenron", 1)

	var row: RankingRow = _row()
	row.display(player, false, false, false, RankingHoldings.tooltip_section(state, player))

	assert_eq(row.net_worth_tooltip(), row.tooltip())
	var net_worth: Label = row.get_node("%NetWorth")
	assert_eq(net_worth.mouse_filter, Control.MOUSE_FILTER_STOP, "or it is never hovered")


## A long name wraps like every other tooltip (TermTips.fit), and stays whole.
func test_a_long_name_wraps_without_losing_words() -> void:
	var state: GameState = _base_state()
	var player: PlayerState = state.players[0]
	player.set_shares(&"pillows", 1)

	var row: RankingRow = _row()
	row.display(player, false, false, false, RankingHoldings.tooltip_section(state, player))

	for line: String in row.tooltip().split("\n"):
		assert_lte(line.length(), TermTips.MAX_CHARS, "line: %s" % line)
	assert_true(row.tooltip().replace("\n", " ").contains(
		"My Pillow, Your Pillow, We're All Pillows!"
	))


## A caller that passes nothing gets the name alone, as before.
func test_without_a_list_the_tooltip_is_the_name_alone() -> void:
	var player: PlayerState = _base_state().players[0]
	player.display_name = "Pat"
	var row: RankingRow = _row()
	row.display(player, false, false)
	assert_eq(row.tooltip(), "Pat")

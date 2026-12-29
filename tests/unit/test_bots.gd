extends GutTest
## Bot players in a match played alone (docs/decisions.md D462, D463): fair, legal,
## repeatable, and no trouble to the person they are playing with.


const SEEDS: Array[int] = [11, 222, 3333, 44444, 555555]


func _session(
	bots: int,
	match_seed: int = 4242,
	max_years: int = 10,
	mode: GameMode.Value = GameMode.Value.BASE,
) -> LocalSession:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.rng_seed = match_seed
	settings.max_years = max_years
	settings.loans_enabled = true
	settings.bot_count = bots
	var made: LocalSession = LocalSession.create(settings, FixedContent.for_mode(mode))
	add_child_autofree(made)
	return made


func _stalkleheads(bots: int, match_seed: int = 4242, max_years: int = 10) -> LocalSession:
	return _session(bots, match_seed, max_years, GameMode.Value.STALKLEHEADS)


func _play(session: LocalSession, years: int) -> void:
	for _year: int in years:
		session.set_ready(&"p0", true)


func _bots_of(state: GameState) -> Array[PlayerState]:
	var bots: Array[PlayerState] = []
	for player: PlayerState in state.players:
		if player.is_bot:
			bots.append(player)
	return bots


## Everything about every player that a bot's choices could change.
func _positions(state: GameState) -> Array[String]:
	var lines: Array[String] = []
	for player: PlayerState in state.players:
		var owed: int = player.owes()
		lines.append("%s %d %d %d %s" % [
			player.id, player.cash, player.net_worth, owed, var_to_str(player.holdings),
		])
	return lines


func _prices(session: LocalSession) -> Array[int]:
	var prices: Array[int] = []
	for stalk: StalkState in session.state().stalks:
		prices.append(stalk.price)
	return prices


# ------------------------------------------------------------------ the match

func test_bots_never_change_the_base_games_prices() -> void:
	for match_seed: int in SEEDS:
		var alone: LocalSession = _session(0, match_seed)
		var crowded: LocalSession = _session(9, match_seed)
		for _year: int in 11:
			assert_eq(_prices(crowded), _prices(alone), "seed %d" % match_seed)
			_play(alone, 1)
			_play(crowded, 1)


func test_bots_play_and_never_hold_up_the_year() -> void:
	var session: LocalSession = _session(3)
	assert_eq(session.state().players.size(), 4)
	for year: int in 10:
		assert_eq(session.state().players_not_ready(), [&"p0"] as Array[StringName])
		_play(session, 1)
		assert_eq(session.state().year, year + 1, "one press is one year")
	for bot: PlayerState in _bots_of(session.state()):
		assert_false(bot.held_stalk_ids().is_empty(), "%s never bought anything" % bot.id)


func test_a_match_with_no_person_there_does_not_run_by_itself() -> void:
	var state: GameState = _session(3).state()
	state.player_by_id(&"p0").is_away = true
	assert_false(state.all_players_ready())


func test_a_match_never_holds_more_than_ten() -> void:
	assert_eq(_session(20).state().players.size(), 10)


func test_the_same_seed_gives_the_same_bots() -> void:
	var first: LocalSession = _session(4)
	var second: LocalSession = _session(4)
	_play(first, 8)
	_play(second, 8)
	assert_eq(_positions(second.state()), _positions(first.state()))


func test_two_bots_in_one_match_do_not_play_alike() -> void:
	var session: LocalSession = _session(5)
	_play(session, 1)
	var seen: Dictionary[String, bool] = {}
	for bot: PlayerState in _bots_of(session.state()):
		seen[var_to_str(bot.holdings)] = true
	assert_gt(seen.size(), 1)


# ------------------------------------------------------------------- fairness

func test_a_bot_is_not_moved_by_what_a_person_cannot_see() -> void:
	var fair: LocalSession = _session(6)
	var tampered: LocalSession = _session(6)
	# How each price is rolled, and where the random stream has got to.
	for stalk: StalkState in tampered.state().stalks:
		stalk.definition = stalk.definition.duplicate() as StalkDefinition
	_play(fair, 2)
	_play(tampered, 2)
	assert_eq(_positions(tampered.state()), _positions(fair.state()), "the same so far")

	for session: LocalSession in [fair, tampered]:
		for player: PlayerState in session.state().players:
			player.is_ready = false
			player.clear_holdings()
			player.cash = 10000
	for stalk: StalkState in tampered.state().stalks:
		stalk.definition.bull_change = Vector2i(90, 99)
		stalk.definition.bear_change = Vector2i(0, 1)
	tampered._authority.adopt_rng_state(987654321)

	BotPlayer.play_year(fair._authority)
	BotPlayer.play_year(tampered._authority)
	assert_eq(_positions(tampered.state()), _positions(fair.state()))


# ----------------------------------------------------------------- legal play

func test_every_trade_a_bot_wants_is_one_the_rules_allow() -> void:
	for match_seed: int in SEEDS:
		var session: LocalSession = _session(9, match_seed, 20)
		_play(session, 1)
		while not session.state().is_over:
			for bot: PlayerState in _bots_of(session.state()):
				var who: BotPersonality = BotPersonality.for_player(match_seed, bot.id)
				var view: BotView = BotView.of(bot, session.state())
				var rng: RandomNumberGenerator = RandomNumberGenerator.new()
				rng.seed = session.state().year
				bot.is_ready = false
				var trades: Dictionary[StringName, int] = BotPlayer.trades_wanted(who, view, rng)
				for selling: bool in [true, false]:
					for id: StringName in trades:
						if (trades[id] < 0) != selling:
							continue
						var refused: String = ""
						if selling:
							refused = session._authority.sell(bot.id, id, -trades[id])
						else:
							refused = session._authority.buy(bot.id, id, trades[id])
						assert_eq(refused, "", "seed %d %s" % [match_seed, bot.id])
				bot.is_ready = true
			_play(session, 1)


func test_a_bot_that_borrows_pays_what_is_due() -> void:
	var borrowers: int = 0
	for match_seed: int in SEEDS:
		var session: LocalSession = _session(9, match_seed, 20)
		for _year: int in 20:
			_play(session, 1)
			for bot: PlayerState in _bots_of(session.state()):
				if bot.loan == null:
					continue
				borrowers += 1
				if bot.net_worth > 1000:
					assert_eq(bot.loan.missed_payments, 0, "seed %d %s" % [match_seed, bot.id])
	assert_gt(borrowers, 0, "some bots borrow")


func test_no_bot_borrows_when_loans_are_off() -> void:
	for match_seed: int in SEEDS:
		var session: LocalSession = _session(9, match_seed)
		session.state().settings.loans_enabled = false
		_play(session, 6)
		for bot: PlayerState in _bots_of(session.state()):
			assert_null(bot.loan)


# --------------------------------------------------------------- StalkleHeads

func test_stalkleheads_bots_hold_a_few_stalks_and_never_borrow() -> void:
	for match_seed: int in SEEDS:
		var session: LocalSession = _stalkleheads(5, match_seed)
		_play(session, 1)
		while not session.state().is_over:
			assert_eq(session.state().players_not_ready(), [&"p0"] as Array[StringName])
			for bot: PlayerState in _bots_of(session.state()):
				var held: int = bot.held_stalk_ids().size()
				assert_between(held, 2, 9, "seed %d %s" % [match_seed, bot.id])
				assert_eq(bot.margin_owed, 0)
				assert_gte(bot.cash, 0)
			_play(session, 1)


func test_every_stalkleheads_trade_is_one_the_rules_allow() -> void:
	for match_seed: int in SEEDS:
		var session: LocalSession = _stalkleheads(4, match_seed)
		_play(session, 1)
		while not session.state().is_over:
			for bot: PlayerState in _bots_of(session.state()):
				var style: BotStyle = BotStyle.for_player(match_seed + 1, bot.id)
				var view: BotView = BotView.of(bot, session.state())
				var rng: RandomNumberGenerator = RandomNumberGenerator.new()
				rng.seed = session.state().year
				bot.is_ready = false
				var wanted: Dictionary[StringName, int] = BotInvestor.holdings_wanted(style, view, rng)
				var trades: Dictionary[StringName, int] = BotPlayer.trades_towards(wanted, view)
				for selling: bool in [true, false]:
					for id: StringName in trades:
						if (trades[id] < 0) != selling:
							continue
						var refused: String = ""
						if selling:
							refused = session._authority.sell(bot.id, id, -trades[id])
						else:
							refused = session._authority.buy(bot.id, id, trades[id])
						assert_eq(refused, "", "seed %d %s" % [match_seed, bot.id])
				bot.is_ready = true
			_play(session, 1)


## What a price is made of, how long a company has been in its regime, and next
## year's draws are never on screen.
func test_a_stalkleheads_bot_is_not_moved_by_what_a_person_cannot_see() -> void:
	var fair: LocalSession = _stalkleheads(6)
	var tampered: LocalSession = _stalkleheads(6)
	_play(fair, 3)
	_play(tampered, 3)
	assert_eq(_positions(tampered.state()), _positions(fair.state()), "the same so far")

	for session: LocalSession in [fair, tampered]:
		for player: PlayerState in session.state().players:
			player.is_ready = false
			player.clear_holdings()
			player.cash = 10000
	for company: CompanyState in tampered.state().market.companies:
		company.fair_value = 1000.0 - company.fair_value
		company.event_carry = -40.0
		company.flow = 25.0
		company.years_in_regime += 3
		company.multiple = 30.0
	tampered.state().market.next_draws = null
	tampered._authority.adopt_rng_state(987654321)

	BotPlayer.play_year(fair._authority)
	BotPlayer.play_year(tampered._authority)
	assert_eq(_positions(tampered.state()), _positions(fair.state()))


## A whisper only a bot was sent is heard by nobody, so it must not change what
## the whisperers are called.
func test_a_bots_whispers_do_not_move_anybodys_reputation() -> void:
	var alone: LocalSession = _stalkleheads(0, 4242, 20)
	var crowded: LocalSession = _stalkleheads(6, 4242, 20)
	# Penniless, so that they trade nothing and the two markets are the same.
	for bot: PlayerState in _bots_of(crowded.state()):
		bot.cash = 0
	_play(alone, 15)
	_play(crowded, 15)
	assert_eq(_prices(crowded), _prices(alone), "the same market")
	for year: int in range(NewsSelector.FIRST_WHISPER_YEAR, 15):
		var with_bots: SourceReputation = NewsSelector.reputation_after(crowded.state(), year)
		var without: SourceReputation = NewsSelector.reputation_after(alone.state(), year)
		assert_true(with_bots.equals(without), "year %d" % year)


# ------------------------------------------------- saving, playing on, yeehaws

func test_a_saved_match_carries_on_with_the_same_bots() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		_check_a_saved_match_carries_on(mode)


func _check_a_saved_match_carries_on(mode: GameMode.Value) -> void:
	var played: LocalSession = _session(4, 4242, 12, mode)
	_play(played, 5)
	var data: Dictionary = played.save_record("Bots")
	var library: ContentLibrary = FixedContent.for_mode(mode)
	var loaded: SaveGame.Loaded = SaveGame.restore(data, library)
	assert_eq(loaded.problem, "")
	var resumed: LocalSession = LocalSession.from_save(loaded, library)
	add_child_autofree(resumed)

	assert_eq(_positions(resumed.state()), _positions(played.state()), "loading trades nothing")
	assert_eq(resumed.state().settings.bot_count, 4, "PLAY AGAIN needs the count")
	_play(played, 8)
	_play(resumed, 8)
	assert_true(resumed.state().is_over)
	assert_eq(_positions(resumed.state()), _positions(played.state()))


func test_bots_carry_on_when_the_match_is_played_on() -> void:
	var session: LocalSession = _session(3, 4242, 4)
	_play(session, 5)
	assert_true(session.state().is_over)
	session.continue_match()
	assert_eq(session.state().players_not_ready(), [&"p0"] as Array[StringName])
	var year: int = session.state().year
	_play(session, 2)
	assert_eq(session.state().year, year + 2)


func test_a_person_with_only_bots_cannot_ask_for_a_yeehaw() -> void:
	var state: GameState = _session(3).state()
	assert_ne(YeehawRules.validate_request(&"p0", state), "")


# --------------------------------------------------------------- the setup page

func test_the_setup_page_offers_bots_only_where_they_work() -> void:
	var menu: MainMenu = (load("res://src/ui/screens/main_menu/main_menu.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	var spin: SpinBox = menu.get_node("%BotsSpin")
	assert_eq(menu.chosen_settings().bot_count, 0, "none unless asked for")

	spin.value = 3
	assert_true(spin.visible)
	assert_eq(menu.chosen_settings().bot_count, 3)

	menu.choose_game_mode(GameMode.Value.STALKLEHEADS)
	assert_true(spin.visible)
	assert_eq(menu.chosen_settings().bot_count, 3)

	menu.show_mode(MainMenu.Mode.HOST)
	assert_false(spin.visible)
	assert_eq(menu.chosen_settings().bot_count, 0)

extends SceneTree
## Plays many matches with nobody but bots trading and prints how the bots did,
## so a change to `BotPlayer`, `BotInvestor` or their personalities can be
## measured. A development tool: nothing in the game uses it.
##
## Run it with the console executable, from the project folder:
##
##   <godot> --headless --path "$PWD" --script res://tools/bot_report.gd -- --mode stalkleheads
##
## Optional, after the `--`: `--mode base|stalkleheads` (base), `--matches N`
## (60), `--bots N` (4), `--years N` (10), `--from N`, the first seed (1000).
##
## Every match has one person who never trades, because a year needs a person.


func _init() -> void:
	var settings: Dictionary[String, String] = {
		"mode": "base", "matches": "60", "bots": "4", "years": "10", "from": "1000",
	}
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in range(0, args.size() - 1, 2):
		settings[args[index].trim_prefix("--")] = args[index + 1]
	_report(settings)
	quit()


func _report(chosen: Dictionary[String, String]) -> void:
	var mode: GameMode.Value = GameMode.Value.BASE
	if chosen["mode"] == "stalkleheads":
		mode = GameMode.Value.STALKLEHEADS
	var library: ContentLibrary = MatchSetup.load_library(mode)
	var worths: Array[int] = []
	var held: int = 0
	var broke: int = 0
	var idle_years: int = 0
	var bot_years: int = 0
	for number: int in chosen["matches"].to_int():
		var settings: GameSettings = GameSettings.new()
		settings.mode = mode
		settings.loans_enabled = true
		settings.max_years = chosen["years"].to_int()
		settings.bot_count = chosen["bots"].to_int()
		settings.rng_seed = chosen["from"].to_int() + number
		var session: LocalSession = LocalSession.create(settings, library)
		while not session.state().is_over:
			session.set_ready(&"p0", true)
			for player: PlayerState in session.state().players:
				if player.is_bot and session.state().is_trading_open():
					bot_years += 1
					held += player.held_stalk_ids().size()
					if player.held_stalk_ids().is_empty():
						idle_years += 1
		for player: PlayerState in session.state().players:
			if player.is_bot:
				worths.append(player.net_worth)
				if player.is_bankrupt:
					broke += 1
		session.free()

	worths.sort()
	@warning_ignore("integer_division")
	var tenth: int = worths.size() / 10
	@warning_ignore("integer_division")
	var middle: int = worths.size() / 2
	print("%s, %s years: %d bots over %s matches" % [
		GameMode.label(mode), chosen["years"], worths.size(), chosen["matches"],
	])
	print("  middle $%d, worst tenth under $%d, best tenth over $%d" % [
		worths[middle], worths[tenth], worths[worths.size() - 1 - tenth],
	])
	print("  broke %d, stalks held %.1f, years holding nothing %d of %d" % [
		broke, float(held) / bot_years, idle_years, bot_years,
	])

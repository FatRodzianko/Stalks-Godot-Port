extends SceneTree
## The StalkleHeads balance tool (phase S2, pointed at the real year in S3):
## plays many seeded matches over the real `src/sim/` pipeline and prints the strategy table of
## docs/stalkleheads-design.md §2.6.
##
##     <godot> --headless --script res://tools/balance_report.gd
##     <godot> --headless --script res://tools/balance_report.gd -- --years=25
##
## Arguments go after a lone `--`, which tells Godot the rest are the script's:
##
##   --years=N          match length (default 10)
##   --seeds=N          how many matches (default 400)
##   --first-seed=N     the first seed; seeds run N, N+1, ... (default 0)
##   --strategies=A,B   which strategies play (default the ten; WHISPER, which
##                      reads only the whispers, plays only when named)
##   --flow=MODE        what feeds the flow term: all (the desk and the players,
##                      as in the game; default), desk, or none
##
## Balance levers, for a sweep. Each overrides a published number for this run
## only; the defaults in src/sim/ never change (tools/balance/levers.gd):
##
##   --premium=G,S,L,D,X   regime premiums, GROWTH to DISTRESS, turns of multiple
##   --premium-scale=F     the published premium spread times F (2.5 = first draft)
##   --growth-stay=N       GROWTH's stay chance in percent (published 42)
##   --ageing=N            ageing points a year in GROWTH and SLOWING (published 10)
##   --no-squeeze          no short squeeze can fire (§5.3)
##   --squeeze-chance=N    a flat squeeze chance in a flagged year, percent
##                         (published: 20 at the flag rising to 50 at 75% shorted)
##   --squeeze-chance-curve=P1:C1,P2:C2  the chance by the most shorted flagged
##                         company's short percent: C1 at P1 or less, C2 at P2
##                         or more, a straight line between (D271)
##   --squeeze-size=N      squeeze price change (published +25, the template's)
##   --short-target=T      what the SHORT traders bet against: highpe (published)
##                         or slowest (decisions.md D168, D169)
##   --retention-slope=F   slope of the income trade-off, §3.10a (published 1;
##                         0.5 halves it, 0 removes it)
##   --flow-limit=F        flow clamp, fraction of fair value (published 0.05)
##   --flow-limit-99=F     scale the flow clamp from its ten-year value to F
##                         at 99 years (§13.2); unscaled by default
##   --flag-at=N           short-interest flag threshold, percent of shares
##                         outstanding (published 10)
##   --whispers=N          shared ordinary whispers a round (published 1); these
##                         change only what the WHISPER players hear (D236)
##   --personal-whispers=N personal whispers each player hears a round
##                         (published 1; 0 = shared only, D248)
##   --whisper-odds=A,B,C,D,E  each source's chance of the truth, Rock Solid to
##                         Gossip (published 65,40,30,20,10)
##   --whisper-near=A,B,C,D,E  each source's chance of a band one away, Rock
##                         Solid to Gossip (published 35,35,35,35,30)
##   --no-squeeze-whisper  no squeeze or crash whisper is heard
##   --whisper-sources=A,B,C,D,E  how often each source is picked, as weights,
##                         Rock Solid to Gossip (published 5,10,25,30,30)
##   --reputation=on|off   whisper-source reputation (D304; published on)
##   --rep-climb=N         meter at which a source climbs a word (published 40)
##   --rep-drop=N          meter below 0 at which it drops one (published 20)
##   --rep-heard=word|person  how often a source is heard: by its word now
##                         or the word it started with (published word)
##
## Trading on margin (docs/margin-trading-study.md, phase M0). Written before the
## game had a margin account, so these are not overrides of a published number but
## the tool's own model of the accepted rules (decisions.md D266); the game's rules
## are `MarginRules`:
##
##   --margin=L            leverage a borrowing strategy rebalances to (1 = no
##                         borrowing, the default; 1.5 = the accepted limit)
##   --margin-rate=F       yearly interest on what is owed (default 0.08)
##   --margin-call=F       a call below this share of holdings (default 0.30)
##   --margin-clear=F      a forced sale back to this share (default 0.40)
##   --margin-who=A,B      which strategies borrow (default every one playing)
##
## The investor crowd, "the Street" (tools/balance/lever_crowd.gd), is also the
## tool's own: the game has no crowd. A study, not a published number:
##
##   --flow-gain=F         every recorded net share times F before pricing; the
##                         same as scaling PriceIdentity.FLOW_GAIN (1 = published)
##   --crowd=F             a crowd with F times the desk's starting money (0 = none)
##   --crowd-picks=N       companies each cohort holds (default 4)
##   --crowd-hedge=F       share of a cohort's money off-strategy (default 0.2)
##   --crowd-speed=F       share of the way to its target a cohort moves a year (0.5)
##   --crowd-switch=F      share of the crowd's money re-handed by rank a year (0.1)
##   --crowd-memory=N      years of return the crowd's fashion ranks by (1)
##   --crowd-handout=H     fashion's handout: rank (8:7:...:1), rank2, rank3 or return
##   --crowd-shorts        the crowd's shorts count in short interest
##   --no-pump-flow        the PUMP player's own trades never reach a price
##   --impact=S            price impact strength (study): trading a fraction f
##                         of a company in one window costs about S*f extra
##   --impact-limit=L      the most one share's price moves, default 0.5
##   --net-trades          players trade only the difference (impact's baseline)
##   --market-news=M       shipped (default), none, or even: every company
##                         with the same five market news lines
##   --tide=N              the market tide moves +/-N points a year, in place
##                         of the game's 50; 0 = no tide
##   --tide-keep=F         share of the tide kept each year; 1 (the game's) = a walk
##   --tide-limit=F        the tide's limit either way, in place of the game's 120
##   --bond-rate=F         the bond's coupon moves F dollars from 3 at the tide's
##                         limit, in place of the game's 2; 0 = a fixed coupon
##   --sentiment-gain=F    sentiment's gain as a multiple of the published one
##   --news-percent        market news amounts are percent of the price (study)
##   --distress-margin=F   the margin DISTRESS pulls toward, published 1 (study)
##   --fail-below=N        a company fails below this price, not at 0 (study)
##   --distress-years-fail=N  a company fails in its Nth straight DISTRESS year (study)
##   --reverse-split-below=N  ten shares become one under this price (study)
##   --distress-drain=N    dollars off the price per straight DISTRESS year (study)
##   --distress-loss=N     what a DISTRESS year costs, in place of the game's size
##   --collapse-chance=N   percent chance of failing per straight DISTRESS year (study)
##   --growth-shift=N      points added to every growth roll (study)
##   --distress-shift=N    points added to a growth roll drawn in DISTRESS (study)
##
## PUMP, named with --strategies, plays as TREND and in the last window puts
## everything into TREND's top pick, so its own buying lifts its closing price.
##
## Every run also prints how often the flow cap was full ("flow cap:").
##
## The year is the game's own, `EarningsYearResolver`, since S3 (through
## tools/balance/lever_year.gd, which only adds the levers), and so is the NPC
## desk, since S4. See docs/development.md and docs/testing.md for what the
## numbers mean and what they cannot tell you.


const BalanceMatch := preload("res://tools/balance/balance_match.gd")
const Levers := preload("res://tools/balance/levers.gd")
const LeverDesk := preload("res://tools/balance/lever_desk.gd")

## A strategy "is a contender" when it wins at least this share of matches.
const CONTENDER_PERCENT: float = 4.0

## P4: the leading strategy's win share at the default length must be under
## this (§1). Recorded, not asserted, at any other length.
const P4_CEILING_PERCENT: float = 30.0
const P4_LENGTH: int = 10

const USAGE: String = """Usage: <godot> --headless --script res://tools/balance_report.gd -- [options]
  --years=N          match length (default 10)
  --seeds=N          how many matches (default 400)
  --first-seed=N     first seed (default 0)
  --strategies=A,B   any of HOLD,LOWPE,HIGHPE,TREND,MOMENTUM,CONTRARIAN,INCOME,FOLLOW,RANDOM,BOND
                     (the default ten) and WHISPER (named only)
  --flow=MODE        all (desk and players, default), desk, or none
  --premium=G,S,L,D,X   regime premiums, GROWTH..DISTRESS (published 1.2,0,0.24,-0.6,-1.4)
  --premium-scale=F     published premium spread times F
  --growth-stay=N       GROWTH's stay chance, 0-100 (published 42)
  --ageing=N            ageing points a year in GROWTH and SLOWING (published 10)
  --no-squeeze          no short squeeze can fire
  --squeeze-chance=N    a flat squeeze chance in a flagged year, 0-100
  --squeeze-chance-curve=P1:C1,P2:C2  chance by short percent (published 10:20,75:50)
  --squeeze-size=N      squeeze price change, 0 or more (published 25)
  --short-target=T      highpe (published) or slowest
  --retention-slope=F   income trade-off slope (published 1)
  --flow-limit=F        flow clamp, fraction of fair value (published 0.05)
  --flow-limit-99=F     flow clamp at 99 years, scaled from 10 years
  --flag-at=N           short-interest flag threshold, percent (published 10)
  --whispers=N          shared ordinary whispers a round, for WHISPER (published 1)
  --personal-whispers=N personal whispers a round, for WHISPER (published 1)
  --whisper-odds=A,B,C,D,E  sources' truth chances (published 65,40,30,20,10)
  --whisper-near=A,B,C,D,E  sources' one-band-off chances (published 35,35,35,35,30)
  --no-squeeze-whisper  no squeeze or crash whisper, for WHISPER
  --whisper-sources=A,B,C,D,E  source weights, for WHISPER (published 5,10,25,30,30)
  --reputation=on|off   whisper-source reputation, for WHISPER (published on)
  --rep-climb=N         reputation meter to climb a word (published 40)
  --rep-drop=N          reputation meter below 0 to drop a word (published 20)
  --rep-heard=word|person  sources heard by word now or starting word (published word)
  --margin=L            leverage when borrowing on margin (1 = none, default)
  --margin-rate=F       yearly margin interest (default 0.08)
  --margin-call=F       call below this share of holdings (default 0.30)
  --margin-clear=F      forced sale back to this share (default 0.40)
  --margin-who=A,B      which strategies borrow (default all playing)
  --flow-gain=F         multiply every recorded net share by F before pricing (1 = published)
  --crowd=F             investor crowd with F times the desk's money (0 = none, default)
  --crowd-picks=N       companies a crowd cohort holds (default 4)
  --crowd-hedge=F       share of a cohort's money off-strategy (default 0.2)
  --crowd-speed=F       share of the way a cohort moves to its target each year (default 0.5)
  --crowd-switch=F      share of the crowd's money re-handed by last year's rank (default 0.1)
  --crowd-memory=N      years of return the crowd's fashion ranks by (default 1)
  --crowd-handout=H     fashion's handout: rank (default), rank2, rank3 or return
  --crowd-shorts        the crowd's shorts count in short interest
  --no-pump-flow        the PUMP player's own trades never reach a price
  --impact=S            price impact strength (study): trading a fraction f
                        of a company in one window costs about S*f extra
  --impact-limit=L      the most one share's price moves, default 0.5
  --net-trades          players trade only the difference (impact's baseline)
  --market-news=M       shipped (default), none, or even: every company
                        with the same five market news lines
  --tide=N              the market tide moves +/-N points a year, in place
                        of the game's 50; 0 = no tide
  --tide-keep=F         share of the tide kept each year; 1 (the game's) = a walk
  --tide-limit=F        the tide's limit either way, in place of the game's 120
  --bond-rate=F         the bond's coupon moves F dollars from 3 at the tide's
                        limit, in place of the game's 2; 0 = a fixed coupon
  --sentiment-gain=F    sentiment's gain as a multiple of the published one
  --news-percent        market news amounts are percent of the price (study)
  --distress-margin=F   the margin DISTRESS pulls toward, published 1 (study)
  --fail-below=N        a company fails below this price, not at 0 (study)
  --distress-years-fail=N  a company fails in its Nth straight DISTRESS year (study)
  --reverse-split-below=N  ten shares become one under this price (study)
  --distress-drain=N    dollars off the price per straight DISTRESS year (study)
  --distress-loss=N     what a DISTRESS year costs, in place of the game's size
  --collapse-chance=N   percent chance of failing per straight DISTRESS year (study)
  --growth-shift=N      points added to every growth roll (study)
  --distress-shift=N    points added to a growth roll drawn in DISTRESS (study)"""


func _init() -> void:
	var years: int = P4_LENGTH
	var seeds: int = 400
	var first_seed: int = 0
	var flow: StringName = BalanceMatch.FLOW_ALL
	var strategies: Array[StringName] = BalanceMatch.ALL_STRATEGIES.duplicate()
	var levers: Levers = Levers.new()

	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		var value: String = ""
		if parts.size() > 1:
			value = parts[1]
		match parts[0]:
			"--years":
				years = value.to_int()
			"--seeds":
				seeds = value.to_int()
			"--first-seed":
				first_seed = value.to_int()
			"--flow":
				flow = StringName(value.to_lower())
				if flow not in BalanceMatch.FLOW_MODES:
					_fail("--flow must be all, desk or none.")
					return
			"--no-squeeze":
				levers.squeeze = false
			"--squeeze-chance":
				levers.squeeze_chance = value.to_int()
				if levers.squeeze_chance < 0 or levers.squeeze_chance > 100:
					_fail("--squeeze-chance must be 0 to 100.")
					return
			"--squeeze-chance-curve":
				var points: PackedStringArray = value.split(",", false)
				if points.size() != 2:
					_fail("--squeeze-chance-curve needs two points, P1:C1,P2:C2.")
					return
				levers.squeeze_chance_curve = []
				for point: String in points:
					var pair: PackedStringArray = point.split(":", false)
					if pair.size() != 2:
						_fail("--squeeze-chance-curve points are short percent:chance.")
						return
					levers.squeeze_chance_curve.append(Vector2(pair[0].to_float(), pair[1].to_float()))
				if levers.squeeze_chance_curve[1].x <= levers.squeeze_chance_curve[0].x:
					_fail("--squeeze-chance-curve's second short percent must be above the first.")
					return
			"--squeeze-size":
				levers.squeeze_size = value.to_int()
				if levers.squeeze_size < 0:
					_fail("--squeeze-size must be 0 or more.")
					return
			"--short-target":
				levers.short_target = StringName(value.to_lower())
				if levers.short_target not in LeverDesk.SHORT_TARGETS:
					_fail("--short-target must be highpe or slowest.")
					return
			"--retention-slope":
				levers.retention_slope = value.to_float()
				if levers.retention_slope < 0.0 or levers.retention_slope > 2.0:
					_fail("--retention-slope must be 0 to 2.")
					return
			"--flow-limit":
				levers.flow_limit = value.to_float()
				if levers.flow_limit < 0.0:
					_fail("--flow-limit must be 0 or more.")
					return
			"--flow-limit-99":
				levers.flow_limit_at_99 = value.to_float()
				if levers.flow_limit_at_99 < 0.0:
					_fail("--flow-limit-99 must be 0 or more.")
					return
			"--flag-at":
				levers.flag_at = value.to_float()
				if levers.flag_at <= 0.0:
					_fail("--flag-at must be above 0.")
					return
			"--whispers":
				levers.whisper_count = value.to_int()
				if levers.whisper_count < 0:
					_fail("--whispers must be 0 or more.")
					return
			"--personal-whispers":
				levers.personal_whisper_count = value.to_int()
				if levers.personal_whisper_count < 0:
					_fail("--personal-whispers must be 0 or more.")
					return
			"--whisper-odds":
				var chances: PackedStringArray = value.split(",", false)
				if chances.size() != WhisperRules.ALL_SOURCES.size():
					_fail("--whisper-odds needs five numbers, Rock Solid to Gossip.")
					return
				levers.whisper_odds = []
				for chance: String in chances:
					if chance.to_int() < 0 or chance.to_int() > 100:
						_fail("--whisper-odds must be 0 to 100 each.")
						return
					levers.whisper_odds.append(chance.to_int())
			"--whisper-near":
				var nears: PackedStringArray = value.split(",", false)
				if nears.size() != WhisperRules.ALL_SOURCES.size():
					_fail("--whisper-near needs five numbers, Rock Solid to Gossip.")
					return
				levers.whisper_near = []
				for chance: String in nears:
					if chance.to_int() < 0 or chance.to_int() > 100:
						_fail("--whisper-near must be 0 to 100 each.")
						return
					levers.whisper_near.append(chance.to_int())
			"--no-squeeze-whisper":
				levers.squeeze_whispers = false
			"--reputation":
				if value != "on" and value != "off":
					_fail("--reputation must be on or off.")
					return
				levers.reputation = 1 if value == "on" else 0
			"--rep-climb":
				if value.to_int() <= 0:
					_fail("--rep-climb must be above 0.")
					return
				levers.reputation_climb = value.to_int()
			"--rep-drop":
				if value.to_int() <= 0:
					_fail("--rep-drop must be above 0.")
					return
				levers.reputation_drop = value.to_int()
			"--rep-heard":
				if value != "word" and value != "person":
					_fail("--rep-heard must be word or person.")
					return
				levers.reputation_heard = 1 if value == "word" else 0
			"--whisper-sources":
				var weights: PackedStringArray = value.split(",", false)
				if weights.size() != WhisperRules.ALL_SOURCES.size():
					_fail("--whisper-sources needs five weights, Rock Solid to Gossip.")
					return
				levers.whisper_sources = []
				var total: int = 0
				for weight: String in weights:
					if weight.to_int() < 0:
						_fail("--whisper-sources weights must be 0 or more.")
						return
					levers.whisper_sources.append(weight.to_int())
					total += weight.to_int()
				if total <= 0:
					_fail("--whisper-sources needs at least one weight above 0.")
					return
			"--premium":
				var values: PackedStringArray = value.split(",", false)
				if values.size() != EarningsRegime.ALL.size():
					_fail("--premium needs five numbers, GROWTH to DISTRESS.")
					return
				levers.premium = []
				for number: String in values:
					levers.premium.append(number.to_float())
			"--premium-scale":
				levers.premium = Levers.scaled_premium(value.to_float())
			"--growth-stay":
				levers.growth_stay = value.to_int()
				if levers.growth_stay < 0 or levers.growth_stay > 100:
					_fail("--growth-stay must be 0 to 100.")
					return
			"--ageing":
				levers.ageing = value.to_float()
				if levers.ageing < 0.0:
					_fail("--ageing must be 0 or more.")
					return
			"--margin":
				levers.margin = value.to_float()
				if levers.margin < 1.0:
					_fail("--margin must be 1 or more.")
					return
			"--margin-rate":
				levers.margin_rate = value.to_float()
				if levers.margin_rate < 0.0:
					_fail("--margin-rate must be 0 or more.")
					return
			"--margin-call":
				levers.margin_call = value.to_float()
				if levers.margin_call <= 0.0 or levers.margin_call >= 1.0:
					_fail("--margin-call must be between 0 and 1.")
					return
			"--margin-clear":
				levers.margin_clear = value.to_float()
				if levers.margin_clear <= 0.0 or levers.margin_clear >= 1.0:
					_fail("--margin-clear must be between 0 and 1.")
					return
			"--margin-who":
				levers.margin_who = []
				for name: String in value.to_upper().split(",", false):
					levers.margin_who.append(StringName(name))
			"--flow-gain":
				levers.flow_gain = value.to_float()
			"--crowd":
				levers.crowd = value.to_float()
			"--crowd-picks":
				levers.crowd_picks = value.to_int()
			"--crowd-hedge":
				levers.crowd_hedge = value.to_float()
			"--crowd-speed":
				levers.crowd_speed = value.to_float()
			"--crowd-switch":
				levers.crowd_switch = value.to_float()
			"--crowd-memory":
				levers.crowd_memory = value.to_int()
			"--crowd-handout":
				if value not in ["rank", "rank2", "rank3", "return"]:
					_fail("--crowd-handout must be rank, rank2, rank3 or return.")
					return
				levers.crowd_handout = StringName(value)
			"--crowd-shorts":
				levers.crowd_shorts = true
			"--no-pump-flow":
				levers.pump_self_flow = false
			"--impact":
				levers.impact = value.to_float()
				if levers.impact < 0.0:
					_fail("--impact must be 0 or more.")
					return
			"--impact-limit":
				levers.impact_limit = value.to_float()
				if levers.impact_limit <= 0.0 or levers.impact_limit >= 1.0:
					_fail("--impact-limit must be between 0 and 1.")
					return
			"--net-trades":
				levers.net_trades = true
			"--news-percent":
				levers.news_percent = true
			"--distress-years-fail":
				levers.distress_years_fail = value.to_int()
			"--distress-drain":
				levers.distress_drain = value.to_int()
			"--distress-loss":
				levers.distress_loss = value.to_int()
			"--collapse-chance":
				levers.collapse_chance = value.to_int()
			"--reverse-split-below":
				levers.reverse_split_below = value.to_int()
			"--growth-shift":
				levers.growth_shift = value.to_int()
			"--distress-shift":
				levers.distress_shift = value.to_int()
			"--distress-margin":
				levers.distress_margin = value.to_float()
			"--fail-below":
				levers.fail_below = value.to_int()
			"--tide":
				levers.tide_swing = value.to_int()
				if levers.tide_swing < 0:
					_fail("--tide must be 0 or more.")
					return
			"--tide-keep":
				levers.tide_keep = value.to_float()
				if levers.tide_keep < 0.0 or levers.tide_keep > 1.0:
					_fail("--tide-keep must be 0 to 1.")
					return
			"--tide-limit":
				levers.tide_limit = value.to_float()
			"--bond-rate":
				levers.bond_rate_swing = value.to_float()
				if not value.is_valid_float() or levers.bond_rate_swing < 0.0 or levers.bond_rate_swing > 3.0:
					_fail("--bond-rate must be 0 to 3.")
					return
			"--sentiment-gain":
				levers.sentiment_gain = value.to_float()
			"--market-news":
				if value not in ["shipped", "none", "even"]:
					_fail("--market-news must be shipped, none or even.")
					return
				levers.market_news = StringName(value)
			"--strategies":
				strategies = []
				for name: String in value.to_upper().split(",", false):
					strategies.append(StringName(name))
			_:
				_fail("Unknown argument: %s" % argument)
				return
	if years < 1 or seeds < 1:
		_fail("--years and --seeds must be at least 1.")
		return
	for strategy: StringName in strategies:
		if strategy not in BalanceMatch.KNOWN_STRATEGIES:
			_fail("Unknown strategy: %s" % strategy)
			return
	if strategies.is_empty():
		_fail("--strategies named none.")
		return
	for strategy: StringName in levers.margin_who:
		if strategy not in strategies:
			_fail("--margin-who names a strategy not playing: %s" % strategy)
			return
	if levers.margin_clear < levers.margin_call:
		_fail("--margin-clear must be at least --margin-call.")
		return

	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	if not library.is_valid():
		print("Content did not load:")
		for problem: String in library.errors:
			print("  ", problem)
		quit(1)
		return

	var started: int = Time.get_ticks_msec()
	var runs: Array[BalanceMatch.Result] = []
	for match_seed: int in range(first_seed, first_seed + seeds):
		runs.append(BalanceMatch.play(library, match_seed, years, strategies, flow, levers))
	var seconds: float = float(Time.get_ticks_msec() - started) / 1000.0

	_print_report(runs, strategies, years, seeds, first_seed, flow, levers)
	print("ran in %.1f s" % seconds)
	quit()


func _print_report(
	runs: Array[BalanceMatch.Result],
	strategies: Array[StringName],
	years: int,
	seeds: int,
	first_seed: int,
	flow: StringName,
	levers: Levers,
) -> void:
	var flow_note: String = "flow from the desk and the players"
	if flow == BalanceMatch.FLOW_DESK:
		flow_note = "flow from the desk only"
	elif flow == BalanceMatch.FLOW_NONE:
		flow_note = "no flow (the desk trades, nothing reaches a price)"
	print("=== StalkleHeads balance: %d years, %d seeds from %d, %s ===" % [
		years, seeds, first_seed, flow_note,
	])
	print("market: EarningsYearResolver (src/sim), the shipped market news and NPC desk")
	print("levers: %s" % levers.describe())

	var splits: float = 0.0
	var bankruptcies: float = 0.0
	var mean_move: float = 0.0
	var bull_rate: float = 0.0
	var finals: Array[int] = []
	var squeezes: float = 0.0
	var flagged: float = 0.0
	var best_npc: Dictionary[String, int] = {}
	for run: BalanceMatch.Result in runs:
		squeezes += run.squeezes
		flagged += float(run.flagged_years) / float(run.years)
		best_npc[run.best_npc_strategy] = best_npc.get(run.best_npc_strategy, 0) + 1
		splits += run.splits
		bankruptcies += run.bankruptcies
		bull_rate += float(run.bull_years) / float(run.years)
		mean_move += _mean_of(run.moves)
		finals.append_array(run.final_prices)
	var count: float = float(runs.size())
	print("splits per match       mean %5.2f   bankruptcies mean %5.2f" % [
		splits / count, bankruptcies / count,
	])
	print("mean |yearly change|   %5.2f   bull year rate %5.3f" % [
		mean_move / count, bull_rate / count,
	])
	print("short squeezes per match %5.2f   years with a company flagged %5.3f" % [
		squeezes / count, flagged / count,
	])
	var npc_names: Array[String] = best_npc.keys()
	npc_names.sort()
	var npc_parts: PackedStringArray = []
	for npc_name: String in npc_names:
		npc_parts.append("%s %.1f%%" % [npc_name, 100.0 * float(best_npc[npc_name]) / count])
	print("best NPC trader at the end, by strategy: %s" % ", ".join(npc_parts))
	var flow_years: float = 0.0
	var flow_capped: float = 0.0
	var flow_traded: float = 0.0
	var flow_fill: float = 0.0
	var flow_over: float = 0.0
	var crowd_gross: float = 0.0
	var all_gross: float = 0.0
	var capital: Array[float] = []
	var crowd_bytes: int = 0
	var crowd_top: float = 0.0
	var crowd_bottom: float = 0.0
	var crowd_leaders: Dictionary[String, int] = {}
	for run: BalanceMatch.Result in runs:
		crowd_bytes = maxi(crowd_bytes, run.crowd_bytes)
		crowd_top += run.crowd_top / count
		crowd_bottom += run.crowd_bottom / count
		if not run.crowd_leader.is_empty():
			crowd_leaders[run.crowd_leader] = crowd_leaders.get(run.crowd_leader, 0) + 1
		flow_years += run.flow_years
		flow_capped += run.flow_capped
		flow_traded += run.flow_traded
		flow_fill += run.flow_fill
		flow_over += run.flow_over_alone
		crowd_gross += run.crowd_gross
		all_gross += run.all_gross
		for index: int in run.crowd_capital.size():
			if capital.size() <= index:
				capital.append(0.0)
			capital[index] += run.crowd_capital[index] / count
	flow_years = maxf(1.0, flow_years)
	var capped_share: float = 100.0 * flow_capped / flow_years
	var fill_mean: float = 100.0 * flow_fill / flow_years
	print("flow cap: company-years capped %.1f%%, with any trading %.1f%%, over the cap from one year alone %.1f%%, mean fill %.1f%%" % [
		capped_share, 100.0 * flow_traded / flow_years, 100.0 * flow_over / flow_years, fill_mean,
	])
	var crowd_share: float = 100.0 * crowd_gross / maxf(1.0, all_gross)
	if not capital.is_empty():
		var parts: PackedStringArray = []
		for index: int in capital.size():
			parts.append("%s %.0f%%" % [NpcStrategy.name_of(NpcStrategy.ALL[index]), 100.0 * capital[index]])
		print("crowd: %.1f%% of all net shares priced; its money at the end: %s; its books %d bytes on the wire" % [crowd_share, ", ".join(parts), crowd_bytes])
		var leader_parts: PackedStringArray = []
		var leader_names: Array[String] = crowd_leaders.keys()
		leader_names.sort()
		for leader_name: String in leader_names:
			leader_parts.append("%s %.0f%%" % [leader_name, 100.0 * float(crowd_leaders[leader_name]) / count])
		print("fashion: largest cohort holds %.1f%% of the crowd's money on average, smallest %.1f%% (even = 12.5%%); most often in fashion: %s" % [
			100.0 * crowd_top, 100.0 * crowd_bottom, ", ".join(leader_parts),
		])
	var news_years: float = 0.0
	var all_years: float = 0.0
	var news_hits: Dictionary[StringName, int] = {}
	for run: BalanceMatch.Result in runs:
		news_years += run.news_years
		all_years += run.years
		for company_id: StringName in run.news_hits:
			news_hits[company_id] = news_hits.get(company_id, 0) + run.news_hits[company_id]
	var most_hit: float = 0.0
	var least_hit: float = 0.0
	if not news_hits.is_empty():
		most_hit = 100.0 * float(news_hits.values().max()) / all_years
		if news_hits.size() >= 18:
			least_hit = 100.0 * float(news_hits.values().min()) / all_years
	print("market news: moved a price in %.1f%% of years; companies ever hit %d; the most-hit company in %.1f%% of years, the least-hit in %.1f%%" % [
		100.0 * news_years / all_years, news_hits.size(), most_hit, least_hit,
	])
	var together: float = 0.0
	var together_years: float = 0.0
	var broad_years: float = 0.0
	var index_abs: float = 0.0
	for run: BalanceMatch.Result in runs:
		together += run.together
		together_years += run.together_years
		broad_years += run.broad_years
		index_abs += run.index_abs
	together_years = maxf(1.0, together_years)
	var together_pct: float = 100.0 * together / together_years
	var broad_pct: float = 100.0 * broad_years / together_years
	var index_mean: float = index_abs / maxf(1.0, all_years)
	print("together: in a typical year %.1f%% of the companies that moved went the same way; three-quarters or more did in %.1f%% of years; mean |index move| %.1f%%" % [
		together_pct, broad_pct, index_mean,
	])
	var impact_note: String = ""
	if levers.trades_net():
		impact_note = _print_impact(runs, strategies)
	finals.sort()
	var zeros: int = finals.count(0)
	print("final price           p10 %5d  median %5d  p90 %5d  max %5d  zero %d%%" % [
		finals[finals.size() / 10], finals[finals.size() / 2],
		finals[finals.size() * 9 / 10], finals[-1], 100 * zeros / finals.size(),
	])

	var wins: Dictionary[StringName, int] = {}
	for strategy: StringName in strategies:
		wins[strategy] = 0
	for run: BalanceMatch.Result in runs:
		var best: int = run.net_worth.values().max()
		for strategy: StringName in strategies:
			if run.net_worth[strategy] == best:
				wins[strategy] += 1

	print("  strategy        median net   mean net    win share        p10        p90")
	var leader: StringName = strategies[0]
	var medians: Dictionary[StringName, int] = {}
	var contenders: int = 0
	for strategy: StringName in strategies:
		var values: Array[int] = []
		var total: float = 0.0
		for run: BalanceMatch.Result in runs:
			values.append(run.net_worth[strategy])
			total += run.net_worth[strategy]
		values.sort()
		medians[strategy] = values[values.size() / 2]
		if 100.0 * float(wins[strategy]) / count >= CONTENDER_PERCENT:
			contenders += 1
		print("  %-14s %10d %10d   %5.1f%% %10d %10d" % [
			strategy, values[values.size() / 2], int(total / count),
			100.0 * float(wins[strategy]) / count,
			values[values.size() / 10], values[values.size() * 9 / 10],
		])
		if wins[strategy] > wins[leader]:
			leader = strategy

	var top: float = 100.0 * float(wins[leader]) / count
	var verdict: String = "recorded, not asserted: P4 is scoped to %d years (§1)" % P4_LENGTH
	if years == P4_LENGTH:
		verdict = "P4 HOLDS"
		if top >= P4_CEILING_PERCENT:
			verdict = "P4 FAILS"
	print("  leading strategy win share: %.1f%% (%s)   ceiling %.0f%%: %s" % [
		top, leader, P4_CEILING_PERCENT, verdict,
	])
	print("  strategies winning at least %.0f%%: %d of %d" % [
		CONTENDER_PERCENT, contenders, strategies.size(),
	])
	var random_vs_leader: String = "n/a"
	if medians.has(&"RANDOM") and medians[leader] != 0:
		random_vs_leader = "%.2f" % (float(medians[&"RANDOM"]) / float(medians[leader]))
		print("  RANDOM median / leader median (P3): %s" % random_vs_leader)
	var timer_note: String = ""
	for timer: StringName in [&"DIPPER", &"RIDER", &"REBOUND", &"INDEX", &"PENNY", &"PENNY10", &"SAVER", &"TSAVER"]:
		if medians.has(timer):
			timer_note += " %s=%.1f/%d" % [String(timer).to_lower(), 100.0 * float(wins[timer]) / count, medians[timer]]
	var margin_note: String = ""
	if levers.changes_margin():
		margin_note = _print_margin(runs, strategies, levers)

	# One line with every figure a sweep compares, for grep.
	var share: Dictionary[StringName, String] = {}
	for strategy: StringName in [&"TREND", &"LOWPE", &"HIGHPE", &"FOLLOW", &"INCOME", &"BOND", &"WHISPER", &"PUMP"]:
		share[strategy] = "-"
		if wins.has(strategy):
			share[strategy] = "%.1f" % (100.0 * float(wins[strategy]) / count)
	print("summary: years=%d flow=%s leader=%s %.1f trend=%s lowpe=%s highpe=%s follow=%s income=%s bond=%s whisper=%s pump=%s contenders=%d bull=%.3f splits=%.2f bankruptcies=%.2f squeezes=%.2f flagged=%.3f random/leader=%s capped=%.1f fill=%.1f crowdshare=%.1f fashiontop=%.1f fashionbottom=%.1f" % [
		years, flow, leader, top, share[&"TREND"], share[&"LOWPE"], share[&"HIGHPE"], share[&"FOLLOW"],
		share[&"INCOME"], share[&"BOND"], share[&"WHISPER"], share[&"PUMP"], contenders,
		bull_rate / count, splits / count, bankruptcies / count, squeezes / count, flagged / count,
		random_vs_leader, capped_share, fill_mean, crowd_share, 100.0 * crowd_top, 100.0 * crowd_bottom,
	] + timer_note + " together=%.1f broad=%.1f index=%.1f" % [together_pct, broad_pct, index_mean] + impact_note + margin_note)


## What price impact cost, the players' and the desk's, and each strategy's
## extra against its own mean net worth. Returns the summary line's part.
func _print_impact(runs: Array[BalanceMatch.Result], strategies: Array[StringName]) -> String:
	var player_value: float = 0.0
	var player_extra: float = 0.0
	var player_orders: float = 0.0
	var player_over: float = 0.0
	var desk_value: float = 0.0
	var desk_extra: float = 0.0
	var desk_orders: float = 0.0
	var desk_over: float = 0.0
	for run: BalanceMatch.Result in runs:
		player_value += run.impact_player_value
		player_extra += run.impact_player_extra
		player_orders += run.impact_player_orders
		player_over += run.impact_player_over
		desk_value += run.impact_desk_value
		desk_extra += run.impact_desk_extra
		desk_orders += run.impact_desk_orders
		desk_over += run.impact_desk_over
	var player_pct: float = 100.0 * player_extra / maxf(1.0, player_value)
	var player_over_pct: float = 100.0 * player_over / maxf(1.0, player_orders)
	var desk_pct: float = 100.0 * desk_extra / maxf(1.0, desk_value)
	var desk_over_pct: float = 100.0 * desk_over / maxf(1.0, desk_orders)
	print("impact: players paid %.2f%% extra on what they traded, %.1f%% of their orders over 1%% extra; the desk %.2f%%, %.1f%% of its orders" % [
		player_pct, player_over_pct, desk_pct, desk_over_pct,
	])
	var parts: PackedStringArray = []
	for strategy: StringName in strategies:
		var extra: float = 0.0
		var worth: float = 0.0
		for run: BalanceMatch.Result in runs:
			extra += run.impact_extra_by.get(strategy, 0)
			worth += run.net_worth[strategy]
		parts.append("%s %.1f%%" % [strategy, 100.0 * extra / maxf(1.0, absf(worth))])
	print("impact paid over a match, against the strategy's mean net worth: %s" % ", ".join(parts))
	return " impact=%.2f orders_over=%.1f desk_impact=%.2f desk_over=%.1f" % [
		player_pct, player_over_pct, desk_pct, desk_over_pct,
	]


## The borrowing strategies' calls, forced sales and wipe-outs, per match.
## Returns the summary line's margin part.
func _print_margin(runs: Array[BalanceMatch.Result], strategies: Array[StringName], levers: Levers) -> String:
	var count: float = float(runs.size())
	print("  margin: %s" % levers.describe())
	print("  borrower        calls/match  forced sales/match  wiped out  owed at end (mean)")
	var wiped_total: float = 0.0
	var borrowers: int = 0
	for strategy: StringName in strategies:
		if not levers.borrows(strategy):
			continue
		borrowers += 1
		var calls: float = 0.0
		var sales: float = 0.0
		var wiped: float = 0.0
		var owed: float = 0.0
		for run: BalanceMatch.Result in runs:
			calls += run.margin_calls.get(strategy, 0)
			sales += run.forced_sales.get(strategy, 0)
			owed += run.margin_owed.get(strategy, 0)
			if run.wiped_out.get(strategy, false):
				wiped += 1.0
		wiped_total += wiped
		print("  %-14s  %10.2f  %18.2f  %8.1f%%  %18d" % [
			strategy, calls / count, sales / count, 100.0 * wiped / count, int(owed / count),
		])
	return " margin=%.2f rate=%.3f call=%.2f clear=%.2f wiped=%.1f" % [
		levers.margin, levers.margin_rate, levers.margin_call, levers.margin_clear,
		100.0 * wiped_total / maxf(1.0, count * borrowers),
	]


func _mean_of(values: Array[int]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value: int in values:
		total += value
	return total / float(values.size())


func _fail(message: String) -> void:
	print(message)
	print(USAGE)
	quit(1)

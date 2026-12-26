class_name MatchAuthority
extends RefCounted
## The one place a match is allowed to change. Validates an action, applies it,
## and says yes or no.
##
## Pure: no nodes, no signals, no peers, no `await`. A session wraps this and
## turns its return values into signals; the host wraps the same object and also
## broadcasts. One implementation of "what actually happens", used by offline play
## and by the host alike, so the two can never drift apart.
##
## **Every method returns a rejection reason, or an empty string for accepted.**
## Nothing here throws, pushes an error, or decides how to tell the player — that
## is presentation, and it lives in the session and the UI.
##
## This exists because the rules must not live in a Node. See docs/decisions.md
## D43 and the architecture rule in CLAUDE.md: if a change makes the economy
## depend on the scene tree, the change is wrong.
##
## **It does not know which game mode it is running.** `MatchSetup` hands it a
## state and a `YearPipeline` built for the mode, and every accepted trade is
## passed to that pipeline (`record_trade`), which in StalkleHeads is next
## year's flow and in the base game is nothing. See decisions.md D171.


var state: GameState
var _resolver: YearPipeline
var _rng: RandomNumberGenerator


func _init(
	game_state: GameState,
	resolver: YearPipeline,
	rng: RandomNumberGenerator,
) -> void:
	state = game_state
	_resolver = resolver
	_rng = rng
	# A match saved or hosted by a version that did not keep what was paid.
	PerformanceRules.adopt_unrecorded(state)


# -------------------------------------------------------------------- the actions

## `allow_borrow` is the player's own Buy on margin switch, carried by the
## request (decisions.md D268): the host never borrows for a player who has not
## switched it on. It means nothing unless the match has margin.
func buy(player_id: StringName, stalk_id: StringName, shares: int, allow_borrow: bool = false) -> String:
	var player: PlayerState = state.player_by_id(player_id)
	var stalk: StalkState = state.stalk_by_id(stalk_id)
	if player == null or stalk == null:
		return "Unknown player or stalk."

	if state.settings != null and state.settings.margin_enabled:
		var on_margin: String = MarginRules.validate_buy(player, stalk, shares, state, allow_borrow)
		if not on_margin.is_empty():
			return on_margin
		MarginRules.buy(player, stalk, shares)
		_resolver.record_trade(state, stalk_id, shares)
		player.net_worth = TradeRules.net_worth(player, state)
		return ""

	var reason: String = TradeRules.validate_buy(player, stalk, shares, state)
	if not reason.is_empty():
		return reason

	TradeRules.apply_buy(player, stalk, shares)
	_resolver.record_trade(state, stalk_id, shares)
	player.net_worth = TradeRules.net_worth(player, state)
	return ""


func sell(player_id: StringName, stalk_id: StringName, shares: int) -> String:
	var player: PlayerState = state.player_by_id(player_id)
	var stalk: StalkState = state.stalk_by_id(stalk_id)
	if player == null or stalk == null:
		return "Unknown player or stalk."

	var reason: String = TradeRules.validate_sell(player, stalk, shares, state)
	if not reason.is_empty():
		return reason

	TradeRules.apply_sell(player, stalk, shares)
	_resolver.record_trade(state, stalk_id, -shares)
	player.net_worth = TradeRules.net_worth(player, state)
	return ""


## Borrows cash on margin (MarginRules). Equity does not move, so neither does
## net worth.
func borrow_on_margin(player_id: StringName, amount: int) -> String:
	var player: PlayerState = state.player_by_id(player_id)
	if player == null:
		return "Unknown player."

	var reason: String = MarginRules.validate_borrow(player, amount, state)
	if not reason.is_empty():
		return reason

	MarginRules.borrow(player, amount)
	player.net_worth = TradeRules.net_worth(player, state)
	return ""


## Repays margin from cash. Allowed whenever something is owed, trading open or
## not, as a loan payment is.
func repay_margin(player_id: StringName, amount: int) -> String:
	var player: PlayerState = state.player_by_id(player_id)
	if player == null:
		return "Unknown player."

	var reason: String = MarginRules.validate_repay(player, amount)
	if not reason.is_empty():
		return reason

	MarginRules.repay(player, amount)
	player.net_worth = TradeRules.net_worth(player, state)
	return ""


func take_loan(player_id: StringName, amount: int) -> String:
	var player: PlayerState = state.player_by_id(player_id)
	if player == null:
		return "Unknown player."

	var reason: String = LoanRules.validate_take_loan(player, amount, state)
	if not reason.is_empty():
		return reason

	LoanRules.take_loan(player, amount)
	player.net_worth = TradeRules.net_worth(player, state)
	return ""


func pay_loan(player_id: StringName, amount: int) -> String:
	var player: PlayerState = state.player_by_id(player_id)
	if player == null:
		return "Unknown player."

	var reason: String = LoanRules.validate_payment(player, amount)
	if not reason.is_empty():
		return reason

	LoanRules.apply_payment(player, amount)
	player.net_worth = TradeRules.net_worth(player, state)
	return ""


## Marks a player ready or un-ready. Does **not** advance the year — the caller
## checks `state.all_players_ready()` and calls `advance_year()`, so that the
## session can emit the readiness change before the year resolves.
##
## The loan payment prompt is deliberately advisory: a player with an unpaid loan
## may ready up and take the penalty. The game must never withhold that choice —
## see docs/game-rules.md §9.5.
func set_ready(player_id: StringName, is_ready: bool) -> String:
	if state.is_over:
		return "The game is over."

	var player: PlayerState = state.player_by_id(player_id)
	if player == null:
		return "Unknown player."

	player.is_ready = is_ready
	return ""


## Records the request, so that everybody else's button can offer to answer it.
func request_yeehaw(player_id: StringName) -> String:
	var reason: String = YeehawRules.validate_request(player_id, state)
	if not reason.is_empty():
		return reason
	state.yeehaw_requested_by = player_id
	return ""


## Answers the pending request and clears it. `receiver_of_yeehaw()` says who it
## went to; call it before this, or keep the id yourself.
func give_yeehaw(giver_id: StringName) -> String:
	var reason: String = YeehawRules.validate_give(giver_id, state)
	if not reason.is_empty():
		return reason
	state.yeehaw_requested_by = &""
	return ""


## Who a yeehaw given right now would go to, or an empty id.
func receiver_of_yeehaw() -> StringName:
	return state.yeehaw_requested_by


## Resolves one year. Call only when every player is ready.
##
## An unanswered request does not survive the year. The original left it pending
## forever, which meant one ignored ask locked the button into "Give Yeehaw" for
## the rest of the match and nobody could ask again. A new year is the natural
## place to let it go. See docs/decisions.md D52.
func advance_year() -> YearResult:
	state.yeehaw_requested_by = &""
	return _resolver.advance_year(state, _rng)


## Plays a finished match on past its end: "just one more turn" (D308).
##
## Refused unless the match is over and has not been continued already. Draws
## from the same random stream, where the final year left it, so the same seed
## continued always plays the same extra years and nothing before them moves.
##
## `open_match` is the existing hook for "make sure next year's draws exist":
## the final advance of a StalkleHeads match skips drawing them, and this puts
## them in place. In the base game it does nothing.
func continue_match() -> String:
	if not state.is_over:
		return "The game is not over."
	if state.continued:
		return "The game is already being played on."
	state.is_over = false
	state.continued = true
	_resolver.open_match(state, _rng)
	return ""


## How far this match's random stream has run.
##
## **Part of match state, not a detail of the generator.** A match is
## reproducible from its seed plus the number of draws taken off it, so a new
## host taking over mid-match needs this as much as it needs the prices: seeded
## afresh from `rng_seed` it would deal year one's rolls out all over again.
## Travels in every snapshot (`state_sync.gd`). See docs/decisions.md D105.
func rng_state() -> int:
	return int(_rng.state)


## Picks the random stream up where another host left it.
func adopt_rng_state(value: int) -> void:
	_rng.state = value


## What the year pipeline keeps between years outside the state (the base
## game's event bags), for a saved game. See `YearPipeline.draw_record` and
## decisions.md D452.
func draw_record() -> Dictionary:
	return _resolver.draw_record()


## The seed this match is running on. What makes it reproducible, and worth
## quoting in a bug report.
func seed_value() -> int:
	return state.settings.rng_seed if state != null and state.settings != null else 0

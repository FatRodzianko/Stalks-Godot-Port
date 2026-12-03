extends GutTest
## The host refuses a request it should not act on, **when the request is sent
## raw** - as a modified client would send it, with nothing on the client side
## in the way.
##
## **Why raw.** Every other networked test asks through `ClientSession.request_*`,
## and the client's own `_may_act` stops a request from a peer with no seat
## before it is ever sent. So the host's half of the rule - `_require_player`
## turning a peer it never seated into "nobody", and the economy rules refusing
## a nonsense amount - was never reached by any test (docs/test-audit.md G1 and
## G2). CLAUDE.md puts the authority check on the host, because a client can be
## anything; these tests send what a client can send and look only at the host.
##
## **The peer with no seat.** A real `ClientSession` connects and then does not
## introduce itself, so the host has a socket for it and no player. That is the
## state of a peer between connecting and being seated, or of one that was never
## going to be seated. It sends the very `@rpc` methods an honest client sends.
##
## **What "refused" means here.** The asserts are on the host only: the named
## field the request would have changed, and the whole encoded match, which must
## be identical before and after. The economy RPCs carry no player id - the host
## takes the player from the connection - so "a seated peer naming somebody
## else" has no economy form to test. Messages are the case that does, and
## test_messages_wire.gd covers it.
##
## **Each test can fail.** Making `_require_player` answer a seated player for an
## unknown peer turns every seatless test red; the G2 and rematch tests name the
## line whose removal turns them red. A short frame wait, not a timer, separates
## the send from the check, as in test_networked_session.gd: one loopback round
## trip is two frames.


## Amounts any player can afford from starting cash; none is a rule value.
const SHARES: int = 3
const LOAN_AMOUNT: int = 1000
const MARGIN_AMOUNT: int = 1000

var _library: ContentLibrary
var _harness: NetHarness
## The peer that connected and was never seated.
var _seatless: ClientSession


func after_each() -> void:
	if _harness != null and is_instance_valid(_harness):
		_harness.queue_free()
	_harness = null
	_seatless = null


# ---------------------------------------------------------------------- setups

## A base-game match with loans, at year 2: trading open, loans available.
func _base_match() -> bool:
	_library = ContentLibrary.load_from()
	var settings: GameSettings = StalksFixture.make_settings()
	settings.loans_enabled = true
	if not await _running_match(settings):
		return false
	# Loans open in year 2 (LoanRules.FIRST_YEAR_AVAILABLE).
	await _advance_a_year()
	return _harness.host.state().year == 2


## A StalkleHeads match with a margin account, at year 1. The lobby's Loans
## switch means margin in this mode (MatchSetup.apply_mode_rules, D265).
func _margin_match() -> bool:
	var settings: GameSettings = StalksFixture.make_settings()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.loans_enabled = true
	_library = MatchSetup.load_library(settings.mode)
	if not await _running_match(settings):
		return false
	if not _harness.host.state().settings.margin_enabled:
		fail_test("the match should have a margin account")
		return false
	return true


## A finished base-game match, both players still connected. Ended by setting
## the flag, as test_rematch.gd does: only `is_over` is read by what follows.
func _finished_match() -> bool:
	_library = ContentLibrary.load_from()
	if not await _running_match(StalksFixture.make_settings()):
		return false
	var finished: GameState = _harness.host.state()
	finished.year = finished.settings.max_years
	finished.is_over = true
	_harness.host._broadcast_state(&"")
	await _harness.settle(self)
	return true


## Host and guest connected, the match started and year 1 resolved.
func _running_match(settings: GameSettings) -> bool:
	_harness = NetHarness.new()
	add_child(_harness)
	var error: String = _harness.start(settings, _library, "Host", "Guest")
	if not error.is_empty():
		fail_test("harness did not start: %s" % error)
		return false
	if not await _harness.await_join(self):
		fail_test("the client did not join")
		return false
	await _harness.begin_match(self)
	await _advance_a_year()
	return _harness.host.state().year == 1


func _advance_a_year() -> void:
	var year_before: int = _harness.host.state().year
	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	assert_eq(_harness.host.state().year, year_before + 1, "both ready should advance the year")


## Connects a third peer that never introduces itself, so the host holds its
## socket and no seat for it. Returns whether it connected.
func _attach_seatless() -> bool:
	var joining: Dictionary = ClientSession.join(
		EnetTransport.new(_harness.port()), _library, "Seatless"
	)
	if not String(joining["error"]).is_empty():
		fail_test("the seatless peer did not open: %s" % joining["error"])
		return false
	_seatless = joining["session"]
	_harness.attach_extra_client(_seatless, joining["peer"])
	# The introduction is the only thing that would seat it. The connection is
	# made on a later poll, so cutting this now is in time.
	_seatless.multiplayer.connected_to_server.disconnect(_seatless._on_connected)
	await wait_until(_seatless_is_connected, NetHarness.JOIN_TIMEOUT_SECONDS)
	if not _seatless_is_connected():
		fail_test("the seatless peer did not connect")
		return false
	assert_eq(_harness.host.state().players.size(), 2, "and it holds no seat")
	return true


func _seatless_is_connected() -> bool:
	var peer: MultiplayerPeer = _seatless.multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return _harness.host.multiplayer.get_peers().has(_seatless.multiplayer.get_unique_id())


## Everything the host holds about the match, as the wire would carry it.
func _match() -> Dictionary:
	return StateSync.encode_state(_harness.host.state(), 0)


func _guest() -> PlayerState:
	return _harness.host.state().player_by_id(&"p1")


func _a_priced_stalk() -> StringName:
	for stalk: StalkState in _harness.host.state().stalks:
		if stalk.has_value():
			return stalk.id
	fail_test("no stalk has a price")
	return &""


# ------------------------------------------------------------- base economy

func test_a_peer_with_no_seat_cannot_buy() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	var stalk_id: StringName = _a_priced_stalk()
	var before: Dictionary = _match()

	_seatless._rpc_buy.rpc_id(NetworkedSession.HOST_PEER_ID, String(stalk_id), SHARES)
	await _harness.settle(self)

	assert_eq(_guest().shares_of(stalk_id), 0, "nobody bought")
	assert_eq(_harness.host.state().player_by_id(&"p0").shares_of(stalk_id), 0)
	assert_eq(_match(), before, "and nothing in the match moved")

	# The same packet from a seated peer does land, so the route is live and
	# the refusal above is the host's, not a lost packet.
	_harness.client._rpc_buy.rpc_id(NetworkedSession.HOST_PEER_ID, String(stalk_id), SHARES)
	var guest_bought: Callable = _guest_holds.bind(stalk_id, SHARES)
	await wait_until(guest_bought, NetHarness.JOIN_TIMEOUT_SECONDS)
	assert_true(guest_bought.call(), "a seated guest's raw buy is honored")


func _guest_holds(stalk_id: StringName, shares: int) -> bool:
	return _guest().shares_of(stalk_id) == shares


func test_a_peer_with_no_seat_cannot_sell() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	var stalk_id: StringName = _a_priced_stalk()
	_harness.host.request_buy(&"p1", stalk_id, SHARES)
	await _harness.settle(self)
	assert_eq(_guest().shares_of(stalk_id), SHARES, "the guest needs shares to sell")
	var before: Dictionary = _match()

	_seatless._rpc_sell.rpc_id(NetworkedSession.HOST_PEER_ID, String(stalk_id), SHARES)
	await _harness.settle(self)

	assert_eq(_guest().shares_of(stalk_id), SHARES, "nothing was sold")
	assert_eq(_match(), before)


func test_a_peer_with_no_seat_cannot_take_a_loan() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	var before: Dictionary = _match()

	_seatless._rpc_take_loan.rpc_id(NetworkedSession.HOST_PEER_ID, LOAN_AMOUNT)
	await _harness.settle(self)

	assert_null(_guest().loan, "no loan was issued")
	assert_null(_harness.host.state().player_by_id(&"p0").loan)
	assert_eq(_match(), before)


func test_a_peer_with_no_seat_cannot_pay_a_loan() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	_harness.host.request_loan(&"p1", LOAN_AMOUNT)
	await _harness.settle(self)
	assert_not_null(_guest().loan, "the guest needs a loan to pay")
	var before: Dictionary = _match()

	_seatless._rpc_pay_loan.rpc_id(NetworkedSession.HOST_PEER_ID, LOAN_AMOUNT)
	await _harness.settle(self)

	assert_eq(_guest().loan.balance, LOAN_AMOUNT, "nothing was paid")
	assert_eq(_match(), before)


## Ready is the year gate, so a stranger's ready would advance everybody's year.
## The host has readied; the guest has not, so the year must stand.
func test_a_peer_with_no_seat_cannot_ready_up() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	var before: Dictionary = _match()

	_seatless._rpc_set_ready.rpc_id(NetworkedSession.HOST_PEER_ID, true)
	await _harness.settle(self)

	assert_false(_guest().is_ready, "the guest was not readied for")
	assert_eq(_harness.host.state().year, 2, "and the year did not advance")
	assert_eq(_match(), before)


func test_a_peer_with_no_seat_cannot_ask_for_a_yeehaw() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	var before: Dictionary = _match()

	_seatless._rpc_ask_yeehaw.rpc_id(NetworkedSession.HOST_PEER_ID)
	await _harness.settle(self)

	assert_eq(_harness.host.state().yeehaw_requested_by, &"", "nobody is asking")
	assert_eq(_match(), before)


func test_a_peer_with_no_seat_cannot_give_a_yeehaw() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	_harness.host.request_yeehaw(&"p0")
	await _harness.settle(self)
	assert_eq(_harness.host.state().yeehaw_requested_by, &"p0", "the host is asking")
	var before: Dictionary = _match()

	_seatless._rpc_give_yeehaw.rpc_id(NetworkedSession.HOST_PEER_ID)
	await _harness.settle(self)

	assert_eq(
		_harness.host.state().yeehaw_requested_by, &"p0",
		"the ask is still open: nobody answered it",
	)
	assert_eq(_match(), before)


## Not economy, but the same gate: a message has a sender, and a peer with no
## seat is nobody to send it as.
func test_a_peer_with_no_seat_cannot_send_a_message() -> void:
	if not await _base_match() or not await _attach_seatless():
		return
	var before: Dictionary = _match()

	_seatless._rpc_send_message.rpc_id(NetworkedSession.HOST_PEER_ID, "p0", "hello")
	await _harness.settle(self)

	assert_false(_harness.host.messages().has_unread(), "the host was sent nothing")
	assert_eq(_harness.host.messages().lines(&"p1").size(), 0)
	assert_eq(_match(), before)


# ------------------------------------------------------------------- margin

func test_a_peer_with_no_seat_cannot_borrow_on_margin() -> void:
	if not await _margin_match() or not await _attach_seatless():
		return
	var before: Dictionary = _match()

	_seatless._rpc_margin_borrow.rpc_id(NetworkedSession.HOST_PEER_ID, MARGIN_AMOUNT)
	await _harness.settle(self)

	assert_eq(_guest().margin_owed, 0, "nothing was borrowed")
	assert_eq(_harness.host.state().player_by_id(&"p0").margin_owed, 0)
	assert_eq(_match(), before)


func test_a_peer_with_no_seat_cannot_repay_margin() -> void:
	if not await _margin_match() or not await _attach_seatless():
		return
	_harness.host.request_margin_borrow(&"p1", MARGIN_AMOUNT)
	await _harness.settle(self)
	assert_eq(_guest().margin_owed, MARGIN_AMOUNT, "the guest needs something owed")
	var before: Dictionary = _match()

	_seatless._rpc_margin_repay.rpc_id(NetworkedSession.HOST_PEER_ID, MARGIN_AMOUNT)
	await _harness.settle(self)

	assert_eq(_guest().margin_owed, MARGIN_AMOUNT, "nothing was repaid")
	assert_eq(_match(), before)


func test_a_peer_with_no_seat_cannot_buy_on_margin() -> void:
	if not await _margin_match() or not await _attach_seatless():
		return
	var stalk_id: StringName = _a_priced_stalk()
	var before: Dictionary = _match()

	_seatless._rpc_buy_on_margin.rpc_id(NetworkedSession.HOST_PEER_ID, String(stalk_id), 1)
	await _harness.settle(self)

	assert_eq(_guest().shares_of(stalk_id), 0, "nobody bought")
	assert_eq(_harness.host.state().player_by_id(&"p0").shares_of(stalk_id), 0)
	assert_eq(_match(), before)


## G2. A borrow of a negative amount, applied, would make margin owed negative:
## a debt the player is owed, from nothing. `MarginRules.validate_borrow`
## refuses any amount of 0 or less; this sends the amounts raw from a seated
## guest, which no button can. Removing that `amount <= 0` check turns it red.
func test_a_seated_player_cannot_borrow_a_negative_or_zero_amount() -> void:
	if not await _margin_match():
		return
	var cash_before: int = _guest().cash
	var before: Dictionary = _match()

	_harness.client._rpc_margin_borrow.rpc_id(NetworkedSession.HOST_PEER_ID, -MARGIN_AMOUNT)
	_harness.client._rpc_margin_borrow.rpc_id(NetworkedSession.HOST_PEER_ID, 0)
	await _harness.settle(self)

	assert_eq(_guest().margin_owed, 0, "margin owed must not go negative")
	assert_eq(_guest().cash, cash_before, "and cash must not move")
	assert_eq(_match(), before)

	# A real amount by the same route is honored, so the refusal is the rule's.
	_harness.client._rpc_margin_borrow.rpc_id(NetworkedSession.HOST_PEER_ID, MARGIN_AMOUNT)
	await wait_until(_guest_owes_margin, NetHarness.JOIN_TIMEOUT_SECONDS)
	assert_eq(_guest().margin_owed, MARGIN_AMOUNT, "a real borrow is honored")
	assert_eq(_guest().cash, cash_before + MARGIN_AMOUNT)


func _guest_owes_margin() -> bool:
	return _guest().margin_owed > 0


# ------------------------------------------------------------------ rematch

func test_a_peer_with_no_seat_cannot_ask_for_a_rematch() -> void:
	if not await _finished_match() or not await _attach_seatless():
		return

	_seatless._rpc_ask_for_rematch.rpc_id(NetworkedSession.HOST_PEER_ID)
	await _harness.settle(self)

	assert_eq(_harness.host.rematch_asked_for_by().size(), 0, "nobody asked")


## Only somebody who played the finished match may take a seat in the rematch.
## Fails if `_on_rematch_wanted` stops refusing a peer with no identity from the
## finished match (for instance, by falling back to the host's).
func test_a_peer_who_was_not_in_the_match_cannot_join_its_rematch() -> void:
	if not await _finished_match() or not await _attach_seatless():
		return
	_harness.host.offer_rematch()
	await _harness.settle(self)
	assert_eq(_harness.host.state().players.size(), 1, "the rematch seats only the host")

	_seatless._rpc_want_rematch.rpc_id(NetworkedSession.HOST_PEER_ID)
	await _harness.settle(self)

	assert_eq(_harness.host.state().players.size(), 1, "the stranger was not seated")


## A peer already seated in the rematch asking again is not a second player.
## Fails if `_on_rematch_wanted` drops its `_player_by_peer.has(peer)` check.
func test_a_player_seated_in_a_rematch_is_not_seated_twice() -> void:
	if not await _finished_match():
		return
	_harness.host.offer_rematch()
	await _harness.settle(self)
	_harness.client.join_rematch()
	await wait_until(_rematch_has_two_seats, NetHarness.JOIN_TIMEOUT_SECONDS)
	if not _rematch_has_two_seats():
		fail_test("the guest did not take up the rematch")
		return
	var before: Dictionary = _match()

	_harness.client._rpc_want_rematch.rpc_id(NetworkedSession.HOST_PEER_ID)
	await _harness.settle(self)

	assert_eq(_harness.host.state().players.size(), 2, "still one seat each")
	assert_eq(_match(), before)


func _rematch_has_two_seats() -> bool:
	return _harness.host.state().players.size() == 2

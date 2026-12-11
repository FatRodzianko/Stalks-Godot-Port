extends GutTest
## Over a real loopback connection, a client sees another player's margin call,
## forced sale and wipe-out in its year in review (decisions.md D339).
##
## **Nothing new on the wire.** The host sends every player's
## `MarginYearChange` to every peer inside the year result (StateSync
## `margin_changes`), so these tests check that the client's own copy of the
## year names the host's events, and that its panel shows them to a player
## they did not happen to, without that player's private section.
##
## **Arranged on the host.** The host player's account is set directly on the
## host's state before each year, as test_margin_screen.gd does for a solo
## match; the year itself runs through both sessions' READY.


const DigestScene: PackedScene = preload("res://src/ui/widgets/year_digest_panel.tscn")

var _harness: NetHarness


func after_each() -> void:
	if _harness != null and is_instance_valid(_harness):
		_harness.queue_free()
	_harness = null


## Host "Host" (p0) and client "Guest" (p1), a StalkleHeads match with margin,
## at year 1.
func _margin_match() -> bool:
	var settings: GameSettings = StalksFixture.make_settings()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.loans_enabled = true
	var library: ContentLibrary = MatchSetup.load_library(settings.mode)
	_harness = NetHarness.new()
	add_child(_harness)
	var error: String = _harness.start(settings, library, "Host", "Guest")
	if not error.is_empty():
		fail_test("harness did not start: %s" % error)
		return false
	if not await _harness.await_join(self):
		fail_test("the client did not join")
		return false
	await _harness.begin_match(self)
	await _advance_a_year()
	if not _harness.host.state().settings.margin_enabled:
		fail_test("the match should have a margin account")
		return false
	return true


func _advance_a_year() -> void:
	var year_before: int = _harness.host.state().year
	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	assert_eq(_harness.host.state().year, year_before + 1, "both ready should advance the year")


## The host player holds ten shares of every trading company, no cash, and owes
## `owed_percent` of what that is worth.
func _arrange_host(owed_percent: int, called: bool) -> void:
	var state: GameState = _harness.host.state()
	var player: PlayerState = state.player_by_id(&"p0")
	player.clear_holdings()
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if not row.is_bankrupt and row.price > 0:
			player.set_shares(row.id, 10)
	player.cash = 0
	player.margin_owed = 0
	var holdings: int = TradeRules.net_worth(player, state)
	@warning_ignore("integer_division")
	player.margin_owed = holdings * owed_percent / 100
	player.margin_call = called
	player.net_worth = TradeRules.net_worth(player, state)


## What the guest's year in review says, as the guest sees it.
func _guest_review() -> PackedStringArray:
	var panel: YearDigestPanel = DigestScene.instantiate()
	add_child_autofree(panel)
	var state: GameState = _harness.client.state()
	panel.show_digest(YearDigest.for_latest_year(state), state, &"p1")
	return panel.lines_text()


## The line in `lines` after the public heading that names `event`, or "".
func _announced(lines: PackedStringArray, event: String) -> String:
	var heading: int = lines.find(MarginAnnouncementText.HEADING)
	if heading < 0:
		return ""
	for index: int in range(heading + 1, lines.size()):
		if lines[index].contains(event):
			return lines[index]
	return ""


func test_a_client_sees_another_players_call_sale_and_wipe_out() -> void:
	if not await _margin_match():
		return

	# 1. Owing 93% with no cash: equity 7%, low enough that a good year
	# (this seed's stalks rise by a quarter) still ends below 30%, so this
	# year end calls.
	_arrange_host(93, false)
	await _advance_a_year()
	var change: MarginYearChange = _harness.client.state().latest_result().margin_change_for(&"p0")
	assert_not_null(change, "the guest has the host's margin record")
	if change == null:
		return
	assert_true(change.in_call, "set-up: the host was called (equity %d%%)" % change.equity_percent)
	var lines: PackedStringArray = _guest_review()
	var call: String = _announced(lines, MarginAnnouncementText.CALL)
	assert_string_contains(call, "Host")
	assert_string_contains(call, Palette.format_money(change.call_amount))
	assert_false(lines.has("YOUR MARGIN ACCOUNT"), "nothing happened to the guest's own account")

	# 2. The call is not covered, so next year starts with a forced sale.
	await _advance_a_year()
	change = _harness.client.state().latest_result().margin_change_for(&"p0")
	assert_false(change.forced_sales.is_empty(), "set-up: the host was sold for")
	var sale: String = _announced(_guest_review(), MarginAnnouncementText.SALE)
	assert_string_contains(sale, "Host")
	assert_string_contains(sale, Palette.format_money(change.forced_sale_proceeds()))

	# 3. Owing twice what the stalks are worth: wiped out at this year end.
	_arrange_host(200, false)
	await _advance_a_year()
	change = _harness.client.state().latest_result().margin_change_for(&"p0")
	assert_true(change.wiped_out, "set-up: the host was wiped out")
	var wiped: String = _announced(_guest_review(), MarginAnnouncementText.WIPED)
	assert_string_contains(wiped, "Host")
	assert_string_contains(wiped, "bankrupt")
	assert_true(_harness.client.state().player_by_id(&"p0").is_bankrupt, "and the guest's board has the host bankrupt")

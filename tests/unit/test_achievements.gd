extends GutTest
## The achievement catalogue.
##
## These cannot check Steam, so they check the thing that actually went wrong
## last time: the original shipped two spellings of the same achievement because
## nobody was sure which case Steam wanted, and Steam's names are
## case-sensitive. A duplicate or a near-duplicate here means an achievement that
## silently never unlocks for anybody.


func test_no_two_ids_differ_only_by_case() -> void:
	# The exact bug the original shipped: SSS_WIN_ONE_GAME alongside
	# SSS_Win_One_Game, one of which never unlocked anything.
	var seen: Dictionary = {}
	var collisions: PackedStringArray = []
	for id: StringName in Achievements.ALL:
		var folded: String = String(id).to_lower()
		if seen.has(folded):
			collisions.append("%s vs %s" % [seen[folded], id])
		seen[folded] = id

	assert_eq(collisions, PackedStringArray(), "ids differing only by case")


func test_no_id_appears_twice() -> void:
	var unique: Dictionary = {}
	for id: StringName in Achievements.ALL:
		unique[id] = true
	assert_eq(unique.size(), Achievements.ALL.size(), "every id should be distinct")


func test_every_id_is_prefixed_and_non_empty() -> void:
	for id: StringName in Achievements.ALL:
		assert_true(String(id).begins_with("SSS_"), "unexpected id: %s" % id)


func test_no_id_has_stray_whitespace() -> void:
	# A trailing space is invisible in a diff and fatal to a case-sensitive
	# string comparison on Steam's side.
	for id: StringName in Achievements.ALL:
		assert_eq(String(id), String(id).strip_edges(), "padded id: '%s'" % id)


func test_the_two_single_game_achievements_are_title_case() -> void:
	# Both were read off the partner backend, and both go against the pattern of
	# every other id. Guessing from the majority would have got both wrong, and
	# a wrong name does not error: the achievement just never unlocks.
	assert_eq(Achievements.WIN_ONE, &"SSS_Win_One_Game")
	assert_eq(Achievements.LOSE_ONE, &"SSS_Lose_One_Game")


func test_the_win_achievement_keeps_the_spelling_that_actually_fired() -> void:
	# The original's only live call is SetAchievement("SSS_Win_One_Game"); the
	# shouting version is commented out. So this is the spelling real players
	# have unlocked, and therefore what the backend holds. Changing it would
	# quietly orphan everyone's existing achievement.
	assert_eq(Achievements.WIN_ONE, &"SSS_Win_One_Game")


# ----------------------------------------------------------------- the rematch
#
# The reporter is made once per session (`Main._watch_for_achievements`) and a
# rematch reuses the session, which is right - a rematch is a real match and its
# wins and losses should count. What must not carry over is the position it
# judges the next first year against: `AchievementRules.for_year` reads
# `_held_before` to decide whether a stalk that split or went bankrupt was one
# you owned, and in year 1 of a rematch you own nothing. See decisions.md D124.

func test_a_rematch_forgets_the_position_the_last_match_ended_on() -> void:
	var finished: GameState = StalksFixture.make_state(10, 2)
	var stalk_id: StringName = finished.stalks[0].id
	finished.players[0].set_shares(stalk_id, 10)
	finished.is_over = true
	var opened: Dictionary = HostSession.take_over(
		StubTransport.new(), finished, FixedContent.base(), &"p0", 0
	)
	assert_eq(String(opened["error"]), "", "the test needs a host")

	var main: Main = preload("res://src/ui/screens/main/main.tscn").instantiate()
	add_child_autofree(main)
	var session: HostSession = opened["session"]
	main._mount_session(session)
	session.attach_peer(opened["peer"])
	session.player_changed.emit(&"p0")
	main.show_results()
	assert_eq(
		main._achievements.held_before_for_testing().get(stalk_id, 0), 10,
		"the test needs the finished match's position remembered first",
	)

	(main.current_screen() as GameOverScreen).rematch_offer_requested.emit()

	assert_true(session.lobby_is_open(), "the test needs the rematch offered")
	assert_eq(
		main._achievements.held_before_for_testing().size(), 0,
		"a rematch's first year must not be judged on the last match's holdings",
	)
	main._discard_session(true)

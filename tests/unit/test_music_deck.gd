extends GutTest
## The shared music player's rules (docs/music-player-plan.md §3.6 to §4.4,
## decisions.md D289), with no sound, no node and no network.
##
## A five-track catalog made here, each track ten seconds long, so times are
## easy to read. Its default order is E, D, C, B, A: last track first.


const A: StringName = &"01 A.mp3"
const B: StringName = &"02 B.mp3"
const C: StringName = &"03 C.mp3"
const D: StringName = &"04 D.mp3"
const E: StringName = &"05 E.mp3"
const LENGTH: int = 10_000


var _deck: MusicDeck


static func catalog_of(count: int = 5) -> SoundtrackCatalog:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
	catalog.folder = "res://tests/fixtures/"
	var names: Array[String] = ["01 A.mp3", "02 B.mp3", "03 C.mp3", "04 D.mp3", "05 E.mp3"]
	for index: int in count:
		catalog.track_ids.append(names[index])
		catalog.lengths_msec.append(LENGTH)
	return catalog


static func seeded(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func before_each() -> void:
	_deck = MusicDeck.new(catalog_of(), seeded(1))


func _list(values: Array) -> Array[StringName]:
	var typed: Array[StringName] = []
	for value: Variant in values:
		typed.append(StringName(value))
	return typed


# ------------------------------------------------------------ the start

func test_a_new_deck_is_stopped_on_the_last_track_first() -> void:
	assert_eq(_deck.order(), _list([E, D, C, B, A]))
	assert_eq(_deck.current(), E)
	assert_eq(_deck.status(), MusicDeck.Status.STOPPED)
	assert_eq(_deck.position_msec(5000), 0)
	assert_false(_deck.is_shuffling())


func test_an_empty_catalog_refuses_to_play() -> void:
	var empty: MusicDeck = MusicDeck.new(SoundtrackCatalog.new(), seeded(1))
	assert_true(empty.is_empty())
	assert_ne(empty.play(0), "")
	assert_ne(empty.skip(true, 0), "")
	assert_eq(empty.status(), MusicDeck.Status.STOPPED)


# ------------------------------------------------- play, pause, stop

func test_play_starts_the_current_track_and_counts_time() -> void:
	assert_eq(_deck.play(1000), "")
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)
	assert_eq(_deck.position_msec(1000), 0)
	assert_eq(_deck.position_msec(4500), 3500)


func test_pause_holds_the_position_and_play_resumes_it() -> void:
	_deck.play(0)
	_deck.pause(4000)
	assert_eq(_deck.status(), MusicDeck.Status.PAUSED)
	assert_eq(_deck.position_msec(9000), 4000, "the clock stops while paused")
	_deck.play(9000)
	assert_eq(_deck.position_msec(10_000), 5000)


func test_stop_goes_back_to_the_start_and_keeps_the_track() -> void:
	_deck.select(C, 0)
	_deck.stop(4000)
	assert_eq(_deck.status(), MusicDeck.Status.STOPPED)
	assert_eq(_deck.current(), C)
	assert_eq(_deck.position_msec(8000), 0)
	_deck.play(8000)
	assert_eq(_deck.position_msec(8000), 0, "PLAY after STOP is from the start")


func test_play_while_playing_changes_nothing() -> void:
	_deck.play(0)
	assert_eq(_deck.play(3000), "")
	assert_eq(_deck.position_msec(3000), 3000)


func test_the_position_never_passes_the_end() -> void:
	_deck.play(0)
	assert_eq(_deck.position_msec(LENGTH * 3), LENGTH)


# ----------------------------------------------------------- select

func test_select_plays_that_track_from_its_start() -> void:
	_deck.play(0)
	assert_eq(_deck.select(B, 4000), "")
	assert_eq(_deck.current(), B)
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)
	assert_eq(_deck.position_msec(4000), 0)


func test_select_refuses_an_unknown_track() -> void:
	assert_ne(_deck.select(&"99 Nope.mp3", 0), "")
	assert_eq(_deck.current(), E)
	assert_eq(_deck.status(), MusicDeck.Status.STOPPED)


# ------------------------------------------------------------- skip

func test_next_goes_down_the_list_and_keeps_playing() -> void:
	_deck.play(0)
	_deck.skip(true, 4000)
	assert_eq(_deck.current(), D)
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)
	assert_eq(_deck.position_msec(4000), 0)


func test_next_from_the_last_in_the_list_loops_to_the_first() -> void:
	_deck.select(A, 0)
	_deck.skip(true, 1000)
	assert_eq(_deck.current(), E)


func test_next_while_stopped_moves_but_stays_stopped() -> void:
	_deck.skip(true, 0)
	assert_eq(_deck.current(), D)
	assert_eq(_deck.status(), MusicDeck.Status.STOPPED)


func test_next_while_paused_stays_paused_at_the_start() -> void:
	_deck.play(0)
	_deck.pause(5000)
	_deck.skip(true, 6000)
	assert_eq(_deck.current(), D)
	assert_eq(_deck.status(), MusicDeck.Status.PAUSED)
	assert_eq(_deck.position_msec(9000), 0)


func test_back_more_than_three_seconds_in_restarts_the_track() -> void:
	_deck.select(C, 0)
	_deck.skip(false, 3100)
	assert_eq(_deck.current(), C)
	assert_eq(_deck.position_msec(3100), 0)


func test_back_in_the_first_three_seconds_goes_to_the_track_above() -> void:
	_deck.select(C, 0)
	_deck.skip(false, 2900)
	assert_eq(_deck.current(), D)
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)


func test_back_at_the_top_of_the_list_restarts_it() -> void:
	_deck.play(0)
	_deck.skip(false, 1000)
	assert_eq(_deck.current(), E)
	assert_eq(_deck.position_msec(1000), 0)


func test_back_while_stopped_goes_to_the_track_above() -> void:
	_deck.select(C, 0)
	_deck.stop(5000)
	_deck.skip(false, 6000)
	assert_eq(_deck.current(), D)
	assert_eq(_deck.status(), MusicDeck.Status.STOPPED)


# --------------------------------------------------- a track ending

func test_nothing_advances_before_the_end() -> void:
	_deck.play(0)
	assert_false(_deck.advance_if_ended(LENGTH - 1))
	assert_eq(_deck.current(), E)


func test_the_end_of_a_track_starts_the_next() -> void:
	_deck.play(0)
	assert_true(_deck.advance_if_ended(LENGTH))
	assert_eq(_deck.current(), D)
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)
	assert_eq(_deck.position_msec(LENGTH + 500), 500, "counted from the moment it advanced")


func test_a_paused_or_stopped_track_never_ends() -> void:
	_deck.play(0)
	_deck.pause(LENGTH - 10)
	assert_false(_deck.advance_if_ended(LENGTH * 5))
	_deck.stop(LENGTH * 5)
	assert_false(_deck.advance_if_ended(LENGTH * 9))


func test_the_last_track_ending_loops_to_the_top() -> void:
	_deck.select(A, 0)
	assert_true(_deck.advance_if_ended(LENGTH))
	assert_eq(_deck.current(), E)


# ---------------------------------------------------------- shuffle

func _shuffled_run(seed_value: int, steps: int) -> Array[StringName]:
	var deck: MusicDeck = MusicDeck.new(catalog_of(), seeded(seed_value))
	deck.set_shuffle(true)
	deck.play(0)
	var seen: Array[StringName] = [deck.current()]
	for step: int in steps:
		deck.skip(true, step)
		seen.append(deck.current())
	return seen


func test_shuffle_plays_every_track_before_any_repeats() -> void:
	var run: Array[StringName] = _shuffled_run(7, 4)
	var distinct: Dictionary[StringName, bool] = {}
	for id: StringName in run:
		distinct[id] = true
	assert_eq(distinct.size(), 5, "five tracks, five different ones: %s" % [run])


func test_shuffle_starts_a_new_round_without_repeating_the_track_just_played() -> void:
	var run: Array[StringName] = _shuffled_run(11, 12)
	for index: int in range(1, run.size()):
		assert_ne(run[index], run[index - 1], "never the same track twice in a row")


func test_the_same_seed_shuffles_the_same_way() -> void:
	assert_eq(_shuffled_run(3, 8), _shuffled_run(3, 8))


func test_turning_shuffle_on_keeps_the_current_track() -> void:
	_deck.select(C, 0)
	_deck.set_shuffle(true)
	assert_eq(_deck.current(), C)
	assert_eq(_deck.position_msec(2000), 2000)


func test_back_with_shuffle_walks_back_through_what_played() -> void:
	_deck.set_shuffle(true)
	_deck.play(0)
	var first: StringName = _deck.current()
	_deck.skip(true, 1000)
	var second: StringName = _deck.current()
	_deck.skip(true, 2000)
	_deck.skip(false, 2500)
	assert_eq(_deck.current(), second)
	_deck.skip(false, 2600)
	assert_eq(_deck.current(), first)


## The old version watched a generator that was never handed to anything, so
## it could not change whatever the deck did (docs/test-audit.md FM3). This
## watches the two the deck could actually reach: the global one, by seeding it
## and checking its next draw is the one it would have made anyway, and its own,
## which must have moved, or the shuffle drew from somewhere else.
func test_shuffle_never_touches_any_generator_but_its_own() -> void:
	seed(123)
	var global_next: int = randi()
	seed(123)

	var own: RandomNumberGenerator = seeded(1)
	var own_before: int = own.state
	var deck: MusicDeck = MusicDeck.new(catalog_of(), own)
	deck.set_shuffle(true)
	deck.play(0)
	for step: int in 10:
		deck.skip(true, step)

	assert_eq(randi(), global_next, "the global generator was not drawn from")
	assert_ne(own.state, own_before, "the shuffle drew from its own generator")
	# Leave the global generator unpredictable again for whatever runs next.
	randomize()


# ------------------------------------------------------------- move

func test_moving_a_track_to_the_top() -> void:
	assert_eq(_deck.move(B, 0), "")
	assert_eq(_deck.order(), _list([B, E, D, C, A]))


func test_moving_a_track_to_the_bottom() -> void:
	assert_eq(_deck.move(E, 4), "")
	assert_eq(_deck.order(), _list([D, C, B, A, E]))


func test_moving_a_track_down_counts_the_index_in_the_new_list() -> void:
	_deck.move(E, 2)
	assert_eq(_deck.order(), _list([D, C, E, B, A]))


func test_moving_a_track_onto_itself_changes_nothing() -> void:
	assert_eq(_deck.move(C, 2), "")
	assert_eq(_deck.order(), _list([E, D, C, B, A]))


func test_a_move_out_of_range_or_of_an_unknown_track_is_refused() -> void:
	assert_ne(_deck.move(C, 5), "")
	assert_ne(_deck.move(C, -1), "")
	assert_ne(_deck.move(&"99 Nope.mp3", 0), "")
	assert_eq(_deck.order(), _list([E, D, C, B, A]))


func test_two_moves_in_a_row_both_land() -> void:
	_deck.move(A, 0)
	_deck.move(E, 1)
	assert_eq(_deck.order(), _list([A, E, D, C, B]))


func test_moving_the_playing_track_keeps_it_playing() -> void:
	_deck.play(0)
	_deck.move(E, 3)
	assert_eq(_deck.current(), E)
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)
	assert_eq(_deck.position_msec(2000), 2000)


func test_next_follows_the_reordered_list() -> void:
	_deck.play(0)
	_deck.move(A, 1)
	_deck.skip(true, 100)
	assert_eq(_deck.current(), A)


# -------------------------------------------------------- mirroring

func test_a_mirror_takes_the_hosts_state_and_keeps_counting() -> void:
	_deck.take_state(C, MusicDeck.Status.PLAYING, 4000, true, 1000)
	assert_eq(_deck.current(), C)
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)
	assert_true(_deck.is_shuffling())
	assert_eq(_deck.position_msec(3000), 6000)


func test_a_mirror_stops_on_a_track_it_does_not_have() -> void:
	_deck.take_state(C, MusicDeck.Status.PLAYING, 0, false, 0)
	_deck.take_state(&"99 Nope.mp3", MusicDeck.Status.PLAYING, 0, false, 0)
	assert_eq(_deck.current(), C)
	assert_eq(_deck.status(), MusicDeck.Status.STOPPED)


func test_a_nonsense_status_is_read_as_stopped() -> void:
	_deck.take_state(C, 99, 4000, false, 0)
	assert_eq(_deck.status(), MusicDeck.Status.STOPPED)


func test_a_mirror_takes_the_hosts_order_and_keeps_what_it_was_not_sent() -> void:
	_deck.take_order(_list([A, &"99 Nope.mp3", B, A]))
	assert_eq(_deck.order(), _list([A, B, E, D, C]))


func test_adopting_copies_order_track_position_and_shuffle() -> void:
	var host: MusicDeck = MusicDeck.new(catalog_of(), seeded(5))
	host.move(A, 0)
	host.select(C, 0)
	host.set_shuffle(true)
	_deck.adopt(host, 2500)
	assert_eq(_deck.order(), host.order())
	assert_eq(_deck.current(), C)
	assert_eq(_deck.status(), MusicDeck.Status.PLAYING)
	assert_eq(_deck.position_msec(3500), 3500)
	assert_true(_deck.is_shuffling())

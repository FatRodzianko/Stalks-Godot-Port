extends GutTest
## The shared Steam portrait cache (decisions.md D277): asked once per account,
## nothing asked for id 0 or without Steam, and what arrives is kept and told.
## Steam is the stub from tests/fixtures; nothing here touches the real one.


var _steam: StubSteamService


func before_each() -> void:
	_steam = StubSteamService.new()
	add_child_autofree(_steam)


func _picture() -> Texture2D:
	return ImageTexture.create_from_image(Image.create(32, 32, false, Image.FORMAT_RGBA8))


func test_id_zero_has_no_portrait_and_asks_nothing() -> void:
	var cache: AvatarCache = AvatarCache.new(_steam)
	assert_null(cache.texture_for(0))
	assert_eq(_steam.avatars_asked, [] as Array[int])


func test_without_steam_there_is_never_a_portrait() -> void:
	var cache: AvatarCache = AvatarCache.new(null)
	assert_null(cache.texture_for(76561198000000001))


func test_the_first_ask_goes_to_steam_and_later_ones_do_not() -> void:
	var cache: AvatarCache = AvatarCache.new(_steam)
	assert_null(cache.texture_for(42), "not arrived yet")
	assert_null(cache.texture_for(42))
	assert_eq(_steam.avatars_asked, [42] as Array[int], "asked once")


func test_an_arrival_from_steam_is_kept_and_told_once() -> void:
	var cache: AvatarCache = AvatarCache.new(_steam)
	watch_signals(cache)
	cache.texture_for(42)
	var picture: Texture2D = _picture()
	_steam.avatar_ready.emit(42, picture)
	assert_signal_emitted_with_parameters(cache, "avatar_arrived", [42])
	assert_eq(cache.texture_for(42), picture)
	_steam.avatar_ready.emit(42, _picture())
	assert_signal_emit_count(cache, "avatar_arrived", 1, "told once per account")
	assert_eq(_steam.avatars_asked, [42] as Array[int], "never asked again")


func test_nothing_is_kept_for_id_zero_or_no_picture() -> void:
	var cache: AvatarCache = AvatarCache.new(_steam)
	watch_signals(cache)
	cache.store(0, _picture())
	cache.store(7, null)
	assert_signal_not_emitted(cache, "avatar_arrived")

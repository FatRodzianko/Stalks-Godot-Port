class_name AvatarCache
extends RefCounted
## Steam portraits, fetched once and kept for the whole run of the game
## (decisions.md D277).
##
## **Why one shared cache.** Steam answers a portrait request later, on
## `SteamService.avatar_ready`, because a portrait that is not on this machine
## yet has to download. The lobby used to keep its own cache for that; the
## MESSAGES tab needs the same portraits, so `Main` owns one cache and hands it
## to both. A portrait fetched in the lobby is already there when the match
## starts.
##
## **Steam id 0 has no portrait.** That is everybody on a direct (ENet)
## connection, every local export and every test, and nothing is asked for
## them. The screens show the name's first letter instead (D275).
##
## Holds no node and knows no screen: it asks, keeps and says what arrived.


## A portrait for `steam_id` has arrived and is in the cache. Fired once per
## account, the first time.
signal avatar_arrived(steam_id: int)


var _steam: SteamService
var _textures: Dictionary[int, Texture2D] = {}
## Accounts already asked for, so a screen redrawn every frame asks Steam once.
var _asked: Dictionary[int, bool] = {}


## `steam` is null without Steam, and the cache then only ever answers null.
func _init(steam: SteamService = null) -> void:
	_steam = steam
	if _steam != null:
		_steam.avatar_ready.connect(store)


## The portrait for `steam_id`, or null when there is none yet. The first
## call for an account asks Steam for it; `avatar_arrived` says when it lands.
func texture_for(steam_id: int) -> Texture2D:
	if steam_id == 0:
		return null
	if _textures.has(steam_id):
		return _textures[steam_id]
	if not _asked.has(steam_id) and _steam != null and _steam.is_running():
		_asked[steam_id] = true
		_steam.request_avatar(steam_id)
	return null


## Keeps a portrait that has arrived. Connected to `SteamService.avatar_ready`;
## public so a test can hand one in without Steam.
func store(steam_id: int, texture: Texture2D) -> void:
	if steam_id == 0 or texture == null:
		return
	var is_new: bool = not _textures.has(steam_id)
	_textures[steam_id] = texture
	if is_new:
		avatar_arrived.emit(steam_id)

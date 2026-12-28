class_name FixedContent
extends ContentLibrary
## A content library that never changes: the tests' own copy of the stalks,
## companies, industries, traders, news, chat and squeeze, in
## `tests/fixtures/fixed_content/` (decisions.md D461).
##
## **Why.** A match draws its market news with the match's own random
## generator, so a test match played on `src/data/` plays out differently each
## time a line is written: another company goes bankrupt, nobody is sold out on
## margin, and a test that needed one of those fails with nothing broken. A new
## company or trader does the same. Tests that play a match use this instead,
## so writing content cannot fail them.
##
## **Which to use in a test:**
##
## - A test of the *game* (rules, screens, network, saves): this class.
## - The few tests of the *shipped content* itself: `ContentLibrary` or
##   `MatchSetup.load_library`. Those should fail only when a file is wrong.
##
## It is a `ContentLibrary`, and `load_fundamentals` without arguments reads
## the copy too. That matters for a client: its library is topped up when the
## host's first snapshot says the match is StalkleHeads
## (`MatchSetup.prepare_library`), and must get the content the host has.
##
## The copy is made by `tools/fixed_content_snapshot.gd`. Refresh it only when
## it stops loading, because a script in `src/data/` gained or lost a field.


const ROOT: String = "res://tests/fixtures/fixed_content"

## The retired-ids list is not read: an id retired later would make the copy
## fail to load, though nothing in it changed.
const NO_RETIRED_IDS: String = ""


## What `ContentLibrary.load_from()` gives the game: the stalks alone.
static func base() -> ContentLibrary:
	var library: FixedContent = FixedContent.new()
	var loaded: ContentLibrary = ContentLibrary.load_from(ROOT + "/stalks")
	library.stalks = loaded.stalks
	library.validate()
	_check(loaded)
	return library


## What `MatchSetup.load_library(mode)` gives the game.
static func for_mode(mode: GameMode.Value) -> ContentLibrary:
	var library: ContentLibrary = base()
	MatchSetup.prepare_library(library, mode)
	_check(library)
	return library


## Everything a StalkleHeads match uses.
static func stalkleheads() -> ContentLibrary:
	return for_mode(GameMode.Value.STALKLEHEADS)


## What `NpcChatContent.load_dir()` gives the game.
static func chat_lines() -> NpcChatContent:
	return NpcChatContent.load_dir(ROOT + "/chat")


func load_fundamentals(
	companies_dir: String = ROOT + "/companies",
	industries_dir: String = ROOT + "/industries",
	traders_dir: String = ROOT + "/traders",
	short_squeeze_path: String = ROOT + "/squeeze/short_squeeze.tres",
	news_dir: String = ROOT + "/news",
	retired_news_ids_path: String = NO_RETIRED_IDS,
	chat_dir: String = ROOT + "/chat",
) -> void:
	super(
		companies_dir, industries_dir, traders_dir, short_squeeze_path,
		news_dir, retired_news_ids_path, chat_dir,
	)


## GUT fails the running test on a pushed error, so a copy that has stopped
## loading is named instead of showing up as odd figures.
static func _check(library: ContentLibrary) -> void:
	if not library.all_problems().is_empty():
		push_error("The tests' fixed content no longer loads; refresh it with tools/fixed_content_snapshot.gd: %s" % [
			"; ".join(library.all_problems()),
		])

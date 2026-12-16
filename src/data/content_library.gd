class_name ContentLibrary
extends RefCounted
## Loads the authored stalk content from disk and validates it.
##
## Content is authored as one `.tres` per stalk in `src/data/stalks/`, each
## carrying its own special events (see docs/decisions.md D29). This class turns
## that directory into something the simulation can use, and refuses to hand back
## content it cannot vouch for.
##
## Validation exists because the content is the easiest part of the project to get
## quietly wrong: ninety events referencing ten stalks by id, where a single typo
## in a target id would silently produce an event that can never fire. The
## original had exactly that class of bug.


const STALKS_DIR: String = "res://src/data/stalks"

## StalkleHeads content (docs/stalkleheads-design.md §3.2). Not loaded by
## `load_from`, so the base game never reads it; `load_fundamentals` adds it.
const COMPANIES_DIR: String = "res://src/data/companies"
const INDUSTRIES_DIR: String = "res://src/data/industries"
const TRADERS_DIR: String = "res://src/data/traders"

## StalkleHeads news (docs/stalkleheads-design.md §8): every `.tres` here is a
## `NewsBook`. How lines are split between files is up to whoever writes them.
const NEWS_DIR: String = "res://src/data/news"

## Ids of news lines that were deleted, one per line, so no new line is ever
## given one (docs/news-flow-chart.md §3.3). Plain text and outside `NEWS_DIR`,
## so it is never read as a book. An exported game does not carry `.txt`
## files, and a missing file reads as no retired ids: the list only matters
## while news is being written.
const RETIRED_NEWS_IDS_PATH: String = "res://src/data/news_retired_ids.txt"

## The desk traders' chat replies and keywords (docs/npc-chat-feasibility.md,
## decisions.md D259): every `.tres` here is an `NpcChatBook`.
const CHAT_DIR: String = "res://src/data/chat"

## The short-squeeze template (docs/stalkleheads-design.md §5.3): one event whose
## target is filled in at the moment a squeeze fires. Not in `STALKS_DIR`, so the
## base game's event pool never sees it.
const SHORT_SQUEEZE_PATH: String = "res://src/data/squeeze/short_squeeze.tres"

## An industry with fewer members than this is refused: an industry of one is
## indistinguishable from the company in it (§3.2.3).
const MIN_INDUSTRY_MEMBERS: int = 2

## An industry with fewer members than this is reported but allowed: three is
## what survives one bankruptcy without falling below the floor (§3.2.3).
const TARGET_INDUSTRY_MEMBERS: int = 3

## Loaded stalk definitions, sorted by id so the order is identical on every
## machine. Directory listing order is not guaranteed, and determinism matters
## here (docs/architecture.md §8). Display order on the board is a separate
## concern for the UI phase.
var stalks: Array[StalkDefinition] = []

## StalkleHeads company profiles, sorted by id. Empty unless
## `load_fundamentals` ran.
var companies: Array[CompanyProfile] = []

## StalkleHeads industries, sorted by id. Empty unless `load_fundamentals` ran.
var industries: Array[IndustryDefinition] = []

## StalkleHeads NPC traders, sorted by id. Empty unless `load_fundamentals` ran.
var traders: Array[NpcTraderDefinition] = []

## StalkleHeads news lines, every category sorted by id, the traders' own
## chatter included (`NewsContent.build`). Empty unless `load_fundamentals` ran.
var news: NewsContent = NewsContent.new()

## Ids no news line may have, read from `RETIRED_NEWS_IDS_PATH` by
## `load_fundamentals`.
var retired_news_ids: Array[StringName] = []

## The desk traders' chat (phase C2, D259). Empty unless `load_fundamentals`
## ran: the base game has no desk to talk to.
var chat: NpcChatContent = NpcChatContent.new()

## The StalkleHeads short-squeeze template, or null unless `load_fundamentals`
## ran. Its `target_stalk_id` is empty: the squeeze names its own target.
var short_squeeze: SpecialEventDefinition = null

## Problems found by `validate()`. Empty means the content is usable.
var errors: Array[String] = []

## What `validate()` reports without refusing the content - today only an
## industry below its target of three members. Does not affect `is_valid()`.
var warnings: Array[String] = []

## Every problem with the news: its lines, and books that would not load. Kept
## apart from `errors` for the same reason as `chat_problems`: a match starts
## without the lines that have one (`playable_news`, D440).
var news_problems: Array[String] = []

## Every problem with the traders' chat (`NpcChatContent.validate`, and chat
## files that would not load). Kept apart from `errors`, so a mistake in a chat
## line does not stop a match from starting (D439): `NpcChatResponder` never
## says a line it cannot fill. The tests and the content pages still report
## them (`all_problems`).
var chat_problems: Array[String] = []

## Files that could not be loaded, or were the wrong kind of resource, kept
## apart from `errors` so that `validate()`, which starts `errors` again,
## puts them back each time. One list per loader, each replaced when its
## loader runs again. They were appended to `errors` straight before
## `validate()` and wiped by it, so a broken stalk file was dropped in silence
## and the library still said it was valid (code audit 2026-12-05, D353).
var _stalk_load_errors: Array[String] = []
var _fundamentals_load_errors: Array[String] = []
var _news_load_errors: Array[String] = []
var _chat_load_errors: Array[String] = []

## The news lines no match may use: those with a problem, and those that
## require one of them. Filled by `validate()`.
var _skipped_news: Dictionary[Resource, bool] = {}


## Loads and validates every stalk resource in `dir_path`.
##
## Always returns a library; check `is_valid()` before using it. Loading never
## pushes an error or crashes, so a caller can report problems its own way.
static func load_from(dir_path: String = STALKS_DIR) -> ContentLibrary:
	var library: ContentLibrary = ContentLibrary.new()

	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		library._stalk_load_errors.append("Cannot open content directory: %s" % dir_path)
		library.validate()
		return library

	var file_names: PackedStringArray = dir.get_files()
	var loaded_names: Array[String] = []
	for file_name: String in file_names:
		# Exported projects rename .tres to .res, so accept both.
		var usable: String = file_name.trim_suffix(".remap")
		if not (usable.ends_with(".tres") or usable.ends_with(".res")):
			continue
		loaded_names.append(usable)

	loaded_names.sort()
	for usable: String in loaded_names:
		var path: String = "%s/%s" % [dir_path, usable]
		var resource: Resource = load(path)
		if resource == null:
			library._stalk_load_errors.append("Failed to load %s" % path)
			continue
		var definition: StalkDefinition = resource as StalkDefinition
		if definition == null:
			library._stalk_load_errors.append(
				"%s is not a StalkDefinition (got %s)" % [path, resource.get_class()]
			)
			continue
		library.stalks.append(definition)

	library.stalks.sort_custom(_by_id)
	library.validate()
	return library


## Adds the StalkleHeads company profiles, industries, NPC traders, the
## short-squeeze template, the news and the traders' chat, then re-validates
## everything. Problems loading a file
## land in `errors`, as in `load_from`.
func load_fundamentals(
	companies_dir: String = COMPANIES_DIR,
	industries_dir: String = INDUSTRIES_DIR,
	traders_dir: String = TRADERS_DIR,
	short_squeeze_path: String = SHORT_SQUEEZE_PATH,
	news_dir: String = NEWS_DIR,
	retired_news_ids_path: String = RETIRED_NEWS_IDS_PATH,
	chat_dir: String = CHAT_DIR,
) -> void:
	var load_errors: Array[String] = []
	companies = []
	for resource: Resource in load_all(companies_dir, load_errors):
		var profile: CompanyProfile = resource as CompanyProfile
		if profile == null:
			load_errors.append("%s is not a CompanyProfile" % resource.resource_path)
			continue
		companies.append(profile)
	industries = []
	for resource: Resource in load_all(industries_dir, load_errors):
		var industry: IndustryDefinition = resource as IndustryDefinition
		if industry == null:
			load_errors.append("%s is not an IndustryDefinition" % resource.resource_path)
			continue
		industries.append(industry)
	traders = []
	for resource: Resource in load_all(traders_dir, load_errors):
		var trader: NpcTraderDefinition = resource as NpcTraderDefinition
		if trader == null:
			load_errors.append("%s is not an NpcTraderDefinition" % resource.resource_path)
			continue
		traders.append(trader)
	short_squeeze = null
	if ResourceLoader.exists(short_squeeze_path):
		short_squeeze = load(short_squeeze_path) as SpecialEventDefinition
	if short_squeeze == null:
		load_errors.append("No short-squeeze event at %s" % short_squeeze_path)

	var news_load_errors: Array[String] = []
	var books: Array[NewsBook] = []
	for resource: Resource in load_all(news_dir, news_load_errors):
		var book: NewsBook = resource as NewsBook
		if book == null:
			news_load_errors.append("%s is not a NewsBook" % resource.resource_path)
			continue
		books.append(book)

	var chat_load_errors: Array[String] = []
	var chat_books: Array[NpcChatBook] = []
	for resource: Resource in load_all(chat_dir, chat_load_errors):
		var chat_book: NpcChatBook = resource as NpcChatBook
		if chat_book == null:
			chat_load_errors.append("%s is not an NpcChatBook" % resource.resource_path)
			continue
		chat_books.append(chat_book)
	chat = NpcChatContent.from_books(chat_books)

	companies.sort_custom(_company_by_id)
	industries.sort_custom(_industry_by_id)
	traders.sort_custom(_trader_by_id)
	news = NewsContent.build(books, traders)
	retired_news_ids = read_retired_news_ids(retired_news_ids_path)
	_fundamentals_load_errors = load_errors
	_news_load_errors = news_load_errors
	_chat_load_errors = chat_load_errors
	validate()


func is_valid() -> bool:
	return errors.is_empty()


## `errors`, `news_problems` and `chat_problems` together: everything an
## author has to fix, for the pages and tools that list it.
func all_problems() -> Array[String]:
	var problems: Array[String] = errors.duplicate()
	problems.append_array(line_problems())
	return problems


## The problems that do not stop a match: the news' and the chat's.
func line_problems() -> Array[String]:
	var problems: Array[String] = news_problems.duplicate()
	problems.append_array(chat_problems)
	return problems


## The news a match may use: `news` without the lines `validate()` found a
## problem with (D440). **Anything that plays a match reads this; `news` is
## every line as written,** for the tools that count, check and edit them.
func playable_news() -> NewsContent:
	if _skipped_news.is_empty():
		return news
	return news.without(_skipped_news)


## Re-runs validation, replacing `errors`. Returns the error list.
##
## Collects every problem rather than stopping at the first, so one run reports
## everything an author needs to fix.
func validate() -> Array[String]:
	# What the loaders could not load comes first, and is never lost (D353).
	errors = []
	errors.append_array(_stalk_load_errors)
	errors.append_array(_fundamentals_load_errors)
	news_problems = []
	news_problems.append_array(_news_load_errors)
	_skipped_news = {}
	chat_problems = []
	chat_problems.append_array(_chat_load_errors)
	warnings = []
	_validate_fundamentals()

	if stalks.is_empty():
		errors.append("No stalks were loaded.")
		return errors

	var seen_stalk_ids: Dictionary[StringName, bool] = {}
	var seen_event_ids: Dictionary[StringName, bool] = {}

	for stalk: StalkDefinition in stalks:
		var label: String = str(stalk.id) if stalk.id != &"" else "<missing id>"

		if stalk.id == &"":
			errors.append("A stalk has no id (display name %s)." % stalk.display_name)
		elif seen_stalk_ids.has(stalk.id):
			errors.append("Duplicate stalk id: %s" % label)
		else:
			seen_stalk_ids[stalk.id] = true

		if stalk.display_name.is_empty():
			errors.append("Stalk %s has no display name." % label)
		if stalk.starting_price <= 0:
			errors.append("Stalk %s has a starting price of %d." % [label, stalk.starting_price])

		_validate_range(stalk, label, stalk.bear_change, "bear_change")
		_validate_range(stalk, label, stalk.bull_change, "bull_change")

		if stalk.is_price_static and not stalk.all_events().is_empty():
			errors.append(
				"Stalk %s is static-price but carries %d events, which can never fire."
				% [label, stalk.all_events().size()]
			)

		_validate_events(stalk, label, stalk.bull_events, MarketMood.Value.BULL, seen_event_ids)
		_validate_events(stalk, label, stalk.bear_events, MarketMood.Value.BEAR, seen_event_ids)

	return errors


func _validate_range(
	_stalk: StalkDefinition,
	label: String,
	bounds: Vector2i,
	field: String,
) -> void:
	if bounds.x < 0 or bounds.y < 0:
		errors.append("Stalk %s has a negative %s %s; magnitudes are stored positive."
			% [label, field, str(bounds)])
	if bounds.x > bounds.y:
		errors.append("Stalk %s has %s with min above max %s."
			% [label, field, str(bounds)])


func _validate_events(
	stalk: StalkDefinition,
	label: String,
	events: Array[SpecialEventDefinition],
	expected_mood: MarketMood.Value,
	seen_event_ids: Dictionary[StringName, bool],
) -> void:
	for event: SpecialEventDefinition in events:
		if event == null:
			errors.append("Stalk %s has an empty slot in its %s event list."
				% [label, MarketMood.label(expected_mood)])
			continue

		var event_label: String = str(event.id) if event.id != &"" else "<missing id>"

		if event.id == &"":
			errors.append("Stalk %s has an event with no id." % label)
		elif seen_event_ids.has(event.id):
			errors.append("Duplicate event id: %s" % event_label)
		else:
			seen_event_ids[event.id] = true

		# The whole point of validating: an event whose target does not match the
		# stalk it lives on would never fire, silently.
		if event.target_stalk_id != stalk.id:
			errors.append("Event %s lives on stalk %s but targets %s."
				% [event_label, label, str(event.target_stalk_id)])

		if event.mood != expected_mood:
			errors.append("Event %s is in the %s list but is marked %s."
				% [event_label, MarketMood.label(expected_mood), MarketMood.label(event.mood)])

		if event.price_change == 0:
			errors.append("Event %s has a price change of 0 and would do nothing."
				% event_label)

		if event.flavour_text.is_empty():
			errors.append("Event %s has no flavour text." % event_label)


## The StalkleHeads checks (decisions.md D128). Runs only when there is
## StalkleHeads content to check, so base-game validation is unchanged.
##
## The one that matters most is the industry id: `industry` is a `StringName`
## rather than an enum (§3.2.1), so a typo would silently put a company in an
## industry of one. This is where that typo is caught instead.
func _validate_fundamentals() -> void:
	if companies.is_empty() and industries.is_empty():
		return

	var members: Dictionary[StringName, int] = {}
	for industry: IndustryDefinition in industries:
		var label: String = str(industry.id) if industry.id != &"" else "<missing id>"
		if industry.id == &"":
			errors.append("An industry has no id (display name %s)." % industry.display_name)
		elif members.has(industry.id):
			errors.append("Duplicate industry id: %s" % label)
		else:
			members[industry.id] = 0
		if industry.display_name.is_empty():
			errors.append("Industry %s has no display name." % label)

	var seen_ids: Dictionary[StringName, bool] = {}
	var seen_tickers: Dictionary[StringName, bool] = {}
	for company: CompanyProfile in companies:
		_validate_company(company, members, seen_ids, seen_tickers)

	var industry_ids: Array[StringName] = members.keys()
	industry_ids.sort_custom(_string_name_order)
	for industry_id: StringName in industry_ids:
		var count: int = members[industry_id]
		if count < MIN_INDUSTRY_MEMBERS:
			errors.append("Industry %s has %d member(s); an industry needs at least %d."
				% [industry_id, count, MIN_INDUSTRY_MEMBERS])
		elif count < TARGET_INDUSTRY_MEMBERS:
			warnings.append("Industry %s has %d members; the target is %d, so one bankruptcy cannot leave it with one."
				% [industry_id, count, TARGET_INDUSTRY_MEMBERS])

	_validate_traders()
	_validate_transition_matrix()
	_validate_news(members.keys(), seen_ids.keys())
	_validate_chat()
	if short_squeeze != null:
		if short_squeeze.target_stalk_id != &"":
			errors.append("The short squeeze names a target (%s); it must leave it empty."
				% short_squeeze.target_stalk_id)


## The traders' chat (D259): `NpcChatContent.validate`'s problems, into
## `chat_problems`, which refuse nothing (D439).
## Skipped with no traders, as `_validate_traders` skips its desk checks:
## there is nobody to talk to. Not part of the content key
## (`EarningsMarket.content_key_of`): the chat moves nothing, so players whose
## chat files differ can still play together.
func _validate_chat() -> void:
	if traders.is_empty():
		return
	var trader_ids: Array[StringName] = []
	for trader: NpcTraderDefinition in traders:
		trader_ids.append(trader.id)
	chat_problems.append_array(chat.validate(trader_ids))


## The NPC desk's content (docs/stalkleheads-design.md §5.1). Duplicate ids
## matter more here than usual: traders act in id order, so two with one id
## would make that order depend on load order.
func _validate_traders() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for trader: NpcTraderDefinition in traders:
		var label: String = str(trader.id) if trader.id != &"" else "<missing id>"
		if trader.id == &"":
			errors.append("A trader has no id (display name %s)." % trader.display_name)
		elif seen.has(trader.id):
			errors.append("Duplicate trader id: %s" % label)
		else:
			seen[trader.id] = true
		if trader.display_name.is_empty():
			errors.append("Trader %s has no display name." % label)
		if trader.strategy not in NpcStrategy.ALL:
			errors.append("Trader %s has an unknown strategy (%d)." % [label, trader.strategy])
		if trader.starting_cash <= 0:
			errors.append("Trader %s starts with %d cash." % [label, trader.starting_cash])
		if trader.conviction < 0 or trader.conviction > 100:
			errors.append("Trader %s has conviction %d; it must be 0-100." % [label, trader.conviction])
	if traders.is_empty():
		return
	# A strategy nobody follows is allowed, but it is a reading of the market
	# the desk no longer shows the player (design §5.2), so it is reported.
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		var followed: bool = false
		for trader: NpcTraderDefinition in traders:
			followed = followed or trader.strategy == strategy
		if not followed:
			warnings.append("No trader follows the %s strategy." % NpcStrategy.name_of(strategy))


## Every row of the regime transition matrix sums to 100 (design §8.2). The
## matrix is code, not content, but a row that does not sum to 100 makes some
## regime unreachable or over-likely without any error, so it is checked with
## everything else.
func _validate_transition_matrix() -> void:
	errors.append_array(transition_matrix_errors(RegimeRules.TRANSITION))


## What is wrong with `matrix`, one line per bad row: a row missing, the wrong
## length, or not summing to 100. Takes the matrix rather than reading the
## constant so a test can hand it a broken one (docs/test-audit.md FN4,
## decisions.md D330).
static func transition_matrix_errors(matrix: Dictionary) -> PackedStringArray:
	var found: PackedStringArray = []
	for regime: EarningsRegime.Value in EarningsRegime.ALL:
		var row: Array = matrix.get(regime, [])
		var total: int = 0
		for odds: int in row:
			total += odds
		if row.size() != EarningsRegime.ALL.size() or total != 100:
			found.append("The transition row for %s has %d entries summing to %d; it needs %d summing to 100."
				% [EarningsRegime.name_of(regime), row.size(), total, EarningsRegime.ALL.size()])
	return found


## The news (design §8.1, §8.2). Every id unique across every category;
## every company, industry, trader and subject it names exists; every id a line
## requires is a news line too (D210), every link in the same year is one that
## can happen (D244, `_validate_same_year`), and no lines wait for each other
## in a loop, through either kind of link; no line has a retired id (docs/news-flow-chart.md §3.3); every band is
## a known value and every set of moves or outcomes holds only known bands
## (D242), and a company or industry whisper has at least one outcome; a line
## for any company of an industry names a real industry and no company (D243);
## every line has text, and uses only the `{...}` tokens its category fills in - a misspelt token would
## otherwise reach the screen as written. Market news must name at most one
## target, and a target for any amount it has (D209). Every movement condition
## (D302) names a real industry or company, or none for "its own", asks for at
## least one move, and says "its own" only on a line that is about something.
func _validate_news(industry_ids: Array, company_ids: Array) -> void:
	var trader_ids: Array[StringName] = []
	for trader: NpcTraderDefinition in traders:
		trader_ids.append(trader.id)
	var seen: Dictionary[StringName, bool] = {}
	var company_tokens: Array[String] = [NewsSelector.COMPANY_TOKEN, NewsSelector.INDUSTRY_TOKEN]
	var industry_tokens: Array[String] = [NewsSelector.INDUSTRY_TOKEN]

	for line: MarketNews in news.market_news:
		var label: String = _news_label(line, "market news", seen)
		_check_text(line, line.headline, label, [])
		if not line.text.strip_edges().is_empty():
			_check_text(line, line.text, label, company_tokens)
		_check_band(line, line.mood, NewsBands.Mood.values(), label, "mood")
		_check_bits(line, line.moves, label, "moves")
		if not line.target_company.is_empty() and not line.target_industry.is_empty():
			_news_problem(line, "News %s names both a company and an industry; it may hit one." % label)
		if not line.target_company.is_empty() and not company_ids.has(line.target_company):
			_news_problem(line, "News %s names company %s, which does not exist." % [label, line.target_company])
		if not line.target_industry.is_empty() and not industry_ids.has(line.target_industry):
			_news_problem(line, "News %s names industry %s, which does not exist." % [label, line.target_industry])
		if line.amount != 0 and not line.has_target():
			_news_problem(line, "News %s has an amount but nothing for it to hit." % label)

	for line: IndustryReport in news.industry_reports:
		var label: String = _news_label(line, "industry report", seen)
		_check_text(line, line.text, label, industry_tokens)
		_check_band(line, line.mood, NewsBands.Mood.values(), label, "mood")
		_check_bits(line, line.moves, label, "moves")
		_check_industry(line, line.industry_id, industry_ids, label)

	for line: CompanyNews in news.company_news:
		var label: String = _news_label(line, "company news", seen)
		_check_text(line, line.text, label, company_tokens)
		_check_bits(line, line.moves, label, "moves")
		_check_company(line, line.company_id, company_ids, label)
		_check_any_company_of(line, line.company_id, line.industry_id, industry_ids, label)

	for line: Whisper in news.whispers:
		var label: String = _news_label(line, "whisper", seen)
		_check_band(line, line.about, NewsBands.Subject.values(), label, "subject kind")
		_check_bits(line, line.outcomes, label, "outcomes")
		var about_industry: bool = line.about == NewsBands.Subject.INDUSTRY
		var about_earnings: bool = about_industry or line.about == NewsBands.Subject.COMPANY
		if about_earnings and line.outcomes == 0:
			_news_problem(line, "News %s has no outcome; a whisper must foretell one." % label)
		if about_industry:
			_check_text(line, line.text, label, industry_tokens)
			if not line.subject_industry.is_empty():
				_news_problem(line, "News %s is an industry whisper, so it cannot be for any company of %s." % [label, line.subject_industry])
		else:
			_check_text(line, line.text, label, company_tokens)
			_check_any_company_of(line, line.subject, line.subject_industry, industry_ids, label)
		if line.subject.is_empty():
			continue
		if about_industry and not industry_ids.has(line.subject):
			_news_problem(line, "News %s is about %s, which is not an industry." % [label, line.subject])
		elif not about_industry and not company_ids.has(line.subject):
			_news_problem(line, "News %s is about %s, which is not a company." % [label, line.subject])

	for line: NpcChatter in news.chatter:
		var label: String = _news_label(line, "chatter", seen)
		_check_text(line, line.text, label, NewsSelector.CHATTER_TOKENS)
		_check_band(line, line.situation, NpcTraderDefinition.Situation.values(), label, "situation")
		if line.npc_id.is_empty():
			_check_band(line, line.strategy, NpcStrategy.ALL, label, "strategy")
		elif not trader_ids.has(line.npc_id):
			_news_problem(line, "News %s names trader %s, which does not exist." % [label, line.npc_id])

	for line: Resource in news.all_lines():
		_check_move_conditions(line, industry_ids, company_ids)

	for line: Resource in news.all_lines():
		var required: Array[StringName] = line.get("requires")
		for id: StringName in required:
			if not seen.has(id):
				_news_problem(line, "News %s requires %s, which is not a news line." % [line.get("id"), id])
			elif id == line.get("id"):
				_news_problem(line, "News %s requires itself, so it could never be shown." % id)

	_validate_same_year(seen)

	for loop: Array in news.requires_loops():
		var steps: PackedStringArray = []
		for index: int in loop.size():
			steps.append("%s requires %s" % [loop[index], loop[(index + 1) % loop.size()]])
		var problem: String = "News lines wait for each other in a loop (%s), so none of them could ever be shown." % ", ".join(steps)
		news_problems.append(problem)
		for line: Resource in news.all_lines():
			if loop.has(line.get("id")):
				_skipped_news[line] = true

	for line: Resource in news.all_lines():
		if retired_news_ids.has(line.get("id")):
			_news_problem(line, "News %s has a retired id: a deleted line had it, so it may not be used again." % line.get("id"))

	_skip_followers()


## Records a problem with one news line, which no match then uses (D440).
func _news_problem(line: Resource, problem: String) -> void:
	news_problems.append(problem)
	_skipped_news[line] = true


## A line that requires a skipped line is skipped too: what it follows would
## never be shown, so neither could it. Goes round again until nothing more is
## skipped, since a chain can be any length.
func _skip_followers() -> void:
	var usable: Dictionary[StringName, bool] = {}
	for line: Resource in news.all_lines():
		if not _skipped_news.has(line):
			usable[line.get("id")] = true
	var found_one: bool = true
	while found_one:
		found_one = false
		for line: Resource in news.all_lines():
			if _skipped_news.has(line):
				continue
			var required: Array[StringName] = []
			required.assign(line.get("requires"))
			required.append_array(SameYearRules.leaders_of(line))
			for id: StringName in required:
				if usable.has(id):
					continue
				_news_problem(line, "News %s is skipped because it requires %s, which is skipped." % [line.get("id"), id])
				usable.erase(line.get("id"))
				found_one = true
				break


## "Required same year" (D244, `SameYearRules`): every id is a news line and
## not the line itself, of a kind drawn earlier in the year; and a follower
## that names no subject of its own gets exactly one from its leaders, which
## for one company of an industry is a company of that industry.
func _validate_same_year(seen: Dictionary[StringName, bool]) -> void:
	var line_by_id: Dictionary[StringName, Resource] = {}
	for line: Resource in news.all_lines():
		line_by_id[line.get("id")] = line
	var industry_of: Dictionary[StringName, StringName] = {}
	for company: CompanyProfile in companies:
		industry_of[company.id] = company.industry
	for line: Resource in news.all_lines():
		var leaders: Array[StringName] = SameYearRules.leaders_of(line)
		if leaders.is_empty():
			continue
		var id: StringName = line.get("id")
		for leader: StringName in leaders:
			if not seen.has(leader):
				_news_problem(line, "News %s requires %s in the same year, which is not a news line." % [id, leader])
			elif leader == id:
				_news_problem(line, "News %s requires itself in the same year, so it could never be shown." % id)
			elif not SameYearRules.may_lead(line_by_id[leader], line):
				_news_problem(line, "News %s requires %s in the same year, but that is not drawn before it in a year: market news, then headlines, then company news, then chatter." % [id, leader])
		if not SameYearRules.needs_target(line):
			continue
		var targets: Array[StringName] = SameYearRules.leader_targets(line, line_by_id)
		if targets.is_empty():
			_news_problem(line, "News %s names no subject, and nothing it requires in the same year names one for it, so it would have nowhere to go." % id)
		elif targets.size() > 1:
			_news_problem(line, "News %s requires lines in the same year that name different targets (%s); it can go to only one." % [id, ", ".join(targets)])
		elif line is CompanyNews and not (line as CompanyNews).industry_id.is_empty():
			var industry: StringName = (line as CompanyNews).industry_id
			if industry_of.get(targets[0], &"") != industry:
				_news_problem(line, "News %s is for any company of %s, but %s, which it would go to, is not one." % [id, industry, targets[0]])


func _check_industry(line: Resource, industry_id: StringName, industry_ids: Array, label: String) -> void:
	if not industry_id.is_empty() and not industry_ids.has(industry_id):
		_news_problem(line, "News %s names industry %s, which does not exist." % [label, industry_id])


func _check_company(line: Resource, company_id: StringName, company_ids: Array, label: String) -> void:
	if not company_id.is_empty() and not company_ids.has(company_id):
		_news_problem(line, "News %s names company %s, which does not exist." % [label, company_id])


## A news line's id for messages, recording it and reporting a missing or
## duplicate one.
func _news_label(line: Resource, category: String, seen: Dictionary[StringName, bool]) -> String:
	var id: StringName = line.get("id")
	if id == &"":
		_news_problem(line, "A %s has no id (text %s)." % [category, line.get("text")])
		return "<missing id>"
	if seen.has(id):
		_news_problem(line, "Duplicate news id: %s" % id)
	seen[id] = true
	return str(id)


func _check_band(line: Resource, value: int, allowed: Array, label: String, field: String) -> void:
	if not allowed.has(value):
		_news_problem(line, "News %s has an unknown %s (%d)." % [label, field, value])


## A line for any company of one industry (D243): that industry exists, and
## the line does not also name one company.
func _check_any_company_of(line: Resource, company_id: StringName, industry_id: StringName, industry_ids: Array, label: String) -> void:
	if industry_id.is_empty():
		return
	if not company_id.is_empty():
		_news_problem(line, "News %s names company %s and any company of %s; it may name one." % [label, company_id, industry_id])
	if not industry_ids.has(industry_id):
		_news_problem(line, "News %s is for any company of %s, which is not an industry." % [label, industry_id])


## A set of bands (`NewsBands.bit`, D242): only the five bits a band can have.
## A line's movement conditions (D302, `MoveCondition`).
func _check_move_conditions(line: Resource, industry_ids: Array, company_ids: Array) -> void:
	var stored: Variant = line.get(&"move_conditions")
	if not stored is Array:
		return
	var label: String = str(line.get("id"))
	var has_subject: bool = true
	if line is MarketNews:
		has_subject = (line as MarketNews).has_target()
	for entry: Variant in stored:
		var condition: MoveCondition = entry as MoveCondition
		if condition == null:
			_news_problem(line, "News %s has an empty movement condition." % label)
			continue
		_check_bits(line, condition.moves, label, "movement condition moves")
		if condition.moves == 0:
			_news_problem(line, "News %s has a movement condition with no move ticked, so it asks for nothing." % label)
		match condition.target:
			MoveCondition.Target.INDUSTRY:
				if not industry_ids.has(condition.target_id):
					_news_problem(line, "News %s has a movement condition on industry %s, which does not exist." % [label, condition.target_id])
			MoveCondition.Target.COMPANY:
				if not company_ids.has(condition.target_id):
					_news_problem(line, "News %s has a movement condition on company %s, which does not exist." % [label, condition.target_id])
			MoveCondition.Target.ITS_SUBJECT, MoveCondition.Target.ITS_INDUSTRY:
				if not condition.target_id.is_empty():
					_news_problem(line, "News %s has a movement condition on its own subject that also names %s; leave the name empty." % [label, condition.target_id])
				if not has_subject:
					_news_problem(line, "News %s has a movement condition on its own subject, but it hits nothing, so it has no subject." % label)
			_:
				_news_problem(line, "News %s has a movement condition with an unknown target (%d)." % [label, condition.target])


func _check_bits(line: Resource, value: int, label: String, field: String) -> void:
	if value < 0 or value >= NewsBands.bit(NewsBands.Move.SURGE) * 2:
		_news_problem(line, "News %s has unknown %s (%d)." % [label, field, value])


func _check_text(line: Resource, text: String, label: String, tokens: Array[String]) -> void:
	if text.strip_edges().is_empty():
		_news_problem(line, "News %s has no text." % label)
		return
	if NpcChatLine.has_stray_brace(text):
		_news_problem(line, "News %s has a { or } that is not part of a {slot}." % label)
	var pattern: RegEx = RegEx.create_from_string("\\{[^}]*\\}")
	for found: RegExMatch in pattern.search_all(text):
		if not tokens.has(found.get_string()):
			_news_problem(line, "News %s uses %s, which this kind of line does not fill in." % [label, found.get_string()])


func _validate_company(
	company: CompanyProfile,
	members: Dictionary[StringName, int],
	seen_ids: Dictionary[StringName, bool],
	seen_tickers: Dictionary[StringName, bool],
) -> void:
	var label: String = str(company.id) if company.id != &"" else "<missing id>"
	if company.id == &"":
		errors.append("A company has no id (display name %s)." % company.display_name)
	elif seen_ids.has(company.id):
		errors.append("Duplicate company id: %s" % label)
	else:
		seen_ids[company.id] = true

	if company.display_name.is_empty():
		errors.append("Company %s has no display name." % label)
	if company.ticker == &"":
		errors.append("Company %s has no ticker." % label)
	elif seen_tickers.has(company.ticker):
		errors.append("Duplicate ticker %s (company %s)." % [company.ticker, label])
	else:
		seen_tickers[company.ticker] = true

	if members.has(company.industry):
		members[company.industry] += 1
	else:
		errors.append("Company %s names industry %s, which does not exist."
			% [label, str(company.industry)])

	if company.starting_earnings_per_share <= 0.0:
		errors.append("Company %s has starting earnings per share of %s."
			% [label, company.starting_earnings_per_share])
	if company.starting_margin_percent <= 0.0 or company.starting_margin_percent > 100.0:
		errors.append("Company %s has a starting margin of %s; it must be above 0 and at most 100."
			% [label, company.starting_margin_percent])
	if company.shares_outstanding <= 0:
		errors.append("Company %s has %d shares outstanding." % [label, company.shares_outstanding])
	if company.quality < 0 or company.quality > 100:
		errors.append("Company %s has quality %d; it must be 0-100." % [label, company.quality])
	if company.payout_policy_percent < 0 or company.payout_policy_percent > 100:
		errors.append("Company %s has a payout policy of %d; it must be 0-100."
			% [label, company.payout_policy_percent])
	if company.industry_beta_percent < 0:
		errors.append("Company %s has a negative industry beta (%d)."
			% [label, company.industry_beta_percent])


## The ids in a retired-ids file: one per line, blank lines and lines starting
## `#` skipped. A file that does not exist holds none.
static func read_retired_news_ids(path: String) -> Array[StringName]:
	var ids: Array[StringName] = []
	if not FileAccess.file_exists(path):
		return ids
	var text: String = FileAccess.get_file_as_string(path)
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		ids.append(StringName(line))
	return ids


## Every `.tres`/`.res` resource in a directory, in file-name order. Problems go
## into `problems` rather than being pushed, as in `load_from`.
## Every resource in `dir_path`, in file-name order, accepting the names an
## exported build gives them. `NpcChatContent.load_dir` uses it too.
static func load_all(dir_path: String, problems: Array[String]) -> Array[Resource]:
	var loaded: Array[Resource] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		problems.append("Cannot open content directory: %s" % dir_path)
		return loaded

	var usable_names: Array[String] = []
	for file_name: String in dir.get_files():
		# Exported projects rename .tres to .res, so accept both.
		var usable: String = file_name.trim_suffix(".remap")
		if usable.ends_with(".tres") or usable.ends_with(".res"):
			usable_names.append(usable)
	usable_names.sort()

	for usable: String in usable_names:
		var path: String = "%s/%s" % [dir_path, usable]
		var resource: Resource = load(path)
		if resource == null:
			problems.append("Failed to load %s" % path)
			continue
		loaded.append(resource)
	return loaded


# ------------------------------------------------------------------- accessors

func company_by_id(company_id: StringName) -> CompanyProfile:
	for company: CompanyProfile in companies:
		if company.id == company_id:
			return company
	return null


func industry_by_id(industry_id: StringName) -> IndustryDefinition:
	for industry: IndustryDefinition in industries:
		if industry.id == industry_id:
			return industry
	return null

func stalk_by_id(stalk_id: StringName) -> StalkDefinition:
	for stalk: StalkDefinition in stalks:
		if stalk.id == stalk_id:
			return stalk
	return null


## One event by id, or null. Needed to rebuild a YearResult on a client: only the
## event's id crosses the wire, and the client reads the flavour text from its own
## copy of the content. See StateSync.
func event_by_id(event_id: StringName) -> SpecialEventDefinition:
	for event: SpecialEventDefinition in all_events():
		if event.id == event_id:
			return event
	return null


func all_events() -> Array[SpecialEventDefinition]:
	var combined: Array[SpecialEventDefinition] = []
	for stalk: StalkDefinition in stalks:
		combined.append_array(stalk.all_events())
	return combined


func events_for_mood(mood: MarketMood.Value) -> Array[SpecialEventDefinition]:
	var selected: Array[SpecialEventDefinition] = []
	for stalk: StalkDefinition in stalks:
		selected.append_array(
			stalk.bull_events if mood == MarketMood.Value.BULL else stalk.bear_events
		)
	return selected


# -------------------------------------------------------------------- factories

## A fresh set of StalkStates for a new match.
func build_stalk_states() -> Array[StalkState]:
	var states: Array[StalkState] = []
	for stalk: StalkDefinition in stalks:
		states.append(StalkState.new(stalk))
	return states


## An EventPool holding every authored event.
func build_event_pool() -> EventPool:
	return EventPool.new(all_events())


static func _by_id(a: StalkDefinition, b: StalkDefinition) -> bool:
	return String(a.id) < String(b.id)


static func _company_by_id(a: CompanyProfile, b: CompanyProfile) -> bool:
	return String(a.id) < String(b.id)


static func _industry_by_id(a: IndustryDefinition, b: IndustryDefinition) -> bool:
	return String(a.id) < String(b.id)


static func _trader_by_id(a: NpcTraderDefinition, b: NpcTraderDefinition) -> bool:
	return String(a.id) < String(b.id)


static func _string_name_order(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)


func _to_string() -> String:
	return "ContentLibrary(%d stalks, %d events, %s)" % [
		stalks.size(),
		all_events().size(),
		"valid" if is_valid() else "%d errors" % errors.size(),
	]

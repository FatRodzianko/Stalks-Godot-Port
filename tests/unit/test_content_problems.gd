extends GutTest
## A mistake in a news or chat line does not stop a StalkleHeads match, and the
## person who made it is told on screen (decisions.md D439, D440). Driven
## through the real `Main`, with the mistakes made in memory in the loaded
## files, which every new match reads, and put right after each test.


const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")
const PanelScene: PackedScene = preload("res://src/ui/widgets/content_problems_panel.tscn")
const CHAT_PATH: String = "res://src/data/chat/growth.tres"
const PICTURE: Vector2 = Vector2(640, 360)

var _saved_user: UserSettings
var _news_line: MarketNews
var _news_words: String
## Held for the whole test, so the file stays loaded and keeps the mistake.
var _news_book: NewsBook
var _chat_book: NpcChatBook
var _chat_words: String


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	_news_book = _book_with_market_news()
	_news_line = _news_book.market_news[0]
	_news_words = _news_line.headline
	_chat_book = load(CHAT_PATH)
	_chat_words = _chat_book.lines[0].text


func after_each() -> void:
	_news_line.headline = _news_words
	_chat_book.lines[0].text = _chat_words
	_saved_user.save_to()


func _book_with_market_news() -> NewsBook:
	var ignored: Array[String] = []
	for resource: Resource in ContentLibrary.load_all(ContentLibrary.NEWS_DIR, ignored):
		var book: NewsBook = resource as NewsBook
		if book != null and not book.market_news.is_empty():
			return book
	return null


func _started(mode: GameMode.Value) -> Main:
	var settings: GameSettings = StalksFixture.seeded(GameSettings.new())
	settings.mode = mode
	settings.max_years = 10
	settings.player_count = 1
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	main.start_match(settings)
	return main


func test_a_match_starts_and_lists_the_mistakes_over_it() -> void:
	_news_line.headline = "{comapny} up"
	_chat_book.lines[0].text = "Hi {plyer}"
	var main: Main = _started(GameMode.Value.STALKLEHEADS)

	assert_true(main.current_screen() is GameplayScreen, "the match starts")
	var panel: ContentProblemsPanel = main.content_problems_panel()
	assert_not_null(panel)
	assert_true(panel.visible)
	assert_string_contains(panel.problems_text(), String(_news_line.id))
	assert_string_contains(panel.problems_text(), "{comapny}")
	assert_string_contains(panel.problems_text(), String(_chat_book.lines[0].id))
	assert_string_contains(panel.problems_text(), "{plyer}")
	assert_eq(main.get_child(-1), panel, "over the match, not under it")
	panel.close_button().pressed.emit()
	assert_false(panel.visible)
	assert_null(main.session().state().market.news.market_news_by_id(_news_line.id), "left out of the match")


func test_hosting_lists_the_mistakes_over_the_lobby() -> void:
	_news_line.headline = "{comapny} up"
	var settings: GameSettings = StalksFixture.seeded(GameSettings.new())
	settings.mode = GameMode.Value.STALKLEHEADS
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	assert_eq(main.host_match(settings, "Host", 42611), "")
	assert_true(main.current_screen() is LobbyScreen)
	assert_true(main.content_problems_panel().visible)
	assert_eq(main.get_child(-1), main.content_problems_panel())


func test_nothing_is_shown_when_nothing_is_wrong() -> void:
	assert_null(_started(GameMode.Value.STALKLEHEADS).content_problems_panel())


func test_the_base_game_lists_nothing() -> void:
	# It loads neither the news nor the chat.
	_news_line.headline = "{comapny} up"
	assert_null(_started(GameMode.Value.BASE).content_problems_panel())


func test_a_long_list_scrolls_with_close_in_view() -> void:
	var holder: Control = Control.new()
	holder.size = PICTURE
	add_child_autofree(holder)
	var panel: ContentProblemsPanel = PanelScene.instantiate()
	holder.add_child(panel)
	var problems: Array[String] = []
	for index: int in 30:
		problems.append("News line_%d uses {comapny}, which this kind of line does not fill in." % index)
	panel.show_problems(problems)
	await wait_process_frames(3)
	assert_true(panel.scroll().is_scrolling())
	assert_true(Rect2(Vector2.ZERO, PICTURE).encloses(panel.close_button().get_global_rect()))

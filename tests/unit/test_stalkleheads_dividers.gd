extends GutTest
## The StalkleHeads tabs' dividers and the Industries tab's scrolling news
## (decisions.md D254), on the real playing screen with a seeded match.
##
## Asked for after play: blocks of text ran together. A bright rule
## (`Dividers.MAJOR`) now divides the sections of a tab and a dark one
## (`Dividers.MINOR`) the items of a list, and on INDUSTRIES only the news
## scrolls, so the table and the chart stay put. Each is checked here as a
## person would check it by looking: which node sits next to which, and what
## moves when the news is scrolled.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

const SEED: int = 20261122

## Enough words that the Industries news must overflow its column.
const LONG_HEADLINE: String = "A long headline that wraps across the column. "

var _screen: GameplayScreen
var _session: LocalSession
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var known: UserSettings = UserSettings.load_from()
	known.show_news = true
	known.save_to()


func after_each() -> void:
	_saved_user.save_to()


func _start(years: int) -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 20
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = SEED
	_session = LocalSession.create(settings, MatchSetup.load_library(GameMode.Value.STALKLEHEADS))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	for _year: int in years:
		_session.set_ready(&"p0", true)
	_close_news()
	_screen.size = Vector2(640, 360)


func _close_news() -> void:
	if _screen.news_panel() != null:
		_screen.news_panel().close()


func _tabs() -> MarketTabs:
	return _screen.market_tabs()


func _state() -> GameState:
	return _session.state()


## The node just before `node` among its parent's children.
static func _before(node: Node) -> Node:
	return node.get_parent().get_child(node.get_index() - 1)


static func _is_rule(node: Node, variation: StringName) -> bool:
	return node is HSeparator and (node as HSeparator).theme_type_variation == variation


func _industries() -> IndustriesTab:
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	return _tabs().industries_tab()


# ----------------------------------------------------------------- theme

## The two styles are in the shared theme, not set per node: bright for a
## section, dark for an item of a list.
func test_the_two_dividers_come_from_the_theme() -> void:
	var theme: Theme = load("res://assets/themes/stalks_theme.tres")
	for variation: StringName in [Dividers.MAJOR, Dividers.MINOR]:
		assert_eq(theme.get_type_variation_base(variation), &"HSeparator", String(variation))
		assert_true(theme.has_stylebox("separator", variation), String(variation))
	var bright: StyleBoxLine = theme.get_stylebox("separator", Dividers.MAJOR)
	var dark: StyleBoxLine = theme.get_stylebox("separator", Dividers.MINOR)
	assert_gt(bright.color.v, dark.color.v, "the major line is the brighter")
	var rule: HSeparator = Dividers.minor()
	assert_eq(rule.theme_type_variation, Dividers.MINOR)
	assert_eq(rule.mouse_filter, Control.MOUSE_FILTER_IGNORE, "never blocks a tooltip")
	rule.free()


# ------------------------------------------------------------------ desk

## A bright rule over SHORT INTEREST and over CHATTER, and a dark one between
## two traders' chatter.
func test_the_desk_page_is_divided() -> void:
	_start(5)
	var panel: SidePanel = _tabs().side_panel()
	assert_true(_is_rule(_before(panel.get_node("%ShortTitle")), Dividers.MAJOR), "over SHORT INTEREST")
	assert_true(_is_rule(_before(panel.get_node("%ChatterTitle")), Dividers.MAJOR), "over CHATTER")
	var traders: int = panel.chatter_lines().size() / 2
	assert_gt(traders, 1)
	assert_eq(panel.chatter_rule_count(), traders - 1, "one between each two traders")
	assert_false(panel.get_node("%ChatterList").get_child(0) is HSeparator, "none above the first")


## No chatter: its heading and the rule over it both go (design §8.2).
func test_no_chatter_takes_its_rule_with_it() -> void:
	_start(3)
	_state().market.news = NewsContent.new()
	_session.set_ready(&"p0", true)
	_close_news()
	assert_false(_tabs().side_panel().get_node("%ChatterRule").visible)
	assert_false(_tabs().side_panel().get_node("%ChatterTitle").visible)


# ---------------------------------------------------------------- market

## A bright rule between THE MARKET's figures and INDEX, BY YEAR.
func test_the_market_tab_divides_its_figures_from_the_index() -> void:
	_start(2)
	var rule: Node = _tabs().market_tab().get_node("Columns/Left/MarketRule")
	assert_true(_is_rule(rule, Dividers.MAJOR))
	assert_eq(_before(rule), _tabs().market_tab().get_node("%Stats"))


# ------------------------------------------------------------ industries

## A bright rule between the table and the industry below it; a dark one over
## FROM THE HEADLINES and over INDUSTRY REPORT.
func test_the_industries_tab_is_divided() -> void:
	_start(6)
	var tab: IndustriesTab = _industries()
	var half: Node = tab.get_node("%HalfRule")
	assert_true(_is_rule(half, Dividers.MAJOR))
	assert_eq(_before(half), tab.get_node("%IndustryList"))
	assert_false(tab.report_text().is_empty(), "this seed has a headline")
	assert_true(_is_rule(_before(tab.get_node("%ReportTitle")), Dividers.MINOR))
	assert_true(_is_rule(_before(tab.get_node("%OutlookTitle")), Dividers.MINOR))
	assert_true((tab.get_node("%ReportRule") as Control).visible)


## A section with nothing to say takes its rule with it.
func test_an_empty_industry_headline_takes_its_rule_with_it() -> void:
	_start(3)
	_state().market.news = NewsContent.new()
	_session.set_ready(&"p0", true)
	_close_news()
	var tab: IndustriesTab = _industries()
	assert_eq(tab.report_text(), "")
	assert_false((tab.get_node("%ReportRule") as Control).visible)


## Only the news scrolls. The header, the table and the chart are in no scroll
## and stay where they are while everything from WITHIN THE INDUSTRY down moves.
func test_only_the_industries_news_scrolls() -> void:
	_start(6)
	var tab: IndustriesTab = _industries()
	var scroll: ScrollContainer = tab.news_scroll()
	assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_RESERVE, "D174")
	assert_eq(scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED)
	var fixed: Array[Control] = [tab.get_node("%Header"), tab.get_node("%IndustryList"), tab.industry_chart()]
	for node: Control in fixed:
		var above: Node = node.get_parent()
		while above != tab:
			assert_false(above is ScrollContainer, "%s is in no scroll" % node.name)
			above = above.get_parent()
	for name: String in ["MembersTitle", "Members", "Report", "Outlook"]:
		assert_true(scroll.is_ancestor_of(tab.get_node("%" + name)), "%s scrolls" % name)

	(tab.get_node("%Report") as Label).text = LONG_HEADLINE.repeat(20)
	await wait_physics_frames(3)
	assert_true(scroll.get_v_scroll_bar().visible, "overflowing news shows its bar")
	var before: Array[Vector2] = []
	for node: Control in fixed:
		before.append(node.global_position)
	var title: Control = tab.get_node("%MembersTitle")
	var title_before: Vector2 = title.global_position
	scroll.scroll_vertical = 100000
	await wait_physics_frames(3)
	assert_gt(scroll.scroll_vertical, 0)
	for index: int in fixed.size():
		assert_eq(fixed[index].global_position, before[index], "%s stays put" % fixed[index].name)
	assert_lt(title.global_position.y, title_before.y, "the news moved up")


## News that fits shows no bar (D174). The year has no headline, so the tab
## itself drops that section and what is left fits. Nothing is hidden or
## rewritten by hand, so this is the tab's own news fitting and not an emptied
## column (docs/test-audit.md FH1). At 640 x 360 the real sections with a
## headline, even a one-line one, do not fit, so that cannot be the case here.
func test_short_industries_news_shows_no_scroll_bar() -> void:
	_start(5)
	_state().market.news = NewsContent.new()
	_session.set_ready(&"p0", true)
	_close_news()
	var tab: IndustriesTab = _industries()
	await wait_physics_frames(3)
	assert_false((tab.get_node("%Report") as Control).visible, "the tab dropped the empty headline")
	for name: String in ["MembersTitle", "Members", "OutlookTitle", "Outlook"]:
		assert_true((tab.get_node("%" + name) as Control).visible, "%s is shown" % name)
	assert_false((tab.get_node("%Outlook") as Label).text.is_empty(), "there is news left to fit")
	assert_false(tab.news_scroll().get_v_scroll_bar().visible)


## Picking another industry starts its news at the top.
func test_another_industry_opens_at_the_top_of_its_news() -> void:
	_start(6)
	var tab: IndustriesTab = _industries()
	(tab.get_node("%Report") as Label).text = LONG_HEADLINE.repeat(20)
	await wait_physics_frames(3)
	tab.news_scroll().scroll_vertical = 100000
	await wait_physics_frames(1)
	assert_gt(tab.news_scroll().scroll_vertical, 0)
	var row: CellRow = tab.get_node("%IndustryList").get_child(1)
	row.pressed.emit(row.key)
	assert_eq(tab.news_scroll().scroll_vertical, 0)


# --------------------------------------------------------------- company

## Bright rules under the title line, the name and description, the earnings
## and the ledger, and NEWS; a dark rule between two traders.
func test_the_company_tab_is_divided() -> void:
	_start(5)
	var busiest: StringName = &""
	var most: int = 0
	for company: CompanyState in _state().market.companies:
		var traded: int = MarketReadouts.desk_activity(_state(), company.id).size()
		if traded > most:
			most = traded
			busiest = company.id
	assert_gt(most, 1)
	_tabs().show_company(busiest)
	var tab: CompanyTab = _tabs().company_tab()
	assert_true(_is_rule(tab.get_node("TitleRule"), Dividers.MAJOR))
	assert_eq(_before(tab.get_node("TitleRule")), tab.get_node("Title"))
	assert_true(_is_rule(_before(tab.get_node("Scroll/Body/Middle")), Dividers.MAJOR), "under the description")
	assert_true(_is_rule(_before(tab.get_node("%NewsSection")), Dividers.MAJOR), "under the yield")
	var news: Node = tab.get_node("%NewsSection")
	assert_true(_is_rule(news.get_child(news.get_child_count() - 1), Dividers.MAJOR), "under NEWS, inside it")
	assert_eq(tab.activity_rule_count(), most - 1, "one between each two traders")
	assert_eq(tab.activity_lines().size(), most + 1, "the heading and a row per trader")

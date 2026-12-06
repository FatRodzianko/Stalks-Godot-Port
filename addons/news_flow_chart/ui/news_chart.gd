@tool
class_name NewsChart
extends VBoxContainer
## The News Flow tab (docs/news-flow-chart.md §2; Phase 3: creating, editing
## and linking).
##
## Assembles the screen: a toolbar (**+ New news item**, **Arrange**, the chain
## name and **Rename chain**, **Save**, and a status line); on the left the
## chains and a searchable list of every news item; in the middle a
## `NewsChartCanvas` with one `NewsItemBox` per item shown and an arrow for
## each `requires`, laid out top to bottom (`NewsLayout`); on the right the
## `NewsDetailsPanel` for the clicked box; along the bottom the Problems strip.
## Right-clicking empty chart offers the same new items as the toolbar, made
## where the click was.
##
## **Every change goes through `NewsBookEditor`** (Phase 1), which edits the
## books in memory and remembers which it changed. Nothing reaches a file
## until **Save**, which saves the changed books and the chain names and then
## runs the Problems check again. A drawn arrow is the item's `requires`; there
## is no other record of it (§3.1).
##
## In the editor the books are the editor's own copies, and their items are
## placeholders (decisions.md D224), so nothing here calls a method on a news
## item. `@tool` because it runs inside the editor.
##
## **Taking an item out** (D231). Right-click a box for **Delete resource**,
## which deletes the item from its book and always asks first, and **Remove
## from tree**, which cuts its arrows and takes its box off the chart, leaving
## the item in its book, and asks first only when it has arrows. Delete with a
## box selected is **Remove from tree**. Both ask in `NewsDeleteConfirm`.
##
## **Undo and redo** (Phase 4, decisions.md D230). Every edit (create, delete,
## a field, an arrow drawn or removed, a chain renamed) is recorded as the
## state before and after it (`_snapshot`), and undoing puts the state back
## (`apply_snapshot`). Inside the editor the plugin sets `record_edit` so the
## edits go into Godot's own history, and Ctrl+Z, Ctrl+Y and **Scene > Undo**
## undo them. Elsewhere (the tests) they go into a `NewsEditHistory` of the
## tab's own, driven by `undo` and `redo`.
##
## **Same-year arrows** (§7.4, decisions.md D244) run sideways between the
## boxes' side dots, in their own color: an item's `requires_same_year`. Drawn,
## deleted, undone, cut by Remove from tree and Delete resource, and listed in
## the details panel, the same way as the others.
##
## `show_content` is what the tests drive, with books under `user://`.
## `reload_from_project` is what the plugin calls.


## Books were saved, at these paths. The plugin tells the editor's file
## system about them.
signal books_saved(paths: PackedStringArray)

## The box menu's entries, by id.
enum BoxAction { DELETE_RESOURCE, REMOVE_FROM_TREE }

const BOX_SCENE: PackedScene = preload("res://addons/news_flow_chart/ui/news_item_box.tscn")

const NO_PROBLEMS: String = "Problems: none"

## What a drag from the news item list carries: one news item's id.
const DRAG_KEY: String = "news_item_id"

## Where new items go and where names and retired ids are kept. The tests
## point these at `user://`.
var news_dir: String = ContentLibrary.NEWS_DIR
var chain_names_path: String = NewsChainNames.PATH
var retired_ids_path: String = ContentLibrary.RETIRED_NEWS_IDS_PATH

## What runs the validator after loading and after every save, returning the
## news problems. The tests swap in one that runs nothing.
var check_problems: Callable = NewsProblems.run_check

## What **Update report** runs, returning `{ok, message}` (`NewsCoverageReport`),
## and what opens the page. The tests swap in ones that run and open nothing.
var update_report: Callable = NewsCoverageReport.run
var open_report: Callable = NewsCoverageReport.open_page

## Where each edit is recorded, as `(action name, state before, state after,
## merge key)`. The plugin points it at the editor's own history. When it is
## not set, edits go into the tab's own `NewsEditHistory`.
var record_edit: Callable = Callable()

var _book_editor: NewsBookEditor = NewsBookEditor.new({} as Dictionary[String, NewsBook])
var _graph: NewsGraph = NewsGraph.new()
var _chain_names: NewsChainNames = NewsChainNames.new()
var _names_changed: bool = false
var _choice_library: ContentLibrary = ContentLibrary.new()
var _chains: Array[Array] = []
## The ids whose boxes are on the chart.
var _shown: Array[StringName] = []
## The item whose box was clicked, or empty.
var _selected_id: StringName = &""
## A new item being filled in before **Create**, or null.
var _draft: Resource = null
## Where the draft's box goes, in chart coordinates, when it was started by a
## right-click; otherwise it goes where it covers nothing.
var _draft_place: Vector2 = Vector2.ZERO
var _draft_has_place: bool = false
## True from the moment an item is dragged out of the news item list until the
## next press on it, so letting go of a drag is not taken for a click.
var _dragged_from_list: bool = false
## New boxes still to be given a place once their size is known.
var _waiting_for_a_place: Array[StringName] = []
## The box to bring into view once the boxes have their places (an item
## double-clicked in the list, or dropped on the chart); empty for none.
var _focus_id: StringName = &""
var _problems: Array[String] = []
var _name_problems: Array[String] = []
var _message: String = ""
var _history: NewsEditHistory = NewsEditHistory.new()
## What the Filter strip asks for (§7.1). Narrows the chain list and the news
## item list; the chart is left alone until **Show all on chart**.
var _filter: NewsFilter = NewsFilter.new()
## Whether the report page has been opened since the tab was made. Only the
## first update opens it; after that the browser tab is refreshed by hand, so
## each press does not open another one.
var _report_opened: bool = false

@onready var _new_item_button: MenuButton = %NewItemButton
@onready var _arrange_button: Button = %ArrangeButton
@onready var _chain_name_edit: LineEdit = %ChainNameEdit
@onready var _rename_button: Button = %RenameButton
@onready var _save_button: Button = %SaveButton
@onready var _report_button: Button = %ReportButton
@onready var _file_away_button: Button = %FileAwayButton
@onready var _status_label: Label = %StatusLabel
@onready var _chain_list: ItemList = %ChainList
@onready var _search_box: LineEdit = %SearchBox
@onready var _news_item_list: ItemList = %NewsItemList
@onready var _chart: NewsChartCanvas = %Chart
@onready var _create_menu: PopupMenu = %CreateMenu
@onready var _details_panel: NewsDetailsPanel = %DetailsPanel
@onready var _problems_label: Label = %ProblemsLabel
@onready var _delete_confirm: NewsDeleteConfirm = %DeleteConfirm
@onready var _box_menu: PopupMenu = %BoxMenu
@onready var _kind_filter: OptionButton = %KindFilter
@onready var _subject_filter: OptionButton = %SubjectFilter
@onready var _mood_filter: OptionButton = %MoodFilter
@onready var _move_filter: OptionButton = %MoveFilter
@onready var _include_any_check: CheckBox = %IncludeAnyCheck
@onready var _show_all_button: Button = %ShowAllButton


func _ready() -> void:
	var menu: PopupMenu = _new_item_button.get_popup()
	for kind: NewsKind.Value in NewsKind.ALL:
		menu.add_item(NewsKind.display_name(kind), kind)
	menu.id_pressed.connect(_on_new_item_menu_id_pressed)
	for kind: NewsKind.Value in NewsKind.ALL:
		_create_menu.add_item("New %s" % NewsKind.display_name(kind).to_lower(), kind)
	_create_menu.id_pressed.connect(_on_create_menu_id_pressed)
	_chart.popup_request.connect(_on_chart_popup_request)
	_arrange_button.pressed.connect(arrange)
	_rename_button.pressed.connect(_on_rename_button_pressed)
	_save_button.pressed.connect(_on_save_button_pressed)
	_report_button.pressed.connect(update_coverage_report)
	_file_away_button.pressed.connect(file_away_inbox)
	_chain_list.item_selected.connect(_on_chain_list_item_selected)
	_search_box.text_changed.connect(_on_search_box_text_changed)
	# A click opens an item when the button is let go, not when it is pressed:
	# pressing is also how a drag onto the chart starts, and opening the item
	# at once would replace the chart it was to be dropped on.
	_news_item_list.gui_input.connect(_on_news_item_list_gui_input)
	_news_item_list.item_activated.connect(_on_news_item_list_item_activated)
	_news_item_list.set_drag_forwarding(_news_item_drag_data, Callable(), Callable())
	_chart.set_drag_forwarding(Callable(), _can_drop_on_chart, _drop_on_chart)
	_chart.node_selected.connect(_on_chart_node_selected)
	_chart.arrow_drawn.connect(_on_chart_arrow_drawn)
	_chart.arrow_delete_requested.connect(_on_chart_arrow_delete_requested)
	_chart.boxes_delete_requested.connect(_on_chart_boxes_delete_requested)
	_chart.same_year_drawn.connect(_on_chart_same_year_drawn)
	_chart.same_year_delete_requested.connect(_on_chart_same_year_delete_requested)
	_delete_confirm.action_confirmed.connect(_on_delete_confirm_action_confirmed)
	_box_menu.add_item(NewsDeleteConfirm.TITLES[NewsDeleteConfirm.Action.DELETE_RESOURCE], BoxAction.DELETE_RESOURCE)
	_box_menu.add_item(NewsDeleteConfirm.TITLES[NewsDeleteConfirm.Action.REMOVE_FROM_TREE], BoxAction.REMOVE_FROM_TREE)
	_box_menu.id_pressed.connect(_on_box_menu_id_pressed)
	_details_panel.field_changed.connect(_on_details_panel_field_changed)
	_details_panel.requirement_added.connect(_on_details_panel_requirement_added)
	_details_panel.requirement_removed.connect(_on_details_panel_requirement_removed)
	_details_panel.same_year_added.connect(_on_details_panel_same_year_added)
	_details_panel.same_year_removed.connect(_on_details_panel_same_year_removed)
	_details_panel.create_pressed.connect(create_draft)
	_details_panel.cancel_pressed.connect(cancel_draft)
	_fill_fixed_filters()
	_fill_subject_filter()
	_kind_filter.item_selected.connect(_on_kind_filter_item_selected)
	_subject_filter.item_selected.connect(_on_subject_filter_item_selected)
	_mood_filter.item_selected.connect(_on_mood_filter_item_selected)
	_move_filter.item_selected.connect(_on_move_filter_item_selected)
	_include_any_check.toggled.connect(_on_include_any_check_toggled)
	_show_all_button.pressed.connect(show_all_matches)
	_show_problems()
	_show_status()


## Reads the books in src/data/news/, the chain names and the companies,
## industries and traders for the dropdowns, and runs the Problems check. What
## the tab does each time it is opened. Unsaved changes are kept: the books
## and names are then left as they are, and only the check runs again.
func reload_from_project() -> void:
	if has_unsaved_changes():
		_problems = check_problems.call()
		_refresh_lists()
		_show_problems()
		_show_status()
		return
	var retired: Array[StringName] = ContentLibrary.read_retired_news_ids(retired_ids_path)
	var editor: NewsBookEditor = NewsBookEditor.new(NewsBookEditor.load_books(news_dir), retired)
	var problems: Array[String] = check_problems.call()
	show_content(editor, NewsChainNames.read(chain_names_path), problems, NewsFieldChoices.library_from_files())


## Shows the books `editor` holds, with these chain names and problems.
## `choice_library` supplies the companies, industries and traders the
## dropdowns offer. Shows the first chain, if there is one.
func show_content(
	editor: NewsBookEditor,
	chain_names: NewsChainNames,
	problems: Array[String],
	choice_library: ContentLibrary,
) -> void:
	_book_editor = editor
	_chain_names = chain_names
	_names_changed = false
	_problems = problems
	_choice_library = choice_library
	_fill_subject_filter()
	_draft = null
	_selected_id = &""
	_message = ""
	_history.clear()
	_graph = _book_editor.graph()
	_name_problems = _chain_names.follow(_graph)
	_refresh_lists()
	_show_problems()
	_show_status()
	_details_panel.clear()
	_show_ids([] as Array[StringName], false)
	if not _chains.is_empty():
		choose_chain(0)


# ----------------------------------------------------------------- viewing


## Shows chain number `index` of the chain list on the chart.
func choose_chain(index: int) -> void:
	if index < 0 or index >= _chains.size():
		return
	_chain_list.select(index)
	var members: Array[StringName] = []
	members.assign(_chains[index])
	_chain_name_edit.text = _chain_names.name_for(_graph, members)
	_show_ids(members, true)


## Shows the chain `id` is in (just its own box if it has no arrows) and
## selects its box.
func choose_item(id: StringName) -> void:
	if not _graph.has(id):
		return
	_show_ids(_graph.chain_of(id), true)
	_select_chain_in_list(id)
	_select_box(id)
	_focus_id = id


## Puts the box of `id` on the chart beside what is already there, at
## `at_offset` in the chart's own coordinates. What dropping an item from the
## list onto the chart does.
func add_to_chart(id: StringName, at_offset: Vector2) -> void:
	if not _graph.has(id):
		return
	_focus_id = id
	if _shown.has(id):
		box_for(id).position_offset = at_offset
		_bring_focus_into_view()
	else:
		var ids: Array[StringName] = _shown.duplicate()
		ids.append(id)
		_show_ids(ids, false, {id: at_offset} as Dictionary[StringName, Vector2])
	_select_box(id)


## Lays every box out again, top to bottom (`NewsLayout`), whatever is
## selected. What the **Arrange** button does. (GraphEdit's own arrange button,
## which lays out left to right and only the selected boxes, is hidden in the
## scene.)
func arrange() -> void:
	_shrink_boxes()
	var sizes: Dictionary[StringName, Vector2] = {}
	for box: NewsItemBox in boxes():
		sizes[box.item_id] = box.size
	var places: Dictionary[StringName, Vector2] = NewsLayout.positions(_graph, _shown, sizes)
	for box: NewsItemBox in boxes():
		box.position_offset = places.get(box.item_id, box.position_offset)
	_bring_focus_into_view()


## Narrows the news item list to items whose id or words contain `text`.
func search(text: String) -> void:
	_search_box.text = text
	_fill_news_item_list()


## Narrows the chain list and the news item list to what `filter` asks for
## (§7.1), and sets the Filter strip to show it. What the strip's controls do;
## the tests call it directly.
func set_filter(filter: NewsFilter) -> void:
	_filter = filter
	_select_option_by_metadata(_kind_filter, filter.kind)
	_select_option_by_metadata(_subject_filter, _subject_key(filter.subject, filter.subject_is_industry))
	_select_option_by_metadata(_mood_filter, filter.mood)
	_select_option_by_metadata(_move_filter, filter.move)
	_include_any_check.set_pressed_no_signal(filter.include_any)
	_refresh_lists()


## Puts every item the news item list shows (the filter and the search both
## applied) on the chart, with the arrows between them, and arranges them.
## What **Show all on chart** does.
func show_all_matches() -> void:
	var ids: Array[StringName] = _listed_item_ids()
	_show_ids(ids, true)
	if not _selected_id.is_empty():
		_select_box(_selected_id)
	_set_message("Showing %d news items." % ids.size())


# ----------------------------------------------------------------- editing


## Opens the details panel on a new, empty item of `kind`. It is made when
## **Create** is clicked (`create_draft`). Its box goes at `place` (chart
## coordinates) when one is given, as for a right-click; otherwise where it
## covers nothing.
func start_new_item(kind: NewsKind.Value, place: Variant = null) -> void:
	_deselect_boxes()
	_selected_id = &""
	_draft = NewsKind.make(kind)
	_draft_has_place = place is Vector2
	if _draft_has_place:
		_draft_place = place
	_show_details()


## Adds the draft to the book it belongs in, with a new id, and shows its box.
func create_draft() -> void:
	if _draft == null:
		return
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var refusal: String = _book_editor.add(_draft, news_dir)
	if not refusal.is_empty():
		_set_message(refusal)
		return
	var id: StringName = _draft.get("id")
	_draft = null
	_after_edit(before)
	var ids: Array[StringName] = _shown.duplicate()
	ids.append(id)
	var places: Dictionary[StringName, Vector2] = {}
	if _draft_has_place:
		places[id] = _draft_place
	_draft_has_place = false
	_show_ids(ids, false, places)
	_select_box(id)
	_record("Create news item %s" % id, state_before)
	_set_message("Created %s." % id)


## Drops the draft without making it.
func cancel_draft() -> void:
	_draft = null
	_show_details()


## Draws an arrow from `from_id` to `to_id`: `to_id` then requires `from_id`.
## Refused, with the reason in the status line, if it would make a loop. An end
## that is not on the chart yet (picked in the details panel's requires list)
## is put on it, and the boxes arranged, so the new arrow can be seen.
func link(from_id: StringName, to_id: StringName) -> void:
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var refusal: String = _book_editor.link(from_id, to_id)
	_after_link(refusal, from_id, to_id, before, state_before, "Draw arrow %s to %s")


## Draws a same-year arrow from `leader_id` to `follower_id`: the follower then
## requires the leader in the same year (D244). Refused, with the reason in the
## status line, for kinds that cannot and for a loop.
func link_same_year(leader_id: StringName, follower_id: StringName) -> void:
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var refusal: String = _book_editor.link_same_year(leader_id, follower_id)
	_after_link(refusal, leader_id, follower_id, before, state_before, "Draw same-year arrow %s to %s")


## Removes the same-year arrow from `leader_id` to `follower_id`.
func unlink_same_year(leader_id: StringName, follower_id: StringName) -> void:
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var refusal: String = _book_editor.unlink_same_year(leader_id, follower_id)
	if not refusal.is_empty():
		_set_message(refusal)
		return
	_after_edit(before)
	_record("Remove same-year arrow %s to %s" % [leader_id, follower_id], state_before)
	_set_message("")


## Removes the arrow from `from_id` to `to_id`. Every other arrow stays.
func unlink(from_id: StringName, to_id: StringName) -> void:
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var refusal: String = _book_editor.unlink(from_id, to_id)
	if not refusal.is_empty():
		_set_message(refusal)
		return
	_after_edit(before)
	_record("Remove arrow %s to %s" % [from_id, to_id], state_before)
	_set_message("")


## **Delete resource**: deletes the item `id` from its book, with its arrows,
## and retires its id (never given out again). Always asks first.
func delete_item(id: StringName) -> void:
	if not _graph.has(id):
		return
	_delete_confirm.ask(id, _linked(id), NewsDeleteConfirm.Action.DELETE_RESOURCE)


## **Remove from tree**: cuts every arrow to and from `id` and takes its box off
## the chart. The item stays in its book. Asks first only when it has arrows.
func remove_from_tree(id: StringName) -> void:
	if not _graph.has(id):
		return
	var linked: Array[StringName] = _linked(id)
	if linked.is_empty():
		_remove_from_tree_now(id)
		return
	_delete_confirm.ask(id, linked, NewsDeleteConfirm.Action.REMOVE_FROM_TREE)


## Opens the box menu for `id` at `screen_position`, selecting its box. What a
## right-click on a box does.
func open_box_menu(id: StringName, screen_position: Vector2) -> void:
	if not _graph.has(id):
		return
	_draft = null
	_selected_id = id
	_select_box(id)
	_show_details()
	_box_menu.set_meta(&"id", id)
	_box_menu.position = Vector2i(screen_position)
	_box_menu.reset_size()
	_box_menu.popup()


## Takes back the last edit, from the tab's own history. True when there was
## one. Used outside the editor; inside it, Godot's own Ctrl+Z does this.
func undo() -> bool:
	var state: Dictionary = _history.undo()
	if state.is_empty():
		return false
	apply_snapshot(state)
	return true


## Makes the last undone edit again. True when there was one.
func redo() -> bool:
	var state: Dictionary = _history.redo()
	if state.is_empty():
		return false
	apply_snapshot(state)
	return true


## Puts the books, the chain names and the chart back as `state` (from
## `_snapshot`) recorded them. What undo and redo call, in the editor through
## Godot's own history. Boxes still on the chart keep their places; a box put
## back, such as a deleted item's, goes where it was.
func apply_snapshot(state: Dictionary) -> void:
	_book_editor.restore(state[&"books"])
	var names: Dictionary[StringName, String] = {}
	names.assign(state[&"names"])
	if names != _chain_names.names:
		_chain_names.names = names
		_names_changed = true
	_draft = null
	_graph = _book_editor.graph()
	_name_problems = []
	_refresh_lists()
	var shown: Array[StringName] = []
	for id: StringName in state[&"shown"]:
		if _graph.has(id):
			shown.append(id)
	var places: Dictionary[StringName, Vector2] = {}
	places.assign(state[&"places"])
	_selected_id = state[&"selected"]
	_show_ids(shown, false, places)
	if not _selected_id.is_empty():
		_select_chain_in_list(_selected_id)
		_select_box(_selected_id)
	_show_details()
	_show_problems()
	_set_message("")


## Sets one field of the selected item, or of the draft. A company dropdown's
## "Any Energy company" sets the industry beside it instead, and clears the
## company (`NewsFieldChoices.fields_to_set`, D243); both are one edit.
func set_field(field: StringName, value: Variant) -> void:
	var line: Resource = edited_item()
	if line == null:
		return
	var changes: Dictionary[StringName, Variant] = NewsFieldChoices.fields_to_set(line, field, value)
	if _draft != null:
		for each: StringName in changes:
			_draft.set(each, changes[each])
		if not value is String:
			_show_details()
		return
	var state_before: Dictionary = _snapshot()
	for each: StringName in changes:
		var refusal: String = _book_editor.set_field(_selected_id, each, changes[each])
		if not refusal.is_empty():
			_set_message(refusal)
			return
	var action: String = "Change %s of %s" % [field, _selected_id]
	if value is String or value is StringName:
		# Typing: one undo takes back the whole of what was typed in a box.
		_record(action, state_before, "%s:%s" % [_selected_id, field])
	else:
		_record(action, state_before)
	if value is String:
		# Typing: refresh the box's words only, so the text box keeps focus.
		var box: NewsItemBox = box_for(_selected_id)
		if box != null:
			box.show_item(_graph.line(_selected_id))
		_show_status()
		return
	_after_edit(_graph)


## Names the chain chosen in the chain list. An empty name gives it back its
## automatic one, its root's id.
func rename_chain(new_name: String) -> void:
	var index: int = _chosen_chain_index()
	if index < 0:
		_set_message("Choose a chain in the list first.")
		return
	var members: Array[StringName] = []
	members.assign(_chains[index])
	var state_before: Dictionary = _snapshot()
	_chain_names.rename(_graph, members, new_name)
	_names_changed = true
	_record("Rename chain to %s" % new_name, state_before)
	_fill_chain_list()
	_chain_list.select(index)
	_chain_name_edit.text = _chain_names.name_for(_graph, members)
	_set_message("")


## Saves every changed book and the chain names, then runs the Problems check
## again. Returns what could not be saved.
func save() -> Array[String]:
	var saved: PackedStringArray = PackedStringArray(_book_editor.changed_paths())
	var failures: Array[String] = _book_editor.save_changed()
	if _names_changed:
		var result: Error = _chain_names.write(chain_names_path)
		if result == OK:
			_names_changed = false
			saved.append(chain_names_path)
		else:
			failures.append("Could not save %s (error %d)." % [chain_names_path, result])
	if _book_editor.retired_ids_changed():
		var refusal: String = _book_editor.save_retired_ids(retired_ids_path)
		if refusal.is_empty():
			saved.append(retired_ids_path)
		else:
			failures.append(refusal)
	books_saved.emit(saved)
	_problems = check_problems.call()
	_show_problems()
	if failures.is_empty():
		_set_message("Saved.")
	else:
		_set_message(" ".join(failures))
	return failures


## Writes the content coverage page again (decisions.md D348) and says how it
## went in the status line. It reads the books as saved, so with unsaved
## changes it says they are not in it. Opens the page the first time only.
func update_coverage_report() -> void:
	var result: Dictionary = update_report.call()
	var message: String = result[&"message"]
	if result[&"ok"] == true:
		if has_unsaved_changes():
			message += " Unsaved changes are not in it: Save, then update again."
		elif _report_opened:
			message += " Refresh the report page to see it."
		if not _report_opened:
			_report_opened = true
			open_report.call()
	_set_message(message)


## Moves the lines written from a phone out of the inbox book into the books
## they belong in (decisions.md D356), as one edit that Undo takes back. Like
## every edit, nothing is written until Save.
func file_away_inbox() -> void:
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var moved: Array[StringName] = _book_editor.file_away_inbox(news_dir)
	if moved.is_empty():
		_set_message("Nothing to file away: %s is empty." % NewsBookRouter.INBOX_BOOK)
		return
	_after_edit(before)
	_record("File away %d inbox lines" % moved.size(), state_before)
	_set_message("Filed away %d line(s) from %s. Save to keep it." % [moved.size(), NewsBookRouter.INBOX_BOOK])


func has_unsaved_changes() -> bool:
	return _names_changed or _book_editor.retired_ids_changed() or not _book_editor.changed_paths().is_empty()


# ------------------------------------------------------- read by the tests


## The boxes on the chart.
func boxes() -> Array[NewsItemBox]:
	var found: Array[NewsItemBox] = []
	for child: Node in _chart.get_children():
		if child is NewsItemBox and not child.is_queued_for_deletion():
			found.append(child)
	return found


func box_for(id: StringName) -> NewsItemBox:
	for box: NewsItemBox in boxes():
		if box.item_id == id:
			return box
	return null


## The earlier-year arrows on the chart, each `[from id, to id]`: "to requires
## from".
func arrows() -> Array[PackedStringArray]:
	return _arrows_on(NewsItemBox.LINK_SLOT)


## The same-year arrows on the chart, each `[leader id, follower id]`.
func same_year_arrows() -> Array[PackedStringArray]:
	return _arrows_on(NewsItemBox.SAME_YEAR_PORT)


func _arrows_on(port: int) -> Array[PackedStringArray]:
	var found: Array[PackedStringArray] = []
	for connection: Dictionary in _chart.get_connection_list():
		if connection["from_port"] != port:
			continue
		var from_id: StringName = _id_of_box(connection["from_node"])
		var to_id: StringName = _id_of_box(connection["to_node"])
		found.append(PackedStringArray([String(from_id), String(to_id)]))
	found.sort()
	return found


## The chain list's entries, in order.
func chain_labels() -> PackedStringArray:
	return _item_texts(_chain_list)


## The news item list's entries, in order.
func news_item_labels() -> PackedStringArray:
	return _item_texts(_news_item_list)


func problems_text() -> String:
	return _problems_label.text


func status_text() -> String:
	return _status_label.text


## The item being edited: the draft, or the selected item.
func edited_item() -> Resource:
	if _draft != null:
		return _draft
	return _graph.line(_selected_id)


# ----------------------------------------------------------------- private


## Takes `id` out of its tree without asking. What the question's Remove does.
func _remove_from_tree_now(id: StringName) -> void:
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var refusal: String = _book_editor.detach(id)
	if not refusal.is_empty():
		_set_message(refusal)
		return
	_shown.erase(id)
	if _selected_id == id:
		_selected_id = &""
		_details_panel.clear()
	_after_edit(before)
	_record("Remove %s from tree" % id, state_before)
	_set_message("Removed %s from the tree." % id)


## The items the arrows of either kind of `id` join it to.
func _linked(id: StringName) -> Array[StringName]:
	return _graph.linked_to(id)


## What `link` and `link_same_year` do once the books have been asked: the
## refusal in the status line, or the edit shown and recorded. An end not on
## the chart yet (picked in the details panel) is put on it, and the boxes
## arranged, so the new arrow can be seen.
func _after_link(
	refusal: String,
	from_id: StringName,
	to_id: StringName,
	before: NewsGraph,
	state_before: Dictionary,
	action: String,
) -> void:
	if not refusal.is_empty():
		_set_message(refusal)
		return
	_after_edit(before)
	var ids: Array[StringName] = _shown.duplicate()
	for id: StringName in [from_id, to_id]:
		if not ids.has(id):
			ids.append(id)
			# Put on the chart from off it: brought into view once arranged.
			_focus_id = id
	if ids.size() > _shown.size():
		_show_ids(ids, true)
		if not _selected_id.is_empty():
			_select_box(_selected_id)
	_record(action % [from_id, to_id], state_before)
	_set_message("")


## Deletes `id` without asking. What the question's Delete does.
func _delete_now(id: StringName) -> void:
	var before: NewsGraph = _graph
	var state_before: Dictionary = _snapshot()
	var refusal: String = _book_editor.delete(id)
	if not refusal.is_empty():
		_set_message(refusal)
		return
	if _selected_id == id:
		_selected_id = &""
	_after_edit(before)
	_record("Delete news item %s" % id, state_before)
	_set_message("Deleted %s." % id)


## Everything an edit can change, for undo: the books
## (`NewsBookEditor.snapshot`), the chain names, and which boxes are on the
## chart, where, and which is selected.
func _snapshot() -> Dictionary:
	var places: Dictionary[StringName, Vector2] = {}
	for box: NewsItemBox in boxes():
		# A box not yet given its place has none worth keeping; put back, it
		# is placed where it covers nothing, as when it was first shown.
		if not _waiting_for_a_place.has(box.item_id):
			places[box.item_id] = box.position_offset
	return {
		&"books": _book_editor.snapshot(),
		&"names": _chain_names.names.duplicate(),
		&"shown": _shown.duplicate(),
		&"places": places,
		&"selected": _selected_id,
	}


## Records an edit just made, from `state_before` to now. Edits with the same
## `merge_key`, one after another, are undone as one.
func _record(action: String, state_before: Dictionary, merge_key: String = "") -> void:
	var state_after: Dictionary = _snapshot()
	if record_edit.is_valid():
		record_edit.call(action, state_before, state_after, merge_key)
	else:
		_history.record(action, state_before, state_after, merge_key)


## After any change to the books: rebuild the graph, move chain names to
## follow their chains, and redraw everything without losing the view.
func _after_edit(before: NewsGraph) -> void:
	_graph = _book_editor.graph()
	var names_before: Dictionary[StringName, String] = _chain_names.names.duplicate()
	_name_problems = _chain_names.follow(_graph, before)
	if _chain_names.names != names_before:
		_names_changed = true
	_refresh_lists()
	var still_there: Array[StringName] = []
	for id: StringName in _shown:
		if _graph.has(id):
			still_there.append(id)
	_show_ids(still_there, false)
	if not _selected_id.is_empty():
		_select_chain_in_list(_selected_id)
		_select_box(_selected_id)
	_show_problems()
	_show_status()


## Puts these boxes on the chart and the arrows between them. With
## `arrange_after`, everything is laid out afresh. Otherwise boxes already on
## the chart keep their place, a box in `new_places` goes there, and any other
## new box goes where it covers nothing (`NewsLayout.free_spot`).
func _show_ids(
	ids: Array[StringName],
	arrange_after: bool,
	new_places: Dictionary[StringName, Vector2] = {},
) -> void:
	var places: Dictionary[StringName, Vector2] = new_places.duplicate()
	for box: NewsItemBox in boxes():
		places[box.item_id] = box.position_offset
	_chart.clear_connections()
	for box: NewsItemBox in boxes():
		_chart.remove_child(box)
		box.queue_free()
	_shown = ids.duplicate()
	for id: StringName in _shown:
		var box: NewsItemBox = BOX_SCENE.instantiate() as NewsItemBox
		box.name = _box_name(id)
		_chart.add_child(box)
		box.show_item(_graph.line(id))
		box.position_offset = places.get(id, Vector2.ZERO)
		box.menu_requested.connect(open_box_menu)
		if not places.has(id):
			_waiting_for_a_place.append(id)
	for id: StringName in _shown:
		for required: StringName in _graph.requires_of(id):
			if _shown.has(required):
				_chart.connect_node(_box_name(required), NewsItemBox.LINK_SLOT, _box_name(id), NewsItemBox.LINK_SLOT)
		for leader: StringName in _graph.same_year_of(id):
			if _shown.has(leader):
				_chart.connect_node(_box_name(leader), NewsItemBox.SAME_YEAR_PORT, _box_name(id), NewsItemBox.SAME_YEAR_PORT)
	if not _shown.has(_selected_id):
		_selected_id = &""
		if _draft == null:
			_details_panel.clear()
	# The boxes only know their size once the containers have sorted them,
	# which happens later this frame.
	if arrange_after:
		_waiting_for_a_place.clear()
		arrange.call_deferred()
	else:
		_settle_boxes.call_deferred()


## Once the boxes know their sizes: shrinks them, then puts each new box that
## has no place yet where it covers nothing.
func _settle_boxes() -> void:
	_shrink_boxes()
	var taken: Array[Rect2] = []
	for box: NewsItemBox in boxes():
		if not _waiting_for_a_place.has(box.item_id):
			taken.append(Rect2(box.position_offset, box.size))
	for box: NewsItemBox in boxes():
		if _waiting_for_a_place.has(box.item_id):
			box.position_offset = NewsLayout.free_spot(taken)
			taken.append(Rect2(box.position_offset, box.size))
			if _focus_id.is_empty():
				# A box put beside the rest, such as a requirement picked from
				# off the chart: it may be past the edge of the view.
				_focus_id = box.item_id
	_waiting_for_a_place.clear()
	_bring_focus_into_view()


## True when the whole of `id`'s box is inside the visible part of the chart.
func is_in_view(id: StringName) -> bool:
	var box: NewsItemBox = box_for(id)
	if box == null:
		return false
	return Rect2(Vector2.ZERO, _chart.size).encloses(_view_rect_of(box))


## Scrolls the chart so `id`'s box is in the middle of the view, unless the
## whole of it is in view already. The zoom is left as it is.
func bring_into_view(id: StringName) -> void:
	var box: NewsItemBox = box_for(id)
	if box == null or is_in_view(id):
		return
	var middle: Vector2 = (box.position_offset + box.size / 2.0) * _chart.zoom
	_chart.scroll_offset = middle - _chart.size / 2.0


## Brings the box waiting for it into view, once, now its place is known: on
## the next frame, when the boxes have shrunk to their contents and the panels
## beside the chart have their widths, so the sizes measured are the real ones.
func _bring_focus_into_view() -> void:
	if _focus_id.is_empty():
		return
	if is_inside_tree():
		get_tree().process_frame.connect(bring_into_view.bind(_focus_id), CONNECT_ONE_SHOT)
	_focus_id = &""


## Where a box is drawn, in the chart's own visible pixels.
func _view_rect_of(box: NewsItemBox) -> Rect2:
	return Rect2(box.position_offset * _chart.zoom - _chart.scroll_offset, box.size * _chart.zoom)


## Shrinks each box to what its contents need. Its labels wrap, and before the
## first layout they wrap at almost no width, one word per line; the box grows
## to fit that and, being a container, never shrinks back by itself.
func _shrink_boxes() -> void:
	for box: NewsItemBox in boxes():
		box.reset_size()


func _select_box(id: StringName) -> void:
	_deselect_boxes()
	var box: NewsItemBox = box_for(id)
	if box != null:
		box.selected = true


func _deselect_boxes() -> void:
	for box: NewsItemBox in boxes():
		box.selected = false


## Fills the details panel from the draft or the selected item.
func _show_details() -> void:
	var line: Resource = edited_item()
	if line == null:
		_details_panel.clear()
		return
	var choices: Dictionary[StringName, Array] = {}
	for property: Dictionary in NewsItemSummary.stored_properties(line):
		var field: StringName = property["name"]
		if NewsFieldChoices.has_choices(line, field):
			choices[field] = NewsFieldChoices.choices_for(line, field, _choice_library, true)
	choices[NewsFieldChoices.CONDITIONS_FIELD] = NewsFieldChoices.condition_target_choices(_choice_library)
	var options: Array[StringName] = []
	var same_year_options: Array[StringName] = []
	if _draft == null:
		options = NewsFieldChoices.requires_choices(line, _graph)
		same_year_options = NewsFieldChoices.same_year_choices(line, _graph)
	_details_panel.show_item(line, choices, options, _draft != null, same_year_options)


## A box's node name: the id, made safe for a node name. Ids are snake case,
## so this changes nothing for any the tool writes.
func _box_name(id: StringName) -> StringName:
	return StringName(String(id).validate_node_name())


func _id_of_box(node_name: StringName) -> StringName:
	var box: NewsItemBox = _chart.get_node_or_null(NodePath(String(node_name))) as NewsItemBox
	if box == null:
		return &""
	return box.item_id


## Fills both lists. `_chains` holds only the chains the filter lets through,
## in the chain list's order, so an index means the same in both.
func _refresh_lists() -> void:
	_chains = []
	for chain: Array in _graph.chains():
		var members: Array[StringName] = []
		members.assign(chain)
		if _filter.matches_any(_graph, members):
			_chains.append(chain)
	_fill_chain_list()
	_fill_news_item_list()


## The ids the news item list shows: the filter and the search text both
## applied, in id order.
func _listed_item_ids() -> Array[StringName]:
	var wanted: String = _search_box.text.strip_edges().to_lower()
	var found: Array[StringName] = []
	for id: StringName in _filter.matching_ids(_graph, _graph.ids()):
		if wanted.is_empty() or NewsItemSummary.search_text(_graph.line(id)).contains(wanted):
			found.append(id)
	return found


## The Kind, Mood and Move dropdowns, which list the same things always. Each
## entry's metadata is the value it stands for.
func _fill_fixed_filters() -> void:
	_kind_filter.clear()
	_add_option(_kind_filter, "All kinds", NewsFilter.ALL_KINDS)
	for kind: NewsKind.Value in NewsKind.ALL:
		_add_option(_kind_filter, NewsKind.display_name(kind), kind)
	_mood_filter.clear()
	_add_option(_mood_filter, "Any mood", NewsBands.Mood.ANY)
	_add_option(_mood_filter, "Bull", NewsBands.Mood.BULL)
	_add_option(_mood_filter, "Bear", NewsBands.Mood.BEAR)
	_move_filter.clear()
	_add_option(_move_filter, "Any move", NewsBands.Move.ANY)
	for move: NewsBands.Move in NewsBands.Move.values():
		if move != NewsBands.Move.ANY:
			_add_option(_move_filter, String(NewsBands.Move.keys()[move]).capitalize(), move)


## The Subject dropdown: every industry, then every company, from the files.
## Each entry's metadata is `_subject_key` of its id. The choice already made
## is kept if its subject is still there.
func _fill_subject_filter() -> void:
	if _subject_filter == null:
		return
	_subject_filter.clear()
	_add_option(_subject_filter, "All subjects", _subject_key(&"", false))
	for industry: IndustryDefinition in _choice_library.industries:
		_add_option(_subject_filter, "Industry: %s" % _display(industry.display_name, industry.id), _subject_key(industry.id, true))
	for company: CompanyProfile in _choice_library.companies:
		_add_option(_subject_filter, "Company: %s" % _display(company.display_name, company.id), _subject_key(company.id, false))
	if not _select_option_by_metadata(_subject_filter, _subject_key(_filter.subject, _filter.subject_is_industry)):
		_filter.subject = &""
		_subject_filter.select(0)


## The industry of company `id` in the dropdowns' library, or empty.
func _industry_of_company(id: StringName) -> StringName:
	for company: CompanyProfile in _choice_library.companies:
		if company.id == id:
			return company.industry
	return &""


## What a Subject entry stands for, as one string: `industry:energy`,
## `company:boobtube`, or empty for all subjects.
static func _subject_key(id: StringName, is_industry: bool) -> String:
	if id.is_empty():
		return ""
	if is_industry:
		return "industry:%s" % id
	return "company:%s" % id


static func _display(display_name: String, id: StringName) -> String:
	if display_name.is_empty():
		return String(id)
	return "%s (%s)" % [display_name, id]


static func _add_option(button: OptionButton, label: String, value: Variant) -> void:
	button.add_item(label)
	button.set_item_metadata(button.item_count - 1, value)


## Selects the entry whose metadata is `value`. False when there is none.
static func _select_option_by_metadata(button: OptionButton, value: Variant) -> bool:
	for index: int in button.item_count:
		if button.get_item_metadata(index) == value:
			button.select(index)
			return true
	return false


## Reads the Filter strip into `_filter` and fills the lists again.
func _apply_filter_controls() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.kind = _kind_filter.get_selected_metadata()
	var key: String = _subject_filter.get_selected_metadata()
	if not key.is_empty():
		var parts: PackedStringArray = key.split(":", true, 1)
		filter.subject_is_industry = parts[0] == "industry"
		filter.subject = StringName(parts[1])
		filter.company_industry = _industry_of_company(filter.subject)
	filter.mood = _mood_filter.get_selected_metadata()
	filter.move = _move_filter.get_selected_metadata()
	filter.include_any = _include_any_check.button_pressed
	_filter = filter
	_refresh_lists()


func _fill_chain_list() -> void:
	_chain_list.clear()
	for chain: Array in _chains:
		var members: Array[StringName] = []
		members.assign(chain)
		var index: int = _chain_list.add_item(_chain_names.name_for(_graph, members))
		_chain_list.set_item_tooltip(index, "%d news items" % members.size())


func _fill_news_item_list() -> void:
	_news_item_list.clear()
	for id: StringName in _listed_item_ids():
		var index: int = _news_item_list.add_item(String(id))
		_news_item_list.set_item_metadata(index, id)
		_news_item_list.set_item_tooltip(index, NewsItemSummary.first_words(_graph.line(id)))


## Selects, without redrawing, the chain `id` is in, if it is in one.
func _select_chain_in_list(id: StringName) -> void:
	_chain_list.deselect_all()
	for index: int in _chains.size():
		if _chains[index].has(id):
			_chain_list.select(index)
			var members: Array[StringName] = []
			members.assign(_chains[index])
			_chain_name_edit.text = _chain_names.name_for(_graph, members)
			return


func _chosen_chain_index() -> int:
	var chosen: PackedInt32Array = _chain_list.get_selected_items()
	if chosen.is_empty():
		return -1
	return chosen[0]


func _show_problems() -> void:
	var all: Array[String] = _problems.duplicate()
	all.append_array(_name_problems)
	if all.is_empty():
		_problems_label.text = NO_PROBLEMS
		return
	_problems_label.text = "Problems (%d):\n%s" % [all.size(), "\n".join(all)]


func _set_message(message: String) -> void:
	_message = message
	_show_status()


## The status line: the last message, then what is not saved yet.
func _show_status() -> void:
	var parts: PackedStringArray = []
	if not _message.is_empty():
		parts.append(_message)
	var unsaved: PackedStringArray = []
	for path: String in _book_editor.changed_paths():
		unsaved.append(path.get_file())
	if _names_changed:
		unsaved.append(chain_names_path.get_file())
	if _book_editor.retired_ids_changed():
		unsaved.append(retired_ids_path.get_file())
	if not unsaved.is_empty():
		parts.append("Unsaved: %s" % ", ".join(unsaved))
	_status_label.text = "   ".join(parts)


func _item_texts(list: ItemList) -> PackedStringArray:
	var texts: PackedStringArray = []
	for index: int in list.item_count:
		texts.append(list.get_item_text(index))
	return texts


func _news_item_drag_data(at_position: Vector2) -> Variant:
	var index: int = _news_item_list.get_item_at_position(at_position, true)
	if index < 0:
		return null
	var id: StringName = _news_item_list.get_item_metadata(index)
	_dragged_from_list = true
	var preview: Label = Label.new()
	preview.text = String(id)
	_news_item_list.set_drag_preview(preview)
	return {DRAG_KEY: id}


func _can_drop_on_chart(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has(DRAG_KEY)


func _drop_on_chart(at_position: Vector2, data: Variant) -> void:
	var id: StringName = (data as Dictionary)[DRAG_KEY]
	add_to_chart(id, (at_position + _chart.scroll_offset) / _chart.zoom)


func _on_new_item_menu_id_pressed(id: int) -> void:
	start_new_item(id as NewsKind.Value)


func _on_rename_button_pressed() -> void:
	rename_chain(_chain_name_edit.text)


func _on_save_button_pressed() -> void:
	save()


func _on_chain_list_item_selected(index: int) -> void:
	choose_chain(index)


func _on_search_box_text_changed(_new_text: String) -> void:
	_fill_news_item_list()


func _on_kind_filter_item_selected(_index: int) -> void:
	_apply_filter_controls()


func _on_subject_filter_item_selected(_index: int) -> void:
	_apply_filter_controls()


func _on_mood_filter_item_selected(_index: int) -> void:
	_apply_filter_controls()


func _on_move_filter_item_selected(_index: int) -> void:
	_apply_filter_controls()


func _on_include_any_check_toggled(_on: bool) -> void:
	_apply_filter_controls()


## A click on the list: on the press, forget any earlier drag; on the
## release, open the item under the mouse, unless the press became a drag.
func _on_news_item_list_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed:
		_dragged_from_list = false
		return
	if _dragged_from_list:
		return
	var index: int = _news_item_list.get_item_at_position(click.position, true)
	if index >= 0:
		choose_item(_news_item_list.get_item_metadata(index))


func _on_news_item_list_item_activated(index: int) -> void:
	choose_item(_news_item_list.get_item_metadata(index))


## A right-click on empty chart: offer the new items, to be made there.
func _on_chart_popup_request(at_position: Vector2) -> void:
	_create_menu.set_meta(&"place", (at_position + _chart.scroll_offset) / _chart.zoom)
	_create_menu.position = Vector2i(_chart.get_screen_position() + at_position)
	_create_menu.reset_size()
	_create_menu.popup()


func _on_create_menu_id_pressed(id: int) -> void:
	start_new_item(id as NewsKind.Value, _create_menu.get_meta(&"place", Vector2.ZERO))


func _on_chart_node_selected(node: Node) -> void:
	var box: NewsItemBox = node as NewsItemBox
	if box == null or not _graph.has(box.item_id):
		return
	_draft = null
	_selected_id = box.item_id
	_show_details()


func _on_chart_arrow_drawn(from_box: StringName, to_box: StringName) -> void:
	link(_id_of_box(from_box), _id_of_box(to_box))


func _on_chart_arrow_delete_requested(from_box: StringName, to_box: StringName) -> void:
	unlink(_id_of_box(from_box), _id_of_box(to_box))


func _on_chart_same_year_drawn(leader_box: StringName, follower_box: StringName) -> void:
	link_same_year(_id_of_box(leader_box), _id_of_box(follower_box))


func _on_chart_same_year_delete_requested(leader_box: StringName, follower_box: StringName) -> void:
	unlink_same_year(_id_of_box(leader_box), _id_of_box(follower_box))


func _on_details_panel_same_year_added(id: StringName) -> void:
	if not _selected_id.is_empty():
		link_same_year(id, _selected_id)


func _on_details_panel_same_year_removed(id: StringName) -> void:
	if not _selected_id.is_empty():
		unlink_same_year(id, _selected_id)


func _on_details_panel_field_changed(field: StringName, value: Variant) -> void:
	set_field(field, value)


## Delete with boxes selected: **Remove from tree**. One at a time, so the
## question, when there is one, is about a single item.
func _on_chart_boxes_delete_requested(box_names: Array[StringName]) -> void:
	if box_names.size() > 1:
		_set_message("Select one box to remove it from the tree.")
		return
	remove_from_tree(_id_of_box(box_names[0]))


func _on_box_menu_id_pressed(action: int) -> void:
	var id: StringName = _box_menu.get_meta(&"id", &"")
	if action == BoxAction.DELETE_RESOURCE:
		delete_item(id)
	else:
		remove_from_tree(id)


func _on_delete_confirm_action_confirmed(id: StringName, action: NewsDeleteConfirm.Action) -> void:
	if action == NewsDeleteConfirm.Action.DELETE_RESOURCE:
		_delete_now(id)
	else:
		_remove_from_tree_now(id)


func _on_details_panel_requirement_added(id: StringName) -> void:
	if not _selected_id.is_empty():
		link(id, _selected_id)


func _on_details_panel_requirement_removed(id: StringName) -> void:
	if not _selected_id.is_empty():
		unlink(id, _selected_id)

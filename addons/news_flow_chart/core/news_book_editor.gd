class_name NewsBookEditor
extends RefCounted
## Every change the News Flow Chart makes to the news: add an item, change a
## field, draw or remove an arrow, delete an item (docs/news-flow-chart.md §3).
## It works on `NewsBook` objects held in memory, keyed by the path each is
## saved to, and remembers which ones it changed so only those are saved.
##
## In the editor the books are the editor's own cached copies, so the
## Inspector and the chart always agree. In the tests they are copies saved
## under `user://`, never src/data/news/ - a headless save drops a file's `uid`
## line (docs/news-flow-chart.md §1.1).
##
## Every method that can be refused returns a message saying why, or "" when
## it did what was asked. Nothing is ever overwritten: an id already in use, or
## retired, is never given to a new item.
##
## **Undo** (Phase 4, decisions.md D230) works by snapshots: `snapshot` records
## every book's lists and every item's fields, and `restore` puts them back.
## The same item objects go back, never copies, so a deleted item that is
## restored is the one the editor's Inspector knew. Only `get` and `set` are
## used, which work on the editor's placeholder items (D224).


## The books, by path.
var books: Dictionary[String, NewsBook] = {}

## Ids of deleted items, which no item may have again. Deleting adds to it.
var retired_ids: Array[StringName] = []

var _changed: Dictionary[String, bool] = {}
var _retired_changed: bool = false


func _init(loaded_books: Dictionary[String, NewsBook], retired: Array[StringName] = []) -> void:
	books = loaded_books
	retired_ids = retired.duplicate()


## Loads every book in `news_dir`, keyed by its path.
static func load_books(news_dir: String) -> Dictionary[String, NewsBook]:
	var loaded: Dictionary[String, NewsBook] = {}
	var names: Array[String] = []
	names.assign(DirAccess.get_files_at(news_dir))
	names.sort()
	for file_name: String in names:
		if not file_name.ends_with(".tres"):
			continue
		var path: String = "%s/%s" % [news_dir, file_name]
		var book: NewsBook = load(path) as NewsBook
		if book != null:
			loaded[path] = book
	return loaded


## Every item in every book, as one `NewsContent`. Traders' own chatter is not
## in the books, so it is not here.
func content() -> NewsContent:
	var all: Array[NewsBook] = []
	all.assign(books.values())
	return NewsContent.build(all, [] as Array[NpcTraderDefinition])


## The graph of every item in the books.
func graph() -> NewsGraph:
	return NewsGraph.build(content())


## Every id taken: the items' and the retired ones.
func taken_ids() -> Array[StringName]:
	var taken: Array[StringName] = retired_ids.duplicate()
	for line: Resource in content().all_lines():
		taken.append(line.get("id"))
	return taken


## The item with this id, or null.
func find(id: StringName) -> Resource:
	for path: String in books:
		var line: Resource = _find_in(books[path], id)
		if line != null:
			return line
	return null


## The path of the book holding the item with this id, or "".
func book_path_of(id: StringName) -> String:
	for path: String in books:
		if _find_in(books[path], id) != null:
			return path
	return ""


## Gives `line` its id and puts it in the book it belongs in
## (`NewsBookRouter`). Its other fields are filled in already.
func add(line: Resource, news_dir: String) -> String:
	var kind: int = NewsKind.of(line)
	if kind < 0:
		return "That is not a news item."
	var path: String = NewsBookRouter.book_path_for(line, news_dir)
	if not books.has(path):
		return "There is no book %s to put it in." % path.get_file()
	line.set("id", NewsIdMaker.next_id(line, taken_ids()))
	# A copy, changed and set back, never the list itself: in the editor a book
	# with none of this kind yet hands back its script's default list, which is
	# read-only (decisions.md D227).
	var list: Array = books[path].get(NewsKind.list_name(kind)).duplicate()
	list.append(line)
	books[path].set(NewsKind.list_name(kind), list)
	_changed[path] = true
	return ""


## Moves every line in the inbox book (`NewsBookRouter.INBOX_BOOK`, lines
## written from a phone, decisions.md D356) into the book the router names for
## it, keeping its id. Returns the ids moved. A line whose book is missing
## stays. Nothing is saved until `save_changed`.
func file_away_inbox(news_dir: String) -> Array[StringName]:
	var moved: Array[StringName] = []
	var inbox_path: String = "%s/%s" % [news_dir, NewsBookRouter.INBOX_BOOK]
	if not books.has(inbox_path):
		return moved
	var inbox: NewsBook = books[inbox_path]
	for kind: NewsKind.Value in NewsKind.ALL:
		var list_name: StringName = NewsKind.list_name(kind)
		# Copies of the lists, changed and set back (D227); a copy keeps the
		# list's type.
		var remaining: Array = inbox.get(list_name).duplicate()
		remaining.clear()
		for line: Resource in inbox.get(list_name):
			var target: String = NewsBookRouter.book_path_for(line, news_dir)
			if target == inbox_path or not books.has(target):
				remaining.append(line)
				continue
			var list: Array = books[target].get(list_name).duplicate()
			list.append(line)
			books[target].set(list_name, list)
			_changed[target] = true
			moved.append(line.get("id"))
		if remaining.size() != (inbox.get(list_name) as Array).size():
			inbox.set(list_name, remaining)
			_changed[inbox_path] = true
	return moved


## Sets one field of an item. Its id never changes (§3.3).
func set_field(id: StringName, field: StringName, value: Variant) -> String:
	if field == &"id":
		return "An id is fixed once made."
	var line: Resource = find(id)
	if line == null:
		return "There is no news item %s." % id
	if not field in line:
		return "A %s has no field %s." % [NewsKind.display_name(NewsKind.of(line)), field]
	line.set(field, value)
	_changed[book_path_of(id)] = true
	return ""


## Draws an arrow from `from_id` to `to_id`: `to_id` then requires `from_id`.
func link(from_id: StringName, to_id: StringName) -> String:
	var to_line: Resource = find(to_id)
	if to_line == null or find(from_id) == null:
		return "Both ends of an arrow must be news items."
	var required: Array[StringName] = to_line.get("requires")
	if required.has(from_id):
		return "%s already requires %s." % [to_id, from_id]
	if graph().would_loop(from_id, to_id):
		return "%s already waits for %s, so this arrow would make a loop and neither could appear." % [from_id, to_id]
	var updated: Array[StringName] = required.duplicate()
	updated.append(from_id)
	to_line.set("requires", updated)
	_changed[book_path_of(to_id)] = true
	return ""


## Removes the arrow from `from_id` to `to_id`. Every other arrow stays.
func unlink(from_id: StringName, to_id: StringName) -> String:
	var to_line: Resource = find(to_id)
	if to_line == null:
		return "There is no news item %s." % to_id
	var required: Array[StringName] = to_line.get("requires")
	if not required.has(from_id):
		return "%s does not require %s." % [to_id, from_id]
	var updated: Array[StringName] = required.duplicate()
	updated.erase(from_id)
	to_line.set("requires", updated)
	_changed[book_path_of(to_id)] = true
	return ""


## Draws a same-year arrow from `leader_id` to `follower_id`: the follower then
## requires the leader in the same year (decisions.md D244). Refused for kinds
## that cannot (`SameYearRules.may_lead`) and for a loop.
func link_same_year(leader_id: StringName, follower_id: StringName) -> String:
	var follower: Resource = find(follower_id)
	var leader: Resource = find(leader_id)
	if follower == null or leader == null:
		return "Both ends of an arrow must be news items."
	if not SameYearRules.may_lead(leader, follower):
		return same_year_refusal(leader, follower)
	var leaders: Array[StringName] = SameYearRules.leaders_of(follower)
	if leaders.has(leader_id):
		return "%s already requires %s in the same year." % [follower_id, leader_id]
	if graph().would_loop(leader_id, follower_id):
		return "%s already waits for %s, so this arrow would make a loop and neither could appear." % [leader_id, follower_id]
	leaders.append(leader_id)
	follower.set(SameYearRules.FIELD, leaders)
	_changed[book_path_of(follower_id)] = true
	return ""


## Removes the same-year arrow from `leader_id` to `follower_id`.
func unlink_same_year(leader_id: StringName, follower_id: StringName) -> String:
	var follower: Resource = find(follower_id)
	if follower == null:
		return "There is no news item %s." % follower_id
	var leaders: Array[StringName] = SameYearRules.leaders_of(follower)
	if not leaders.has(leader_id):
		return "%s does not require %s in the same year." % [follower_id, leader_id]
	leaders.erase(leader_id)
	follower.set(SameYearRules.FIELD, leaders)
	_changed[book_path_of(follower_id)] = true
	return ""


## Why `leader` cannot be required in the same year by `follower`.
static func same_year_refusal(leader: Resource, follower: Resource) -> String:
	var leader_kind: String = NewsKind.display_name(NewsKind.of(leader))
	var follower_kind: String = NewsKind.display_name(NewsKind.of(follower))
	if not SameYearRules.can_follow(follower):
		return "%s cannot require anything in the same year: market news is drawn first in a year, and whispers after everything else." % follower_kind
	return "%s cannot require %s in the same year: market news is drawn first in a year, then headlines, then company news, then chatter, and whispers are in neither role." % [follower_kind, leader_kind.to_lower()]


## Removes every arrow to and from an item, taking it out of its chain. The
## item stays in its book with its id. Nothing is joined around it: with A to
## B to C, cutting B leaves C requiring neither (decisions.md D231). An id in
## its `requires` that is not a news item in the books, such as a trader's own
## chatter, is no arrow on the chart and stays.
func detach(id: StringName) -> String:
	if find(id) == null:
		return "There is no news item %s." % id
	var graph_now: NewsGraph = graph()
	for required: StringName in graph_now.requires_of(id):
		unlink(required, id)
	for follower: StringName in graph_now.followers_of(id):
		unlink(id, follower)
	for leader: StringName in graph_now.same_year_of(id):
		unlink_same_year(leader, id)
	for follower: StringName in graph_now.same_year_followers_of(id):
		unlink_same_year(id, follower)
	return ""


## Deletes an item, removes every arrow to and from it, and retires its id. The
## tool always asks first (D231); this does not.
func delete(id: StringName) -> String:
	var path: String = book_path_of(id)
	if path.is_empty():
		return "There is no news item %s." % id
	var line: Resource = find(id)
	var list: Array = books[path].get(NewsKind.list_name(NewsKind.of(line))).duplicate()
	list.erase(line)
	books[path].set(NewsKind.list_name(NewsKind.of(line)), list)
	_changed[path] = true
	for other_path: String in books:
		var book: NewsBook = books[other_path]
		for list_name: StringName in _list_names():
			for other: Resource in book.get(list_name):
				var required: Array[StringName] = other.get("requires")
				if required.has(id):
					var updated: Array[StringName] = required.duplicate()
					updated.erase(id)
					other.set("requires", updated)
					_changed[other_path] = true
				var leaders: Array[StringName] = SameYearRules.leaders_of(other)
				if leaders.has(id):
					leaders.erase(id)
					other.set(SameYearRules.FIELD, leaders)
					_changed[other_path] = true
	if not retired_ids.has(id):
		retired_ids.append(id)
		_retired_changed = true
	return ""


## Whether the retired ids have changed since they were last written.
func retired_ids_changed() -> bool:
	return _retired_changed


## Everything an edit can change, to be handed back to `restore`: each book's
## lists (the item objects themselves), each item's stored fields, and the
## retired ids.
func snapshot() -> Dictionary:
	var lists: Dictionary = {}
	var fields: Dictionary = {}
	for path: String in books:
		var book_lists: Dictionary = {}
		for list_name: StringName in _list_names():
			var list: Array = books[path].get(list_name)
			book_lists[list_name] = list.duplicate()
			for line: Resource in list:
				fields[line] = _fields_of(line)
		lists[path] = book_lists
	return {&"lists": lists, &"fields": fields, &"retired": retired_ids.duplicate()}


## Puts the books back as `saved` (from `snapshot`) recorded them. Every book
## this changes counts as changed, to be saved again.
func restore(saved: Dictionary) -> void:
	var lists: Dictionary = saved[&"lists"]
	var path_of: Dictionary = {}
	for path: String in lists:
		if not books.has(path):
			continue
		var book_lists: Dictionary = lists[path]
		for list_name: StringName in book_lists:
			var wanted: Array = book_lists[list_name]
			for line: Resource in wanted:
				path_of[line] = path
			if books[path].get(list_name) != wanted:
				books[path].set(list_name, wanted.duplicate())
				_changed[path] = true
	var fields: Dictionary = saved[&"fields"]
	for line: Resource in fields:
		var values: Dictionary = fields[line]
		for field: StringName in values:
			if line.get(field) != values[field]:
				line.set(field, _copy(values[field]))
				if path_of.has(line):
					_changed[path_of[line]] = true
	var retired: Array[StringName] = []
	retired.assign(saved[&"retired"])
	if retired != retired_ids:
		retired_ids = retired
		_retired_changed = true


## The paths of the books changed since the last save, sorted.
func changed_paths() -> Array[String]:
	var paths: Array[String] = []
	paths.assign(_changed.keys())
	paths.sort()
	return paths


## Saves every changed book to its path. Returns one message per book that
## failed; the rest are saved and no longer count as changed.
func save_changed() -> Array[String]:
	var problems: Array[String] = []
	for path: String in changed_paths():
		var result: Error = ResourceSaver.save(books[path], path)
		if result != OK:
			problems.append("Could not save %s (error %d)." % [path, result])
		else:
			_changed.erase(path)
	return problems


## Writes the retired ids to `path`, keeping the explanation at its top.
func save_retired_ids(path: String) -> String:
	var header: PackedStringArray = []
	if FileAccess.file_exists(path):
		for raw: String in FileAccess.get_file_as_string(path).split("\n"):
			var line: String = raw.strip_edges()
			if not line.is_empty() and not line.begins_with("#"):
				break
			header.append(line)
	while not header.is_empty() and header[-1].strip_edges().is_empty():
		header.remove_at(header.size() - 1)
	var text: String = "\n".join(header)
	if not text.is_empty():
		text += "\n"
	for id: StringName in retired_ids:
		text += "%s\n" % id
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "Could not write %s." % path
	file.store_string(text)
	file.close()
	_retired_changed = false
	return ""


## The stored fields of `line`, by name, with lists copied.
static func _fields_of(line: Resource) -> Dictionary:
	var values: Dictionary = {}
	for property: Dictionary in NewsItemSummary.stored_properties(line):
		var field: StringName = property["name"]
		values[field] = _copy(line.get(field))
	return values


static func _copy(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).duplicate()
	return value


static func _find_in(book: NewsBook, id: StringName) -> Resource:
	for list_name: StringName in _list_names():
		for line: Resource in book.get(list_name):
			if line.get("id") == id:
				return line
	return null


static func _list_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for kind: NewsKind.Value in NewsKind.ALL:
		names.append(NewsKind.list_name(kind))
	return names

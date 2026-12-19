class_name ChatterLine
extends RichTextLabel
## One line of desk chatter on the side panel's DESK page, "Sold SGNX, bought
## CHPZ", with **every ticker in it a link**: underlined, and a click asks for
## that company's page, the route a whisper's company name takes (decisions.md
## D299, D442).
##
## **It looks exactly like a `TableText` label.** A `Label` cannot hold a link,
## so this is a `RichTextLabel` in the `TableRich` style: the same font, size,
## color and padding. One difference is left for code: a `RichTextLabel` adds
## its line gap under the last line too, where a `Label` adds it only between
## lines, so each entry would stand 3 px taller. `_fit_height` takes that gap
## off, except under the last line of a list (`keeps_bottom_gap`): there its
## links' underline would sit on whatever comes next, the panel's frame on the
## DESK page, and the gap keeps it clear.
##
## A widget: it shows the words and the links it is given and knows nothing
## about the panel holding it.


## A ticker in the line was clicked.
signal company_requested(stalk_id: StringName)


## Keeps the gap under its last line, for the last line of a list.
var keeps_bottom_gap: bool = false:
	set(value):
		keeps_bottom_gap = value
		_queue_fit()


func _init() -> void:
	theme_type_variation = &"TableRich"
	bbcode_enabled = true
	fit_content = false
	scroll_active = false
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	focus_mode = Control.FOCUS_NONE
	# Lets the panel's scrolling and the heading's tooltip work through it.
	mouse_filter = Control.MOUSE_FILTER_PASS
	meta_clicked.connect(_on_meta_clicked)
	resized.connect(_queue_fit)
	finished.connect(_queue_fit)


func _ready() -> void:
	_queue_fit()


## A page that holds it was shown or hidden: its words are laid out again only
## while it can be seen, so it is measured again then.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_queue_fit()


## Shows `words`, wrapped at `width` pixels, each ticker in `links` (ticker to
## stalk id) made a link.
func show_line(words: String, links: Dictionary[String, StringName], width: int) -> void:
	custom_minimum_size.x = width
	text = linked_words(words, links)
	_queue_fit()


## `words` as markup: any markup in it escaped, and every place a ticker in
## `links` stands as a word of its own made a link to its stalk. "MONO" is
## not found inside "MONOX". Where two tickers start at the same place, the
## longer one wins.
static func linked_words(words: String, links: Dictionary[String, StringName]) -> String:
	var markup: String = ""
	var at: int = 0
	while at < words.length():
		var best: int = -1
		var best_symbol: String = ""
		for symbol: String in links:
			var found: int = _find_word(words, symbol, at)
			if found < 0:
				continue
			if best < 0 or found < best or (found == best and symbol.length() > best_symbol.length()):
				best = found
				best_symbol = symbol
		if best < 0:
			break
		markup += escaped(words.substr(at, best - at))
		markup += "[url=%s]%s[/url]" % [links[best_symbol], escaped(best_symbol)]
		at = best + best_symbol.length()
	return markup + escaped(words.substr(at))


## The words as shown, markup left out.
func words() -> String:
	return get_parsed_text()


## The stalks its links lead to, in the order they stand.
func linked_ids() -> Array[StringName]:
	var found: Array[StringName] = []
	var start: int = text.find("[url=")
	while start >= 0:
		start += "[url=".length()
		found.append(StringName(text.substr(start, text.find("]", start) - start)))
		start = text.find("[url=", start)
	return found


## Clicks the link to `stalk_id`, as a player would. For tests.
func click_link(stalk_id: StringName) -> void:
	if linked_ids().has(stalk_id):
		_on_meta_clicked(String(stalk_id))


## Where `symbol` next stands as a word of its own in `words`, from `from`,
## or -1.
static func _find_word(words: String, symbol: String, from: int) -> int:
	if symbol.is_empty():
		return -1
	var found: int = words.find(symbol, from)
	while found >= 0:
		var end: int = found + symbol.length()
		var clear_before: bool = found == 0 or not _is_word_char(words[found - 1])
		var clear_after: bool = end >= words.length() or not _is_word_char(words[end])
		if clear_before and clear_after:
			return found
		found = words.find(symbol, found + 1)
	return -1


static func _is_word_char(character: String) -> bool:
	return character.is_valid_identifier() or character.is_valid_int()


## `words` with any markup in it made plain text.
static func escaped(words: String) -> String:
	return words.replace("[", "[lb]")


## Measures after the layout in progress has finished.
func _queue_fit() -> void:
	_fit_height.call_deferred()


## Its height is its lines and the gaps between them, as a `Label`'s is; the
## gap a `RichTextLabel` puts under its last line is left out, unless
## `keeps_bottom_gap`.
func _fit_height() -> void:
	if not is_inside_tree() or not is_visible_in_tree() or size.x < custom_minimum_size.x:
		return
	var height: float = get_content_height()
	if not keeps_bottom_gap:
		height = maxf(0.0, height - get_theme_constant(&"line_separation"))
	if custom_minimum_size.y != height:
		custom_minimum_size.y = height


func _on_meta_clicked(meta: Variant) -> void:
	company_requested.emit(StringName(String(meta)))

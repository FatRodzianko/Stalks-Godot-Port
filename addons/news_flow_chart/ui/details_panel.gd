@tool
class_name NewsDetailsPanel
extends VBoxContainer
## The right-hand side of the News Flow tab: every field of one news item,
## each editable (docs/news-flow-chart.md §2, Phase 3).
##
## Each field gets the control its type calls for: a dropdown for a choice
## (mood, about, situation...) and for a company, industry or trader; a row
## of checkboxes for a set of moves or outcomes (D242), none ticked meaning any;
## a number
## box for the amount; a checkbox for yes or no (Plays once); a text box for words. The id is shown but never
## editable (§3.3). **Requires** lists the items this one waits for, each with
## a **Remove** button, and a dropdown to add another. **Move Conditions**
## lists the movement conditions (D302): one row each, a dropdown for whose move, a
## checkbox per move and a **Remove** button, then **Add a movement
## condition**. Every change to them sends the whole new list.
##
## A reusable widget: it is handed an item and the choices to offer, and says
## what the person changed through its signals. It changes nothing itself; the
## chart decides what to do with each change. For a new item that does not
## exist yet (a *draft*) it shows **Create** and **Cancel** instead of the
## requires list. `@tool` because it runs inside the editor.


## A field was changed to `value`.
signal field_changed(field: StringName, value: Variant)
## The person picked `id` to add to this item's requires list.
signal requirement_added(id: StringName)
## The person removed `id` from this item's requires list.
signal requirement_removed(id: StringName)
## The person picked `id` to add to this item's Required same year list (D244).
signal same_year_added(id: StringName)
## The person removed `id` from this item's Required same year list.
signal same_year_removed(id: StringName)
## The person clicked **Create** on a draft.
signal create_pressed
## The person clicked **Cancel** on a draft.
signal cancel_pressed

const EMPTY_TITLE: String = "Details"
const DRAFT_ID: String = "(given on Create)"
const ADD_REQUIREMENT: String = "Add a requirement..."
const ADD_SAME_YEAR: String = "Add one required in the same year..."
const ADD_CONDITION: String = "Add a movement condition"

## The fields that are not edited as ordinary fields.
const ID_FIELD: StringName = &"id"
const REQUIRES_FIELD: StringName = &"requires"
const SAME_YEAR_FIELD: StringName = SameYearRules.FIELD

## The amount's range: far beyond any sensible market news effect.
const AMOUNT_LIMIT: int = 100000

## The field name of each control, by the control.
var _field_of: Dictionary[Control, StringName] = {}
## The values offered by each dropdown, in item order.
var _option_values: Dictionary[OptionButton, Array] = {}

@onready var _title_label: Label = %TitleLabel
@onready var _fields: GridContainer = %Fields
@onready var _draft_buttons: HBoxContainer = %DraftButtons
@onready var _create_button: Button = %CreateButton
@onready var _cancel_button: Button = %CancelButton


func _ready() -> void:
	_create_button.pressed.connect(_on_create_button_pressed)
	_cancel_button.pressed.connect(_on_cancel_button_pressed)
	clear()


## Shows every field of `line`. `choices` holds, by field, the
## `NewsFieldChoices.Choice` list for each company, industry, subject or trader
## field; `requires_options` the ids it could be made to require, and
## `same_year_options` those it could be made to require in the same year. A
## draft shows Create and Cancel instead of the two lists.
func show_item(
	line: Resource,
	choices: Dictionary[StringName, Array],
	requires_options: Array[StringName],
	is_draft: bool = false,
	same_year_options: Array[StringName] = [],
) -> void:
	_remove_fields()
	_title_label.text = NewsItemSummary.kind_name(line)
	if is_draft:
		_title_label.text = "New %s" % _title_label.text.to_lower()
	_draft_buttons.visible = is_draft
	var merged_away: Array[StringName] = NewsFieldChoices.merged_away(line)
	for property: Dictionary in NewsItemSummary.stored_properties(line):
		var field: StringName = property["name"]
		if (field == REQUIRES_FIELD or field == SAME_YEAR_FIELD) and is_draft:
			continue
		# Set through the company dropdown beside it (D243).
		if merged_away.has(field):
			continue
		_add_name_label(field)
		var options: Array[StringName] = requires_options
		if field == SAME_YEAR_FIELD:
			options = same_year_options
		var control: Control = _control_for(line, property, choices, options, is_draft)
		_field_of[control] = field
		_fields.add_child(control)


## Shows nothing.
func clear() -> void:
	_remove_fields()
	_title_label.text = EMPTY_TITLE
	_draft_buttons.visible = false


func title_text() -> String:
	return _title_label.text


## The control editing `field`, or null.
func control_for(field: StringName) -> Control:
	for control: Control in _field_of:
		if _field_of[control] == field:
			return control
	return null


## The fields shown, field name to the value as text.
func shown_fields() -> Dictionary[String, String]:
	var shown: Dictionary[String, String] = {}
	var children: Array[Node] = _fields.get_children()
	for index: int in range(0, children.size() - 1, 2):
		shown[(children[index] as Label).text] = _text_of(children[index + 1])
	return shown


func is_draft_shown() -> bool:
	return _draft_buttons.visible

func _control_for(
	line: Resource,
	property: Dictionary,
	choices: Dictionary[StringName, Array],
	requires_options: Array[StringName],
	is_draft: bool,
) -> Control:
	var field: StringName = property["name"]
	var value: Variant = line.get(field)
	if field == ID_FIELD:
		return _id_label(value, is_draft)
	if field == REQUIRES_FIELD or field == SAME_YEAR_FIELD:
		return _requires_box(field, value, requires_options)
	if field == NewsFieldChoices.CONDITIONS_FIELD:
		return _conditions_box(line, value, choices.get(field, []))
	if property["hint"] == PROPERTY_HINT_FLAGS:
		return _flags_box(field, value, NewsItemSummary.flag_names(line, field))
	if property["hint"] == PROPERTY_HINT_ENUM:
		return _enum_option(line, field, value)
	if choices.has(field):
		return _choice_option(field, NewsFieldChoices.shown_value(line, field), choices[field])
	if property["type"] == TYPE_BOOL:
		return _check_box(field, value)
	if property["type"] == TYPE_INT:
		return _number_box(field, value)
	if property["type"] == TYPE_STRING:
		return _text_box(field, value)
	return _line_box(field, value)


func _id_label(value: Variant, is_draft: bool) -> Label:
	var label: Label = Label.new()
	label.text = str(value)
	if is_draft:
		label.text = DRAFT_ID
	return label


func _enum_option(line: Resource, field: StringName, value: Variant) -> OptionButton:
	var option: OptionButton = _option(field)
	var names: Dictionary[int, String] = NewsItemSummary.enum_names(line, field)
	var numbers: Array[int] = []
	numbers.assign(names.keys())
	numbers.sort()
	for number: int in numbers:
		_add_option_item(option, names[number], number)
	_select_value(option, value)
	return option


## One checkbox per band, in bit order. Ticking or unticking one says the new
## set of bits.
func _flags_box(field: StringName, value: Variant, names: PackedStringArray) -> HFlowContainer:
	var box: HFlowContainer = HFlowContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field_of[box] = field
	for index: int in names.size():
		var check: CheckBox = CheckBox.new()
		check.text = names[index]
		check.name = String(names[index]).validate_node_name().replace(" ", "")
		check.button_pressed = (int(value) & (1 << index)) != 0
		check.toggled.connect(_on_flag_check_toggled.bind(box))
		box.add_child(check)
	return box


func _choice_option(field: StringName, value: Variant, field_choices: Array) -> OptionButton:
	var option: OptionButton = _option(field)
	for choice: NewsFieldChoices.Choice in field_choices:
		_add_option_item(option, choice.label, choice.id)
	if not _option_values[option].has(value):
		_add_option_item(option, "%s (not found)" % value, value)
	_select_value(option, value)
	return option


## A yes-or-no field, such as Plays once (D347): one checkbox.
func _check_box(field: StringName, value: Variant) -> CheckBox:
	var box: CheckBox = CheckBox.new()
	box.button_pressed = value == true
	_field_of[box] = field
	box.toggled.connect(_on_check_box_toggled.bind(box))
	return box


func _number_box(field: StringName, value: Variant) -> SpinBox:
	var box: SpinBox = SpinBox.new()
	box.min_value = -AMOUNT_LIMIT
	box.max_value = AMOUNT_LIMIT
	box.step = 1
	box.rounded = true
	box.value = value
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field_of[box] = field
	box.value_changed.connect(_on_number_box_value_changed.bind(box))
	return box


func _text_box(field: StringName, value: Variant) -> TextEdit:
	var box: TextEdit = TextEdit.new()
	box.text = str(value)
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.scroll_fit_content_height = true
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field_of[box] = field
	box.text_changed.connect(_on_text_box_text_changed.bind(box))
	return box


func _line_box(field: StringName, value: Variant) -> LineEdit:
	var box: LineEdit = LineEdit.new()
	box.text = str(value)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field_of[box] = field
	box.text_changed.connect(_on_line_box_text_changed.bind(box))
	return box


## The requires list, or the Required same year list: one row per id with a
## Remove button, then a dropdown of every id that could be added.
func _requires_box(field: StringName, value: Variant, requires_options: Array[StringName]) -> VBoxContainer:
	var same_year: bool = field == SAME_YEAR_FIELD
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field_of[box] = field
	var required: Array[StringName] = []
	required.assign(value)
	for id: StringName in required:
		var row: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		label.text = String(id)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var remove: Button = Button.new()
		remove.text = "Remove"
		remove.name = "Remove_%s" % String(id).validate_node_name()
		if same_year:
			remove.name = "RemoveSameYear_%s" % String(id).validate_node_name()
		remove.pressed.connect(_on_remove_button_pressed.bind(field, id))
		row.add_child(remove)
		box.add_child(row)
	var adder: OptionButton = OptionButton.new()
	adder.name = "AddRequirement"
	var prompt: String = ADD_REQUIREMENT
	if same_year:
		adder.name = "AddSameYear"
		prompt = ADD_SAME_YEAR
	_option_values[adder] = []
	_add_option_item(adder, prompt, &"")
	for id: StringName in requires_options:
		if not required.has(id):
			_add_option_item(adder, String(id), id)
	adder.select(0)
	adder.item_selected.connect(_on_add_requirement_item_selected.bind(adder, field))
	box.add_child(adder)
	return box


## The movement conditions (D302): a row per condition, then a button to add
## one. The rows are rebuilt on an add or a remove; a change of target or of a
## move only sends the new list.
func _conditions_box(line: Resource, value: Variant, targets: Array) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "MoveConditions"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.set_meta(&"targets", targets)
	box.set_meta(&"move_names", NewsItemSummary.flag_names(MoveCondition.new(), &"moves"))
	_field_of[box] = NewsFieldChoices.CONDITIONS_FIELD
	var conditions: Array[Dictionary] = []
	if value is Array:
		for condition: Variant in value:
			if condition is Resource:
				conditions.append({
					&"choice": NewsFieldChoices.condition_choice(condition as Resource),
					&"moves": int(str((condition as Resource).get(&"moves")).to_int()),
				})
	_fill_conditions(box, conditions)
	return box


## Puts one row per entry of `conditions` (`{choice, moves}`) into `box`,
## then the Add button.
func _fill_conditions(box: VBoxContainer, conditions: Array[Dictionary]) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var targets: Array = box.get_meta(&"targets")
	var move_names: PackedStringArray = box.get_meta(&"move_names")
	for index: int in conditions.size():
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "Condition%d" % index
		var target: OptionButton = OptionButton.new()
		target.name = "Target"
		target.fit_to_longest_item = false
		target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var values: Array = []
		for choice: NewsFieldChoices.Choice in targets:
			target.add_item(choice.label)
			values.append(choice.id)
		var chosen: StringName = conditions[index][&"choice"]
		if not values.has(chosen):
			target.add_item("%s (not found)" % chosen)
			values.append(chosen)
		target.set_meta(&"values", values)
		target.select(values.find(chosen))
		target.item_selected.connect(_on_condition_target_item_selected.bind(box))
		row.add_child(target)
		var checks: HFlowContainer = HFlowContainer.new()
		checks.name = "Moves"
		checks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for bit: int in move_names.size():
			var check: CheckBox = CheckBox.new()
			check.text = move_names[bit]
			check.name = move_names[bit].validate_node_name().replace(" ", "")
			check.button_pressed = (int(conditions[index][&"moves"]) & (1 << bit)) != 0
			check.toggled.connect(_on_condition_move_toggled.bind(box))
			checks.add_child(check)
		row.add_child(checks)
		var remove: Button = Button.new()
		remove.name = "Remove"
		remove.text = "Remove"
		remove.pressed.connect(_on_condition_remove_pressed.bind(box, index))
		row.add_child(remove)
		box.add_child(row)
	var add: Button = Button.new()
	add.name = "AddCondition"
	add.text = ADD_CONDITION
	add.pressed.connect(_on_condition_add_pressed.bind(box))
	box.add_child(add)


## What the rows of `box` say now, as `{choice, moves}` per row.
func _conditions_in(box: VBoxContainer) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for row: Node in box.get_children():
		if not row is HBoxContainer:
			continue
		var target: OptionButton = row.get_node("Target") as OptionButton
		var values: Array = target.get_meta(&"values")
		var bits: int = 0
		var checks: Array[Node] = row.get_node("Moves").get_children()
		for bit: int in checks.size():
			if (checks[bit] as CheckBox).button_pressed:
				bits |= 1 << bit
		found.append({&"choice": values[target.selected], &"moves": bits})
	return found


## Sends `conditions` as a new list of new conditions.
func _send_conditions(box: VBoxContainer, conditions: Array[Dictionary]) -> void:
	var list: Array[MoveCondition] = []
	for entry: Dictionary in conditions:
		list.append(NewsFieldChoices.make_condition(entry[&"choice"], entry[&"moves"]))
	field_changed.emit(_field_of[box], list)


func _option(field: StringName) -> OptionButton:
	var option: OptionButton = OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.fit_to_longest_item = false
	_field_of[option] = field
	_option_values[option] = []
	option.item_selected.connect(_on_option_item_selected.bind(option))
	return option


func _add_option_item(option: OptionButton, text: String, value: Variant) -> void:
	option.add_item(text)
	_option_values[option].append(value)


func _select_value(option: OptionButton, value: Variant) -> void:
	option.select(_option_values[option].find(value))


func _add_name_label(field: StringName) -> void:
	var label: Label = Label.new()
	label.text = String(field).capitalize()
	_fields.add_child(label)


func _text_of(node: Node) -> String:
	if node is Label:
		return (node as Label).text
	if node is OptionButton:
		var option: OptionButton = node as OptionButton
		return option.get_item_text(option.selected)
	if node is CheckBox:
		if (node as CheckBox).button_pressed:
			return "Yes"
		return "No"
	if node is SpinBox:
		return str(int((node as SpinBox).value))
	if node is TextEdit:
		return (node as TextEdit).text
	if node is LineEdit:
		return (node as LineEdit).text
	if node.name == &"MoveConditions":
		var parts: PackedStringArray = []
		for entry: Dictionary in _conditions_in(node as VBoxContainer):
			parts.append(NewsItemSummary.condition_text(NewsFieldChoices.make_condition(entry[&"choice"], entry[&"moves"])))
		if parts.is_empty():
			return "(empty)"
		return NewsItemSummary.CONDITIONS_JOINED_BY.join(parts)
	if node is HFlowContainer:
		var ticked: PackedStringArray = []
		for check: Node in node.get_children():
			if (check as CheckBox).button_pressed:
				ticked.append((check as CheckBox).text)
		if ticked.is_empty():
			return NewsItemSummary.ANY_BANDS
		return ", ".join(ticked)
	var ids: PackedStringArray = []
	for label: Node in node.find_children("*", "Label", true, false):
		ids.append((label as Label).text)
	return ", ".join(ids)


func _remove_fields() -> void:
	_field_of.clear()
	_option_values.clear()
	for child: Node in _fields.get_children():
		_fields.remove_child(child)
		child.queue_free()


func _on_option_item_selected(index: int, option: OptionButton) -> void:
	field_changed.emit(_field_of[option], _option_values[option][index])


func _on_flag_check_toggled(_on: bool, box: HFlowContainer) -> void:
	var bits: int = 0
	var checks: Array[Node] = box.get_children()
	for index: int in checks.size():
		if (checks[index] as CheckBox).button_pressed:
			bits |= 1 << index
	field_changed.emit(_field_of[box], bits)


func _on_check_box_toggled(pressed: bool, box: CheckBox) -> void:
	field_changed.emit(_field_of[box], pressed)


func _on_number_box_value_changed(value: float, box: SpinBox) -> void:
	field_changed.emit(_field_of[box], int(value))


func _on_text_box_text_changed(box: TextEdit) -> void:
	field_changed.emit(_field_of[box], box.text)


func _on_line_box_text_changed(text: String, box: LineEdit) -> void:
	field_changed.emit(_field_of[box], StringName(text))


func _on_add_requirement_item_selected(index: int, adder: OptionButton, field: StringName) -> void:
	var id: StringName = _option_values[adder][index]
	if id.is_empty():
		return
	if field == SAME_YEAR_FIELD:
		same_year_added.emit(id)
	else:
		requirement_added.emit(id)


func _on_remove_button_pressed(field: StringName, id: StringName) -> void:
	if field == SAME_YEAR_FIELD:
		same_year_removed.emit(id)
	else:
		requirement_removed.emit(id)


func _on_condition_target_item_selected(_index: int, box: VBoxContainer) -> void:
	_send_conditions(box, _conditions_in(box))


func _on_condition_move_toggled(_on: bool, box: VBoxContainer) -> void:
	_send_conditions(box, _conditions_in(box))


func _on_condition_remove_pressed(box: VBoxContainer, index: int) -> void:
	var conditions: Array[Dictionary] = _conditions_in(box)
	conditions.remove_at(index)
	_send_conditions(box, conditions)
	_fill_conditions(box, conditions)


## A new row asks about the line's own subject, with no move ticked yet; the
## validator says so until one is.
func _on_condition_add_pressed(box: VBoxContainer) -> void:
	var conditions: Array[Dictionary] = _conditions_in(box)
	conditions.append({&"choice": NewsFieldChoices.ITS_SUBJECT_CHOICE, &"moves": 0})
	_send_conditions(box, conditions)
	_fill_conditions(box, conditions)


func _on_create_button_pressed() -> void:
	create_pressed.emit()


func _on_cancel_button_pressed() -> void:
	cancel_pressed.emit()
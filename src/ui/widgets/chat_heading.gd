class_name ChatHeading
extends RefCounted
## What the bar at the top of a chat shows (docs/messages-chatrooms-plan.md
## part 1, decisions.md D275): who the chat is with, a quieter word after the
## name, and what goes in the framed square on the left.
##
## Built by `MessagesTab`, which knows whether the other side is a player, a
## desk trader, your own notes or ALL PLAYERS. `ChatPanel` only draws it.


## The name, in full. The bar cuts it at the edge and scrolls it on hover
## (`MarqueeLabel`), so it is never shortened here.
var name: String = ""

## Faint words after the name: "(blocked)", "(away)", a trader's desk role.
## Empty for none.
var detail: String = ""

## The letter drawn in the square while there is no picture for it. Empty
## leaves the square blank (ALL PLAYERS).
var letter: String = ""

## The picture in the square - a Steam portrait (D277) or the desk traders'
## robot (D278) - or null for the letter. Set after construction, once there is one.
var picture: Texture2D = null


func _init(heading_name: String, heading_detail: String = "", heading_letter: String = "") -> void:
	name = heading_name
	detail = heading_detail
	letter = heading_letter


## The first character of `display_name`, upper case, or empty for an empty
## name. A player's name is already cleaned to printable ASCII by the host.
static func letter_of(display_name: String) -> String:
	var trimmed: String = display_name.strip_edges()
	if trimmed.is_empty():
		return ""
	return trimmed.substr(0, 1).to_upper()

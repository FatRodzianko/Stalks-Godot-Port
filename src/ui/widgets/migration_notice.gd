class_name MigrationNotice
extends Control
## The words over a frozen screen while a match moves to a new host.
##
## When the host walks out, every remaining client stops for up to twenty
## seconds while Steam names a new owner and the match is carried over to them
## (docs/decisions.md D105). For a long time that wait said nothing at all,
## because its words were the owner's to write. These are those words, and
## nothing else may be put here: see D337.
##
## It knows nothing about migration. `Main` decides when it shows, what name it
## shows, and when it goes.


## Shown while Steam has not yet named the new host.
const WAITING_TEXT: String = "Migrating to new host..."

## Shown once it has. `%s` is the new host's display name.
const NEW_HOST_TEXT: String = "%s will now host. Migrating..."


@onready var _message: Label = %Message


func _ready() -> void:
	hide_notice()


## The first message: the host has gone and nobody knows who is next.
func show_waiting() -> void:
	_message.text = WAITING_TEXT
	show()


## The second message, naming whoever Steam picked.
##
## **An empty name keeps the first message** rather than printing
## " will now host." The name comes from this client's copy of the match, and a
## new owner missing from it is not something to announce half of.
func show_new_host(host_name: String) -> void:
	if host_name.strip_edges().is_empty():
		show_waiting()
		return
	_message.text = NEW_HOST_TEXT % host_name
	show()


func hide_notice() -> void:
	hide()


func is_showing() -> bool:
	return visible


func text() -> String:
	return _message.text

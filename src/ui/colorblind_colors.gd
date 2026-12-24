class_name ColorblindColors
extends RefCounted
## Which colors "Colorblind Mode" swaps, and for what (decisions.md D456).
##
## Red against green is what the common kinds of color blindness lose, so every
## red in `Palette` becomes a magenta and nothing else changes. The swap is done
## on the finished picture (`colorblind_screen.gdshader`), so no screen, sprite
## or theme knows about it.
##
## **A new red in `Palette` needs a line in both lists here.**
## `test_colorblind_colors.gd` fails until it has one.


## How bright the game shows through each dimming panel: not dimmed, behind a
## dialog (black at 0.55), behind the pause menu (black at 0.7).
const BRIGHTNESSES: Array[float] = [1.0, 0.45, 0.3]


## The game's reds.
static func reds() -> PackedColorArray:
	return PackedColorArray([
		Palette.BEAR,
		Palette.DANGER,
		Palette.BEAR_SLIGHT,
		Palette.BANKRUPT,
		Palette.MARGIN_HINT,
	])


## What each of `reds` is shown as, in the same order.
static func magentas() -> PackedColorArray:
	return PackedColorArray([
		Color("f07ae0"),
		Color("d04be8"),
		Color("e8b8f4"),
		Color("5f2f6e"),
		Color("8a5c96"),
	])


## Gives a material using `colorblind_screen.gdshader` its lists.
static func hand_to(material: ShaderMaterial) -> void:
	material.set_shader_parameter("reds", _as_vectors(reds()))
	material.set_shader_parameter("magentas", _as_vectors(magentas()))
	material.set_shader_parameter("brightnesses", PackedFloat32Array(BRIGHTNESSES))


static func _as_vectors(colors: PackedColorArray) -> PackedVector3Array:
	var vectors: PackedVector3Array = PackedVector3Array()
	for color: Color in colors:
		vectors.append(Vector3(color.r, color.g, color.b))
	return vectors

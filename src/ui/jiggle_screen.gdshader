// The "Jiggle Physics" wobble on its own, for when the CRT effect is off.
//
// `CrtOverlay` puts this on the control that shows the game only while a
// wobble is running, and takes it off again the moment it has died away, so a
// player who never clicks pays nothing for it. With the CRT effect on, the
// wobble is part of `crt_screen.gdshader` instead and this is not used. See
// docs/decisions.md D433.
//
// **Nearest sampling, like the picture with no effect at all.** The shift is
// a whole number of source pixels, so there is nothing between pixels to
// interpolate; `CrtOverlay` leaves the control's filter on nearest too.
shader_type canvas_item;
render_mode unshaded;

#include "res://src/ui/jiggle.gdshaderinc"

// The game's picture, handed over by `CrtOverlay` for the same reason the CRT
// shader takes it as a uniform: see the note on `picture` there.
uniform sampler2D picture : repeat_disable, filter_nearest;


void fragment() {
	vec2 source_size = vec2(textureSize(picture, 0));
	vec2 uv = jiggled(UV, source_size, TIME);
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	COLOR = vec4(texture(picture, uv).rgb * inside.x * inside.y, 1.0);
}

// "Colorblind Mode": the game's finished picture with its reds swapped for
// magentas, which stay apart from the game's green for a player who cannot tell
// red from green. See docs/decisions.md D456.
//
// **It swaps exact colors, not a range.** The game is drawn in a few flat
// colors, so a pixel either is one of the listed reds or is left alone. The
// lists come from `ColorblindColors`, which takes them from `Palette`.
//
// `CrtOverlay` draws this in one of two places: straight onto the control that
// shows the game, or into a picture of the game's own size that the CRT effect
// and the "Jiggle Physics" wobble then read in place of the original.
shader_type canvas_item;
render_mode unshaded;

// As long as `ColorblindColors.reds()` and `ColorblindColors.BRIGHTNESSES`.
const int COLORS = 5;
const int LEVELS = 3;

// How far off a channel may be, in steps of 255. A color under a dimming panel
// is rounded to a whole step, so it is up to half a step off what is worked out.
const float NEAR_ENOUGH = 0.6;

// The game's picture, handed over by `CrtOverlay` for the same reason the CRT
// shader takes it as a uniform: see the note on `picture` there.
uniform sampler2D picture : repeat_disable, filter_nearest;

uniform vec3 reds[COLORS];
uniform vec3 magentas[COLORS];

// How bright the game is behind each kind of dimming panel; 1 is not dimmed.
uniform float brightnesses[LEVELS];


void fragment() {
	vec3 color = texture(picture, UV).rgb;
	vec3 shown = color;
	for (int level = 0; level < LEVELS; level++) {
		for (int index = 0; index < COLORS; index++) {
			vec3 off = abs(color - reds[index] * brightnesses[level]) * 255.0;
			if (max(off.r, max(off.g, off.b)) < NEAR_ENOUGH) {
				shown = magentas[index] * brightnesses[level];
			}
		}
	}
	COLOR = vec4(shown, 1.0);
}

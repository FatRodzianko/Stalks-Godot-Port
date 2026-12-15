// The "Jiggle Physics" gag setting's wobble: rows of the picture pushed
// sideways by a wave that dies away. Shared by `jiggle_screen.gdshader`, used
// when the CRT effect is off, and `crt_screen.gdshader`, which applies it
// before the tube's warp. See docs/decisions.md D433.
//
// **It moves the finished picture, not the controls.** Layout is long over by
// the time this runs, so containers, the table kit and every widget are where
// they always were. Only what the player sees moves, and only for a moment
// after a click or a scroll.
//
// **Whole pixels only.** Each source row (out of 360) moves by a whole number
// of source pixels, so every pixel of the game is still the same square, just
// further left or right. A fractional shift would resample the picture and
// soften every letter in it.

// How far the wave pushes a row at its peak, in source pixels. The settings
// slider sets it, through `CrtOverlay`.
uniform float jiggle_pixels : hint_range(0.0, 32.0) = 0.0;

// How much wobble is left: one just after a click, falling to zero. Set every
// frame by `CrtOverlay` while it is above zero.
uniform float jiggle_energy : hint_range(0.0, 1.0) = 0.0;

// Rows per wave. Shorter would read as noise, longer as a sideways slide.
const float JIGGLE_ROWS_PER_WAVE = 48.0;

// How fast the wave runs down the picture, in radians per second.
const float JIGGLE_SPEED = 26.0;


// Where to read from so this row comes out shifted. `uv` runs 0 to 1 across
// the picture; `source_size` is the picture's own size, 640x360.
//
// A shift that pushes a sample past either side of the picture is left out
// there on purpose: both shaders black out anything outside 0 to 1 rather than
// repeat the edge column.
vec2 jiggled(vec2 uv, vec2 source_size, float time) {
	if (jiggle_energy <= 0.0 || jiggle_pixels <= 0.0) {
		return uv;
	}
	float row = floor(uv.y * source_size.y);
	float phase = row * (6.28318530718 / JIGGLE_ROWS_PER_WAVE) + time * JIGGLE_SPEED;
	float shift = floor(jiggle_pixels * jiggle_energy * sin(phase) + 0.5);
	return uv - vec2(shift / source_size.x, 0.0);
}

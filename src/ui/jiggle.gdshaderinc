// The "Jiggle Physics" gag setting's wobble. Shared by `jiggle_screen.gdshader`,
// used when the CRT effect is off, and `crt_screen.gdshader`, which applies it
// before the tube's warp. See docs/decisions.md D433 and D434.
//
// **Two parts, both started by one click or scroll:**
//
//   * **The element.** The control that was clicked - a button, a text box, a
//     row, a scrolled list - sways side to side like jelly, its bottom a
//     little behind its top. `CrtOverlay` hands over its rectangle.
//   * **The ripple.** A ring spreads out from the click and pushes the
//     picture outwards as it passes, weaker with distance, so things near the
//     click wobble a moment later and things far away do not move.
//
// **It moves the finished picture, not the controls.** Layout is long over by
// the time this runs, so containers, the table kit and every widget are where
// they always were.
//
// **Whole pixels only.** Every shift is a whole number of source pixels, worked
// out once per source pixel, so every pixel of the game is still the same
// square, just somewhere else. A fractional shift would resample the picture
// and soften every letter in it.
//
// **There is nothing behind an element.** The picture arrives as one flat
// image, so where an element slides off its own spot the gap is filled with
// whatever is just beside it - the shift is at most a few pixels, so this
// reads as a smear of the background, not a hole.

// How far the element's rows slide at their peak, in source pixels. The
// settings slider sets it, through `CrtOverlay`. The ripple is a share of it.
uniform float jiggle_pixels : hint_range(0.0, 32.0) = 0.0;

// How much wobble is left: one just after a click, falling to zero. Set every
// frame by `CrtOverlay` while it is above zero.
uniform float jiggle_energy : hint_range(0.0, 1.0) = 0.0;

// Seconds since the click, for how far the ripple has spread.
uniform float jiggle_age = 0.0;

// The clicked element, in source pixels: x, y, width, height. A width of zero
// means no element (an empty spot, a whole panel), and only the ripple plays.
uniform vec4 jiggle_rect = vec4(0.0);

// Where the click was, in source pixels. The ripple's center.
uniform vec2 jiggle_origin = vec2(-1000.0);

// How fast the element sways from side to side, in radians per second.
const float JIGGLE_SPEED = 30.0;

// How far the sway lags from the element's top row to its bottom row, in
// radians. **This is what makes it jelly rather than a slide**: the element
// moves mostly as one piece, bending a little down its height. A full wave
// across a button 12 rows tall was tried first and shredded its text into
// chevrons.
const float JIGGLE_LAG = 1.6;

// The ripple: its push as a share of `jiggle_pixels`, how fast its ring
// spreads in source pixels a second, how far out it still moves anything, and
// how wide the ring is.
const float RIPPLE_SHARE = 1.0;
const float RIPPLE_SPEED = 360.0;
const float RIPPLE_REACH = 160.0;
const float RIPPLE_WIDTH = 10.0;


bool jiggle_inside(vec2 p, vec4 rect) {
	return p.x >= rect.x && p.x < rect.x + rect.z && p.y >= rect.y && p.y < rect.y + rect.w;
}


// The element's sideways slide for the source row through `p`, in whole
// pixels, or zero outside the element's rows.
float jiggle_element_shift(vec2 p, float time) {
	if (jiggle_rect.z <= 0.0 || p.y < jiggle_rect.y || p.y >= jiggle_rect.y + jiggle_rect.w) {
		return 0.0;
	}
	float down = (p.y - jiggle_rect.y) / max(jiggle_rect.w, 1.0);
	float phase = time * JIGGLE_SPEED - down * JIGGLE_LAG;
	return floor(jiggle_pixels * jiggle_energy * sin(phase) + 0.5);
}


// The ripple's push at `p`, outwards from the click, in whole pixels.
vec2 jiggle_ripple_shift(vec2 p) {
	vec2 away = p - jiggle_origin;
	float distance_out = length(away);
	if (distance_out < 1.0 || distance_out > RIPPLE_REACH) {
		return vec2(0.0);
	}
	float front = (distance_out - jiggle_age * RIPPLE_SPEED) / RIPPLE_WIDTH;
	float ring = exp(-front * front);
	float fade = 1.0 - distance_out / RIPPLE_REACH;
	// Not faded by jiggle_energy: the ring would be spent before it reached
	// anything. It fades with distance instead, and is past its reach by the
	// time the wobble ends.
	float push = jiggle_pixels * RIPPLE_SHARE * fade * ring;
	return floor(away / distance_out * push + 0.5);
}


// Where to read from so this spot comes out wobbled. `uv` runs 0 to 1 across
// the picture; `source_size` is the picture's own size, 640x360. Only whole
// pixels are taken off, so whatever fraction of a pixel `uv` carries is kept
// for the CRT shader's own sampling.
//
// A shift that pushes a sample past either side of the picture is left out
// there on purpose: both shaders black out anything outside 0 to 1 rather than
// repeat the edge column.
vec2 jiggled(vec2 uv, vec2 source_size, float time) {
	if (jiggle_energy <= 0.0 || jiggle_pixels <= 0.0) {
		return uv;
	}
	vec2 p = floor(uv * source_size) + 0.5;

	// The element first. A spot shows the element moved if the moved element
	// covers it, and shows the background just beside it if the element moved
	// away from it.
	float slide = jiggle_element_shift(p, time);
	if (slide != 0.0) {
		vec2 from = p - vec2(slide, 0.0);
		if (jiggle_inside(from, jiggle_rect) || jiggle_inside(p, jiggle_rect)) {
			return uv - vec2(slide, 0.0) / source_size;
		}
	}
	if (jiggle_inside(p, jiggle_rect)) {
		return uv;
	}
	return uv - jiggle_ripple_shift(p) / source_size;
}

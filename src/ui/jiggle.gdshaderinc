// The "Jiggle Physics" gag setting's wobble. Shared by `jiggle_screen.gdshader`,
// used when the CRT effect is off, and `crt_screen.gdshader`, which applies it
// before the tube's warp. See docs/decisions.md D433 to D435.
//
// **Two parts, both started by one click or scroll:**
//
//   * **The element.** The control that was clicked - a button, a text box, a
//     row, a scrolled list - sways side to side like jelly, its bottom a
//     little behind its top. `CrtOverlay` hands over its rectangle.
//   * **Its neighbors.** Each element near the click sways the same way, as
//     one piece, weaker and a little later the further away it is. Nothing
//     between them moves. `JiggleNeighbors` picks them.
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
// settings slider sets it, through `CrtOverlay`. Each neighbor gets a share.
uniform float jiggle_pixels : hint_range(0.0, 32.0) = 0.0;

// How much wobble is left: one just after a click, falling to zero. Set every
// frame by `CrtOverlay` while it is above zero.
uniform float jiggle_energy : hint_range(0.0, 1.0) = 0.0;

// Seconds since the wobble started, for when each neighbor joins in.
uniform float jiggle_age = 0.0;

// The clicked element, in source pixels: x, y, width, height. A width of zero
// means no element (an empty spot, a whole panel), and only neighbors sway.
uniform vec4 jiggle_rect = vec4(0.0);

// The elements near the click, nearest first, the same way; spare places have
// a width of zero. For each, its share of `jiggle_pixels` and the seconds it
// waits before it starts. The count is `JiggleNeighbors.MOST`.
const int JIGGLE_NEIGHBORS = 12;
uniform vec4 jiggle_neighbor_rects[JIGGLE_NEIGHBORS];
uniform vec2 jiggle_neighbor_sways[JIGGLE_NEIGHBORS];

// How fast the element sways from side to side, in radians per second.
const float JIGGLE_SPEED = 30.0;

// How far the sway lags from the element's top row to its bottom row, in
// radians. **This is what makes it jelly rather than a slide**: the element
// moves mostly as one piece, bending a little down its height. A full wave
// across a button 12 rows tall was tried first and shredded its text into
// chevrons.
const float JIGGLE_LAG = 1.6;

// How long a neighbor takes to reach its full sway, in seconds, so it eases in
// rather than jumping.
const float JIGGLE_EASE_IN = 0.05;


bool jiggle_inside(vec2 p, vec4 rect) {
	return p.x >= rect.x && p.x < rect.x + rect.z && p.y >= rect.y && p.y < rect.y + rect.w;
}


// An element's sideways slide for the source row through `p`, in whole
// pixels, or zero outside the element's rows.
float jiggle_slide(vec2 p, vec4 rect, float pixels, float time) {
	if (rect.z <= 0.0 || p.y < rect.y || p.y >= rect.y + rect.w) {
		return 0.0;
	}
	float down = (p.y - rect.y) / max(rect.w, 1.0);
	float phase = time * JIGGLE_SPEED - down * JIGGLE_LAG;
	return floor(pixels * jiggle_energy * sin(phase) + 0.5);
}


// The slide to draw at `p` for whichever neighbor is there, in whole pixels.
//
// A neighbor that has moved over this spot wins over one that has moved away
// from it, so two side by side overlap cleanly instead of one cutting into
// the other.
float jiggle_neighbor_slide(vec2 p) {
	float gap = 0.0;
	for (int i = 0; i < JIGGLE_NEIGHBORS; i++) {
		vec4 rect = jiggle_neighbor_rects[i];
		float running = jiggle_age - jiggle_neighbor_sways[i].y;
		if (rect.z <= 0.0 || running <= 0.0) {
			continue;
		}
		float pixels = jiggle_pixels * jiggle_neighbor_sways[i].x * min(running / JIGGLE_EASE_IN, 1.0);
		float slide = jiggle_slide(p, rect, pixels, running);
		if (slide == 0.0) {
			continue;
		}
		if (jiggle_inside(p - vec2(slide, 0.0), rect)) {
			return slide;
		}
		if (jiggle_inside(p, rect)) {
			gap = slide;
		}
	}
	return gap;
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
	float slide = jiggle_slide(p, jiggle_rect, jiggle_pixels, time);
	if (slide != 0.0) {
		vec2 from = p - vec2(slide, 0.0);
		if (jiggle_inside(from, jiggle_rect) || jiggle_inside(p, jiggle_rect)) {
			return uv - vec2(slide, 0.0) / source_size;
		}
	}
	if (jiggle_inside(p, jiggle_rect)) {
		return uv;
	}
	return uv - vec2(jiggle_neighbor_slide(p), 0.0) / source_size;
}

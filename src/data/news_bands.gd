class_name NewsBands
extends RefCounted
## The named conditions StalkleHeads news is chosen by
## (docs/stalkleheads-design.md §8.1). **Bands, not expressions**: every
## condition a news line can carry is one of these values, never a formula in a
## string, so `ContentLibrary.validate()` can check every line at load and a
## typo cannot write a line that never fires.
##
## `ANY` is first in every enum that has it, so a line that leaves a condition
## alone matches every year - and a `.tres` that never mentions a field means
## `ANY`, because Godot does not write a field that holds its default.
##
## Which band a year falls in is a rule, so it is worked out in `src/sim`
## (`NewsSelector`), not here. This file only names the bands.


## The year's reported mood.
enum Mood { ANY, BULL, BEAR }

## A move in percent: this year's index move without the news, for market news
## (D301), an industry's for its reports, a company's price for company news.
## The edges are `NewsSelector.move_band`'s: CRASH at -15 or below, DOWN below
## -3, FLAT from -3 to +3, UP below +15, SURGE at +15 or above. Market news
## reads the index with its own CRASH and SURGE edges, -25 and +25
## (`NewsSelector.market_move_band`, decisions.md D401), and a company's move
## has its own, -35 and +35 (`company_move_band`, D429).
enum Move { ANY, CRASH, DOWN, FLAT, UP, SURGE }

## A company's earnings regime this year (design §3.3), or ANY.
enum Regime { ANY, GROWTH, STEADY, SLOWING, DECLINE, DISTRESS }

## How a company's revenue growth compared with what its regime leads one to
## expect: the middle of the regime's growth band (`NewsSelector.surprise_band`).
## Used by the EARNINGS report; whispers used it until D249.
enum Surprise { ANY, MUCH_WORSE, WORSE, AS_EXPECTED, BETTER, MUCH_BETTER }
## What a whisper foretells for next year (design §8.6, D249): how a company's
## value (its fair value, before news, trading and squeezes) or an industry's
## year will move. The edges are `WhisperRules.band_for`'s. In the same order
## as `Surprise`, so a line's `outcomes` bits mean the same slot as before.
enum Outlook { ANY, FALLS_SHARPLY, FALLS, HOLDS, RISES, RISES_SHARPLY }

## What a whisper is about (design §8.4): next year's earnings of a company or
## an industry, or a short squeeze - one coming (SQUEEZE), or one about to end
## (CRASH) - on a company (D214).
enum Subject { COMPANY, INDUSTRY, SQUEEZE, CRASH }


## **A set of bands in one number** (docs/news-flow-chart.md §7.2, D242). A
## line's `moves` (and a whisper's `outcomes`) is a whole number with one bit
## for each band it fits, in the enum's order without ANY: CRASH is 1, DOWN 2,
## FLAT 4, UP 8, SURGE 16; FALLS_SHARPLY 1 ... RISES_SHARPLY 16. **0 means any**, as
## ANY did, and so does every bit set. It is an `@export_flags` field, so the
## Inspector shows one checkbox per band; the names there are written out in
## each script's annotation, in this same order.
##
## The bit for one band: 0 for ANY.
static func bit(band: int) -> int:
	if band <= 0:
		return 0
	return 1 << (band - 1)


## True when `actual` (never ANY) is one of the bands in `bits`, or `bits` is 0.
static func fits(bits: int, actual: int) -> bool:
	return bits == 0 or (bits & bit(actual)) != 0


## The bands in `bits`, lowest first; empty for 0.
static func bands_in(bits: int) -> Array[int]:
	var bands: Array[int] = []
	var band: int = 1
	while bits >> (band - 1) > 0:
		if bits & bit(band):
			bands.append(band)
		band += 1
	return bands


## The band for an `EarningsRegime` value.
static func regime_band(regime: EarningsRegime.Value) -> Regime:
	match regime:
		EarningsRegime.Value.GROWTH:
			return Regime.GROWTH
		EarningsRegime.Value.STEADY:
			return Regime.STEADY
		EarningsRegime.Value.SLOWING:
			return Regime.SLOWING
		EarningsRegime.Value.DECLINE:
			return Regime.DECLINE
	return Regime.DISTRESS


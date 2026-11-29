class_name WhisperRound
extends RefCounted
## The whispers heard at the end of one year, about the next
## (docs/stalkleheads-design.md §8.4, decisions.md D205). Chosen by
## `NewsSelector.whispers_for`; pure data, read by the screens.
##
## The first round is heard at the end of year 1, about year 2: trading opens
## in year 1, so there is nothing to act on before it (decisions.md D207). The
## last year has no round: there is no next year to whisper about.
##
## **Never sent.** Every peer works it out from the history and the kept draws
## it already holds, and caches it on `EarningsMarket.whisper_rounds` (shared)
## and `EarningsMarket.personal_whisper_rounds` (each player's own, D245).


## One whisper as heard. A squeeze or crash whisper foretells an event, not
## an outcome band, so `said` and `truth` mean nothing for it; whether it came
## true is `NewsSelector.squeeze_whisper_came_true` (D214).
class Line:
	extends RefCounted
	var id: StringName = &""
	## The company or industry it names.
	var subject: StringName = &""
	var about: NewsBands.Subject = NewsBands.Subject.COMPANY
	## The rating its source has when it is heard, which decides how far it
	## is from the truth. **Never for the screen** since D250: a player sees
	## the source's name and its claim, and learns its rating from its record.
	var source: WhisperRules.Source = WhisperRules.Source.GOSSIP
	## Which of the match's five named sources it is from
	## (`WhisperSources`, D250), and that source's name; -1 and empty for a
	## squeeze or crash whisper, which keeps showing "Questionable".
	var source_slot: int = -1
	var source_name: String = ""
	## The rating its source claims for it, for the screen (D250): never worse
	## than `source`, often better.
	var claimed: WhisperRules.Source = WhisperRules.Source.GOSSIP
	## The outcome it tells.
	var said: NewsBands.Outlook = NewsBands.Outlook.HOLDS
	## The outcome that really comes. **Not for the screen until the year it is
	## about has been played** (`is_settled`): before that it is next year's
	## earnings, which no player may see.
	var truth: NewsBands.Outlook = NewsBands.Outlook.HOLDS
	## What really comes, in percent (D249): a company's change in value, or
	## an industry's performance. **The same rule as `truth`**: not for the
	## screen until its year has been played.
	var change_percent: float = 0.0
	var text: String = ""
	## The player who alone hears it, for a personal whisper (design §8.5,
	## D245); empty for a shared one. **Never for the screen**: which whisper
	## is whose is for players to work out (D246). Tests and the balance tool
	## read it.
	var heard_by: StringName = &""

	## True for a squeeze or crash whisper (D214).
	func is_about_squeeze() -> bool:
		return about == NewsBands.Subject.SQUEEZE or about == NewsBands.Subject.CRASH


## The year whose end it was heard at; 1 or more.
var year: int = 0

## In the order they were drawn. May be empty.
var lines: Array[Line] = []

## Every line drawn, by id: what later rounds' bags count.
var drawn: Array[StringName] = []

## For a personal round (D245): the player it is for. Empty for a shared round
## and for one player's whole round (`NewsSelector.heard_by`).
var heard_by: StringName = &""

## For a personal round: where its lines go among the shared round's ordinary
## whispers, 0 for first (D246). Drawn from the player's own generator, so the
## order tells nobody which whisper is shared.
var place: int = 0


## The year these whispers are about.
func about_year() -> int:
	return year + 1


## True once the year it is about has been played, so its outcomes may be shown.
func is_settled(state: GameState) -> bool:
	return state != null and state.year >= about_year()


## The whispers naming `subject`: a company, or an industry.
func lines_about(subject: StringName) -> Array[Line]:
	var found: Array[Line] = []
	for line: Line in lines:
		if line.subject == subject:
			found.append(line)
	return found


## Every whisper as text, for tests comparing two peers.
func all_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	for line: Line in lines:
		out.append("%d %s %s %d %d %s %d %d %d %.4f=%s" % [
			year, line.id, line.subject, line.source, line.source_slot, line.source_name, line.claimed,
			line.said, line.truth, line.change_percent, line.text,
		])
	return out

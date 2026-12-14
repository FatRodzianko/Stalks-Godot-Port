class_name NewsMoves
extends RefCounted
## The moves a news line's movement conditions read (`MoveCondition`,
## decisions.md D302): each industry's and each company's move in one year, in
## percent, and the check of a line's conditions against them.
##
## **Which year.** Every line reads the moves of the year it is drawn in:
## - market news, this year's as they stand without its own dollars - the
##   industries' moves, which are set before any price, and each company priced
##   without the news (`MovesBeforeNews`, D301);
## - industry headlines, company news and chatter, this year's as played: each
##   industry's performance and each company's price move (`NewsSelector`);
## - a whisper, heard at the end of a year about the next, the year just
##   played, which is the last one anybody has seen.
##
## A company not trading that year has no move, so a condition naming it
## never holds. Pure: no nodes, no autoloads, no draws.


## Each industry's move in percent, by id.
var industry_moves: Dictionary[StringName, float] = {}

## Each company's move in percent, by id; -100 for one that failed.
var company_moves: Dictionary[StringName, float] = {}


## The moves of a year already played: each industry's performance, and the
## price move of each company that traded through it (`company_move_percent`).
static func of_played_year(result: EarningsYearResult) -> NewsMoves:
	var moves: NewsMoves = NewsMoves.new()
	if result == null:
		return moves
	moves.industry_moves.assign(result.industry_performance)
	for company_id: StringName in result.regimes:
		moves.company_moves[company_id] = NewsSelector.company_move_percent(result, company_id)
	return moves


## The moves market news is chosen by: this year's, without its dollars (D301).
static func before_market_news(this_year: MovesBeforeNews) -> NewsMoves:
	var moves: NewsMoves = NewsMoves.new()
	moves.industry_moves.assign(this_year.industry_moves)
	moves.company_moves.assign(this_year.company_moves)
	return moves


## True when `line` may be drawn as far as its movement conditions go: it has
## none, or any one of them holds. `own_company` and `own_industry` are what
## the line would be about if drawn now (`MoveCondition.Target`): the company,
## or empty for a line about an industry; and the industry, the company's for a
## company. Read with `get`, so it works on any kind of line.
func allows(line: Resource, own_company: StringName, own_industry: StringName) -> bool:
	var stored: Variant = line.get(&"move_conditions")
	if not stored is Array:
		return true
	var conditions: Array = stored
	if conditions.is_empty():
		return true
	for condition: Variant in conditions:
		if condition is MoveCondition and holds(condition as MoveCondition, own_company, own_industry):
			return true
	return false


## True when `condition`'s target moved one of the ways it asks for.
func holds(condition: MoveCondition, own_company: StringName, own_industry: StringName) -> bool:
	var found: Dictionary[StringName, float] = industry_moves
	var reads_company: bool = false
	var id: StringName = condition.target_id
	match condition.target:
		MoveCondition.Target.COMPANY:
			found = company_moves
			reads_company = true
		MoveCondition.Target.ITS_SUBJECT:
			id = own_industry
			if not own_company.is_empty():
				found = company_moves
				reads_company = true
				id = own_company
		MoveCondition.Target.ITS_INDUSTRY:
			id = own_industry
	if id.is_empty() or not found.has(id):
		return false
	# A company's move is banded by a company's edges, an industry's by an
	# industry's (D429).
	var band: NewsBands.Move = NewsSelector.move_band(found[id])
	if reads_company:
		band = NewsSelector.company_move_band(found[id])
	return NewsBands.fits(condition.moves, band)

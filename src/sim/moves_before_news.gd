class_name MovesBeforeNews
extends RefCounted
## This year's moves as they stand before the year's market news adds its
## dollars: what the market news is chosen by (decisions.md D301).
##
## Market news is part of this year's prices, and the year's mood and moves
## come from those prices, so the news cannot be chosen by the moves it is
## part of. It is chosen instead by the year worked out without it - every
## company priced as it will be, squeeze and all, with no news dollars - and then
## its dollars are added. So a line that needs a bull year or Energy up is drawn
## in the year that shows them, not the year after (D301 replaces D154's and
## D209's "last year's mood and move" for market news).
##
## Worked out by `EarningsYearResolver.moves_before_news` on copies of the
## companies, so working it out changes nothing. The industries' moves are set
## before any price, so they are the year's own; they are copied here for a
## line's movement conditions (`NewsMoves`, D302).


## Each company alive at the start of the year: its move in percent, -100 for
## one that would fail.
var company_moves: Dictionary[StringName, float] = {}

## Each industry's move this year in percent, by id (`industry_performance`).
var industry_moves: Dictionary[StringName, float] = {}

## The index's move in percent, from the same moves (`index_move_percent`).
var index_move_percent: float = 0.0

## The mood that index move reports.
var mood: MarketMood.Value = MarketMood.Value.BULL


## Moves for a test or a tool: the index move and the mood it reports.
static func of_index_move(move_percent: float) -> MovesBeforeNews:
	var moves: MovesBeforeNews = MovesBeforeNews.new()
	moves.index_move_percent = move_percent
	moves.mood = EarningsYearResolver.mood_for(move_percent)
	return moves

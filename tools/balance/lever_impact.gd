extends RefCounted
## Price impact, a study lever (docs/stalkleheads-tuning.md, "Price impact - a
## study"). **Not a game rule**: the game trades every order at the posted
## price whatever its size. For the balance tool only; nothing in the game may
## use it.
##
## The rule studied: a trader who trades a lot of one company in one trading
## window pays for it. The q-th share it trades in that company that window
## costs (or, sold, gets) the posted price moved against it by
##
##     2 * strength * q / shares_outstanding, at most `limit`
##
## so over a whole order the average is `strength * fraction traded`: at
## strength 0.10, trading 10% of a company's shares costs about 1% more than
## the posted price, trading all of them about 10%. Buys pay more, sells get
## less. The difference goes to nobody: it is the price of size.
##
## Counted per trader, per company, per window, in both directions together
## (selling 100 then buying 100 is 200 shares of size). One trader's size never
## changes another's price, so the study does not decide what multiplayer would
## do; see the tuning doc. The bond and the index have no shares outstanding and
## trade at the posted price.
##
## Every amount is whole dollars, rounded against the trader.


## How strong the impact is; 0 = none.
var strength: float = 0.0
## The most a single share's price can move, as a fraction of the posted price.
var limit: float = 0.5

## Shares traded so far this window, by "trader|company".
var _traded: Dictionary[String, int] = {}

## What it cost, for the report: by trader id, the value traded at posted
## prices and the extra paid on top. `orders` and `orders_over` count orders,
## and the orders whose extra was more than 1% of their value.
var value_by: Dictionary[StringName, int] = {}
var extra_by: Dictionary[StringName, int] = {}
var orders_by: Dictionary[StringName, int] = {}
var orders_over_by: Dictionary[StringName, int] = {}


func _init(impact_strength: float = 0.0, impact_limit: float = 0.5) -> void:
	strength = impact_strength
	limit = impact_limit


## A new window: nobody has traded anything yet.
func new_window() -> void:
	_traded = {}


## The extra a trader pays on `count` shares of `asset_id` at `price`, if it
## traded them now. Changes nothing.
func extra_for(trader_id: StringName, asset_id: StringName, price: int, count: int, state: GameState) -> int:
	var shares: int = _shares_outstanding(asset_id, state)
	if strength <= 0.0 or shares <= 0 or count <= 0 or price <= 0:
		return 0
	var before: int = _traded.get(_key(trader_id, asset_id), 0)
	var area: float = _area(before + count, shares) - _area(before, shares)
	return ceili(float(price) * area - 0.000001)


## Records `count` shares traded and returns the extra paid on them.
func trade(trader_id: StringName, asset_id: StringName, price: int, count: int, state: GameState) -> int:
	if count <= 0 or price <= 0:
		return 0
	var extra: int = extra_for(trader_id, asset_id, price, count, state)
	var key: String = _key(trader_id, asset_id)
	_traded[key] = _traded.get(key, 0) + count
	value_by[trader_id] = value_by.get(trader_id, 0) + count * price
	extra_by[trader_id] = extra_by.get(trader_id, 0) + extra
	orders_by[trader_id] = orders_by.get(trader_id, 0) + 1
	if extra * 100 > count * price:
		orders_over_by[trader_id] = orders_over_by.get(trader_id, 0) + 1
	return extra


## The most shares `budget` buys, extra included.
func affordable(trader_id: StringName, asset_id: StringName, price: int, budget: int, state: GameState) -> int:
	if price <= 0 or budget <= 0:
		return 0
	@warning_ignore("integer_division")
	var high: int = budget / price
	if strength <= 0.0 or _shares_outstanding(asset_id, state) <= 0:
		return high
	var low: int = 0
	while low < high:
		@warning_ignore("integer_division")
		var middle: int = (low + high + 1) / 2
		if middle * price + extra_for(trader_id, asset_id, price, middle, state) <= budget:
			low = middle
		else:
			high = middle - 1
	return low


## The integral of the per-share move from 0 to q shares, in fractions of the
## price: `strength * q^2 / S` up to where the move reaches `limit`, then a
## straight line at `limit`.
func _area(q: int, shares: int) -> float:
	var at_limit: float = limit * float(shares) / (2.0 * strength)
	var amount: float = float(q)
	if amount <= at_limit:
		return strength * amount * amount / float(shares)
	return strength * at_limit * at_limit / float(shares) + limit * (amount - at_limit)


static func _shares_outstanding(asset_id: StringName, state: GameState) -> int:
	var company: CompanyState = state.market.company_by_id(asset_id)
	if company == null:
		return 0
	return company.shares_outstanding


static func _key(trader_id: StringName, asset_id: StringName) -> String:
	return "%s|%s" % [trader_id, asset_id]

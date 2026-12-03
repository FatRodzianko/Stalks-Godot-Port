class_name MarginSaleText
extends RefCounted
## A margin call's forced sale in words, one line per holding sold: the board's
## short code, the shares, the price and what they raised (decisions.md D311).
##
## **One wording for both ends of the sale.** READY's margin call question lists
## what *would* be sold (`MarginRules.forced_sale_plan`) and the panel after the
## year lists what *was* sold (`MarginYearChange.forced_sales`, which is that
## same plan carried out at step 0 of the year). Both print through here, so
## the two can only differ if the sales themselves do.
##
## Presentation only: it formats sales it is given and computes nothing but
## each line's product, which `Sale.proceeds` already defines.


## One line per sale, in the order given: "ACME: 12 shares at $103, $1,236".
## A row no longer on the board is named by its id.
static func lines(sales: Array[MarginYearChange.Sale], state: GameState) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for sale: MarginYearChange.Sale in sales:
		out.append("%s: %d shares at %s, %s" % [
			_symbol(sale.stalk_id, state), sale.shares,
			Palette.format_money(sale.price), Palette.format_money(sale.proceeds()),
		])
	return out


## What the sales raised, all together.
static func total(sales: Array[MarginYearChange.Sale]) -> int:
	var sum: int = 0
	for sale: MarginYearChange.Sale in sales:
		sum += sale.proceeds()
	return sum


static func _symbol(stalk_id: StringName, state: GameState) -> String:
	var stalk: StalkState = state.stalk_by_id(stalk_id)
	if stalk == null or stalk.definition == null:
		return String(stalk_id)
	return stalk.definition.board_symbol()

class_name GlossaryLinks
extends RefCounted
## Which tooltip leads to which glossary term (decisions.md D416).
##
## A term on screen is a control with one of `TermTips`' texts as its tooltip.
## This is the one table saying which of those texts has an entry in the
## glossary (`GlossaryList`), so nothing at the places that set a tooltip has
## to know about the glossary. `GlossaryPointer` reads it.
##
## **To link another term**, add a line to `_build`. The term must be a
## heading in `GlossaryList`; `tests/unit/test_glossary_links.gd` checks that.
##
## No state besides the table. Every function is static.


static var _terms: Dictionary[String, String] = {}


## The glossary term for a control showing `tooltip`, or "" when it has none.
## Spaces and line breaks do not count: a tooltip is wrapped before it is set.
##
## **The tooltip only has to start with a linked text.** A sortable heading's
## tooltip is its term's text with "Click to sort." after it, and some others
## add a line of their own. Matching the whole tooltip missed every one of
## those headings: found in play on 2026-12-13. The longest match wins.
static func term_for(tooltip: String) -> String:
	if tooltip.is_empty():
		return ""
	if _terms.is_empty():
		_build()
	var shown: String = _squeezed(tooltip)
	var best: String = ""
	for linked: String in _terms:
		if shown.begins_with(linked) and linked.length() > best.length():
			best = linked
	return _terms.get(best, "")


## Every term some tooltip leads to. For tests.
static func linked_terms() -> PackedStringArray:
	if _terms.is_empty():
		_build()
	var out: PackedStringArray = PackedStringArray()
	for term: String in _terms.values():
		if not out.has(term):
			out.append(term)
	return out


static func _build() -> void:
	_link(TermTips.SYM, "Ticker")
	_link(TermTips.HELD, "Share")
	_link(TermTips.EPS, "Earnings per share (EPS)")
	_link(TermTips.PE, "Price-earnings (P/E) ratio")
	_link(TermTips.INDUSTRY_PE, "Price-earnings (P/E) ratio")
	_link(TermTips.MARKET_PE, "Price-earnings (P/E) ratio")
	_link(TermTips.DIVIDEND, "Dividend")
	_link(TermTips.INDEX_LEVEL, "Market index")
	_link(TermTips.MOOD, "Bull market")
	_link(TermTips.RISK_FREE, "Risk-free rate")
	_link(TermTips.REVENUE, "Revenue")
	_link(TermTips.EXPENSES, "Expenses")
	_link(TermTips.PROFIT, "Profit")
	_link(TermTips.MARGIN, "Profit margin")
	_link(TermTips.EARNINGS_YIELD, "Yield")
	_link(TermTips.LEDGER_EARNINGS, "Earnings")
	_link(TermTips.MARGIN_OWED, "Margin account")
	_link(TermTips.BUYING_POWER, "Margin account")
	_link(TermTips.BUY_ON_MARGIN, "Margin account")
	_link(TermTips.EQUITY_PERCENT, "Margin call")
	_link(TermTips.MARGIN_CALL, "Margin call")
	_link(TermTips.margin_interest(), "Interest")
	_link(TermTips.STALKS_VALUE, "Portfolio")
	_link(TermTips.NET_WORTH, "Net worth")
	_link(TermTips.short_interest(), "Short sale")


static func _link(tooltip: String, term: String) -> void:
	_terms[_squeezed(tooltip)] = term


static func _squeezed(text: String) -> String:
	return " ".join(_words(text))


static func _words(text: String) -> PackedStringArray:
	return text.replace("\n", " ").split(" ", false)

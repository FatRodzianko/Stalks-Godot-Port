class_name SameYearRules
extends RefCounted
## "Required same year" links between news lines (docs/news-flow-chart.md
## §7.4, decisions.md D244): which lines may lead which, and where a follower
## is drawn. Shared by `NewsSelector`, which draws followers, by
## `ContentLibrary`'s validator, which refuses links that could never work, and
## by the News Flow tab, which offers only links that would be allowed.
##
## **A follower** has ids in its `requires_same_year`: its **leaders**. It may
## be drawn only in a year in which every leader was drawn, and in such a year
## it comes first for its slot. Market news, headlines, company news and
## chatter are drawn in that order in a year, so only an earlier kind may lead
## a later one: market news leads headlines, company news and chatter;
## headlines lead company news and chatter; company news leads chatter. A
## whisper is in neither role, and market news can never follow.
##
## **Its target.** A headline is drawn for one industry and company news for
## one company. A follower that names its own is drawn for that one. An
## "(any)" follower goes to its leader's target: market news's Target Industry
## for a headline, its Target Company for company news. Chatter is drawn for
## whichever trader it fits, so it has no target.
##
## Pure: no nodes. Uses only `is` and `get` on a line, so the editor tool can
## call it on items that are placeholders (D224).


## Where in a year each kind is drawn. `NONE` for a whisper or anything else.
enum DrawStage { NONE = -1, MARKET, INDUSTRY, COMPANY, CHATTER }

## The field holding a follower's leaders.
const FIELD: StringName = &"requires_same_year"


## Where in a year `line` is drawn.
static func stage(line: Resource) -> DrawStage:
	if line is MarketNews:
		return DrawStage.MARKET
	if line is IndustryReport:
		return DrawStage.INDUSTRY
	if line is CompanyNews:
		return DrawStage.COMPANY
	if line is NpcChatter:
		return DrawStage.CHATTER
	return DrawStage.NONE


## Whether `line` is of a kind that can follow at all.
static func can_follow(line: Resource) -> bool:
	return stage(line) > DrawStage.MARKET


## Whether `leader` may be required in the same year by `follower`: an earlier
## kind in the year.
static func may_lead(leader: Resource, follower: Resource) -> bool:
	var lead: DrawStage = stage(leader)
	return lead != DrawStage.NONE and can_follow(follower) and lead < stage(follower)


## The ids `line` requires in the same year; empty for a kind without them.
static func leaders_of(line: Resource) -> Array[StringName]:
	var leaders: Array[StringName] = []
	if line != null and FIELD in line:
		leaders.assign(line.get(FIELD))
	return leaders


## Whether `line` names no subject of its own and so takes its leader's: an
## any-industry headline, or company news with no company (any company, or any
## company of one industry, D243).
static func needs_target(line: Resource) -> bool:
	if line is IndustryReport:
		return StringName(line.get("industry_id")).is_empty()
	if line is CompanyNews:
		return StringName(line.get("company_id")).is_empty()
	return false


## The target `leader` hands to `follower`, or empty: only market news names
## one.
static func target_from(leader: Resource, follower: Resource) -> StringName:
	if not leader is MarketNews:
		return &""
	if follower is IndustryReport:
		return leader.get("target_industry")
	if follower is CompanyNews:
		return leader.get("target_company")
	return &""


## The different targets `follower`'s leaders hand it, sorted. The validator
## allows exactly one for a follower that `needs_target`.
static func leader_targets(follower: Resource, line_by_id: Dictionary) -> Array[StringName]:
	var targets: Array[StringName] = []
	for id: StringName in leaders_of(follower):
		var leader: Resource = line_by_id.get(id, null)
		if leader == null:
			continue
		var target: StringName = target_from(leader, follower)
		if not target.is_empty() and not targets.has(target):
			targets.append(target)
	targets.sort_custom(_by_text)
	return targets


## The industry or company `follower` is drawn for: its own, or else its
## leaders' one target; empty for chatter, or when there is no one target.
static func target_of(follower: Resource, line_by_id: Dictionary) -> StringName:
	if follower is IndustryReport and not needs_target(follower):
		return follower.get("industry_id")
	if follower is CompanyNews and not needs_target(follower):
		return follower.get("company_id")
	var targets: Array[StringName] = leader_targets(follower, line_by_id)
	if targets.size() == 1:
		return targets[0]
	return &""


static func _by_text(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)

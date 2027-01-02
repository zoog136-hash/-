extends RefCounted
## Enhancement stages of the original skill cards (deck 41) and of the relic
## that raises a card grade: SpellBonus / BuffBonus rows with MinSpellLevel
## 1..4. A stage row stands in the place of the base row of the same bonus,
## application and character condition; stages are never summed.
##
## While a stage is on, the skill catalog reads its rows through a second
## player_skills523 (staged()) that hands the stage rows on as base rows, so
## every reader of a skill, its child spells and its InvokeOptions follows
## without a rule of its own. Without a stage the first one is used and
## nothing here runs.
##
## A spell with a SpellLevelFrom row takes the stage of the card named there
## (쇼크 스턴's 55364 the one of 쇼크 스턴(마스터) 55354), any other the stage of the
## spell that casts it.
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const DECK := 41
const MAX_STAGE := 4
const DEPTH := 6
## Links that name another skill, not a part of this one.
const NOT_PARTS: Array[String] = ["RequiredSpellClassID", "RequiredChangeCastGroupSpellClassID", "RequiredSpellClassIDForChangeAttackChangeAmmo",
	"RequiredOwnerSpellClassID", "LearnSpellClassID", "EquipSpellClassID", "MapSpellClassID", "PossessItemSpellClassID", "SkillTreeSpellClassID", "OverrideOriginSpellClassID"]

## Spells the rows link by a node (SpellCompositionNode, MultipleSpellGroup) or by
## name only: a skill -> the tier with a card of its own, a tier -> what it runs.
## Each picked spell names that card itself (SpellLevelFrom).
const PICKED := {
	17324:[104621], # 래피드 샷 -> BuffClass 94602
	44262:[44292, 44302], # 데스 샷 #1타, #2타
	29152:[30822], 30822:[64961], # 썬더 그랩 -> (임팩트)
	36202:[116764, 116774, 116784], # 다크 블레이드(어벤져) #홀드
	118064:[41611], 41611:[79432], # 세인트 크로스 -> (디바인)
	34922:[54734], 54734:[89072], # 다크 소울 -> (어벤져)
	47652:[66291], # 베놈 마스터리 -> (데스티니)
	69251:[69481], 69481:[69961, 107523, 107893], # 체인 라이트닝 -> (미스틱)
	96002:[96022], # 라이프 서클 -> (에이스)
	116354:[88712], # 다크 언데드 #Node -> #효과
	6283:[6293]} # 쉐도우 쇼크 -> #스턴 (its InvokeOption's success option)
## Fields of the resolved skill that hold a number of a card's rows: card's spell
## -> [field, "spell" / "buff", ID, BonusType, whole]. A stage adds the rise of
## that row; with `whole` it scales the field by rise / whole.
##  - 세인트 크로스(디바인): the game's damage is its own estimate (node 874 is not in the
##    tables), so it grows as 80 + 17d5 (average 131) of 79432 does. 추정.
##  - 라이프 서클(에이스): the amounts of its RestorationIDs are not in the tables. Its
##    text says +5 % a stage and each stage is 10 IDs higher. 추정.
const FIELDS := {
	17324:[["power", "buff", 94602, "RangeDamage", 0]],
	41611:[["power", "spell", 79432, "SpellDamageBase", 131]],
	54734:[["heal", "buff", 62704, "KillNPCFixedDrainHP", 0]],
	66291:[["tick_damage", "buff", 68521, "PoisonDamageDiceNumber", 0]],
	96022:[["heal", "spell", 96032, "RestorationID", 200]]}

var _parts: Dictionary = {} # SpellClass ID -> _read()
## SpellClass ID -> PICKED and the spells an estimate runs for it (estimated_nodes523.json).
var also: Dictionary = {}
var _cards: Dictionary = {} # SpellClass ID -> {ID, GradeID} of its skill card, {} without one
var _sources: Dictionary = {} # spells a SpellTransformID row puts another one in the place of

static func at_stage(rows: Array, stage: int) -> Array:
	if stage <= 0: return rows
	var best: Dictionary = {}
	var keys: Array = []
	for entry: Dictionary in rows:
		var level: int = int(entry.link.get("MinSpellLevel", 0))
		# CharacterLevel 0 and 1 are both every level (마크스맨 58533).
		var from: int = int(entry.link.get("CharacterLevel", 0))
		var key: Array = [int(entry.bonus.get("BonusTypeID", -1)), int(entry.bonus.get("BonusApplicationTypeID", 0)), int(entry.bonus.get("BonusApplicationTargetID", 0)),
			0 if from <= 1 else from, int(entry.link.get("CharacterClass", 0))]
		keys.append(key)
		if level <= stage and level > int(best.get(key, -1)): best[key] = level
	var result: Array = []
	for index: int in rows.size():
		var entry: Dictionary = rows[index]
		var level: int = int(entry.link.get("MinSpellLevel", 0))
		if level > 0 and level != int(best.get(keys[index], -1)): continue
		if level == 0 and int(best.get(keys[index], 0)) > 0: continue
		if level > 0:
			entry = entry.duplicate()
			entry["link"] = entry.link.duplicate()
			entry.link["MinSpellLevel"] = 0
			entry["stage523"] = level
			if entry.has("min_spell_level"): entry["min_spell_level"] = 0
		result.append(entry)
	return result

## {from, staged (it or its buffs have stage rows), spells, buffs}: what one spell's own rows name.
func _read(spell: int) -> Dictionary:
	if _parts.has(spell): return _parts[spell]
	var result: Dictionary = {"from":0, "staged":false, "spells":also.get(spell, []).duplicate(), "buffs":[]}
	_parts[spell] = result
	_links(ROWS.related("SpellBonus", "SpellClassID", spell), result)
	for buff: int in result.buffs: _links(ROWS.related("BuffBonus", "BuffClassID", buff), result)
	return result

func _links(rows: Array, result: Dictionary) -> void:
	for link: Dictionary in rows:
		var bonus: Dictionary = ROWS.row("Bonus", int(link.get("BonusID", 0)))
		var name: String = str(ROWS.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", ""))
		if int(link.get("MinSpellLevel", 0)) > 0: result.staged = true
		var value: int = int(bonus.get("Value", 0)) if bonus.get("Value") is int or bonus.get("Value") is float else 0
		if name == "SpellLevelFrom": result.from = value
		elif name == "InvokeOption":
			# Every ID a cast option may hold; one that is no spell has no rows.
			var option: Dictionary = ROWS.row("InvokeOption", int(bonus.get("BonusApplicationTargetID", 0)))
			for field: String in ["Param1", "Param2"]:
				var id: int = int(option.get(field, 0)) if option.get(field) != null else 0
				if id > 40 and id != 1000000 and not ROWS.row("SpellClass", id).is_empty(): _add(result.spells, id)
		elif name.ends_with("BuffClassID"): _add(result.buffs, value)
		elif name == "SpellTransformID":
			_sources[int(bonus.get("BonusApplicationTargetID", 0))] = true
			_add(result.spells, value)
		elif name.contains("SpellClassID") and name not in NOT_PARTS: _add(result.spells, value)

static func _add(list: Array, id: int) -> void:
	if id > 0 and id not in list: list.append(id)

## Every spell and buff the rows of `spell` lead to, itself included.
var _reaches: Dictionary = {}
func reach(spell: int) -> Dictionary:
	if not _reaches.has(spell):
		var result: Dictionary = {"spell":{}, "buff":{}}
		var open: Array = [[spell, DEPTH]]
		while not open.is_empty():
			var next: Array = open.pop_back()
			if result.spell.has(next[0]) or int(next[1]) <= 0: continue
			result.spell[next[0]] = true
			var part: Dictionary = _read(next[0])
			for buff: int in part.buffs: result.buff[buff] = true
			for child: int in part.spells: open.append([child, int(next[1]) - 1])
		_reaches[spell] = result
	return _reaches[spell]

## Whether a stage changes something `spell` runs, a replaced part (`swaps`) included.
static func touches(spell: int, stages: Dictionary, swaps: Dictionary) -> bool:
	if spell <= 0 or stages.is_empty(): return false
	if stages.roots.has(spell): return true
	for from: int in stages.within:
		if stages.within[from].has(spell) and stages.meets.has(int(swaps.get(from, 0))): return true
	return false

static func _meets(own: Dictionary, stages: Dictionary) -> bool:
	return stages.spell.keys().any(func(id: int) -> bool: return own.spell.has(id)) or stages.buff.keys().any(func(id: int) -> bool: return own.buff.has(id))

func card_of(spell: int) -> Dictionary:
	if not _cards.has(spell):
		_cards[spell] = {}
		for card: Dictionary in ROWS.related("BuffCard", "SpellClassID", spell):
			# A card that cannot be raised is none (23261 "[미사용] 기사 광역" of 데몰리션's 98831).
			if int(card.get("BuffCardDeckID", 0)) == DECK and not ROWS.related("BuffCardLevelUpMapping", "BuffCardID", int(card.ID)).is_empty(): _cards[spell] = {"ID":int(card.ID), "GradeID":int(card.get("GradeID", 0))}
	return _cards[spell]

## {"spell":{ID: stage}, "buff":{ID: stage}} of everything the spells `roots`
## run. `card_stage`: a card row -> its stage. `apart`: spells bound in
## relic_spell_effects, which adds their own rows. "roots": the roots that run
## one of those; "within": a replaced spell -> the roots that run it; "meets":
## the spells that lead to one of those (touches).
var _generation: int = -1
func _fresh() -> void:
	if _generation == ROWS.cache_generation(): return
	_generation = ROWS.cache_generation()
	for memo: Dictionary in [_parts, _cards, _sources, _reaches]: memo.clear()

## Reads for about `usec` what collect() needs; true when nothing is left.
func read_ahead(roots: Array, usec: int) -> bool:
	_fresh()
	var until: int = Time.get_ticks_usec() + usec
	for root: int in roots:
		if _reaches.has(root): continue
		if Time.get_ticks_usec() >= until: return false
		for spell: int in reach(root).spell:
			card_of(spell)
			var from: int = int(_read(spell).from)
			if from > 0: card_of(from)
	return true

func collect(roots: Array, card_stage: Callable, apart: Dictionary) -> Dictionary:
	_fresh()
	var found: Dictionary = {"spell":{}, "buff":{}, "roots":{}, "within":{}, "meets":{}, "lent":{}, "plain":{}, "laid":{}}
	var stages: Dictionary = {}
	for root: int in roots: _walk(root, 0, card_stage, apart, stages, found, {}, DEPTH, root)
	# A buff laid by a spell that names its card keeps to that card: 카운터 리벤지(다크로드)
	# 65121 only borrows the 54232 of 다크 언데드, and its card's text has no MR.
	var owned: Dictionary = {}
	for spell: int in _parts:
		if int(_parts[spell].from) > 0:
			for buff: int in _parts[spell].buffs: owned.get_or_add(buff, {})[int(_parts[spell].from)] = true
	for buff: int in found.lent:
		if not owned.has(buff): found.buff[buff] = maxi(int(found.lent[buff]), int(found.buff.get(buff, 0)))
	# ... and the other way: what 65121 lays stays plain at a stage of 다크 언데드.
	for spell: int in found.laid:
		if _parts[spell].buffs.any(func(buff: int) -> bool: return found.buff.has(buff) and owned.has(buff) and not found.laid[spell].keys().any(func(card: int) -> bool: return owned[buff].has(card))): found.plain[spell] = true
	for part: String in ["lent", "laid"]: found.erase(part)
	if not found.spell.is_empty() or not found.buff.is_empty():
		for spell: int in _parts.keys():
			if _meets(reach(spell), found): found.meets[spell] = true
		for root: int in roots:
			if found.meets.has(root): found.roots[root] = true
			for part: int in reach(root).spell:
				if _sources.has(part): found.within.get_or_add(part, {})[root] = true
	_reaches.clear()
	return found

func _walk(spell: int, inherited: int, card_stage: Callable, apart: Dictionary, stages: Dictionary, found: Dictionary, seen: Dictionary, depth: int, under: int) -> void:
	if depth <= 0 or seen.has(spell): return
	seen[spell] = true
	var part: Dictionary = _read(spell)
	var named: int = int(part.from) if int(part.from) > 0 else spell
	if not stages.has(named):
		var card: Dictionary = card_of(named)
		stages[named] = -1 if card.is_empty() else clampi(int(card_stage.call(card)), 0, MAX_STAGE)
	# A named spell without a card has the stage it got itself (일루전 카운터(레전드) 95612 for 95622).
	if int(part.from) > 0 or int(stages[named]) >= 0: under = named
	if not part.buffs.is_empty(): found.laid.get_or_add(spell, {})[under] = true
	var stage: int = int(stages[named]) if int(stages[named]) >= 0 else (int(found.spell.get(named, 0)) if int(part.from) > 0 else inherited)
	if named == spell and apart.has(spell) and bool(part.staged):
		# relic_spell_effects raises this card whole (엑스칼리버 6631; its 87248 is the
		# same chance).
		stages[named] = 0
		stage = 0
	if stage > 0:
		found.spell[spell] = maxi(stage, int(found.spell.get(spell, 0)))
		var laid: Dictionary = found.buff if int(stages[named]) >= 0 else found.lent
		for buff: int in part.buffs: laid[buff] = maxi(stage, int(laid.get(buff, 0)))
	for next: int in part.spells: _walk(next, stage, card_stage, apart, stages, found, seen, depth - 1, under)

## The reader of `source` with the stage rows of `stages` as base rows. It has
## memos of its own; settings and bindings stay shared.
const SHARED: Array[String] = ["bindings", "source_mode", "source_identity", "source_fallback_status", "active_sha256", "last_error", "material_holds", "relic_source_input_status",
	"estimated_rules", "recovery_rules", "progression_rules", "approx_policy", "equip_spell_items", "map_spell_skipped", "_elven_gravity_profile", "_clan_book_profiles"]
const TRANSFORMS: Array[String] = ["_binding_order", "_source_transforms", "_source_transforms_generation", "_transform_candidates", "_skill_transforms"]
static func staged(source: RefCounted, stages: Dictionary) -> RefCounted:
	var result: RefCounted = source.get_script().new()
	for field: String in SHARED: result.set(field, source.get(field))
	result.revision = source.revision
	result.stages = stages
	# No stage row names a replacement: what the plain reader found stays.
	for field: String in TRANSFORMS: result.set(field, source.get(field))
	result.plain = source
	result._folded = source._folded # shared: a profile opens through `source`
	result.profiles = source.profiles.duplicate(false)
	for id: String in source.profiles:
		var profile: Dictionary = _profile(source.profiles[id], stages)
		if not is_same(profile, source.profiles[id]): result.profiles[id] = profile
	return result

static func _profile(profile: Dictionary, stages: Dictionary) -> Dictionary:
	var spell: int = int(stages.spell.get(int(profile.get("row", {}).get("ID", 0)), 0))
	var buffs: bool = profile.get("buffs", []).any(func(buff: Dictionary) -> bool: return stages.buff.has(int(buff.row.ID)))
	var parts: Array = profile.get("components", []) + profile.get("execution_graph", {}).get("spells", [])
	var inner: bool = parts.any(func(part: Dictionary) -> bool: return not is_same(_profile(part, stages), part))
	if spell <= 0 and not buffs and not inner: return profile
	var result: Dictionary = profile.duplicate(false)
	result["bonuses"] = at_stage(profile.get("bonuses", []), spell)
	result["buffs"] = profile.get("buffs", []).map(func(buff: Dictionary) -> Dictionary:
		var stage: int = int(stages.buff.get(int(buff.row.ID), 0))
		return buff if stage <= 0 else buff.merged({"bonuses":at_stage(buff.bonuses, stage)}, true))
	if profile.has("components"): result["components"] = profile.components.map(func(part: Dictionary) -> Dictionary: return _profile(part, stages))
	if profile.has("execution_graph"): result["execution_graph"] = profile.execution_graph.merged({"spells":profile.execution_graph.spells.map(func(part: Dictionary) -> Dictionary: return _profile(part, stages))}, true)
	return result

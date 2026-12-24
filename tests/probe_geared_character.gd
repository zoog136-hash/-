extends RefCounted
## A normal long-time player at Lv 90, ready to use (기사 / 요정 / 마법사).
##   const GEARED = preload("res://tests/probe_geared_character.gd")
##   QA.enter_game(w, job); await QA.wait_for_aden_source(tree, w)   # job picked in the real class window
##   (stand outside the safe zone first: 어드밴스 스피릿 is refused in a village)
##   var sheet: Dictionary = GEARED.outfit(w, job)                    # wears, owns, casts and drinks everything
##   GEARED.hold(w)            # call again before a long run: every buff stays on
##   GEARED.stock(w, 300)      # 강력 체력 회복제 #236 in the HUD potion slot
## Only 일반..희귀 gear, up to 영웅 skills and cards. Nothing 전설/신화, no paid-only item.
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const BASE = preload("res://scripts/lineagem_base508.gd")
const BOOK = preload("res://scripts/collections/item_book523_runtime.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const LEVEL := 90
const POTION := 236
## [ItemClass ID, enchant]. Knight = the first report's gear plus a rune.
const JOBS := {
	"기사":{"stats":["STR","CON","DEX"],"gear":[[114182,7],[114162,7],[114172,7],[603,7],[114192,7],[114202,7],[513,7],[1171,5],[394,0],[677,0],[915,0],[659,0],[3052,8],[882,4]],
		"cards":{"변신":103,"마법인형":402,"성물":21428},"drinks":[335,235,855,859],"slots":["카운터 배리어","쇼크 스턴"]},
	"요정":{"stats":["DEX","CON","STR"],"gear":[[114182,7],[114162,7],[114172,7],[603,7],[114192,7],[114202,7],[608,7],[1172,5],[290,0],[672,0],[915,0],[659,0],[134051,8],[883,4]],
		"cards":{"변신":381,"마법인형":412,"성물":21438},"drinks":[321,235,856,859],"slots":["트리플 애로우"]},
	"마법사":{"stats":["INT","CON","WIS"],"gear":[[614,7],[613,7],[114172,7],[603,7],[114192,7],[114202,7],[612,7],[1173,5],[374,0],[673,0],[915,0],[659,0],[509,8],[885,4]],
		"cards":{"변신":115,"마법인형":40,"성물":21448},"drinks":[376,235,857,859],"slots":["콜 라이트닝","에너지 볼트"]}}
## 문양 [stage, tries]: the four first ones at 15 of 20 tries, the three later ones at 7.
const EMBLEMS := {"eva":[18,15],"paagrio":[18,15],"maphr":[18,15],"sayha":[18,15],"grankain":[9,7],"einhasad":[9,7],"shilen":[9,7]}
## Skills whose skill book is 전설 or higher in the original table (or has no book row): not learned.
## The catalog itself labels many of them "미확인"; every other passive / buff here has a 일반..영웅 book.
const TOO_RARE := ["팬텀 블레이드(베테랑)","리커버리 아머","쇼크 스턴(마스터)","클리어(베테랑)","그랜드 마스터: 스턴","그랜드 마스터: 카운터","소울 배리어","엘리멘탈 마스터","엘리멘탈 실드(스피릿)","스톰 샷(스피릿)","피어스 애로우","에이션트 레벨레이션","매직 마스터","매직 마스터(에이션트)","이뮨 투 함(에이션트)","엘븐 그레비티(스피릿)"]
const REAGENTS := [232,254,714]  # 정령옥, 마력의 돌, 흑요석: what buff spells burn
const HERO_SHARE := 5          # one of five drawable 영웅 cards owned
const BOOK_GRADE := 2          # item collections: 고급 or lower items only
const BOOK_ENCHANT := 7
const BOOK_AMOUNT := 5000      # and at most this many of one material
const BOOK_NOT := ["유일","신화","전설"]   # tokens of 전설+ results are stored as 일반 items: not ordinary

static func grant(w: Node, id: int, en: int, amount: int = 1) -> String:
	var before: Dictionary = w.item_instances.duplicate()
	INV.commit(w, [{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":en}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	for x: String in w.item_instances: if not before.has(x): return x
	return ""

static func refresh(w: Node) -> void:
	w._invalidate_equipment_static(); w.equipment_records_dirty = true; w._refresh_equipment_effects(); w._refresh_speed_modifiers()

static func sheet(w: Node) -> Dictionary:
	refresh(w)
	var res: Dictionary = {}
	for e: String in ["fire","water","wind","earth"]: res[e] = w._player_element_resistance(e)
	return {"hp":w._effective_max_hp(),"mp":w._effective_max_mp(),"ac":w._effective_ac(),"dg":w._effective_dg(),"er":w._effective_er(),"mr":w._effective_mr(),"reduction":w._damage_reduction_stat(),
		"magic_flat":w._protection_title_reduction(),"pve_flat":w._active_item_buff_total("pve_damage_reduction")+w._catalog_stat_sum("pve_damage_reduction")+int(w._equipment_inven_sum("pve_damage_reduction")),
		"pve_pct":{"melee":w._pve_reduction_percent("melee"),"ranged":w._pve_reduction_percent("ranged"),"magic":w._pve_reduction_percent("magic")},
		"growth_pct":w.growth.bonus("incoming_reduction:percent"),"resist":res,"stats":[w._effective_attribute("STR"),w._effective_attribute("DEX"),w._effective_attribute("CON"),w._effective_attribute("INT"),w._effective_attribute("WIS")],
		"skill":{"flat":w.original_skills.stat("damageReduction"),"pct":w.original_skills.stat("receivedReductionPct")},
		"potion87":w._source_hp_potion_parameters(87),"potion52":w._source_hp_potion_parameters(52),"stun_res":w._stun_resistance_stat(),"level":w.level,"job":w.job_class}

static func hold(w: Node) -> void:
	for d: Dictionary in [w.active_item_buffs, w.active_skill_buffs]:
		for b: Variant in d: if d[b] is Dictionary and d[b].has("remaining"): d[b].remaining = 1000000.0

static func stock(w: Node, amount: int) -> void:
	grant(w, POTION, 0, amount)
	for k: String in w.inventory: if k.contains("원본#%d" % POTION): w.ui_preferences[w.HUD_POTION_KEY] = k

static func card(w: Node, category: String, id: int) -> Dictionary:
	for r: Dictionary in w.catalog_db[category]: if int(r.get("source_card_id", 0)) == id: return r
	return {}

## Drawable cards (the original table lets a fusion give them, no server limit): every 일반·고급·희귀, 1 of 5 영웅.
static func own_cards(w: Node, wear: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for category: String in ["변신","마법인형","성물"]:
		var owned: Dictionary = {}; var hero: int = 0; var count: Dictionary = {}
		for r: Dictionary in w.catalog_db[category]:
			var src: Dictionary = DEF.row("BuffCard", int(r.get("source_card_id", 0)))
			if src.is_empty() or int(src.IsNoMergeOut) != 0 or int(src.ServerLimitSetID) != 0: continue
			var g: int = int(src.GradeID); var take: bool = g in [1,2,3]
			if g == 4: hero += 1; take = hero % HERO_SHARE == 0
			if int(src.ID) == int(wear[category]): take = true
			if take: owned[CARDS.card_id(r)] = true; count[g] = int(count.get(g, 0)) + 1
		w.card_draw_fusion.owned[category] = owned
		w.equipped_catalog[category] = BASE.canonical(card(w, category, int(wear[category])))
		out[category] = {"worn":w.equipped_catalog[category].get("name"),"grade":w.equipped_catalog[category].get("grade"),"owned_by_grade":count}
	w.card_collections.invalidate(); w.card_collections._ensure()
	out["collections"] = [w.card_collections._completed.size(), w.card_collections.core.definitions.size()]
	return out

static func own_book(w: Node) -> Array:
	var book: RefCounted = w.item_book523; book.ready()
	var state: Dictionary = BOOK.fresh()
	for cid: String in book.source.active_order:
		var c: Dictionary = book.source.collection(cid); var picks: Dictionary = {}
		if not str(c.tab) in ["UnIdentified","Identified","Dungeon","Level"] or int(c.level) > LEVEL: continue
		for slot: Dictionary in c.cards:
			for i: Dictionary in slot["items"]:
				var src: Dictionary = DEF.row("ItemClass", int(i.item_class_id))
				if BOOK_NOT.any(func(x: String) -> bool: return str(src.get("Name", "")).contains(x)): continue
				if int(i.enchant) <= BOOK_ENCHANT and int(i.bless) == 1 and int(i.amount) <= BOOK_AMOUNT and int(src.get("GradeID", 99)) <= BOOK_GRADE: picks[str(slot.id)] = {}
		if picks.size() == c.cards.size(): state.registered[cid] = picks
	book.import_state(state); book._refresh_stats()
	return [state.registered.size(), book.source.active_order.size()]

static func outfit(w: Node, job: String) -> Dictionary:
	var spec: Dictionary = JOBS[job]; var out: Dictionary = {"job":job,"steps":{}}
	while w.level < LEVEL: w.experience = w.exp_need; w._check_level_up(true, false)
	for stat: String in spec.stats:
		for i: int in 200:
			var left: int = w.stat_points
			if left <= 0: break
			w._on_stat_increase_requested(stat)
			if w.stat_points == left: break
	for slot: String in w.equipped_items: w.equipped_items[slot] = {}
	var worn: Array = []; var refused: Array = []
	for g: Array in spec.gear:
		var uid: String = grant(w, g[0], g[1])
		if uid.is_empty(): refused.append(g); continue
		w._equip_or_acquire_item(w.item_instances[uid].record, false, uid, "")
		(worn if w._is_instance_equipped(uid) else refused).append("+%d %s" % [g[1], w.item_instances[uid].record.name])
	out.worn = worn; out.refused = refused
	var cat = w.original_skills.catalog; var learned: Array = []; var buffs: Array = []
	for r: Dictionary in cat.class_records():
		if not str(r.get("grade")) in ["일반","고급","희귀","영웅","미확인"] or r.name in TOO_RARE or cat.minimum_level_for(r) > LEVEL: continue
		var passive: bool = str(r.get("activation")) == "passive"
		var buff: bool = not passive and str(r.get("mode")) in ["buff","local_buff"] and r.name != "버서커스" # 버서커스 trades defence away
		if passive or buff or r.get("name") in spec.slots:
			cat.learned[str(r.id)] = 1; learned.append([r.name, r.grade])
			if buff: buffs.append(r)
	cat.revision += 1; out.skills = learned
	out.steps.gear_skills = sheet(w)
	out.cards = own_cards(w, spec.cards); out.steps.cards = sheet(w)
	out.item_collections = own_book(w); out.steps.item_book = sheet(w)
	var grown: Dictionary = w.growth.state.duplicate(true)
	for id: String in EMBLEMS: grown.emblems[id] = {"stage":EMBLEMS[id][0],"attempts":EMBLEMS[id][1],"spent":0,"guaranteed":false,"absolute":0}
	out.emblem_problem = w.growth.validate(grown); w.growth.restore(grown); out.steps.emblems = sheet(w)
	var drunk: Array = []
	for id: int in spec.drinks:
		w.item_use_cooldowns = {}; var before: Array = w.active_item_buffs.keys(); var uid: String = grant(w, id, 0)
		var item: String = str(w.item_instances.get(uid, {}).get("name", ""))
		if item != "": w._on_inventory_item_activated(item + "@@@" + uid)
		if w.active_item_buffs.keys().all(func(k: Variant) -> bool: return before.has(k)): item += " (효과 없음: %s)" % w.hud.message_label.text
		drunk.append([item, w.active_item_buffs.keys().filter(func(k: Variant) -> bool: return not before.has(k))])
	for id: int in REAGENTS: grant(w, id, 0, 1000)
	var cast: Array = []; var failed: Array = []
	for r: Dictionary in buffs:
		w.skill_cooldowns = {}; w.skill_global_cooldown = 0.0; w.mp = 100000; w.hp = w._effective_max_hp()
		if w.original_skills.cast(r, true): cast.append(r.name)
		elif w.original_skills.progression.is_toggle(w.original_skills.catalog._resolved_reference(r)):
			w.original_skills.progression.on[str(r.id)] = true; cast.append(r.name + " (ON)") # switching ON saves the game, which this unsaved test host refuses
		else: failed.append([r.name, w.original_skills.cost_reason(w.original_skills.catalog._resolved_reference(r)), w.hud.message_label.text])
	out.drinks = drunk; out.casts = cast; out.cast_failed = failed
	hold(w)
	for i: int in w.quickslots.size(): w.quickslots[i] = {}
	for i: int in spec.slots.size(): w.quickslots[i] = {"kind":"skill","id":str(cat.record_for(spec.slots[i]).get("id", "")),"auto":true}
	out.sheet = sheet(w); out.buffs = [w.active_item_buffs.keys(), w.active_skill_buffs.keys()]; w._update_hud(); w.hp = w._effective_max_hp(); w.mp = w._effective_max_mp()
	return out

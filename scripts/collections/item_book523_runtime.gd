extends RefCounted
## World owner of the original 523 아이템 컬렉션 (item_book523_source.gd).
## A card is registered by consuming one ItemBookItem alternative from the bag
## exactly as the original row states it (ItemClassID, Enchant, BlessCode,
## Amount): a plain original equipment piece (not equipped, not locked) or
## a receipted original stack. The bag change and the registration are one
## atomic whole-save (world._save_game override); a failed save changes
## nothing. Saved under its own key (SAVE_KEY).
##
## 일부 등록: a card whose alternative needs N copies (Amount > 1) can be
## filled in steps. Registering takes what the bag holds (at least one, at most
## what is still missing); the running count is saved in state.partial
## ({cid: {card: {..., "progress": k}}}) and the card counts as registered
## only once k reaches N (it then moves to state.registered as before). A card
## in progress keeps the alternative it started with. Saves without "partial"
## read as no progress; registered cards stay complete.
##
## Earlier TWILIGHT 장비 컬렉션 records (equipment_collection_runtime, the
## guide data's 447 collections) are never changed: a registered legacy slot
## whose item matches a card of the same-named original collection is linked
## to that card (legacy_links) so it counts as registered here; a record that
## matches nothing stays only in its own save key.
##
## Effects: a complete original collection adds its slot bonuses (STAT_KEYS,
## the stat keys World already reads through equipment_collection_runtime).
## A complete legacy collection keeps its guide effect until one original
## collection linked to it is complete; from then the original one counts and
## the legacy one does not (effect_totals().suppressed_legacy), so one
## collection is never applied twice, also when the player's own items filled
## the original one before a link was possible (_own_twins).
## PvP rows act only between the player and AI users (world._pvp_stat,
## 2026-12-07). Every other type uses the code and the reader the card
## collections have for it (CARD_CODES), AttackAbleOverWeight the 83% weight
## rule (weight_penalty523). A type without a reader is listed as 미적용:
## HitSpecialResistanceScale (levels below 96 have no such row).
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const Source = preload("res://scripts/collections/item_book523_source.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const WEIGHT_RULE = preload("res://scripts/combat/weight_penalty523.gd")
const REFINE = preload("res://scripts/refine523/bless_refine523_service.gd")
const GROWTH96_SOURCE = preload("res://scripts/progression/growth96_source.gd")
## 각성서 supplies keep their own owner (no plain-count adoption here).
const AWAKENING_SUPPLY = preload("res://scripts/cards/native_awakening_supply.gd")
const SAVE_KEY := "item_book523"
const SCHEMA := 1
## Original BonusType -> World stat key (equipment_collection_stats.SUPPORTED).
const STAT_KEYS: Dictionary = {"HPPlus":"max_hp:flat","MPPlus":"max_mp:flat","MeleeHit":"melee_hit:flat","RangeHit":"ranged_hit:flat","MagicHit":"magic_hit:flat",
	"MeleeDamage":"melee_damage:flat","RangeDamage":"ranged_damage:flat","MagicDamage":"magic_damage:flat","DamageReduction":"damage_reduction:flat",
	"ArmorClass":"ac:flat","MagicResist":"mr:flat","RangeEvasion":"er:flat","CarryPlus":"weight_bonus:flat","SpellPower":"sp:flat",
	"Strength":"str:flat","Dexterity":"dex:flat","Constitution":"con:flat","Intelligence":"int:flat","Wisdom":"wis:flat","Charisma":"cha:flat",
	"ExperienceAdditionPercent":"experience_bonus:percent","AttackSpeedBonus":"attack_speed:percent","MoveSpeedBonus":"movement_speed:percent",
	"MeleeCritical":"melee_critical_rate:percent","RangeCritical":"ranged_critical_rate:percent",
	"CriticalMeleeDamage":"melee_critical_damage:flat","CriticalRangeDamage":"ranged_critical_damage:flat","CriticalMagicDamage":"magic_critical_damage:flat",
	"PVEMeleeHit":"pve_melee_hit:flat","PVERangeHit":"pve_ranged_hit:flat","PVEMagicHit":"pve_magic_hit:flat",
	"PVEMeleeAdditionDamage":"pve_melee_damage:flat","PVERangeAdditionDamage":"pve_ranged_damage:flat","PVEMagicAdditionDamage":"pve_magic_damage:flat",
	"PVEDamageReduction":"pve_damage_reduction:flat",
	"PVPMeleeAdditionDamage":"pvp_melee_damage:flat","PVPRangeAdditionDamage":"pvp_ranged_damage:flat","PVPMagicAdditionDamage":"pvp_magic_damage:flat",
	"PVPDamageReduction":"pvp_damage_reduction:flat","PVPDamageReductionPercent":"pvp_damage_reduction_rate:percent","PiercePVPDamageReduction":"pvp_ignore_damage_reduction:flat",
	"IgnorePVPDamageReductionPercent":"pvp_ignore_damage_reduction_rate:percent","PVPPierceDamageReductionPercent":"pvp_damage_amplification:percent",
	"DamageReductionPercent":"damage_reduction:percent","PierceDamageReductionPercent":"damage_amplification:percent",
	"PotionConsumeDelayDecreasePercent":"potion_cooldown:percent","EinasadSavingPercent":"blessing_consumption:percent",
	"AttackAbleOverWeight":"attack_over_weight:flag"}
## BonusType -> the card collections' code of the same original row.
const CARD_CODES = preload("res://scripts/cards/current523_collection_projection.gd")
## Bonuses aimed at one SpecialResistanceType (2) / ElementalType (3) target.
const TARGETED_KEYS: Dictionary = {"HitSpecialResistance:2:6":"stun_hit:percent","SpecialResistance:2:6":"stun_resistance:percent","SpecialResistance:2:7":"hold_resistance:percent","SpecialResistance:2:8":"fear_resistance:percent",
	"ElementalResistance:3:1":"fire_resistance:percent","ElementalResistance:3:2":"water_resistance:percent","ElementalResistance:3:3":"wind_resistance:percent","ElementalResistance:3:4":"earth_resistance:percent"}
## The guide data writes 물리 방어력 as AC -1 (World adds ac:flat to the shown
## AC); the original Bonus row stores it as +1.
const NEGATED_KEYS: Array[String] = ["ac:flat"]
const ROMAN: Dictionary = {"Ⅰ":"I","Ⅱ":"II","Ⅲ":"III","Ⅳ":"IV","Ⅴ":"V","Ⅵ":"VI","Ⅶ":"VII","Ⅷ":"VIII","Ⅸ":"IX","Ⅹ":"X"}

var world: Node
var source = Source.new()
var state: Dictionary = fresh()
## A saved value this build cannot read stays as it is and blocks registering.
var preserved_raw: Variant = null
var problem: String = ""
## Why the saved value is preserved unread (registering is blocked).
var save_problem: String = ""
var busy: bool = false
var _source_tried: bool = false
var _linked: bool = false
## Original collection id -> {legacy collection id: true}: the player's own
## item holds the card a legacy receipt would fill, so there is no link to
## save. Rebuilt with the links once per load, never saved.
var _own_twins: Dictionary = {}
var _bag: Dictionary = {}
var _bag_valid: bool = false
## ItemClassIDs the bag holds or the character wears, whether or not a card
## takes that copy (locked, worn, another enhancement or bless). See owned_ids.
var _held: Dictionary = {}
var _owned: Dictionary = {}
var _owned_valid: bool = false
## Test hook: a fixture reader instead of the original archive.
var test_reader: RefCounted

static func fresh() -> Dictionary:
	return {"schema":SCHEMA,"revision":0,"registered":{},"legacy_links":{}}

static func _int(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value))

static func _fail(message: String, code: String = "refused") -> Dictionary:
	return {"ok":false,"code":code,"message":message}

func configure(owner: Node) -> void:
	world = owner

## Loads the original tables on first use (not at boot) and links legacy
## records once per load.
func prepare() -> bool:
	if not _source_tried:
		_source_tried = true
		var started: int = FRAME_HITCH.now()
		if not source.load_source(test_reader): problem = source.problem
		FRAME_HITCH.detail("item_book.load", started)
	if not source.ready: return false
	if not _linked:
		_linked = true
		if link_legacy() > 0: _refresh_stats()
	return true

func ready() -> bool:
	return prepare() and preserved_raw == null

## --- Save ------------------------------------------------------------------

static func validate(value: Variant) -> String:
	if not value is Dictionary: return "아이템 컬렉션 저장 형식 오류"
	if int(value.get("schema", -1)) != SCHEMA or not _int(value.get("revision")): return "아이템 컬렉션 저장 버전 오류"
	var keys: Array[String] = ["registered","legacy_links"]
	if value.has("partial"): keys.append("partial")
	for key: String in keys:
		if not value.get(key) is Dictionary: return "아이템 컬렉션 저장 구조 손상: " + key
		for cid: Variant in value[key]:
			if not str(cid).is_valid_int() or not value[key][cid] is Dictionary: return "아이템 컬렉션 ID 형식 오류"
			for card: Variant in value[key][cid]:
				if not str(card).is_valid_int() or not value[key][cid][card] is Dictionary: return "아이템 컬렉션 카드 형식 오류"
				if key == "partial":
					var entry: Dictionary = value[key][cid][card]
					if not _int(entry.get("progress")) or int(entry.progress) < 1 or not _int(entry.get("item_class_id")) or not _int(entry.get("amount")) or int(entry.progress) >= int(entry.amount):
						return "아이템 컬렉션 일부 등록 형식 오류"
	return ""

func import_state(value: Variant) -> void:
	preserved_raw = null
	state = fresh()
	_bag_valid = false
	mark_registrable_dirty()
	_linked = false
	save_problem = ""
	if value == null: return
	var error: String = validate(value)
	if not error.is_empty():
		preserved_raw = value.duplicate(true) if (value is Dictionary or value is Array) else value
		save_problem = error + " · 기존 저장 보존"
		return
	state = (value as Dictionary).duplicate(true)
	state.revision = int(state.revision)
	# A new load relinks legacy records against this load's legacy owner.
	_linked = false

func export_state() -> Variant:
	if preserved_raw != null: return preserved_raw.duplicate(true) if (preserved_raw is Dictionary or preserved_raw is Array) else preserved_raw
	return state.duplicate(true)

## --- Rows --------------------------------------------------------------------

func card_registered(cid: String, card: String) -> bool:
	return state.registered.get(cid, {}).has(card) or state.legacy_links.get(cid, {}).has(card)

## The saved 일부 등록 of an open card ({} = none).
func partial_entry(cid: String, card: String) -> Dictionary:
	if card_registered(cid, card): return {}
	var partial: Variant = state.get("partial", {})
	return partial.get(cid, {}).get(card, {}) if partial is Dictionary else {}

## Copies of the card's alternative registered so far (0 = none).
func card_progress(cid: String, card: String) -> int:
	return int(partial_entry(cid, card).get("progress", 0))

## True when `option` is the alternative a card in progress started with.
static func _same_option(option: Dictionary, partial: Dictionary) -> bool:
	if partial.is_empty(): return true
	if int(partial.get("book_item_id", 0)) > 0 and int(option.get("book_item_id", 0)) > 0: return int(option.book_item_id) == int(partial.book_item_id)
	return int(option.item_class_id) == PERIOD.canonical(int(partial.get("item_class_id", -1))) and int(option.enchant) == int(partial.get("enchant", -1)) and int(option.bless) == int(partial.get("bless", -1))

func registered_count(cid: String) -> int:
	var count: int = 0
	for card: Dictionary in source.collection(cid).get("cards", []):
		if card_registered(cid, str(card.id)): count += 1
	return count

func complete(cid: String) -> bool:
	var row: Dictionary = source.collection(cid)
	return not row.is_empty() and registered_count(cid) == (row.cards as Array).size()

## The window's rows of one tab (same shape as growth96.snapshot()).
func rows(tab_button: String, item_class_id: int = 0, uid: String = "", registration_only: bool = false) -> Array:
	var result: Array = []
	var available: Array = []
	if RETIRED_ITEMS.item(item_class_id) or not ready(): return result
	item_class_id=PERIOD.canonical(item_class_id)
	if not registration_only: _index_bag()
	var rows_for_tab: Array = source.item_rows(item_class_id) if item_class_id > 0 else source.tab_rows(tab_button)
	for raw: Dictionary in rows_for_tab:
		if tab_button != "Btn_All" and raw.tab_button != tab_button: continue
		var projected: Dictionary = _projected_row(raw, item_class_id, uid, registration_only)
		if projected.matches_held: available.append(projected.row)
		elif not registration_only: result.append(projected.row)
	available.append_array(result)
	return available

## One collection as the window shows it: {"row", "matches_held"}.
func _projected_row(raw: Dictionary, item_class_id: int, uid: String, registration_only: bool) -> Dictionary:
	var cid: String = str(raw.id)
	var cards: Array = []
	var count: int = 0
	var matches_held: bool = false
	var started: int = 0
	# The saved entries of this collection, looked up once for its cards.
	var registered: Dictionary = state.registered.get(cid, {})
	var linked: Dictionary = state.legacy_links.get(cid, {})
	var partial: Dictionary = state.partial.get(cid, {}) if state.get("partial") is Dictionary else {}
	var held: Dictionary = owned_ids()
	var owned: bool = false
	for card: Dictionary in raw.cards:
		var id: String = str(card.id)
		var done: bool = registered.has(id) or linked.has(id)
		if done: count += 1
		var progress: int = int(partial[id].get("progress", 0)) if not done and partial.has(id) else 0
		if progress > 0: started += 1
		if not done and not owned:
			for choice: Dictionary in card.items:
				if held.has(int(choice.item_class_id)) and _same_option(choice, partial.get(id, {})):
					owned = true
					break
		var option: Dictionary = _shown_option(card, cid) if registered.has(id) or partial.has(id) else card.items[0]
		var focus_match: bool = item_class_id == 0 or _card_has_item(card,item_class_id)
		var possible: Dictionary = {}
		if not done and focus_match:
			possible = _held_option(card.items,item_class_id,uid,cid,id) if registration_only else _cheap_option(card,item_class_id,uid,cid)
		if registration_only: focus_match = not possible.is_empty()
		if item_class_id > 0 and not possible.is_empty():option=possible; matches_held=true
		cards.append({"id":id,"registered":done,"possible":not possible.is_empty(),"focus_match":focus_match,"legacy":linked.has(id),
			"item_class_id":int(option.item_class_id),"enchant":int(option.enchant),"bless":int(option.bless),"amount":int(option.amount),"progress":progress})
	return {"matches_held":matches_held,"row":{"id":cid,"owner":"item_book523","name":str(raw.name),"tab":str(raw.tab),"level":int(raw.level),"recommend":bool(raw.recommend),
		"registered":count,"required":cards.size(),"complete":count == cards.size(),"partial":started,"owned":owned,"cards":cards,"effects":[],
		"approximations":raw.approximations.duplicate()}}

## rows(tab_button) of the last call, kept: the same Array while nothing it
## shows changed. A row depends on the saved entries of its collection and on
## the bag entries of its cards' items, so after a change only the collections
## of the changed entries / items are made again (a new Array, the other rows
## are the same objects). Read only for the caller.
var _listed: Dictionary = {}
var _listed_tabs: Dictionary = {}
var _listed_state: Dictionary = {}
var _listed_bag: Dictionary = {}
var _listed_owned: Dictionary = {}
var _listed_order: Array = []
## ItemClassID -> the collections with a card that takes it.
var _listed_items: Dictionary = {}
var listed_projections: int = 0
## _registrable_signature() of the last listed_rows().
var _listed_key: Array = []
var bag_passes: int = 0

func listed_rows(tab_button: String) -> Array:
	if not ready(): return []
	_index_bag()
	_update_listed()
	_listed_key = _registrable_signature()
	if not _listed_tabs.has(tab_button):
		var found: Array = []
		for cid: String in _listed:
			if tab_button == "Btn_All" or _listed[cid].tab_button == tab_button: found.append(_listed[cid].row)
		_listed_tabs[tab_button] = found
	return _listed_tabs[tab_button]

## Brings the kept rows up to the present bag index and saved entries.
func _update_listed() -> void:
	var saved: Dictionary = {}
	for section: String in ["registered","legacy_links","partial"]:
		var entries: Variant = state.get(section)
		if not entries is Dictionary: continue
		for cid: Variant in entries: saved[str(cid)] = hash([saved.get(str(cid), 0), section, entries[cid]])
	# Every _index_bag makes new entry lists: the kept ones stay as they were.
	var held: Dictionary = _bag.duplicate()
	if not is_same(_listed_order, source.active_order):
		_listed_order = source.active_order
		_listed.clear()
	var again: Dictionary = {}
	if _listed.is_empty():
		_listed_items.clear()
		for raw: Dictionary in source.tab_rows("Btn_All"):
			var cid: String = str(raw.id)
			again[cid] = raw
			for card: Dictionary in raw.cards:
				for option: Dictionary in card.items: _listed_items.get_or_add(int(option.item_class_id), {})[cid] = true
	else:
		for cid: String in _changed_keys(_listed_state, saved):
			if _listed.has(cid): again[cid] = source.registration(cid)
		for id: int in _changed_keys(_listed_bag, held) + _changed_keys(_listed_owned, owned_ids()):
			for cid: String in _listed_items.get(id, {}): again[cid] = source.registration(cid)
	_listed_state = saved
	_listed_bag = held
	_listed_owned = owned_ids()
	if not again.is_empty():
		_listed_tabs.clear()
		listed_projections += again.size()
		for cid: String in again: _listed[cid] = {"tab_button":str(again[cid].tab_button),"row":_projected_row(again[cid], 0, "", false).row}

static func _changed_keys(before: Dictionary, after: Dictionary) -> Array:
	var changed: Array = []
	for key: Variant in after:
		if before.get(key) != after[key]: changed.append(key)
	for key: Variant in before:
		if not after.has(key): changed.append(key)
	return changed

## --- 등록 가능 알림 (red dot) -------------------------------------------------

## What can be registered right now: {"any", "tabs": {tab button: true},
## "collections": {cid: true}, "growth96": bool}. A card counts when it is
## unregistered and the bag holds at least one copy of an alternative (일부
## 등록; a card in progress only its started alternative) - the same cheap bag
## check the rows use; registering re-proves it. The 96레벨 증표 collections of the
## same window count when a token is held and a card is still open. Cached:
## the scan runs again only when the bag (world.ownership_revision and the
## synchronized instance key), a registration (state.revision) or the growth96
## state changed, or after mark_registrable_dirty(); a HUD refresh with
## nothing changed costs one key compare. load_tables=false never loads the
## original tables (prepare()) just to answer.
var _registrable_key: Array = []
var _registrable: Dictionary = {}
var registrable_scans: int = 0

func mark_registrable_dirty() -> void:
	_registrable_key = []
	_listed_key = []

func _registrable_signature() -> Array:
	var growth: Object = world.get("growth96") if world != null else null
	var growth_state: Variant = growth.get("state") if growth != null else null
	return [world.get("ownership_revision") if world != null else null, world.get("_instance_sync_key") if world != null else null,
		int(state.revision), preserved_raw == null, source.ready,
		int(growth_state.get("revision", 0)) if growth_state is Dictionary else -1,
		int(world.inventory.get(GROWTH96_SOURCE.item_key(GROWTH96_SOURCE.TOKEN), 0)) if world != null and world.get("inventory") is Dictionary else 0]

func registrable_summary(load_tables: bool = true) -> Dictionary:
	if world == null: return {"any":false,"tabs":{},"collections":{},"growth96":false}
	if load_tables: prepare()
	var key: Array = _registrable_signature()
	if key == _registrable_key and not _registrable.is_empty(): return _registrable
	registrable_scans += 1
	var tabs: Dictionary = {}
	var found: Dictionary = {}
	if source.ready and preserved_raw == null:
		# The window lists its rows, then asks for the tabs' red dots: the
		# bag it just indexed is read once.
		if key != _listed_key or _listed.is_empty(): _index_bag()
		# Once the window listed its rows, only those of changed items are
		# asked again; the menu's red dot reads their answer.
		if not _listed.is_empty():
			if key != _listed_key: _update_listed()
			for cid: String in _listed:
				if not _listed[cid].row.cards.any(func(card: Dictionary) -> bool: return card.possible): continue
				found[cid] = true
				tabs[_listed[cid].tab_button] = true
		else:
			for raw: Dictionary in source.tab_rows("Btn_All"):
				var cid: String = str(raw.id)
				for card: Dictionary in raw.cards:
					if card_registered(cid, str(card.id)) or _cheap_option(card, 0, "", cid).is_empty(): continue
					found[cid] = true
					tabs[str(raw.tab_button)] = true
					break
	var growth: bool = _growth96_registrable()
	if growth: tabs["Btn_Level"] = true
	if not found.is_empty() or growth: tabs["Btn_All"] = true
	_registrable = {"any":not found.is_empty() or growth,"tabs":tabs,"collections":found,"growth96":growth}
	_registrable_key = key
	return _registrable

func any_registrable(load_tables: bool = true) -> bool:
	return bool(registrable_summary(load_tables).any)

func _growth96_registrable() -> bool:
	var growth: Object = world.get("growth96")
	if growth == null or not growth.has_method("snapshot") or not world.get("inventory") is Dictionary: return false
	if int(world.inventory.get(GROWTH96_SOURCE.item_key(GROWTH96_SOURCE.TOKEN), 0)) <= 0: return false
	var snap: Dictionary = growth.snapshot()
	if not bool(snap.get("ready", false)): return false
	for row: Dictionary in snap.get("collections", []):
		if bool(row.get("complete", false)): continue
		for card: Dictionary in row.get("cards", []):
			if not bool(card.get("registered", false)): return true
	return false

func _held_option(options: Array, item_class_id: int, uid: String, cid: String = "", card_id: String = "") -> Dictionary:
	if uid.is_empty():return {}
	var partial: Dictionary = partial_entry(cid, card_id) if not cid.is_empty() else {}
	for option: Dictionary in options:
		if int(option.item_class_id)!=item_class_id or not _same_option(option, partial):continue
		if _offer(option,uid,int(option.amount)-int(partial.get("progress",0))).ok:return option
	return {}

func has_bag_registration(item_class_id: int, uid: String) -> bool:
	if uid.is_empty() or RETIRED_ITEMS.item(item_class_id) or not ready():return false
	item_class_id=PERIOD.canonical(item_class_id)
	for row: Dictionary in source.item_rows(item_class_id):
		for card: Dictionary in row.cards:
			if not card_registered(str(row.id),str(card.id)) and not _held_option(card.items,item_class_id,uid,str(row.id),str(card.id)).is_empty():return true
	return false

## The detail popup may be the first collection action in this process. Check
## the exact held item against its original requirements without opening the
## whole collection table. The window validates active rows and progress.
func can_offer_bag_registration(item_class_id: int, uid: String, requirements: Array) -> bool:
	if uid.is_empty() or preserved_raw != null or RETIRED_ITEMS.item(item_class_id):return false
	if source.ready:return has_bag_registration(item_class_id,uid)
	for row: Dictionary in requirements:
		var option: Dictionary={"item_class_id":item_class_id,"enchant":int(row.Enchant),"bless":int(row.BlessCode),"amount":int(row.Amount)}
		if _offer(option,uid,int(option.amount)).ok:return true
	return false

# Production renders several products at once. Build the reverse lookup
# once per loaded book, from the already filtered registration definitions.
# Keep progress out of it: legacy links, partial choices and completed cards
# must all reflect the current save when a parked window reopens.
var _product_slots: Dictionary={}

func production_collections(item_class_id: int) -> Vector2i:
	if item_class_id<=0 or RETIRED_ITEMS.item(item_class_id) or not ready():return Vector2i.ZERO
	if _product_slots.is_empty():
		for cid: String in source.active_order:
			for card: Dictionary in source.registration(cid).get("cards",[]):
				for option: Dictionary in card.items:
					var key:=int(option.item_class_id)
					if not _product_slots.has(key):_product_slots[key]={}
					var rows: Dictionary=_product_slots[key]
					if not rows.has(cid):rows[cid]=[]
					rows[cid].append([str(card.id),option])
	var matches: Dictionary=_product_slots.get(PERIOD.canonical(item_class_id),{})
	var pending:=0
	for cid: String in matches:
		for slot: Array in matches[cid]:
			if card_registered(cid,slot[0]):continue
			if _same_option(slot[1],partial_entry(cid,slot[0])):
				pending+=1
				break # two matching slots or alternatives count as one collection
	return Vector2i(matches.size(),pending)

func has_collection_item(item_class_id: int) -> bool:
	if item_class_id<=0 or RETIRED_ITEMS.item(item_class_id) or not ready():return false
	return not source.item_rows(PERIOD.canonical(item_class_id)).is_empty()

static func _card_has_item(card: Dictionary, item_class_id: int) -> bool:
	for option: Dictionary in card.items:
		if int(option.item_class_id)==item_class_id:return true
	return false

## Adds the original names and effect lines to rows about to be shown (one
## page; the item and bonus lookups stay off the other rows).
func detail(row: Dictionary) -> Dictionary:
	var out: Dictionary = row.duplicate(true)
	var lines: Array = []
	for effect: Dictionary in source.effects_of(str(row.id)):
		var line: Dictionary = effect.duplicate()
		if effect.get("type") == WEIGHT_RULE.FREE_BONUS: line.display = WEIGHT_RULE.shown(str(line.display))
		if stat_key(effect).is_empty(): line.display = str(line.display) + " (미적용)"
		lines.append(line)
	out.effects = lines
	for card: Dictionary in out.cards: card["label"] = source.option_label(card)
	return out

## The World stat key one original effect line adds to ("" = none).
static func stat_key(effect: Dictionary) -> String:
	var type: String = str(effect.get("type", ""))
	if int(effect.get("application_type", 0)) == 0 and int(effect.get("application_target", 0)) == 0:
		if STAT_KEYS.has(type): return str(STAT_KEYS[type])
		if CARD_CODES.FLAT.has(type): return str(CARD_CODES.FLAT[type]) + ":flat"
		return str(CARD_CODES.PERCENT[type]) + ":percent" if CARD_CODES.PERCENT.has(type) else ""
	return str(TARGETED_KEYS.get("%s:%d:%d" % [type, int(effect.get("application_type", 0)), int(effect.get("application_target", 0))], ""))

## {totals: stat key -> value of every complete original collection,
## suppressed_legacy: legacy collection id -> true (a linked original
## collection is complete)}. Nothing is loaded for a state with no records.
func effect_totals() -> Dictionary:
	var totals: Dictionary = {}
	var suppressed: Dictionary = {}
	if preserved_raw != null or (state.registered.is_empty() and state.legacy_links.is_empty()) or not prepare(): return {"totals":totals,"suppressed_legacy":suppressed}
	var touched: Dictionary = {}
	for cid: Variant in state.registered: touched[str(cid)] = true
	for cid: Variant in state.legacy_links: touched[str(cid)] = true
	for cid: String in touched:
		if not complete(cid): continue
		for effect: Dictionary in source.effects_of(cid):
			var key: String = stat_key(effect)
			if key.is_empty(): continue
			var value: float = -float(effect.value) if key in NEGATED_KEYS else float(effect.value)
			totals[key] = float(totals.get(key, 0.0)) + value
		for link: Dictionary in state.legacy_links.get(cid, {}).values(): suppressed[str(link.get("legacy_collection_id", ""))] = true
		for lcid: String in _own_twins.get(cid, {}): suppressed[lcid] = true
	return {"totals":totals,"suppressed_legacy":suppressed}

## Use the committed net change. Replacing a linked guide reward can
## suppress all or part of a bonus, and the shown AC uses the opposite sign.
static func completion_lines(effects: Array, before: Dictionary, after: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray=[]
	var seen: Dictionary={}
	for effect: Dictionary in effects:
		var key: String=stat_key(effect)
		if key.is_empty() or seen.has(key):continue
		seen[key]=true
		var delta: float=float(after.get(key,0.0))-float(before.get(key,0.0))
		if is_zero_approx(delta):continue
		# A TrueFalse bonus is its whole sentence, without an amount.
		if key.ends_with(":flag"):lines.append(WEIGHT_RULE.shown(str(effect.get("display",""))));continue
		var label: String=str(effect.get("display","")).rsplit(" ",true,1)[0]
		var number: String=str(int(delta)) if delta == floorf(delta) else str(delta)
		lines.append(label+" "+("+" if delta>0 else "")+number+("%" if key.ends_with(":percent") else ""))
	return lines

## Lets World's collection stats (equipment_collection_runtime) recount.
func _refresh_stats() -> void:
	if world == null: return
	var legacy: Variant = world.get("equipment_collections")
	if legacy != null and legacy.has_method("refresh_item_book_totals"): legacy.refresh_item_book_totals()
	if world.has_method("_invalidate_equipment_static"): world._invalidate_equipment_static()

## The alternative shown on a slot: the registered (or started) one, else the first.
func _shown_option(card: Dictionary, cid: String) -> Dictionary:
	var saved: Dictionary = state.registered.get(cid, {}).get(str(card.id), {})
	if saved.is_empty(): saved = partial_entry(cid, str(card.id))
	if not saved.is_empty():
		for option: Dictionary in card.items:
			if int(option.item_class_id) == PERIOD.canonical(int(saved.get("item_class_id", -1))) and int(option.bless) == int(saved.get("bless", -1)): return option
	return card.items[0]

## --- Bag ---------------------------------------------------------------------

## One cheap pass over the bag: ItemClassID -> physical entries. Registration
## re-proves the chosen entries with the owners' full checks.
func _index_bag() -> void:
	bag_passes += 1
	_bag.clear()
	_held = {}
	_owned_valid = false
	_bag_valid = true
	if world == null: return
	var equipped: Dictionary = {}
	for slot: Variant in world.equipped_items:
		var value: Variant = world.equipped_items[slot]
		if value is Dictionary: equipped[str(value.get("instance_id", ""))] = true
	# Per bag key: the receipted units and whether another physical form
	# holds the same key (then no plain remainder is counted).
	var receipted: Dictionary = {}
	var other_form: Dictionary = {}
	var prefs: Variant = world.get("ui_preferences")
	var locks: bool = world.has_method("_item_locked") and not (prefs is Dictionary and prefs.get("item_locks", {}).is_empty())
	for uid: Variant in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if not entry is Dictionary: continue
		var key: String = str(entry.get("name", ""))
		if entry.has(STACK.RECEIPT): receipted[key] = int(receipted.get(key, 0)) + (int(entry.get(STACK.QUANTITY, 0)) if _int(entry.get(STACK.QUANTITY, 0)) else 0)
		else: other_form[key] = true
		if not entry.get("record") is Dictionary: continue
		var record: Dictionary = entry.record
		if record.get("source_m_native_item") != true or not _int(record.get("source_item_class_id")): continue
		var id: int = int(record.source_item_class_id)
		if RETIRED_ITEMS.item(id):continue
		_held[id] = true
		var stack: bool = entry.has(STACK.RECEIPT)
		var bless: int = int(record.get("source_bless_raw", 1)) if _int(record.get("source_bless_raw", 1)) else 1
		var state_name: String = str(entry.get("bless_state", ""))
		if state_name in ["blessed","축복"]: bless = 2
		elif state_name in ["cursed","저주"]: bless = 3
		var amount: int = int(entry.get(STACK.QUANTITY, 0)) if stack and _int(entry.get(STACK.QUANTITY, 0)) else 1
		# Registration (REFINE.stacks_of, _plain_stock) never takes a locked
		# item; the red dot and the rows now agree with it.
		# Nor equipment another owner keeps a record on (REFINE.equipment).
		if locks and (world._item_locked(key, str(uid)) or world._item_locked(key)): continue
		if not stack and not REFINE.plain_entry(entry): continue
		if not _bag.has(id): _bag[id] = []
		_bag[id].append({"uid":str(uid),"stack":stack,"enchant":_held_enchant(entry),"bless":bless,"amount":amount,"equipped":equipped.has(str(uid))})
	# 이름만 있는 수량 (old saves, grants without a drop proof): an original
	# stack kept as a plain bag count under its exact " · 원본#ID" key. The
	# cheap index counts it; registering proves and adopts it (_plain_stock).
	for key: Variant in world.inventory:
		var id: int = plain_key_id(str(key))
		if id <= 0 or id in AWAKENING_SUPPLY.IDS or other_form.has(str(key)) or RETIRED_ITEMS.item(id): continue
		var amount: Variant = world.inventory[key]
		if not _int(amount): continue
		var plain: int = int(amount) - int(receipted.get(str(key), 0))
		if plain < 1: continue
		_held[id] = true
		if world.has_method("_item_locked") and world._item_locked(str(key)): continue
		if not _bag.has(id): _bag[id] = []
		_bag[id].append({"uid":"","stack":true,"enchant":0,"bless":1,"amount":plain,"equipped":false,"plain":true})

## The ItemClassIDs the character owns in the bag or worn (not the warehouse,
## as registration), with the 각인 or plain item of the same name: a slot takes
## just one of the two, but the list shows its collection as owned.
func owned_ids() -> Dictionary:
	if not _bag_valid: _index_bag()
	if _owned_valid: return _owned
	_owned_valid = true
	_owned = _held.duplicate()
	if not is_same(_named_order, source.active_order):
		_named_order = source.active_order
		_named.clear()
		for cid: String in source.active_order:
			for card: Dictionary in source.registration(cid).get("cards", []):
				for option: Dictionary in card.items: _named.get_or_add(_name_key(int(option.item_class_id)), {})[int(option.item_class_id)] = true
	for id: int in _held: _owned.merge(_named.get(_name_key(id), {}))
	return _owned

## match_key of an item's name -> the ItemClassIDs of that name the cards take.
var _named: Dictionary = {}
var _named_order: Array = []
var _name_keys: Dictionary = {}

func _name_key(item_class_id: int) -> String:
	if not _name_keys.has(item_class_id):
		var record: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % item_class_id) if world != null and world.has_method("_catalog_item_from_source_id") else {}
		var text: String = str(record.get("name", ""))
		_name_keys[item_class_id] = match_key(text if not text.is_empty() else source.item_name(item_class_id))
	return _name_keys[item_class_id]

## An enhanced token that cannot be worn (쿠작의 두건) keeps its rank beside
## its receipt; its level stays 0.
static func _held_enchant(entry: Dictionary) -> int:
	var level: Variant = entry.get(STACK.TOKEN_RANK if entry.has(STACK.RECEIPT) else "level", 0)
	return int(level) if _int(level) else -1

## The ItemClass ID of a normal original stack's bag key ("이름 · 원본#ID"), else 0.
static func plain_key_id(key: String) -> int:
	const MARK: String = " · 원본#"
	var at: int = key.rfind(MARK)
	if at < 0: return 0
	var digits: String = key.substr(at + MARK.length())
	return int(digits) if digits.is_valid_int() and not digits.begins_with("-") and not digits.begins_with("+") else 0

## A plain bag count of one original stack item that the stack owner can
## adopt as a receipted stack (current523_native_stack.adopt_plain_balance):
## {"name", "record", "amount"} or {} (normal bless only; not locked).
func _plain_stock(item_class_id: int) -> Dictionary:
	if world == null or item_class_id in AWAKENING_SUPPLY.IDS or not world.has_method("_catalog_item_from_source_id"): return {}
	var record: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % item_class_id)
	var name_value: String = str(record.get("name", ""))
	if name_value.is_empty() or record.get("source_m_native_item") != true or int(record.get("source_item_class_id", 0)) != item_class_id or int(record.get("source_bless_raw", 1)) != 1: return {}
	if not world.get("catalog_item_variant_count") is Dictionary or int(world.catalog_item_variant_count.get(name_value, 0)) != 1: return {}
	if world._item_locked(name_value) or STACK.supply_profile(record).is_empty(): return {}
	var amount: int = STACK.plain_balance_remaining(world, name_value)
	return {"name":name_value,"record":record,"amount":amount} if amount > 0 else {}

## An alternative the bag holds at least one copy of (일부 등록), or {}.
func _cheap_option(card: Dictionary, item_class_id: int = 0, uid: String = "", cid: String = "") -> Dictionary:
	if not _bag_valid: _index_bag()
	# Nearly every card asks for items the bag does not hold.
	if not card.items.any(func(option: Dictionary) -> bool: return _bag.has(int(option.item_class_id))): return {}
	var partial: Dictionary = partial_entry(cid, str(card.id)) if not cid.is_empty() else {}
	for option: Dictionary in card.items:
		if item_class_id>0 and int(option.item_class_id)!=item_class_id:continue
		if not _same_option(option, partial):continue
		var total: int = 0
		for entry: Dictionary in _bag.get(int(option.item_class_id), []):
			if not uid.is_empty() and entry.uid!=uid:continue
			if bool(entry.equipped) or int(entry.bless) != int(option.bless): continue
			if int(entry.enchant) != int(option.enchant): continue
			total += int(entry.amount)
		if total >= 1: return option
	return {}

## The collection detail may link a lower-level copy to the bag's enchant
## window. Only a unique eligible UID (or a focused one) can be preselected.
## This lookup uses the existing class bucket, never a scan for each card.
func enhancement_target(option: Dictionary, focused_uid: String = "") -> String:
	var level: int = int(option.get("enchant", 0))
	var id: int = int(option.get("item_class_id", 0))
	if world == null or level <= 0 or id <= 0 or RETIRED_ITEMS.item(id): return ""
	if not _bag_valid: _index_bag()
	var selected: String = ""
	for row: Dictionary in _bag.get(id, []):
		if row.stack or row.equipped or (not focused_uid.is_empty() and row.uid != focused_uid): continue
		var proof: Dictionary = REFINE.equipment(world, row.uid)
		if not proof.get("ok", false) or proof.item_class_id != id or proof.bless != option.bless or proof.enchant >= level: continue
		if world._enhancement_kind_for_record(proof.record).is_empty(): continue
		if not selected.is_empty(): return ""
		selected = "%s@@@%s" % [proof.name, row.uid]
	return selected

## The proven bag entries that satisfy one alternative, or why not.
func _prove(option: Dictionary, expected_uid: String = "") -> Dictionary:
	if RETIRED_ITEMS.item(option.get("item_class_id")):return {"ok":false,"reasons":[RETIRED_ITEMS.REASON]}
	var need: int = int(option.amount)
	var id: int = int(option.item_class_id)
	var equipment: Array = []
	var reasons: Array[String] = []
	var ids: Array = world.item_instances.keys() if expected_uid.is_empty() else [expected_uid]
	ids.sort()
	for uid: Variant in ids:
		var entry: Variant = world.item_instances.get(uid)
		if not entry is Dictionary or entry.has(STACK.RECEIPT) or not entry.get("record") is Dictionary: continue
		if int(entry.record.get("source_item_class_id", -1)) != id: continue
		var info: Dictionary = REFINE.equipment(world, str(uid))
		if not info.get("ok", false):
			reasons.append(str(info.get("reason", "")))
			continue
		if int(info.enchant) != int(option.enchant):
			reasons.append("강화 수치가 다릅니다 (+%d)" % int(info.enchant))
			continue
		if int(info.bless) != int(option.bless):
			reasons.append("축복 상태가 다릅니다")
			continue
		equipment.append(info)
		if equipment.size() == need: return {"ok":true,"kind":"equipment","items":equipment,"option":option}
	if int(option.enchant) == 0 or id in STACK.TOKEN_IDS:
		var stacks: Array = []
		var total: int = 0
		for stack: Dictionary in REFINE.stacks_of(world, id, expected_uid).stacks:
			if int(stack.owned.record.get("source_bless_raw", 1)) != int(option.bless): continue
			var rank: int = _held_enchant(world.item_instances[stack.uid])
			if rank != int(option.enchant):
				_add_reason(reasons, "강화 수치가 다릅니다 (+%d)" % rank)
				continue
			stacks.append(stack)
			total += int(stack.owned.remaining)
		if total >= need: return {"ok":true,"kind":"stack","requests":REFINE._debit_requests(stacks, need),"option":option}
		# The rest from a plain bag count of the same item: adopted as a
		# receipted stack (same count, nothing granted) when registering.
		var plain: Dictionary = _plain_stock(id) if expected_uid.is_empty() and int(option.bless) == 1 and int(option.enchant) == 0 else {}
		if not plain.is_empty():
			var receipted: int = total
			total += int(plain.amount)
			if total >= need:
				return {"ok":true,"kind":"stack","requests":REFINE._debit_requests(stacks, receipted),"option":option,
					"plain":{"name":str(plain.name),"amount":need-receipted}}
		if total > 0: reasons.append("수량 부족 %d/%d" % [total, need])
		if reasons.is_empty() and expected_uid.is_empty(): reasons.append_array(_unusable_reasons(option))
		return {"ok":false,"reasons":reasons,"available":maxi(total, equipment.size())}
	if reasons.is_empty() and expected_uid.is_empty(): reasons.append_array(_unusable_reasons(option))
	return {"ok":false,"reasons":reasons,"available":equipment.size()}

## Why bag items that look like the wanted one (same visible name) do not
## count. Phone 2026-12-08: "등록할 아이템이 없습니다: 이계의 파편 x5000"
## with the item in the bag and no reason at all; every silent skip (lock,
## another ItemClass of the same name, bless, an unproven/legacy record, a
## plain count the stack owner cannot adopt) now names itself.
func _unusable_reasons(option: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if world == null: return out
	var id: int = int(option.item_class_id)
	var wanted: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id) if world.has_method("_catalog_item_from_source_id") else {}
	var base: String = _visible_name(str(wanted.get("name", "")))
	if base.is_empty(): return out
	for uid: Variant in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if not entry is Dictionary: continue
		var held: String = _visible_name(str(entry.get("name", "")))
		if _other_engraving(held, base): _add_reason(out, _engraving_reason(base))
		if held != base: continue
		var record: Variant = entry.get("record")
		var held_id: int = int(record.get("source_item_class_id", 0)) if record is Dictionary and _int(record.get("source_item_class_id", 0)) else 0
		if not record is Dictionary or record.get("source_m_native_item") != true:
			_add_reason(out, "원본 아이템으로 확인되지 않은 옛 아이템입니다 (%s)" % str(entry.get("name", "")))
		elif held_id != id:
			_add_reason(out, "같은 이름의 다른 아이템입니다 (원본#%d, 필요 원본#%d)" % [held_id, id])
		elif world.has_method("_item_locked") and (world._item_locked(str(entry.name), str(uid)) or world._item_locked(str(entry.name))):
			_add_reason(out, "잠긴 아이템입니다")
		elif int(record.get("source_bless_raw", 1)) != int(option.bless):
			_add_reason(out, "축복 상태가 다릅니다")
		elif entry.has(STACK.RECEIPT) and STACK.proof(world, str(uid)).is_empty():
			_add_reason(out, "원본 묶음 확인 실패 (%s)" % str(uid))
	for key: Variant in world.inventory:
		if _other_engraving(_visible_name(str(key)), base) and _int(world.inventory[key]) and int(world.inventory[key]) > 0: _add_reason(out, _engraving_reason(base))
		if _visible_name(str(key)) != base or not _int(world.inventory[key]) or int(world.inventory[key]) < 1: continue
		var key_id: int = plain_key_id(str(key))
		if key_id > 0 and key_id != id: _add_reason(out, "같은 이름의 다른 아이템입니다 (원본#%d, 필요 원본#%d)" % [key_id, id])
		elif world.has_method("_item_locked") and world._item_locked(str(key)): _add_reason(out, "잠긴 아이템입니다")
	if out.is_empty() and STACK.plain_balance_remaining(world, str(wanted.get("name", ""))) > 0 and _plain_stock(id).is_empty():
		_add_reason(out, "이름만 있는 가방 수량을 원본 묶음으로 확인하지 못했습니다")
	return out

## The original keeps an item and its 각인 copy as two ItemClass rows; a slot
## takes the one it names (e.g. 마족의 검 is made plain, its slot is 각인).
static func _other_engraving(held: String, wanted: String) -> bool:
	return engraved(held) != engraved(wanted) and match_key(held) == match_key(wanted)

static func _engraving_reason(wanted: String) -> String:
	return "각인된 같은 이름의 아이템이 필요합니다" if engraved(wanted) else "각인되지 않은 같은 이름의 아이템이 필요합니다"

static func _add_reason(out: Array[String], text: String) -> void:
	if not out.has(text): out.append(text)

## The name the bag shows: without the " · 원본#N" key mark, the held quest
## reward prefix or the bless variant suffix.
static func _visible_name(value: String) -> String:
	return value.get_slice(" · 원본#", 0).trim_prefix("[원본 보상] ").trim_suffix(" · 축복").trim_suffix(" · 저주").strip_edges()

## The proven bag entries for up to `remaining` copies of one alternative (at
## least one): all of them when the bag holds enough, else what it holds (일부
## 등록). "count" is how many copies the offer registers; "option" stays the
## original row.
func _offer(option: Dictionary, expected_uid: String, remaining: int) -> Dictionary:
	if remaining < 1: return {"ok":false,"reasons":[]}
	var want: Dictionary = option.duplicate()
	want.amount = remaining
	var proven: Dictionary = _prove(want, expected_uid)
	var available: int = int(proven.get("available", 0))
	if not proven.get("ok", false) and available >= 1 and available < remaining:
		want.amount = available
		proven = _prove(want, expected_uid)
	if proven.get("ok", false):
		proven["option"] = option
		proven["count"] = int(want.amount)
	return proven

func quote(cid: String, card_id: String, focus: Dictionary = {}) -> Dictionary:
	if not save_problem.is_empty(): return _fail(save_problem, "save_preserved")
	if not ready(): return _fail(problem if not problem.is_empty() else "원본 아이템 컬렉션 표를 읽을 수 없습니다", "source")
	var row: Dictionary = source.registration(cid)
	if row.is_empty() and not source.collection(cid).is_empty():return _fail(RETIRED_ITEMS.REASON,"retired_material")
	var card: Dictionary = {}
	for value: Dictionary in row.get("cards", []):
		if str(value.id) == card_id: card = value
	if card.is_empty(): return _fail("알 수 없는 컬렉션 칸", "unknown")
	if card_registered(cid, card_id): return _fail("이미 등록한 칸입니다", "registered")
	var focused_id: int = int(focus.get("item_class_id",0))
	if RETIRED_ITEMS.item(focused_id):return _fail(RETIRED_ITEMS.REASON,"retired_material")
	focused_id=PERIOD.canonical(focused_id)
	var focused_option: int=int(focus.get("book_item_id",0))
	var partial: Dictionary = partial_entry(cid, card_id)
	var progress: int = int(partial.get("progress", 0))
	var reasons: Array[String] = []
	for option: Dictionary in card.items:
		if focused_id>0 and int(option.item_class_id)!=focused_id:continue
		if focused_option>0 and int(option.get("book_item_id",0))!=focused_option:continue
		if not _same_option(option, partial):
			reasons.append("일부 등록한 아이템과 같은 아이템만 이어서 등록할 수 있습니다")
			continue
		var required: int = int(option.amount)
		var proven: Dictionary = _offer(option,str(focus.get("uid","")),required-progress)
		if proven.ok:
			var count: int = int(proven.count)
			proven["collection_id"] = cid
			proven["card_id"] = card_id
			proven["revision"] = int(state.revision)
			proven["label"] = source.option_label(option)
			proven["progress"] = progress
			proven["required"] = required
			if required > 1:
				proven["message"] = "%s\n%s 을(를) %d개 등록합니다 (%d/%d → %d/%d). 등록한 아이템은 사라집니다." % [str(row.name), proven.label, count, progress, required, progress+count, required]
			else:
				proven["message"] = "%s\n%s 을(를) 등록합니다. 등록한 아이템은 사라집니다." % [str(row.name), proven.label]
			return proven
		# The normal and the blessed alternative often fail for the same reason.
		for reason: String in proven.reasons: _add_reason(reasons, reason)
	var wanted: PackedStringArray = []
	for option: Dictionary in card.items:
		if (focused_id==0 or int(option.item_class_id)==focused_id) and (focused_option==0 or int(option.get("book_item_id",0))==focused_option):
			wanted.append(source.option_label(option))
	var detail: String = " · ".join(wanted)
	if not reasons.is_empty(): detail += "\n(" + " · ".join(reasons.slice(0, 2)) + ")"
	return _fail("등록할 아이템이 없습니다: " + detail, "missing")

func execute(cid: String, card_id: String, expected_revision: int, focus: Dictionary = {}) -> Dictionary:
	if busy: return _fail("이전 등록을 저장 중입니다", "busy")
	if int(state.revision) != expected_revision: return _fail("컬렉션이 변경되었습니다. 다시 선택하세요", "stale")
	var offer: Dictionary = quote(cid,card_id,focus)
	if not offer.get("ok", false): return offer
	if focus.has("offer") and focus.offer!=offer:return _fail("선택한 장비 또는 등록 조건이 변경되었습니다. 다시 선택하세요", "stale")
	if offer.has("plain"):
		# A plain bag count first becomes one receipted stack of the same
		# count (its own save, nothing granted); the offer is proven again.
		var plain: Dictionary = _plain_stock(int(offer.option.item_class_id))
		if plain.is_empty() or str(plain.name) != str(offer.plain.name) or STACK.adopt_plain_balance(world, str(plain.name), plain.record).is_empty():
			return _fail("가방 수량을 원본 묶음으로 확인하지 못했습니다 · 아이템과 컬렉션은 그대로입니다", "plain")
		_bag_valid = false
		var adopted: Dictionary = quote(cid, card_id, focus)
		if not adopted.get("ok", false) or adopted.has("plain") or int(adopted.get("count", 0)) != int(offer.get("count", 0)) or adopted.option != offer.option:
			return _fail("선택한 장비 또는 등록 조건이 변경되었습니다. 다시 선택하세요", "stale")
		offer = adopted
	busy = true
	var overrides: Dictionary = {}
	var physical: Array = []
	var ranked: bool = offer.kind == "stack" and int(offer.option.enchant) > 0
	if offer.kind == "stack":
		var debit: Dictionary = STACK.stage_debit(world, offer.requests, false, ranked)
		if not debit.get("ok", false):
			busy = false
			return _fail(str(debit.get("reason", debit.get("error", "재료 차감 준비 실패"))), "debit")
		overrides = debit.overrides
		for selection: Dictionary in debit.selections: physical.append(str(selection.physical_id))
	else:
		var inventory: Dictionary = world.inventory.duplicate(true)
		var instances: Dictionary = world.item_instances.duplicate(true)
		for info: Dictionary in offer.items:
			REFINE._remove(inventory, instances, info)
			physical.append(str(info.uid))
		overrides = {"inventory":inventory,"item_instances":instances}
	var next: Dictionary = state.duplicate(true)
	var option: Dictionary = offer.option
	var started: Dictionary = partial_entry(cid, card_id)
	var progress: int = int(started.get("progress", 0)) + int(offer.get("count", option.amount))
	var all_physical: Array = Array(started.get("physical_ids", [])) + physical
	var filled: bool = progress >= int(option.amount)
	var entry: Dictionary = {"item_class_id":int(option.item_class_id),"enchant":int(option.enchant),"bless":int(option.bless),"amount":int(option.amount),
		"book_item_id":int(option.get("book_item_id", 0)),"physical_ids":all_physical,"at":int(Time.get_unix_time_from_system())}
	if filled:
		if not next.registered.has(cid): next.registered[cid] = {}
		next.registered[cid][card_id] = entry
		if next.get("partial") is Dictionary and next.partial.has(cid):
			next.partial[cid].erase(card_id)
			if next.partial[cid].is_empty(): next.partial.erase(cid)
	else:
		entry["progress"] = progress
		if not next.get("partial") is Dictionary: next["partial"] = {}
		if not next.partial.has(cid): next.partial[cid] = {}
		next.partial[cid][card_id] = entry
	next.revision = int(next.revision) + 1
	overrides[SAVE_KEY] = next
	if (STACK.sealed_delete_save(world, overrides, "collection_register") if ranked else world._save_game(true, overrides)) != OK:
		busy = false
		return _fail("저장 실패 · 아이템과 컬렉션은 그대로입니다", "save")
	world.inventory = overrides.inventory
	world.item_instances = overrides.item_instances
	if overrides.has("consumable_state"): world.consumable_service.import_state(overrides.consumable_state)
	var stats: Variant = world.get("equipment_collections") if filled else null
	var before: Dictionary = stats.totals.duplicate() if stats != null and stats.get("totals") is Dictionary else {}
	state = next
	_bag_valid = false
	busy = false
	# Only a complete collection gives a stat (effect_totals): any other card is
	# a change of the bag.
	var finished: bool = filled and complete(cid)
	if finished: _refresh_stats()
	if world.get("hud") != null:
		if world.hud.has_method("refresh_inventory"): world.hud.refresh_inventory(world.inventory)
		var step: String = "" if filled and int(started.get("progress", 0)) == 0 else " (%d/%d)" % [mini(progress, int(option.amount)), int(option.amount)]
		if world.hud.has_method("append_log"): world.hud.append_log("아이템 컬렉션 %s · %s · %s%s" % ["등록" if filled else "일부 등록", str(source.collection(cid).name), str(offer.label), step])
		if filled and world.hud.has_method("note_item_collection_registration"):
			var done: bool = finished
			var lines: PackedStringArray = completion_lines(source.effects_of(cid),before,stats.totals) if done and stats != null and stats.get("totals") is Dictionary else PackedStringArray()
			world.hud.note_item_collection_registration(cid,str(source.collection(cid).name),done,lines)
	if not finished and world.has_method("publish_bag_change_hud"): world.publish_bag_change_hud("item_book523_runtime.execute")
	elif world.has_method("_update_hud"): world._update_hud("item_book523_runtime.execute")
	if not filled:
		return {"ok":true,"completed":false,"partial":true,"progress":progress,"required":int(option.amount),
			"message":"일부 등록 · %s (%d/%d)" % [str(source.collection(cid).name), progress, int(option.amount)]}
	return {"ok":true,"completed":complete(cid),"message":("컬렉션 완성 · " if complete(cid) else "등록 완료 · ") + str(source.collection(cid).name)}

## --- Legacy records (TWILIGHT 장비 컬렉션, 447 guide collections) ---------------

static func match_key(text: String) -> String:
	var value: String = text
	var at: int = value.find(" · 원본#")
	if at >= 0: value = value.substr(0, at)
	for roman: String in ROMAN: value = value.replace(roman, str(ROMAN[roman]))
	for marker: String in ["(각인)","[각인]","（각인）"]: value = value.replace(marker, "")
	value = value.replace(" ", "").strip_edges()
	# Some original names write the numeral with small L ("생사의 균형 l", 37262).
	var base: String = value.rstrip("Il")
	return base + "I".repeat(value.length() - base.length())

static func engraved(text: String) -> bool:
	return text.contains("각인")

## Links every registered legacy slot item to one free card of the same-named
## original collection with the same item and enchant. Never edits legacy
## records; an item that matches nothing stays only in the legacy save.
## Returns how many receipts were linked by this call.
func link_legacy() -> int:
	_own_twins = {}
	var legacy: Variant = world.get("equipment_collections") if world != null else null
	if legacy == null or not legacy.get("progress") is Dictionary or not source.ready or preserved_raw != null: return 0
	var progress: Dictionary = legacy.progress
	if not progress.get("progress") is Dictionary or not progress.get("receipts") is Dictionary: return 0
	var linked: Dictionary = {}
	for cid: String in state.legacy_links:
		for card: String in state.legacy_links[cid]:
			for receipt: Variant in state.legacy_links[cid][card].get("legacy_receipt_ids", []): linked[str(receipt)] = true
	# Nothing left to link: the names of every collection are not needed.
	if not progress.progress.values().any(func(slots: Variant) -> bool:
		return slots is Dictionary and slots.values().any(func(ids: Variant) -> bool:
			return ids is Array and ids.any(func(id: Variant) -> bool: return not linked.has(str(id))))): return 0
	var definitions: Dictionary = {}
	for row: Dictionary in legacy.definitions(): definitions[str(row.get("id", ""))] = row
	var names: Dictionary = {}
	for cid: String in source.order:
		var key: String = match_key(str(source.collections[cid].name))
		if not names.has(key): names[key] = []
		names[key].append(cid)
	var added: int = 0
	var lcids: Array = progress.progress.keys()
	lcids.sort()
	for lcid: Variant in lcids:
		var definition: Dictionary = definitions.get(str(lcid), {})
		if definition.is_empty(): continue
		var candidates: Array = []
		for name_value: Variant in [definition.get("name", "")] + Array(definition.get("source_names", [])):
			for cid: String in names.get(match_key(str(name_value)), []):
				if not candidates.has(cid): candidates.append(cid)
		if candidates.is_empty(): continue
		var slots: Dictionary = progress.progress[lcid]
		var slot_ids: Array = slots.keys()
		slot_ids.sort()
		for slot_id: Variant in slot_ids:
			var requirement: Dictionary = {}
			for value: Dictionary in definition.get("requirements", []):
				if str(value.get("slot_id", "")) == str(slot_id): requirement = value
			if requirement.is_empty() or not slots[slot_id] is Array: continue
			for receipt_id: Variant in slots[slot_id]:
				if linked.has(str(receipt_id)): continue
				var receipt: Dictionary = progress.receipts.get(str(receipt_id), {})
				if receipt.is_empty(): continue
				var target: Array = _legacy_target(candidates, requirement, receipt)
				if target.is_empty():
					var own: Array = _legacy_target(candidates, requirement, receipt, true)
					if not own.is_empty(): _own_twins.get_or_add(own[0], {})[str(lcid)] = true
					continue
				if not state.legacy_links.has(target[0]): state.legacy_links[target[0]] = {}
				state.legacy_links[target[0]][target[1]] = {"legacy_collection_id":str(lcid),"legacy_slot_id":str(slot_id),"legacy_receipt_ids":[str(receipt_id)],
					"legacy_item":str(receipt.get("original_name", "")),"enchant":receipt.get("enchant", 0)}
				linked[str(receipt_id)] = true
				added += 1
	if added > 0: state.revision = int(state.revision) + 1
	return added

## [collection id, card id] of the free card a legacy receipt fills, or [];
## with `own` the card the player's own item already holds instead.
## The 각인 copy of a same-named collection is preferred for an engraved item.
func _legacy_target(candidates: Array, requirement: Dictionary, receipt: Dictionary, own: bool = false) -> Array:
	var item_key: String = match_key(str(requirement.get("name", "")))
	var enchant: Variant = receipt.get("enchant", requirement.get("enchant"))
	if not _int(enchant): return []
	var wants_engraved: bool = engraved(str(receipt.get("original_name", "")))
	var ordered: Array = []
	for pass_engraved: bool in [wants_engraved, not wants_engraved]:
		for cid: String in candidates:
			if engraved(str(source.collections[cid].name)) == pass_engraved and not ordered.has(cid): ordered.append(cid)
	for cid: String in ordered:
		for card: Dictionary in source.collections[cid].cards:
			if (not state.registered.get(cid, {}).has(str(card.id))) if own else card_registered(cid, str(card.id)): continue
			for option: Dictionary in card.items:
				if int(option.enchant) == int(enchant) and match_key(source.item_name(int(option.item_class_id))) == item_key: return [cid, str(card.id)]
	return []

func summary() -> Dictionary:
	var done: int = 0
	var links: int = 0
	if ready():
		for cid: String in source.active_order:
			if complete(cid): done += 1
	for cid: String in state.legacy_links: links += (state.legacy_links[cid] as Dictionary).size()
	return {"ready":source.ready,"collections":source.active_order.size(),"completed":done,"legacy_links":links,"problem":problem,"save_problem":save_problem}

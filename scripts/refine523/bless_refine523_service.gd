extends RefCounted
## World transactions for original 523 용해 (축복의 가루) and 질서의 연금.
## Every commit is one atomic save: the targets, the debited 상급 축복의 가루
## physical stacks (current523_native_stack ledger), the Adena cost, the
## granted output and the transaction RNG all persist together or not at all.
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
const RULES = preload("res://scripts/refine523/bless_refine523_rules.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
## Physical equipment fields every supplier writes. Any other non-empty field
## (equipment523 processing, quest receipts, smelt records, ...) belongs to
## another owner and has no original rule here: such an item is preserved.
## "blessed" / "source_bless_code": what a 축복 부여 scroll writes beside
## bless_state (docs/bless_refine523_missing_rules.md 7: blessed gear counts).
## "source_snapshot": the 제작 of the original recipes writes which tables made
## the item. Every crafted piece was refused here for it (사용자 보고 2026-12-30
## "제작으로 만든 일부 아이템은 컬랙션 등록도 안돼").
const PLAIN_FIELDS: Dictionary = {"source_snapshot":true,"blessed":true,"source_bless_code":true,"name":true,"level":true,"element":true,"element_level":true,
	"record":true,"bless_state":true,"sourceId":true,"source_m_reward_proof":true,"source_m_drop_proof":true}

static func _fail(reason: String, code: String = "refused") -> Dictionary:
	return {"ok":false,"reason":reason,"code":code}

## True when a physical equipment entry has no record of another owner (rule 8
## of docs/bless_refine523_missing_rules.md). Where a bag list marks what can be
## used, it asks the same question as the use itself.
static func plain_entry(entry: Dictionary) -> bool:
	for key: Variant in entry:
		if PLAIN_FIELDS.has(key): continue
		var value: Variant = entry[key]
		if value==null or (value is Dictionary and value.is_empty()) or (value is Array and value.is_empty()) or (value is String and value.is_empty()) or (value is bool and not value): continue
		return false
	return true

static func _equipped(world: Node, uid: String) -> bool:
	for slot: Variant in world.equipped_items:
		var value: Variant = world.equipped_items[slot]
		if value is Dictionary and str(value.get("instance_id",""))==uid: return true
	return false

## The plain original equipment behind one physical ID, or a refusal.
static func equipment(world: Node, uid: String) -> Dictionary:
	var entry: Variant = world.item_instances.get(uid)
	if not entry is Dictionary or not entry.get("record") is Dictionary or entry.has(STACK.RECEIPT): return _fail("원본 장비 개체가 아닙니다","not_equipment")
	var saved: Dictionary = entry.record
	if RETIRED_ITEMS.record(saved):return _fail(RETIRED_ITEMS.REASON,"retired_item")
	if saved.get("source_m_native_item")!=true or not D.equipment(saved): return _fail("원본 523 장비만 사용할 수 있습니다","not_native_equipment")
	var record: Dictionary = D.current_owned_record(saved)
	if record.is_empty(): return _fail("현재 원본 정의와 장비 정체가 맞지 않아 보존합니다","stale_record")
	var item_class_id: int = int(record.get("source_item_class_id",0))
	var raw: Dictionary = RULES.item_row(item_class_id)
	if raw.is_empty() or raw.get("TestItem")!=false: return _fail("원본 아이템 정의 확인 실패","item_row_missing")
	if not plain_entry(entry): return _fail("제련·연마 등으로 가공했거나 보상으로 받은 장비는 사용할 수 없습니다","extra_record")
	var level: Variant = entry.get("level",0)
	if not RULES._integer(level) or int(level)<0: return _fail("강화 수치 형식 확인 실패","level")
	var element_level: Variant = entry.get("element_level",0)
	if not RULES._integer(element_level): return _fail("속성 강화 수치 형식 확인 실패","element_level")
	var name_value: String = str(entry.get("name",""))
	if name_value!=str(record.get("name","")) or int(world.inventory.get(name_value,0))<1: return _fail("가방 소지 수량과 장비 개체가 맞지 않습니다","inventory")
	if _equipped(world,uid): return _fail("착용 중인 장비는 사용할 수 없습니다","equipped")
	if world._item_locked(name_value,uid) or world._item_locked(name_value): return _fail("잠긴 장비는 사용할 수 없습니다","locked")
	var bless: int = int(record.get("source_bless_raw",1))
	var state: String = str(entry.get("bless_state","normal"))
	if state in ["blessed","축복"]: bless = 2
	elif state in ["cursed","저주"]: bless = 3
	return {"ok":true,"uid":uid,"name":name_value,"record":record,"raw":raw,"item_class_id":item_class_id,"enchant":int(level),"element":str(entry.get("element","")),"element_level":int(element_level),"bless":bless}

## Reject before addition; callers use this while quoting, before removal/save.
static func dissolve_total(total: int, amount: int) -> int:
	if total<0 or amount<0 or amount>RULES.MAX_DISSOLVE_AMOUNT or total>RULES.MAX_DISSOLVE_AMOUNT-amount:return -1
	return total+amount

static func dissolve_quote(world: Node, uids: Array, method: int = 14) -> Dictionary:
	if uids.is_empty(): return _fail("용해할 장비를 선택하세요","empty")
	var seen: Dictionary = {}; var items: Array = []; var total: int = 0
	for value: Variant in uids:
		var uid: String = str(value)
		if seen.has(uid): return _fail("같은 장비를 두 번 선택했습니다","duplicate")
		seen[uid] = true
		var info: Dictionary = equipment(world,uid)
		if not info.ok: return info
		var element_level: int = info.element_level if info.element.is_empty() or info.element_level!=0 else 1
		var yielded: Dictionary = RULES.dissolve_yield(info.item_class_id,info.enchant,element_level) if method==14 else RULES.advanced_dissolve_yield(info.item_class_id,element_level,method,info.enchant)
		if not yielded.ok: return yielded
		info["amount"] = int(yielded.amount); info["grade_id"] = int(yielded.grade_id)
		total=dissolve_total(total,int(yielded.amount))
		if total<0:return _fail("용해 합계가 안전한 정수 범위를 초과합니다","amount_overflow")
		items.append(info)
	var output: int = int(APPROVED_SOLVENT_OUTPUTS.get(method,0))
	return {"ok":true,"items":items,"output_item_class_id":output,"total":total}

## Supplier stage over an already staged bag (the targets already removed).
static func _grant(world: Node, inventory: Dictionary, instances: Dictionary, gold: int, grants: Array, origin: Dictionary) -> Dictionary:
	var view := STACK.SupplierView.new()
	view.host = world; view.inventory = inventory; view.item_instances = instances; view.gold = gold
	var staged: Dictionary = SUPPLY.stage(view,grants,origin)
	view.free()
	return staged

static func _remove(inventory: Dictionary, instances: Dictionary, info: Dictionary) -> void:
	instances.erase(info.uid)
	var remaining: int = int(inventory.get(info.name,0))-1
	if remaining>0: inventory[info.name] = remaining
	else: inventory.erase(info.name)

static func _apply(world: Node, overrides: Dictionary, acquisitions: Dictionary) -> void:
	world.inventory = overrides.inventory
	world.item_instances = overrides.item_instances
	if overrides.has("gold"): world.gold = int(overrides.gold)
	if overrides.has("consumable_state"): world.consumable_service.import_state(overrides.consumable_state)
	SUPPLY.note_committed_acquisitions(world,acquisitions)
	if world.hud!=null:
		world.hud.refresh_inventory(world.inventory)
	world.publish_bag_change_hud("bless_refine523_service._apply")

static func dissolve(world: Node, uids: Array, expected_quote: Dictionary = {}) -> Dictionary:
	var quote: Dictionary = dissolve_quote(world,uids)
	if not quote.ok: return quote
	if not expected_quote.is_empty() and quote != expected_quote:
		return _fail("선택 장비 또는 결과 수량이 바뀌어 용해하지 않았습니다.","stale_dissolve_quote")
	var inventory: Dictionary = world.inventory.duplicate(true)
	var instances: Dictionary = world.item_instances.duplicate(true)
	var ledger: Array = []
	for info: Dictionary in quote.items:
		_remove(inventory,instances,info)
		ledger.append({"physical_id":info.uid,"item_class_id":info.item_class_id,"enchant":info.enchant,"grade_id":info.grade_id,"amount":info.amount})
	var origin: Dictionary = {"kind":"source523_bless_powder_dissolution","table":"BlessPowderAmount","dissolved":ledger}
	var staged: Dictionary = _grant(world,inventory,instances,int(world.gold),[{"item_class_id":RULES.BLESS_POWDER_ITEM,"amount":int(quote.total),"bless_raw":1,"enchant":0}],origin)
	if not staged.get("ok",false): return _fail(str(staged.get("error","축복의 가루 지급 준비 실패")) + " · 장비 보존","grant")
	if world._save_game(true,staged.overrides)!=OK: return _fail("용해 저장 실패 · 장비 보존","save")
	_apply(world,staged.overrides,staged.acquired_classes)
	return {"ok":true,"kind":"dissolve","dissolved":ledger,"output_item_class_id":RULES.BLESS_POWDER_ITEM,"amount":int(quote.total),"detail":"용해 %d개 → 축복의 가루 %d" % [ledger.size(),int(quote.total)]}

## Proven physical stacks of one original ItemClass (normal bless), in ID order.
static func stacks_of(world: Node, item_class_id: int, expected_uid: String = "") -> Dictionary:
	var ids: Array = world.item_instances.keys() if expected_uid.is_empty() else [expected_uid]
	ids.sort()
	var stacks: Array = []; var total: int = 0
	for uid: Variant in ids:
		var owned: Dictionary = STACK.proof(world,str(uid))
		if owned.is_empty() or int(owned.record.get("source_item_class_id",0))!=item_class_id: continue
		var name_value: String = str(owned.record.name)
		if world._item_locked(name_value,str(uid)) or world._item_locked(name_value): continue
		stacks.append({"uid":str(uid),"owned":owned}); total += int(owned.remaining)
	return {"stacks":stacks,"total":total}

static func _debit_requests(stacks: Array, need: int) -> Array:
	var requests: Array = []; var remaining: int = need
	for stack: Dictionary in stacks:
		if remaining==0: break
		var owned: Dictionary = stack.owned
		var amount: int = mini(remaining,int(owned.remaining))
		requests.append({"physical_id":stack.uid,"quantity":amount,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-amount,STACK.RECEIPT:owned.receipt.duplicate(true)})
		remaining -= amount
	return requests

## Solvent item classes the bag holds, with their method/output (상급·최상급 용해제).
static func solvents_owned(world: Node) -> Array:
	var found: Dictionary = {}
	for uid: Variant in world.item_instances:
		var owned: Dictionary = STACK.proof(world,str(uid))
		if owned.is_empty(): continue
		var id: int = int(owned.record.get("source_item_class_id",0))
		if found.has(id) or RETIRED_ITEMS.record(owned.record): continue
		var spec: Dictionary = RULES.solvent(id)
		if not spec.is_empty() and int(spec.method) in [24,34]: found[id] = spec
	var result: Array = found.values()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.item_class_id)<int(b.item_class_id))
	return result

## A bag click selects an exact held solvent. Its method chooses the target
## eligibility and powder table; opening the bag flow has no save side effect.
static func solvent_use_profile(definition: Dictionary) -> Dictionary:
	var raw: Dictionary=definition.get("original_item",{})
	var category: Dictionary=definition.get("category",{})
	if category.get("Name")!="Solvent" or raw.get("TestItem")!=false or raw.get("TargettingTypeID")!=12 or str(raw.get("ServiceRegionCode",""))!="":return {}
	var seen: Dictionary={}
	for link: Dictionary in definition.get("item_bonus",[]):
		var name: String=str(link.get("bonus_type",{}).get("Name",""))
		var bonus: Dictionary=link.get("bonus",{})
		if name not in ["DissolutionMethodID","SolutionItemClassID","DeleteTime"] or seen.has(name) or link.get("IsPossession")!=false or bonus.get("BonusApplicationTypeID")!=0 or bonus.get("BonusApplicationTargetID")!=0:return {}
		seen[name]=true
	if not seen.has("DissolutionMethodID") or not seen.has("SolutionItemClassID"):return {}
	var id: int=int(raw.get("ID",0))
	var result: Dictionary=RULES.solvent(id)
	if result.is_empty() or not APPROVED_SOLVENT_OUTPUTS.has(int(result.method)) or int(result.output_item_class_id)!=int(APPROVED_SOLVENT_OUTPUTS[int(result.method)]):return {}
	if int(result.method)==14 and id!=183:return {}
	result["can_use_when_invisible"]=raw.get("CanUseWhenInvisible")==true
	return result

const APPROVED_SOLVENT_OUTPUTS={14:RULES.BLESS_POWDER_ITEM,24:RULES.ADVANCED_BLESS_POWDER_ITEM,34:192654}

static func selected_solvent(world: Node, uid: String) -> Dictionary:
	if uid.is_empty() or not _solvent_available(world):return {}
	var owned: Dictionary=STACK.proof(world,uid)
	if owned.is_empty() or RETIRED_ITEMS.record(owned.record):return {}
	var name_value: String=str(owned.record.name)
	if world._item_locked(name_value,uid) or world._item_locked(name_value):return {}
	if not STACK.integer(world.inventory.get(name_value)) or int(world.inventory[name_value])<int(owned.remaining):return {}
	var spec: Dictionary=_held_solvent_spec(world,owned.record)
	if spec.is_empty():return {}
	return {"spec":spec,"uid":uid,"owned":owned}

static func _solvent_available(world: Node) -> bool:
	return not STACK.busy and not world.quest_service.save_blocked and str(world.patch523_owner_state_problem).is_empty() and world.hp>0 and not world._option_awakening_busy() and world._patch523_item_allowed()

static func _held_solvent_spec(world: Node, record: Dictionary) -> Dictionary:
	if record.get("source_bless_raw")!=1:return {}
	var effect: Dictionary=STACK.profile(record)
	if effect.get("kind")!="solvent_refine":return {}
	var problem: String=load("res://scripts/loot/patch523_item_use.gd").call("eligibility",world,record)
	var spec: Dictionary=effect.spec
	if not problem.is_empty() or (not spec.can_use_when_invisible and world.is_player_concealed()):return {}
	return spec

## Keep the inventory key as selected. A previous shop can have stored it as
## a plain count. A new receipt-free remainder may coexist with proven stacks.
static func solvent_from_reference(world: Node, reference: String) -> Dictionary:
	var parts: PackedStringArray=reference.split("@@@",true)
	if parts.size()==2 and not parts[1].is_empty():
		var exact: Dictionary=selected_solvent(world,parts[1])
		return exact if not exact.is_empty() and exact.owned.record.name==parts[0] else {}
	if parts.size()!=1 or reference.is_empty() or not _solvent_available(world) or world._item_locked(reference):return {}
	var record: Dictionary=world._find_catalog_item_record(reference)
	if record.get("name")!=reference:return {}
	var remaining: int
	if record.get("source_m_native_item")==true:
		if world.catalog_item_variant_count.get(reference)!=1 or world._catalog_item_from_source_id(str(record.get("sourceId","")))!=record:return {}
		remaining=STACK.plain_balance_remaining(world,reference)
	else:
		record=STACK.CATALOG_STACK.action_record(world,record)
		if record.is_empty() or not STACK.CATALOG_STACK.holds_plain(world,reference):return {}
		remaining=int(world.inventory[reference])
	if remaining<1 or world.item_life523.has_life_row(record):return {}
	var spec: Dictionary=_held_solvent_spec(world,record)
	return {"spec":spec,"uid":"","owned":{"remaining":remaining}} if not spec.is_empty() else {}

static func selected_dissolve_quote(world: Node, uids: Array, reference: String) -> Dictionary:
	if uids.size()!=1:return _fail("용해할 장비를 한 개 선택하세요","target_selection")
	var exact: Dictionary=solvent_from_reference(world,reference)
	if exact.is_empty():return _fail("선택한 원본 용해제의 보유·잠금·기간을 다시 확인하세요","solvent_selection_changed")
	var quote: Dictionary=dissolve_quote(world,uids,int(exact.spec.method))
	if not quote.ok:return quote
	quote["solvent"] = exact.spec
	quote["solvent_reference"] = reference
	quote["solvent_remaining"] = exact.owned.remaining
	quote["solvent_used"] = 1
	quote["requests"] = _debit_requests([exact],1) if not str(exact.uid).is_empty() else []
	return quote

static func dissolve_selected(world: Node, uids: Array, reference: String, expected_quote: Dictionary) -> Dictionary:
	var quote: Dictionary=selected_dissolve_quote(world,uids,reference)
	if not quote.ok:return quote
	if quote!=expected_quote:return _fail("장비 또는 용해제의 수량이 바뀌어 용해하지 않았습니다.","stale_dissolve_quote")
	var inputs: Dictionary
	if not quote.requests.is_empty():
		var debit: Dictionary=STACK.stage_debit(world,quote.requests)
		if not debit.get("ok",false):return _fail(str(debit.get("reason","용해제 차감 준비 실패")),"debit")
		inputs=debit.overrides
	else:
		inputs={"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true)}
		inputs.inventory[reference]=int(inputs.inventory[reference])-1
		if inputs.inventory[reference]==0:inputs.inventory.erase(reference)
	var origin: Dictionary=_solvent_origin(quote)
	return _commit_solvent_dissolve(world,quote,inputs,origin)

## Single synchronous preview, not a quote or a debit authority. The actual
## confirmation revalidates all IDs/locks/source lifetime and its target batch.
static func selected_solvent_targets(world: Node, exact: Dictionary) -> Array:
	var ids: Array=world.item_instances.keys(); ids.sort()
	var result: Array=[]
	for key: Variant in ids:
		var uid: String=str(key)
		var entry: Variant=world.item_instances[key]
		if not entry is Dictionary or entry.has(STACK.RECEIPT) or not entry.get("record") is Dictionary or not D.equipment(entry.record):continue
		var info: Dictionary=equipment(world,uid)
		if not info.get("ok",false):continue
		var element_level: int=info.element_level if info.element.is_empty() or info.element_level!=0 else 1
		var yielded: Dictionary=RULES.advanced_dissolve_yield(info.item_class_id,element_level,int(exact.spec.method),info.enchant)
		if yielded.get("ok",false):result.append({"uid":uid,"label":"+%d %s" % [int(info.enchant),str(entry.get("name",""))],"amount":int(yielded.amount)})
	return result

## 상급·최상급 용해 (TWILIGHT 근사): one solvent per item, output = the solvent's
## SolutionItemClassID, amount = RULES.advanced_dissolve_yield with the item's
## own enchant (원본 safe/pow rule). dissolve_advanced re-runs this same quote.
static func dissolve_advanced_quote(world: Node, uids: Array, solvent_item_class_id: int, selected_uid: String = "") -> Dictionary:
	var spec: Dictionary = RULES.solvent(solvent_item_class_id)
	if spec.is_empty() or int(spec.method) not in [24,34]: return _fail("상급·최상급 용해제가 아닙니다","solvent")
	var quote: Dictionary=dissolve_quote(world,uids,int(spec.method))
	if not quote.ok:return quote
	var need: int = uids.size()*RULES.ADVANCED_SOLVENT_PER_ITEM
	var owned: Dictionary={}
	if selected_uid.is_empty(): owned=stacks_of(world,solvent_item_class_id)
	else:
		var exact: Dictionary=selected_solvent(world,selected_uid)
		if exact.is_empty() or int(exact.spec.item_class_id)!=solvent_item_class_id:return _fail("선택한 원본 용해제의 보유·잠금·기간을 다시 확인하세요","solvent_selection_changed")
		owned={"total":int(exact.owned.remaining),"stacks":[exact]}
	if int(owned.total)<need: return _fail("용해제가 부족합니다 (%d/%d)" % [int(owned.total),need],"solvent_short")
	quote.merge({"solvent":spec,"requests":_debit_requests(owned.stacks,need),"solvent_used":need})
	return quote

static func dissolve_advanced(world: Node, uids: Array, solvent_item_class_id: int, selected_uid: String = "") -> Dictionary:
	var quote: Dictionary = dissolve_advanced_quote(world,uids,solvent_item_class_id,selected_uid)
	if not quote.ok: return quote
	var debit: Dictionary = STACK.stage_debit(world,quote.requests)
	if not debit.get("ok",false): return _fail(str(debit.get("reason",debit.get("error","용해제 차감 준비 실패"))),"debit")
	return _commit_solvent_dissolve(world,quote,debit.overrides,_solvent_origin(quote))

static func _solvent_origin(quote: Dictionary) -> Dictionary:
	var advanced: bool=int(quote.solvent.method)!=14
	var origin: Dictionary={"kind":"source523_advanced_dissolution" if advanced else "source523_bless_powder_dissolution",
		"table":"AdvancedBlessPowderAmount" if advanced else "BlessPowderAmount","solvent_item_class_id":int(quote.solvent.item_class_id)}
	if advanced:origin["approximation"]="TWILIGHT"
	return origin

static func _commit_solvent_dissolve(world: Node, quote: Dictionary, inputs: Dictionary, origin: Dictionary) -> Dictionary:
	var inventory: Dictionary=inputs.inventory
	var instances: Dictionary=inputs.item_instances
	var ledger: Array = []
	for info: Dictionary in quote.items:
		_remove(inventory,instances,info)
		ledger.append({"physical_id":info.uid,"item_class_id":info.item_class_id,"enchant":info.enchant,"grade_id":info.grade_id,"amount":info.amount})
	origin["dissolved"]=ledger
	var staged: Dictionary = _grant(world,inventory,instances,int(world.gold),[{"item_class_id":int(quote.output_item_class_id),"amount":int(quote.total),"bless_raw":1,"enchant":0}],origin)
	if not staged.get("ok",false): return _fail(str(staged.get("error","가루 지급 준비 실패")) + " · 장비·용해제 보존","grant")
	if inputs.has("consumable_state"):staged.overrides["consumable_state"]=inputs.consumable_state
	if world._save_game(true,staged.overrides)!=OK: return _fail("용해 저장 실패 · 장비·용해제 보존","save")
	_apply(world,staged.overrides,staged.acquired_classes)
	var output_name: String = str(D.definition_id(str(int(quote.output_item_class_id))).get("native_record",{}).get("name",""))
	var advanced: bool=origin.has("approximation")
	var detail: String="용해 %d개 (용해제 %d) → %s %d" % [ledger.size(),int(quote.solvent_used),output_name,int(quote.total)]
	if advanced:detail+=" · TWILIGHT 근사"
	return {"ok":true,"kind":"dissolve_advanced" if advanced else "dissolve","dissolved":ledger,"output_item_class_id":int(quote.output_item_class_id),"amount":int(quote.total),"solvent_used":int(quote.solvent_used),"detail":detail}

## Proven physical 상급 축복의 가루 stacks, in physical ID order.
static func powder_owned(world: Node) -> Dictionary:
	var ids: Array = world.item_instances.keys(); ids.sort()
	var stacks: Array = []; var total: int = 0
	for uid: Variant in ids:
		var owned: Dictionary = STACK.proof(world,str(uid))
		if owned.is_empty() or int(owned.record.get("source_item_class_id",0))!=RULES.ADVANCED_BLESS_POWDER_ITEM or int(owned.record.get("source_bless_raw",0))!=1: continue
		var name_value: String = str(owned.record.name)
		if world._item_locked(name_value,str(uid)) or world._item_locked(name_value): continue
		stacks.append({"uid":str(uid),"owned":owned}); total += int(owned.remaining)
	return {"stacks":stacks,"total":total}

## Read the same item-to-result contract used by the transaction, before
## checking powder, adena or mode. Opening a result list does not roll.
static func refine_recipe(world: Node, uid: String) -> Dictionary:
	var info: Dictionary = equipment(world,uid)
	if not info.ok: return info
	# TWILIGHT 근사(근거 약함, docs #14): a blessed/cursed target keeps its
	# bless state on the output. Elemental enchant stays refused: the item
	# supplier has no elemental field to carry it.
	if info.bless not in [1,2,3]: return _fail("축복 상태 확인 실패","bless_state")
	if info.element_level!=0 or not info.element.is_empty(): return _fail("속성 강화 장비의 연금 결과 계승 규칙이 원본 표에 없어 보존합니다","element")
	var entry: Dictionary = RULES.refine_entry(info.item_class_id,info.enchant)
	if not entry.ok: return entry
	return {"ok":true,"target":info,"entry":entry}

static func refine_quote(world: Node, uid: String, mode: String) -> Dictionary:
	var recipe: Dictionary = refine_recipe(world,uid)
	if not recipe.get("ok",false): return recipe
	var info: Dictionary = recipe.target
	var entry: Dictionary = recipe.entry
	# "amount:N|special:M" adds M special inputs (TWILIGHT 근사, docs #12).
	var special_amount: int = 0
	if mode.contains("|special:"):
		special_amount = int(mode.get_slice("|special:",1)) if mode.get_slice("|special:",1).is_valid_int() else -1
		mode = mode.get_slice("|special:",0)
		if special_amount<0: return _fail("특수 재료 수량 형식 확인 실패","special_format")
	var registered: Dictionary = RULES.registration(entry,mode)
	if not registered.ok: return registered
	var special: Dictionary = RULES.special_registration(entry,special_amount)
	if not special.ok: return special
	if special_amount>0:
		registered = registered.duplicate(true)
		registered["main_probability"] = int(registered.probability)
		registered["special_amount"] = special_amount
		registered["special_probability"] = int(special.probability)
		registered.probability = mini(RULES.SCALE,int(registered.probability)+int(special.probability))
	var powder: Dictionary = powder_owned(world)
	var need: int = int(registered.amount)
	if int(powder.total)<need: return _fail("상급 축복의 가루가 부족합니다 (%d/%d)" % [int(powder.total),need],"powder")
	if int(world.gold)<int(entry.cost): return _fail("아데나가 부족합니다 (%d/%d)" % [int(world.gold),int(entry.cost)],"adena")
	var requests: Array = []; var remaining: int = need
	for stack: Dictionary in powder.stacks:
		var owned: Dictionary = stack.owned
		var amount: int = mini(remaining,int(owned.remaining))
		requests.append({"physical_id":stack.uid,"quantity":amount,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-amount,STACK.RECEIPT:owned.receipt.duplicate(true)})
		remaining -= amount
		if remaining==0: break
	if special_amount>0:
		var specials: Dictionary = stacks_of(world,int(special.item_class_id))
		if int(specials.total)<special_amount: return _fail("특수 재료가 부족합니다 (%d/%d)" % [int(specials.total),special_amount],"special_short")
		requests.append_array(_debit_requests(specials.stacks,special_amount))
	return {"ok":true,"target":info,"entry":entry,"registration":registered,"requests":requests,"cost":int(entry.cost),"percent":RULES.percent_text(int(registered.probability))}

static func refine(world: Node, uid: String, mode: String) -> Dictionary:
	var quote: Dictionary = refine_quote(world,uid,mode)
	if not quote.ok: return quote
	var debit: Dictionary = STACK.stage_debit(world,quote.requests)
	if not debit.get("ok",false): return _fail(str(debit.get("reason",debit.get("error","상급 축복의 가루 차감 준비 실패"))),"debit")
	var overrides: Dictionary = debit.overrides
	var rng := RandomNumberGenerator.new()
	rng.state = world.rng.state
	var roll: int = rng.randi_range(0,RULES.SCALE-1)
	var success: bool = roll<int(quote.registration.probability)
	var gold: int = int(world.gold)-int(quote.cost)
	var inventory: Dictionary = overrides.inventory
	var instances: Dictionary = overrides.item_instances
	var output: Dictionary = {}
	var acquisitions: Dictionary = {}
	var staged: Dictionary = {"inventory":inventory,"item_instances":instances,"gold":gold,"consumable_state":overrides.consumable_state}
	if success:
		output = RULES.pick_output(quote.entry,rng)
		_remove(inventory,instances,quote.target)
		var origin: Dictionary = {"kind":"source523_refine","table":"RefineOutput","refine_item_group_id":int(quote.entry.group_id),"target_physical_id":uid,"target_item_class_id":int(quote.target.item_class_id),"target_enchant":int(quote.target.enchant),"registered_amount":int(quote.registration.amount),"probability":int(quote.registration.probability),"roll":roll,"output_row_id":int(output.ID)}
		var granted: Dictionary = _grant(world,inventory,instances,gold,[{"item_class_id":int(output.ItemClassID),"amount":1,"bless_raw":int(quote.target.bless),"enchant":int(output.Enchant)}],origin)
		if not granted.get("ok",false): return _fail(str(granted.get("error","연금 결과 지급 준비 실패")) + " · 재료·장비 보존","grant")
		staged = granted.overrides
		acquisitions = granted.acquired_classes
		staged["consumable_state"] = overrides.consumable_state
	var before: int = world.rng.state
	world.rng.state = rng.state
	if world._save_game(true,staged)!=OK:
		world.rng.state = before
		return _fail("질서의 연금 저장 실패 · 재료·아데나·장비 보존","save")
	_apply(world,staged,acquisitions)
	var result: Dictionary = {"ok":true,"kind":"refine","success":success,"roll":roll,"probability":int(quote.registration.probability),"registered_amount":int(quote.registration.amount),"cost":int(quote.cost),"target_physical_id":uid}
	if success:
		result["output_item_class_id"] = int(output.ItemClassID); result["output_enchant"] = int(output.Enchant)
		result["detail"] = "질서의 연금 성공 · +%d %s" % [int(output.Enchant),str(D.definition_id(str(int(output.ItemClassID))).get("native_record",{}).get("name",""))]
	else:
		result["detail"] = "질서의 연금 실패 · 대상 장비는 돌아왔습니다"
	return result

## Rows for the panel: dissolvable / refinable owned equipment with reasons.
static func snapshot(world: Node) -> Dictionary:
	var dissolve_rows: Array = []; var refine_rows: Array = []
	var ids: Array = world.item_instances.keys(); ids.sort()
	for value: Variant in ids:
		var uid: String = str(value)
		var entry: Variant = world.item_instances[uid]
		if not entry is Dictionary or entry.has(STACK.RECEIPT) or not entry.get("record") is Dictionary or not D.equipment(entry.record): continue
		var info: Dictionary = equipment(world,uid)
		var label: String = "+%d %s" % [int(entry.get("level",0)),str(entry.get("name",""))]
		if not info.ok:
			dissolve_rows.append({"uid":uid,"label":label,"ok":false,"reason":info.reason})
			continue
		var element_level: int = info.element_level if info.element.is_empty() or info.element_level!=0 else 1
		var yielded: Dictionary = RULES.dissolve_yield(info.item_class_id,info.enchant,element_level)
		dissolve_rows.append({"uid":uid,"label":label,"ok":yielded.ok,"amount":int(yielded.get("amount",0)),"reason":str(yielded.get("reason",""))})
		var entry_rule: Dictionary = RULES.refine_entry(info.item_class_id,info.enchant)
		if entry_rule.ok:
			var output: Dictionary = entry_rule.outputs[0]
			refine_rows.append({"uid":uid,"label":label,"min":int(entry_rule.input.MinAmount),"max":int(entry_rule.input.MaxAmount),"min_percent":RULES.percent_text(int(entry_rule.input.MinProbability)),"max_percent":RULES.percent_text(int(entry_rule.input.MaxProbability)),"cost":int(entry_rule.cost),"output_enchant":int(output.Enchant),"output_name":str(D.definition_id(str(int(output.ItemClassID))).get("native_record",{}).get("name","")),"special_inputs":entry_rule.special_inputs.size(),"input":entry_rule.input.duplicate(true)})
	return {"installed":RULES.installed(),"solvents":solvents_owned(world) if RULES.installed() else [],"dissolve":dissolve_rows,"refine":refine_rows,"powder":int(powder_owned(world).total),"gold":int(world.gold),"refine_contents_enabled":RULES.refine_contents_enabled() if RULES.installed() else null}

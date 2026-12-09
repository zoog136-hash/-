extends SceneTree
## The original 'AutoUseRegistrable' row no longer turns HP into an
## unsupported effect. Check actual bag and original-configured quickslot.
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://tests/pack_profile.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const INV=preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const ID=19473
var checks:int=0
var failures:Array[String]=[]
var rejected:Dictionary={}
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures.append(label);printerr("NATIVE_AUTO_HP_MAIN_FAIL ",label)
	return ok
func _initialize()->void:run.call_deferred()
func run()->void:
	var source:String=PACK.definitions("TWILIGHT_AUTO_HP_DEFINITIONS")
	var ran:bool=false
	if not source.is_empty() and ck(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated Main file"):
		await exact(source);ran=true
	# The input-free check also runs when the pack launch supplied the input.
	if not ran or PACK.pack_configured():
		ck(D.hp_use_metadata({}).get("ok")==false,"no input is not an HP potion")
	print("NATIVE_AUTO_HP_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, not source.is_empty(), "exact auto HP potion on actual Main", "TWILIGHT_AUTO_HP_DEFINITIONS")))
	quit(0 if failures.is_empty() else 1)

static func expected_hp(w:Node)->int:
	var rng:=RandomNumberGenerator.new();rng.seed=w.rng.seed;rng.state=w.rng.state
	var raw:int=20+rng.randi_range(1,6)+rng.randi_range(1,6)
	var amount:int=int(w._source_hp_potion_parameters(raw).heal_amount)
	return mini(w._effective_max_hp(),w.hp+int(w.patch523_npc_spells.extensions.healing(amount,true)))

func exact(source:String)->void:
	var w:Node=load("res://Main.tscn").instantiate();root.add_child(w);w.set_process(false);w.save_timer=-100000
	ck(QA.enter_game(w),"actual Main enters")
	await process_frame;await process_frame
	w.field_population.set_process(false);w.player.set_physics_process(false)
	OS.set_environment("TWILIGHT_PATCH523_CONTENT",source);SOURCE.reset()
	ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"pinned original exact source")
	w.skill_awakening=w.SKILL_AWAKENING.new();w.skill_awakening.configure(w)
	var item:Dictionary=D.variant_item(D.definition_id(str(ID)).get("native_record",{}),1)
	var profile:Dictionary=STACK.profile(item);var meta:Dictionary=profile.get("metadata",{})
	var dice:Dictionary=item.get("heal_spec",{})
	if not ck(profile.get("kind")=="hp" and meta.get("auto_use_registrable")==true and meta.get("source_consume_delay_ms")==1000 and meta.get("consume_effect_sprite_id")==16007 and dice.get("HPRestoration")==20 and dice.get("HPRestorationDiceNumber")==2 and dice.get("HPRestorationDiceSpotCount")==6,"original 20+2d6 HP, 1000ms, original effect, and auto flag"):
		w.queue_free();await process_frame;return
	w.catalog_db["아이템"].append(item);w._index_catalog_item_sources()
	if not ck(INV.commit(w,[{"item_class_id":ID,"amount":3,"bless_raw":1,"enchant":0}],{"kind":"qa_auto_hp_potion"}),"three physical units through the original supply owner"):
		w.queue_free();await process_frame;return
	var uid:String=""
	for candidate:String in w.item_instances:
		if STACK.proof(w,candidate).get("receipt",{}).get("item_class_id")==ID:uid=candidate;break
	if not ck(not uid.is_empty(),"physical receipt found"):
		w.queue_free();await process_frame;return
	var name:String=str(item.name);var ref:String=name+"@@@"+uid
	w.hp=w._effective_max_hp()
	w.hud.inventory_item_activated.emit(ref)
	ck(STACK.proof(w,uid).get("remaining")==3,"full HP refuses without wasting the original bottle")
	w.hp=10
	var expected:int=expected_hp(w)
	var before_hud:Dictionary=w.hud_publish_counts.duplicate()
	w.hud.inventory_item_activated.emit(ref)
	ck(w.hp==expected and STACK.proof(w,uid).get("remaining")==2 and w.item_use_cooldowns.get("m523:item:19473")==1.0,"actual manual bag use keeps source roll, consumes one and starts 1s cooldown: "+w.hud.message_label.text)
	ck(w.hud_publish_counts.items==before_hud.items+1 and w.hud_publish_counts.vitals==before_hud.vitals+1 and w.hud_publish_counts.full==before_hud.full,"manual potion refreshes the bag and vitals without a full rebuild")
	ck(w.hud.character_state.get("hp")==expected and w.hud.character_state.get("item_instances",{}).get(uid,{}).get(STACK.QUANTITY)==2,"manual potion shows the committed HP and remaining quantity")
	var bag: Control = w.hud.lineage_inventory_ui
	ck(bag.inventory.get(name)==2 and bag.character_state.get("item_instances",{}).get(uid,{}).get(STACK.QUANTITY)==2 and bag._state_publish_depth==0,"bag model receives paired committed quantity and receipt")
	w.hud.inventory_item_activated.emit(ref)
	ck(w.hp==expected and STACK.proof(w,uid).get("remaining")==2,"immediate second press preserves remaining bottles")
	w.hp = 10
	w.item_use_cooldowns.clear()
	var ledger: Dictionary = w.consumable_service.native_stack_validation_state()[STACK.USES]
	var rng_before: int = w.rng.state
	ledger["invalid_closed_row"] = {}
	w.hud.inventory_item_activated.emit(ref)
	ck(w.hp==10 and w.rng.state==rng_before and w.item_use_cooldowns.is_empty()
		and STACK.proof(w,uid).get("remaining")==2, "an unrelated invalid ledger row forces a new proof and preserves healing, stock, and RNG")
	ledger.erase("invalid_closed_row")
	expected = expected_hp(w)
	w.hud.inventory_item_activated.emit(ref)
	ck(w.hp==expected and STACK.proof(w,uid).get("remaining")==1,"restoring the journal allows one exact debit")
	ck(w._save_game(true)==OK,"ordinary coalesced adjustment persists at normal save")
	w._load_game(true)
	ck(w.hp==expected and STACK.proof(w,uid).get("remaining")==1,"durable actual HP and debit after reload")
	w.item_use_cooldowns.clear();w.hp=10;w.auto_item_clock=0.0
	w.quickslots[0]={"kind":"item","id":name,"auto":true}
	ck(w._quickslot_registration_error("item",name).is_empty() and w._quickslot_auto_allowed(w.quickslots[0]),"real quickslot registration and enabled automatic use")
	expected=expected_hp(w)
	w._run_auto_item_quickslots(1.0)
	ck(w.hp==expected and not w.item_instances.has(uid) and not w.inventory.has(name),"actual auto quickslot consumes same physical bottle, exact roll and no second debit")
	await home_elixir(w)
	w.queue_free();await process_frame

func refuse(_p:String,payload:Dictionary)->Error:
	rejected=payload
	return ERR_CANT_CREATE

func home_elixir(w:Node)->void:
	var large:int=D.LARGE_HP_ELIXIR_ID
	var item:Dictionary=D.variant_item(D.definition_id(str(large)).get("native_record",{}),1)
	var historical:Dictionary=D.variant_item(D.definition_id("234884").get("native_record",{}),1)
	# store488 (2026-12-01): the older event row now heals with its own original
	# ClassUsageInterval (1800 s) instead of staying a storage stack.
	ck(STACK.profile(historical).get("kind")=="hp" and int(STACK.profile(historical).get("metadata",{}).get("source_reuse_delay_seconds",0))==1800,"older event uses its own original long-HP interval")
	var effect:Dictionary=STACK.profile(item)
	var meta:Dictionary=effect.get("metadata",{})
	if not ck(effect.get("kind")=="hp" and item.get("heal_spec",{}).get("HPRestoration")==6000 and meta.get("source_consume_delay_ms")==1000 and meta.get("source_reuse_delay_seconds")==900 and meta.get("consume_effect_sprite_id")==189,"original one-second effect and independent 900-second reuse: "+str(meta)):return
	w.catalog_db["아이템"].append(item);w._index_catalog_item_sources();w.max_hp=10000
	w._invalidate_equipment_static();w.hp=100;w.item_use_cooldowns.clear()
	if not ck(w._effective_max_hp()>=6100 and INV.commit(w,[{"item_class_id":large,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"qa_large_hp_elixir"}),"two actual original elixirs stored"):return
	var uid:String=""
	for k:String in w.item_instances:
		if STACK.proof(w,k).get("receipt",{}).get("item_class_id")==large:uid=k;break
	if not ck(not uid.is_empty(),"large potion stock is physical"):return
	var name:String=str(item.name);var ref:String=name+"@@@"+uid
	var key:String="m523:item:"+str(large)
	# User rule 2026-12-08 (a72ecc63a): below the HP auto threshold the HUD
	# potion slot is drunk with no quickslot or AUTO flag. These checks are about
	# the manual elixir's own quickslot and bag routes, so HP auto is off here,
	# as in hud_potion_slot_auto_use_main_test's "HP auto off" case.
	w.set_consumable_auto_settings({"hp_enabled":false})
	var base:String=FileAccess.get_sha256(w.save_path())
	w.quickslots[0]={"kind":"item","id":name,"auto":true};w.auto_item_clock=0.0;w._run_auto_item_quickslots(1.0)
	ck(not w._quickslot_auto_allowed(w.quickslots[0]) and w.hp==100 and STACK.proof(w,uid).get("remaining")==2,"no unsupported automatic end-run of source manual item")
	w.equipment_collections.test_save_writer=refuse
	w.hud.inventory_item_activated.emit(ref)
	ck(rejected.get("hp")==6100 and rejected.get("inventory",{}).get(name)==1 and rejected.get("item_use_cooldowns",{}).get(key)==900,"one durable candidate combines exact HP, debit and independent clock")
	ck(w.hp==100 and STACK.proof(w,uid).get("remaining")==2 and not w.item_use_cooldowns.has(key) and FileAccess.get_sha256(w.save_path())==base,"no HP/clock/receipt change on refused durable commit")
	w.equipment_collections.test_save_writer=Callable();w._load_game(true)
	var bag: Control=w.hud.lineage_inventory_ui
	bag.show_inventory()
	bag._select_item(ref)
	w.quickslots[0]={"kind":"item","id":name,"instance_id":uid,"auto":false}
	w.hud.set_quickslot_state(w.effective_quickslots(),w.inventory,w._combined_active_buffs(),false)
	await process_frame
	var builds: int=bag.inventory_list_rebuilds
	var quantity_revision: int=bag.native_quantity_revision
	var order: Array=bag.sorted_references.duplicate()
	w.hud.inventory_item_activated.emit(ref)
	ck(w.hp==6100 and STACK.proof(w,uid).get("remaining")==1 and w.item_use_cooldowns.get(key)==900,"actual manual elixir uses original full HP amount and long wait: "+w.hud.message_label.text)
	ck(w.hud.character_state.get("item_instances",{}).get(uid,{}).get(STACK.QUANTITY)==1,"atomic healing publishes the remaining physical quantity")
	ck(bag.native_quantity_revision==quantity_revision+1 and bag.inventory_list_rebuilds==builds \
		and bag.inventory.get(name)==1 and bag.sorted_references==order and bag.selected_item==ref,
		"an open bag patches the retained physical amount without rebuilding or moving selection")
	ck(w.hud.quickslot_captions[0].text=="1", "the registered physical quickslot shows the same remaining amount")
	w._load_game(true)
	base=FileAccess.get_sha256(w.save_path())
	w.hud.inventory_item_activated.emit(ref)
	ck(w.hp==6100 and STACK.proof(w,uid).get("remaining")==1 and w.item_use_cooldowns.get(key)==900 and FileAccess.get_sha256(w.save_path())==base,"reload retains long clock and blocks spending the second copy")
	w.hp=100;w.item_use_cooldowns.clear()
	w.hud.inventory_item_activated.emit(ref)
	ck(w.hp==6100 and not w.inventory.has(name) and not w.item_instances.has(uid)
		and not w.hud.character_state.get("item_instances",{}).has(uid),"the last elixir removes the physical row from the bag and HUD")

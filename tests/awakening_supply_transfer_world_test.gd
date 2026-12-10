extends SceneTree
## Focused real Main transfer contract; source grants are explicit test inputs.
const QA=preload("res://tests/qa_class_selection.gd")
const S=preload("res://scripts/cards/native_awakening_supply.gd")
const G=preload("res://scripts/loot/patch523_item_inventory.gd")
var world: Node
var checks: int=0
var errors: Array[String]=[]
func check(ok: bool,label: String) -> void:
	checks+=1
	print("SUPPLY_TRANSFER_CHECK ",checks," ",label," ",ok)
	if not ok:errors.append(label);push_error(label)
func state_hash() -> int:return hash(JSON.parse_string(JSON.stringify([world.inventory,world.item_instances,world.warehouse.snapshot()])))
func uid_for(id: int) -> String:
	for uid: String in world.item_instances:
		if S.proof(world,uid,id).get("ok",false):return uid
	return ""
var finished: bool=false
const DEADLINE_SECONDS: float=900.0
func _initialize() -> void:
	call_deferred("run")
	# A script error aborts run() without finish(); end that as a reported
	# failure instead of a hang (the #1531 pack run hit rc=124).
	create_timer(DEADLINE_SECONDS).timeout.connect(func() -> void:
		if finished:return
		errors.append("deadline %.0fs reached before the run finished" % DEADLINE_SECONDS)
		finish())
func run() -> void:
	if OS.get_environment("TWILIGHT_SUPPLY_TRANSFER_ISOLATED")!="1":push_error("Explicit isolated profile required");quit(2);return
	world=load("res://Main.tscn").instantiate();root.add_child(world)
	world.set_process(false);world.field_population.set_process(false);world.save_timer=-100000;world.player.set_physics_process(false)
	for frame: int in range(6):await process_frame
	check(QA.enter_game(world) and not world.map_bootstrap_blocked,"actual Main and pinned map start")
	if world.map_bootstrap_blocked:finish();return
	# 3252 is an original coin wallet (patch523_item_inventory.COIN_WALLETS):
	# its grant credits the wallet key and never makes a physical instance.
	var wallet: String=G.coin_wallet(3252)
	var wallet_before: int=int(world.inventory.get(wallet,0)) if not wallet.is_empty() else 0
	check(G.commit(world,[{"item_class_id":75184,"amount":3,"bless_raw":1,"enchant":0},{"item_class_id":3252,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"focused_transfer_input"}),"actual source supplier creates typed stacks")
	var uid: String=uid_for(75184)
	check(not wallet.is_empty() and int(world.inventory.get(wallet,0))==wallet_before+2 and uid_for(3252).is_empty(),"3252 credits only its original coin wallet, never a physical instance")
	if uid.is_empty() or wallet.is_empty():check(false,"typed inputs present");finish();return
	var book: Dictionary=world.item_instances[uid].record.duplicate(true);var name_value: String=book.name
	var before: int=state_hash();var disk: String=FileAccess.get_sha256(world.save_path())
	world.ui_preferences.item_locks[name_value]=true
	world._warehouse_transfer(name_value,1,"deposit",uid)
	check(state_hash()==before,"global name lock prevents source book deposit")
	world.ui_preferences.item_locks.erase(name_value)
	world.source_save_blocked=true;world._warehouse_transfer(name_value,1,"deposit",uid);world.source_save_blocked=false
	check(state_hash()==before and FileAccess.get_sha256(world.save_path())==disk,"failed warehouse save preserves physical quantity and disk")
	world._warehouse_transfer(name_value,1,"deposit",uid)
	check(world.item_instances[uid].source_awakening_quantity==2 and S.available(world,75184)==2 and world.warehouse.instances.size()==1,"warehouse deposit splits one unit and retains original remainder ID")
	var stored: String=world.warehouse.instances.keys()[0];var physical: Dictionary=world.warehouse.instances[stored].duplicate(true)
	check(stored!=uid and physical.record==book and physical.source_awakening_quantity==1,"warehouse retains original record and provenance under unique split ID")
	world._warehouse_transfer(name_value,1,"withdraw",stored)
	check(world.item_instances.get(stored,{})==physical and world.warehouse.instances.is_empty() and S.available(world,75184)==3,"withdraw restores exact stored identity and usable source quantity")
	before=state_hash();var wallet_held: int=int(world.inventory.get(wallet,0));world._warehouse_transfer(wallet,1,"deposit","")
	var wallet_record: Dictionary=world._find_catalog_item_record(wallet)
	# Pack-only evidence: which original storage flag and catalog record the
	# wallet deposit was decided on (_warehouse_record_deposit_blocked reads
	# only source_m_native_item / inven records, not a wallet's
	# source_wallet_item_class_id).
	print("SUPPLY_TRANSFER_WALLET_DEPOSIT ",JSON.stringify({"wallet":wallet,"held_before":wallet_held,"held_after":int(world.inventory.get(wallet,0)),"warehouse_stack":int(world.warehouse.stacks.get(wallet,0)),"original_3252_IsStorable":S.ORIGINAL.row("ItemClass",3252).get("IsStorable"),"record_source":str(wallet_record.get("source","")),"record_sourceId":str(wallet_record.get("sourceId","")),"record_wallet_item_class_id":wallet_record.get("source_wallet_item_class_id"),"record_storable":wallet_record.get("storable"),"deposit_blocked_by_record":world._warehouse_record_deposit_blocked(wallet_record)}))
	check(state_hash()==before,"source non-storable coin wallet cannot become an anonymous warehouse stack")
	check(world._drop_inventory_reference(name_value+"@@@"+uid,world.player.global_position),"actual floor transfer splits one source book")
	check(world.item_instances[uid].source_awakening_quantity==1 and S.available(world,75184)==2,"floor split preserves original stack remainder")
	await create_timer(1.0).timeout
	var collected: bool=false
	for view: Button in world.ground_loot.views.values():
		if world.ground_loot.valid_view(view):collected=world._collect_ground_drop(view);break
	check(collected and S.available(world,75184)==3,"actual pickup restores physical source provenance without increasing total")
	check(world._save_game(true)==OK,"transferred source stacks save through actual writer")
	var previous: int=state_hash();world._load_game(true)
	# 3252 is a coin wallet (checked above): S.available() counts only physical
	# provenance stacks, so the wallet's usability is its exact balance (the
	# two granted coins; the refused wallet deposit above moved none) with
	# still no physical 3252 instance.
	var reload_state: Dictionary={"state_hash_same":state_hash()==previous,"available_75184":S.available(world,75184),"wallet_balance":int(world.inventory.get(wallet,0)),"wallet_expected":wallet_before+2,"physical_3252":not uid_for(3252).is_empty()}
	print("SUPPLY_TRANSFER_RELOAD ",JSON.stringify(reload_state))
	check(reload_state.state_hash_same and reload_state.available_75184==3 and reload_state.wallet_balance==wallet_before+2 and not reload_state.physical_3252,"actual reload preserves physical IDs, quantities and source usability")
	var unlock_stage: Dictionary=G.stage(world,[{"item_class_id":365748,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"focused_scroll_input"})
	var unlock_row: Dictionary=world._catalog_item_from_source_id("m523:item:365748")
	# Pack-only evidence: the supplier needs the catalog row m523:item:365748 to
	# be S.exact(); native_relic_unlock_item.install registers its own record
	# for that ID first at boot (world._load_data), which neither the native
	# projection nor install_current_definitions replaces.
	print("SUPPLY_TRANSFER_UNLOCK_STAGE ",JSON.stringify({"stage_ok":unlock_stage.get("ok",false),"stage_error":str(unlock_stage.get("error","")),"supply_record":not S.record(365748).is_empty(),"catalog_row":not unlock_row.is_empty(),"catalog_row_exact":S.exact(unlock_row,365748),"catalog_row_supply":unlock_row.get("source_current523_awakening_supply"),"catalog_row_native":unlock_row.get("source_m_native_item"),"catalog_row_archive":unlock_row.has("source_definition_archive"),"catalog_row_same_source_item":unlock_row.get("source_item")==S.record(365748).get("source_item"),"catalog_row_desc":str(unlock_row.get("desc",""))}))
	check(G.commit(world,[{"item_class_id":365748,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"focused_scroll_input"}),"native unlock supplied for quickslot contract")
	var unlock_uid: String=uid_for(365748)
	# A failed supply must end as a reported failure, never a script error
	# that leaves the run without quit() (the pack run then timed out).
	if unlock_uid.is_empty() or not world.item_instances.has(unlock_uid):check(false,"native unlock physical stack present");finish();return
	world.consumable_service.try_use(str(world.item_instances[unlock_uid].name),unlock_uid)
	var chosen: String="source:m508:98:20548"
	world.card_draw_fusion.owned["성물"][chosen]=true
	check(world.option_awakening.select_relic_subslot(chosen).ok and not world.option_awakening.relic_subslot_view().active,"new unlock and selection without a proven scroll grant no effects")
	var scroll_stage: Dictionary=G.stage(world,[{"item_class_id":365758,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"focused_scroll_input"})
	var scroll_row: Dictionary=world._catalog_item_from_source_id("m523:item:365758")
	var scroll_self: Dictionary=S.self_made_record(365758)
	# Pack-only evidence: the supplier needs the catalog row m523:item:365758
	# to be S.exact(); native_relic_reward_box.install registers its own
	# record(365758) first at boot, which install_current_definitions replaces
	# only through S.self_made_source_diff (printed here as the field diff).
	print("SUPPLY_TRANSFER_SCROLL_STAGE ",JSON.stringify({"stage_ok":scroll_stage.get("ok",false),"stage_error":str(scroll_stage.get("error","")),"supply_record":not S.record(365758).is_empty(),"catalog_row":not scroll_row.is_empty(),"catalog_row_exact":S.exact(scroll_row,365758),"catalog_row_supply":scroll_row.get("source_current523_awakening_supply"),"catalog_row_native":scroll_row.get("source_m_native_item"),"catalog_row_archive":scroll_row.has("source_definition_archive"),"catalog_row_same_source_item":scroll_row.get("source_item")==S.record(365758).get("source_item"),"catalog_row_desc":str(scroll_row.get("desc","")),"preserved_self_made":world.catalog_db.get("_preserved_awakening_supply_definitions",{}).has("m523:item:365758"),"self_record":not scroll_self.is_empty(),"self_made_diff_vs_preserved":S.self_made_source_diff(world.catalog_db.get("_preserved_awakening_supply_definitions",{}).get("m523:item:365758",scroll_row),scroll_self,S.record(365758),365758).diff,"summon_spec":not S.RELIC_REWARD_BOX.record(365758).is_empty() and not preload("res://scripts/cards/native_secondary_summon_scroll.gd").spec(365758).is_empty()}))
	check(G.commit(world,[{"item_class_id":365758,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"focused_scroll_input"}),"native unlimited scroll supplied")
	var scroll_uid: String=uid_for(365758)
	if scroll_uid.is_empty() or not world.item_instances.has(scroll_uid):check(false,"native unlimited scroll physical stack present");finish();return
	var scroll_name: String=world.item_instances[scroll_uid].name
	check(world._quickslot_registration_error("item",scroll_name).is_empty(),"existing quickslot registration accepts exact proven scroll")
	world._use_quickslot_item(scroll_name)
	check(world.option_awakening.relic_subslot_view().active and S.available(world,365758)==1,"existing manual quickslot activates source slot11 and retains scroll")
	world.quickslots[0]={"kind":"item","id":scroll_name,"auto":true}
	check(world._quickslot_auto_allowed(world.quickslots[0]),"existing quickslot auto setting is available")
	# The manual quickslot use above set world._manual_item_use_frame to this
	# frame, and _run_auto_item_quickslots refuses every poll while
	# _manual_item_input_pending() (a touch gesture still finishing). Without
	# a frame between them the three automatic polls below never reached the
	# scroll: 21 and 22 passed without an attempt and 23 could not refresh.
	await process_frame
	var timer_key: String=world.option_awakening.RELIC_SUMMON_TIME
	world.option_awakening.progress[timer_key].expires_utc=int(Time.get_unix_time_from_system())+20
	var deadline: int=world.option_awakening.progress[timer_key].expires_utc
	world.auto_item_clock=0;world._run_auto_item_quickslots(.2)
	check(world.option_awakening.progress[timer_key].expires_utc==deadline,"automatic use waits outside source5000ms overlap")
	world.option_awakening.progress[timer_key].expires_utc=int(Time.get_unix_time_from_system())+4
	deadline=world.option_awakening.progress[timer_key].expires_utc
	world.source_save_blocked=true;world.auto_item_clock=0;world._run_auto_item_quickslots(.2);world.source_save_blocked=false
	check(world.option_awakening.progress[timer_key].expires_utc==deadline and S.available(world,365758)==1,"automatic refresh save failure preserves timer and unlimited scroll")
	# Pack-only evidence for the refresh below: original spec(365758) values,
	# the exact auto gates and the refresh outcome.
	var refresh_spec: Dictionary=preload("res://scripts/cards/native_secondary_summon_scroll.gd").spec(365758)
	var refresh_before: Dictionary={"now":Time.get_unix_time_from_system(),"expires_before":world.option_awakening.progress[timer_key].get("expires_utc"),"spec":refresh_spec,"auto_item_clock":world.auto_item_clock,"quickslot":world.quickslots[0],"quickslot_reference":world._quickslot_item_reference(world.quickslots[0]),"manual_input_pending":world._manual_item_input_pending(),"awakening_busy":world._option_awakening_busy(),"source_save_blocked":world.source_save_blocked,"runtime_save_blocked":world.option_awakening.save_blocked,"item_cooldown":world.item_use_cooldowns.get(scroll_name,0),"auto_ready":world.option_awakening.source_scroll_auto_ready(scroll_name,365758,world._parse_enhancement_target(world._quickslot_item_reference(world.quickslots[0])).id),"available_before":S.available(world,365758),"revision_before":world.option_awakening.progress.revision}
	world.auto_item_clock=0;var refresh_returned: bool=world._run_auto_item_quickslots(.2)
	refresh_before.merge({"returned":refresh_returned,"expires_after":world.option_awakening.progress[timer_key].get("expires_utc"),"available_after":S.available(world,365758),"revision_after":world.option_awakening.progress.revision,"timer_after":world.option_awakening.progress[timer_key]})
	print("SUPPLY_TRANSFER_RELIC_REFRESH ",JSON.stringify(refresh_before))
	check(int(world.option_awakening.progress[timer_key].expires_utc)>int(Time.get_unix_time_from_system())+1790 and S.available(world,365758)==1,"automatic refresh applies source1800seconds at source5second threshold without debit")
	world.ui_preferences.item_locks[scroll_name]=true
	check(not world.option_awakening.source_scroll_supported(scroll_name),"global scroll lock prevents manual and automatic source support")
	world.ui_preferences.item_locks.erase(scroll_name)
	check(world._save_game(true)==OK,"refreshed timer and quickslot save together")
	deadline=world.option_awakening.progress[timer_key].expires_utc;world._load_game(true)
	check(int(world.option_awakening.progress[timer_key].expires_utc)==deadline and world.quickslots[0].get("auto",false) and S.available(world,365758)==1,"actual reconnect retains refreshed timer, auto choice and exact scroll")
	finish()
func finish() -> void:
	if finished:return
	finished=true
	print("AWAKENING_SUPPLY_TRANSFER_WORLD ",JSON.stringify({"checks":checks,"errors":errors,"scope":"ACTUAL_MAIN_PHYSICAL_TRANSFER; FIXTURE_SUPPLIER_INPUT"}))
	if is_instance_valid(world):world.queue_free();await process_frame
	quit(0 if errors.is_empty() else 1)

extends SceneTree
## Coordinator 2026-12-08: the 마법인형 제작 코인 (#3252) now lives only in its
## wallet (pickup and load both fold it there). The general craft window lists
## the original permanent recipe patch523:258482 (ItemCraftView: 기타 >
## 변신/마법인형/성물 카드 > 마법인형 카드, 3252 ×3,000,000 -> [마법인형 카드]
## 네메시스 ×1, AlwaysSuccess). If that craft counted only bag stacks, the
## always-shown original craft would be blocked. Original 523 pack, actual Main:
## 3,000,000 coins in the wallet -> quote ok -> craft -> one 네메시스 under its
## 523 key "[마법인형 카드] 네메시스 · 원본#370562" (user decision 2026-12-08,
## no item under two keys: exact523_grant_key.craft_output), wallet 0; one coin short is refused and changes nothing. The two other recipes whose
## result is 네메시스 (201762, 201982) are quoted and reported.
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const RECIPE: String="patch523:258482"
const COIN: int=3252
const NEED: int=3000000
const RESULT_ID: int=370562
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("NEMESIS_GENERAL_CRAFT_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("NEMESIS_GENERAL_CRAFT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func nemesis_count(w: Node) -> int:
	var total: int=0
	for key: Variant in w.inventory:
		if str(key).begins_with("[마법인형 카드] 네메시스"):total+=int(w.inventory[key])
	# A receipted stack's physical entry is the receipt of that bag count, not
	# another card: physical entries count only where no bag key holds them.
	for uid: Variant in w.item_instances:
		var entry: Variant=w.item_instances[uid]
		if entry is Dictionary and str(entry.get("name","")).begins_with("[마법인형 카드] 네메시스") and not w.inventory.has(str(entry.get("name",""))):total+=1
	return total

func _run() -> void:
	if SOURCE.not_installed():
		print("NEMESIS_GENERAL_CRAFT SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"):
		finish();return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled=false
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	var wallet: String=INVENTORY.coin_wallet(COIN)
	if not ck(not wallet.is_empty(),"#3252 has a wallet"):
		finish();return
	evidence["wallet"]=wallet
	var recipe: Dictionary=w.crafting.recipes.get(RECIPE,{})
	ck(str(recipe.get("result",{}).get("item","")).begins_with("[마법인형 카드] 네메시스"),"the general craft lists %s -> 네메시스" % RECIPE)
	var others: Dictionary={}
	for key: Variant in w.crafting.recipes:
		var row: Dictionary=w.crafting.recipes[key]
		if str(row.get("result",{}).get("item","")).begins_with("[마법인형 카드] 네메시스"):
			var inputs: Array=[]
			for material: Variant in row.get("materials",[]):
				if material is Dictionary:inputs.append([str(material.get("item","")),str(material.get("source_id","")),int(material.get("quantity",0))])
			others[str(key)]=inputs
	evidence["nemesis_recipes"]=others
	# A clean bag: the wallet holds one coin short first.
	w.inventory={}; w.item_instances={}
	w.inventory[wallet]=NEED-1
	if not ck(w._save_game(true)==OK,"clean bag save"):
		finish();return
	var short: Dictionary=w._craft_quote(RECIPE,1)
	evidence["short_quote"]=[short.get("ok"),short.get("reason","")]
	ck(not short.get("ok",false),"one coin short is refused: "+str(short.get("reason","")))
	w._patch523_craft_requested(RECIPE,1)
	ck(int(w.inventory.get(wallet,0))==NEED-1 and nemesis_count(w)==0,"a refused craft changes nothing")
	# Exactly enough in the wallet.
	w.inventory[wallet]=NEED
	ck(w._save_game(true)==OK,"wallet save")
	var quote: Dictionary=w._craft_quote(RECIPE,1)
	evidence["quote"]=[quote.get("ok"),quote.get("reason",""),quote.get("material_choices",{})]
	ck(quote.get("ok",false),"3,000,000 coins in the wallet quote the craft: "+str(quote.get("reason","")))
	w._patch523_craft_requested(RECIPE,1)
	for i: int in 3: await process_frame
	evidence["after"]={"wallet":int(w.inventory.get(wallet,0)),"nemesis":nemesis_count(w),"keys":w.inventory.keys()}
	ck(nemesis_count(w)==1,"the craft made one 네메시스: "+str(evidence.after))
	# User decision 2026-12-08 (no item under two keys): the result is the 523
	# item #370562 under its supplier key, never the bare catalog name.
	var ticket: String=str(preload("res://scripts/cards/native_awakening_supply.gd").record(RESULT_ID).get("name",""))
	evidence["ticket_key"]=ticket
	ck(ticket=="[마법인형 카드] 네메시스 · 원본#%d" % RESULT_ID and int(w.inventory.get(ticket,0))==1 and not w.inventory.has("[마법인형 카드] 네메시스"),"the 네메시스 lands on its 523 key %s: %s" % [ticket,str(evidence.after)])
	ck(int(w.inventory.get(wallet,0))==0,"the craft took the coins from the wallet: "+str(evidence.after))
	ck(w.patch523_owner_state_problem.is_empty(),"bag ownership validates: "+str(w.patch523_owner_state_problem))
	w.queue_free()
	await process_frame
	finish()

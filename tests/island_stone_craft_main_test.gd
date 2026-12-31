extends "res://tests/craft_collection_register_main_test.gd"
## 사용자 결정 2026-12-31: the two 과거의 말하는 섬 소환석 can be made and used. Their
## craft was refused because the row it names is marked 미사용 in the original.
## Actual Main by touch, at the original odds (10%): a failed craft pays the
## materials and gives nothing, a successful one gives the stone in use, it is
## kept over save and load, and the item's own use rule takes it (refused and
## kept outside its area; rules523_consum_main_test calls the bosses).
const POWER: int=290232
## [recipe, stone, 마력의 기운 per craft]
const STONES: Array=[["patch523:215921",290082,10],["patch523:215931",290092,20]]
const CHANCE: int=100000

func result_marker() -> String:return "ISLAND_STONE_CRAFT_MAIN_RESULT"
func pack_part() -> String:return "과거의 말하는 섬 소환석 crafts on actual Main"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	if not ck(grant(POWER,60,"마력의 기운"),"the material is held"):return
	var left: int=60
	for stone: Array in STONES:
		var recipe: Dictionary=w.patch523_equipment.recipes.get(stone[0],{})
		if not ck(str(recipe.get("result",{}).get("source_id",""))==str(stone[1]) and int(recipe.outcomes[0].probability)==CHANCE and int(recipe.outcomes[1].probability)==1000000-CHANCE,"%s gives #%d at the original odds" % [stone[0],stone[1]]):continue
		for success: bool in [false,true]:
			if not await _craft_stone(stone[0],success):return
			left-=int(stone[2])
			ck(_held(POWER)==left and _held(stone[1])==int(success),"#%d: success %s pays %d and gives %d (%s)" % [stone[1],success,stone[2],_held(stone[1]),str(h.message_label.text)])
		ck(w._save_game(true)==OK,"#%d is saved" % stone[1])
		w._load_game(true);await frames()
		var uid: String=_uid_of(stone[1])
		if not ck(uid!="" and _held(stone[1])==1 and not STACK.proof(w,uid).is_empty(),"#%d is owned after load" % stone[1]):continue
		w.item_use_cooldowns={}
		await w._activate_travel_item(str(w.item_instances[uid].name)+"@@@"+uid);await frames()
		ck(_held(stone[1])==1 and str(h.message_label.text).contains("사용할 수 없는 지역입니다"),"#%d is a usable stone, kept outside its area: %s" % [stone[1],str(h.message_label.text)])

func _held(id: int) -> int:
	var uid: String=_uid_of(id)
	return int(w.inventory.get(str(w.item_instances[uid].name),0)) if uid!="" else 0

## One press of 제작 whose roll is known beforehand.
func _craft_stone(recipe_id: String, success: bool) -> bool:
	h._close_workspace();await CALM.wait(self)
	h._navigate("crafting");await frames()
	controller._production_window.select_recipe(recipe_id);await frames()
	if not await tap(_pressing("_craft_requested"),"제작 of %s" % recipe_id):return false
	var probe:=RandomNumberGenerator.new()
	for seed_value: int in range(1,1000):
		probe.seed=seed_value
		if (probe.randi_range(0,999999)<CHANCE)==success:w.rng.seed=seed_value;break
	for _page: int in 3:
		var accept: Control=_pressing("_accept")
		if accept!=null and not await tap(accept,"the craft confirmation"):return false
	await frames()
	h._close_workspace();await CALM.wait(self)
	return true

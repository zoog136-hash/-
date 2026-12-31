extends RefCounted
## The original 523 실패 마일리지 of the 엘릭서 제조 page: every craft of an
## ElixirCraft recipe that gives nothing counts one, and 10 of them
## (ConstantData 53224) are exchanged for one 하프 엘릭서 (53214).
## UIStaticTextData HELPBOX_ELIXIR page 4: "실패 마일리지 10회 누적 시 하프
## 엘릭서를 획득할 수 있습니다." - it accumulates, a success does not clear it.
## The original moves it between servers beside 문양 and 수호성, not with the
## character: the count belongs to the account (account_store SHARED).
## No original row says what is left after a reward: 10 are taken, the rest
## stays, as the card fusion points of this game (card_draw_fusion.gd).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const SAVE_KEY := "elixir_craft_fails523"
const NEED_ID: int = 53224
const REWARD_ID: int = 53214
const MAX_COUNT: int = 2147483647
## The original sentence of the page's help.
const RULE := "실패 마일리지 10회 누적 시 하프 엘릭서를 획득할 수 있습니다."

static func _constant(id: int) -> int:
	return 0 if SOURCE.not_installed() else int(SOURCE.row("ConstantData",id).get("Value",0))

## Failures one reward costs, 0 without the original tables.
static func need() -> int:
	return _constant(NEED_ID)

static func loaded(value: Variant) -> int:
	return clampi(int(value),0,MAX_COUNT) if typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) else 0

static func counts(recipe: Dictionary) -> bool:
	if not recipe.has("outcomes") or SOURCE.not_installed(): return false
	return SOURCE.rows("ElixirCraft").any(func(row: Dictionary) -> bool: return int(row.get("ItemCraftID",0)) == int(recipe.get("source_craft_id",-1)))

## The count after a staged craft.
static func after(world: Object, recipe: Dictionary, transaction: Dictionary) -> int:
	var output: Variant = transaction.get("selected_output")
	var failed: bool = output is Dictionary and output.get("empty_result",false) and counts(recipe)
	return mini(int(world.elixir_craft_fails)+1,MAX_COUNT) if failed else int(world.elixir_craft_fails)

static func ready(world: Object) -> bool:
	return need() > 0 and int(world.elixir_craft_fails) >= need()

## The reward and the spent count are one save: a refused save keeps both.
static func claim(world: Object) -> Dictionary:
	if not ready(world): return {"ok":false,"error":RULE}
	if world.death_recovery.blocked() or world.hp <= 0 or world._option_awakening_busy(): return {"ok":false,"error":"현재 상태에서는 보상을 받을 수 없습니다"}
	var issued: Dictionary = SUPPLY.stage(world,[{"item_class_id":_constant(REWARD_ID),"amount":1,"bless_raw":1,"enchant":0}],{"kind":"source523_elixir_craft_fails"})
	if not issued.get("ok",false): return {"ok":false,"error":str(issued.get("error","보상 지급 준비 실패"))+" · 실패 횟수 보존"}
	var left: int = int(world.elixir_craft_fails)-need()
	var staged: Dictionary = issued.overrides.duplicate()
	staged[SAVE_KEY] = left
	if world._save_game(true,staged) != OK: return {"ok":false,"error":"보상 저장 실패 · 실패 횟수 보존"}
	world.elixir_craft_fails = left
	world.inventory = issued.overrides.inventory
	world.item_instances = issued.overrides.item_instances
	SUPPLY.note_committed_acquisitions(world,issued.acquired_classes)
	world.hud.refresh_inventory(world.inventory)
	world.publish_bag_change_hud("elixir_craft_fails523.claim")
	return {"ok":true,"item_class_id":_constant(REWARD_ID),"left":left}

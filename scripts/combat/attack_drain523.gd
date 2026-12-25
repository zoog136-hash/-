extends RefCounted
## HP drained by the player's hit (user decision 2026-12-25): the drained HP is
## part of the hit and is paid only after the monster really lost HP. A hit it
## stopped (카운터 배리어, a reduction above the damage) gives none. MP is taken
## from the monster on its own and stays as it was.
## Original AttackDrainHP / AttackDrainMP (BonusType 432, 442) are flat amounts
## per hit; the item text is "공격 성공 시 HP 흡수".

## The worn items' own AttackDrain rows on a normal hit: pays the MP now and
## returns the HP this hit may drain beside the `reserved_hp` already counted.
## It replaces patch523_passive_items.drain(), which pays the HP before the hit
## and cannot be edited alone (that file is part of a startup bake's key).
static func passive(world: Node, target: Node, reserved_hp: int) -> int:
	var effects: Dictionary = world.equipment_effects.get("source_item_passives",{})
	var hp_amount: int = maxi(0,int(effects.get("AttackDrainHP",0)))
	var mp_amount: int = maxi(0,int(effects.get("AttackDrainMP",0)))
	if hp_amount == 0 and mp_amount == 0: return 0
	var chance: float = clampf(float(world.ui_preferences.get("patch523_item_drain_chance_percent",100.0)),0.0,100.0)/100.0
	if chance <= 0.0 or (chance < 1.0 and world.rng.randf() >= chance): return 0
	var mp: int = mini(mp_amount,mini(maxi(0,target.mp),maxi(0,world._effective_max_mp()-world.mp)))
	if mp > 0:
		world.mp += mp
		target.mp -= mp
		world.hud.append_log("MP 흡수 · %s MP -%d / 내 MP +%d" % [target.monster_name,mp,mp])
		world._refresh_combat_hud()
	var drained: int = mini(hp_amount,maxi(0,target.hp-reserved_hp))
	if drained > 0 or mp > 0: world._request_deferred_save()
	return drained

## Pays the drained HP after a hit that landed.
static func pay(world: Node, target: Node, amount: int) -> void:
	if amount <= 0 or world.hp <= 0: return
	var before: int = world.hp
	world.hp = mini(world._effective_max_hp(),world.hp+amount)
	world.hud.append_log("HP 흡수 · %s HP -%d / 내 HP +%d" % [target.monster_name,amount,world.hp-before])

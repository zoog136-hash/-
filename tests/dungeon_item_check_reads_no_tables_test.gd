extends SceneTree
## The first gear change of a session took 0.7 s on the phone (523.2576): every
## used item is first asked whether it is the dungeon's holy water (231162), and
## that read all stage tables. Only a name that can be the holy water's reads
## them; the answers stay the same. Runs without the original pack.
const SERVICE = preload("res://scripts/dungeons/dungeon_play_service.gd")
const WATER: int = 231162

class Rules extends RefCounted:
	var reads: int = 0
	var orim_item_effects: Dictionary = {}
	var data: Dictionary:
		get:
			reads += 1
			return {"orim": [{"normal_rewards": [{"row": {"RewardClassID": WATER}, "item": {"name": "시험 성수"}}], "lucky_rewards": []}]}

class Hud extends RefCounted:
	var messages: Array[String] = []
	func show_message(text: String) -> void: messages.append(text)

class World extends Node:
	var hud := Hud.new()
	var item_instances: Dictionary = {}
	func _item_locked(_name: String, _id: String) -> bool: return false

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DUNGEON_ITEM_CHECK_FAIL: ", label)

func _initialize() -> void:
	var service: Variant = SERVICE.new()
	var rules := Rules.new()
	var world := World.new()
	service.rules = rules
	service.world = world
	world.item_instances = {
		"1": {"name": "기사단의 반지 · 원본#308", "record": {"name": "기사단의 반지 · 원본#308"}},
		"2": {"name": "TWILIGHT · 시험 성수", "record": {"source": "다른 출처"}},
		"3": {"name": "TWILIGHT · 충전석", "record": {"source": "twilight_dungeon_adaptation", "declared_source_item": 5}},
		"4": {"name": "TWILIGHT · 시험 성수", "record": {"source": "twilight_dungeon_adaptation", "declared_source_item": WATER}},
	}
	check(not service.try_use_item("기사단의 반지 · 원본#308", "1"), "a ring is not the holy water")
	check(not service.try_use_item("기사단의 반지 · 원본#308", ""), "nor is its name alone")
	check(rules.reads == 0, "and no stage table was read for it: %d" % rules.reads)
	check(not service.try_use_item("TWILIGHT · 충전석", "3"), "another dungeon item is not the holy water")
	check(rules.reads > 0, "its name is compared with the original one")
	check(world.hud.messages.is_empty(), "nothing is said about them: %s" % str(world.hud.messages))
	check(service.try_use_item("TWILIGHT · 시험 성수", "2") and world.hud.messages.size() == 1 and "성수 개체" in world.hud.messages[0], "another item under the holy water's name is refused as before")
	check(service.try_use_item("TWILIGHT · 시험 성수", "4") and world.hud.messages.size() == 2 and "선택한" not in world.hud.messages[1], "the holy water itself goes on to its own rules: %s" % str(world.hud.messages))
	world.free()
	print("DUNGEON_ITEM_CHECK_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

extends RefCounted
## What AUTO hunting earned and used, in one-minute slots of play time: the last
## `window` slots are the sample of the offline reward (offline_reward523.gd).
## Every add is a plain sum at the point that pays or takes the thing; nothing
## is looked through again and nothing is saved here. Bosses, quests, boxes,
## mail, shops and crafting never come here.
const SLOT_SECONDS: float = 60.0
## exp / gold: as paid. ord, abs, coin: the same without the blessing's rate
## (HUNT_EXPERIENCE.gained: base * ordinary, base * absolute; adena at rate 1).
## open: the kills that had the blessing for every drop.
const SUMS: Array[String] = ["played", "hunted", "exp", "ord", "abs", "gold", "coin", "blessing", "kills", "open"]
const COUNTS: Array[String] = ["items", "hp", "ammo", "used", "npc"]

var window: int = 10
## Whether this second belongs to AUTO hunting; only then is anything added.
var hunting: bool = false
## Oldest first; the last one is still filling.
var slots: Array[Dictionary] = []
## NpcClass ID -> the drop identity of its last kill (the rare drops' own rates).
var identities: Dictionary = {}

static func empty() -> Dictionary:
	var slot: Dictionary = {}
	for key: String in SUMS: slot[key] = 0.0
	for key: String in COUNTS: slot[key] = {}
	return slot

func pass_time(seconds: float, now_hunting: bool) -> void:
	hunting = now_hunting
	if slots.is_empty() or float(slots[-1].played) >= SLOT_SECONDS:
		slots.append(empty())
		while slots.size() > window: slots.pop_front()
	add("played", seconds)
	if hunting: add("hunted", seconds)

func add(key: String, amount: float) -> void:
	if slots.is_empty(): slots.append(empty())
	slots[-1][key] += amount

func count(kind: String, name: String, amount: int) -> void:
	if not hunting or amount <= 0: return
	if slots.is_empty(): slots.append(empty())
	slots[-1][kind][name] = int(slots[-1][kind].get(name, 0)) + amount

func clear() -> void:
	slots.clear()
	identities.clear()

## The whole window in one slot.
func sample() -> Dictionary:
	var sum: Dictionary = empty()
	for slot: Dictionary in slots:
		for key: String in SUMS: sum[key] += float(slot[key])
		for key: String in COUNTS:
			for name: String in slot[key]: sum[key][name] = int(sum[key].get(name, 0)) + int(slot[key][name])
	return sum

func export_state() -> Dictionary:
	return {"slots":slots.duplicate(true), "identities":identities.duplicate(true)}

func import_state(value: Variant) -> void:
	clear()
	hunting = false
	if not value is Dictionary: return
	for saved: Variant in value.get("slots", []) if value.get("slots") is Array else []:
		if not saved is Dictionary: continue
		var slot: Dictionary = empty()
		for key: String in SUMS:
			var number: Variant = saved.get(key, 0)
			if (number is float or number is int) and is_finite(float(number)): slot[key] = maxf(0.0, float(number))
		for key: String in COUNTS:
			if not saved.get(key) is Dictionary: continue
			for name: Variant in saved[key]:
				var number: Variant = saved[key][name]
				if (number is float or number is int) and float(number) > 0.0 and is_finite(float(number)): slot[key][str(name)] = int(number)
		slots.append(slot)
	while slots.size() > window: slots.pop_front()
	if value.get("identities") is Dictionary:
		for npc: Variant in value.identities:
			if value.identities[npc] is Dictionary: identities[str(npc)] = value.identities[npc].duplicate(true)

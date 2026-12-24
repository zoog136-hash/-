extends SceneTree
## Which kinds of an original spawn pack stand in a Land
## (current523_source_spawns.share_out). The first kind used to follow the
## relation ID, which steps by 10, so some kinds of a list never appeared.
## 1) Unit part (always). 2) With --source523-pack: production projections of
## Lands that missed kinds, the same twice, with the actor count they had.
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const POLICY = preload("res://scripts/monsters/patch523_spawn_policy.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
## Land -> [actors in all, kinds that were missing]. 48482 had 266 until its
## five 나그바스 guardians (타임어택) came to stand there always (240e6359).
const LANDS: Dictionary = {48962: [38, [90774, 90784, 90794, 90804, 105543, 105563]], 48482: [271, [76972, 76982]], 283: [17, [526, 40194]], 811: [13, [285]], 20: [33, [459]]}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class Host extends RefCounted:
	var data: Dictionary = {}
	var source_bounds := Rect2i()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SPAWN_KIND_SHARE_FAIL: ", label)
	return ok

func _initialize() -> void:
	share()
	var base: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="): base = arg.trim_prefix("--source523-pack=")
	if "--kind-share" in OS.get_cmdline_user_args(): check(not base.is_empty(), "the original pack is required")
	if not base.is_empty(): lands(base)
	print("SPAWN_KIND_SHARE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, not base.is_empty(), "production spawn projections")))
	quit(0 if failures.is_empty() else 1)

static func views(npcs: Array, first: int) -> Array:
	return range(npcs.size()).map(func(index: int) -> Dictionary: return {"ID": first + index * 10, "NpcClassID": npcs[index], "NpcLevel": 80})

func share() -> void:
	# Six places of two actors, one pack each, with the same four kinds.
	var total: Dictionary = {}
	var placed: Dictionary = {}
	for relation: int in 6:
		var counts: Dictionary = {}
		var normal: Array = views([1, 2, 3, 4], 1000 + relation * 100)
		SPAWNS.share_out(normal, 2, 4, placed, counts)
		check(counts.size() == 2 and counts.values() == [1, 1], "a place of two shows two kinds: %s" % [counts])
		for view: Dictionary in normal: total[view.NpcClassID] = int(total.get(view.NpcClassID, 0)) + int(counts.get(int(view.ID), 0))
	check(total == {1: 3, 2: 3, 3: 3, 4: 3}, "four kinds share twelve places evenly: %s" % [total])
	# A kind the pack names in two rows gets two shares.
	var twice: Dictionary = {}
	var shares: Dictionary = {}
	for relation: int in 6:
		var counts: Dictionary = {}
		var normal: Array = views([1, 2, 2], 5000 + relation * 100)
		SPAWNS.share_out(normal, 2, 4, shares, counts)
		for view: Dictionary in normal: twice[view.NpcClassID] = int(twice.get(view.NpcClassID, 0)) + int(counts.get(int(view.ID), 0))
	check(twice == {1: 4, 2: 8}, "two rows are two shares: %s" % [twice])
	# The cap per kind and place, and a boss already counted there.
	var capped: Dictionary = {7: 1}
	SPAWNS.share_out(views([1, 2], 10), 8, 4, {}, capped)
	check(capped == {7: 1, 10: 4, 20: 4}, "at most four of a kind in a place, others untouched: %s" % [capped])
	var none: Dictionary = {}
	SPAWNS.share_out([], 0, 4, {}, none)
	check(none.is_empty(), "a place with bosses only")
	# One actor, two kinds: the one that has no other place in the Land stands.
	var only: Dictionary = {}
	SPAWNS.share_out(views([1, 2], 10), 1, 4, {"places": {1: 5, 2: 1}}, only)
	check(only == {20: 1}, "the kind without another place comes first: %s" % [only])

func lands(base: String) -> void:
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	if not check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base))).ok, "the pack is read"): return
	var settings: Dictionary = POLICY.settings()
	var aden: RefCounted = LINKS.shared_land(str(settings.root), 4, "Aden/", str(settings.sha))
	if not check(aden != null, "the world links are read"): return
	var index: Dictionary = aden.manifest.lands
	for id: int in LANDS:
		var links: RefCounted = LINKS.shared_land(str(settings.root), id, str(index[str(id)].asset_path), str(settings.sha))
		var first := Host.new()
		var again := Host.new()
		var summary: Dictionary = SPAWNS.apply(first, links)
		SPAWNS.apply(again, links)
		check(first.data == again.data, "Land %d is the same on every visit" % id)
		var shown: Dictionary = {}
		for region: Dictionary in first.data.monster_spawn: shown[int(str(region.source_m_key).split(":")[2])] = true
		check(LANDS[id][1].all(func(npc: int) -> bool: return shown.has(npc)), "Land %d shows the kinds it missed: %s" % [id, LANDS[id][1].filter(func(npc: int) -> bool: return not shown.has(npc))])
		check(int(LANDS[id][0]) == int(summary.slots), "Land %d keeps its %d actors: %d" % [id, LANDS[id][0], summary.slots])
		evidence[str(id)] = [summary.slots, shown.size()]

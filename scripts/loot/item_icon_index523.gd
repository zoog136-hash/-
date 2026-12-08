extends RefCounted
## Data half of the source item icon identity: the ItemClass -> IconID index
## and binding it onto catalog records. No renderer, pixels or scene player:
## the item catalog (a bake producer input) depends on this file only, and the
## UI half (scripts/ui/source_item_icon_identity.gd) reads the same document.

static var index: Dictionary = {}
## The icon parts of the pack document last configured (not the whole
## document, which must not stay alive), and a counter the UI half compares
## to know whether its pixel/scene bindings still match them.
static var document: Dictionary = {}
static var generation: int = 0

static func configure(source: Dictionary) -> void:
	document = {}
	for key: String in ["source_icon_index", "source_icon_pixels", "source_icon_scenes"]:
		if source.has(key): document[key] = source[key]
	generation += 1
	# Replace even with an old/absent index so switching packs cannot leave
	# another version's identity attached to a saved physical item.
	var value: Variant = source.get("source_icon_index", {})
	index = value.duplicate(true) if value is Dictionary and value.get("schema") == "patch523-item-icon-index-v1" else {}

static func bind(record: Dictionary, source: Dictionary) -> void:
	# Compact private packs deduplicate Icon/AssetView rows. Reattach only to
	# the already validated ItemClass; save IDs, options and aliases stay intact.
	var icon_index: Dictionary = source.get("source_icon_index", {})
	if icon_index.get("schema") != "patch523-item-icon-index-v1": return
	var item_id: int = int(record.get("source_item_class_id", -1))
	var icons: Dictionary = icon_index.get("items", {})
	if not icons.has(str(item_id)): return
	var icon_id: int = int(icons[str(item_id)])
	var asset: Dictionary = icon_index.get("icons", {}).get(str(icon_id), {})
	if asset.is_empty(): return
	var identity: Dictionary = asset.duplicate(true)
	identity.merge({"schema":"patch523-item-icon-identity-v1", "source_snapshot":"patch523",
		"item_class_id":item_id, "icon_id":icon_id, "pixel_verification":"not_performed"},true)
	record["source_icon_identity"] = identity

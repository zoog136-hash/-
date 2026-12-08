extends RefCounted
## The texture cache of an original UI pack (source_pack.gd): its resident
## decoded-payload estimate, and a trim of its strong references (oldest
## first) down to `target_bytes`. Textures still shown elsewhere stay valid
## and a later lookup re-admits them (weak hit).
##
## Kept outside source_pack.gd on purpose: the boot loading screen's cache key
## covers source_pack.gd's own bytes (open_loading_fx, loading_scope), and a
## changed key sends every device through the cold loading fallback.
const SOURCE_PACK = preload("res://scripts/ui/original_ui/source_pack.gd")

static func supports(pack: Variant) -> bool:
	return pack is Object and (pack as Object).get_script() == SOURCE_PACK

static func resident_bytes(pack: Object) -> int:
	return int(pack._texture_cache.metrics().resident_decoded_bytes_estimate)

static func trim(pack: Object, target_bytes: int) -> void:
	pack._texture_cache.trim_to(target_bytes)
	pack._texture_cache.prune()

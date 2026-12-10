extends RefCounted
## Returns what one original window added to the shared UI caches when it
## closes (phone memory: user decision 2026-12-10, "닫으면 해제").
## remember(pack) notes the pack's resident texture-cache bytes and the
## process page cache's owned bytes before the window builds; release(pack)
## after it closed drops the pack's page leases (pages stay valid for the
## textures already handed out and are re-read on the next decode), evicts
## idle decoded pages back to the remembered size (oldest use first) and
## trims the pack's texture cache back to its remembered size. Live pages
## another open screen leases are never evicted (source_pack_page_cache.gd).
const PAGE_CACHE=preload("res://scripts/ui/original_ui/source_pack_page_cache.gd")
var _texture_floor: int=-1
var _page_floor: int=-1

func remember(pack: RefCounted) -> void:
	if pack==null:return
	_texture_floor=int(pack.texture_cache_resident_bytes()) if pack.has_method("texture_cache_resident_bytes") else -1
	_page_floor=PAGE_CACHE.owned_bytes()

## {pages_freed, texture_floor}; no-op when remember() did not run.
func release(pack: RefCounted) -> Dictionary:
	if pack==null or _page_floor<0:return {"ok":true,"released":false}
	if pack.has_method("release_cache_leases"):pack.release_cache_leases()
	var freed: int=PAGE_CACHE.trim_idle(_page_floor)
	if _texture_floor>=0 and pack.has_method("trim_texture_cache"):pack.trim_texture_cache(_texture_floor)
	var result: Dictionary={"ok":true,"released":true,"pages_freed":freed,"texture_floor":_texture_floor}
	_texture_floor=-1
	_page_floor=-1
	return result

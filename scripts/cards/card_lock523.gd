extends RefCounted
## Card locks of the 변신 / 마법인형 / 성물 windows (Change_Upgrade_Info_Swap
## Nd_Lock; UITextData 439 / 440): a locked card is no material for 합성 or
## 각성. Kept per category in the character's ui_preferences, as the 빠른 변신
## list (quick_card523) is, so the save format stays as it was.
const KEY: String="card_locks523"

static func ids(world: Object, category: String) -> Array:
	var prefs: Variant=world.get("ui_preferences") if world!=null else null
	var stored: Variant=prefs.get(KEY) if prefs is Dictionary else null
	var listed: Variant=stored.get(category) if stored is Dictionary else null
	return listed if listed is Array else []

static func locked(world: Object, category: String, identity: String) -> bool:
	return identity in ids(world,category)

static func set_locked(world: Object, category: String, identity: String, on: bool) -> bool:
	var prefs: Variant=world.get("ui_preferences") if world!=null else null
	if not prefs is Dictionary or identity.is_empty():return false
	var listed: Array=ids(world,category).duplicate()
	listed.erase(identity)
	if on:listed.append(identity)
	if not prefs.get(KEY) is Dictionary:prefs[KEY]={}
	prefs[KEY][category]=listed
	if world.has_method("_request_deferred_save"):world.call("_request_deferred_save")
	return true

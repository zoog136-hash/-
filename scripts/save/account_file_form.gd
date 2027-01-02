extends RefCounted
## The other characters of an account keep the short item records of the file.
## save_provenance_trim.loaded_save() puts the values of the original definitions
## back for every character, and the writer keeps the others as the remembered
## envelope has them: entering one character wrote the items of all others out in
## full, and every save copied and wrote them again. A load calls take() before
## those steps and give() after them.
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")

## Index of each other character -> its items as the file has them. Equipment
## that is already short leaves `account` until give(): a load asks nothing of it
## but its ID, and completing it read one definition an item.
static func take(account: Variant) -> Dictionary:
	var held: Dictionary = {}
	if not account is Dictionary or not account.get("characters") is Array: return held
	for index: int in account.characters.size():
		var character: Variant = account.characters[index]
		if not character is Dictionary or character.get("id") == account.get("selected") or not character.get("state") is Dictionary or not character.state.get("item_instances") is Dictionary: continue
		var items: Dictionary = character.state.item_instances
		var rest: Dictionary = {}
		for uid: Variant in items:
			if not _rests(items[uid]): rest[uid] = items[uid]
		held[index] = items
		character.state["item_instances"] = rest
	return held

static func _rests(item: Variant) -> bool:
	return item is Dictionary and not item.has(TRIM.RECEIPT) and not item.has(TRIM.AWAKENING) and not item.has(TRIM.DROP) \
		and item.get("record") is Dictionary and item.record.has(TRIM.SAVED_TEMPLATE) and not item.record.has(TRIM.DROP)

## Puts the equipment back in its place and returns the envelope to remember:
## `account` with the others' records in the form of the file. Shares with
## `account` whatever it leaves alone. The entered character and the shared state
## are written from the game, so theirs stay as they are.
static func give(account: Dictionary, held: Dictionary) -> Dictionary:
	if held.is_empty(): return account
	var characters: Array = (account.characters as Array).duplicate(false)
	for index: int in held:
		var state: Dictionary = characters[index].state
		var read: Dictionary = held[index]
		var loaded: Dictionary = state.item_instances
		var whole: Dictionary = {}
		var short: Dictionary = {}
		for uid: Variant in read:
			if _rests(read[uid]): whole[uid] = read[uid]; short[uid] = read[uid]
			elif loaded.has(uid): whole[uid] = loaded[uid]; short[uid] = _short(loaded[uid], read[uid])
		for uid: Variant in loaded:
			if not whole.has(uid): whole[uid] = loaded[uid]; short[uid] = _short(loaded[uid], null)
		state["item_instances"] = {}
		var form: Dictionary = TRIM._records_in(state, record).duplicate(false)
		form["item_instances"] = short
		state["item_instances"] = whole
		characters[index] = (characters[index] as Dictionary).duplicate(false)
		characters[index].state = form
	var result: Dictionary = account.duplicate(false)
	result.characters = characters
	return result

## `item` as loaded, with the short record it was read with if it had one.
static func _short(item: Variant, read: Variant) -> Variant:
	if not item is Dictionary or not item.get("record") is Dictionary: return item
	var form: Dictionary = TRIM.record(read.record) if read is Dictionary and read.get("record") is Dictionary and read.record.has(TRIM.SAVED_TEMPLATE) else record(item.record)
	if is_same(form, item.record): return item
	var result: Dictionary = (item as Dictionary).duplicate(false)
	result.record = form
	return result

## TRIM.slim_record() of a record the file may have held in full: JSON gives its
## whole numbers back as 4.0 where the definition has 4. The same value, left
## out too.
static func record(value: Dictionary) -> Dictionary:
	if value.has(TRIM.SAVED_TEMPLATE) or FIELDS.lazy(value): return value
	var template: Dictionary = TRIM._record_template(value)
	if template.is_empty(): return value
	var read: Dictionary = value
	for key: String in FIELDS.HEAVY:
		if not template.has(key) or not value.has(key) or value[key] == template[key] or not same(value[key], template[key]): continue
		if is_same(read, value): read = value.duplicate(false)
		read[key] = template[key]
	var short: Dictionary = TRIM.slim_record(read)
	return value if is_same(short, read) else short

static func same(read: Variant, own: Variant) -> bool:
	if read is float and own is int: return read == float(own) and absf(read) <= 9007199254740991.0
	if typeof(read) != typeof(own): return false
	if own is Dictionary:
		if read.size() != own.size(): return false
		for key: Variant in own:
			if not read.has(key) or not same(read[key], own[key]): return false
		return true
	if own is Array:
		if read.size() != own.size(): return false
		for index: int in own.size():
			if not same(read[index], own[index]): return false
		return true
	return read == own

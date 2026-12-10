extends SceneTree
const RULES = preload("res://scripts/warehouse/inventory_source523.gd")
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const FIXTURE = preload("res://tests/inventory_maintenance_test.gd")
var checks: int = 0
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("INVENTORY_SOURCE_FAIL: "+label)

static func native(row: Dictionary, bless: int = 1) -> Dictionary:
	return {"name":str(row.label)+" · 원본#"+str(int(row.id))+("" if bless == 1 else " · "+("축복" if bless == 2 else "저주")),"source":"lineagem_patch523","source_snapshot":"patch523","source_m_native_item":true,"source_item_class_id":int(row.id),"sourceId":"m523:item:"+str(int(row.id))+("" if bless == 1 else ":bless:"+str(bless)),"source_display_name":str(row.label),"source_bless_raw":bless,"grade":str(row.grade),"slot":"material"}

func run() -> void:
	var rules = RULES.new()
	var path: String = OS.get_environment("TWILIGHT_AUTO_INVENTORY523_FILE")
	if path.is_empty() or not rules.load_file(path):
		check(false,"actual private source rule pack required")
		quit(1)
		return
	check(rules.document.counts.storage_rows == 84 and rules.document.counts.sell_rows == 25 and rules.document.items.size() == 80,"all source rows and classes retained")
	check(not rules.document.counts.has("inven_storage_rows") and not rules.document.items.values().any(func(row: Dictionary) -> bool: return row.has("binding")),"items are identified by original ItemClass ID only (no Inven catalog binding)")
	check(rules.document.counts.confirmed_prices == 11 and rules.document.counts.virtual_selectors == 4,"prices separate from virtual selectors")
	for id: String in rules.document.items:
		var row: Dictionary = rules.definition(id)
		for bless: int in [1,2,3]:
			var record: Dictionary = native(row,bless)
			var resolved: Dictionary = rules.resolve(record)
			check(not resolved.is_empty() and int(resolved.item.id) == int(id) and int(resolved.bless) == bless,"native ID/bless contract "+id+":"+str(bless))
			var source_member: bool = false
			for original_row: Dictionary in rules.document.storage_rows:
				if int(original_row.ItemClassID) == int(id) and int(original_row.ItemBlessCodeID) == bless: source_member = true
			var expected: bool = source_member and row.is_storable and not row.virtual and not row.test_item and not row.currency and not row.equipment and row.stackable
			check(rules.eligible(resolved,"deposit") == expected,"source storage membership "+id+":"+str(bless))
		# An Inven catalog record (the retired catalog_v19 identity) never
		# resolves to a source rule, even with this item's ID and label.
		check(rules.resolve({"source":"inven","sourceId":id,"name":str(row.label)}).is_empty(),"an Inven catalog record does not resolve "+id)
		if row.merchant_auto and not row.virtual and not row.test_item:
			var record: Dictionary = native(row)
			var inventory: Dictionary = {record.name:10}
			# The original BuyList price (MerchantGoods DialogActionTypeID 2 ×
			# ItemClass.Cost × Percentage, source523_shop_runtime.buy_list_price)
			# is the only price (audit #1539); the 11 confirmed prices equal it.
			var expected: int = int(row.price.adena) if not row.price.is_empty() else 77
			var original: Dictionary = {"ok":true,"unit":expected,"row":{"ID":1},"price_basis":"원본 매입행 #1 (fixture)"}
			var quote: Dictionary = rules.quote(record,record.name,2,"",inventory,{}, {},100, original)
			check(quote.get("ok",false) and int(quote.payment) == 2*expected,"the BuyList price is the sale price "+id)
			check(str(quote.price_basis).contains("원본 매입행"),"price provenance visible "+id)
			check(not rules.quote(record,record.name,2,"",inventory,{}, {},100,{}).get("ok",false),"no BuyList row: not bought (no grade or self-set price) "+id)
			if not row.price.is_empty(): check(not rules.quote(record,record.name,1,"",inventory,{}, {},100,original.merged({"unit":expected+1},true)).get("ok",false),"a confirmed price that disagrees with the BuyList refuses "+id)
			record.bound = true
			check(not rules.quote(record,record.name,1,"",inventory,{}, {},100,original).get("ok",false),"explicit bound flag protected "+id)
	for id: String in ["45011","45021","45031","45041"]:
		var record: Dictionary = native(rules.definition(id))
		check(not rules.eligible(rules.resolve(record),"sell"),"virtual group never becomes a sellable item "+id)
	var host := FIXTURE.Host.new()
	root.add_child(host)
	var service = AUTO.new()
	service.configure(host)
	service.source_rules.document = rules.document
	for id: String in ["45011","45021","45031","45041","8271"]:
		var protected_record: Dictionary = native(rules.definition(id))
		host.loot_catalog.by_name[protected_record.name] = protected_record
		host.inventory[protected_record.name] = 2
		check(not service.sale_quote(protected_record.name,1,"",host.inventory,host.item_instances,host.gold,false).get("ok",false),"actual manual/legacy fallback cannot sell virtual or TestItem "+id)
	var flagged: Dictionary = native(rules.definition("767"))
	flagged["source_test_item"] = true
	host.loot_catalog.by_name[flagged.name] = flagged
	host.inventory[flagged.name] = 2
	check(not service.sale_quote(flagged.name,1,"",host.inventory,host.item_instances,host.gold,false).get("ok",false),"registered source TestItem protection is retained")
	flagged["source_test_item"] = false
	flagged["source_is_storable"] = false
	check(not service.set_target("deposit",flagged.name,"",true).get("ok",false),"explicit registered source storage restriction retained")
	host.free()
	var row: Dictionary = rules.definition("767")
	var record: Dictionary = native(row)
	var inventory: Dictionary = {record.name:5}
	check(not rules.quote(record,record.name,1,"",inventory,{}, {},9000000000000000000,{"ok":true,"unit":int(row.price.adena),"row":{"ID":1},"price_basis":"원본 매입행 #1 (fixture)"}).get("ok",false),"wallet ceiling checked before mutation")
	record.erase("source_bless_raw")
	check(rules.resolve(record).is_empty(),"unresolved native blessing cannot flatten into normal")
	record = native(row)
	record.source_item_class_id = 744
	check(rules.resolve(record).is_empty(),"contradictory native class and prefix rejected")
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(path)
	raw[raw.size()-2] = raw[raw.size()-2] ^ 1
	check(rules.parse(raw).is_empty(),"tampered payload rejected")
	var previous: String = JSON.stringify(rules.document)
	var damaged := FileAccess.open("user://damaged-rules.json",FileAccess.WRITE)
	damaged.store_buffer(raw)
	damaged.close()
	check(not rules.load_file("user://damaged-rules.json") and JSON.stringify(rules.document) == previous,"failed update preserves active definitions")
	var zip: String = OS.get_environment("TWILIGHT_AUTO_INVENTORY523_ZIP")
	check(not zip.is_empty() and rules.install_zip(zip).get("ok",false),"actual rule ZIP installs")
	var restored = RULES.new()
	check(restored.load_file("user://inventory523/inventory_rules523.json") and restored.fingerprint() == RULES.PACK_SHA,"installed rules survive a new consumer")
	var zip_before: String = FileAccess.get_sha256(zip)
	check(rules.install_zip(zip).get("ok",false) and FileAccess.get_sha256(zip) == zip_before,"same version install is idempotent and source ZIP unchanged")
	check(not rules.install_zip("user://damaged-rules.json").get("ok",false) and JSON.stringify(rules.document) == previous,"unsupported input rejected before ZIP decompression")
	print("INVENTORY_SOURCE523: %d checks, %d failures" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)

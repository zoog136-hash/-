extends SceneTree
## Opaque metadata only. No image fixtures or original source records.
const PACK = preload("res://scripts/resources/source523_image_pack.gd")
var failures: Array[String] = []

func check(condition: bool, label: String) -> void:
	if not condition: failures.append(label)

func _initialize() -> void:
	# Python canonical JSON digests; Godot JSON numeric parsing uses floats.
	check(PACK._canonical_row_sha({"ID":17.0,"Enabled":true,"Name":"opaque / 값"}) == "95e72af77d2788df794b89a41734c50ec371b7830e32b15f8087105523bb81b1","canonical integer/bool/Unicode")
	check(PACK._canonical_row_sha({"ID":0.0,"Name":"opaque\nvalue"}) == "471827e7f55fe379a3ddbf394d951f96d15ecb6063197749cb2db92bd5c57f39","canonical escaped text")
	check(PACK._canonical_row_sha({"ID":0.5}).is_empty(),"fractional source key rejected")
	check(PACK._canonical_row_sha({"ID":9007199254740992.0}).is_empty(),"inexact JSON integer rejected")
	check(PACK._canonical_row_sha({"ID":[17]}).is_empty(),"unregistered nested schema rejected")
	for path: String in ["../opaque","/opaque","opaque//value","opaque/./value","opaque\\value","user://opaque"]:
		check(not PACK._safe_relative(path),"unsafe path " + path)
	check(PACK._safe_relative("opaque/value"),"literal path preserved")
	var unsafe_catalog_path := RegEx.new()
	check(unsafe_catalog_path.compile(PACK.UNSAFE_CATALOG_PATH) == OK, "catalog path validator compiles")
	for path: String in ["", "/", "a/", "a//b", ".", "..", "a/.", "a/../b", "a\\b", "a:b", "한글/a..b.png", " a /b ", "a/.../b", "a/😀.png"]:
		check(PACK._safe_catalog_path(unsafe_catalog_path, path) == PACK._safe_relative(path), "catalog path parity " + path)
	for code: int in range(1, 32):
		var path := "a/" + String.chr(code) + "/b"
		check(PACK._safe_catalog_path(unsafe_catalog_path, path) == PACK._safe_relative(path), "catalog control character parity %d" % code)
	var hex_digits := "0123456789abcdef"
	for code: int in range(1, 128):
		var character := String.chr(code)
		for position: int in [0, 31, 63]:
			var digest := "a".repeat(position) + character + "a".repeat(63 - position)
			check(PACK._sha_valid(digest) == hex_digits.contains(character), "digest character parity %d at %d" % [code, position])
	check(not PACK._sha_valid("0x" + "a".repeat(62)) and not PACK._sha_valid("가" + "a".repeat(63)), "digest prefix and non-ASCII refused")
	check(not PACK._integer(true),"bool is not integer identity")
	check(PACK.open("/tmp/opaque","invalid").status == "invalid_manifest_pin","manifest pin required")
	var reader := PACK.new()
	reader._manifest_sha = "1".repeat(64)
	reader._consumers = {"ItemClass": {}}
	var row := {"ID": 17.0, "IconID": 23.0, "Name": "opaque"}
	var consumer := {"id": 17, "row_index_zero": 0, "roles": {"IconID": 23},
		"source_row_canonical_sha256": PACK._canonical_row_sha(row)}
	check(reader._consumer_row("ItemClass", 0, row, consumer).ok, "other manifests still verify the complete row")
	row.Name = "edited"
	check(reader._consumer_row("ItemClass", 0, row, consumer).get("status") == "consumer_contract", "matching ID and role cannot admit edited bytes on another manifest")
	print("SOURCE523_IMAGE_PACK_CONTRACT ",JSON.stringify({"failures":failures,"image_fixtures":0}))
	quit(0 if failures.is_empty() else 1)

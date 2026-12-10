extends SceneTree
const Skills=preload("res://scripts/skills/player_skills523.gd")
const Rules=preload("res://scripts/crafting/patch523_rules.gd")
const Enhancements=preload("res://scripts/crafting/patch523_enhancement.gd")
const CraftCatalog=preload("res://scripts/crafting/patch523_craft_catalog.gd")
const Loot=preload("res://scripts/loot/base508_monster_drops.gd")
const SHA=preload("res://scripts/lineagem_pack_install.gd")

var failures: Array[String]=[]
var checks: int=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SKILL_CRAFT_LOOT_EXACT_READS_FAIL ", label)

func write(path: String,bytes: PackedByteArray) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file!=null:
		file.store_buffer(bytes)
		file.close()

func craft(_path: String) -> void:
	# The private rules-file loader (load_file) is retired (2026-12-10): rules
	# are compiled from the original 523 definitions. The model gate the
	# compiler uses (_accept/_valid_model) still pins the original definitions.
	var rules:=Rules.new()
	var parsed: Dictionary={"schema":Rules.SCHEMA,"snapshot":"patch523","source_archive_sha256":Rules.SOURCE_DEFINITIONS.SOURCE_SHA,
		"recipes":{},"raw_recipes":{},"items":{},"bonuses":{},"bonus_types":{},"enchantment":{},"source_files":{},"label":"제작 가죽 신화"}
	var pin: String=SHA.sha(JSON.stringify(parsed).to_utf8_buffer())
	check(rules._accept(parsed.duplicate(true),pin) and rules.data.label=="제작 가죽 신화" and rules.digest==pin,"the compiled-model gate accepts a model pinned to the original definitions")
	var foreign: Dictionary=parsed.duplicate(true)
	foreign.label="제작 가죽 일반"
	foreign.source_archive_sha256="0".repeat(64)
	check(not rules._accept(foreign,"1".repeat(64)) and rules.data.label=="제작 가죽 신화","independent original definition pin is still mandatory")
	var old_catalog: Dictionary=parsed.duplicate(true)
	old_catalog["catalog_sha256"]="0".repeat(64)
	check(not rules._accept(old_catalog,"2".repeat(64)) and rules.data.label=="제작 가죽 신화","a model bound to the old catalog identity is refused")
	# The shared-item ZIP installer was retired 2026-12-10: crafting items are
	# registered from the original 523 definition tables only.
	var craft_methods: Array=(CraftCatalog as Script).get_script_method_list().map(func(m: Dictionary) -> String:return str(m.name))
	check(craft_methods.has("register") and craft_methods.has("available") and not craft_methods.has("install_zip") and not craft_methods.has("install_full_zip") and not craft_methods.has("read"),"the craft catalog has no ZIP installer or store reader")
	check(not CraftCatalog.register({},{}).get("ok",true),"an empty document never registers craft items")

func skill(path: String) -> void:
	var rules:=Skills.new()
	var text: String=FileAccess.get_file_as_string(Skills.BINDINGS_PATH)
	var pack: Dictionary={"schema_version":1,"patch":523,"source_zip_sha256":Skills.SOURCE_SHA,"bindings_sha256":text.sha256_text(),"profiles":{}}
	var bytes: PackedByteArray=JSON.stringify(pack).to_utf8_buffer()
	write(path,bytes)
	rules.profiles={"sentinel":{}}
	check(not rules.load_pack(path,SHA.sha(bytes)) and rules.last_error=="incomplete profile set" and rules.profiles.has("sentinel"),"production skill loader passes the unchanged binding pin then checks coverage")
	pack.bindings_sha256="0".repeat(64)
	bytes=JSON.stringify(pack).to_utf8_buffer()
	write(path,bytes)
	check(not rules.load_pack(path,SHA.sha(bytes)) and rules.last_error=="binding revision mismatch" and rules.profiles.has("sentinel"),"wrong binding pin fails before live replacement")

func loot(path: String) -> void:
	var doc: Dictionary={"kind":"base508_monster_drop_membership","source_snapshot":"base508","name":"몬스터 가죽"}
	var bytes: PackedByteArray=JSON.stringify(doc).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	write(path,bytes)
	var pin: String=FileAccess.get_sha256(path)
	check(Loot._read_pinned(path,pin)==doc,"bounded base508 path verifies compressed bytes, then consumes the exact buffer")
	bytes[bytes.size()-1]=bytes[bytes.size()-1]^1
	write(path,bytes)
	check(Loot._read_pinned(path,pin).is_empty(),"changed compressed bytes fail before decoding")
	doc.source_snapshot="patch523"
	bytes=JSON.stringify(doc).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	write(path,bytes)
	check(Loot._read_pinned(path,SHA.sha(bytes)).is_empty(),"matching compressed SHA does not bypass original membership identity")
	# The L1J source3 drop extensions were retired 2026-12-09 (drops come from
	# the original 523 tables only); their module and data must stay gone.
	check(not FileAccess.file_exists("res://scripts/loot/source3_drop_extensions.gd") and not FileAccess.file_exists("res://data/monsters/source3_drop_extensions.json"),"the retired L1J source3 drop extensions stay removed")
	var policy: Dictionary=Enhancements.policy()
	check(not policy.is_empty() and policy==JSON.parse_string(FileAccess.get_file_as_string(Enhancements.POLICY)) and Enhancements._policy_digest==FileAccess.get_sha256(Enhancements.POLICY),"real bundled enhancement policy and provenance digest match")

func run() -> void:
	var path: String="user://exact-domain-read-test-%d.json"%Time.get_ticks_usec()
	craft(path)
	skill(path)
	loot(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SKILL_CRAFT_LOOT_EXACT_READS_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

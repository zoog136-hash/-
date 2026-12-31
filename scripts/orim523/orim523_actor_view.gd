extends "res://scripts/monsters/current523_source_bank_view.gd"
## Original pixels of an 오림의 흔적 NPC: NpcClass.Sprite from the installed
## 523 source bank, the same core action family/preview the field NPCs use.
## Orim NPCs are placed by OrimsTrailSpawn, not NpcSpawn, so the selection is
## built from the NpcClass row instead of an NpcSpawn admission. Nothing is
## drawn when the sprite is missing (no substitute image), except the two bosses
## of BOSS_BODY_ALTERNATES.
const BANK_SOURCE = preload("res://scripts/resources/current523_source_bank.gd")

## Two Orim bosses whose own body the original bank does not hold (its builder
## refused their 옷 declaration; docs/BANK_REJECTED_BODIES_20261223.md). They are
## drawn with another original body of the same creature, chosen by the boss's own
## original portrait, only while the bank lacks theirs. Name, stats and place stay.
## 23590 주인 바포메트 -> 14316 암흑의 바포메트 (grey mane, gold trim:
## Cutscene_OrimBoss_Baphomet); 23965 결박된 네크로맨서 -> 8470 네크로맨서 (black
## hooded robe: Cutscene_OrimBoss_Necro).
const BOSS_BODY_ALTERNATES := {23590: 14316, 23965: 8470}

static func body_sprite(sprite_id: int, manifest_path: String, manifest_sha: String) -> int:
	if not BOSS_BODY_ALTERNATES.has(sprite_id) or SELECTION._declared_actions(sprite_id,manifest_path,manifest_sha) != null: return sprite_id
	var alternate: int = int(BOSS_BODY_ALTERNATES[sprite_id])
	return alternate if SELECTION._declared_actions(alternate,manifest_path,manifest_sha) != null else sprite_id

static func selection(npc_id: int) -> Dictionary:
	var supplied: Dictionary = BANK_SOURCE.source_tables({})
	if not supplied.get("ok",false): return {"ok":false,"reason":str(supplied.get("reason","current523_source_bank_unavailable"))}
	var native: Dictionary = BANK_SOURCE.table_row("NpcClass",npc_id)
	if native.is_empty() or native.get("TestNPC")!=false: return {"ok":false,"reason":"orim_npc_class_missing_or_test"}
	var sprite_id: int = int(native.get("Sprite",0))
	if sprite_id<=0: return {"ok":false,"reason":"orim_npc_sprite_missing"}
	return _sprite_selection(supplied,sprite_id,native,"npc:%d" % npc_id)

## TWILIGHT 근사 (지시 2026-11-16, 오림 영웅 외형): the hero's OrimsTrailCharacter.SpriteID
## with the same core action family the Orim NPCs use (ListSprAction idle 3 · walk 0 ·
## attack 1 · hit 2 · death 8). The table names no hero action set; a hero sprite
## missing one of them keeps the player's own look (no substitute image).
static func hero_selection(character_id: int, sprite_id: int) -> Dictionary:
	var supplied: Dictionary = BANK_SOURCE.source_tables({})
	if not supplied.get("ok",false): return {"ok":false,"reason":str(supplied.get("reason","current523_source_bank_unavailable"))}
	if sprite_id<=0: return {"ok":false,"reason":"orim_hero_sprite_missing"}
	return _sprite_selection(supplied,sprite_id,{"OrimsTrailCharacterID":character_id,"SpriteID":sprite_id},"hero:%d" % character_id)

static func _sprite_selection(supplied: Dictionary, sprite_id: int, native: Dictionary, key: String) -> Dictionary:
	var npc_id: int = int(native.get("ID",0))
	sprite_id = body_sprite(sprite_id,str(supplied.options.manifest_path),str(supplied.options.manifest_sha256))
	var action_rows: Dictionary = {}
	for role: String in SELECTION.CORE_ACTIONS:
		var action: Dictionary = BANK_SOURCE.table_row("ListSprAction",int(SELECTION.CORE_ACTIONS[role]))
		if action.is_empty() or action.get("MotionType")!=SELECTION.CORE_MOTIONS[role]: return {"ok":false,"reason":"orim_npc_core_action_family_differs:"+role}
		action_rows[role] = action.duplicate(true)
	# As for the field's bodies: boxes and healing spheres declare no walk,
	# attack or hit and stand in the poses they have.
	var roles: Array = SELECTION.core_roles_for(sprite_id,str(supplied.options.manifest_path),str(supplied.options.manifest_sha256))
	var run_binding: Dictionary = BANK_SOURCE.source_run_binding(sprite_id,int(roles[0].get("walk",SELECTION.CORE_ACTIONS.walk)),int(roles[3]) if roles.size() > 3 else 0)
	return {"ok":true,"enabled":true,"status":"selected","consumer":"npc","request_key":"orim523:" + key,
		"source_snapshot":"patch523","content_snapshot":"patch523","npc_id":npc_id,"sprite_id":sprite_id,
		"source_only":true,"legacy_media_fallback_allowed":false,"definition_selection_only":false,"runtime_actor_registry_required":false,
		"selection_phase":"orim523_npc_class_visual","npc_source_row":native.duplicate(true),
		"source_tables_sha256":supplied.source_tables_sha256,"source_action_rows":action_rows,
		"manifest_path":supplied.options.manifest_path,"manifest_sha256":supplied.options.manifest_sha256,
		"source_bank_context":{"current523_source_bank":supplied.options.duplicate(true)},
		"role_actions":roles[0],"loop_policy":roles[1],"core_role_status":roles[2],
		"optional_role_actions":run_binding.get("optional_role_actions",{}),"optional_role_actor_ids":run_binding.get("optional_role_actor_ids",{}),"run_status":run_binding.get("run_status",{}),
		"overlay_whitelist_path":supplied.options.get("overlay_whitelist_path",""),"overlay_whitelist_sha256":supplied.options.get("overlay_whitelist_sha256",""),
		"host_policy":"existing_npc_core_actions_and_facing_plus3; orim523_spawn_table"}

## How much faster than its own base walk this body moves: the walk loop keeps
## the pace of the cells it covers (a bat covers four cells in one base step).
var walk_rate: float = 1.0

## The bodies' own frames change 12 times a second. A crowd standing around the
## hero cost more to draw on every 60 Hz frame than to think, so an unchanged
## standing pose waits this long. A walk is stepped every frame (its body stays
## planted against the moving actor).
const REDRAW_SECONDS := 1.0/30.0
var _waited: float = 0.0
var _shown: Array = []

func advance(delta: float, state: String, facing: int, sequence: int, attacking: bool, dead: bool) -> void:
	_waited += delta
	if _shown.size()==5 and _waited<REDRAW_SECONDS and (attacking or dead or state in ["idle","hit"]) and _shown[0]==state and _shown[1]==facing and _shown[2]==sequence and _shown[3]==attacking and _shown[4]==dead: return
	_shown = [state,facing,sequence,attacking,dead]
	delta = _waited
	_waited = 0.0
	super.advance(delta if dead or attacking or state in ["idle","hit"] else delta*walk_rate,state,facing,sequence,attacking,dead)

## Cached frame plans / composited layer groups (original_source_preview.gd).
var cached_frames: bool = false

func configure_orim(npc_id: int) -> bool:
	selection_status = selection(npc_id)
	return _configure_selection()

func configure_hero(character_id: int, sprite_id: int) -> bool:
	selection_status = hero_selection(character_id, sprite_id)
	return _configure_selection()

func _configure_selection() -> bool:
	if not selection_status.get("ok",false): return false
	var selected: Dictionary = selection_status
	var candidate := PREVIEW.new()
	candidate.cached_frames = cached_frames
	if not candidate._configure_selected_roles(selected,"idle"):
		selection_status["ok"] = false
		selection_status["reason"] = candidate.reference_bank_status.get("error","orim_npc_source_action_unavailable")
		candidate.free()
		return false
	_preview = candidate
	_preview._reference_request_context = selected.get("source_bank_context",{}).duplicate(true)
	_preview._reference_card_context = selected.duplicate(true)
	_preview.source_selection_status = selected.duplicate(true)
	_preview.reference_bank_status["purpose"] = "orim523_npc"
	_preview.reference_bank_status["host_policy"] = selected.host_policy
	_preview._load_reference_overlay_bindings(selected)
	add_child(_preview)
	_tracks = _preview._playback_tracks
	_idle_from_walk = SELECTION.idle_from_walk(selected)
	_absent_roles = absent_roles(selected)
	_fixed_direction = single_body_direction(_tracks)
	_mode = _preview.source_playback_mode()
	_root = str(selected.manifest_path).get_base_dir()
	attachment_status = _preview.attachment_status()
	_role = "idle"
	_clock = 0.0
	_sequence = -1
	_source_attack = false
	if not _preview.advance_reference_source(0.0,"idle",stored_direction(2)):
		selection_status["ok"] = false
		selection_status["reason"] = _preview.reference_bank_status.get("error","orim_npc_initial_source_frame_unavailable")
		return false
	return true

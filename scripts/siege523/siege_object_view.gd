extends "res://scripts/orim523/orim523_actor_view.gd"
## Original pixels of a siege object (성문, 수호탑, 깃발, 근위병). They are placed
## by SiegeObjectData, not by NpcSpawn. A gate or tower stands (action 3), is
## hit (2) and breaks (8); its sprite has no walk or attack, so only the actions
## its own bank declares are asked for (core_roles_for), never a borrowed one,
## and a body drawn in one direction only keeps that direction.
## The 근위병's falling file (Sprite/51-24.sp2) has two frames whose stored bounds
## do not cover their samples, which the SP2 decoder rejects. That one action is
## then left out (the guard simply disappears when beaten); every other action is
## its own original one.
func configure_object(npc_id: int) -> bool:
	selection_status = selection(npc_id)
	if not selection_status.get("ok",false): return false
	var selected: Dictionary = selection_status
	var roles: Array = SELECTION.core_roles_for(int(selected.sprite_id),str(selected.manifest_path),str(selected.manifest_sha256))
	selected["role_actions"] = roles[0]
	selected["loop_policy"] = roles[1]
	selected["core_role_status"] = roles[2]
	var rows: Dictionary = {}
	for role: String in roles[0]: rows[role] = BANK_SOURCE.table_row("ListSprAction",int(roles[0][role]))
	selected["source_action_rows"] = rows
	var candidate := PREVIEW.new()
	candidate.cached_frames = true
	var ready: bool = candidate._configure_selected_roles(selected,"idle")
	if not ready and (selected.role_actions as Dictionary).has("death"):
		selected["death_unavailable"] = str(candidate.reference_bank_status.get("error",""))
		candidate.free()
		candidate = PREVIEW.new()
		candidate.cached_frames = true
		for part: String in ["role_actions","loop_policy"]:
			selected[part] = (selected[part] as Dictionary).duplicate()
			selected[part].erase("death")
		rows.erase("death")
		ready = candidate._configure_selected_roles(selected,"idle")
	if not ready:
		selected["ok"] = false
		selected["reason"] = candidate.reference_bank_status.get("error","siege_object_source_action_unavailable")
		candidate.free()
		return false
	_preview = candidate
	_preview._reference_request_context = selected.get("source_bank_context",{}).duplicate(true)
	_preview._reference_card_context = selected.duplicate(true)
	_preview.source_selection_status = selected.duplicate(true)
	_preview.reference_bank_status["purpose"] = "siege523_object"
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
	if _preview.advance_reference_source(0.0,"idle",stored_direction(2)): return true
	selected["ok"] = false
	selected["reason"] = _preview.reference_bank_status.get("error","siege_object_first_frame_unavailable")
	return false

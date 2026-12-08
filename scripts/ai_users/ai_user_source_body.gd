extends Node2D
## Original 523 class body of an AI user (user request 2026-12-07 "케릭터 이미지는
## 최대한 줄여서 원본처럼"). The same renderer, bank and card key as the player
## (original_source_preview.gd "class:current523" with the class, gender and
## weapon context), but cheap: the AI user service gives a body only to the
## nearest few AI users (ai_user_rules.json visual.source_bodies_max), builds at
## most one per tick, and a body advances at a reduced frame rate and only while
## on screen. It keeps only a few cached frame plans. Without the
## installed 523 bank configure() fails and nothing is drawn here: the
## procedural figure (ai_user_visual.gd) stays, never presented as original art.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const BANK = preload("res://scripts/resources/current523_source_bank.gd")
const BASE508 = preload("res://scripts/lineagem_base508.gd")
const WEAPONS = preload("res://scripts/animation/source_weapon_banks.gd")
const INSTALL = preload("res://scripts/lineagem_pack_install.gd")
const FRAME_PLANS: int = 16

const SP2_BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const SP2_LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
var preview: Node2D = null
## Loader keys the last deferred configure waits for (worker inputs).
var input_wait: Array = []
var problem: String = ""
var context: Dictionary = {}
var fps: float = 12.0
var _clock: float = 0.0
var _last_state: String = ""
var _last_facing: int = -1
var _last_sequence: int = -1

## The original context an AI user of this class would be drawn with.
static func context_for(class_name_kr: String, gender_id: int, weapon_type: String) -> Dictionary:
	return {"class_id":BASE508.source_class_id(class_name_kr),"gender_id":clampi(gender_id,1,2),
		"active_card_options":{},"local_weapon_type":weapon_type,"source_weapon_type":WEAPONS.local_type(weapon_type)}

## True when the installed 523 bank can draw this context at all (cheap check,
## no bank load); false without the pack (CI, a fresh install).
static func available(body_context: Dictionary) -> bool:
	return int(body_context.get("class_id",0)) > 0 and bool(BANK.options(body_context).get("enabled",false))

func configure(body_context: Dictionary, frames_per_second: float) -> bool:
	context = body_context.duplicate(true)
	fps = clampf(frames_per_second, 4.0, 30.0)
	if not available(context): return false
	# The current523 class card reads the installed 523 bank; the legacy
	# base508 manifest is passed as the player does (it may not exist).
	var manifest: String = INSTALL.active_manifest()
	problem = ""
	preview = PREVIEW.new()
	preview.name = "OriginalBody"
	# As the town NPC bodies: cached, composited frame plans, few kept.
	preview.cached_frames = true
	preview.frame_plan_max = FRAME_PLANS
	preview.cancel_walk_root_motion = true
	add_child(preview)
	# Original inputs on worker threads (also on Android), as town NPC bodies:
	# a cold class bank parsed 8-14 ms per member on the main thread.
	SP2_BANK.background_loading = SP2_LOADER.inputs_on()
	SP2_BANK.background_wait.clear()
	var configured: bool = preview.configure("class:current523", manifest, context)
	SP2_BANK.background_loading = false
	input_wait = SP2_BANK.background_wait.duplicate()
	SP2_BANK.background_wait.clear()
	if not configured or not preview.installed():
		problem = str(preview.source_selection_status.get("reason", preview.reference_bank_status.get("error", "current523_class_unavailable")))
		release()
		return false
	return true

## A bank build that continues on a later frame (same as town NPC bodies).
func deferred() -> bool:
	return problem == SP2_BANK.ROLE_DEFERRED

func ready_to_draw() -> bool:
	return preview != null and is_instance_valid(preview) and preview.installed()

## Reduced-rate advance: a state, facing or attack change shows at once; the
## loop otherwise steps at `fps`. Off-screen bodies keep their clock only.
func advance(delta: float, motion: TwilightActorMotion, on_screen: bool) -> void:
	if not ready_to_draw(): return
	_clock += delta
	var changed: bool = motion.state != _last_state or motion.facing8 != _last_facing or motion.sequence != _last_sequence
	if not on_screen and not changed: return
	if not changed and _clock < 1.0 / fps: return
	preview.advance_source(_clock, motion.state, motion.facing8, motion.sequence, motion.active)
	_clock = 0.0
	_last_state = motion.state; _last_facing = motion.facing8; _last_sequence = motion.sequence

func release() -> void:
	if preview != null and is_instance_valid(preview):
		preview.clear()
		preview.queue_free()
	preview = null

extends RefCounted
## One switch for drawing the game the way an Android phone does, for tests,
## measurements and pictures on a PC. It sets the three places that decide it by
## the "android" feature:
##  - source_blend.screen_copy_available=false: the original UI's fixed blends;
##  - source_sp2_compositor.screen_copy_available=false: characters, monsters and
##    NPCs without screen copies;
##  - world_render_scale.force_mode=1: the world at 0.8 scale in its own viewport.
## With only the first one (--android-blend of bless_glint_screens_main_test) the
## characters still copy the screen, and above scale 1.0 names and damage numbers
## come out as solid boxes, which no phone path draws.
##
## Every test that loads qa_class_selection.gd takes the argument ARG:
##   ... --script res://tests/<test>.gd -- --source523-pack=<pack> --phone-drawing
## Others call apply() before Main or the first original scene is made.
##
## Not covered (they stay as on the PC): Android's own renderer and driver, cooked
## actor packs (cooked_actor_store.phone_required), raw effect loading, map
## texture quality, touch and safe-area rules. It is no proof for a real phone.
const ARG := "--phone-drawing"
const BLEND_PATH := "res://scripts/ui/original_ui/source_blend.gd"
const COMPOSITOR_PATH := "res://scripts/animation/source_sp2_compositor.gd"
const SCALE_PATH := "res://scripts/boot/world_render_scale.gd"
const PANEL_PATH := "res://scripts/ui/original_ui/source_panel.gd"
## The values before apply(); empty while it is off.
static var _before: Dictionary = {}

static func requested() -> bool:
	return ARG in OS.get_cmdline_user_args()

static func on() -> bool:
	return not _before.is_empty()

## The three values, by name.
static func state() -> Dictionary:
	return {"ui_copies": bool(load(BLEND_PATH).screen_copy_available), "actor_copies": bool(load(COMPOSITOR_PATH).screen_copy_available), "world_scale": bool(load(SCALE_PATH).wanted())}

static func apply() -> void:
	if on(): return
	_before = {"ui": load(BLEND_PATH).screen_copy_available, "actors": load(COMPOSITOR_PATH).screen_copy_available, "scale": load(SCALE_PATH).force_mode}
	_write(false, false, 1)
	print("PHONE_DRAWING on ", JSON.stringify(state()))

static func restore() -> void:
	if not on(): return
	_write(_before.ui, _before.actors, _before.scale)
	_before = {}

static func _write(ui: bool, actors: bool, scale: int) -> void:
	load(BLEND_PATH).screen_copy_available = ui
	load(COMPOSITOR_PATH).screen_copy_available = actors
	load(SCALE_PATH).force_mode = scale
	# The panel keeps the one material it made under the earlier value.
	load(PANEL_PATH)._layer_material = null

extends Node
class_name TwilightPresentationAudio

## Presentation-only event sink. Call after an action has actually succeeded.
## Sound is excluded by the user's original-only installation selection.
## Four spatial voices and two UI voices keep bursts bounded without allowing
## menu clicks to steal confirmed world feedback. No timers or gameplay calls.
## 설정 > 환경 > 효과음 scales every effect voice.
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const WORLD_VOICES: int = 4
const UI_VOICES: int = 2
const WORLD_EVENTS: Dictionary = {
	"attack": {"stream": null, "gain": -24.0, "pitch": 0.82},
	"impact": {"stream": null, "gain": -20.0, "pitch": 1.0},
	"hurt": {"stream": null, "gain": -23.0, "pitch": 0.68},
	"drop": {"stream": null, "gain": -22.0, "pitch": 1.10},
	"pickup": {"stream": null, "gain": -19.0, "pitch": 1.38},
}
const UI_EVENTS: Dictionary = {
	"button": {"stream": null, "gain": -28.0, "pitch": 1.45},
	"transition": {"stream": null, "gain": -25.0, "pitch": 0.90},
	"confirm": {"stream": null, "gain": -23.0, "pitch": 1.18},
}
# Local mixing choices, not source-game timing measurements. Coalesce only
# presentation bursts; each confirmed event still performs its original action.
const BURST_USEC: int = 45000
var world_voices: Array[AudioStreamPlayer2D] = []
var ui_voices: Array[AudioStreamPlayer] = []
var recent: Dictionary = {}
var world_cursor: int = 0
var ui_cursor: int = 0
var played: int = 0
var suppressed: int = 0
var muted: bool = false
var last_event: String = ""

func _ready() -> void:
	name = "PresentationAudio"
	add_to_group("presentation_audio")
	for _index: int in range(WORLD_VOICES):
		var voice := AudioStreamPlayer2D.new()
		voice.max_distance = 700.0
		add_child(voice)
		world_voices.append(voice)
	for _index: int in range(UI_VOICES):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		ui_voices.append(voice)

func _accept(event: String) -> bool:
	if muted: return false
	var now := Time.get_ticks_usec()
	if recent.has(event) and now - int(recent[event]) < BURST_USEC:
		suppressed += 1
		return false
	recent[event] = now
	last_event = event
	played += 1
	return true

func play_world(event: String, point: Vector2, critical: bool = false) -> bool:
	if not WORLD_EVENTS.has(event) or world_voices.is_empty() or not point.is_finite(): return false
	if not WORLD_EVENTS[event].get("stream") is AudioStream:
		last_event=event;suppressed+=1
		set_meta("source_audio_status","user_excluded")
		return false
	if not _accept(event): return false
	var profile: Dictionary = WORLD_EVENTS[event]
	var voice := world_voices[world_cursor]
	world_cursor = (world_cursor + 1) % world_voices.size()
	voice.stop()
	voice.global_position = point
	voice.stream = profile.stream
	voice.pitch_scale = float(profile.pitch)
	voice.volume_db = float(profile.gain) + (2.0 if critical and event == "impact" else 0.0) + OPTION_PREFS.effect_gain_db()
	voice.play()
	return true

func play_ui(event: String) -> bool:
	if not UI_EVENTS.has(event) or ui_voices.is_empty(): return false
	if not UI_EVENTS[event].get("stream") is AudioStream:
		last_event=event;suppressed+=1
		set_meta("source_audio_status","user_excluded")
		return false
	if not _accept(event): return false
	var profile: Dictionary = UI_EVENTS[event]
	var voice := ui_voices[ui_cursor]
	ui_cursor = (ui_cursor + 1) % ui_voices.size()
	voice.stop()
	voice.stream = profile.stream
	voice.pitch_scale = float(profile.pitch)
	voice.volume_db = float(profile.gain) + OPTION_PREFS.effect_gain_db()
	voice.play()
	return true

func clear() -> void:
	for voice: AudioStreamPlayer2D in world_voices: voice.stop()
	for voice: AudioStreamPlayer in ui_voices: voice.stop()
	recent.clear()
	world_cursor = 0
	ui_cursor = 0

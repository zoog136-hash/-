extends Node2D
## One original SpriteGroup on a body. A body aura sprite holds 8 frames, so a
## longer turn is split over several (우라칸 27965 / 27967 / 27969, 매직 마스터
## (에이션트) 27310 / 27314): SpriteGroupData.Order is their playing order and one
## of them shows at a time. The next one is made and read while the present one
## plays; until it is ready the present one repeats.
var _make: Callable # sprite -> detached looping picture, or null
var _sprites: Array = []
var _steps: Dictionary = {} # index -> picture; null for one the pack cannot draw
var _at: int = 0
var _left: float = 0.0

## False when not even the first picture can be drawn.
func configure(sprites: Array, make: Callable) -> bool:
	_sprites = sprites
	_make = make
	set_process(false)
	return _step(0) != null

func _step(index: int) -> Node2D:
	if not _steps.has(index):
		var made: Variant = _make.call(int(_sprites[index]))
		_steps[index] = made
		if made != null:
			made.set_process(false)
			made.hide()
			add_child(made)
	return _steps[index]

func current_sprite() -> int: return int(_sprites[_at])

func prepare_looping_pages() -> bool:
	if not _steps[0].prepare_looping_pages(): return false
	_begin(0)
	return true

func _begin(index: int) -> void:
	_steps[_at].hide()
	_at = index
	var shown: Node2D = _steps[index]
	shown._clock = 0.0
	shown.show()
	_left += shown.role_direction_seconds("idle", shown._overlay_facing)

func _following() -> int:
	for further: int in range(1, _sprites.size()):
		var index: int = (_at + further) % _sprites.size()
		if _step(index) != null: return index
	return _at

func _process(delta: float) -> void:
	_left -= delta
	var next: int = _following()
	var ready_now: bool = next == _at or _steps[next].prepare_looping_pages()
	if _left <= 0.0: _begin(next if ready_now else _at)
	_steps[_at]._process(delta)

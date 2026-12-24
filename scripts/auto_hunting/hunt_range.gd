extends RefCounted
## 설정 > 조작 > 자동 탐색 > 탐색 범위: "자동 사냥 시작 지점부터 탐색할 최대 범위를
## 설정" (30 / 60 / 90 셀, Off: no limit). The range is a square of source cells
## around the cell where AUTO started, not around the player.
## The start point is taken again (TWILIGHT rule; the original text only says
## "시작 지점") when AUTO is switched on, on another map or floor, after a jump
## inside a map (teleport, revival, schedule return) and where a walk by hand
## during AUTO ends.
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
## A step no walk makes between two AUTO ticks.
const JUMP_CELLS: int = 15
## A target being fought may cross the edge this far before it is dropped, so
## AUTO does not turn back and forth there.
const EDGE_CELLS: int = 5
var start: Vector2i
var map_id: String = ""
var radius: int = 0
var _last: Vector2i
var _revision: int = -1

func clear() -> void: map_id = ""

## True when the range is a new one.
func tick(cell: Vector2i, map: String, by_hand: bool) -> bool:
	var fresh: bool = false
	if _revision != Prefs.revision:
		_revision = Prefs.revision
		fresh = radius != Prefs.search_radius_cells()
		radius = Prefs.search_radius_cells()
	if by_hand or map != map_id or distance(cell, _last) > JUMP_CELLS:
		start = cell
		map_id = map
		fresh = true
	_last = cell
	return fresh

static func distance(a: Vector2i, b: Vector2i) -> int:
	var away: Vector2i = (a - b).abs()
	return maxi(away.x, away.y)

func allows(cell: Vector2i, slack: int = 0) -> bool:
	return radius <= 0 or map_id.is_empty() or distance(cell, start) <= radius + slack

## A roaming step stays inside, or at least leads back.
func allows_step(from: Vector2i, to: Vector2i) -> bool:
	return allows(to) or distance(to, start) < distance(from, start)

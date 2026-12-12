extends RefCounted

# Connected landscape UI baseline. These are project layout choices informed
# by LineageM screen density, not claims of measured original pixel dimensions.
const BASE = Vector2(1280,720)
const SHELF = Rect2(890,82,378,508)
const CHARACTER = Rect2(12,82,378,610)
const SLOT = Vector2(72,72)
const BAG_COLUMNS = 4
const QUICK_GROUP_SIZE = 5
const QUICK_PAGE_COUNT = 5
const QUICK_CAPACITY = 50
const QUICK_Y = 612.0
const QUICK_SIZE = 62.0
const QUICK_GAP = 5.0
const MOUSE_DRAG_DISTANCE = 8.0
const TOUCH_SCROLL_DISTANCE = 10.0
const TOUCH_HOLD_SECONDS = 2.0 # pick up bag items and quick slots
const DETAIL_HOLD_SECONDS = 0.30 # existing detail / skill gestures
const AUTO_DISTANCE = 28.0
## A slight pull on a quick slot (a quarter of its size) already switches
## AUTO while the finger moves: the bottom-row slots leave little room below
## them and a touch that slides off the screen edge is canceled.
const AUTO_PULL_DISTANCE = 16.0
const QUICK_PAGE_SWIPE_DISTANCE = 42.0
const TOUCH_PREVIEW_OFFSET = Vector2(0,-62)

static func quick_index(visible_index: int, pages: Array) -> int:
	var group: int = visible_index / QUICK_GROUP_SIZE
	return clampi(int(pages[group]),0,QUICK_PAGE_COUNT-1)*10+visible_index

static func quick_x(index: int) -> float:
	return (456.0 if index < 5 else 928.0)+(index%5)*(QUICK_SIZE+QUICK_GAP)

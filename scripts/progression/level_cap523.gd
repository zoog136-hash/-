extends RefCounted
## The highest character level: the last row of the original Experience table
## (Level 1-160). A character at it keeps gaining experience but no level, and
## a save that is already higher stays as it is.
const MAX_LEVEL := 160

static func open(level: int) -> bool:
	return level < MAX_LEVEL

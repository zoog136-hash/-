extends RefCounted
## The save file as text, without the one value that is new in every save: the
## time the offline reward's mark was written ("offline_reward523".mark.at).
## For tests that save again and want everything else to be the same bytes.
static func text(path: String) -> String:
	return RegEx.create_from_string("(\"offline_reward523\":\\{[^\\n]*?\"mark\":\\{\"at\":)[0-9.]+").sub(FileAccess.get_file_as_string(path), "${1}0", true)

extends RefCounted
## "Already accepted" memo for pure checks of save state.
##
## Every save ran each subsystem's full validator over its whole state, even
## when only one or two values elsewhere had changed. A validator here is a
## pure function of its arguments (and of the verified original data, which
## changes only with the definitions generation): when the serialized
## arguments are byte-for-byte the ones it last accepted, the answer is the
## same acceptance and the validator is not run again. Any difference, any
## rejection or a new definitions generation runs it as before. Serializing and
## hashing is native code; the validators walk the same data in script.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

## name -> [definitions generation, SHA-256 of the accepted arguments]
static var _accepted: Dictionary = {}
static var hits: int = 0
static var runs: int = 0

static func digest(arguments: Array) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(arguments))
	return context.finish()

## Runs `check` (returns "" when the arguments are acceptable, else the
## problem) unless the same arguments were accepted last time under `name`.
## A check whose last run took less than this is simply run again: hashing
## its arguments would cost about as much (small states, PC: tens of us).
## Long-played saves grow some states (ledgers, histories) until their
## script validator costs milliseconds; those switch to the memo by themselves.
const MEMO_FROM_USEC := 1000
## name -> last measured validator time (usec)
static var _cost: Dictionary = {}

static func problem(name: String, arguments: Array, check: Callable) -> String:
	var key: Array = []
	if int(_cost.get(name, MEMO_FROM_USEC)) >= MEMO_FROM_USEC:
		key = [SOURCE.cache_generation(), digest(arguments)]
		if _accepted.get(name) == key:
			hits += 1
			return ""
	runs += 1
	var started: int = Time.get_ticks_usec()
	var found: Variant = check.call()
	_cost[name] = Time.get_ticks_usec() - started
	var text: String = found if found is String else ("" if found == true or (found is Dictionary and (found as Dictionary).is_empty()) else str(found))
	if text.is_empty() and not key.is_empty(): _accepted[name] = key
	else: _accepted.erase(name)
	return text

static func clear() -> void:
	_accepted.clear()
	_cost.clear()

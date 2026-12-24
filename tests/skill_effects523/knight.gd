extends RefCounted
const JOB := "기사"

func run(t) -> void:
	t.arrange(["쇼크 스턴"], "양손검")
	var target = t.spawn(Vector2(40, 0))
	t.check(t.cast("쇼크 스턴", target), "쇼크 스턴 is cast")
	t.check(t.reuse("쇼크 스턴") > 0.0, "and starts its reuse time")

extends RefCounted
## The written tasks of one night, done in order. Knows nothing about nodes: Camp feeds it facts and reads the current one.

signal changed()
signal finished(task: Dictionary)

const SLEEP := {id = &"sleep", type = &"sleep", site = &"dugout", text = "Shut the hatch. Lie down."}

var list: Array[Dictionary] = []
var at := 0
var skipped: Array[StringName] = []


func setup(tasks: Array) -> void:
	list.clear()
	skipped.clear()
	at = 0
	for t: Dictionary in tasks:
		var d := t.duplicate()
		d.progress = 0.0
		d.goal = float(d.get("goal", 1.0))
		d.done = false
		list.append(d)
	changed.emit()


func current() -> Dictionary:
	return list[at] if at < list.size() else {}


## All written tasks behind us, counting those that lost their point.
func complete() -> bool:
	return at >= list.size()


## Everything done that could be done.
func achieved() -> bool:
	return complete() and skipped.is_empty()


func has(id: StringName) -> bool:
	return list.any(func(t: Dictionary) -> bool: return t.id == id)


## Something happened: add to the current task if it is of this type (and `match` agrees).
func add(type: StringName, amount := 1.0, matching := {}) -> void:
	# Work done ahead of its turn counts too: whoever eats before reaching the mast has eaten.
	for i in range(at, list.size()):
		var t := list[i]
		if t.type == type and not t.done and _matches(t, matching):
			_mark(i, float(t.progress) + amount)
			return


## State rather than event: progress is exactly this. Only for the current task.
func put(type: StringName, progress: float, matching := {}) -> void:
	var t := current()
	if not t.is_empty() and t.type == type and _matches(t, matching):
		_mark(at, progress)


func finish(id: StringName) -> void:
	for i in range(at, list.size()):
		if list[i].id == id and not list[i].done:
			_mark(i, list[i].goal)


## The task has lost its point, for example because the machine left. Neither done nor failed.
func skip(id: StringName) -> void:
	for i in range(at, list.size()):
		if list[i].id == id and not list[i].done:
			list[i].done = true
			skipped.append(id)
	_advance()


func objective() -> Dictionary:
	var t: Dictionary = current() if not complete() else SLEEP
	return {
		id = t.id, text = t.text, done = false, progress = float(t.get("progress", 0.0)), goal = float(t.get("goal", 1.0)),
		site = t.get("site", &""),
	}


func _matches(t: Dictionary, m: Dictionary) -> bool:
	for k: String in m:
		if t.has(k) and t[k] != m[k]:
			return false
	return true


func _mark(i: int, progress: float) -> void:
	var t := list[i]
	progress = clampf(progress, 0.0, t.goal)
	if is_equal_approx(progress, t.progress) and progress < t.goal:
		return
	t.progress = progress
	if progress >= t.goal - 0.001 and not t.done:
		t.done = true
		finished.emit(t)
	if i == at:
		_advance()
		changed.emit()


func _advance() -> void:
	var before := at
	while at < list.size() and list[at].done:
		at += 1
	if at != before:
		changed.emit()

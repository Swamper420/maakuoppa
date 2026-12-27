extends RefCounted
## The campaign file. Written whole to a temporary file and then renamed, with the previous good one kept beside it.

const VERSION := 1
const REAL := "user://campaign.json"
const TEST := "user://campaign_test.json"


## Test runs never touch the real campaign: --fresh-settings, and --night, which starts in the middle.
static func path() -> String:
	if Game.has_arg("bot"):
		return "user://campaign_bot_%d.json" % OS.get_process_id()
	return TEST if Game.has_arg("fresh-settings") or Game.has_arg("night") else REAL


static func exists(at := path()) -> bool:
	return not read(at).is_empty()


static func write(data: Dictionary, at := path()) -> bool:
	var body := JSON.stringify(JSON.from_native(data))
	var f := FileAccess.open(at + ".tmp", FileAccess.WRITE)
	if f == null:
		push_error("campaign not saved: " + error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify({version = VERSION, sum = body.md5_text(), body = body}))
	f.flush()
	var err := f.get_error()
	f.close()
	if err != OK:
		push_error("campaign not saved: " + error_string(err))
		return false
	if not _read_one(at).is_empty():      # never let a damaged file replace a good backup
		if FileAccess.file_exists(at + ".bak"):
			err = DirAccess.remove_absolute(at + ".bak")
			if err != OK:
				push_error("campaign backup not removed: " + error_string(err))
				return false
		err = DirAccess.rename_absolute(at, at + ".bak")
		if err != OK:
			push_error("campaign backup not saved: " + error_string(err))
			return false
	elif FileAccess.file_exists(at):
		err = DirAccess.remove_absolute(at)
		if err != OK:
			push_error("campaign file not replaced: " + error_string(err))
			return false
	err = DirAccess.rename_absolute(at + ".tmp", at)
	if err != OK:
		push_error("campaign not moved into place: " + error_string(err))
		return false
	return true


## The saved campaign, the backup when the file is damaged, or {}.
static func read(at := path()) -> Dictionary:
	var d := _read_one(at)
	return d if not d.is_empty() else _read_one(at + ".bak")


static func erase(at := path()) -> void:
	for p: String in [at, at + ".bak", at + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


static func _read_one(at: String) -> Dictionary:
	if not FileAccess.file_exists(at):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(at)) != OK or not parser.data is Dictionary:
		return {}
	var wrap: Dictionary = parser.data
	var body := str(wrap.get("body", ""))
	if body == "" or str(wrap.get("sum", "")) != body.md5_text() or int(wrap.get("version", 0)) > VERSION:
		return {}
	if parser.parse(body) != OK:
		return {}
	var d: Variant = JSON.to_native(parser.data)
	return _migrate(d, int(wrap.version)) if d is Dictionary else {}


static func _migrate(d: Dictionary, _from: int) -> Dictionary:
	return d

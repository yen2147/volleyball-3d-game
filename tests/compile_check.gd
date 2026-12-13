extends Node
## Loads every script so parse/compile errors show up in CI output.

func _ready() -> void:
	var bad := 0
	for path in _scan("res://scripts") + _scan("res://tests"):
		var s = load(path)
		if s == null or (s is GDScript and not (s as GDScript).can_instantiate()):
			print("FAIL ", path)
			bad += 1
	print("compile check done, failures: ", bad)
	get_tree().quit(1 if bad > 0 else 0)

func _scan(dir: String) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for sub in d.get_directories():
		out.append_array(_scan(dir + "/" + sub))
	return out

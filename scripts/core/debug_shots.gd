extends Node
## Developer tool: `-- shots <dir> [scene] [human]` boots straight into a match,
## captures screenshots at fixed times and quits. Used by tools/screenshots.sh.

var dir := "/tmp/shots"
var times := [1.5, 4.0, 6.0, 8.0, 10.0, 12.5, 15.0, 18.0]
var t := 0.0
var idx := 0
var what := "match"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[1] if args.size() > 1 else dir
	what = args[2] if args.size() > 2 else "match"
	DirAccess.make_dir_recursive_absolute(dir)
	Save.disabled = true
	await get_tree().process_frame
	await get_tree().process_frame
	if what == "match" or what == "human":
		var cfg := {"home": Save.my_team, "away": DB.team("steel"), "human": 0 if what == "human" else -1, "difficulty": 1,
			"sets_to_win": 1, "points": 15, "arena": int(args[3]) if args.size() > 3 else 1, "seed": 5, "first_serve": 1}
		Game.start_match(cfg, func(_r): pass)
	elif what.ends_with(".gd"):
		Game.goto("res://scripts/ui/screens/" + what)
		times = [1.0, 2.0]

func _process(delta: float) -> void:
	t += delta
	if idx < times.size() and t >= times[idx]:
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%02d.png" % [dir, idx])
		print("shot ", idx)
		idx += 1
		if idx >= times.size():
			get_tree().quit()

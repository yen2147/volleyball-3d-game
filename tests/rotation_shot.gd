extends Node
## Dev screenshot: rotation mini-map in a real match (bot plays the human side).
## xvfb-run godot --rendering-driver opengl3 --path . -- uitest rotation_shot <dir> [touch]
func _ready() -> void:
	Save.disabled = true
	var args := OS.get_cmdline_user_args()
	var out := args[2] if args.size() > 2 else "/tmp/rotation"
	Game.is_touch = args.size() > 3 and args[3] == "touch"
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(0.3).timeout
	Game.goto("res://scripts/ui/screens/quick_screen.gd")
	await get_tree().create_timer(0.3).timeout
	Game.current.call("_start")
	await get_tree().create_timer(0.6).timeout
	var ms = Game.current
	var picked := false
	for b in ms.hud.find_children("*", "Button", true, false):
		var tx := (b as Button).text
		if not picked and tx.begins_with("主攻"):
			(b as Button).emit_signal("pressed")
			picked = true
	if not picked:
		for b in ms.hud.find_children("*", "Button", true, false):
			print("button: ", (b as Button).text)
	await get_tree().create_timer(0.2).timeout
	var m: Match = ms.match_node
	m.bot_human = true
	m.speed = 2.0
	ms.base_speed = 2.0
	for i in 4:
		await get_tree().create_timer(5.0).timeout
		get_viewport().get_texture().get_image().save_png("%s/rot%d.png" % [out, i])
	get_tree().quit()

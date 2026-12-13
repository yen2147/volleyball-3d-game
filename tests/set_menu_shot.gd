extends Node
## Dev screenshot: training set drill with the set call menu open.
## xvfb-run godot --rendering-driver opengl3 --path . -- uitest set_menu_shot <out.png> [touch]
func _ready() -> void:
	Save.disabled = true
	var args := OS.get_cmdline_user_args()
	var out := args[2] if args.size() > 2 else "/tmp/set_menu.png"
	Game.is_touch = args.size() > 3 and args[3] == "touch"
	await get_tree().create_timer(0.3).timeout
	Game.goto("res://scripts/ui/screens/training_screen.gd")
	await get_tree().create_timer(0.3).timeout
	Game.current.call("_launch", "set")
	await get_tree().create_timer(1.0).timeout
	var ms = Game.current
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_intro.png"))
	_press(ms.hud, "開始")
	var m: Match = ms.match_node
	for i in 300:
		await get_tree().process_frame
		if m.set_window() and m.time > 0.6:
			break
	m.human_set_pick("quick_c")
	await get_tree().create_timer(0.25).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()

func _press(n: Node, t: String) -> void:
	if n is Button and n.text == t:
		n.emit_signal("pressed")
		return
	for c in n.get_children():
		_press(c, t)

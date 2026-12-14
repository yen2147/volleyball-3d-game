extends Node
## Dev screenshot: a special move in a real match (bot plays the human side).
## xvfb-run godot --rendering-driver opengl3 --path . -- uitest special_shot <dir> [count]
func _ready() -> void:
	Save.disabled = true
	var args := OS.get_cmdline_user_args()
	var out := args[2] if args.size() > 2 else "/tmp/special"
	var want := int(args[3]) if args.size() > 3 else 3
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(0.3).timeout
	Game.goto("res://scripts/ui/screens/quick_screen.gd")
	await get_tree().create_timer(0.3).timeout
	Game.current.call("_start")
	await get_tree().create_timer(0.6).timeout
	var ms = Game.current
	for b in ms.hud.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("全隊"):
			(b as Button).emit_signal("pressed")
	await get_tree().create_timer(0.2).timeout
	var m: Match = ms.match_node
	m.bot_human = true
	m.speed = 2.0
	ms.base_speed = 2.0
	m.combos[0] = {"s_mb": 2, "s_oh": 1, "s_opp": 1}
	var got := [0]
	var shoot := [false]
	m.game_event.connect(func(k, info):
		if k == "special":
			shoot[0] = true)
	var t0 := Time.get_ticks_msec()
	while got[0] < want and Time.get_ticks_msec() - t0 < 240000:
		m.spirit[0] = maxf(m.spirit[0], 99.0) if got[0] < want else m.spirit[0]
		m.spirit_add(0, 2.0)
		await get_tree().process_frame
		if shoot[0]:
			shoot[0] = false
			await get_tree().create_timer(0.35).timeout
			get_viewport().get_texture().get_image().save_png("%s/sp%d.png" % [out, got[0]])
			got[0] += 1
	get_tree().quit()

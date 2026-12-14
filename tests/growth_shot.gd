extends Node
## Dev screenshot of 球員養成: every tab.
## xvfb-run godot --rendering-driver opengl3 --path . -- uitest growth_shot <dir>
func _ready() -> void:
	Save.disabled = true
	var args := OS.get_cmdline_user_args()
	var out := args[2] if args.size() > 2 else "/tmp/growth"
	DirAccess.make_dir_recursive_absolute(out)
	Save.data["coins"] = 1500
	await get_tree().create_timer(0.3).timeout
	Game.goto("res://scripts/ui/screens/growth_screen.gd")
	for i in 4:
		await get_tree().create_timer(0.6).timeout
		Game.current.call("_set_tab", i)
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png("%s/tab%d.png" % [out, i])
	var g = Game.current
	g.call("_cut_in", g.call("_combo_cast", "s_oh"), "天墜流星 Lv.1", "組合技解鎖！", Color("ff7a1a"))
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png("%s/cutin_combo.png" % out)
	get_tree().quit()

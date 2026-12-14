extends Node3D
## Dev screenshot: one athlete in each action pose, side view, with the floor.
## xvfb-run godot --rendering-driver opengl3 --path . -- uitest pose_shot <out.png>
const ACTIONS := ["dive", "dig", "pass", "land", "set", "block", "serve_ready", "sad"]
func _ready() -> void:
	Save.disabled = true
	var args := OS.get_cmdline_user_args()
	var out := args[2] if args.size() > 2 else "/tmp/pose.png"
	await get_tree().process_frame
	if Game.current:
		Game.current.queue_free()
		Game.current = null
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 10)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.6, 0.5, 0.6)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	floor.material_override = fm
	add_child(floor)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-50, 30, 0)
	add_child(l)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.03, 10)
	cam.fov = 45
	add_child(cam)
	cam.make_current()
	var td: TeamData = DB.team("academy")
	var ath: Array = []
	for i in ACTIONS.size():
		var a := Athlete.new()
		add_child(a)
		a.setup(td.players[i], 0, 1, Color(0.9, 0.5, 0.1), Color(0.1, 0.1, 0.3))
		a.pos = Vector3(-7.5 + i * 2.1, 0, 0)
		a.yaw = PI / 2
		ath.append(a)
	var tsec := float(args[3]) if args.size() > 3 else 0.5
	for i in ACTIONS.size():
		(ath[i] as Athlete).start_action(ACTIONS[i], 3.0)
	for f in int(tsec * 60):
		for a in ath:
			(a as Athlete).action_t = float(f) / 60.0
		await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()

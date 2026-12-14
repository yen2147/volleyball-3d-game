class_name Athlete
extends Node3D
## One player on court: movement/jump physics plus a procedurally built and
## procedurally animated low-poly body.

const SKIN := [Color(0.98, 0.83, 0.68), Color(0.90, 0.70, 0.52), Color(0.72, 0.50, 0.34), Color(0.45, 0.30, 0.20)]
const HAIR := [Color(0.08, 0.07, 0.07), Color(0.30, 0.18, 0.10), Color(0.62, 0.45, 0.22), Color(0.85, 0.30, 0.20)]

var data: PlayerData
var team_idx := 0
var s := 1                       # court side (+1 home / -1 away)
var role := "OH"
var match_ref: Node = null

# --- physical state ---
var pos := Vector3.ZERO          # y = height of feet above floor
var vel := Vector3.ZERO          # horizontal velocity
var yaw := 0.0
var face_point := Vector3.ZERO
var airborne := false
var vy := 0.0
var air_vel := Vector3.ZERO
var jump_h := 0.0                # height of the current jump
var jump_t0 := 0.0
var aura_t := 0.0                # special-move aura (visual)
var aura_col := Color.WHITE
var stun := 0.0                  # cannot move (landing / dive recovery)
var target := Vector3.ZERO
var urgency := 1.0               # 0.6 walk .. 1 run
var hold_until := -1.0           # approach: wait at target until this time

# --- gameplay state ---
var plan: Dictionary = {}        # current contact plan (set by TeamAI/Match)
var action := ""
var action_t := 0.0
var action_dur := 0.0
var human := false
var active := false
var block_info: Dictionary = {}  # active block jump {t_cross}
var touched_at := -10.0

# --- visuals ---
var visual := true
var _root: Node3D
var _j := {}                     # joint name -> Node3D
var _cur := {}                   # joint -> current euler (deg)
var _crouch := 0.0
var _pitch := 0.0
var _run_phase := 0.0
var _ring: MeshInstance3D
var _arrow: MeshInstance3D
var _scale := 1.0
var _mats := {}

func setup(p: PlayerData, tidx: int, side: int, c1: Color, c2: Color, show := true) -> void:
	data = p
	team_idx = tidx
	s = side
	role = p.role
	visual = show
	_scale = p.height / 190.0
	if visual:
		_build_body(c1, c2)

# ---------------------------------------------------------------- physics ---

func reach_stand() -> float:
	return data.reach_stand()

func max_speed() -> float:
	return data.run_speed()

func hand_height() -> float:
	return reach_stand() + pos.y

func ground_pos() -> Vector3:
	return Vector3(pos.x, 0.0, pos.z)

func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

func set_target(p: Vector3, urg := 1.0) -> void:
	target = Vector3(p.x, 0.0, p.z)
	urgency = urg

func teleport(p: Vector3) -> void:
	pos = Vector3(p.x, 0.0, p.z)
	target = pos
	vel = Vector3.ZERO
	airborne = false
	vy = 0.0
	stun = 0.0

func jump(height: float, fwd := Vector3.ZERO) -> void:
	if airborne:
		return
	airborne = true
	jump_h = height
	vy = sqrt(2.0 * VB.GRAVITY * height)
	air_vel = fwd
	vel = Vector3.ZERO

func time_to_apex(height: float) -> float:
	return sqrt(2.0 * height / VB.GRAVITY)

## Estimated time to run to a point (with reaction already accounted by caller).
func time_to_reach(p: Vector3, reach := 0.0) -> float:
	var d := maxf(0.0, Vector2(p.x - pos.x, p.z - pos.z).length() - reach)
	var sp := max_speed()
	var t := d / sp + 0.18 * minf(1.0, d)  # accel ramp
	if airborne:
		t += maxf(0.0, (vy + sqrt(maxf(0.0, vy * vy + 2.0 * VB.GRAVITY * pos.y))) / VB.GRAVITY)
	return t + stun

func physics_step(dt: float, now: float) -> void:
	if stun > 0.0:
		stun -= dt
	if airborne:
		vy -= VB.GRAVITY * dt
		pos.y += vy * dt
		pos.x += air_vel.x * dt
		pos.z += air_vel.z * dt
		if pos.y <= 0.0:
			pos.y = 0.0
			airborne = false
			vy = 0.0
			if action != "dive":
				stun = maxf(stun, 0.12)
			if action == "block" or action == "spike" or action == "jump" or action == "tip" or action == "jump_serve":
				start_action("land", 0.25)
	else:
		var to := target - Vector3(pos.x, 0.0, pos.z)
		to.y = 0.0
		var dist := to.length()
		var desired := Vector3.ZERO
		if stun <= 0.0 and dist > 0.03 and now >= hold_until:
			var sp := max_speed() * urgency
			sp = minf(sp, dist * 5.0 + 0.3)
			desired = to / dist * sp
		var acc := 16.0 if desired.length() > vel.length() else 22.0
		vel = vel.move_toward(desired, acc * dt)
		pos.x += vel.x * dt
		pos.z += vel.z * dt
	# facing
	var fp := face_point - Vector3(pos.x, 0.0, pos.z)
	fp.y = 0.0
	if fp.length() > 0.2:
		var want := atan2(-fp.x, -fp.z)
		yaw = lerp_angle(yaw, want, clampf(dt * 9.0, 0.0, 1.0))
	if action != "":
		action_t += dt
		if action_dur > 0.0 and action_t >= action_dur and not airborne:
			action = ""

func start_action(a: String, dur := 0.6) -> void:
	action = a
	action_t = 0.0
	action_dur = dur

func busy() -> bool:
	return airborne or stun > 0.0 or action == "dive"

# ---------------------------------------------------------------- visuals ---

func _mat(key: String, c: Color, rough := 0.7) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	_mats[key] = m
	return m

func _capsule(r: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 10
	cm.rings = 3
	mi.mesh = cm
	mi.material_override = mat
	return mi

func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	return mi

func _sphere(r: float, mat: Material, seg := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = seg / 2
	mi.mesh = sm
	mi.material_override = mat
	return mi

func _joint(parent: Node3D, jname: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = jname
	n.position = at
	parent.add_child(n)
	_j[jname] = n
	_cur[jname] = Vector3.ZERO
	return n

func _build_body(c1: Color, c2: Color) -> void:
	var skin: Color = SKIN[data.skin % SKIN.size()]
	var hair: Color = HAIR[data.hair_color % HAIR.size()]
	var m_jersey := _mat("jersey", c1, 0.8)
	var m_trim := _mat("trim", c2, 0.8)
	var m_skin := _mat("skin", skin, 0.6)
	var m_hair := _mat("hair", hair, 0.9)
	var m_shoe := _mat("shoe", Color(0.95, 0.95, 0.95).lerp(c2, 0.3), 0.5)
	var m_sock := _mat("sock", Color(0.96, 0.96, 0.96), 0.9)
	var m_pad := _mat("pad", Color(0.12, 0.12, 0.14), 0.9)
	_root = Node3D.new()
	_root.scale = Vector3.ONE * _scale
	add_child(_root)
	var pelvis := _joint(_root, "pelvis", Vector3(0, 0.98, 0))
	var shorts := _box(Vector3(0.36, 0.2, 0.22), m_trim)
	shorts.position = Vector3(0, -0.02, 0)
	pelvis.add_child(shorts)
	var torso := _joint(pelvis, "torso", Vector3(0, 0.06, 0))
	var chest := _capsule(0.18, 0.62, m_jersey)
	chest.position = Vector3(0, 0.27, 0)
	chest.scale = Vector3(1.0, 1.0, 0.72)
	torso.add_child(chest)
	var collar := _box(Vector3(0.2, 0.03, 0.12), m_trim)
	collar.position = Vector3(0, 0.55, 0)
	torso.add_child(collar)
	# side stripes
	for sx in [-1.0, 1.0]:
		var st := _box(Vector3(0.025, 0.42, 0.18), m_trim)
		st.position = Vector3(sx * 0.165, 0.25, 0)
		torso.add_child(st)
	var neck := _joint(torso, "head", Vector3(0, 0.6, 0))
	var head := _sphere(0.115, m_skin)
	head.position = Vector3(0, 0.12, 0)
	head.scale = Vector3(0.92, 1.05, 1.0)
	neck.add_child(head)
	var hair_m := _sphere(0.122, m_hair, 10)
	var hs: Vector3 = [Vector3(1.0, 0.62, 1.05), Vector3(1.04, 0.8, 1.1), Vector3(0.98, 0.5, 1.0), Vector3(1.08, 0.9, 1.12)][data.hair % 4]
	hair_m.scale = hs
	hair_m.position = Vector3(0, 0.17, 0.015)
	neck.add_child(hair_m)
	# number labels
	for side in [1, -1]:
		var lbl := Label3D.new()
		lbl.text = str(data.number)
		lbl.font_size = 64
		lbl.pixel_size = 0.0032
		lbl.modulate = c2
		lbl.outline_size = 8
		lbl.outline_modulate = c1.darkened(0.2)
		lbl.position = Vector3(0, 0.3, 0.135 * side)
		lbl.rotation.y = 0.0 if side == 1 else PI
		lbl.no_depth_test = false
		lbl.shaded = false
		lbl.double_sided = false
		torso.add_child(lbl)
	for side in ["l", "r"]:
		var sx := -1.0 if side == "l" else 1.0
		var sh := _joint(torso, "sh_" + side, Vector3(sx * 0.23, 0.5, 0))
		var sleeve := _capsule(0.062, 0.16, m_jersey)
		sleeve.position = Vector3(0, -0.06, 0)
		sh.add_child(sleeve)
		var ua := _capsule(0.05, 0.3, m_skin)
		ua.position = Vector3(0, -0.15, 0)
		sh.add_child(ua)
		var el := _joint(sh, "el_" + side, Vector3(0, -0.3, 0))
		var fa := _capsule(0.045, 0.28, m_skin)
		fa.position = Vector3(0, -0.14, 0)
		el.add_child(fa)
		var hand := _sphere(0.052, m_skin, 8)
		hand.position = Vector3(0, -0.3, 0)
		el.add_child(hand)
		var hip := _joint(pelvis, "hip_" + side, Vector3(sx * 0.1, -0.05, 0))
		var th := _capsule(0.08, 0.46, m_skin)
		th.position = Vector3(0, -0.22, 0)
		hip.add_child(th)
		var th_short := _capsule(0.088, 0.2, m_trim)
		th_short.position = Vector3(0, -0.07, 0)
		hip.add_child(th_short)
		var kn := _joint(hip, "kn_" + side, Vector3(0, -0.45, 0))
		if role == "MB" or role == "OH":
			var pad := _capsule(0.07, 0.14, m_pad)
			pad.position = Vector3(0, 0.0, -0.02)
			kn.add_child(pad)
		var sh_m := _capsule(0.062, 0.44, m_skin)
		sh_m.position = Vector3(0, -0.2, 0)
		kn.add_child(sh_m)
		var sock := _capsule(0.066, 0.16, m_sock)
		sock.position = Vector3(0, -0.36, 0)
		kn.add_child(sock)
		var shoe := _box(Vector3(0.11, 0.08, 0.27), m_shoe)
		shoe.position = Vector3(0, -0.47, -0.05)
		kn.add_child(shoe)
	for c in _all_meshes(_root):
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# selection ring + arrow
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.52
	tm.rings = 24
	tm.ring_segments = 4
	_ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1.0, 0.86, 0.2)
	_ring.material_override = rm
	_ring.scale = Vector3(1, 0.15, 1)
	_ring.position.y = 0.02
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)
	_arrow = MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.28, 0.3, 0.06)
	_arrow.mesh = pm
	_arrow.material_override = rm
	_arrow.rotation.z = PI
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.visible = false
	add_child(_arrow)

func _all_meshes(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is MeshInstance3D:
			out.append(c)
		out.append_array(_all_meshes(c))
	return out

func set_ring(on: bool, col := Color(1.0, 0.86, 0.2)) -> void:
	if not visual:
		return
	_ring.visible = on
	_arrow.visible = on and human
	(_ring.material_override as StandardMaterial3D).albedo_color = col

func _process(delta: float) -> void:
	if not visual:
		return
	position = Vector3(pos.x, 0.0, pos.z)
	_root.position.y = pos.y
	_root.rotation.y = yaw
	if _arrow.visible:
		_arrow.position = Vector3(0, pos.y + data.height / 100.0 + 0.45 + sin(Time.get_ticks_msec() * 0.008) * 0.06, 0)
		_arrow.rotation.y += delta * 2.0
	_animate(delta)

func _pose() -> Dictionary:
	# Base pose in degrees. Positive X on shoulders/hips swings limbs forward.
	var p := {"torso": Vector3(-12, 0, 0), "head": Vector3(5, 0, 0),
		"sh_l": Vector3(35, 0, -8), "el_l": Vector3(55, 0, 0), "sh_r": Vector3(35, 0, 8), "el_r": Vector3(55, 0, 0),
		"hip_l": Vector3(28, 0, -4), "kn_l": Vector3(-48, 0, 0), "hip_r": Vector3(28, 0, 4), "kn_r": Vector3(-48, 0, 0),
		"crouch": 0.13, "pitch": 0.0}
	var spd := Vector2(vel.x, vel.z).length()
	var a := action
	var t := action_t
	match a:
		"pass", "dig":
			p["torso"] = Vector3(-28, 0, 0)
			p["sh_l"] = Vector3(62, 0, 12)
			p["sh_r"] = Vector3(62, 0, -12)
			p["el_l"] = Vector3(4, 0, 0)
			p["el_r"] = Vector3(4, 0, 0)
			p["crouch"] = 0.22
			p["hip_l"] = Vector3(40, 0, -10)
			p["hip_r"] = Vector3(40, 0, 10)
			p["kn_l"] = Vector3(-70, 0, 0)
			p["kn_r"] = Vector3(-70, 0, 0)
			if t > 0.25:
				p["sh_l"].x = 80
				p["sh_r"].x = 80
				p["crouch"] = 0.12
		"set":
			p["torso"] = Vector3(4, 0, 0)
			p["head"] = Vector3(-25, 0, 0)
			p["sh_l"] = Vector3(165, 0, -22)
			p["sh_r"] = Vector3(165, 0, 22)
			p["el_l"] = Vector3(55, 0, 0)
			p["el_r"] = Vector3(55, 0, 0)
			p["crouch"] = 0.1 if t < 0.2 else 0.02
			if t > 0.2:
				p["el_l"].x = 10
				p["el_r"].x = 10
		"spike", "tip":
			if t < action_dur * 0.5 or a == "spike" and plan.get("hit_done", false) == false:
				p["torso"] = Vector3(18, 0, 0)
				p["sh_r"] = Vector3(195, 0, 15)
				p["el_r"] = Vector3(95, 0, 0)
				p["sh_l"] = Vector3(150, 0, -10)
				p["el_l"] = Vector3(10, 0, 0)
			else:
				p["torso"] = Vector3(-30, 0, 0)
				p["sh_r"] = Vector3(55, 0, -5)
				p["el_r"] = Vector3(10, 0, 0)
				p["sh_l"] = Vector3(30, 0, -10)
			p["hip_l"] = Vector3(20, 0, -5)
			p["hip_r"] = Vector3(-10, 0, 5)
			p["kn_l"] = Vector3(-60, 0, 0)
			p["kn_r"] = Vector3(-40, 0, 0)
			p["crouch"] = 0.0
		"swing":
			p["torso"] = Vector3(-30, 0, 0)
			p["sh_r"] = Vector3(50, 0, -5)
			p["el_r"] = Vector3(10, 0, 0)
			p["sh_l"] = Vector3(30, 0, -10)
			p["crouch"] = 0.0
		"block":
			p["torso"] = Vector3(-6, 0, 0)
			p["sh_l"] = Vector3(172, 0, -8)
			p["sh_r"] = Vector3(172, 0, 8)
			p["el_l"] = Vector3(0, 0, 0)
			p["el_r"] = Vector3(0, 0, 0)
			p["head"] = Vector3(-10, 0, 0)
			p["hip_l"] = Vector3(6, 0, -4)
			p["hip_r"] = Vector3(6, 0, 4)
			p["kn_l"] = Vector3(-12, 0, 0)
			p["kn_r"] = Vector3(-12, 0, 0)
			p["crouch"] = 0.0
		"serve_toss":
			p["torso"] = Vector3(8, 0, 0)
			p["head"] = Vector3(-30, 0, 0)
			p["sh_l"] = Vector3(150 if t > 0.15 else 60, 0, -5)
			p["el_l"] = Vector3(5, 0, 0)
			p["sh_r"] = Vector3(195, 0, 20)
			p["el_r"] = Vector3(100, 0, 0)
			p["crouch"] = 0.04
		"serve_ready":
			p["torso"] = Vector3(-15, 0, 0)
			p["sh_l"] = Vector3(55, 0, -5)
			p["el_l"] = Vector3(40, 0, 0)
			p["sh_r"] = Vector3(40, 0, 15)
			p["el_r"] = Vector3(70, 0, 0)
			p["hip_l"] = Vector3(25, 0, -4)
			p["hip_r"] = Vector3(-5, 0, 4)
			p["kn_l"] = Vector3(-30, 0, 0)
			p["kn_r"] = Vector3(-20, 0, 0)
			p["crouch"] = 0.06
		"dive":
			p["pitch"] = -72.0 if t < 0.9 else lerpf(-72.0, 0.0, clampf((t - 0.9) / 0.4, 0, 1))
			p["sh_l"] = Vector3(150, 0, -15)
			p["sh_r"] = Vector3(150, 0, 15)
			p["el_l"] = Vector3(0, 0, 0)
			p["el_r"] = Vector3(0, 0, 0)
			p["hip_l"] = Vector3(-10, 0, -8)
			p["hip_r"] = Vector3(-20, 0, 8)
			p["kn_l"] = Vector3(-15, 0, 0)
			p["kn_r"] = Vector3(-30, 0, 0)
			p["crouch"] = 0.04 if t < 0.9 else lerpf(0.04, 0.1, clampf((t - 0.9) / 0.4, 0, 1))
		"celebrate":
			var w := sin(t * 10.0)
			p["sh_l"] = Vector3(170, 0, -30 + w * 10)
			p["sh_r"] = Vector3(170, 0, 30 - w * 10)
			p["el_l"] = Vector3(20, 0, 0)
			p["el_r"] = Vector3(20, 0, 0)
			p["torso"] = Vector3(10, 0, 0)
			p["head"] = Vector3(-20, 0, 0)
			p["crouch"] = 0.05
		"fist":
			p["sh_r"] = Vector3(150, 0, 20)
			p["el_r"] = Vector3(120, 0, 0)
			p["sh_l"] = Vector3(20, 0, -10)
			p["el_l"] = Vector3(90, 0, 0)
			p["torso"] = Vector3(-5, 0, 0)
		"sad":
			p["torso"] = Vector3(-25, 0, 0)
			p["head"] = Vector3(30, 0, 0)
			p["sh_l"] = Vector3(10, 0, -5)
			p["sh_r"] = Vector3(10, 0, 5)
			p["el_l"] = Vector3(10, 0, 0)
			p["el_r"] = Vector3(10, 0, 0)
			p["crouch"] = 0.04
		"land":
			p["crouch"] = 0.25
			p["torso"] = Vector3(-25, 0, 0)
		"jump":
			p["sh_l"] = Vector3(150, 0, -15)
			p["sh_r"] = Vector3(150, 0, 15)
	if a == "" or a == "land" or a == "sad" or a == "fist":
		if spd > 0.4 and not airborne:
			_run_phase += spd * 2.1 * get_process_delta_time()
			var sw := sin(_run_phase)
			var amp := clampf(spd / 5.0, 0.25, 1.0)
			var fwd := forward()
			var side_move := absf(Vector2(fwd.x, fwd.z).normalized().dot(Vector2(vel.x, vel.z).normalized()))
			if side_move > 0.5:
				p["hip_l"] = Vector3(15 + sw * 45 * amp, 0, -4)
				p["hip_r"] = Vector3(15 - sw * 45 * amp, 0, 4)
				p["kn_l"] = Vector3(-30 - maxf(0.0, -sw) * 70 * amp, 0, 0)
				p["kn_r"] = Vector3(-30 - maxf(0.0, sw) * 70 * amp, 0, 0)
				p["sh_l"] = Vector3(20 - sw * 40 * amp, 0, -8)
				p["sh_r"] = Vector3(20 + sw * 40 * amp, 0, 8)
				p["el_l"] = Vector3(80, 0, 0)
				p["el_r"] = Vector3(80, 0, 0)
				p["torso"] = Vector3(-14 - 8 * amp, 0, 0)
				p["crouch"] = 0.06
			else:
				# side shuffle
				p["hip_l"] = Vector3(25, 0, -12 - sw * 10)
				p["hip_r"] = Vector3(25, 0, 12 - sw * 10)
				p["crouch"] = 0.16
	if airborne and a == "":
		p["sh_l"] = Vector3(140, 0, -15)
		p["sh_r"] = Vector3(140, 0, 15)
	return p

## Pelvis-to-sole height of one leg for the current joint angles.
func _leg_depth(side: String) -> float:
	var h: float = _cur["hip_" + side].x
	var k: float = _cur["kn_" + side].x
	return 0.05 + 0.45 * cos(deg_to_rad(h)) + 0.51 * cos(deg_to_rad(h + k))

func _animate(delta: float) -> void:
	var p := _pose()
	var k := clampf(delta * (22.0 if action != "" else 12.0), 0.0, 1.0)
	for jn in _cur:
		if not p.has(jn):
			continue
		var tv: Vector3 = p[jn]
		var cv: Vector3 = _cur[jn]
		cv = cv.lerp(tv, k)
		_cur[jn] = cv
		var node: Node3D = _j[jn]
		node.rotation = Vector3(deg_to_rad(cv.x), deg_to_rad(cv.y), deg_to_rad(cv.z))
	# knees bend backward: rotation applied as given (negative = back)
	_crouch = lerpf(_crouch, p["crouch"], k)
	_pitch = lerpf(_pitch, p["pitch"], k)
	var pel: Node3D = _j["pelvis"]
	var pel_y := 0.98 - _crouch * 0.9
	if absf(_pitch) < 5.0:
		# never push the feet through the floor: the deeper the crouch, the more the knees must bend
		pel_y = maxf(pel_y, maxf(_leg_depth("l"), _leg_depth("r")) - 0.063)
	pel.position.y = pel_y
	_root.rotation.x = deg_to_rad(_pitch)
	# lying down: the body pivots on the feet, so lift it a little to keep the chest on top of the floor
	if _pitch < -5.0:
		_root.position.y = pos.y + 0.12 * absf(_pitch) / 72.0
	# torso lean: positive values in pose mean upright/back; negative leans forward
	var tor: Node3D = _j["torso"]
	tor.rotation.x = deg_to_rad(_cur["torso"].x)

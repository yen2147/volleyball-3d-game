class_name Ball
extends Node3D
## The volleyball: deterministic flight (VB.accel), collisions with the floor,
## net, tape and antennas. Player and block contacts are handled by Match.

signal hit_floor(pos: Vector3)
signal hit_net(kind: String, pos: Vector3)
signal hit_antenna(pos: Vector3)

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var spin := Vector3.ZERO
var wob := Vector4.ZERO
var t := 0.0             # match clock (set by Match)
var flying := false      # free flight under physics
var held_by: Node3D = null
var floor_hits := 0
var path := PackedVector4Array()   # predicted samples (x, y, z, t)
var path_valid := false

var _mesh: MeshInstance3D
var _shadow: MeshInstance3D
var _trail: Array[MeshInstance3D] = []
var _trail_pos: Array[Vector3] = []
var _visual_rot := Basis()
var fx_t := 0.0                # special-move glow time left (s)
var fx_color := Color.WHITE
const VISUAL_SCALE := 1.7   # drawn larger than life so it reads on small screens

func _ready() -> void:
	_build()

func _build() -> void:
	_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = VB.BALL_R
	sm.height = VB.BALL_R * 2.0
	sm.radial_segments = 24
	sm.rings = 12
	_mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _ball_texture()
	mat.roughness = 0.55
	_mesh.material_override = mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.scale = Vector3.ONE * VISUAL_SCALE
	add_child(_mesh)
	_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.6, 0.6)
	q.orientation = PlaneMesh.FACE_Y
	_shadow.mesh = q
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = _blob_texture()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(0, 0, 0, 0.55)
	_shadow.material_override = smat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_shadow.top_level = true
	for i in 5:
		var tm := MeshInstance3D.new()
		var ts := SphereMesh.new()
		ts.radius = VB.BALL_R * (0.85 - i * 0.12)
		ts.height = ts.radius * 2.0
		ts.radial_segments = 8
		ts.rings = 4
		tm.mesh = ts
		var tmat := StandardMaterial3D.new()
		tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tmat.albedo_color = Color(1, 0.95, 0.7, 0.35 - i * 0.06)
		tm.material_override = tmat
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tm.top_level = true
		tm.visible = false
		add_child(tm)
		_trail.append(tm)

static func _ball_texture() -> ImageTexture:
	# Equirectangular panels: yellow / blue / white stripes.
	var w := 128
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var cols := [Color(1.0, 0.82, 0.15), Color(0.12, 0.35, 0.85), Color(0.97, 0.97, 0.95)]
	for y in h:
		for x in w:
			var u := float(x) / w
			var v := float(y) / h
			var band := int(floor((u * 3.0 + sin(v * PI * 2.0) * 0.35) * 2.0)) % 3
			var c: Color = cols[band]
			var seam := absf(fposmod(u * 6.0 + sin(v * PI * 2.0) * 0.7, 1.0) - 0.5)
			if seam > 0.47:
				c = c.darkened(0.35)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func _blob_texture() -> ImageTexture:
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x - s / 2.0 + 0.5, y - s / 2.0 + 0.5).length() / (s / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)

func launch(p: Vector3, v: Vector3, sp := Vector3.ZERO, w := Vector4.ZERO) -> void:
	pos = p
	vel = v
	spin = sp
	wob = w
	held_by = null
	flying = true
	_recompute_path()

func hold(by: Node3D) -> void:
	held_by = by
	flying = false
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	wob = Vector4.ZERO
	path_valid = false
	floor_hits = 0

func place(p: Vector3) -> void:
	pos = p
	vel = Vector3.ZERO
	flying = false
	held_by = null
	path_valid = false

func _recompute_path() -> void:
	path = VB.simulate(pos, vel, spin, wob, t, VB.BALL_R, 6.0, 2)
	path_valid = true

## Predicted position at absolute time `at` (clamped to the path).
func predict(at: float) -> Vector3:
	if not path_valid or path.size() == 0:
		return pos
	if at <= path[0].w:
		return Vector3(path[0].x, path[0].y, path[0].z)
	for i in range(1, path.size()):
		var b := path[i]
		if b.w >= at:
			var a := path[i - 1]
			var f := (at - a.w) / maxf(b.w - a.w, 1e-5)
			return Vector3(lerpf(a.x, b.x, f), lerpf(a.y, b.y, f), lerpf(a.z, b.z, f))
	var l := path[path.size() - 1]
	return Vector3(l.x, l.y, l.z)

func landing() -> Vector4:
	if not path_valid or path.size() == 0:
		return Vector4(pos.x, pos.y, pos.z, t)
	return path[path.size() - 1]

## One physics sub-step. Returns false if ball is not in free flight.
func step(dt: float) -> void:
	if held_by != null:
		return
	if not flying:
		return
	var a := VB.accel(vel, spin, wob, t)
	vel += a * dt
	var prev := pos
	pos += vel * dt
	spin *= 1.0 - 0.05 * dt
	_collide_net(prev)
	_collide_antennas()
	if pos.y < VB.BALL_R:
		pos.y = VB.BALL_R
		if vel.y < 0.0:
			floor_hits += 1
			hit_floor.emit(pos)
			vel.y = -vel.y * 0.58
			vel.x *= 0.72
			vel.z *= 0.72
			spin *= 0.5
			wob = Vector4.ZERO
			if absf(vel.y) < 0.6:
				vel.y = 0.0
			path_valid = false
	# far walls (keep the ball inside the arena once dead)
	if absf(pos.x) > 13.0:
		pos.x = signf(pos.x) * 13.0
		vel.x = -vel.x * 0.4
	if absf(pos.z) > 19.0:
		pos.z = signf(pos.z) * 19.0
		vel.z = -vel.z * 0.4
	vel *= 1.0 - (0.6 * dt if pos.y <= VB.BALL_R + 0.01 else 0.0)

func _collide_net(prev: Vector3) -> void:
	if absf(pos.x) > VB.NET_HALF_W:
		return
	var crossed := signf(prev.z) != signf(pos.z) or absf(pos.z) < VB.BALL_R
	if not crossed:
		return
	var y := pos.y
	if y > VB.NET_H + VB.BALL_R or y < VB.NET_BOTTOM - VB.BALL_R:
		return
	var from_side := signf(prev.z)
	if from_side == 0.0:
		from_side = 1.0
	if y > VB.NET_H - 0.06:
		# tape: pop up, lose a lot of horizontal speed, may trickle over
		var keep := 0.32 if absf(vel.z) > 7.0 else 0.18
		vel.y = absf(vel.y) * 0.35 + 1.2
		vel.z *= keep
		vel.x *= 0.6
		pos.z = from_side * VB.BALL_R if absf(vel.z) < 0.8 else pos.z
		if absf(vel.z) < 0.8:
			vel.z = from_side * 0.0 + (-from_side if randf() < 0.45 else from_side) * randf_range(0.4, 1.1)
		hit_net.emit("tape", pos)
	else:
		pos.z = from_side * (VB.BALL_R + 0.01)
		vel.z = from_side * absf(vel.z) * 0.12
		vel.x *= 0.5
		vel.y *= 0.35
		spin = Vector3.ZERO
		wob = Vector4.ZERO
		hit_net.emit("net", pos)
	_recompute_path()

func _collide_antennas() -> void:
	if pos.y < VB.NET_BOTTOM or pos.y > VB.ANTENNA_TOP:
		return
	for sx in [-1.0, 1.0]:
		var d := Vector2(pos.x - sx * VB.ANTENNA_X, pos.z)
		if d.length() < VB.BALL_R + 0.02:
			var n := Vector3(d.x, 0.0, d.y).normalized()
			vel = vel.bounce(n) * 0.5
			pos += n * 0.03
			hit_antenna.emit(pos)
			_recompute_path()
			return

## Glowing coloured trail for special moves.
func set_fx(col: Color, dur: float) -> void:
	fx_color = col
	fx_t = dur

func _process(delta: float) -> void:
	global_position = pos
	if held_by != null:
		pass
	var sp := spin.length()
	if sp > 0.1:
		_visual_rot = Basis(spin / sp, sp * delta * 0.25) * _visual_rot
	elif vel.length() > 0.5:
		var ax := Vector3.UP.cross(vel).normalized()
		if ax.length() > 0.1:
			_visual_rot = Basis(ax, vel.length() * delta / VB.BALL_R * 0.3) * _visual_rot
	_mesh.basis = _visual_rot.orthonormalized().scaled(Vector3.ONE * VISUAL_SCALE)
	_shadow.global_position = Vector3(pos.x, 0.012, pos.z)
	var hgt := clampf(pos.y / 6.0, 0.0, 1.0)
	_shadow.scale = Vector3.ONE * (1.0 + hgt * 1.4)
	(_shadow.material_override as StandardMaterial3D).albedo_color.a = 0.6 - hgt * 0.35
	# speed trail for fast balls
	_trail_pos.push_front(pos)
	if _trail_pos.size() > 12:
		_trail_pos.pop_back()
	var fast := flying and vel.length() > 14.0
	if fx_t > 0.0:
		fx_t -= delta
	var fx := fx_t > 0.0
	for i in _trail.size():
		var idx := (i + 1) * 2
		_trail[i].visible = (fast or fx) and idx < _trail_pos.size()
		if _trail[i].visible:
			_trail[i].global_position = _trail_pos[idx]
			var tm := _trail[i].material_override as StandardMaterial3D
			if fx:
				tm.albedo_color = Color(fx_color, 0.75 - i * 0.12)
				_trail[i].scale = Vector3.ONE * (2.2 - i * 0.2)
			else:
				tm.albedo_color = Color(1, 0.95, 0.7, 0.35 - i * 0.06)
				_trail[i].scale = Vector3.ONE

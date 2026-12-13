class_name Arena
extends Node3D
## Builds the venue procedurally: floor, court lines, net, posts, antennas,
## stands with an animated crowd, boards, scoreboard and lighting.

var arena_cfg: Dictionary
var quality := 1
var crowd_mat: ShaderMaterial
var score_label: Label3D
var score_sub: Label3D
var excite := 0.0
var _env: WorldEnvironment

const CROWD_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform float excite = 0.0;
varying vec3 col;
vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}
void vertex() {
	float ph = INSTANCE_CUSTOM.x * 6.2831;
	float amp = 0.03 + excite * 0.22 * INSTANCE_CUSTOM.y;
	VERTEX.y += max(0.0, sin(TIME * (3.0 + excite * 6.0) + ph)) * amp;
	if (VERTEX.y > 0.55) {
		VERTEX.x += sin(TIME * 7.0 + ph) * excite * 0.05;
	}
	vec3 shirt = hsv2rgb(vec3(INSTANCE_CUSTOM.z, 0.55, 0.45 + INSTANCE_CUSTOM.w * 0.4));
	col = VERTEX.y > 0.6 ? vec3(0.86, 0.68, 0.54) * (0.8 + INSTANCE_CUSTOM.w * 0.3) : shirt;
}
void fragment() {
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
"""

func build(cfg: Dictionary, q: int) -> void:
	arena_cfg = cfg
	quality = q
	_lights()
	_floor()
	_lines()
	_net()
	_stands()
	_boards()

func _mat(c: Color, rough := 0.8, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _lights() -> void:
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = arena_cfg["wall"].darkened(0.4)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.78)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	if quality >= 1:
		env.glow_enabled = true
		env.glow_intensity = 0.6
		env.glow_bloom = 0.05
		env.glow_hdr_threshold = 1.2
	_env.environment = env
	add_child(_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 28, 0)
	sun.light_energy = 0.82 * float(arena_cfg["light"])
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 200, 0)
	fill.light_energy = 0.22
	fill.light_color = Color(0.75, 0.82, 1.0)
	add_child(fill)

func _floor() -> void:
	var free_c: Color = arena_cfg["free"]
	var court_c: Color = arena_cfg["court"]
	var wood := _wood_texture(court_c)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = free_c
	fm.roughness = 0.45
	fm.albedo_texture = _wood_texture(Color.WHITE)
	fm.uv1_scale = Vector3(8, 8, 1)
	var outer := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(34, 44)
	outer.mesh = pm
	outer.material_override = fm
	add_child(outer)
	var cm := StandardMaterial3D.new()
	cm.albedo_texture = wood
	cm.roughness = 0.35
	cm.metallic_specular = 0.35
	cm.uv1_scale = Vector3(3, 6, 1)
	var court := MeshInstance3D.new()
	var cpm := PlaneMesh.new()
	cpm.size = Vector2(9.0, 18.0)
	court.mesh = cpm
	court.material_override = cm
	court.position.y = 0.003
	add_child(court)
	# darker floor under the stands
	_box(Vector3(60, 0.1, 60), Vector3(0, -0.06, 0), _mat(arena_cfg["wall"].darkened(0.3)))

func _wood_texture(tint: Color) -> ImageTexture:
	var w := 64
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for x in w:
		var plank := x / 8
		var shade := 0.9 + (plank * 37 % 11) / 100.0
		for y in h:
			var grain := 0.04 * sin(y * 0.15 + plank * 3.0 + sin(y * 0.03) * 2.0)
			var seam := 0.93 if x % 8 == 0 else (0.95 if (y + plank * 61) % 256 < 2 else 1.0)
			var v := clampf((shade + grain) * seam, 0.0, 1.2)
			img.set_pixel(x, y, Color(tint.r * v, tint.g * v, tint.b * v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _lines() -> void:
	var lm := _mat(Color(0.97, 0.97, 0.97), 0.6)
	var y := 0.006
	var w := 0.05
	# sidelines and end lines (lines belong to the court: drawn inside)
	_box(Vector3(w, 0.004, 18.0), Vector3(-4.5 + w / 2, y, 0), lm)
	_box(Vector3(w, 0.004, 18.0), Vector3(4.5 - w / 2, y, 0), lm)
	_box(Vector3(9.0, 0.004, w), Vector3(0, y, -9.0 + w / 2), lm)
	_box(Vector3(9.0, 0.004, w), Vector3(0, y, 9.0 - w / 2), lm)
	_box(Vector3(9.0, 0.004, w), Vector3(0, y, 0), lm)
	_box(Vector3(9.0, 0.004, w), Vector3(0, y, 3.0), lm)
	_box(Vector3(9.0, 0.004, w), Vector3(0, y, -3.0), lm)
	# dashed attack line extensions
	for sz in [-3.0, 3.0]:
		for sx in [-1.0, 1.0]:
			for i in 5:
				_box(Vector3(0.15, 0.004, w), Vector3(sx * (4.5 + 0.25 + i * 0.35), y, sz), lm)
	# centre logo
	var logo := Label3D.new()
	logo.text = "SPIKE RISE"
	logo.font_size = 160
	logo.pixel_size = 0.01
	logo.rotation_degrees = Vector3(-90, 0, 0)
	logo.position = Vector3(0, 0.008, 6.0)
	logo.modulate = Color(1, 1, 1, 0.14)
	logo.outline_size = 0
	logo.shaded = false
	add_child(logo)
	var logo2 := logo.duplicate()
	logo2.position = Vector3(0, 0.008, -6.0)
	logo2.rotation_degrees = Vector3(-90, 180, 0)
	add_child(logo2)

func _net() -> void:
	var post_m := _mat(Color(0.85, 0.85, 0.88), 0.3)
	post_m.metallic = 0.6
	for sx in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.05
		cy.bottom_radius = 0.05
		cy.height = 2.75
		cy.radial_segments = 10
		post.mesh = cy
		post.material_override = post_m
		post.position = Vector3(sx * 5.6, 1.375, 0)
		add_child(post)
		var pad := _box(Vector3(0.22, 1.9, 0.22), Vector3(sx * 5.6, 0.95, 0), _mat(Color(0.12, 0.2, 0.42), 0.9), true)
		pad.name = "PostPad"
		# cables
		_box(Vector3(0.6, 0.012, 0.012), Vector3(sx * 5.3, VB.NET_H, 0), post_m)
	# net mesh with a generated grid texture
	var net := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(VB.NET_HALF_W * 2.0, 1.0)
	net.mesh = q
	var nm := StandardMaterial3D.new()
	nm.albedo_texture = _net_texture()
	nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	nm.alpha_scissor_threshold = 0.5
	nm.cull_mode = BaseMaterial3D.CULL_DISABLED
	nm.uv1_scale = Vector3(10, 1, 1)
	nm.albedo_color = Color(0.08, 0.08, 0.1)
	nm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	net.material_override = nm
	net.position = Vector3(0, VB.NET_H - 0.5, 0)
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(net)
	var tape := _mat(Color(0.98, 0.98, 0.98), 0.6)
	_box(Vector3(VB.NET_HALF_W * 2.0, 0.07, 0.025), Vector3(0, VB.NET_H - 0.035, 0), tape, true)
	_box(Vector3(VB.NET_HALF_W * 2.0, 0.05, 0.02), Vector3(0, VB.NET_BOTTOM + 0.025, 0), tape)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.05, 1.0, 0.03), Vector3(sx * VB.NET_HALF_W, VB.NET_H - 0.5, 0), tape)
		_box(Vector3(0.05, 1.0, 0.03), Vector3(sx * 4.5, VB.NET_H - 0.5, 0), tape)
		var ant := MeshInstance3D.new()
		var cy2 := CylinderMesh.new()
		cy2.top_radius = 0.01
		cy2.bottom_radius = 0.01
		cy2.height = 1.8
		cy2.radial_segments = 8
		ant.mesh = cy2
		var am := StandardMaterial3D.new()
		am.albedo_texture = _stripe_texture()
		am.uv1_scale = Vector3(1, 9, 1)
		ant.material_override = am
		ant.position = Vector3(sx * VB.ANTENNA_X, VB.NET_BOTTOM + 0.9, 0)
		ant.scale = Vector3(1.6, 1, 1.6)
		add_child(ant)
	# referee stand
	var rm := _mat(Color(0.2, 0.22, 0.26), 0.7)
	_box(Vector3(0.7, 1.6, 0.8), Vector3(-6.4, 0.8, 0), rm, true)
	_box(Vector3(0.12, 1.2, 0.12), Vector3(-6.2, 2.2, 0.0), rm, true)

func _net_texture() -> ImageTexture:
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var on := x < 3 or y < 3
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if on else 0.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _stripe_texture() -> ImageTexture:
	var img := Image.create(4, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		for x in 4:
			img.set_pixel(x, y, Color(0.9, 0.1, 0.12) if y < 8 else Color(0.97, 0.97, 0.97))
	return ImageTexture.create_from_image(img)

func _stands() -> void:
	var wall_c: Color = arena_cfg["wall"]
	var tier_m := _mat(wall_c.lightened(0.12), 0.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var crowd_density: float = arena_cfg["crowd"]
	var n_rows := 9
	var seats: Array[Transform3D] = []
	var colors: Array[Color] = []
	var customs: Array[Color] = []
	# side stands (along x) and end stand behind the far end line
	var blocks := [
		{"axis": "x", "sign": -1.0, "start": 11.0, "len": 30.0},
		{"axis": "x", "sign": 1.0, "start": 11.0, "len": 30.0},
		{"axis": "z", "sign": -1.0, "start": 16.0, "len": 22.0},
	]
	for b in blocks:
		for r in n_rows:
			var dist: float = b["start"] + r * 0.9
			var h := 0.45 + r * 0.5
			var sz := Vector3(1.0, h, b["len"]) if b["axis"] == "x" else Vector3(b["len"], h, 1.0)
			var pos := Vector3(b["sign"] * dist, h / 2.0, 0) if b["axis"] == "x" else Vector3(0, h / 2.0, b["sign"] * dist)
			_box(sz, pos, tier_m)
			var n_seats := int(b["len"] / 0.62)
			for k in n_seats:
				if rng.randf() > crowd_density * 0.9 + 0.1:
					continue
				var along: float = -b["len"] / 2.0 + 0.3 + k * 0.62 + rng.randf_range(-0.08, 0.08)
				var p := Vector3(b["sign"] * dist, h, along) if b["axis"] == "x" else Vector3(along, h, b["sign"] * dist)
				var facing := Vector3(-b["sign"], 0, 0) if b["axis"] == "x" else Vector3(0, 0, -b["sign"])
				var basis := Basis.looking_at(facing, Vector3.UP)
				var sc := rng.randf_range(0.9, 1.1)
				seats.append(Transform3D(basis.scaled(Vector3.ONE * sc), p))
				var hue := rng.randf()
				if rng.randf() < 0.3:
					hue = 0.07   # home fans in orange
				colors.append(Color.WHITE)
				customs.append(Color(rng.randf(), rng.randf_range(0.4, 1.0), hue, rng.randf()))
	# one mesh: torso + head as a single box-ish figure via an ArrayMesh
	var fig := _crowd_figure()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = fig
	mm.instance_count = seats.size()
	for i in seats.size():
		mm.set_instance_transform(i, seats[i])
		mm.set_instance_color(i, colors[i])
		mm.set_instance_custom_data(i, customs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	crowd_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CROWD_SHADER
	crowd_mat.shader = sh
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	# back walls
	var wm := _mat(wall_c, 0.95)
	_box(Vector3(1, 14, 60), Vector3(-21, 7, 0), wm)
	_box(Vector3(1, 14, 60), Vector3(21, 7, 0), wm)
	_box(Vector3(60, 14, 1), Vector3(0, 7, -26), wm)
	_box(Vector3(60, 14, 1), Vector3(0, 7, 26), wm)
	# ceiling light rigs (emissive)
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(1, 1, 0.95)
	em.emission_enabled = true
	em.emission = Color(1, 0.98, 0.9)
	em.emission_energy_multiplier = 2.5
	for i in 4:
		for sx in [-1.0, 1.0]:
			_box(Vector3(3.0, 0.2, 0.6), Vector3(sx * 6.0, 13.0, -12.0 + i * 8.0), em)

func _crowd_figure() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0, 0.3, 0), Vector3(0.36, 0.58, 0.26), Color(1, 1, 1))
	_add_box(st, Vector3(0, 0.74, 0), Vector3(0.2, 0.22, 0.2), Color(1, 1, 1))
	st.generate_normals()
	return st.commit()

func _add_box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s / 2.0
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var center := c + n * h
		var uu := u * h
		var vv := v * h
		var p := [center - uu - vv, center + uu - vv, center + uu + vv, center - uu + vv]
		for idx in [0, 2, 1, 0, 3, 2]:
			st.set_color(col)
			st.add_vertex(p[idx])

func _boards() -> void:
	var cols := [Color(0.95, 0.45, 0.15), Color(0.15, 0.45, 0.95), Color(0.95, 0.85, 0.2), Color(0.2, 0.75, 0.5)]
	var texts := ["SPIKE RISE", "衝天排球", "RALLY ON", "天際聯盟"]
	var i := 0
	for side in [-1.0, 1.0]:
		for k in 4:
			var m := StandardMaterial3D.new()
			m.albedo_color = cols[(i) % 4].darkened(0.25)
			m.emission_enabled = true
			m.emission = cols[(i) % 4]
			m.emission_energy_multiplier = 0.6
			var z := -10.5 + k * 7.0
			_box(Vector3(0.15, 0.9, 6.6), Vector3(side * 9.6, 0.45, z), m)
			var lbl := Label3D.new()
			lbl.text = texts[i % 4]
			lbl.font_size = 72
			lbl.pixel_size = 0.008
			lbl.position = Vector3(side * 9.5, 0.47, z)
			lbl.rotation_degrees = Vector3(0, -90 * side, 0)
			lbl.shaded = false
			lbl.modulate = Color(1, 1, 1)
			lbl.outline_size = 0
			add_child(lbl)
			i += 1
	# far-end board
	var m2 := StandardMaterial3D.new()
	m2.albedo_color = Color(0.1, 0.12, 0.2)
	m2.emission_enabled = true
	m2.emission = Color(0.2, 0.3, 0.7)
	m2.emission_energy_multiplier = 0.5
	_box(Vector3(16, 0.9, 0.15), Vector3(0, 0.45, -14.0), m2)

func _scoreboard() -> void:
	var frame_m := _mat(Color(0.05, 0.05, 0.07), 0.5)
	_box(Vector3(9.0, 3.6, 0.4), Vector3(-15.0, 9.0, -25.3), frame_m)
	score_label = Label3D.new()
	score_label.font_size = 200
	score_label.pixel_size = 0.012
	score_label.position = Vector3(-15.0, 9.4, -25.0)
	score_label.modulate = Color(1.0, 0.85, 0.3)
	score_label.shaded = false
	score_label.text = "0 : 0"
	add_child(score_label)
	score_sub = Label3D.new()
	score_sub.font_size = 90
	score_sub.pixel_size = 0.012
	score_sub.position = Vector3(-15.0, 7.8, -25.0)
	score_sub.modulate = Color(0.8, 0.9, 1.0)
	score_sub.shaded = false
	add_child(score_sub)

func set_score(a: int, b: int, sub: String) -> void:
	if score_label:
		score_label.text = "%d : %d" % [a, b]
		score_sub.text = sub

func _process(delta: float) -> void:
	excite = move_toward(excite, 0.0, delta * 0.35)
	if crowd_mat:
		crowd_mat.set_shader_parameter("excite", excite)

func cheer(amount: float) -> void:
	excite = clampf(maxf(excite, amount), 0.0, 1.0)

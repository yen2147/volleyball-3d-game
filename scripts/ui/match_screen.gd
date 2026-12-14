class_name MatchScreen
extends Node
## A playable match: 3D arena + Match simulation + HUD + controls + feedback.

signal finished(result: Dictionary)
signal quit_requested()

var cfg: Dictionary
var world: Node3D
var arena: Arena
var match_node: Match
var cam: CameraRig
var hud: CanvasLayer
var overlay: Control
var touch: TouchControls
var score_lbl: Label
var sets_lbl: Label
var info_lbl: Label
var name_l: Label
var name_r: Label
var serve_dot_l: Panel
var serve_dot_r: Panel
var banner: Label
var sub_banner: Label
var timing_lbl: Label
var hint_lbl: Label
var pause_panel: Control
var result_panel: Control
var land_marker: MeshInstance3D
var aim_marker: MeshInstance3D
var drill_lbl: Label
var popups: Array = []
var banner_t := 0.0
var timing_t := 0.0
var is_touch := false
var paused := false
var finished_flag := false
var hitstop := 0.0
var slowmo := 0.0
var base_speed := -1.0
var drill_ctl: Node = null
var hide_hud_score := false

func setup(c: Dictionary) -> void:
	cfg = c

func _ready() -> void:
	world = Node3D.new()
	add_child(world)
	arena = Arena.new()
	world.add_child(arena)
	var q := int(Save.setting("quality"))
	arena.build(DB.ARENAS[int(cfg.get("arena", 0))], q)
	match_node = Match.new()
	cfg["speed"] = float(Save.setting("speed"))
	cfg["assist"] = int(Save.setting("assist"))
	cfg["auto_move"] = bool(Save.setting("auto_move"))
	var hi := int(cfg.get("human", 0))
	if hi >= 0 and not cfg.has("combos"):
		var htd: TeamData = cfg["home"] if hi == 0 else cfg["away"]
		if htd.id == "dawn":
			cfg["combos"] = Save.data.get("combos", {})
	match_node.setup(cfg)
	world.add_child(match_node)
	match_node.game_event.connect(_on_event)
	match_node.score_changed.connect(_update_score)
	match_node.match_finished.connect(_on_finished)
	cam = CameraRig.new()
	cam.match_ref = match_node
	cam.mode = int(Save.setting("camera"))
	world.add_child(cam)
	_build_markers()
	_build_hud()
	if q == 0:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().scaling_3d_scale = 0.85
	else:
		get_viewport().msaa_3d = Viewport.MSAA_2X
		get_viewport().scaling_3d_scale = 1.0
	_update_score()
	if cfg.has("drill_script"):
		drill_ctl = (load(cfg["drill_script"]) as GDScript).new()
		drill_ctl.name = "Drill"
		add_child(drill_ctl)
		drill_ctl.call("begin", self)
	elif match_node.human_idx >= 0 and not cfg.has("control_slot"):
		_show_control_picker()
	else:
		_begin_match()
	Sfx.music("match")
	Sfx.crowd(true, DB.ARENAS[int(cfg.get("arena", 0))]["crowd"])

func _begin_match() -> void:
	match_node.start()
	_show_banner("比賽開始", "%s  VS  %s" % [match_node.teams[0].data.name, match_node.teams[1].data.name], 2.2)

const ROLE_DUTY := {
	"S": "每回合第二球舉球，選擇大砲、快攻、背舉或後排",
	"OH": "接發球、左側大砲攻擊，後排時可打後排攻擊",
	"MB": "攔網主力，前排時打 A／B／C／D 快攻",
	"OPP": "右側背舉攻擊與攔網，後排時可打後排攻擊",
}

## Before the first serve: pick the one player you steer for the whole match.
func _show_control_picker() -> void:
	var t := match_node.teams[match_node.human_idx]
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.theme = UIKit.init_theme()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var p := UIKit.panel(26)
	c.add_child(p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	v.add_child(UIKit.title("選擇你要操控的球員", 38))
	v.add_child(UIKit.label("整場比賽都只操控這一位，其他隊友由電腦負責。", 22, UIKit.MUTED))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	var last := int(Save.setting("control_slot")) if Save.data["settings"].has("control_slot") else -1
	var counts := {}
	var seen := {}
	for a in t.players:
		counts[a.role] = int(counts.get(a.role, 0)) + 1
	for i in t.players.size():
		var a: Athlete = t.players[i]
		seen[a.role] = int(seen.get(a.role, 0)) + 1
		var role_name: String = {"S": "舉球員", "OH": "主攻（大砲）", "MB": "攔中（快攻）", "OPP": "副攻手（接應）"}.get(a.role, a.role)
		if int(counts[a.role]) > 1:
			role_name += " %d" % int(seen[a.role])
		var slot := i
		var b := UIKit.button("%s　#%d %s　總評 %d\n%s" % [role_name, a.data.number, a.data.name, a.data.overall(), ROLE_DUTY.get(a.role, "")], func(): _pick_control(dim, slot), 20, 560, slot == last)
		b.custom_minimum_size.y = 74
		g.add_child(b)
	var all_b := UIKit.button("全隊（自動切換到碰球的人）", func(): _pick_control(dim, -1), 22, 560, last == -1 and Save.data["settings"].has("control_slot"))
	v.add_child(all_b)
	hud.add_child(dim)

func _pick_control(dim: Control, slot: int) -> void:
	Save.set_setting("control_slot", slot)
	match_node.set_control(slot)
	dim.queue_free()
	_begin_match()

func _exit_tree() -> void:
	Sfx.crowd(false)
	get_viewport().scaling_3d_scale = 1.0

# ------------------------------------------------------------------ HUD ---

const AIM_COLOR := Color(0.25, 0.95, 1.0, 0.95)

func _marker_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false
	return m

func _build_markers() -> void:
	land_marker = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.38
	tm.rings = 24
	tm.ring_segments = 4
	land_marker.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	land_marker.material_override = m
	land_marker.scale = Vector3(1, 0.1, 1)
	land_marker.visible = false
	land_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(land_marker)
	# serve target: bright cyan ring + dot with a dark rim, readable on orange and blue courts
	aim_marker = MeshInstance3D.new()
	var tm2 := TorusMesh.new()
	tm2.inner_radius = 0.5
	tm2.outer_radius = 0.72
	tm2.rings = 32
	tm2.ring_segments = 4
	aim_marker.mesh = tm2
	aim_marker.material_override = _marker_mat(AIM_COLOR)
	aim_marker.scale = Vector3(1, 0.1, 1)
	aim_marker.visible = false
	aim_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim := MeshInstance3D.new()
	var tm3 := TorusMesh.new()
	tm3.inner_radius = 0.7
	tm3.outer_radius = 0.84
	tm3.rings = 32
	tm3.ring_segments = 4
	rim.mesh = tm3
	rim.material_override = _marker_mat(Color(0.03, 0.06, 0.16, 0.85))
	rim.position.y = -0.05
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_marker.add_child(rim)
	var dot := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.16
	cyl.height = 0.05
	cyl.radial_segments = 16
	dot.mesh = cyl
	dot.material_override = _marker_mat(AIM_COLOR)
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_marker.add_child(dot)
	world.add_child(aim_marker)

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.init_theme()
	hud.add_child(root)
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	root.add_child(overlay)
	# score bug
	var bug := PanelContainer.new()
	var sb := UIKit._sb(Color(0.05, 0.07, 0.14, 0.82), 18, Color(1, 1, 1, 0.12))
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	bug.add_theme_stylebox_override("panel", sb)
	bug.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bug.position = Vector2(-300, 12)
	bug.custom_minimum_size = Vector2(600, 0)
	bug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bug)
	var hb := UIKit.hbox(12)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	bug.add_child(hb)
	var t0 := match_node.teams[0].data
	var t1 := match_node.teams[1].data
	hb.add_child(UIKit.color_chip(t0.color1, Vector2(16, 40)))
	name_l = UIKit.label(t0.name, 24, UIKit.INK, true)
	name_l.custom_minimum_size.x = 140
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(name_l)
	serve_dot_l = UIKit.color_chip(UIKit.GOLD, Vector2(12, 12))
	serve_dot_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(serve_dot_l)
	score_lbl = UIKit.label("0 - 0", 40, UIKit.INK, true)
	score_lbl.custom_minimum_size.x = 130
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(score_lbl)
	serve_dot_r = UIKit.color_chip(UIKit.GOLD, Vector2(12, 12))
	serve_dot_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(serve_dot_r)
	name_r = UIKit.label(t1.name, 24, UIKit.INK, true)
	name_r.custom_minimum_size.x = 140
	hb.add_child(name_r)
	hb.add_child(UIKit.color_chip(t1.color1, Vector2(16, 40)))
	sets_lbl = UIKit.label("", 20, UIKit.INK)
	sets_lbl.add_theme_constant_override("outline_size", 8)
	sets_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.1, 0.9))
	sets_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sets_lbl.position = Vector2(-300, 74)
	sets_lbl.custom_minimum_size = Vector2(600, 0)
	sets_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(sets_lbl)
	info_lbl = UIKit.label("", 22, UIKit.INK)
	info_lbl.position = Vector2(24, 18)
	root.add_child(info_lbl)
	drill_lbl = UIKit.label("", 24, UIKit.GOLD, true)
	drill_lbl.position = Vector2(24, 54)
	root.add_child(drill_lbl)
	banner = UIKit.label("", 72, UIKit.INK, true)
	banner.add_theme_constant_override("outline_size", 16)
	banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	banner.set_anchors_preset(Control.PRESET_CENTER)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.custom_minimum_size = Vector2(1000, 0)
	banner.position = Vector2(-500, -170)
	root.add_child(banner)
	sub_banner = UIKit.label("", 30, UIKit.INK)
	sub_banner.add_theme_constant_override("outline_size", 8)
	sub_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	sub_banner.set_anchors_preset(Control.PRESET_CENTER)
	sub_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_banner.custom_minimum_size = Vector2(1000, 0)
	sub_banner.position = Vector2(-500, -80)
	root.add_child(sub_banner)
	timing_lbl = UIKit.label("", 44, UIKit.GOLD, true)
	timing_lbl.add_theme_constant_override("outline_size", 12)
	timing_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	timing_lbl.set_anchors_preset(Control.PRESET_CENTER)
	timing_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timing_lbl.custom_minimum_size = Vector2(600, 0)
	timing_lbl.position = Vector2(-300, 40)
	root.add_child(timing_lbl)
	hint_lbl = UIKit.label("", 24, UIKit.INK)
	hint_lbl.add_theme_constant_override("outline_size", 8)
	hint_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hint_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.custom_minimum_size = Vector2(900, 0)
	hint_lbl.position = Vector2(-450, -64)
	root.add_child(hint_lbl)
	touch = TouchControls.new()
	root.add_child(touch)
	is_touch = Game.is_touch
	touch.visible = is_touch
	touch.safe = Rect2(Game.safe_left, 0, 0, 0)
	if not is_touch:
		var pb := UIKit.button("Ⅱ", func(): toggle_pause(), 26, 64)
		pb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		pb.position = Vector2(-90, 14)
		pb.custom_minimum_size = Vector2(64, 64)
		root.add_child(pb)

func _process(delta: float) -> void:
	if finished_flag:
		return
	# input
	var mv := Vector2.ZERO
	var a := false
	var b := false
	var tip := false
	if touch.visible:
		var t := touch.consume()
		mv = t["move"]
		a = t["a"]
		b = t["b"]
		tip = t["tip"]
		if t["sp"]:
			match_node.human_arm()
		if t["pause"]:
			toggle_pause()
	var kb := Input.get_vector("move_left", "move_right", "move_down", "move_up")
	if kb.length() > 0.1:
		mv = kb
	if Input.is_action_just_pressed("act_a"):
		a = true
	if Input.is_action_just_pressed("act_b"):
		b = true
	if Input.is_action_just_pressed("act_tip"):
		tip = true
	if Input.is_action_just_pressed("act_special") and not paused:
		match_node.human_arm()
	if Input.is_action_just_pressed("pause"):
		toggle_pause()
	if not paused:
		match_node.feed_input(mv, a, b, tip)
	# slow motion for special moves
	if base_speed < 0.0:
		base_speed = match_node.speed
	if slowmo > 0.0:
		slowmo -= delta
		match_node.speed = base_speed * (0.3 if slowmo > 0.0 else 1.0)
	var hi := match_node.human_idx
	touch.sp_state = "" if hi < 0 else ("armed" if match_node.armed[hi] else ("ready" if match_node.spirit_ready(hi) else ""))
	# hit-stop for big moments
	if hitstop > 0.0:
		hitstop -= delta
		match_node.paused = paused or hitstop > 0.0
	else:
		match_node.paused = paused
	_update_markers()
	_update_hints()
	if banner_t > 0.0:
		banner_t -= delta
		var al := clampf(banner_t * 3.0, 0.0, 1.0)
		banner.modulate.a = al
		sub_banner.modulate.a = al
	if timing_t > 0.0:
		timing_t -= delta
		timing_lbl.modulate.a = clampf(timing_t * 3.0, 0.0, 1.0)
		timing_lbl.scale = Vector2.ONE * (1.0 + maxf(0.0, timing_t - 0.6))
	overlay.queue_redraw()
	if Game.is_touch and not touch.visible:
		is_touch = true
		touch.visible = true

func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch and not touch.visible:
		Game.is_touch = true
		touch.visible = true
	# mouse: left = hit, right = jump (ignore mouse events emulated from touch)
	if ev is InputEventMouseButton and ev.pressed and ev.device != InputEvent.DEVICE_ID_EMULATION and not paused and not Game.is_touch:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			match_node.feed_input(Vector2.ZERO, true, false, false)
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			match_node.feed_input(Vector2.ZERO, false, true, false)
		elif ev.button_index == MOUSE_BUTTON_MIDDLE:
			match_node.feed_input(Vector2.ZERO, false, false, true)

func _human_active() -> Athlete:
	if match_node.human_idx < 0:
		return null
	return match_node.hum["active"]

func _update_markers() -> void:
	var m := match_node
	var show_marker := bool(Save.setting("marker"))
	land_marker.visible = false
	if show_marker and m.phase == "rally" and m.ball.flying and m.ball.path_valid:
		var l := m.ball.landing()
		var hs := 1 if m.human_idx == 0 else -1
		if m.human_idx >= 0 and signf(l.z) == hs and l.w - m.time > 0.15:
			land_marker.visible = true
			land_marker.position = Vector3(l.x, 0.02, l.z)
			var inside := VB.in_court(Vector3(l.x, 0, l.z))
			(land_marker.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.8) if inside else Color(1, 0.35, 0.3, 0.8)
	aim_marker.visible = false
	if m.human_idx >= 0 and m.serving == m.human_idx and m.phase == "pre_serve" and not m.bot_human:
		var aim: Vector2 = m.hum["aim"]
		var t := m.teams[m.human_idx]
		aim_marker.visible = true
		aim_marker.position = VB.court_to_world(t.s, aim.x, -aim.y, 0.03)
		var pulse := 1.3 + 0.1 * sin(Time.get_ticks_msec() * 0.008)
		aim_marker.scale = Vector3(pulse, 0.1, pulse)
	for t in m.teams:
		for a in t.players:
			var on := t.human and a == _human_active()
			if a.aura_t > 0.0:
				a.aura_t -= get_process_delta_time()
				a.set_ring(true, a.aura_col)
			else:
				a.set_ring(on, Color(1.0, 0.86, 0.2))

func _update_hints() -> void:
	var m := match_node
	var a := _human_active()
	var txt := ""
	touch.hint_a = ""
	touch.hint_b = ""
	if m.human_idx < 0:
		hint_lbl.text = ""
		return
	if a:
		info_lbl.text = "控制：#%d %s（%s）" % [a.data.number, a.data.name, PlayerData.ROLE_SHORT[a.role]]
	if m.phase == "pre_serve" and m.serving == m.human_idx:
		txt = "移動調整落點　擊球＝飄球發球　跳躍＝跳發" if m.phase_t > 0.8 else ""
		touch.hint_a = "飄球"
		touch.hint_b = "跳發"
	elif m.phase == "toss" and m.serving == m.human_idx:
		txt = "再按一次發球！停在金色區域最佳"
		touch.hint_a = "發球"
		touch.hint_b = "發球"
	elif a and not a.plan.is_empty():
		match a.plan.get("type", ""):
			"pass", "dig":
				txt = "光圈縮到最小時按「擊球」　「跳躍」＝魚躍救球"
				touch.hint_a = "接球"
				touch.hint_b = "魚躍"
			"set":
				if is_touch:
					txt = "左半邊滑動選舉球位置，光圈縮小時按舉球　吊球鍵＝二次球吊過網"
				else:
					txt = "方向鍵選舉球：←大砲 ↖B快 ↑A快 ↗C快 →背舉 ↘D快 ↓後排　L＝二次球吊過網"
				touch.hint_a = "舉球"
			"attack":
				if not a.airborne:
					txt = "按「跳躍」起跳！"
					touch.hint_b = "起跳"
					touch.hint_a = "起跳"
				else:
					txt = "空中按「擊球」扣殺　方向控制落點　吊球＝輕吊"
					touch.hint_a = "扣球"
			"free":
				txt = "按「擊球」把球推過網　吊球＝吊到空檔"
	elif a and not a.block_info.is_empty() and not a.airborne:
		txt = "對手要進攻！按「跳躍」攔網　左右移動調整位置"
		touch.hint_b = "攔網"
	elif a and m.phase == "rally" and m.human_player != null and not a.airborne and a.action != "dive" and m.ball.flying \
			and (m.ball.pos.z * m.teams[m.human_idx].s > 0.0 or m.ball.vel.z * m.teams[m.human_idx].s > 0.0):
		txt = "隊友接球時按「擊球」＝我來接　「跳躍」＝魚躍救球"
		touch.hint_a = "搶接"
		touch.hint_b = "魚躍"
	if is_touch:
		txt = txt.replace("「擊球」", "橘色鍵").replace("「跳躍」", "藍色鍵").replace("擊球＝", "橘色鍵＝").replace("跳躍＝", "藍色鍵＝").replace("吊球＝", "吊球鍵＝").replace("方向控制落點", "搖桿控制落點")
	else:
		txt = txt.replace("「擊球」", "「擊球 J」").replace("「跳躍」", "「跳躍 K」").replace("吊球＝", "L＝")
	hint_lbl.text = txt

const SET_MENU_ANGLES := {"right": 0.0, "quick_c": 45.0, "quick_a": 90.0, "quick_b": 135.0, "left": 180.0, "pipe": 250.0, "quick_d": 315.0}

## Swipe / direction menu for the setter: a fan of set calls around the stick,
## plus a marker on the court where the chosen hitter will attack.
func _draw_set_menu() -> void:
	var m := match_node
	var t := m.teams[m.human_idx]
	var vp := overlay.get_rect().size
	var c := Vector2(200.0, vp.y - 200.0)   # bottom-left, clear of the court
	if is_touch:
		c = touch.stick_center if touch.stick_idx != -1 else Vector2(touch.safe.position.x + 170.0, vp.y - 150.0)
	var pick: String = m.hum.get("set_pick", "")
	var avail := t.ai.calls_available()
	var font := UIKit.font_black
	var R := 122.0
	overlay.draw_circle(c, R + 46.0, Color(0.03, 0.06, 0.16, 0.35))
	for call in SET_MENU_ANGLES:
		var ang := deg_to_rad(float(SET_MENU_ANGLES[call]))
		var p := c + Vector2(cos(ang), -sin(ang)) * R
		var on: bool = call == pick
		var ok: bool = avail.has(call)
		var fill := Color(0.06, 0.1, 0.24, 0.85)
		var ring := Color(1, 1, 1, 0.6)
		var txt_col := Color.WHITE
		if on:
			fill = Color(0.25, 0.95, 1.0, 0.95)
			ring = Color.WHITE
			txt_col = Color(0.03, 0.06, 0.16)
			overlay.draw_line(c, p, Color(0.25, 0.95, 1.0, 0.8), 5.0, true)
		elif not ok:
			fill = Color(0.2, 0.2, 0.25, 0.55)
			ring = Color(1, 1, 1, 0.2)
			txt_col = Color(1, 1, 1, 0.35)
		overlay.draw_circle(p, 38.0, fill)
		overlay.draw_arc(p, 38.0, 0, TAU, 32, ring, 3.0, true)
		var label: String = TeamAI.LANES[call]["short"]
		var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
		overlay.draw_string(font, p + Vector2(-sz.x / 2.0, 9.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, txt_col)
	overlay.draw_circle(c, 10.0, Color(1, 1, 1, 0.5))
	# where the chosen set goes
	if pick != "":
		var lane: Dictionary = TeamAI.LANES["pipe" if pick == "pipe" and not avail.has("pipe") else pick]
		if pick == "pipe":
			for a2 in t.players:
				var ln: Variant = t.ai.hitter_lane(a2)
				if ln != null and (ln as Dictionary).get("back", false):
					lane = ln
					break
		var cc: Vector2 = lane["contact"]
		var w := VB.court_to_world(t.s, cc.x, cc.y, 0.05)
		if not cam.is_position_behind(w):
			var sp := cam.unproject_position(w)
			overlay.draw_arc(sp, 26.0, 0, TAU, 32, Color(0.03, 0.06, 0.16, 0.85), 9.0, true)
			overlay.draw_arc(sp, 26.0, 0, TAU, 32, Color(0.25, 0.95, 1.0, 0.95), 5.0, true)
			var lb: String = lane["label"]
			var sz2 := font.get_string_size(lb, HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
			overlay.draw_string_outline(font, sp + Vector2(-sz2.x / 2.0, -38.0), lb, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, Color(0.03, 0.06, 0.16, 0.9))
			overlay.draw_string(font, sp + Vector2(-sz2.x / 2.0, -38.0), lb, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.25, 0.95, 1.0))

func _draw_overlay() -> void:
	var m := match_node
	_draw_spirit()
	if m.human_idx < 0:
		return
	if not (is_touch and m.set_window()):
		_draw_rotation()
	var a := _human_active()
	var font := UIKit.font_black
	# serve power gauge
	if m.serving == m.human_idx and m.phase == "toss" and int(m.hum["serve_stage"]) == 1:
		var vp := overlay.get_rect().size
		var w := 420.0
		var r := Rect2(vp.x / 2.0 - w / 2.0, vp.y - 190.0, w, 30.0)
		overlay.draw_rect(r.grow(4), Color(0, 0, 0, 0.6))
		overlay.draw_rect(Rect2(r.position.x + w * 0.72, r.position.y, w * 0.16, r.size.y), Color(UIKit.GOLD, 0.55))
		overlay.draw_rect(Rect2(r.position, Vector2(w * float(m.hum["gauge"]), r.size.y)), Color(UIKit.ORANGE, 0.9))
		overlay.draw_string(font, r.position + Vector2(0, -10), "力量", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	if m.set_window():
		_draw_set_menu()
	if a == null or m.phase != "rally":
		return
	var pl := a.plan
	if pl.is_empty() or not pl.has("t"):
		if not a.block_info.is_empty() and not a.airborne:
			var bt: float = a.block_info["t_contact"]
			var p3 := Vector3(a.pos.x, VB.NET_H + 0.8, a.pos.z)
			_draw_ring(p3, bt + 0.1 - a.time_to_apex(0.5 + a.data.n("jmp") * 0.35) - m.time, UIKit.BLUE)
		return
	var tc: float = pl["t"]
	var p: Vector3 = pl["point"]
	if pl["type"] == "attack":
		if not a.airborne:
			var jt: float = pl.get("jump_t", tc - 0.4)
			_draw_ring(Vector3(a.pos.x, a.pos.y + 0.2, a.pos.z), jt - m.time, UIKit.BLUE)
		else:
			_draw_ring(p, tc - m.time, UIKit.ORANGE)
		_draw_aim_preview(a)
	else:
		_draw_ring(p, tc - m.time, UIKit.GOLD)

const ROLE_SHORT := {"S": "舉球", "OH": "主攻", "MB": "攔中", "OPP": "副攻"}

## Bottom-left mini court: where our six players stand in the current rotation
## (viewed from behind our own court, net at the top: 4 3 2 / 5 6 1).
func _draw_rotation() -> void:
	var m := match_node
	var t: MatchTeam = m.teams[m.human_idx]
	var vp := overlay.get_rect().size
	var font := UIKit.font_black
	var sz := Vector2(196, 162)
	var sc := 1.3 if is_touch else 1.1
	overlay.draw_set_transform(Vector2(Game.safe_left + 14.0, vp.y - sz.y * sc - 14.0), 0.0, Vector2(sc, sc))
	var o := Vector2.ZERO
	overlay.draw_rect(Rect2(o, sz), Color(0.03, 0.06, 0.16, 0.62))
	overlay.draw_rect(Rect2(o, sz), Color(1, 1, 1, 0.25), false, 2.0)
	# net + attack line
	overlay.draw_line(o + Vector2(6, 20), o + Vector2(sz.x - 6, 20), Color(1, 1, 1, 0.85), 4.0)
	overlay.draw_line(o + Vector2(6, 84), o + Vector2(sz.x - 6, 84), Color(1, 1, 1, 0.22), 2.0)
	var head := "輪轉　我方發球" if m.serving == m.human_idx else "輪轉　對方發球"
	overlay.draw_string(font, o + Vector2(8, 15), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.75))
	var cells := {4: Vector2(0, 0), 3: Vector2(1, 0), 2: Vector2(2, 0), 5: Vector2(0, 1), 6: Vector2(1, 1), 1: Vector2(2, 1)}
	for k in 6:
		var a: Athlete = t.players[t.rot[k]]
		var pos := k + 1
		var cell: Vector2 = cells[pos]
		var c := o + Vector2(34 + cell.x * 64, 48 + cell.y * 64)
		var me := a == m.human_player or (m.human_player == null and a == _human_active())
		var fill := Color(t.data.color1, 0.95)
		overlay.draw_circle(c, 19.0, fill)
		overlay.draw_arc(c, 19.0, 0, TAU, 32, UIKit.GOLD if me else Color(1, 1, 1, 0.6), 4.0 if me else 2.0, true)
		var num := str(a.data.number)
		var ns := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		overlay.draw_string_outline(font, c + Vector2(-ns.x / 2.0, 7), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.8))
		overlay.draw_string(font, c + Vector2(-ns.x / 2.0, 7), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		var rl: String = ROLE_SHORT.get(a.role, a.role)
		if me:
			rl = "你"
		var rs := font.get_string_size(rl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		overlay.draw_string_outline(font, c + Vector2(-rs.x / 2.0, 33), rl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.8))
		overlay.draw_string(font, c + Vector2(-rs.x / 2.0, 33), rl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.GOLD if me else Color(1, 1, 1, 0.85))
		# position number in the corner of the cell
		overlay.draw_string(font, c + Vector2(-31, -9), str(pos), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.4))
		if pos == 1 and m.serving == m.human_idx:
			overlay.draw_circle(c + Vector2(17, -15), 7.0, Color(1.0, 0.85, 0.3))
			overlay.draw_arc(c + Vector2(17, -15), 7.0, 0, TAU, 16, Color(0.3, 0.2, 0.0), 1.5, true)
	overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_ring(p3: Vector3, dt: float, col: Color) -> void:
	if cam.is_position_behind(p3):
		return
	var sp := cam.unproject_position(p3)
	var base := 34.0
	var r := base + clampf(dt, 0.0, 1.2) * 150.0
	var alpha := 0.95 if dt > -0.15 else 0.0
	overlay.draw_arc(sp, base, 0, TAU, 40, Color(1, 1, 1, 0.85 * alpha), 4.0, true)
	overlay.draw_arc(sp, r, 0, TAU, 56, Color(col, alpha), 6.0, true)
	if absf(dt) < 0.07:
		overlay.draw_circle(sp, base - 6.0, Color(col, 0.6))

func _draw_aim_preview(a: Athlete) -> void:
	var mv: Vector2 = Input.get_vector("move_left", "move_right", "move_down", "move_up")
	if touch.visible:
		mv = touch.move
	if mv.length() < 0.2:
		return
	var t := match_node.teams[a.team_idx]
	var lx := clampf(mv.x * 3.6, -4.1, 4.1)
	var dd := clampf(6.0 + mv.y * 2.6, 1.2, 8.6)
	var w := VB.court_to_world(t.s, lx, -dd, 0.02)
	if cam.is_position_behind(w):
		return
	var sp := cam.unproject_position(w)
	var dark := Color(0.03, 0.06, 0.16, 0.85)
	overlay.draw_arc(sp, 22.0, 0, TAU, 24, dark, 8.0, true)
	overlay.draw_line(sp + Vector2(-15, 0), sp + Vector2(15, 0), dark, 6.0)
	overlay.draw_line(sp + Vector2(0, -15), sp + Vector2(0, 15), dark, 6.0)
	overlay.draw_arc(sp, 22.0, 0, TAU, 24, AIM_COLOR, 4.0, true)
	overlay.draw_line(sp + Vector2(-14, 0), sp + Vector2(14, 0), AIM_COLOR, 3.0)
	overlay.draw_line(sp + Vector2(0, -14), sp + Vector2(0, 14), AIM_COLOR, 3.0)

## 熱血 gauges under the score bug (home left, away right).
func _draw_spirit() -> void:
	var m := match_node
	if not m.spirit_on or m.drill_mode or hide_hud_score:
		return
	var vp := overlay.get_rect().size
	var font := UIKit.font_black
	var now := Time.get_ticks_msec()
	for i in 2:
		var w := 250.0
		var x0 := vp.x / 2.0 - 20.0 - w if i == 0 else vp.x / 2.0 + 20.0
		var r := Rect2(x0, 106.0, w, 12.0)
		overlay.draw_rect(r.grow(3), Color(0, 0, 0, 0.55))
		var f: float = float(m.spirit[i]) / m.SPIRIT_MAX
		var col: Color = m.teams[i].data.color1
		if f >= 1.0:
			col = UIKit.GOLD.lerp(Color.WHITE, 0.5 + 0.5 * sin(now * 0.012))
		var fill := Rect2(r.position.x + (r.size.x * (1.0 - f) if i == 0 else 0.0), r.position.y, r.size.x * f, r.size.y)
		overlay.draw_rect(fill, col)
		var txt := "熱血"
		if m.armed[i]:
			txt = "必殺準備！"
		elif f >= 1.0:
			txt = "熱血 MAX" + ("（I／必殺鍵）" if i == m.human_idx and not is_touch else "")
		var fs := 18
		var sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tx := r.position.x + (r.size.x - sz.x if i == 0 else 0.0)
		overlay.draw_string_outline(font, Vector2(tx, r.end.y + 22.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.8))
		overlay.draw_string(font, Vector2(tx, r.end.y + 22.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.GOLD if f >= 1.0 else UIKit.INK)

func _show_banner(t: String, sub := "", dur := 1.6, col := UIKit.INK) -> void:
	banner.text = t
	sub_banner.text = sub
	banner.add_theme_color_override("font_color", col)
	banner_t = dur
	banner.modulate.a = 1.0
	sub_banner.modulate.a = 1.0

func _show_timing(t: String) -> void:
	timing_lbl.text = t + "！"
	var col := UIKit.GOLD
	if t == "很好":
		col = UIKit.GREEN
	elif t in ["偏早", "偏晚"]:
		col = UIKit.BLUE
	elif t in ["太早", "太晚", "太強", "太弱"]:
		col = UIKit.RED
	timing_lbl.add_theme_color_override("font_color", col)
	timing_t = 0.9

func _update_score() -> void:
	var m := match_node
	score_lbl.text = "%d - %d" % [m.teams[0].score, m.teams[1].score]
	var parts := []
	for i in m.teams[0].set_scores.size():
		parts.append("%d-%d" % [m.teams[0].set_scores[i], m.teams[1].set_scores[i]])
	var fmt := "第 %d 局　局數 %d : %d" % [m.set_no, m.teams[0].sets, m.teams[1].sets]
	if not parts.is_empty():
		fmt += "　(" + "、".join(parts) + ")"
	sets_lbl.text = fmt
	serve_dot_l.visible = m.serving == 0
	serve_dot_r.visible = m.serving == 1
	arena.set_score(m.teams[0].score, m.teams[1].score, "SET %d   %d : %d" % [m.set_no, m.teams[0].sets, m.teams[1].sets])
	var a := m.teams[m.human_idx].server() if m.human_idx >= 0 else null
	if m.human_idx >= 0:
		var t := m.teams[m.human_idx]
		var act := _human_active()
		info_lbl.text = "控制：#%d %s（%s）" % [act.data.number, act.data.name, PlayerData.ROLE_SHORT[act.role]] if act else ""
	if hide_hud_score:
		score_lbl.text = ""
		sets_lbl.text = ""

# ---------------------------------------------------------------- events ---

func _on_event(kind: String, info: Dictionary) -> void:
	var m := match_node
	match kind:
		"set_call":
			Sfx.play("click", 0.7)
		"serve":
			Sfx.play("serve_jump" if info["kind"] == "jump" else "hit_soft", 1.0)
			if info["kind"] == "jump":
				cam.shake(0.15)
		"toss":
			Sfx.play("toss", 0.6)
		"pass", "dig":
			Sfx.play("bump", 0.9 + float(info["q"]) * 0.2)
		"set":
			Sfx.play("set_touch")
			if m.human_idx >= 0 and info["team"] == m.human_idx:
				var h: Athlete = info["hitter"]
				_show_sub("舉給 #%d %s・%s" % [h.data.number, h.data.name, info["label"]])
		"attack":
			var spd: float = info["speed"]
			Sfx.play("spike" if spd > 17.0 else "hit_soft", 1.0)
			cam.shake(clampf((spd - 12.0) / 14.0, 0.0, 0.6))
			arena.cheer(0.4)
			if info.get("perfect", false):
				hitstop = 0.09
		"tip":
			Sfx.play("tip")
		"block":
			Sfx.play("block")
			cam.shake(0.3)
			arena.cheer(0.6)
			if info["outcome"] == "stuff":
				hitstop = 0.08
		"net":
			Sfx.play("net")
		"deflect":
			Sfx.play("bump", 0.7)
		"jump":
			Sfx.play("jump", 0.5)
		"special":
			var col: Color = info["color"]
			var pa: Athlete = info["player"]
			var who := "#%d %s" % [pa.data.number, pa.data.name]
			if info.get("combo", false):
				var st: Athlete = info["setter"]
				who = "組合技　#%d %s × #%d %s" % [st.data.number, st.data.name, pa.data.number, pa.data.name]
				st.aura_t = 2.0
				st.aura_col = col
			var td: TeamData = m.teams[pa.team_idx].data
			var cast: Array = []
			if info.get("combo", false):
				cast.append({"data": (info["setter"] as Athlete).data, "c1": td.color1, "c2": td.color2})
			cast.append({"data": pa.data, "c1": td.color1, "c2": td.color2})
			var mine: bool = pa.team_idx == m.human_idx
			if Save.setting("cutin") != false:
				# freeze the rally while the cut-in plays (shorter for the opponent)
				var ln := 1.45 if mine else 1.05
				CutIn.show_on(hud, cast, str(info["name"]), who + ("　Lv.%d" % int(info["lv"])), col, ln)
				hitstop = maxf(hitstop, ln - 0.2)
			else:
				_show_banner(str(info["name"]), who + ("　Lv.%d" % int(info["lv"])), 1.8, col)
			pa.aura_t = 2.0
			pa.aura_col = col
			m.ball.set_fx(col, 2.2)
			slowmo = 0.55
			cam.shake(0.35)
			Sfx.play("levelup", 0.9)
			arena.cheer(0.8)
		"armed":
			if int(info["team"]) == m.human_idx:
				_show_sub("熱血全開！下一個動作發動必殺技")
				Sfx.play("achieve", 0.7)
		"spirit_full":
			if int(info["team"]) == m.human_idx:
				_show_sub("熱血已滿！按 " + ("「必殺」鍵" if is_touch else "I") + " 發動必殺技")
		"dive":
			Sfx.play("jump", 0.4)
		"timing":
			if (info["player"] as Athlete).human:
				_show_timing(info["label"])
		"msg":
			_show_sub(info["text"])
		"point":
			_on_point(info)
		"sideout":
			pass
		"set_end":
			var w: int = info["winner"]
			var sc: Array = info["score"]
			_show_banner("%s 拿下第 %d 局" % [m.teams[w].data.name, info["set"]], "%d : %d" % [sc[0], sc[1]], 3.0, UIKit.GOLD)
			Sfx.play("whistle_long")
			arena.cheer(1.0)
			if w == m.human_idx and info.get("comeback", false):
				Game.notify_event("comeback", {})
		"pre_serve":
			_update_score()
			Sfx.play("whistle", 0.7) if m.phase_t < 0.1 and m.history.size() > 0 else null
	if drill_ctl and drill_ctl.has_method("on_event"):
		drill_ctl.call("on_event", kind, info)

func _show_sub(t: String) -> void:
	sub_banner.text = t
	sub_banner.modulate.a = 1.0
	banner.text = ""
	banner_t = 1.4

func _on_point(info: Dictionary) -> void:
	var m := match_node
	var w: int = info["winner"]
	Sfx.play("whistle")
	Sfx.play("floor", 1.0) if info["reason"] in ["in", "out"] else null
	var human_won: bool = w == m.human_idx
	arena.cheer(1.0 if w == 0 else 0.5)
	Sfx.cheer(1.0 if w == 0 else 0.45)
	var title := ""
	var col := UIKit.INK
	match info["credit"]:
		"kill":
			title = "扣殺得分"
		"block":
			title = "攔網得分"
		"ace":
			title = "ACE！"
		"serve_error":
			title = "發球失誤"
		"error":
			title = "失誤"
			if info["reason"] == "out":
				title = "出界"
		"fault":
			title = "犯規"
		_:
			title = "得分" if info["reason"] == "in" else "出界"
	if m.human_idx >= 0:
		col = UIKit.GOLD if human_won else UIKit.RED
	var p: Athlete = info.get("player")
	var sub := m.teams[w].data.name + " 得分"
	if p and info["credit"] in ["kill", "block", "ace"]:
		sub = "#%d %s" % [p.data.number, p.data.name]
	if not drill_ctl:
		_show_banner(title, sub, 1.8, col)
	if m.human_idx >= 0 and human_won and p != null:
		if info["credit"] == "ace":
			Game.notify_event("ace", {})
		elif info["credit"] == "block":
			Game.notify_event("block_point", {})
		elif info["credit"] == "kill" and not m.last_attack.is_empty() and m.last_attack.get("perfect", false):
			Game.notify_event("perfect_kill", {})
	if int(info["touches"]) >= 15:
		Game.notify_event("long_rally", {})
	# match/set point callouts
	var tp := m.set_target_points()
	var a := m.teams[0].score
	var b := m.teams[1].score
	if maxi(a, b) >= tp - 1 and absi(a - b) >= 1 and not drill_ctl:
		var leader := 0 if a > b else 1
		var is_match_point := m.teams[leader].sets == m.sets_to_win - 1
		_show_sub_delayed("賽末點" if is_match_point else "局末點", 1.9)
	_update_score()

func _show_sub_delayed(t: String, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if is_instance_valid(self) and not finished_flag:
		_show_banner(t, "", 1.2, UIKit.ORANGE)

func _on_finished(res: Dictionary) -> void:
	finished_flag = true
	Sfx.play("whistle_long")
	Sfx.cheer(1.0)
	arena.cheer(1.0)
	cam.orbit = true
	await get_tree().create_timer(1.6).timeout
	finished.emit(res)

# ---------------------------------------------------------------- pause ---

func toggle_pause() -> void:
	if finished_flag:
		return
	paused = not paused
	if paused:
		pause_panel = _make_pause()
		hud.add_child(pause_panel)
	elif pause_panel:
		pause_panel.queue_free()
		pause_panel = null

func _make_pause() -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.theme = UIKit.init_theme()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var p := UIKit.panel(32)
	c.add_child(p)
	var v := UIKit.vbox(16)
	p.add_child(v)
	v.add_child(UIKit.title("暫停", 48))
	v.add_child(UIKit.button("繼續比賽", func(): toggle_pause(), 30, 360, true))
	var cam_btn := UIKit.button("鏡頭：" + ["轉播視角", "近距離"][cam.mode], func(): pass, 26, 360)
	cam_btn.pressed.connect(func():
		cam.mode = 1 - cam.mode
		Save.set_setting("camera", cam.mode)
		cam_btn.text = "鏡頭：" + ["轉播視角", "近距離"][cam.mode])
	v.add_child(cam_btn)
	var mk := UIKit.button("落點提示：" + ("開" if Save.setting("marker") else "關"), func(): pass, 26, 360)
	mk.pressed.connect(func():
		Save.set_setting("marker", not bool(Save.setting("marker")))
		mk.text = "落點提示：" + ("開" if Save.setting("marker") else "關"))
	v.add_child(mk)
	v.add_child(UIKit.label(_controls_text(), 20, UIKit.MUTED))
	v.add_child(UIKit.button("離開比賽", func():
		Save.save_game()
		quit_requested.emit(), 26, 360))
	return dim

func _controls_text() -> String:
	if Game.is_touch:
		return "左半邊拖曳＝方向／瞄準　橘色＝擊球　藍色＝跳躍／攔網　吊＝吊球"
	return "WASD／方向鍵＝方向、瞄準、移動\nJ／空白鍵／滑鼠左鍵＝擊球　K／Shift／右鍵＝跳躍、攔網\nL／滑鼠中鍵＝吊球　Esc／P＝暫停"

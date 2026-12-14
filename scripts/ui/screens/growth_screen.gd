extends ScreenBase
## 球員養成: level players up with coins, raise stats, learn skills, level the
## special move (必殺技) and unlock setter + hitter combos (組合技).

const TABS := ["能力", "絕招", "必殺技", "組合技"]
const TRAIN_PACKS := [{"name": "特訓", "xp": 150, "cost": 150}, {"name": "集訓", "xp": 600, "cost": 520}]

var args := {}
var sel := 0
var tab := 0
var list_box: VBoxContainer
var center_box: VBoxContainer
var right_box: VBoxContainer
var tab_btns: Array[Button] = []
var preview_vp: SubViewport
var preview_ath: Athlete
var preview_pivot: Node3D
var preview_svc: SubViewportContainer
var portrait: Portrait
var show_3d := false

func init_args(a: Dictionary) -> void:
	args = a
	sel = int(a.get("player", 0))

func _ready() -> void:
	var back: String = args.get("back", "res://scripts/ui/screens/title_screen.gd")
	build_frame("球員養成", func():
		Save.save_game()
		Game.goto(back))
	var row := UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	# left: roster
	var lp := UIKit.panel(10)
	lp.custom_minimum_size.x = 270
	row.add_child(lp)
	list_box = UIKit.vbox(6)
	lp.add_child(UIKit.scroll(list_box))
	# centre: 3D model + level
	var cp := UIKit.panel(12)
	cp.custom_minimum_size.x = 340
	row.add_child(cp)
	center_box = UIKit.vbox(8)
	cp.add_child(center_box)
	_build_preview()
	# right: tabs
	var rp := UIKit.panel(14)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rp)
	var rv := UIKit.vbox(10)
	rp.add_child(rv)
	var tabs := UIKit.hbox(8)
	rv.add_child(tabs)
	for i in TABS.size():
		var ii := i
		var b := UIKit.button(TABS[i], func(): _set_tab(ii), 22, 110)
		tabs.add_child(b)
		tab_btns.append(b)
	right_box = UIKit.vbox(8)
	var sc := UIKit.scroll(right_box)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(sc)
	_refresh()

func _player() -> PlayerData:
	var t := Save.my_team
	sel = clampi(sel, 0, t.players.size() - 1)
	return t.players[sel]

func _refresh() -> void:
	refresh_coins()
	_fill_list()
	_fill_center()
	_set_tab(tab)

# ------------------------------------------------------------------ roster ---

func _fill_list() -> void:
	for c in list_box.get_children():
		c.queue_free()
	var t := Save.my_team
	for i in t.players.size():
		var pl: PlayerData = t.players[i]
		var ii := i
		var starter := t.lineup.has(i)
		var txt := "#%d %s\n%s Lv.%d　總評 %d%s" % [pl.number, pl.name, PlayerData.ROLE_SHORT[pl.role], pl.level, pl.overall(), "　★" if pl.sp_pts > 0 else ""]
		var b := UIKit.button(txt, func():
			sel = ii
			_refresh(), 19, 240)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 64
		if i == sel:
			b.add_theme_stylebox_override("normal", UIKit._sb(UIKit.ORANGE_D, 14, UIKit.ORANGE))
		elif starter:
			b.add_theme_stylebox_override("normal", UIKit._sb(UIKit.NAVY_XL, 14, Color(1, 1, 1, 0.08)))
		list_box.add_child(b)

# ------------------------------------------------------------------ centre ---

func _build_preview() -> void:
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(316, 250)
	center_box.add_child(stack)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(svc)
	preview_svc = svc
	portrait = Portrait.new()
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(portrait)
	var flip := UIKit.button("3D", func():
		show_3d = not show_3d
		_apply_view(), 16, 56)
	flip.custom_minimum_size = Vector2(56, 40)
	flip.position = Vector2(4, 4)
	stack.add_child(flip)
	preview_vp = SubViewport.new()
	preview_vp.own_world_3d = true
	preview_vp.transparent_bg = true
	preview_vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(preview_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.75)
	e.ambient_light_energy = 0.7
	env.environment = e
	preview_vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -30, 0)
	key.light_energy = 1.2
	preview_vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.5, 2.2, -1.5)
	rim.light_color = UIKit.ORANGE
	rim.light_energy = 2.0
	rim.omni_range = 5.0
	preview_vp.add_child(rim)
	var ped := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.7
	cyl.bottom_radius = 0.75
	cyl.height = 0.12
	ped.mesh = cyl
	var pm := StandardMaterial3D.new()
	pm.albedo_color = UIKit.NAVY_XL
	pm.emission_enabled = true
	pm.emission = UIKit.ORANGE * 0.25
	ped.material_override = pm
	ped.position.y = -0.06
	preview_vp.add_child(ped)
	preview_pivot = Node3D.new()
	preview_vp.add_child(preview_pivot)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.25, 5.2)
	cam.rotation_degrees = Vector3(-3, 0, 0)
	cam.fov = 34
	preview_vp.add_child(cam)
	cam.make_current()

func _apply_view() -> void:
	preview_svc.visible = show_3d
	preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show_3d else SubViewport.UPDATE_DISABLED
	portrait.visible = not show_3d

func _show_model(pl: PlayerData) -> void:
	portrait.setup(pl, Save.my_team.color1, Save.my_team.color2)
	_apply_view()
	if preview_ath and is_instance_valid(preview_ath):
		preview_ath.queue_free()
	var td := Save.my_team
	preview_ath = Athlete.new()
	preview_ath.setup(pl, 0, 1, td.color1, td.color2, true)
	preview_pivot.add_child(preview_ath)
	preview_ath.pos = Vector3.ZERO
	preview_ath.yaw = 0.0
	preview_ath.start_action("fist", 1.4)

func _process(delta: float) -> void:
	if preview_ath and is_instance_valid(preview_ath):
		preview_pivot.rotation.y += delta * 0.6
		preview_ath.action_t += delta
		if preview_ath.action_t > preview_ath.action_dur:
			preview_ath.start_action(["celebrate", "fist", "set", "block", "pass"][randi() % 5], 1.6)

func _fill_center() -> void:
	var keep := center_box.get_child(0)
	for c in center_box.get_children():
		if c != keep:
			c.queue_free()
	var pl := _player()
	_show_model(pl)
	center_box.add_child(UIKit.label("#%d %s" % [pl.number, pl.name], 28, UIKit.INK, true))
	center_box.add_child(UIKit.label("%s　身高 %d　總評 %d" % [PlayerData.ROLE_NAMES[pl.role], pl.height, pl.overall()], 19, UIKit.stat_color(pl.overall())))
	var xpb := UIKit.hbox(8)
	xpb.add_child(UIKit.label("Lv.%d" % pl.level, 22, UIKit.GOLD, true))
	xpb.add_child(UIKit.bar(pl.xp, pl.xp_to_next(), UIKit.GOLD, 150))
	xpb.add_child(UIKit.label("%d/%d" % [pl.xp, pl.xp_to_next()], 16, UIKit.MUTED))
	center_box.add_child(xpb)
	center_box.add_child(UIKit.label("技能點 %d　必殺技 Lv.%d" % [pl.sp_pts, pl.sp_lv], 19, UIKit.ORANGE))
	var tr := UIKit.hbox(8)
	center_box.add_child(tr)
	for pack in TRAIN_PACKS:
		var pk: Dictionary = pack
		var b := UIKit.button("%s +%d 經驗\n%d 金幣" % [pk["name"], pk["xp"], pk["cost"]], func(): _train(pk), 17, 150)
		b.custom_minimum_size.y = 56
		b.disabled = Save.coins() < int(pk["cost"]) or pl.level >= 30
		tr.add_child(b)

func _train(pk: Dictionary) -> void:
	var pl := _player()
	if Save.coins() < int(pk["cost"]):
		return
	Save.add_coins(-int(pk["cost"]))
	var ups := pl.add_xp(int(pk["xp"]))
	Sfx.play("levelup" if ups > 0 else "click")
	if ups > 0:
		Game.show_toast("%s 升到 Lv.%d！獲得 %d 技能點" % [pl.name, pl.level, ups])
	if pl.level >= 10:
		Save.unlock("level10")
	Save.save_game()
	_refresh()

# ------------------------------------------------------------------- tabs ---

func _set_tab(i: int) -> void:
	tab = i
	for k in tab_btns.size():
		tab_btns[k].add_theme_color_override("font_color", UIKit.ORANGE if k == i else UIKit.INK)
	for c in right_box.get_children():
		c.queue_free()
	match i:
		0:
			_tab_stats()
		1:
			_tab_skills()
		2:
			_tab_special()
		3:
			_tab_combos()

static func train_cost(v: int) -> int:
	return 30 + v * 3 + maxi(0, v - 70) * 6

static func skill_cost(n: int) -> int:
	return [250, 600, 1100][clampi(n, 0, 2)]

static func skill_slots(lv: int) -> int:
	return (1 if lv >= 4 else 0) + (1 if lv >= 10 else 0) + (1 if lv >= 18 else 0)

static func special_cost(lv: int) -> Dictionary:
	return {"pts": lv, "coins": 200 * lv}

static func combo_cost(id: String, lv: int) -> int:
	var base: int = DB.COMBOS[id]["cost"]
	return [base, int(base * 1.6), int(base * 2.6)][clampi(lv, 0, 2)]

func _tab_stats() -> void:
	var pl := _player()
	var top := UIKit.hbox(12)
	right_box.add_child(top)
	var radar := Control.new()
	radar.custom_minimum_size = Vector2(230, 210)
	radar.draw.connect(func(): _draw_radar(radar, pl))
	top.add_child(radar)
	var col := UIKit.vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(col)
	col.add_child(UIKit.label("能力訓練：每 +1 花費金幣，越高越貴", 18, UIKit.MUTED))
	for k in PlayerData.STATS:
		var h := UIKit.hbox(8)
		var nl := UIKit.label(PlayerData.STAT_NAMES[k], 19, UIKit.MUTED)
		nl.custom_minimum_size.x = 48
		h.add_child(nl)
		var vl := UIKit.label(str(int(pl.stat(k))), 20, UIKit.stat_color(pl.stat(k)), true)
		vl.custom_minimum_size.x = 36
		h.add_child(vl)
		h.add_child(UIKit.bar(pl.stat(k), 100, UIKit.stat_color(pl.stat(k)), 120))
		var cost := train_cost(int(pl.stat(k)))
		var kk: String = k
		var tb := UIKit.button("+1（%d）" % cost, func():
			if Save.coins() >= cost and int(pl.stats[kk]) < 99:
				Save.add_coins(-cost)
				pl.stats[kk] = int(pl.stats[kk]) + 1
				Sfx.play("levelup")
				Save.save_game()
				_refresh(), 17, 120)
		tb.custom_minimum_size.y = 40
		tb.disabled = Save.coins() < cost or int(pl.stat(k)) >= 99
		h.add_child(tb)
		col.add_child(h)

func _draw_radar(c: Control, pl: PlayerData) -> void:
	var n := PlayerData.STATS.size()
	var ctr := c.size / 2.0 + Vector2(0, 6)
	var r := minf(c.size.x, c.size.y) * 0.36
	var font := UIKit.font_black
	for ring in [0.25, 0.5, 0.75, 1.0]:
		var pts := PackedVector2Array()
		for i in n + 1:
			var ang := -PI / 2.0 + TAU * float(i % n) / n
			pts.append(ctr + Vector2(cos(ang), sin(ang)) * r * ring)
		c.draw_polyline(pts, Color(1, 1, 1, 0.15), 1.5, true)
	var poly := PackedVector2Array()
	for i in n:
		var ang := -PI / 2.0 + TAU * float(i) / n
		var k: String = PlayerData.STATS[i]
		poly.append(ctr + Vector2(cos(ang), sin(ang)) * r * clampf(pl.stat(k) / 100.0, 0.05, 1.0))
		var lp := ctr + Vector2(cos(ang), sin(ang)) * (r + 20.0)
		var txt: String = PlayerData.STAT_NAMES[k]
		var sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		c.draw_string(font, lp - Vector2(sz.x / 2.0, -6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIKit.MUTED)
	c.draw_colored_polygon(poly, Color(UIKit.ORANGE, 0.45))
	poly.append(poly[0])
	c.draw_polyline(poly, UIKit.ORANGE, 2.5, true)

func _tab_skills() -> void:
	var pl := _player()
	var slots := skill_slots(pl.level)
	right_box.add_child(UIKit.label("絕招是被動能力（Lv.4／10／18 各開放一格，目前 %d 格，已學 %d 個）" % [slots, pl.skills.size()], 19, UIKit.GOLD))
	for sk in DB.SKILLS:
		var info: Dictionary = DB.SKILLS[sk]
		if not info["role"].has(pl.role):
			continue
		var has := pl.has_skill(sk)
		var cost2 := skill_cost(pl.skills.size())
		var sk2: String = sk
		var txt := ("✓ " if has else "") + "%s：%s" % [info["name"], info["desc"]]
		if not has:
			txt += "（%d 金幣）" % cost2
		var b2 := UIKit.button(txt, func():
			if not pl.has_skill(sk2) and pl.skills.size() < skill_slots(pl.level) and Save.coins() >= cost2:
				Save.add_coins(-cost2)
				pl.skills.append(sk2)
				Save.unlock("skill_up")
				Sfx.play("achieve")
				_cut_in([pl], "絕招覺醒：" + str(DB.SKILLS[sk2]["name"]), "#%d %s　%s" % [pl.number, pl.name, DB.SKILLS[sk2]["desc"]], UIKit.ORANGE)
				Save.save_game()
				_refresh(), 18, 420)
		b2.custom_minimum_size.y = 50
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b2.disabled = has or pl.skills.size() >= slots or Save.coins() < cost2
		right_box.add_child(b2)

func _special_card(id: String, lv: int, signature: bool) -> Control:
	var info: Dictionary = DB.SPECIALS[id]
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit._sb(UIKit.NAVY_L, 12, Color(str(info["color"])), 3 if signature else 1))
	var v := UIKit.vbox(2)
	p.add_child(v)
	var h := UIKit.hbox(10)
	v.add_child(h)
	h.add_child(UIKit.label(str(info["name"]), 22 if signature else 19, Color(str(info["color"])), true))
	h.add_child(UIKit.label(("專屬　" if signature else "") + {"attack": "進攻", "set": "舉球", "dig": "防守", "serve": "發球", "block": "攔網"}[info["kind"]], 16, UIKit.MUTED))
	var d := UIKit.label(str(info["desc"]) + ("（威力 +%d%%）" % (7 * (lv - 1)) if lv > 1 else ""), 17, UIKit.INK)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	return p

func _tab_special() -> void:
	var pl := _player()
	var how := UIKit.label("比賽中做出好球、得分會累積「熱血」。熱血滿了按 I（手機按「必殺」鍵），你操控的球員下一個動作就會發動必殺技：扣球用專屬必殺，舉球、接球、發球、攔網各有對應的必殺。", 17, UIKit.MUTED)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(how)
	var h := UIKit.hbox(10)
	right_box.add_child(h)
	h.add_child(UIKit.label("必殺技 Lv.%d / 5" % pl.sp_lv, 24, UIKit.GOLD, true))
	if pl.sp_lv < 5:
		var c := special_cost(pl.sp_lv)
		var b := UIKit.button("升級（技能點 %d＋%d 金幣）" % [c["pts"], c["coins"]], func():
			var c2 := special_cost(pl.sp_lv)
			if pl.sp_pts >= int(c2["pts"]) and Save.coins() >= int(c2["coins"]) and pl.sp_lv < 5:
				pl.sp_pts -= int(c2["pts"])
				Save.add_coins(-int(c2["coins"]))
				pl.sp_lv += 1
				Sfx.play("achieve")
				_cut_in([pl], "%s Lv.%d" % [DB.SPECIALS[pl.special_id()]["name"], pl.sp_lv], "#%d %s　必殺技強化！" % [pl.number, pl.name], Color(str(DB.SPECIALS[pl.special_id()]["color"])))
				Save.save_game()
				_refresh(), 18, 300, true)
		b.disabled = pl.sp_pts < int(c["pts"]) or Save.coins() < int(c["coins"])
		h.add_child(b)
	right_box.add_child(UIKit.label("技能點靠升級取得（每升 1 級 +1）", 16, UIKit.MUTED))
	right_box.add_child(_special_card(pl.special_id(), pl.sp_lv, true))
	for id in ["god_set", "guard", "comet", "sky_wall"]:
		right_box.add_child(_special_card(id, pl.sp_lv, false))

func _cut_in(cast: Array, title: String, sub: String, col: Color) -> void:
	var td := Save.my_team
	var arr: Array = []
	for p in cast:
		arr.append({"data": p, "c1": td.color1, "c2": td.color2})
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.init_theme()
	layer.add_child(root)
	CutIn.show_on(root, arr, title, sub, col, 1.7)
	get_tree().create_timer(1.8).timeout.connect(func(): if is_instance_valid(layer): layer.queue_free())

## Starting setter + the first starter of the partner role (any player as fallback).
func _combo_cast(id: String) -> Array:
	var t := Save.my_team
	var roles: Array = DB.COMBOS[id]["roles"]
	var out: Array = []
	for r in roles:
		var found: PlayerData = null
		for i in t.lineup:
			if t.players[i].role == r:
				found = t.players[i]
				break
		if found == null:
			for q in t.players:
				if q.role == r:
					found = q
					break
		if found:
			out.append(found)
	return out

func _tab_combos() -> void:
	var t := Save.my_team
	var owned: Dictionary = Save.data.get("combos", {})
	var how := UIKit.label("組合技是全隊共用的：舉球員和攻手搭檔。熱血滿時發動，舉球員把球舉給搭檔就會觸發（你操控兩人其中一位即可）。等級越高威力越大。", 17, UIKit.MUTED)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(how)
	for id in DB.COMBOS:
		var info: Dictionary = DB.COMBOS[id]
		var lv := int(owned.get(id, 0))
		var col := Color(str(info["color"]))
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit._sb(UIKit.NAVY_L, 12, col if lv > 0 else Color(1, 1, 1, 0.1), 2))
		right_box.add_child(p)
		var v := UIKit.vbox(4)
		p.add_child(v)
		var h := UIKit.hbox(10)
		v.add_child(h)
		h.add_child(UIKit.label(str(info["name"]), 22, col if lv > 0 else UIKit.MUTED, true))
		var roles: Array = info["roles"]
		h.add_child(UIKit.label("%s ＋ %s" % [PlayerData.ROLE_NAMES[roles[0]], PlayerData.ROLE_NAMES[roles[1]]], 17, UIKit.MUTED))
		h.add_child(UIKit.expand(UIKit.spacer()))
		h.add_child(UIKit.label("未解鎖" if lv == 0 else "Lv.%d / 3" % lv, 18, UIKit.GOLD if lv > 0 else UIKit.MUTED, true))
		var d := UIKit.label(str(info["desc"]) + ("（威力 +%d%%）" % (10 * (lv - 1)) if lv > 1 else ""), 17, UIKit.INK)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)
		var names := []
		for i in t.lineup:
			var q: PlayerData = t.players[i]
			if roles.has(q.role):
				names.append("#%d %s" % [q.number, q.name])
		v.add_child(UIKit.label("先發搭檔：" + ("、".join(names) if not names.is_empty() else "無"), 16, UIKit.MUTED))
		if lv < 3:
			var cost := combo_cost(id, lv)
			var cid: String = id
			var b := UIKit.button(("解鎖" if lv == 0 else "升級") + "（%d 金幣）" % cost, func():
				var cur := int((Save.data.get("combos", {}) as Dictionary).get(cid, 0))
				var c2 := combo_cost(cid, cur)
				if Save.coins() >= c2 and cur < 3:
					Save.add_coins(-c2)
					var cmb: Dictionary = Save.data.get("combos", {})
					cmb[cid] = cur + 1
					Save.data["combos"] = cmb
					Sfx.play("achieve")
					_cut_in(_combo_cast(cid), "%s Lv.%d" % [DB.COMBOS[cid]["name"], cur + 1], "組合技" + ("解鎖！" if cur == 0 else "強化！"), Color(str(DB.COMBOS[cid]["color"])))
					Save.save_game()
					_refresh(), 18, 240, lv == 0)
			b.disabled = Save.coins() < cost
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			v.add_child(b)

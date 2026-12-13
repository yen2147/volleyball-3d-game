extends ScreenBase
## Club management: roster & lineup, training & skills, transfer market.

var args := {}
var tab := 0
var content: Control
var sel_player := 0
var swap_first := -1
var tab_btns: Array[Button] = []

func init_args(a: Dictionary) -> void:
	args = a
	tab = int(a.get("tab", 0))

func _ready() -> void:
	var back: String = args.get("back", "res://scripts/ui/screens/title_screen.gd")
	build_frame("球隊管理", func():
		Save.save_game()
		Game.goto(back))
	var tabs := UIKit.hbox(10)
	body.add_child(tabs)
	var names := ["球員與先發", "訓練與技能", "轉會市場"]
	for i in names.size():
		var ii := i
		var b := UIKit.button(names[i], func(): _set_tab(ii), 24, 220)
		tabs.add_child(b)
		tab_btns.append(b)
	tabs.add_child(UIKit.expand(UIKit.spacer()))
	tabs.add_child(UIKit.label("球隊評價 %d" % Save.my_team.rating(), 24, UIKit.INK, true))
	_set_tab(tab)

func _set_tab(i: int) -> void:
	tab = i
	for k in tab_btns.size():
		tab_btns[k].add_theme_color_override("font_color", UIKit.ORANGE if k == i else UIKit.INK)
	if content:
		content.queue_free()
	match i:
		0:
			content = _roster()
		1:
			content = _training()
		2:
			content = _market()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(content)
	refresh_coins()

func _slot_name(slot: int) -> String:
	return ["舉球", "主攻1", "攔中2", "副攻", "主攻2", "攔中1"][slot]

func _roster() -> Control:
	var t := Save.my_team
	var p := UIKit.panel(16)
	var v := UIKit.vbox(6)
	p.add_child(UIKit.scroll(v))
	var tip := "點選一位先發球員，再點一位替補球員即可交換。" if swap_first < 0 else "已選擇 %s，請點選要交換的球員（點同一人取消）" % t.players[swap_first].name
	v.add_child(UIKit.label(tip, 20, UIKit.GOLD if swap_first >= 0 else UIKit.MUTED))
	var order: Array = t.lineup.duplicate()
	for i in t.players.size():
		if not order.has(i):
			order.append(i)
	for i in order:
		var pl: PlayerData = t.players[i]
		var slot := t.lineup.find(i)
		var row := UIKit.hbox(12)
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := UIKit._sb(UIKit.NAVY_XL if slot >= 0 else UIKit.NAVY_L, 12, UIKit.ORANGE if swap_first == i else Color(1, 1, 1, 0.05), 3)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UIKit._sb(sb.bg_color.lightened(0.1), 12, UIKit.ORANGE, 2))
		var ii: int = i
		b.pressed.connect(func(): _tap_player(ii))
		var inner := UIKit.hbox(14)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 14
		b.add_child(inner)
		var tag := UIKit.label(("先發・" + _slot_name(slot)) if slot >= 0 else "替補", 19, UIKit.GOLD if slot >= 0 else UIKit.MUTED)
		tag.custom_minimum_size.x = 110
		inner.add_child(tag)
		var nm := UIKit.label("#%d %s" % [pl.number, pl.name], 22, UIKit.INK, true)
		nm.custom_minimum_size.x = 180
		inner.add_child(nm)
		var rl := UIKit.label("%s Lv.%d" % [PlayerData.ROLE_NAMES[pl.role], pl.level], 19, UIKit.MUTED)
		rl.custom_minimum_size.x = 150
		inner.add_child(rl)
		var ov := UIKit.label("總評 %d" % pl.overall(), 21, UIKit.stat_color(pl.overall()), true)
		ov.custom_minimum_size.x = 100
		inner.add_child(ov)
		for k in PlayerData.STATS:
			var sl := UIKit.label("%s%d" % [PlayerData.STAT_NAMES[k], pl.stat(k)], 17, UIKit.stat_color(pl.stat(k)))
			sl.custom_minimum_size.x = 70
			inner.add_child(sl)
		var sks := []
		for s in pl.skills:
			sks.append(DB.SKILLS[s]["name"])
		inner.add_child(UIKit.label("、".join(sks), 17, UIKit.ORANGE))
		for c in inner.get_children():
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(b)
	return p

func _tap_player(i: int) -> void:
	var t := Save.my_team
	if swap_first < 0:
		swap_first = i
	elif swap_first == i:
		swap_first = -1
	else:
		var a := t.lineup.find(swap_first)
		var b := t.lineup.find(i)
		if a >= 0 and b >= 0:
			t.lineup[a] = i
			t.lineup[b] = swap_first
		elif a >= 0:
			t.lineup[a] = i
		elif b >= 0:
			t.lineup[b] = swap_first
		swap_first = -1
		Save.save_game()
		Game.show_toast("先發陣容已更新")
	_set_tab(0)

func _train_cost(v: int) -> int:
	return 30 + v * 3 + maxi(0, v - 70) * 6

func _skill_cost(n: int) -> int:
	return [250, 600, 1100][clampi(n, 0, 2)]

func _skill_slots(lv: int) -> int:
	return (1 if lv >= 4 else 0) + (1 if lv >= 10 else 0) + (1 if lv >= 18 else 0)

func _training() -> Control:
	var t := Save.my_team
	var row := UIKit.hbox(14)
	var lp := UIKit.panel(12)
	lp.custom_minimum_size.x = 330
	row.add_child(lp)
	var lv := UIKit.vbox(6)
	lp.add_child(UIKit.scroll(lv))
	for i in t.players.size():
		var pl: PlayerData = t.players[i]
		var ii := i
		var b := UIKit.button("#%d %s Lv.%d" % [pl.number, pl.name, pl.level], func():
			sel_player = ii
			_set_tab(1), 21, 300)
		if i == sel_player:
			b.add_theme_stylebox_override("normal", UIKit._sb(UIKit.ORANGE_D, 14, UIKit.ORANGE))
		lv.add_child(b)
	var rp := UIKit.panel(18)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rp)
	var rv := UIKit.vbox(8)
	rp.add_child(UIKit.scroll(rv))
	var pl: PlayerData = t.players[sel_player]
	rv.add_child(UIKit.label("#%d %s　%s　身高 %d 公分　總評 %d" % [pl.number, pl.name, PlayerData.ROLE_NAMES[pl.role], pl.height, pl.overall()], 26, UIKit.INK, true))
	var xpb := UIKit.hbox(10)
	xpb.add_child(UIKit.label("Lv.%d" % pl.level, 22, UIKit.GOLD))
	xpb.add_child(UIKit.bar(pl.xp, pl.xp_to_next(), UIKit.GOLD, 260))
	xpb.add_child(UIKit.label("%d / %d 經驗（比賽中獲得）" % [pl.xp, pl.xp_to_next()], 18, UIKit.MUTED))
	rv.add_child(xpb)
	for k in PlayerData.STATS:
		var h := UIKit.hbox(12)
		var nl := UIKit.label(PlayerData.STAT_NAMES[k], 22, UIKit.MUTED)
		nl.custom_minimum_size.x = 70
		h.add_child(nl)
		h.add_child(UIKit.bar(pl.stat(k), 100, UIKit.stat_color(pl.stat(k)), 300))
		var vl := UIKit.label(str(int(pl.stat(k))), 22, UIKit.INK, true)
		vl.custom_minimum_size.x = 48
		h.add_child(vl)
		var cost := _train_cost(int(pl.stat(k)))
		var kk: String = k
		var tb := UIKit.button("訓練 +1（%d 金幣）" % cost, func():
			if Save.coins() >= cost and int(pl.stats[kk]) < 99:
				Save.add_coins(-cost)
				pl.stats[kk] = int(pl.stats[kk]) + 1
				Sfx.play("levelup")
				Save.save_game()
				_set_tab(1), 19, 230)
		tb.custom_minimum_size.y = 50
		tb.disabled = Save.coins() < cost or int(pl.stat(k)) >= 99
		h.add_child(tb)
		rv.add_child(h)
	rv.add_child(UIKit.spacer(0, 6))
	var slots := _skill_slots(pl.level)
	rv.add_child(UIKit.label("絕招（Lv.4／10／18 各開放一格，目前 %d 格，已學 %d 個）" % [slots, pl.skills.size()], 22, UIKit.GOLD))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	rv.add_child(g)
	for sk in DB.SKILLS:
		var info: Dictionary = DB.SKILLS[sk]
		if not info["role"].has(pl.role):
			continue
		var has := pl.has_skill(sk)
		var cost2 := _skill_cost(pl.skills.size())
		var sk2: String = sk
		var txt := ("✓ " if has else "") + "%s：%s" % [info["name"], info["desc"]]
		if not has:
			txt += "（%d 金幣）" % cost2
		var b2 := UIKit.button(txt, func():
			if not pl.has_skill(sk2) and pl.skills.size() < _skill_slots(pl.level) and Save.coins() >= cost2:
				Save.add_coins(-cost2)
				pl.skills.append(sk2)
				Save.unlock("skill_up")
				Sfx.play("achieve")
				Save.save_game()
				_set_tab(1), 18, 440)
		b2.custom_minimum_size.y = 52
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.disabled = has or pl.skills.size() >= slots or Save.coins() < cost2
		g.add_child(b2)
	return row

func _market() -> Control:
	var t := Save.my_team
	var p := UIKit.panel(18)
	var v := UIKit.vbox(10)
	p.add_child(UIKit.scroll(v))
	var tier := 1
	if Career.active():
		tier = int(Career.state()["tier"])
	v.add_child(UIKit.label("每個新球季會刷新市場名單。球隊最多 12 人；替補球員可以釋出換回部分金幣。", 20, UIKit.MUTED))
	var mk := DB.market_players(int(Save.data.get("market_seed", 1001)), tier)
	var bought: Array = Save.data.get("market_bought", [])
	for pl in mk:
		var h := UIKit.hbox(14)
		h.add_child(UIKit.label("#%d %s" % [pl.number, pl.name], 24, UIKit.INK, true))
		h.add_child(UIKit.label("%s　總評 %d　身高 %d" % [PlayerData.ROLE_NAMES[pl.role], pl.overall(), pl.height], 20, UIKit.stat_color(pl.overall())))
		var sts := []
		for k in PlayerData.STATS:
			sts.append("%s%d" % [PlayerData.STAT_NAMES[k], pl.stat(k)])
		h.add_child(UIKit.label(" ".join(sts), 17, UIKit.MUTED))
		h.add_child(UIKit.expand(UIKit.spacer()))
		var done := bought.has(pl.id)
		var pl2: PlayerData = pl
		var b := UIKit.button("已簽約" if done else "簽約 %d 金幣" % pl.price, func():
			if Save.coins() >= pl2.price and t.players.size() < 12:
				Save.add_coins(-pl2.price)
				var np := pl2.clone()
				var used := []
				for q in t.players:
					used.append(q.number)
				while used.has(np.number):
					np.number = np.number % 30 + 1
				np.id = "dawn_m%d_%d" % [Time.get_ticks_msec(), randi() % 1000]
				t.players.append(np)
				bought.append(pl2.id)
				Save.data["market_bought"] = bought
				Save.unlock("recruit")
				Sfx.play("achieve")
				Save.save_game()
				_set_tab(2), 20, 220, true)
		b.disabled = done or Save.coins() < pl.price or t.players.size() >= 12
		h.add_child(b)
		v.add_child(h)
	v.add_child(UIKit.spacer(0, 8))
	v.add_child(UIKit.label("釋出替補球員（球隊至少保留 8 人）", 22, UIKit.GOLD))
	for i in t.players.size():
		if t.lineup.has(i) or t.players.size() <= 8:
			continue
		var pl: PlayerData = t.players[i]
		var refund := maxi(40, pl.overall() * 3)
		var ii := i
		var h2 := UIKit.hbox(14)
		h2.add_child(UIKit.label("#%d %s　%s　總評 %d" % [pl.number, pl.name, PlayerData.ROLE_NAMES[pl.role], pl.overall()], 22))
		h2.add_child(UIKit.button("釋出（+%d）" % refund, func():
			Save.add_coins(refund)
			var removed := t.players[ii]
			t.players.remove_at(ii)
			for k in t.lineup.size():
				if t.lineup[k] > ii:
					t.lineup[k] -= 1
			Save.save_game()
			_set_tab(2), 19, 200))
		v.add_child(h2)
	return p

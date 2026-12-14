extends ScreenBase
## Club management: roster & lineup and the transfer market (training lives in 球員養成).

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
	var names := ["球員與先發", "球員養成 ▶", "轉會市場"]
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
			Game.goto("res://scripts/ui/screens/growth_screen.gd", {"back": "res://scripts/ui/screens/team_screen.gd"})
			return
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

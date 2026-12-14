extends ScreenBase
## Main menu.

func _ready() -> void:
	backdrop = MenuBackdrop.new()
	Game.main.add_child(backdrop)
	Sfx.music("menu")
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.04, 0.10, 0.92))
	grad.set_color(1, Color(0.02, 0.04, 0.10, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sl := int(maxf(48.0, Game.safe_left + 20.0))
	margin.add_theme_constant_override("margin_left", sl)
	margin.add_theme_constant_override("margin_right", sl)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var row := UIKit.hbox(40)
	margin.add_child(row)
	var left := UIKit.vbox(10)
	left.custom_minimum_size.x = 470
	row.add_child(left)
	var logo := UIKit.title("SPIKE RISE", 78)
	logo.add_theme_color_override("font_color", UIKit.ORANGE)
	left.add_child(logo)
	var sub := UIKit.title("衝天排球", 40)
	left.add_child(sub)
	left.add_child(UIKit.label("從城市小隊到天際之巔的 6 人制排球之路", 22, UIKit.MUTED))
	left.add_child(UIKit.spacer(0, 6))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	left.add_child(grid)
	var first := not bool(Save.data.get("tutorial_done", false))
	if first:
		var tb := UIKit.button("▶ 新手教學（推薦）", func(): Game.goto("res://scripts/ui/screens/training_screen.gd", {"start_tutorial": true}), 28, 470, true)
		left.add_child(tb)
		left.move_child(tb, 4)
	grid.add_child(UIKit.button("生涯聯賽", func(): Game.goto("res://scripts/ui/screens/career_screen.gd"), 28, 229, not first))
	grid.add_child(UIKit.button("快速比賽", func(): Game.goto("res://scripts/ui/screens/quick_screen.gd"), 28, 229))
	grid.add_child(UIKit.button("錦標賽", func(): Game.goto("res://scripts/ui/screens/cup_screen.gd"), 28, 229))
	grid.add_child(UIKit.button("訓練中心", func(): Game.goto("res://scripts/ui/screens/training_screen.gd"), 28, 229))
	grid.add_child(UIKit.button("球隊管理", func(): Game.goto("res://scripts/ui/screens/team_screen.gd"), 28, 229))
	grid.add_child(UIKit.button("球員養成", func(): Game.goto("res://scripts/ui/screens/growth_screen.gd"), 28, 229, true))
	var bottom := UIKit.hbox(12)
	left.add_child(bottom)
	bottom.add_child(UIKit.button("成就", func(): Game.goto("res://scripts/ui/screens/achievements_screen.gd"), 26, 229))
	bottom.add_child(UIKit.button("設定", func(): Game.goto("res://scripts/ui/screens/settings_screen.gd"), 26, 229))
	row.add_child(UIKit.expand(UIKit.spacer()))
	# club card
	var card := UIKit.panel(22)
	card.size_flags_vertical = Control.SIZE_SHRINK_END
	card.custom_minimum_size.x = 380
	row.add_child(card)
	var cv := UIKit.vbox(8)
	card.add_child(cv)
	var t := Save.my_team
	var hh := UIKit.hbox(10)
	hh.add_child(UIKit.color_chip(t.color1, Vector2(18, 44)))
	hh.add_child(UIKit.title(t.name, 34))
	cv.add_child(hh)
	cv.add_child(UIKit.label("球隊評價 %d　金幣 %d" % [t.rating(), Save.coins()], 22, UIKit.INK))
	var st: Dictionary = Save.data["stats"]
	cv.add_child(UIKit.label("戰績 %d 勝 %d 敗　冠軍 %d 座" % [st["wins"], int(st["matches"]) - int(st["wins"]), int(st.get("titles", 0)) + int(st.get("cups", 0))], 22, UIKit.MUTED))
	var c: Dictionary = Save.data.get("career", {})
	if not c.is_empty():
		cv.add_child(UIKit.label("生涯：%s 第 %d 季" % [DB.TIERS[int(c.get("tier", 1)) - 1]["name"], int(c.get("season", 1))], 22, UIKit.GOLD))
	var ach: int = Save.data["achievements"].size()
	cv.add_child(UIKit.label("成就 %d / %d" % [ach, DB.ACHIEVEMENTS.size()], 20, UIKit.MUTED))
	_daily_box(cv)

## 每日任務: three missions per day, claimed here for coins.
func _daily_box(cv: VBoxContainer) -> void:
	cv.add_child(UIKit.label("每日任務", 22, UIKit.GOLD))
	var ms: Array = Save.daily()["missions"]
	for i in ms.size():
		var m: Dictionary = ms[i]
		var info: Dictionary = DB.DAILY_POOL[m["id"]]
		var goal: int = int(info["goal"])
		var prog: int = int(m["progress"])
		var r := UIKit.hbox(8)
		cv.add_child(r)
		var done: bool = prog >= goal
		var col: Color = UIKit.MUTED if m["claimed"] else (UIKit.INK if done else UIKit.MUTED)
		r.add_child(UIKit.expand(UIKit.label("%s（%d/%d）" % [info["text"], prog, goal], 17, col)))
		if m["claimed"]:
			r.add_child(UIKit.label("已領取", 17, UIKit.MUTED))
		elif done:
			var idx := i
			r.add_child(UIKit.button("領 %d" % int(info["coins"]), func():
				var got := Save.daily_claim(idx)
				if got > 0:
					Sfx.play("achieve")
					Game.goto("res://scripts/ui/screens/title_screen.gd"), 17, 96, true))
		else:
			r.add_child(UIKit.label("+%d" % int(info["coins"]), 17, UIKit.GOLD))

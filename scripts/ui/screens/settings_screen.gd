extends ScreenBase
## Settings: audio, assists, camera, quality, data.

func _ready() -> void:
	build_frame("設定", func():
		Save.save_game()
		Game.goto("res://scripts/ui/screens/title_screen.gd"))
	var p := UIKit.panel(24)
	body.add_child(UIKit.scroll(p))
	var v := UIKit.vbox(12)
	p.add_child(v)
	v.add_child(UIKit.row("音樂音量", _slider("music")))
	v.add_child(UIKit.row("音效音量", _slider("sfx")))
	v.add_child(UIKit.row("自動跑位", _toggle("auto_move", ["關（自己移動球員）", "開（專心抓時機，推薦）"])))
	v.add_child(UIKit.row("必殺技動畫", _toggle("cutin", ["關（只顯示招式名稱）", "開（立繪跳出）"])))
	v.add_child(UIKit.row("接球輔助", UIKit.selector(3, int(Save.setting("assist")), func(i): return ["關閉：沒按就漏接", "標準：沒按時自動接（品質較差）", "完全：扣球也會自動出手"][i], func(i): Save.set_setting("assist", i), 520)))
	v.add_child(UIKit.row("落點提示", _toggle("marker", ["關", "開"])))
	v.add_child(UIKit.row("比賽速度", UIKit.selector(3, [0.78, 0.88, 1.0].find(snappedf(float(Save.setting("speed")), 0.01)) if [0.78, 0.88, 1.0].has(snappedf(float(Save.setting("speed")), 0.01)) else 1, func(i): return ["慢速（較好反應）", "標準", "真實速度"][i], func(i): Save.set_setting("speed", [0.78, 0.88, 1.0][i]), 520)))
	v.add_child(UIKit.row("每局分數", UIKit.selector(3, [15, 21, 25].find(int(Save.data["settings"].get("points", 15))), func(i): return "%d 分（生涯與盃賽）" % [15, 21, 25][i], func(i): Save.set_setting("points", [15, 21, 25][i]), 520)))
	v.add_child(UIKit.row("鏡頭", UIKit.selector(2, int(Save.setting("camera")), func(i): return ["轉播視角", "近距離"][i], func(i): Save.set_setting("camera", i), 520)))
	v.add_child(UIKit.row("畫質", UIKit.selector(2, int(Save.setting("quality")), func(i): return ["流暢（手機推薦）", "高畫質（陰影、反鋸齒、光暈）"][i], func(i): Save.set_setting("quality", i), 520)))
	if Game.is_web and not Game.is_ios:
		# iPhone Safari has no fullscreen API (add to home screen instead)
		v.add_child(UIKit.row("全螢幕", UIKit.button("切換全螢幕", func():
			if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN), 24, 300)))
	v.add_child(UIKit.spacer(0, 10))
	var reset := UIKit.button("清除所有存檔（無法復原）", func(): _confirm_reset(), 22, 400)
	reset.add_theme_color_override("font_color", UIKit.RED)
	v.add_child(UIKit.row("資料", reset))
	v.add_child(UIKit.label("進度會自動儲存在這台裝置的瀏覽器中。", 20, UIKit.MUTED))

func _slider(key: String) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(Save.setting(key))
	s.custom_minimum_size = Vector2(420, 40)
	s.value_changed.connect(func(v):
		Save.set_setting(key, v)
		Sfx.set_volumes()
		Sfx.play("click"))
	return s

func _toggle(key: String, labels: Array) -> HBoxContainer:
	return UIKit.selector(2, 1 if Save.setting(key) else 0, func(i): return labels[i], func(i): Save.set_setting(key, i == 1), 520)

func _confirm_reset() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var p := UIKit.panel(30)
	c.add_child(p)
	var v := UIKit.vbox(16)
	p.add_child(v)
	v.add_child(UIKit.title("確定要清除存檔？", 36))
	v.add_child(UIKit.label("球隊、金幣、生涯與成就都會重置。", 24))
	var h := UIKit.hbox(12)
	v.add_child(h)
	h.add_child(UIKit.button("取消", func(): dim.queue_free(), 26, 200))
	h.add_child(UIKit.button("清除", func():
		Save.reset()
		Game.goto("res://scripts/ui/screens/title_screen.gd"), 26, 200, true))

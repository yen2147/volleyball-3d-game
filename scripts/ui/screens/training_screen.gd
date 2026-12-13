extends ScreenBase
## Training centre: tutorial and the six skill drills.

var args := {}

func init_args(a: Dictionary) -> void:
	args = a

func _ready() -> void:
	build_frame("訓練中心", func(): Game.goto("res://scripts/ui/screens/title_screen.gd"))
	Sfx.music("menu")
	if args.get("start_tutorial", false):
		_launch.call_deferred("tutorial")
		return
	var row := UIKit.hbox(18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var lp := UIKit.panel(20)
	lp.custom_minimum_size.x = 420
	row.add_child(lp)
	var lv := UIKit.vbox(12)
	lp.add_child(lv)
	lv.add_child(UIKit.title("新手教學", 34))
	lv.add_child(UIKit.label("6 個步驟帶你學會發、接、舉、扣、攔、防。\n每一步 3 球（舉球 7 球），\n完成可獲得成就與金幣。", 22, UIKit.MUTED))
	lv.add_child(UIKit.button("開始教學" + ("（已完成）" if Save.data.get("tutorial_done", false) else ""), func(): _launch("tutorial"), 28, 380, true))
	lv.add_child(UIKit.spacer(0, 10))
	lv.add_child(UIKit.label("操作方式", 24, UIKit.GOLD, true))
	var ctl_text := "WASD／方向鍵＝方向與瞄準\nJ／空白鍵／滑鼠左鍵＝擊球（接、舉、扣、發）\nK／Shift／滑鼠右鍵＝跳躍（扣球起跳、攔網、跳發；沒事時＝魚躍救球）\nL／滑鼠中鍵＝吊球、二次球　Esc＝暫停\n舉球：方向鍵 8 方向選位置"
	if Game.is_touch:
		ctl_text = "左半邊拖曳＝方向與瞄準\n舉球時在左半邊往方向滑動，選擇舉球位置\n右側橘色鍵＝擊球（接、舉、扣、發）\n藍色鍵＝跳躍（扣球起跳、攔網、跳發；沒事時＝魚躍救球）\n小按鈕＝吊球、二次球"
	var ctl := UIKit.label(ctl_text, 20)
	ctl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctl.custom_minimum_size.x = 380
	lv.add_child(ctl)
	var rp := UIKit.panel(20)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rp)
	var rv := UIKit.vbox(10)
	rp.add_child(rv)
	rv.add_child(UIKit.label("技能訓練（每顆星 +20 金幣，全部 1 星與 3 星有成就）", 22, UIKit.MUTED))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 12)
	rv.add_child(g)
	var D = load("res://scripts/match/drills.gd")
	for k in ["receive", "set", "spike", "block", "dig", "serve"]:
		var st := Save.training_stars(k)
		var kk: String = k
		var b := UIKit.button("%s　%s" % [D.INFO[k]["name"], "★".repeat(st) + "☆".repeat(3 - st)], func(): _launch(kk), 26, 330)
		g.add_child(b)

func _launch(kind: String) -> void:
	var away := DB.team("academy")
	var diff := 1
	if kind in ["block", "dig"]:
		away = DB.team("steel")
		diff = 2
	var cfg := {"home": Save.my_team, "away": away, "human": 0, "difficulty": diff, "sets_to_win": 1, "points": 99,
		"arena": 0, "mode": "drill", "seed": Time.get_ticks_usec(), "drill_script": "res://scripts/match/drills.gd", "drill_kind": kind}
	Game.start_match(cfg, func(_res): Game.goto("res://scripts/ui/screens/training_screen.gd"))

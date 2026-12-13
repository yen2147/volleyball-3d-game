extends ScreenBase
## Career hub: next fixture, league table / playoff bracket, season flow.

var diff := 1

func _ready() -> void:
	build_frame("生涯聯賽", func(): Game.goto("res://scripts/ui/screens/title_screen.gd"))
	Sfx.music("menu")
	diff = int(Save.setting("difficulty"))
	if not Career.active():
		_intro()
		return
	var c := Career.state()
	var tier: int = c["tier"]
	header.get_child(1).text = "生涯聯賽・%s 第 %d 季" % [DB.TIERS[tier - 1]["name"], c["season"]]
	var row := UIKit.hbox(18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var left := UIKit.vbox(12)
	left.custom_minimum_size.x = 470
	row.add_child(left)
	var fx := Career.next_fixture()
	var card := UIKit.panel(22)
	left.add_child(card)
	var cv := UIKit.vbox(10)
	card.add_child(cv)
	if fx.is_empty():
		cv.add_child(UIKit.title("本季結束", 36))
		if c["champion"] == Career.ME:
			cv.add_child(UIKit.label("★ 恭喜奪冠！", 30, UIKit.GOLD, true))
		elif c["champion"] != "":
			cv.add_child(UIKit.label("冠軍：" + Career.team_of(c["champion"]).name, 24))
		var max_tier: int = c["max_tier"]
		for t in range(1, max_tier + 1):
			var lbl: String = "開始新球季：" + DB.TIERS[t - 1]["name"]
			var tt := t
			cv.add_child(UIKit.button(lbl, func():
				Career.new_season(tt)
				Game.goto("res://scripts/ui/screens/career_screen.gd"), 24, 420, t == max_tier))
	else:
		var opp := Career.team_of(fx["opp"])
		cv.add_child(UIKit.label(fx["label"], 24, UIKit.GOLD, true))
		var vs := UIKit.hbox(10)
		vs.add_child(UIKit.color_chip(Save.my_team.color1, Vector2(14, 40)))
		vs.add_child(UIKit.label(Save.my_team.name, 30, UIKit.INK, true))
		vs.add_child(UIKit.label("VS", 26, UIKit.MUTED))
		vs.add_child(UIKit.color_chip(opp.color1, Vector2(14, 40)))
		vs.add_child(UIKit.label(opp.name, 30, UIKit.INK, true))
		cv.add_child(vs)
		cv.add_child(UIKit.label("評價 %d  vs  %d　「%s」" % [Save.my_team.rating(), opp.rating(), opp.motto], 22, UIKit.MUTED))
		cv.add_child(UIKit.row("難度", UIKit.selector(DB.DIFFICULTY.size(), diff, func(i): return DB.DIFFICULTY[i]["name"], func(i):
			diff = i
			Save.set_setting("difficulty", i), 180), 90))
		cv.add_child(UIKit.label("三戰兩勝・每局 %d 分" % _points(), 20, UIKit.MUTED))
		cv.add_child(UIKit.button("開始比賽", func(): _play(fx), 30, 420, true))
	var hb := UIKit.hbox(10)
	hb.add_child(UIKit.button("球隊管理", func(): Game.goto("res://scripts/ui/screens/team_screen.gd", {"back": "res://scripts/ui/screens/career_screen.gd"}), 24, 225))
	hb.add_child(UIKit.button("轉會市場", func(): Game.goto("res://scripts/ui/screens/team_screen.gd", {"back": "res://scripts/ui/screens/career_screen.gd", "tab": 2}), 24, 225))
	left.add_child(hb)
	var recent: Array = c["results"]
	if not recent.is_empty():
		var rp := UIKit.panel(14)
		left.add_child(rp)
		var rv := UIKit.vbox(4)
		rp.add_child(rv)
		rv.add_child(UIKit.label("近期戰績", 20, UIKit.MUTED))
		for i in range(maxi(0, recent.size() - 4), recent.size()):
			var r: Dictionary = recent[i]
			var w: bool = r["my"] > r["their"]
			rv.add_child(UIKit.label("%s　%s %d:%d %s" % ["勝" if w else "敗", r["label"], r["my"], r["their"], Career.team_of(r["opp"]).name], 20, UIKit.GREEN if w else UIKit.RED))
	# table / bracket
	var tp := UIKit.panel(18)
	tp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tp)
	var tv := UIKit.vbox(6)
	tp.add_child(tv)
	if c["phase"] in ["semi", "final"] or (c["phase"] == "done" and not c["playoff"].is_empty() and c["playoff"].has("final")):
		_bracket(tv, c)
	tv.add_child(UIKit.label("積分榜（前 4 名晉級季後賽）", 22, UIKit.MUTED))
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 22)
	g.add_theme_constant_override("v_separation", 4)
	tv.add_child(g)
	for h in ["#", "球隊", "勝", "敗", "局數", "積分"]:
		g.add_child(UIKit.label(h, 20, UIKit.MUTED))
	var st := Career.standings()
	for i in st.size():
		var r: Dictionary = st[i]
		var me: bool = r["id"] == Career.ME
		var col := UIKit.GOLD if me else (UIKit.INK if i < 4 else UIKit.MUTED)
		g.add_child(UIKit.label(str(i + 1), 21, col))
		g.add_child(UIKit.label(Career.team_of(r["id"]).name, 21, col, me))
		g.add_child(UIKit.label(str(r["w"]), 21, col))
		g.add_child(UIKit.label(str(r["l"]), 21, col))
		g.add_child(UIKit.label("%d-%d" % [r["sw"], r["sl"]], 21, col))
		g.add_child(UIKit.label(str(r["pts"]), 21, col, true))

func _bracket(v: VBoxContainer, c: Dictionary) -> void:
	v.add_child(UIKit.label("季後賽", 22, UIKit.GOLD, true))
	for p in c["playoff"].get("semi", []):
		v.add_child(UIKit.label("準決賽：%s vs %s" % [Career.team_of(p[0]).name, Career.team_of(p[1]).name], 20))
	if c["playoff"].has("final"):
		var f: Array = c["playoff"]["final"]
		v.add_child(UIKit.label("冠軍賽：%s vs %s" % [Career.team_of(f[0]).name, Career.team_of(f[1]).name], 20, UIKit.ORANGE))
	v.add_child(UIKit.spacer(0, 8))

func _points() -> int:
	return int(Save.data["settings"].get("points", 15))

func _intro() -> void:
	var p := UIKit.panel(30)
	body.add_child(p)
	var v := UIKit.vbox(14)
	p.add_child(v)
	v.add_child(UIKit.title("帶領曙光隊登上天際之巔", 40))
	v.add_child(UIKit.label("你是剛成立的「曙光隊」隊長。從城市聯賽出發，奪冠就能升上全國聯賽，最後挑戰天際冠軍盃。\n每場比賽都會讓球員累積經驗升級；贏球賺取金幣，可以加強訓練、學習絕招、從轉會市場簽下新球員。\n例行賽 7 輪，前 4 名晉級季後賽（準決賽、冠軍賽）。", 24, UIKit.INK))
	v.add_child(UIKit.button("開始第一個球季", func():
		Career.new_season(1)
		Game.goto("res://scripts/ui/screens/career_screen.gd"), 30, 420, true))

func _play(fx: Dictionary) -> void:
	var c := Career.state()
	var tier: int = c["tier"]
	var opp := Career.team_of(fx["opp"])
	var cfg := {"home": Save.my_team, "away": opp, "human": 0, "difficulty": diff, "sets_to_win": 2,
		"points": _points(), "arena": DB.TIERS[tier - 1]["arena"], "mode": "career", "seed": Time.get_ticks_usec()}
	Save.save_game()
	Game.start_match(cfg, func(res):
		if res.is_empty():
			# leaving a career match counts as a forfeit
			var lines0 := Career.report(0, 2)
			Game.goto("res://scripts/ui/screens/career_screen.gd")
			Game.show_toast("已棄權本場比賽（判負）")
			return
		var sets: Array = res["sets"]
		var rw := Game.apply_match_rewards(res, 0, float(DB.TIERS[tier - 1]["reward"]), diff, true)
		var lines := Career.report(sets[0], sets[1])
		Game.goto("res://scripts/ui/screens/result_screen.gd", {"res": res, "cfg": cfg, "rewards": rw, "extra_lines": lines,
			"next": "res://scripts/ui/screens/career_screen.gd"}))

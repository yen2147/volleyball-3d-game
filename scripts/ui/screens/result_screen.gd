extends ScreenBase
## Post-match: result, box score, MVP and rewards.

var args: Dictionary

func init_args(a: Dictionary) -> void:
	args = a

func _ready() -> void:
	var res: Dictionary = args["res"]
	var cfg: Dictionary = args["cfg"]
	var rw: Dictionary = args.get("rewards", {})
	var human: int = int(cfg.get("human", 0))
	var won: bool = int(res["winner"]) == human
	Sfx.music("win" if won else "menu")
	build_frame("比賽結果")
	var teams: Array = [cfg["home"], cfg["away"]]
	var top := UIKit.hbox(24)
	body.add_child(top)
	var big := UIKit.title("勝利！" if won else "惜敗", 64)
	big.add_theme_color_override("font_color", UIKit.GOLD if won else UIKit.RED)
	top.add_child(big)
	var sets: Array = res["sets"]
	var ss: Array = res["set_scores"]
	var parts := []
	for i in ss[0].size():
		parts.append("%d-%d" % [ss[0][i], ss[1][i]])
	var sv := UIKit.vbox(2)
	sv.add_child(UIKit.label("%s  %d : %d  %s" % [teams[0].name, sets[0], sets[1], teams[1].name], 32, UIKit.INK, true))
	sv.add_child(UIKit.label("各局比分　" + "、".join(parts), 22, UIKit.MUTED))
	top.add_child(sv)
	top.add_child(UIKit.expand(UIKit.spacer()))
	var go := UIKit.button(args.get("next_label", "繼續"), func(): _continue(), 30, 260, true)
	top.add_child(go)
	var row := UIKit.hbox(16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	# box scores
	var mvp := _mvp(res, teams, int(res["winner"]))
	for ti in 2:
		var p := UIKit.panel(14)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(p)
		var v := UIKit.vbox(4)
		p.add_child(v)
		var t: TeamData = teams[ti]
		v.add_child(UIKit.label(t.name, 24, t.color1.lightened(0.3), true))
		var g := GridContainer.new()
		g.columns = 7
		g.add_theme_constant_override("h_separation", 14)
		v.add_child(g)
		for h in ["球員", "得分", "扣殺", "攔網", "ACE", "防守", "失誤"]:
			g.add_child(UIKit.label(h, 18, UIKit.MUTED))
		var st: Dictionary = res["stats"][ti]
		for pl in t.starters():
			var s: Dictionary = st.get(pl.id, {})
			var pts := int(s.get("kills", 0)) + int(s.get("blocks", 0)) + int(s.get("aces", 0))
			var nm := "#%d %s" % [pl.number, pl.name]
			if mvp == pl.id:
				nm += " ★"
			g.add_child(UIKit.label(nm, 19, UIKit.GOLD if mvp == pl.id else UIKit.INK))
			for val in [pts, s.get("kills", 0), s.get("blocks", 0), s.get("aces", 0), int(s.get("digs", 0)) + int(s.get("receptions", 0)), s.get("errors", 0)]:
				g.add_child(UIKit.label(str(val), 19))
	# rewards
	if not rw.is_empty():
		var p2 := UIKit.panel(16)
		p2.custom_minimum_size.x = 300
		row.add_child(p2)
		var v2 := UIKit.vbox(6)
		p2.add_child(v2)
		v2.add_child(UIKit.label("獎勵", 26, UIKit.GOLD, true))
		var hero: Dictionary = rw.get("hero", {})
		if not hero.is_empty():
			_hero_box(v2, hero, teams[human])
		v2.add_child(UIKit.label("+%d 金幣" % int(rw.get("coins", 0)), 24, UIKit.GOLD))
		if not rw.get("xp", {}).is_empty():
			var tot := 0
			for k in rw["xp"]:
				tot += int(rw["xp"][k])
			v2.add_child(UIKit.label("球員共獲得 %d 經驗" % tot, 20))
		for l in rw.get("levelups", []):
			v2.add_child(UIKit.label("▲ " + l, 20, UIKit.GREEN))
		for extra in args.get("extra_lines", []):
			v2.add_child(UIKit.label(extra, 20, UIKit.ORANGE))
		if not rw.get("levelups", []).is_empty():
			Sfx.play("levelup")

func _mvp(res: Dictionary, teams: Array, winner: int) -> String:
	var best := ""
	var best_v := -1.0
	var st: Dictionary = res["stats"][winner]
	for pl in teams[winner].starters():
		var s: Dictionary = st.get(pl.id, {})
		var v := int(s.get("kills", 0)) * 1.0 + int(s.get("blocks", 0)) * 1.3 + int(s.get("aces", 0)) * 1.2 + int(s.get("digs", 0)) * 0.3 + int(s.get("sets", 0)) * 0.08 - int(s.get("errors", 0)) * 0.5
		if v > best_v:
			best_v = v
			best = pl.id
	return best

func _continue() -> void:
	if args.has("on_continue"):
		(args["on_continue"] as Callable).call()
	else:
		Game.goto(args.get("next", "res://scripts/ui/screens/title_screen.gd"))

## 主角評價: grade for the athlete the player controlled.
func _hero_box(v: VBoxContainer, hero: Dictionary, team: TeamData) -> void:
	var nm := ""
	for pl in team.players:
		if pl.id == str(hero["id"]):
			nm = "#%d %s" % [pl.number, pl.name]
	var g: String = hero["grade"]
	var col: Color = {"S": UIKit.GOLD, "A": UIKit.GREEN, "B": UIKit.INK, "C": UIKit.MUTED}[g]
	var h := UIKit.hbox(10)
	v.add_child(h)
	var big := UIKit.title(g, 60)
	big.add_theme_color_override("font_color", col)
	h.add_child(big)
	var hv := UIKit.vbox(0)
	h.add_child(hv)
	hv.add_child(UIKit.label("主角評價", 20, UIKit.MUTED))
	hv.add_child(UIKit.label(nm, 20, UIKit.INK))
	var line := "得分 %d（扣 %d 攔 %d 發 %d）" % [int(hero["points"]), int(hero["kills"]), int(hero["blocks"]), int(hero["aces"])]
	v.add_child(UIKit.label(line, 18))
	v.add_child(UIKit.label("防守 %d　舉球 %d　失誤 %d" % [int(hero["defence"]), int(hero["sets"]), int(hero["errors"])], 18))
	v.add_child(UIKit.label("評價獎金 +%d" % int(hero["bonus"]), 18, UIKit.GOLD))

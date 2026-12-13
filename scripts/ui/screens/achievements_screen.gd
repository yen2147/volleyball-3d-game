extends ScreenBase
## Achievement list and lifetime statistics.

func _ready() -> void:
	build_frame("成就", func(): Game.goto("res://scripts/ui/screens/title_screen.gd"))
	var row := UIKit.hbox(18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var p := UIKit.panel(16)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(p)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 10)
	p.add_child(UIKit.scroll(g))
	for id in DB.ACHIEVEMENTS:
		var a: Dictionary = DB.ACHIEVEMENTS[id]
		var got := Save.has_achievement(id)
		var cell := PanelContainer.new()
		cell.add_theme_stylebox_override("panel", UIKit._sb(UIKit.NAVY_XL if got else UIKit.NAVY_L, 12, UIKit.GOLD if got else Color(1, 1, 1, 0.05)))
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UIKit.vbox(2)
		cell.add_child(v)
		v.add_child(UIKit.label(("★ " if got else "☆ ") + a["name"], 24, UIKit.GOLD if got else UIKit.MUTED, true))
		v.add_child(UIKit.label("%s（獎勵 %d 金幣）" % [a["desc"], a["coins"]], 18, UIKit.INK if got else UIKit.MUTED))
		g.add_child(cell)
	var sp := UIKit.panel(20)
	sp.custom_minimum_size.x = 320
	row.add_child(sp)
	var sv := UIKit.vbox(8)
	sp.add_child(sv)
	sv.add_child(UIKit.label("生涯數據", 26, UIKit.GOLD, true))
	var st: Dictionary = Save.data["stats"]
	var lines := [["比賽", st["matches"]], ["勝場", st["wins"]], ["扣殺得分", st["kills"]], ["發球得分", st["aces"]], ["攔網得分", st["blocks"]], ["聯賽冠軍", st.get("titles", 0)], ["盃賽冠軍", st.get("cups", 0)]]
	for l in lines:
		var h := UIKit.hbox(8)
		var a := UIKit.label(l[0], 22, UIKit.MUTED)
		a.custom_minimum_size.x = 160
		h.add_child(a)
		h.add_child(UIKit.label(str(l[1]), 22, UIKit.INK, true))
		sv.add_child(h)
	sv.add_child(UIKit.label("已解鎖 %d / %d" % [Save.data["achievements"].size(), DB.ACHIEVEMENTS.size()], 22, UIKit.GOLD))

extends ScreenBase
## Exhibition match setup.

var team_ids: Array = []
var my_i := 0
var opp_i := 1
var diff := 1
var length := 1
var points_i := 0
const LENGTHS := [["一局決勝", 1], ["三戰兩勝", 2], ["五戰三勝", 3]]
const POINTS := [15, 21, 25]
var preview: Label

func _ready() -> void:
	build_frame("快速比賽", func(): Game.goto("res://scripts/ui/screens/title_screen.gd"))
	team_ids = ["__mine"]
	var max_tier := Save.highest_tier_unlocked()
	for d in DB.TEAM_DEFS:
		if int(d[5]) <= max_tier:
			team_ids.append(d[0])
	diff = int(Save.setting("difficulty"))
	opp_i = 1
	var p := UIKit.panel(26)
	body.add_child(p)
	var v := UIKit.vbox(14)
	p.add_child(v)
	v.add_child(UIKit.row("我方球隊", UIKit.selector(team_ids.size(), my_i, func(i): return _team_text(i), func(i):
		my_i = i
		_refresh(), 600)))
	v.add_child(UIKit.row("對手", UIKit.selector(team_ids.size(), opp_i, func(i): return _team_text(i), func(i):
		opp_i = i
		_refresh(), 600)))
	v.add_child(UIKit.row("電腦難度", UIKit.selector(DB.DIFFICULTY.size(), diff, func(i): return DB.DIFFICULTY[i]["name"] + "－" + DB.DIFFICULTY[i]["desc"], func(i):
		diff = i
		Save.set_setting("difficulty", i), 600)))
	v.add_child(UIKit.row("賽制", UIKit.selector(LENGTHS.size(), length, func(i): return LENGTHS[i][0], func(i): length = i, 600)))
	v.add_child(UIKit.row("每局分數", UIKit.selector(POINTS.size(), points_i, func(i): return "%d 分（決勝局 15 分）" % POINTS[i], func(i): points_i = i, 600)))
	preview = UIKit.label("", 22, UIKit.MUTED)
	v.add_child(preview)
	var go := UIKit.button("開始比賽", func(): _start(), 32, 360, true)
	go.size_flags_horizontal = Control.SIZE_SHRINK_END
	body.add_child(go)
	_refresh()

func _team(i: int) -> TeamData:
	var id: String = team_ids[i]
	return Save.my_team if id == "__mine" else DB.team(id)

func _team_text(i: int) -> String:
	var t := _team(i)
	return "%s（評價 %d）" % [t.name, t.rating()]

func _refresh() -> void:
	if opp_i == my_i:
		opp_i = (my_i + 1) % team_ids.size()
	var a := _team(my_i)
	var b := _team(opp_i)
	preview.text = "%s「%s」  VS  %s「%s」" % [a.name, a.motto, b.name, b.motto]

func _start() -> void:
	if opp_i == my_i:
		return
	var home := _team(my_i)
	var away := _team(opp_i)
	var arena := clampi(maxi(home.tier, away.tier) - 1, 0, 2)
	var cfg := {"home": home, "away": away, "human": 0, "difficulty": diff, "sets_to_win": LENGTHS[length][1],
		"points": POINTS[points_i], "arena": arena, "mode": "quick", "seed": Time.get_ticks_usec(), "first_serve": 0}
	var mine: bool = team_ids[my_i] == "__mine"
	Save.save_game()
	Game.start_match(cfg, func(res):
		if res.is_empty():
			Game.goto("res://scripts/ui/screens/title_screen.gd")
			return
		var rw := Game.apply_match_rewards(res, 0, 0.6, diff, mine)
		Game.goto("res://scripts/ui/screens/result_screen.gd", {"res": res, "cfg": cfg, "rewards": rw, "next": "res://scripts/ui/screens/quick_screen.gd"}))

extends Node
## Training drills and the guided tutorial, driven on top of a Match.
## Kinds: serve, receive, spike, block, dig, set, tutorial.

const INFO := {
	"receive": {"name": "接發球", "reps": 8, "desc": "對手發球過來，看準光圈縮到最小時按「擊球」把球傳到舉球員頭上。"},
	"set": {"name": "舉球", "reps": 8, "desc": "你是舉球員。球傳過來時，先「滑動」（電腦用方向鍵）選擇要舉的位置，再在光圈縮到最小時按舉球（擊球）鍵。每一球上方會告訴你要舉哪裡。\n大砲＝左側高球　A快＝舉球員正前方的近體快　B快＝往前 2 公尺的短平快　C快＝舉球員背後的背快　D快＝更遠的背溜　背舉＝往後舉給右側　後排＝舉給後排球員跳起攻擊"},
	"spike": {"name": "扣球", "reps": 8, "desc": "舉球後按「跳躍」起跳（看藍色光圈），在空中按「擊球」扣殺。按方向決定落點：左右＝直線/斜線，上＝深球，下＝短球。"},
	"block": {"name": "攔網", "reps": 8, "desc": "對手舉球後，左右微調站位，在對方擊球的瞬間按「跳躍」起跳攔網。"},
	"dig": {"name": "防守", "reps": 8, "desc": "對手強力扣殺！看準光圈在球到達前按「擊球」把球救起來。"},
	"serve": {"name": "發球", "reps": 8, "desc": "先移動瞄準點，按「擊球」飄球或「跳躍」跳發，力量條停在金色區域時再按一次。"},
}
const TUTORIAL := ["receive", "set", "spike", "block", "dig", "serve"]

var screen: Node
var m: Match
var kind := "receive"
var rep := 0
var reps := 8
var score := 0
var waiting := 0.0
var rep_done := false
var steps: Array = []
var step_i := 0
var panel: Control
var started := false
var last_q := -1.0
var log_lines: Array = []
var set_targets: Array = []
var set_target := ""
const SET_SEQ_TUTORIAL := ["left", "quick_a", "quick_b", "quick_c", "quick_d", "right", "pipe"]
const SET_SEQ_TRAINING := ["left", "quick_a", "quick_b", "right", "quick_c", "pipe", "quick_d", "*"]

func begin(s: Node) -> void:
	screen = s
	m = s.match_node
	kind = s.cfg.get("drill_kind", "receive")
	s.hide_hud_score = true
	if kind == "tutorial":
		steps = TUTORIAL.duplicate()
		_start_step(steps[0])
	else:
		_start_step(kind)

func _start_step(k: String) -> void:
	kind = k
	reps = 3 if not steps.is_empty() else int(INFO[k]["reps"])
	set_targets = []
	set_target = ""
	if k == "set":
		set_targets = (SET_SEQ_TUTORIAL if not steps.is_empty() else SET_SEQ_TRAINING).duplicate()
		reps = set_targets.size()
	rep = 0
	score = 0
	started = false
	match k:
		"receive", "dig":
			m.human_types = ["pass", "dig"]
		"set":
			m.human_types = ["set"]
		"spike":
			m.human_types = ["attack", "free"]
		"block":
			m.human_types = ["block"]
		"serve":
			m.human_types = ["serve"]
	m.drill_reset(0 if k == "serve" else 1)
	m.paused = true
	_show_intro()

func _show_intro() -> void:
	if panel:
		panel.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.theme = UIKit.init_theme()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var p := UIKit.panel(30)
	p.custom_minimum_size.x = 760
	c.add_child(p)
	var v := UIKit.vbox(14)
	p.add_child(v)
	var head: String = "教學 %d/%d：%s" % [step_i + 1, steps.size(), INFO[kind]["name"]] if not steps.is_empty() else "訓練：" + INFO[kind]["name"]
	v.add_child(UIKit.title(head, 40))
	var lbl := UIKit.label(INFO[kind]["desc"], 26)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size.x = 700
	v.add_child(lbl)
	var ctl := UIKit.label(_controls(), 21, UIKit.MUTED)
	ctl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctl.custom_minimum_size.x = 700
	v.add_child(ctl)
	v.add_child(UIKit.label("共 %d 球" % reps, 22, UIKit.GOLD))
	v.add_child(UIKit.button("開始", func():
		panel.queue_free()
		panel = null
		m.paused = false
		started = true
		_next_rep(), 30, 300, true))
	screen.hud.add_child(dim)
	panel = dim

func _controls() -> String:
	if kind == "set":
		if Game.is_touch:
			return "手機：在畫面左半邊往要舉的方向滑動（上＝A快、左上＝B快、左＝大砲、右上＝C快、右＝背舉、右下＝D快、下＝後排），畫面會顯示選到的位置；再按橘色「舉球」鍵。"
		return "電腦：方向鍵選擇（↑A快 ↖B快 ←大砲 ↗C快 →背舉 ↘D快 ↓後排），會一直記住你選的位置；再按 J／空白鍵舉球。"
	if Game.is_touch:
		return "手機：左半邊拖曳＝方向，橘色按鈕＝擊球，藍色按鈕＝跳躍，「吊球」＝輕吊。"
	return "電腦：J／空白鍵／滑鼠左鍵＝擊球，K／Shift／滑鼠右鍵＝跳躍，L＝吊球，WASD／方向鍵＝方向。"

func _next_rep() -> void:
	if rep >= reps:
		_finish_step()
		return
	rep_done = false
	last_q = -1.0
	rep += 1
	_update_label()
	match kind:
		"receive", "serve":
			m.drill_reset(0 if kind == "serve" else 1)
		"set":
			set_target = set_targets[(rep - 1) % set_targets.size()]
			if set_target == "*":
				set_target = SET_SEQ_TUTORIAL[randi() % SET_SEQ_TUTORIAL.size()]
			_update_label()
			screen._show_banner("請舉：" + TeamAI.LANES[set_target]["label"], "", 1.4, UIKit.CYAN)
			m.drill_toss(0)
		"spike":
			m.drill_toss(0)
		"block", "dig":
			m.drill_toss(1)

func _update_label() -> void:
	screen.drill_lbl.text = "%s　第 %d/%d 球　得分 %d" % [INFO[kind]["name"], rep, reps, score]
	if kind == "set" and set_target != "":
		screen.drill_lbl.text += "　請舉：" + TeamAI.LANES[set_target]["label"]

func _rep_result(points: int, text: String) -> void:
	if rep_done:
		return
	rep_done = true
	score += points
	_update_label()
	var col := UIKit.GOLD if points >= 3 else (UIKit.GREEN if points == 2 else (UIKit.BLUE if points == 1 else UIKit.RED))
	screen._show_banner(text, "+%d" % points, 1.2, col)
	Sfx.play("levelup" if points >= 2 else "click")
	waiting = 1.7

func _process(delta: float) -> void:
	if waiting > 0.0:
		waiting -= delta
		if waiting <= 0.0:
			_next_rep()

func on_event(k: String, info: Dictionary) -> void:
	if not started or rep_done:
		return
	match kind:
		"receive":
			if k == "pass" and info["team"] == 0:
				var q: float = info["q"]
				_rep_result(3 if q > 0.75 else (2 if q > 0.5 else (1 if q > 0.25 else 0)), "完美傳球" if q > 0.75 else ("好球" if q > 0.5 else ("勉強接起" if q > 0.25 else "接球失誤")))
			elif k == "point":
				_rep_result(0, "被發球得分")
		"dig":
			if k == "dig" and info["team"] == 0:
				var q2: float = info["q"]
				_rep_result(3 if q2 > 0.7 else (2 if q2 > 0.45 else 1), "漂亮防守" if q2 > 0.7 else "救起來了")
			elif k == "point" and info["winner"] == 1:
				_rep_result(0, "沒救到")
			elif k == "point":
				_rep_result(1, "對手失誤")
		"set":
			if k == "set" and info["team"] == 0:
				var q3: float = info["q"]
				if set_target != "" and String(info.get("call", "")) != set_target:
					_rep_result(0, "舉錯位置：要舉%s" % TeamAI.LANES[set_target]["short"])
				else:
					_rep_result(3 if q3 > 0.8 else (2 if q3 > 0.6 else (1 if q3 > 0.35 else 0)), ("完美舉球：" if q3 > 0.8 else ("不錯的舉球：" if q3 > 0.6 else "舉球偏了：")) + TeamAI.LANES[set_target if set_target != "" else "left"]["short"])
			elif k == "point":
				_rep_result(0, "沒有舉到球")
		"spike":
			if k == "point":
				var w: int = info["winner"]
				var cr: String = info["credit"]
				if w == 0 and cr == "kill":
					_rep_result(3, "扣殺得分！")
				elif w == 0:
					_rep_result(1, "得分")
				else:
					_rep_result(0, "被攔下" if cr == "block" else "失誤")
			elif k in ["dig", "pass"] and info["team"] == 1 and m.crosses >= 1:
				_rep_result(1, "被對手救起")
		"block":
			if k == "block" and info["team"] == 0:
				var oc: String = info["outcome"]
				_rep_result(3 if oc == "stuff" else (2 if oc == "soft" else 1), "攔網得分！" if oc == "stuff" else ("攔網撐球" if oc == "soft" else "碰到手"))
			elif k == "point":
				_rep_result(0, "沒攔到")
			elif k in ["dig", "pass"] and info["team"] == 0:
				_rep_result(0, "沒攔到")
		"serve":
			if k == "point":
				var cr2: String = info["credit"]
				if info["winner"] == 0 and cr2 == "ace":
					_rep_result(3, "ACE！")
				elif info["winner"] == 1:
					_rep_result(0, "發球失誤")
				else:
					_rep_result(2, "好發球")
			elif k == "pass" and info["team"] == 1:
				var q4: float = info["q"]
				_rep_result(2 if q4 < 0.5 else 1, "破壞接發" if q4 < 0.5 else "對手接起")

func _finish_step() -> void:
	var max_pts := reps * 3
	var ratio := float(score) / max_pts
	var stars := 3 if ratio >= 0.8 else (2 if ratio >= 0.6 else (1 if ratio >= 0.35 else 0))
	if steps.is_empty():
		Save.set_training_stars(kind, stars)
		var all1 := true
		var all3 := true
		for k in INFO:
			if Save.training_stars(k) < 1:
				all1 = false
			if Save.training_stars(k) < 3:
				all3 = false
		if all1:
			Save.unlock("train_all")
		if all3:
			Save.unlock("train_master")
		Save.add_coins(stars * 20)
		Save.daily_progress("training", 1)
		Save.save_game()
		_show_end("%s 訓練完成" % INFO[kind]["name"], "得分 %d / %d　%s\n獲得 %d 金幣" % [score, max_pts, "★".repeat(stars) + "☆".repeat(3 - stars), stars * 20])
	else:
		step_i += 1
		if step_i >= steps.size():
			Save.data["tutorial_done"] = true
			Save.unlock("tutorial")
			Save.save_game()
			_show_end("教學完成！", "你已經學會發球、接球、舉球、扣球、攔網與防守。\n建議接著挑戰「生涯聯賽」或「快速比賽」。")
		else:
			_start_step(steps[step_i])

func _show_end(t: String, sub: String) -> void:
	m.paused = true
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.theme = UIKit.init_theme()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var p := UIKit.panel(30)
	c.add_child(p)
	var v := UIKit.vbox(16)
	p.add_child(v)
	v.add_child(UIKit.title(t, 44))
	v.add_child(UIKit.label(sub, 26))
	var hb := UIKit.hbox(12)
	v.add_child(hb)
	if steps.is_empty():
		hb.add_child(UIKit.button("再練一次", func():
			dim.queue_free()
			_start_step(kind), 26, 240))
	hb.add_child(UIKit.button("返回", func(): screen.quit_requested.emit(), 26, 240, true))
	screen.hud.add_child(dim)

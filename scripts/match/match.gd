class_name Match
extends Node3D
## Rules, rally flow, contact resolution and human control for a 6v6 match.
## Simulation runs in fixed VB.SIM_DT sub-steps so it is deterministic for a
## given seed and can be fast-forwarded by tests.

signal game_event(kind: String, info: Dictionary)
signal score_changed()
signal match_finished(result: Dictionary)

const SERVE_HOLD := 1.4

var cfg: Dictionary = {}
var teams: Array[MatchTeam] = []
var ball: Ball
var rng := RandomNumberGenerator.new()
var time := 0.0
var phase := "init"           # pre_serve, toss, rally, dead, between_sets, over
var phase_t := 0.0
var serving := 0
var first_server := 0
var set_no := 1
var points_to_win := 25
var deciding_points := 15
var sets_to_win := 2
var visual := true
var paused := false
var speed := 0.88
var accum := 0.0

# rally state
var touch_team := -1
var touch_count := 0
var last_toucher: Athlete = null
var last_touch_type := ""
var rally_touches := 0
var crosses := 0
var ball_side := 1
var serve_crossed := false
var receive_good := false
var last_attack: Dictionary = {}
var set_plan: Array = [{}, {}]
var block_armed_until := -1.0
var block_done := false
var last_block: Dictionary = {}
var rally_over := false
var server_kind := "float"
var serve_plan: Dictionary = {}
var serve_wait := 0.0
var pending_reads: Array = []      # [{at, team, call}]
var events_log: Array = []
var biggest_deficit := [0, 0]
var history: Array = []            # rally results for tests
var _touch_seq: Array = []

# human
var human_idx := -1
var human_player: Athlete = null    # set: the player controls only this athlete all match
var assist := 1
var auto_move := true
var inp := {"move": Vector2.ZERO, "a": false, "b": false, "tip": false}
var hum := {"active": null, "press_a": -100.0, "press_b": -100.0, "dir": Vector2.ZERO, "tip": false,
	"aim": Vector2(0.0, 6.0), "gauge": 0.0, "serve_stage": 0, "early": false, "set_pick": ""}
var bot_human := false             # tests: drive the human side with a timing bot
var drill: Dictionary = {}         # training drill hooks
var drill_mode := false
var human_types: Array = []        # touch types the human controls (empty = all)

# 熱血值 / 必殺技 / 組合技
const SPIRIT_MAX := 100.0
var spirit := [0.0, 0.0]
var armed := [false, false]
var combos: Array = [{}, {}]       # combo id -> level, per team
var spirit_on := true
var serve_sp := ""                 # special used on this rally's serve
var phantom := {"team": -1, "until": -1.0}
var feed := {"sets": 0, "mine": 0}   # sets by the player's team and how many went to the player's athlete
const FEED_SHARE := 0.4
var tally := {"specials": 0, "perfect": 0}   # the player's own feats (daily missions)

func setup(c: Dictionary) -> void:
	cfg = c
	rng.seed = int(c.get("seed", Time.get_ticks_usec()))
	visual = bool(c.get("visual", true))
	points_to_win = int(c.get("points", 25))
	deciding_points = int(c.get("deciding_points", 15 if points_to_win >= 15 else points_to_win))
	sets_to_win = int(c.get("sets_to_win", 2))
	speed = float(c.get("speed", 0.88))
	human_idx = int(c.get("human", 0))
	assist = int(c.get("assist", 1))
	auto_move = bool(c.get("auto_move", true))
	bot_human = bool(c.get("bot_human", false))
	drill = c.get("drill", {})
	drill_mode = c.has("drill_script")
	ball = Ball.new()
	ball.name = "Ball"
	add_child(ball)
	if not visual:
		ball.set_process(false)
	ball.hit_net.connect(_on_ball_net)
	ball.hit_antenna.connect(_on_ball_antenna)
	var homed: TeamData = c["home"]
	var awayd: TeamData = c["away"]
	teams.append(_spawn_team(0, homed, 1, human_idx == 0))
	teams.append(_spawn_team(1, awayd, -1, human_idx == 1))
	var diffs: Array = c.get("diffs", [DB.difficulty(int(c.get("difficulty", 1))), DB.difficulty(int(c.get("difficulty", 1)))])
	for i in 2:
		var d: Dictionary = diffs[i]
		if teams[i].human:
			# the human's own teammates play at a solid, fair level
			d = {"name": "隊友", "react": 0.16, "err": 1.0, "skill": 1.0, "read": 0.78, "aggr": 0.7}
		teams[i].ai = TeamAI.new(self, teams[i], d, rng)
	var slot := int(c.get("control_slot", -1))
	if human_idx >= 0 and slot >= 0 and slot < teams[human_idx].players.size():
		human_player = teams[human_idx].players[slot]
	serving = int(c.get("first_serve", rng.randi() % 2))
	first_server = serving
	spirit_on = bool(c.get("spirit", true))
	var s0 := float(c.get("spirit_start", 0.0))
	spirit = [s0, s0]
	for i in 2:
		if teams[i].human:
			combos[i] = (c.get("combos", {}) as Dictionary).duplicate()
		elif teams[i].data.tier >= 3:
			combos[i] = {"s_mb": 1, "s_oh": 1, "s_opp": 1}

func _spawn_team(i: int, d: TeamData, side: int, is_human: bool) -> MatchTeam:
	var t := MatchTeam.new()
	t.idx = i
	t.s = side
	t.data = d
	t.human = is_human
	var col1 := d.color1
	var col2 := d.color2
	for p in d.starters():
		var a := Athlete.new()
		a.setup(p, i, side, col1, col2, visual)
		a.match_ref = self
		a.human = is_human
		a.name = "%s_%d" % [d.short, p.number]
		add_child(a)
		if not visual:
			a.set_process(false)
		t.players.append(a)
	return t

func start() -> void:
	set_no = 1
	_new_rally(true)

func diff_of(t: MatchTeam) -> Dictionary:
	return t.ai.diff

func opp(i: int) -> MatchTeam:
	return teams[1 - i]

func set_target_points() -> int:
	return deciding_points if set_no == sets_to_win * 2 - 1 and sets_to_win > 1 else points_to_win

# ------------------------------------------------------------------ loop ---

func _physics_process(delta: float) -> void:
	if paused or phase == "over" or phase == "init":
		return
	accum += delta * speed
	var n := 0
	while accum >= VB.SIM_DT and n < 8:
		accum -= VB.SIM_DT
		step(VB.SIM_DT)
		n += 1

func feed_input(move: Vector2, a: bool, b: bool, tip: bool) -> void:
	inp["move"] = move
	inp["a"] = inp["a"] or a
	inp["b"] = inp["b"] or b
	inp["tip"] = inp["tip"] or tip

func step(dt: float) -> void:
	time += dt
	phase_t += dt
	ball.t = time
	_run_pending()
	if human_idx >= 0:
		_human_step(dt)
	match phase:
		"pre_serve":
			_step_pre_serve(dt)
		"toss":
			_step_toss(dt)
		"rally":
			_update_approaches()
			_update_blocks()
			_check_plans()
		"dead":
			if phase_t > 2.5 and not drill_mode:
				_after_point()
		"between_sets":
			if phase_t > 3.2:
				set_no += 1
				for t in teams:
					t.score = 0
				_new_rally(true)
	for t in teams:
		for a in t.players:
			a.physics_step(dt, time)
		_separate(t)
	var prev := ball.pos
	ball.step(dt)
	if ball.held_by != null:
		var h: Athlete = ball.held_by
		ball.pos = h.ground_pos() + Vector3(0, 1.15 + h.pos.y, 0) - h.forward() * -0.35 + Vector3(0.18, 0, 0).rotated(Vector3.UP, h.yaw)
	if phase == "rally" or phase == "toss":
		_block_check()
		if phase == "rally":
			_body_check()
		_rules_check(prev)
	_update_faces()
	# inputs are edge-triggered: consumed by the first sub-step that sees them
	inp["a"] = false
	inp["b"] = false
	inp["tip"] = false

func _run_pending() -> void:
	var i := 0
	while i < pending_reads.size():
		var p: Dictionary = pending_reads[i]
		if time >= p["at"]:
			pending_reads.remove_at(i)
			if phase == "rally":
				(p["call"] as Callable).call()
		else:
			i += 1

func schedule(at: float, c: Callable) -> void:
	pending_reads.append({"at": at, "call": c})

func _separate(t: MatchTeam) -> void:
	var ps := t.players
	for i in ps.size():
		for j in range(i + 1, ps.size()):
			var a := ps[i]
			var b := ps[j]
			var d := Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z)
			var l := d.length()
			if l < 0.55 and l > 0.0001:
				var push := (0.55 - l) * 0.5
				var n := d / l
				if not a.airborne and a.plan.is_empty():
					a.pos.x -= n.x * push
					a.pos.z -= n.y * push
				if not b.airborne and b.plan.is_empty():
					b.pos.x += n.x * push
					b.pos.z += n.y * push
	# never step into the net or across the centre line
	for a in ps:
		if a.s * a.pos.z < 0.32:
			a.pos.z = a.s * 0.32
		a.pos.x = clampf(a.pos.x, -8.0, 8.0)
		a.pos.z = clampf(a.pos.z, -14.0, 14.0)

func _update_faces() -> void:
	for t in teams:
		for a in t.players:
			if phase == "pre_serve" or phase == "toss":
				if a == teams[serving].server() and phase == "toss":
					a.face_point = Vector3(a.pos.x, 0, 0)
				else:
					a.face_point = Vector3(ball.pos.x * 0.5, 0, a.pos.z - a.s * 5.0)
			elif phase == "rally":
				if a.plan.has("face"):
					a.face_point = a.plan["face"]
				else:
					a.face_point = ball.pos
			elif phase == "dead":
				a.face_point = Vector3(a.pos.x, 0, a.pos.z - a.s * 5.0)

# ----------------------------------------------------------------- rally ---

func _new_rally(first_of_set := false) -> void:
	phase = "pre_serve"
	phase_t = 0.0
	touch_team = -1
	touch_count = 0
	last_toucher = null
	last_touch_type = ""
	rally_touches = 0
	_touch_seq.clear()
	crosses = 0
	serve_crossed = false
	receive_good = false
	last_attack = {}
	set_plan = [{}, {}]
	block_armed_until = -1.0
	block_done = false
	last_block = {}
	rally_over = false
	pending_reads.clear()
	hum["serve_stage"] = 0
	hum["set_pick"] = ""
	hum.erase("set_dir")
	hum["claim"] = -1
	serve_sp = ""
	phantom = {"team": -1, "until": -1.0}
	for t in teams:
		if not t.human and spirit_ready(t.idx) and rng.randf() < 0.25 + 0.5 * float(diff_of(t)["aggr"]):
			armed[t.idx] = true
	hum["gauge"] = 0.0
	hum["press_a"] = -100.0
	hum["press_b"] = -100.0
	for t in teams:
		t.ai.clear_blocks()
		for a in t.players:
			a.plan = {}
			a.block_info = {}
			a.action = ""
			a.stun = 0.0
	teams[serving].ai.serve_formation()
	opp(serving).ai.receive_formation()
	if first_of_set:
		for t in teams:
			for a in t.players:
				a.teleport(a.target)
	var srv := teams[serving].server()
	ball.hold(srv)
	srv.start_action("serve_ready", 99.0)
	serve_wait = SERVE_HOLD + rng.randf_range(0.0, 0.8)
	game_event.emit("pre_serve", {"team": serving, "server": srv})

func _step_pre_serve(_dt: float) -> void:
	var srv := teams[serving].server()
	# make sure everyone gets into place in time
	if phase_t > 2.2:
		for t in teams:
			for a in t.players:
				if a != srv and (a.pos - a.target).length() > 0.3 and phase_t > 3.2:
					a.teleport(a.target)
	if teams[serving].human and human_does("serve") and controls(srv):
		return   # waits for human input (_human_step)
	if phase_t >= serve_wait and (srv.pos - srv.target).length() < 0.35:
		var ch := teams[serving].ai.choose_serve(srv)
		var power := 0.8
		if teams[serving].human and bot_human:
			ch["kind"] = "float" if rng.randf() < 0.6 else "jump"
			power = clampf(rng.randfn(0.8, 0.07), 0.5, 1.0)
		_start_toss(srv, ch["kind"], ch["target"], power, true)

func _start_toss(srv: Athlete, kind: String, target: Vector3, power: float, ai := true) -> void:
	server_kind = kind
	phase = "toss"
	phase_t = 0.0
	serve_plan = {"kind": kind, "target": target, "power": power, "ai": ai, "hit_at": 0.62 if kind == "float" else 1.0}
	var hand := srv.ground_pos() + Vector3(0, 1.6, 0) - srv.forward() * -0.3
	var fwd := srv.forward()
	if kind == "float":
		ball.launch(hand, Vector3(0, 4.2, 0) + fwd * 0.25)
	else:
		ball.launch(hand + fwd * 0.2, Vector3(0, 6.9, 0) + fwd * 1.4)
	srv.start_action("serve_toss", 2.0)
	game_event.emit("toss", {"kind": kind})

func _step_toss(_dt: float) -> void:
	var srv := teams[serving].server()
	var hit_at: float = serve_plan["hit_at"]
	if server_kind == "jump":
		# approach and jump into the ball
		if phase_t > 0.25 and phase_t < 0.55:
			srv.set_target(srv.ground_pos() + srv.forward() * 1.2, 1.0)
		if phase_t >= hit_at - srv.time_to_apex(0.65) and not srv.airborne:
			srv.jump(0.65, srv.forward() * 1.6)
			srv.start_action("spike", 1.0)
	var ai_hit: bool = serve_plan["ai"]
	if ai_hit and phase_t >= hit_at:
		_serve_hit(srv, serve_plan["power"])
	elif not ai_hit and phase_t > hit_at + 0.45:
		# human never hit it: ball drops -> service fault
		if not rally_over:
			game_event.emit("msg", {"text": "發球失誤"})
			_point(1 - serving, "serve_fault", {"player": srv})

func _serve_hit(srv: Athlete, power: float) -> void:
	var t := teams[serving]
	var d := diff_of(t)
	var srv_n: float = srv.data.n("srv") * (1.0 if t.human else d["skill"])
	var kind := server_kind
	var target: Vector3 = serve_plan["target"]
	var contact := ball.pos
	var spd: float
	var spin_amt := 0.0
	var wob := Vector4.ZERO
	var sweet := absf(power - 0.8)
	if kind == "float":
		spd = lerpf(12.5, 18.0, clampf(power, 0.0, 1.0)) * (0.92 + srv_n * 0.12)
		var amp := 1.2 + srv_n * 1.5 + (1.6 if srv.data.has_skill("float_master") else 0.0)
		wob = Vector4(amp, rng.randf_range(4.0, 7.0), rng.randf() * TAU, rng.randf() * TAU)
	else:
		spd = lerpf(15.0, 25.0, clampf(power, 0.0, 1.0)) * (0.9 + srv_n * 0.14) * (1.08 if srv.data.has_skill("jump_serve") else 1.0)
		spin_amt = 48.0
	var sp := _try_special(t, srv, "serve")
	if not sp.is_empty():
		spd *= 1.18 * float(sp["f"])
		spin_amt = maxf(spin_amt, 30.0)
		power = 0.8
		target = serve_plan["target"]
		serve_sp = "comet"
	# overpowered serves fly long
	if power > 0.9:
		target += Vector3(0, 0, -t.s * (power - 0.9) * 22.0)
	var v := VB.solve_speed(contact, target, spd, spin_amt, VB.NET_H + 0.12)
	var tries := 0
	while v == Vector3.ZERO and tries < 8:
		spd *= 0.92
		v = VB.solve_speed(contact, target, spd, spin_amt, VB.NET_H + 0.12)
		tries += 1
	if v == Vector3.ZERO:
		v = VB.solve_apex(contact, target, VB.NET_H + 2.5)
	# execution error
	var err: float = d["err"] * (1.15 - srv_n) * (1.25 if kind == "jump" else 1.0)
	if t.human:
		err = (1.15 - srv_n) * (0.5 + sweet * 3.0)
	if serve_sp != "":
		err *= 0.25
	var yaw := rng.randfn(0.0, 0.028 * err)
	var pitch := rng.randfn(0.0, 0.03 * err)
	if power < 0.55:
		pitch -= (0.55 - power) * 0.12
	v = _perturb(v, yaw, pitch)
	var spin := VB.topspin_for(v, spin_amt)
	srv.start_action("swing" if kind == "float" else "spike", 0.6)
	if srv.action == "spike":
		srv.plan = {"hit_done": true}
	ball.launch(contact, v, spin, wob)
	_register_touch(srv, "serve")
	phase = "rally"
	phase_t = 0.0
	t.stat_add(srv, "serves")
	game_event.emit("serve", {"team": t.idx, "kind": kind, "speed": v.length(), "player": srv})
	_reposition_after_serve()
	replan()

func _reposition_after_serve() -> void:
	# serving team runs to base defence, receivers hold until the pass
	var st := teams[serving]
	schedule(time + 0.35, func(): st.ai.defense_base(1.0))

func _perturb(v: Vector3, yaw: float, pitch: float) -> Vector3:
	var h := Vector3(v.x, 0, v.z)
	if h.length() < 0.01:
		return v
	var axis := Vector3.UP.cross(h.normalized()).normalized()
	v = v.rotated(Vector3.UP, yaw)
	axis = axis.rotated(Vector3.UP, yaw)
	return v.rotated(axis, -pitch)

# -------------------------------------------------------------- planning ---

func replan() -> void:
	if phase != "rally" or rally_over:
		return
	for t in teams:
		for a in t.players:
			if a.plan.get("locked", false):
				continue
			a.plan = {}
	if not ball.path_valid:
		return
	var path := ball.path
	var cur_side := VB.side_of(ball.pos)
	var cross_t := -1.0
	for i in range(1, path.size()):
		if signf(path[i].z) != signf(path[i - 1].z) and path[i].y > VB.NET_H * 0.5:
			cross_t = path[i].w
			break
	var recv_side := cur_side
	if cross_t > 0.0:
		recv_side = -cur_side
	var r := teams[0] if recv_side == 1 else teams[1]
	var k := touch_count if touch_team == r.idx else 0
	if last_touch_type == "block" and touch_team == r.idx:
		k = 0
	if k >= 3:
		return
	var after := cross_t if cross_t > 0.0 else time
	_plan_touch(r, k, after)
	# the other team
	var o := opp(r.idx)
	if o.idx == touch_team and last_touch_type in ["attack", "free", "serve", "tip", "dump"]:
		schedule(time + 0.3, func(): if phase == "rally": o.ai.defense_base(1.0))
	elif o.idx != touch_team and k == 0 and cross_t > 0.0:
		pass

func _plan_touch(r: MatchTeam, k: int, after_t: float) -> void:
	var d := diff_of(r)
	var rt: float = d["react"]
	if int(phantom["team"]) == 1 - r.idx and time < float(phantom["until"]):
		rt += 0.65
	var types := ["pass", "set", "attack"]
	var kind: String = types[k]
	var incoming := last_touch_type
	if k == 0 and incoming in ["attack", "tip", "dump"]:
		kind = "dig"
	var sp: Dictionary = set_plan[r.idx]
	if k == 2 and (sp.is_empty() or sp["hitter"] == last_toucher):
		kind = "free"
	var best: Dictionary = {}
	var best_a: Athlete = null
	var best_sc := INF
	var cands := r.players
	if kind == "attack":
		cands = [sp["hitter"]]
	for a in cands:
		if a == last_toucher and last_touch_type != "block" and touch_team == r.idx:
			continue
		var c := _find_contact(r, a, kind, after_t, rt)
		if c.is_empty():
			continue
		var sc: float = c["score"]
		if kind == "set":
			if a.role == "S":
				sc -= 3.0
			elif r.is_front(a) and a.role == "OPP":
				sc -= 0.4
		elif kind == "pass" or kind == "dig":
			if a.role == "S":
				sc += 0.9
			if a.role == "MB" and r.is_front(a):
				sc += 0.5
			if a.role == "OH" or (a.role == "MB" and not r.is_front(a)):
				sc -= 0.2
		if sc < best_sc:
			best_sc = sc
			best = c
			best_a = a
	if best_a == null and kind == "set":
		# scramble: anyone chases a wild pass, diving if needed (bump set)
		for a in r.players:
			if a == last_toucher and touch_team == r.idx:
				continue
			var c2 := _find_contact(r, a, "dig", after_t, rt)
			if not c2.is_empty() and float(c2["score"]) < best_sc:
				best_sc = c2["score"]
				best = c2
				best_a = a
	# the player called for this ball ("我來！"): their athlete takes it if they can reach it
	if r.human and _claimed() and best_a != human_player and human_player != last_toucher:
		var hk := "free" if kind == "attack" else kind
		var hc := _find_contact(r, human_player, hk, after_t, 0.05)
		if hc.is_empty() and hk == "set":
			hc = _find_contact(r, human_player, "dig", after_t, 0.05)
		if not hc.is_empty():
			best = hc
			best_a = human_player
			kind = hk
	if best_a == null:
		if not visual:
			var l := ball.landing()
			game_event.emit("noplan", {"label": "%s land(%.0f,%.0f) in=%s k=%d" % [kind, l.x, l.z, VB.in_court(Vector3(l.x, 0, l.z)), k]})
	if best_a == null:
		if kind == "attack":
			# hitter can't make it: anyone keeps it alive as a free ball
			set_plan[r.idx] = {}
			_plan_touch_free(r, after_t, rt)
		return
	best["type"] = kind
	best["k"] = k
	best["human"] = r.human and human_does(kind) and controls(best_a)
	_assign_plan(r, best_a, best)
	# supporting movement
	if kind == "pass" or kind == "dig":
		var setter := r.setter()
		if setter != best_a:
			var spot := VB.court_to_world(r.s, TeamAI.SETTER_SPOT.x, TeamAI.SETTER_SPOT.y)
			setter.set_target(spot, 1.0)
		r.ai.transition_offense(Vector3.ZERO, setter if setter != best_a else null)
	elif kind == "set":
		r.ai.transition_offense(Vector3.ZERO, best_a)

func _plan_touch_free(r: MatchTeam, after_t: float, rt: float) -> void:
	var best: Dictionary = {}
	var best_a: Athlete = null
	for a in r.players:
		if a == last_toucher:
			continue
		var c := _find_contact(r, a, "free", after_t, rt)
		if c.is_empty():
			continue
		if best.is_empty() or c["score"] < best["score"]:
			best = c
			best_a = a
	if best_a:
		best["type"] = "free"
		best["k"] = 2
		best["human"] = r.human and human_does("free") and controls(best_a)
		_assign_plan(r, best_a, best)

func _assign_plan(r: MatchTeam, a: Athlete, plan: Dictionary) -> void:
	a.plan = plan
	a.block_info = {}
	r.ai.blockers.erase(a)
	a.set_target(plan["stand"], 1.0)
	if plan["type"] == "attack":
		var jh: float = a.data.jump_height()
		var tap := a.time_to_apex(jh)
		var noise := 0.0
		if not r.human:
			noise = rng.randfn(0.0, 0.06 * diff_of(r)["err"] * (1.1 - a.data.n("jmp")))
		plan["jump_t"] = plan["t"] - tap + noise
		plan["jump_h"] = jh
		var appr: Vector3 = plan["stand"] + Vector3(0, 0, r.s * 2.3)
		plan["approach"] = appr
		plan["face"] = Vector3(plan["stand"].x, 0, -r.s * 4.0)
	if plan.get("dive", false):
		plan["dive_t"] = plan["t"] - 0.32

## Earliest good contact for athlete `a` along the predicted path.
func _find_contact(r: MatchTeam, a: Athlete, kind: String, after_t: float, rt: float) -> Dictionary:
	var path := ball.path
	var reach := a.reach_stand()
	var hmin := 0.3
	var hmax := 1.6
	var h0 := 0.85
	match kind:
		"set":
			hmin = 0.5
			hmax = reach + 0.25
			h0 = reach - 0.1
		"attack":
			var top := reach + a.data.jump_height()
			hmin = VB.NET_H + 0.05
			hmax = top + 0.05
			h0 = top - 0.08
		"free":
			hmin = 0.4
			hmax = reach + 0.2
			h0 = 1.2
		"dig":
			hmin = 0.25
			hmax = 1.7
			h0 = 0.8
	var guardian := 0.4 if a.data.has_skill("guardian") else 0.0
	var best: Dictionary = {}
	var best_sc := INF
	var start_t: float = maxf(after_t, time + 0.08)
	var is_attack := kind == "attack"
	for i in path.size():
		var smp := path[i]
		if smp.w < start_t:
			continue
		var p := Vector3(smp.x, smp.y, smp.z)
		if r.s * p.z < 0.15:
			continue
		if p.y < hmin or p.y > hmax:
			continue
		if absf(p.x) > 8.0 or absf(p.z) > 13.5:
			continue
		var avail := smp.w - time
		var stand := Vector3(p.x, 0, p.z + r.s * (0.35 if is_attack else 0.28))
		if is_attack:
			stand.z = r.s * maxf(r.s * stand.z, 0.75)
		var need := a.time_to_reach(stand, 0.0) + rt
		var dive := false
		if need > avail:
			if is_attack or kind == "set":
				continue
			var need_dive := a.time_to_reach(stand, 1.3 + guardian) + rt
			if need_dive > avail or p.y > 1.1:
				continue
			dive = true
		var sc := absf(p.y - h0) * 1.6 + (1.2 if dive else 0.0) - minf(avail - need, 0.6) * 0.6 + avail * 0.05
		if sc < best_sc:
			best_sc = sc
			best = {"t": smp.w, "point": p, "stand": stand, "dive": dive, "score": sc}
	return best

# --------------------------------------------------------------- contacts ---

func _update_approaches() -> void:
	for t in teams:
		for a in t.players:
			var pl := a.plan
			if pl.is_empty():
				continue
			if pl["type"] == "attack":
				var jump_t: float = pl["jump_t"]
				var stand: Vector3 = pl["stand"]
				var appr: Vector3 = pl["approach"]
				var run_time := (appr - stand).length() / (a.max_speed() * 0.95) + 0.15
				if not a.airborne:
					var human_ctl: bool = pl.get("human", false)
					if time < jump_t - run_time:
						if human_ctl and not auto_move:
							pass
						else:
							a.set_target(appr, 1.0)
					else:
						if not (human_ctl and not auto_move):
							a.set_target(stand, 1.0)
					if not human_ctl and time >= jump_t and not pl.get("jumped", false):
						_attack_jump(a)
			elif pl.get("dive", false) and not pl.get("dived", false) and time >= pl.get("dive_t", 1e9):
				var to: Vector3 = pl["stand"] - a.ground_pos()
				if to.length() > 0.5:
					pl["dived"] = true
					a.start_action("dive", 1.6)
					a.jump(0.18, to.normalized() * minf(to.length() / 0.32, 7.5))
					a.stun = 1.3

func _attack_jump(a: Athlete) -> void:
	var pl := a.plan
	pl["jumped"] = true
	var stand: Vector3 = pl["stand"]
	var tap := a.time_to_apex(pl["jump_h"])
	var drift := (stand - a.ground_pos()) / maxf(tap * 2.0, 0.2)
	drift = drift.limit_length(2.5)
	a.jump(pl["jump_h"], drift)
	a.start_action("spike", 2.0)
	game_event.emit("jump", {"player": a})

func _check_plans() -> void:
	for t in teams:
		for a in t.players:
			if a.plan.is_empty() or rally_over:
				continue
			var pl := a.plan
			var typ: String = pl["type"]
			if typ == "attack":
				_check_attack(t, a, pl)
			else:
				_check_ground(t, a, pl)

func _check_ground(t: MatchTeam, a: Athlete, pl: Dictionary) -> void:
	var tc: float = pl["t"]
	if time < tc - 0.02:
		return
	var dived: bool = pl.get("dived", false)
	var reach_h := 0.85 + (1.6 if dived else 0.0) + (0.3 if a.data.has_skill("guardian") and dived else 0.0)
	var hd := Vector2(ball.pos.x - a.pos.x, ball.pos.z - a.pos.z).length()
	var ok := hd <= reach_h and ball.pos.y <= a.hand_height() + 0.45 and ball.pos.y >= 0.1
	var tmod := 0.0
	if pl.get("human", false):
		if not pl.has("press"):
			# wait for the button a little past the ideal moment
			if time < tc + 0.12:
				return
			if assist >= 1 and ok:
				tmod = -0.16 if pl["type"] != "set" else -0.1
				game_event.emit("assist", {"player": a})
			else:
				_miss(t, a, "沒有按擊球")
				return
		else:
			var pa: float = pl["press"]
			if pa > time + 0.001:
				return
			if pl.get("auto_hit", false):
				tmod = 0.0
				game_event.emit("timing", {"label": "魚躍", "player": a})
			else:
				tmod = _timing_mod(pa - tc, a, pl.get("early", false))
	if ok:
		_resolve_ground(t, a, pl, hd, tmod)
	elif ball.flying and ball.pos.y > a.hand_height() + 0.45 and ball.vel.y > -12.0 and not pl.get("human", false) and int(pl.get("late_replans", 0)) < 2:
		# ball is still above us (path changed since planning): re-plan instead of whiffing
		pl["late_replans"] = int(pl.get("late_replans", 0)) + 1
		a.plan = {}
		replan()
	elif time > tc + 0.12:
		_miss(t, a, "")

func _timing_mod(dtp: float, a: Athlete, early := false) -> float:
	var e := absf(dtp)
	var k := ""
	var mod := 0.0
	if early:
		k = "太早"
		mod = -0.3
	elif e < 0.08:
		k = "完美"
		mod = 0.22
	elif e < 0.18:
		k = "很好"
		mod = 0.1
	elif e < 0.32:
		k = "偏早" if dtp < 0 else "偏晚"
		mod = -0.1
	else:
		k = "太早" if dtp < 0 else "太晚"
		mod = -0.3
	game_event.emit("timing", {"label": k, "player": a})
	if a.human:
		spirit_add(a.team_idx, 5.0 if mod > 0.2 else (2.0 if mod > 0.0 else 0.0))
		if mod > 0.2:
			tally["perfect"] = int(tally["perfect"]) + 1
	return mod

func _miss(t: MatchTeam, a: Athlete, why: String) -> void:
	if not visual:
		var pl := a.plan
		var hd := Vector2(ball.pos.x - a.pos.x, ball.pos.z - a.pos.z).length()
		game_event.emit("missinfo", {"player": a, "label": "%s/%s hd>%.1f y%.1f in:%s pp:%.1f" % [pl.get("type", "?"), why, snappedf(hd, 0.5), snappedf(ball.pos.y, 0.5), last_touch_type, float(pl.get("point", Vector3.ZERO).y) if pl.get("point") is Vector3 else -1.0]})
	a.plan = {}
	if why != "":
		game_event.emit("msg", {"text": why})
	game_event.emit("miss", {"player": a})
	# someone else may still reach it
	replan()

func _resolve_ground(t: MatchTeam, a: Athlete, pl: Dictionary, hd: float, tmod: float) -> void:
	var typ: String = pl["type"]
	if pl.has("dir"):
		hum["set_dir"] = pl["dir"]
	if t.human:
		hum["tip"] = pl.get("tip", false)
	a.plan = {}
	match typ:
		"pass", "dig":
			_do_pass(t, a, typ, hd, tmod, pl.get("dived", false))
		"set":
			_do_set(t, a, hd, tmod)
		"free":
			if t.human and controls(a) and bool(hum["tip"]):
				_do_human_over(t, a, ball.pos)
			else:
				_do_free(t, a, tmod)

func _q_noise(t: MatchTeam) -> float:
	return rng.randfn(0.0, 0.13 * float(diff_of(t)["err"]))

func _skill(t: MatchTeam) -> float:
	return 1.0 if t.human else float(diff_of(t)["skill"])

func _clutch(t: MatchTeam, a: Athlete) -> float:
	if a.data.has_skill("clutch") and maxi(teams[0].score, teams[1].score) >= set_target_points() - 5:
		return 0.08
	return 0.0

func _do_pass(t: MatchTeam, a: Athlete, typ: String, hd: float, tmod: float, dived: bool) -> void:
	var inc := ball.vel.length()
	var hard := clampf((inc - 9.0) / 21.0, 0.0, 1.0)
	if ball.wob.x > 0.0:
		hard += 0.08 + ball.wob.x * 0.02
	if last_touch_type in ["free", "deflect"]:
		hard -= 0.15
	elif last_touch_type == "serve":
		hard *= 0.8
		if serve_sp != "":
			hard += 0.35
	var inc_sp: String = last_attack.get("special", "") if last_touch_type in ["attack", "block"] and int(last_attack.get("team", -1)) != t.idx else ""
	if inc_sp == "thunder":
		hard += 0.5
	elif inc_sp != "":
		hard += 0.2
	var guard := _try_special(t, a, "dig")
	var skill := a.data.n("rcv") * _skill(t) + (0.06 if a.data.has_skill("guardian") else 0.0) + _clutch(t, a)
	var q := 0.38 + skill * 0.6 - hard * 0.38 + _q_noise(t) + tmod
	if dived:
		q -= 0.18
	if hd > 0.45:
		q -= (hd - 0.45) * 0.45
	if typ == "dig":
		q += 0.06
	if not guard.is_empty():
		q = 1.0
	q = clampf(q, 0.0, 1.0)
	var spot := Vector2(TeamAI.SETTER_SPOT.x, TeamAI.SETTER_SPOT.y + (0.9 if typ == "dig" else 0.0))
	var apex := 4.3 + rng.randf_range(-0.3, 0.4) - (0.4 if typ == "dig" else 0.0)
	var target2 := spot
	if q < 0.1:
		target2 = Vector2(rng.randf_range(-6.5, 6.5), rng.randf_range(-2.5, 11.0))
		apex = rng.randf_range(2.2, 6.5)
	else:
		var r := pow(1.0 - q, 1.6) * 5.2
		var ang := rng.randf() * TAU
		target2 += Vector2(cos(ang) * r, sin(ang) * r * 0.85)
		apex += (1.0 - q) * rng.randf_range(-1.2, 1.4)
	var target := VB.court_to_world(t.s, target2.x, target2.y, 2.3)
	var contact := ball.pos
	apex = maxf(apex, contact.y + 0.6)
	var v := VB.solve_apex(contact, target, apex)
	ball.launch(contact, v, VB.topspin_for(v, -4.0))
	a.start_action("dig" if typ == "dig" else "pass", 0.55)
	_register_touch(a, typ)
	t.stat_add(a, "digs" if typ == "dig" else "receptions")
	t.stat_add(a, "pass_q", int(q * 100))
	if touch_count == 1 and crosses == 1 and last_attack.is_empty():
		receive_good = q > 0.3
	game_event.emit(typ, {"player": a, "q": q, "team": t.idx})
	set_plan[t.idx] = {}
	if t.human and human_does("set") and controls(t.setter()):
		var hp: String = hum.get("set_pick", "")
		t.ai.pre_pick(hp if hp.begins_with("quick") else "quick_a")
	else:
		t.ai.pre_pick()
	replan()

func _set_choice(t: MatchTeam, a: Athlete, q_pass: float) -> Dictionary:
	var opts := t.ai.set_options(q_pass, ball.pos)
	if opts.is_empty():
		return {}
	if t.human and controls(a):
		var want: String = hum.get("set_pick", "")
		if want == "":
			var dir: Vector2 = hum.get("set_dir", hum["dir"])
			want = set_call_from_dir(dir)
		if want != "":
			for o in opts:
				if TeamAI.call_of(o["lane"]["name"]) == want:
					return o
			# the call is not possible (bad pass / nobody there): fall back to the best option
			var why := "傳球不到位或攻手來不及到位" if t.ai.calls_available().has(want) else "這個輪轉沒有人"
			game_event.emit("msg", {"text": "%s，無法舉%s" % [why, TeamAI.LANES[want]["short"]]})
			return opts[0]
	# the player's athlete has 熱血 ready: the setter feeds them
	if t.human and armed[t.idx] and human_player != null and human_player != a:
		for o in opts:
			if o["hitter"] == human_player:
				return o
	# the player is the star: at least FEED_SHARE of the team's sets go to their athlete
	if t.human and human_player != null and human_player != a and float(feed["mine"]) < FEED_SHARE * float(int(feed["sets"]) + 1) + 0.01:
		for o in opts:
			if o["hitter"] == human_player:
				return o
	# AI pick: mostly best, sometimes second
	if opts.size() > 1 and rng.randf() < 0.25:
		return opts[1]
	return opts[0]

## 8-way direction (x right, y up = towards the net) → set call.
static func set_call_from_dir(v: Vector2) -> String:
	if v.length() < 0.45:
		return ""
	var ang := fposmod(rad_to_deg(atan2(v.y, v.x)), 360.0)
	var sector := int(round(ang / 45.0)) % 8
	return ["right", "quick_c", "quick_a", "quick_b", "left", "pipe", "pipe", "quick_d"][sector]

## True while the ball is on its way to our setter and the player calls the set.
func set_window() -> bool:
	if human_idx < 0 or phase != "rally" or paused or not human_does("set"):
		return false
	if touch_team != human_idx or touch_count != 1 or not last_touch_type in ["pass", "dig"]:
		return false
	var st := teams[human_idx].setter()
	return st.plan.get("type", "") == "set" and controls(st)

func human_set_pick(c: String) -> void:
	if c == "" or c == hum["set_pick"]:
		return
	hum["set_pick"] = c
	if c.begins_with("quick"):
		teams[human_idx].ai.pre_pick(c)
	game_event.emit("set_call", {"call": c})

func _do_set(t: MatchTeam, a: Athlete, hd: float, tmod: float) -> void:
	var contact := ball.pos
	var spot_w := VB.court_to_world(t.s, TeamAI.SETTER_SPOT.x, TeamAI.SETTER_SPOT.y)
	var off := Vector2(contact.x - spot_w.x, contact.z - spot_w.z).length()
	var q_pass := clampf(1.0 - off / 3.0, 0.0, 1.0)
	# setter dump: second-touch attack over the net
	var human_ctl := t.human and controls(a)
	var want_dump := false
	if t.is_front(a) and a.role == "S" and contact.y > VB.NET_H - 0.2 and t.s * contact.z < 1.4:
		if human_ctl:
			want_dump = hum["tip"]
		else:
			want_dump = rng.randf() < 0.045 * float(diff_of(t)["aggr"]) + (0.03 if a.data.has_skill("magic_hands") else 0.0)
	if want_dump:
		_phantom_check(t, a)
		_do_tip_over(t, a, contact, "dump")
		return
	if human_ctl and bool(hum["tip"]):
		_phantom_check(t, a)
		# second-ball attack from wherever the setter is: tip it over near the net or lob it deep
		_do_human_over(t, a, contact)
		return
	var choice := _set_choice(t, a, q_pass)
	if choice.is_empty():
		_do_free(t, a, tmod)
		return
	var hitter: Athlete = choice["hitter"]
	var lane: Dictionary = choice["lane"]
	t.ai.remember_set(lane["name"])
	if t.human and human_player != null and human_player != a:
		feed["sets"] = int(feed["sets"]) + 1
		if hitter == human_player:
			feed["mine"] = int(feed["mine"]) + 1
	var combo := _try_combo(t, a, hitter)
	var god := {} if not combo.is_empty() else _try_special(t, a, "set")
	var setter_skill: float = a.data.n("set") * _skill(t)
	var q: float
	if a.role == "S":
		q = 0.38 + setter_skill * 0.6
	else:
		q = 0.18 + setter_skill * 0.5
	if a.data.has_skill("magic_hands"):
		q += 0.08
	q -= off * 0.06
	if contact.y < 1.5:
		q -= 0.15
	q += _q_noise(t) * 0.8 + tmod + _clutch(t, a)
	if not combo.is_empty() or not god.is_empty():
		q = 1.0
	q = clampf(q, 0.0, 1.0)
	var c2: Vector2 = lane["contact"]
	var ch := hitter.reach_stand() + hitter.data.jump_height() - 0.08
	var err_r := pow(1.0 - q, 1.4) * 1.9
	var ang := rng.randf() * TAU
	var tgt2 := c2 + Vector2(cos(ang) * err_r, sin(ang) * err_r * 0.7)
	# keep the set on our side of the net (quicks are set tight to it)
	tgt2.y = maxf(tgt2.y, 0.55 if lane.get("quick", false) else 0.15)
	var target := VB.court_to_world(t.s, tgt2.x, tgt2.y, ch)
	var apex := ch + float(lane["apex"]) + (1.0 - q) * rng.randf_range(-0.2, 0.6)
	if lane.get("quick", false):
		apex = maxf(apex, contact.y + 0.6)
		# the middle is late (called late or far away): float the quick a little higher
		var appr: Vector2 = lane["approach"]
		var lag := Vector2(t.ai.lat(hitter.pos) - appr.x, t.ai.dep(hitter.pos) - appr.y).length()
		if lag > 1.2:
			apex += minf(lag - 1.2, 2.0) * 0.45
	var v := VB.solve_apex(contact, target, apex)
	ball.launch(contact, v)
	a.start_action("set" if contact.y > 1.5 else "pass", 0.5)
	_register_touch(a, "set")
	t.stat_add(a, "sets")
	set_plan[t.idx] = {"hitter": hitter, "lane": lane, "contact": target, "q": q, "combo": combo, "god": not god.is_empty()}
	if t.human:
		hum["set_pick"] = ""
		hum.erase("set_dir")
	game_event.emit("set", {"player": a, "hitter": hitter, "lane": lane["name"], "call": TeamAI.call_of(lane["name"]), "label": lane["label"], "q": q, "team": t.idx})
	replan()
	# coverage and the opponent's block read
	var hp: Dictionary = hitter.plan
	var t_contact: float = hp.get("t", time + 1.0)
	var o := opp(t.idx)
	var od := diff_of(o)
	var quick: bool = lane.get("quick", false)
	var delay: float = float(od["react"]) * (1.5 - float(od["read"])) + (0.0 if quick else 0.1)
	if combo.is_empty() and god.is_empty():
		schedule(time + delay, func(): o.ai.read_attack(hitter, target, t_contact, quick))
	schedule(time + 0.35, func(): if phase == "rally" and touch_team == t.idx: t.ai.coverage(hitter, target))

func _do_free(t: MatchTeam, a: Athlete, tmod: float) -> void:
	var contact := ball.pos
	var q := clampf(0.45 + a.data.n("rcv") * 0.45 + _q_noise(t) + tmod, 0.0, 1.0)
	var tgt := VB.court_to_world(t.s, rng.randf_range(-2.5, 2.5), -rng.randf_range(5.0, 7.5), VB.BALL_R)
	tgt += Vector3(rng.randfn(0, (1.0 - q) * 2.0), 0, rng.randfn(0, (1.0 - q) * 2.0))
	var v := VB.solve_apex(contact, tgt, maxf(contact.y + 1.2, VB.NET_H + 2.0))
	ball.launch(contact, v)
	a.start_action("pass" if contact.y < 1.6 else "set", 0.5)
	_register_touch(a, "free")
	game_event.emit("free", {"player": a, "team": t.idx})
	set_plan[t.idx] = {}
	replan()

func _do_tip_over(t: MatchTeam, a: Athlete, contact: Vector3, kind: String) -> void:
	var o := opp(t.idx)
	var best := Vector3.ZERO
	var best_sc := -INF
	for i in 6:
		var w := VB.court_to_world(t.s, rng.randf_range(-3.8, 3.8), -rng.randf_range(1.0, 3.2))
		var near := INF
		for b in o.players:
			near = minf(near, Vector2(b.pos.x - w.x, b.pos.z - w.z).length())
		if near > best_sc:
			best_sc = near
			best = w
	best.y = VB.BALL_R
	var v := VB.solve_apex(contact, best, maxf(contact.y + 0.55, VB.NET_H + 0.6))
	ball.launch(contact, v)
	a.start_action("set" if kind == "dump" else "tip", 0.5)
	_register_touch(a, kind)
	last_attack = {"player": a, "team": t.idx, "crosses": crosses, "kind": kind}
	t.stat_add(a, "attacks")
	game_event.emit("tip", {"player": a, "team": t.idx, "kind": kind})
	set_plan[t.idx] = {}
	block_armed_until = time + 1.2
	block_done = false
	replan()

## Player-chosen second / third ball over the net: a tip near the net, otherwise a lob into open court.
func _do_human_over(t: MatchTeam, a: Athlete, contact: Vector3) -> void:
	if contact.y > VB.NET_H - 0.2 and absf(contact.z) < 2.2:
		_do_tip_over(t, a, contact, "dump")
		return
	var o := opp(t.idx)
	var best := Vector3.ZERO
	var best_sc := -INF
	for i in 8:
		var w := VB.court_to_world(t.s, rng.randf_range(-3.6, 3.6), -rng.randf_range(1.5, 7.5))
		var near := INF
		for b in o.players:
			near = minf(near, Vector2(b.pos.x - w.x, b.pos.z - w.z).length())
		if near > best_sc:
			best_sc = near
			best = w
	best.y = VB.BALL_R
	var v := VB.solve_apex(contact, best, maxf(contact.y + 1.0, VB.NET_H + 1.8))
	ball.launch(contact, v)
	a.start_action("set" if contact.y > 1.5 else "pass", 0.5)
	_register_touch(a, "dump")
	last_attack = {"player": a, "team": t.idx, "crosses": crosses, "kind": "dump"}
	t.stat_add(a, "attacks")
	game_event.emit("tip", {"player": a, "team": t.idx, "kind": "lob"})
	set_plan[t.idx] = {}
	block_armed_until = time + 1.2
	block_done = false
	replan()

func _check_attack(t: MatchTeam, a: Athlete, pl: Dictionary) -> void:
	var tc: float = pl["t"]
	var human_ctl: bool = pl.get("human", false)
	if not a.airborne:
		if time > tc + 0.05:
			if human_ctl:
				# never jumped: try to keep the ball alive with a free ball
				a.plan = {}
				game_event.emit("msg", {"text": "沒有起跳！"})
				var c := _find_contact(t, a, "free", time, 0.0)
				if not c.is_empty():
					c["type"] = "free"
					c["k"] = 2
					c["human"] = true
					_assign_plan(t, a, c)
				else:
					replan()
			else:
				_miss(t, a, "")
		return
	var hand := a.ground_pos() + Vector3(0, a.hand_height(), 0) + a.forward() * 0.25
	var dv := ball.pos - hand
	var in_zone := Vector2(dv.x, dv.z).length() < 0.85 and dv.y < 0.35 and dv.y > -0.95
	if not in_zone:
		if time > tc + 0.25:
			a.plan["hit_done"] = true
			_miss(t, a, "沒打到" if human_ctl else "")
		return
	var tmod := 0.0
	if human_ctl:
		var pa: float = hum["press_a"]
		if pa < pl.get("jump_time", 0.0) - 0.05 and not hum["tip"]:
			# hit not pressed yet: allow while the ball is in the zone
			if assist >= 2:
				tmod = -0.1
			else:
				return
		else:
			var dtp := pa - time
			tmod = 0.1 if absf(dtp) < 0.12 else (0.0 if absf(dtp) < 0.3 else -0.12)
			game_event.emit("timing", {"label": "完美" if tmod > 0.05 else ("很好" if tmod == 0.0 else "偏早"), "player": a})
	_do_attack(t, a, tmod)

func _do_attack(t: MatchTeam, a: Athlete, tmod: float) -> void:
	var contact := ball.pos
	a.plan["hit_done"] = true
	var top := a.reach_stand() + a.data.jump_height()
	var hf := clampf((contact.y - VB.NET_H) / maxf(top - VB.NET_H, 0.3), 0.0, 1.2)
	var depth := t.s * contact.z
	var human_ctl := t.human and controls(a)
	# back-row attack rule
	if not t.is_front(a) and depth < VB.ATTACK_LINE - 0.1 and contact.y > VB.NET_H:
		# a back-row player in the front zone may not attack above the net: push it over instead
		a.plan = {}
		if human_ctl:
			game_event.emit("msg", {"text": "後排球員進入前區，只能推球過網"})
		_do_free(t, a, -0.1)
		return
	var choice := t.ai.choose_attack(a, contact, hf)
	var target: Vector3 = choice["target"]
	var kind: String = choice["kind"]
	if human_ctl:
		kind = "tip" if hum["tip"] else ("roll" if hf < 0.2 else "spike")
		var mv: Vector2 = hum["dir"]
		var base_l := -t.s * target.x * 0.4
		var base_d := absf(target.z)
		var lx := clampf(base_l + mv.x * 3.6, -4.1, 4.1)
		var dd := clampf(6.0 + mv.y * 2.6, 1.2, 8.6) if mv.length() > 0.2 else clampf(base_d, 1.5, 8.4)
		if kind == "tip":
			dd = clampf(2.0 + mv.y * 1.2, 1.0, 3.5)
		target = VB.court_to_world(t.s, lx, -dd)
	target.y = VB.BALL_R
	if kind == "tip":
		a.plan = {}
		_do_tip_over_target(t, a, contact, target)
		return
	var sp_set: Dictionary = set_plan[t.idx]
	var mine_set: bool = sp_set.get("hitter") == a
	var combo: Dictionary = sp_set.get("combo", {}) if mine_set else {}
	var god: bool = mine_set and bool(sp_set.get("god", false))
	var sp := _try_special(t, a, "attack") if combo.is_empty() else {}
	if not combo.is_empty() or not sp.is_empty():
		tmod = maxf(tmod, 0.1)
	var atk: float = a.data.n("atk") * _skill(t)
	var acc := atk * 0.6 + 0.35 + (0.12 if a.data.has_skill("hawk_eye") else 0.0) + _clutch(t, a)
	var power := (15.5 + atk * 9.5) * (0.72 + 0.28 * minf(hf, 1.0))
	if a.data.has_skill("cannon"):
		power *= 1.12
	if a.role == "MB" and a.data.has_skill("quick"):
		power *= 1.05
	if tmod > 0.05:
		power *= 1.08
		acc += 0.12
	elif tmod < -0.05:
		power *= 0.86
		acc -= 0.12
	var special_id := ""
	if not combo.is_empty():
		special_id = "combo"
		power *= 1.3 * float(combo["f"])
		acc += 0.45
	elif not sp.is_empty():
		special_id = sp["id"]
		power *= {"meteor": 1.25, "thunder": 1.15, "shadow": 1.12}.get(special_id, 1.1) * float(sp["f"])
		acc += 0.35
	elif god:
		power *= 1.08
		acc += 0.1
	if special_id != "":
		kind = "spike"
	var v := Vector3.ZERO
	var spin := 0.0
	if kind == "spike":
		spin = 42.0
		var spd := power
		for _i in 7:
			v = VB.solve_speed(contact, target, spd, spin, VB.NET_H + 0.1)
			if v != Vector3.ZERO:
				break
			spd *= 0.9
	if v == Vector3.ZERO:
		kind = "roll"
		spin = 14.0
		var deep := target + Vector3(0, 0, -t.s * 1.5)
		deep.z = clampf(deep.z, -8.3, 8.3)
		v = VB.solve_apex(contact, deep, maxf(contact.y + 0.8, VB.NET_H + 1.1), VB.topspin_for(deep - contact, spin))
	var err: float = float(diff_of(t)["err"]) if not t.human else 1.0
	var yaw := rng.randfn(0.0, (1.05 - clampf(acc, 0.0, 1.0)) * 0.085 * err + (1.0 - minf(hf, 1.0)) * 0.02)
	var pitch := rng.randfn(0.0, (1.05 - clampf(acc, 0.0, 1.0)) * 0.05 * err)
	v = _perturb(v, yaw, pitch)
	ball.launch(contact, v, VB.topspin_for(v, spin))
	a.plan = {"hit_done": true}
	a.start_action("swing", 0.5)
	_register_touch(a, "attack")
	last_attack = {"player": a, "team": t.idx, "crosses": crosses, "kind": kind, "speed": v.length(), "perfect": tmod > 0.05, "special": special_id}
	t.stat_add(a, "attacks")
	block_armed_until = time + 1.0
	# combos, the shadow quick and the god set leave the block behind
	block_done = special_id in ["combo", "shadow"] or god
	set_plan[t.idx] = {}
	game_event.emit("attack", {"player": a, "team": t.idx, "kind": kind, "speed": v.length(), "perfect": tmod > 0.05})
	replan()

func _do_tip_over_target(t: MatchTeam, a: Athlete, contact: Vector3, target: Vector3) -> void:
	var v := VB.solve_apex(contact, target, maxf(contact.y + 0.5, VB.NET_H + 0.55))
	ball.launch(contact, v)
	a.start_action("tip", 0.5)
	_register_touch(a, "tip")
	last_attack = {"player": a, "team": t.idx, "crosses": crosses, "kind": "tip"}
	t.stat_add(a, "attacks")
	block_armed_until = time + 1.2
	block_done = false
	set_plan[t.idx] = {}
	game_event.emit("tip", {"player": a, "team": t.idx, "kind": "tip"})
	replan()

# ----------------------------------------------------------------- block ---

func block_strength_vs(attacking_team: int, lane: Dictionary) -> float:
	var o := opp(attacking_team)
	var c2: Vector2 = lane["contact"]
	var world_x: float = teams[attacking_team].s * c2.x
	var best := 0.0
	for a in o.players:
		if o.is_front(a):
			var near := 1.0 - clampf(absf(a.pos.x - world_x) / 4.0, 0.0, 1.0)
			best = maxf(best, a.data.n("blk") * near)
	return best

func _update_blocks() -> void:
	for t in teams:
		for a in t.players:
			if a.block_info.is_empty() or a.airborne:
				continue
			var bi := a.block_info
			if bi.get("jumped", false):
				continue
			var t_contact: float = bi["t_contact"]
			var bh := 0.5 + a.data.n("jmp") * 0.35
			var tap := a.time_to_apex(bh)
			var t_jump := t_contact + 0.1 - tap
			if t.human and a == hum["active"] and human_does("block"):
				continue
			if time >= t_jump + rng.randfn(0.0, 0.04 * float(diff_of(t)["err"])):
				bi["jumped"] = true
				a.jump(bh)
				a.start_action("block", 1.2)

func _block_check() -> void:
	if block_done or time > block_armed_until or last_attack.is_empty():
		return
	var att_team: int = last_attack["team"]
	var d := opp(att_team)
	for a in d.players:
		if not a.airborne:
			continue
		var top := a.hand_height() + 0.12
		if top < VB.NET_H + 0.12:
			continue
		var w := 0.42 * (1.25 if a.data.has_skill("wall") else 1.0)
		var dx := ball.pos.x - a.pos.x
		var zz := ball.pos.z * a.s
		if absf(dx) > w + VB.BALL_R:
			continue
		if ball.pos.y < VB.NET_H - 0.2 or ball.pos.y > top + VB.BALL_R:
			continue
		if zz < -0.4 or zz > 0.25:
			continue
		_resolve_block(d, a, dx, w)
		return

func _resolve_block(d: MatchTeam, a: Athlete, dx: float, w: float) -> void:
	block_done = true
	var att: Athlete = last_attack["player"]
	var cover := 1.0 - clampf(absf(dx) / w, 0.0, 1.0)
	var timing := clampf(1.0 - (a.jump_h - a.pos.y) / maxf(a.jump_h, 0.1) * 1.4, 0.0, 1.0)
	var n_bl := 0
	for b in d.players:
		if b.airborne and b.action == "block":
			n_bl += 1
	var sk := a.data.n("blk") * _skill(d) + (0.1 if a.data.has_skill("wall") else 0.0)
	var solid := (0.35 + sk * 0.65) * (0.5 + 0.5 * timing) * (0.55 + 0.45 * cover) * (1.0 + 0.12 * (n_bl - 1))
	var sp := ball.vel.length()
	var pw := sp / 26.0
	var p_stuff := clampf(solid * 0.92 - pw * 0.3 + 0.08, 0.04, 0.68)
	if str(last_attack.get("special", "")) == "meteor":
		p_stuff *= 0.2
	var wall := _try_special(d, a, "block")
	if not wall.is_empty():
		p_stuff = maxf(p_stuff * 2.5, 0.6 + 0.05 * (float(wall["lv"]) - 1.0))
	var p_tool := (0.42 if cover < 0.3 else 0.07) * (0.6 + att.data.n("atk") * 0.6)
	var r := rng.randf()
	var v := ball.vel
	var outcome := ""
	var sd := a.s
	if r < p_stuff:
		outcome = "stuff"
		v = Vector3(v.x * 0.25 + rng.randf_range(-1.2, 1.2), -absf(v.y) * 0.25 - rng.randf_range(0.5, 2.5), -sd * sp * rng.randf_range(0.28, 0.42))
	elif r < p_stuff + p_tool:
		outcome = "tool"
		v = Vector3(v.x * 0.5 + signf(dx if dx != 0.0 else 1.0) * rng.randf_range(3.5, 7.0), absf(v.y) * 0.2 + rng.randf_range(1.0, 4.5), v.z * 0.55)
	else:
		outcome = "soft"
		if rng.randf() < 0.28:
			v = Vector3(v.x * 0.3, rng.randf_range(2.5, 4.5), -sd * rng.randf_range(1.0, 2.5))
		else:
			v = Vector3(v.x * 0.3, rng.randf_range(2.5, 5.0), v.z * rng.randf_range(0.12, 0.3))
	ball.pos.z = -sd * maxf(absf(ball.pos.z), 0.12) if outcome == "stuff" else ball.pos.z
	ball.launch(ball.pos, v)
	_register_touch(a, "block")
	last_block = {"player": a, "team": d.idx, "outcome": outcome}
	game_event.emit("block", {"player": a, "team": d.idx, "outcome": outcome})
	replan()

# ------------------------------------------------------------ body hits ---

func _body_check() -> void:
	if not ball.flying or ball.vel.length() < 2.0:
		return
	for t in teams:
		for a in t.players:
			if time - a.touched_at < 0.35:
				continue
			if not a.plan.is_empty():
				continue
			if touch_team == t.idx and ball.vel.length() < 12.0:
				continue
			var dd := Vector2(ball.pos.x - a.pos.x, ball.pos.z - a.pos.z)
			if dd.length() > 0.27 + VB.BALL_R:
				continue
			var y := ball.pos.y - a.pos.y
			if y < 0.15 or y > a.data.height / 100.0 * 0.93:
				continue
			var n := Vector3(dd.x, 0, dd.y).normalized()
			if ball.vel.dot(n) > 0.0:
				continue
			var v := ball.vel.bounce(n) * 0.42 + Vector3(0, 1.8, 0)
			ball.launch(ball.pos + n * 0.05, v)
			a.start_action("pass", 0.4)
			_register_touch(a, "deflect")
			game_event.emit("deflect", {"player": a})
			replan()
			return

# ----------------------------------------------------------------- rules ---

func _register_touch(a: Athlete, typ: String) -> void:
	var ti := a.team_idx
	a.touched_at = time
	rally_touches += 1
	if typ == "block":
		touch_team = ti
		touch_count = 0
	else:
		if touch_team == ti and last_touch_type != "block":
			touch_count += 1
		elif touch_team == ti and last_touch_type == "block":
			touch_count = 1
		else:
			touch_team = ti
			touch_count = 1
		if typ == "serve":
			touch_count = 1
	if typ != "block" and typ != "serve" and last_toucher == a and last_touch_type != "block" and rally_touches > 1 and typ != "deflect":
		game_event.emit("msg", {"text": "連擊犯規"})
		_point(1 - ti, "double", {"player": a})
		return
	last_toucher = a
	last_touch_type = typ
	_touch_seq.append("%d:%s:%s#%d(c%d)" % [ti, typ, a.role, a.data.number, touch_count])
	if touch_count > 3:
		if bot_human or not visual:
			print("FOUR HITS seq: ", _touch_seq)
		game_event.emit("msg", {"text": "四次擊球犯規"})
		_point(1 - ti, "four_hits", {"player": a})

func _rules_check(prev: Vector3) -> void:
	if rally_over:
		return
	# net crossing
	if signf(prev.z) != signf(ball.pos.z) and prev.z != 0.0:
		var x := lerpf(prev.x, ball.pos.x, absf(prev.z) / maxf(absf(prev.z - ball.pos.z), 1e-6))
		crosses += 1
		if last_touch_type == "serve":
			serve_crossed = true
		if absf(x) > VB.ANTENNA_X:
			game_event.emit("msg", {"text": "標竿外"})
			_point(1 - touch_team, "outside_antenna", {})
			return
		if ball.pos.y < VB.NET_BOTTOM:
			_point(1 - touch_team, "under_net", {})
			return
		var to_team := 0 if ball.pos.z > 0 else 1
		game_event.emit("cross", {"to": to_team})
		schedule(time + 0.5, func(): teams[to_team].ai.clear_blocks())
	# net touch by jumping players
	for t in teams:
		for a in t.players:
			if a.airborne and absf(a.pos.z) < 0.24 and absf(a.pos.x) < VB.NET_HALF_W and phase == "rally":
				game_event.emit("msg", {"text": "觸網犯規"})
				_point(1 - t.idx, "net_touch", {"player": a})
				return
	# floor
	if ball.floor_hits > 0:
		var p := ball.pos
		var inside := VB.in_court(p)
		var side := VB.side_of(p)
		var side_team := 0 if side == 1 else 1
		if inside:
			_point(1 - side_team, "in", {"pos": p})
		else:
			_point(1 - touch_team if touch_team >= 0 else 1 - side_team, "out", {"pos": p})
		return
	# ball flew far away
	if absf(ball.pos.x) > 12.0 or absf(ball.pos.z) > 18.0:
		_point(1 - touch_team, "out", {"pos": ball.pos})

func _on_ball_net(kind: String, pos: Vector3) -> void:
	game_event.emit("net", {"kind": kind, "pos": pos})
	if phase == "rally" or phase == "toss":
		replan()

func _on_ball_antenna(pos: Vector3) -> void:
	if (phase == "rally" or phase == "toss") and not rally_over:
		game_event.emit("msg", {"text": "碰到標竿"})
		_point(1 - touch_team, "antenna", {"pos": pos})

func _point(winner: int, reason: String, info: Dictionary) -> void:
	if rally_over:
		return
	rally_over = true
	phase = "dead"
	phase_t = 0.0
	var w := teams[winner]
	var l := opp(winner)
	w.score += 1
	var deficit := l.score - (w.score - 1)
	biggest_deficit[winner] = maxi(biggest_deficit[winner], deficit)
	# statistics
	var credit := ""
	var credited: Athlete = null
	var attack_won := not last_attack.is_empty() and int(last_attack["team"]) == winner and crosses <= int(last_attack["crosses"]) + 1
	if reason == "in" or reason == "out" or reason == "antenna":
		if not last_block.is_empty() and int(last_block["team"]) == winner and last_block["outcome"] == "stuff" and last_toucher == last_block["player"]:
			credit = "block"
			credited = last_block["player"]
			w.stat_add(credited, "blocks")
		elif attack_won and (reason == "in" or touch_team == 1 - winner):
			credit = "kill"
			credited = last_attack["player"]
			w.stat_add(credited, "kills")
		elif last_touch_type == "serve" and touch_team == winner and reason == "in":
			credit = "ace"
			credited = last_toucher
			w.stat_add(credited, "aces")
			if not visual:
				var lp := ball.pos
				game_event.emit("noplan", {"label": "ACE untouched x%.0f z%.0f" % [lp.x, absf(lp.z)]})
		elif serve_crossed and touch_count <= 1 and touch_team == 1 - winner and crosses == 1 and last_attack.is_empty() and rally_touches <= 2:
			credit = "ace"
			credited = teams[serving].server()
			w.stat_add(credited, "aces")
			if not visual:
				game_event.emit("noplan", {"label": "ACE shank"})
		elif touch_team == 1 - winner and last_toucher != null:
			credit = "error"
			if last_touch_type == "serve":
				credit = "serve_error"
			l.stat_add(last_toucher, "errors")
			if last_touch_type == "attack" or last_touch_type == "tip":
				l.stat_add(last_toucher, "attack_errors")
	else:
		credit = "fault"
		if info.has("player"):
			l.stat_add(info["player"], "errors")
		if reason == "serve_fault":
			credit = "serve_error"
	var rally := {"winner": winner, "reason": reason, "credit": credit, "touches": rally_touches, "server": serving,
		"crosses": crosses, "score": [teams[0].score, teams[1].score], "set": set_no, "t": time, "player": credited}
	history.append(rally)
	# celebrations
	for a in w.players:
		if not a.airborne:
			a.start_action("celebrate" if a == credited or rng.randf() < 0.35 else "fist", 1.8)
		a.plan = {}
	for a in l.players:
		if not a.airborne:
			a.start_action("sad", 1.6)
		a.plan = {}
	game_event.emit("point", rally)
	spirit_add(winner, 14.0 + (8.0 if credit in ["block", "ace"] else 0.0))
	spirit_add(1 - winner, 6.0)
	if drill_mode:
		return
	score_changed.emit()
	if winner != serving:
		w.rotate()
		serving = winner
		game_event.emit("sideout", {"team": winner})

func _after_point() -> void:
	var tp := set_target_points()
	var a := teams[0].score
	var b := teams[1].score
	if (a >= tp or b >= tp) and absi(a - b) >= 2:
		var winner := 0 if a > b else 1
		teams[winner].sets += 1
		for t in teams:
			t.set_scores.append(t.score)
		game_event.emit("set_end", {"winner": winner, "set": set_no, "score": [a, b], "comeback": biggest_deficit[winner] >= 5})
		biggest_deficit = [0, 0]
		if teams[winner].sets >= sets_to_win:
			phase = "over"
			var res := result()
			game_event.emit("match_end", res)
			match_finished.emit(res)
			return
		phase = "between_sets"
		phase_t = 0.0
		# first serve alternates set by set; line-ups return to their starting rotation
		serving = first_server if (set_no + 1) % 2 == 1 else 1 - first_server
		for t in teams:
			t.rot = [0, 1, 2, 3, 4, 5]
		score_changed.emit()
		return
	_new_rally()

func result() -> Dictionary:
	var w := 0 if teams[0].sets > teams[1].sets else 1
	return {"winner": w, "sets": [teams[0].sets, teams[1].sets], "set_scores": [teams[0].set_scores, teams[1].set_scores],
		"stats": [teams[0].stats, teams[1].stats], "rallies": history.size(), "time": time,
		"hero": human_player.data.id if human_player != null else "", "tally": tally.duplicate(),
		"feed": feed.duplicate()}

# ----------------------------------------------------------------- human ---

func human_does(kind: String) -> bool:
	if human_types.is_empty():
		return true
	if kind == "pass" or kind == "dig":
		return human_types.has("pass") or human_types.has("dig")
	return human_types.has(kind)

## Training drills: reset the court without touching the score.
func drill_reset(serving_team: int) -> void:
	serving = serving_team
	_new_rally(false)

## Training drills: a coach throws an easy ball to `team_idx`'s setter.
func drill_toss(team_idx: int) -> void:
	var t := teams[team_idx]
	_new_rally(false)
	for tm in teams:
		for a in tm.players:
			a.action = ""
	opp(team_idx).ai.defense_base(1.0)
	for a in t.players:
		var b := t.ai.specialist_base(a)
		a.set_target(VB.court_to_world(t.s, b.x, b.y), 1.0)
	# the setter starts near the target zone so the drill's player really is the setter
	var st0 := t.setter()
	st0.teleport(VB.court_to_world(t.s, TeamAI.SETTER_SPOT.x + 0.6, TeamAI.SETTER_SPOT.y + 1.6))
	ball.hold(null)
	ball.held_by = null
	var from := VB.court_to_world(t.s, -1.0, 5.5, 1.0)
	var to := VB.court_to_world(t.s, TeamAI.SETTER_SPOT.x, TeamAI.SETTER_SPOT.y, 2.35)
	phase = "rally"
	phase_t = 0.0
	ball.launch(from, VB.solve_apex(from, to, 4.6))
	touch_team = team_idx
	touch_count = 1
	last_touch_type = "pass"
	last_toucher = null
	rally_touches = 1
	crosses = 0
	t.ai.pre_pick("quick_a")
	replan()
	var setter := t.setter()
	setter.set_target(VB.court_to_world(t.s, TeamAI.SETTER_SPOT.x, TeamAI.SETTER_SPOT.y + 0.2), 1.0)
	t.ai.transition_offense(Vector3.ZERO, setter)

func human_team() -> MatchTeam:
	return teams[human_idx] if human_idx >= 0 else null

func _human_step(dt: float) -> void:
	var t := teams[human_idx]
	if bot_human:
		_bot_step(t)
	var mv: Vector2 = inp["move"]
	var a_now: bool = inp["a"]
	var b_now: bool = inp["b"]
	var tip_now: bool = inp["tip"]
	# choose active player
	var act: Athlete = _pick_active(t)
	if act != hum["active"]:
		if hum["active"] != null:
			(hum["active"] as Athlete).active = false
		hum["active"] = act
		if act:
			act.active = true
	if a_now or b_now or tip_now:
		hum["dir"] = mv
	if tip_now:
		hum["tip"] = true
	# serve
	if (phase == "pre_serve" or phase == "toss") and serving == human_idx and human_does("serve") and controls(t.server()):
		_human_serve(t, mv, a_now, b_now, dt)
		return
	if phase != "rally" or act == null:
		return
	var pl := act.plan
	var calling := set_window()
	if calling and mv.length() > 0.5:
		human_set_pick(set_call_from_dir(mv))
	# manual movement (while calling a set the stick picks the set; the setter runs to the ball)
	if not auto_move and not act.airborne and not calling:
		if mv.length() > 0.15:
			var dirw := Vector3(mv.x, 0, -mv.y) * t.s
			act.set_target(act.ground_pos() + dirw * 1.2, clampf(mv.length(), 0.3, 1.0))
		elif pl.is_empty() and act.block_info.is_empty():
			act.set_target(act.ground_pos(), 1.0)
	var ground_tip: bool = tip_now and not pl.is_empty() and pl.get("type", "") in ["set", "free"]
	# single-player mode: call for a ball a teammate was going to play ("我來！")
	if (a_now or tip_now) and pl.is_empty() and human_player != null and act.block_info.is_empty() and not act.airborne:
		if _claim_ball(act):
			pl = act.plan
			ground_tip = tip_now and pl.get("type", "") in ["set", "free"]
			var tc0: float = pl.get("t", 1e9)
			if tc0 - time > 0.45:
				a_now = false
				ground_tip = false
	if a_now or ground_tip:
		hum["press_a"] = time
		hum["dir"] = mv
		if not pl.is_empty() and pl.has("t") and pl["type"] != "attack" and not pl.has("press"):
			var tc: float = pl["t"]
			if time > tc - 1.2:
				pl["press"] = time
				pl["early"] = time < tc - 0.45
				pl["dir"] = mv
				pl["tip"] = tip_now
	if not pl.is_empty() and pl["type"] == "attack":
		if (b_now or (a_now and not act.airborne)) and not act.airborne and not pl.get("jumped", false):
			pl["jump_time"] = time
			_attack_jump(act)
			hum["press_a"] = -100.0
			hum["tip"] = false
		elif (a_now or tip_now) and act.airborne:
			hum["press_a"] = time
			pl["jump_time"] = pl.get("jump_time", time)
			hum["dir"] = mv
	# dive (B with no attack / block to make)
	if b_now and not act.airborne and act.action != "dive" and act.block_info.is_empty() and pl.get("type", "") != "attack":
		_human_dive(t, act, mv)
		return
	# blocking
	if not human_does("block"):
		return
	if not act.block_info.is_empty() and not act.airborne and pl.is_empty() and not act.block_info.get("jumped", false):
		var bi := act.block_info
		if auto_move:
			var bx: float = float(bi["x"]) + mv.x * 1.0 * t.s
			act.set_target(VB.court_to_world(t.s, clampf(bx, -4.3, 4.3), 0.45), 1.0)
		if b_now or a_now:
			bi["jumped"] = true
			act.jump(0.5 + act.data.n("jmp") * 0.35)
			act.start_action("block", 1.2)

# ------------------------------------------------------------ 熱血 / 必殺技 ---

func spirit_add(ti: int, amt: float) -> void:
	if not spirit_on or drill_mode or amt <= 0.0:
		return
	var was: bool = spirit[ti] >= SPIRIT_MAX
	spirit[ti] = clampf(spirit[ti] + amt, 0.0, SPIRIT_MAX)
	if not was and spirit[ti] >= SPIRIT_MAX:
		game_event.emit("spirit_full", {"team": ti})

func spirit_ready(ti: int) -> bool:
	return spirit_on and not drill_mode and spirit[ti] >= SPIRIT_MAX and not armed[ti]

## The player triggers 熱血全開: the next action of their athlete becomes a special move.
func human_arm() -> void:
	if human_idx < 0 or not spirit_ready(human_idx) or phase == "over":
		return
	armed[human_idx] = true
	game_event.emit("armed", {"team": human_idx})

func sp_level(a: Athlete) -> int:
	if teams[a.team_idx].data.id == "dawn":
		return clampi(a.data.sp_lv, 1, 5)
	return clampi(1 + int((a.data.overall() - 40) / 12), 1, 5)

func _special_info(id: String, a: Athlete, lv: int, name := "") -> Dictionary:
	var d: Dictionary = DB.SPECIALS[id] if DB.SPECIALS.has(id) else DB.COMBOS[id]
	return {"id": id, "name": name if name != "" else str(d["name"]), "color": Color(str(d["color"])), "player": a,
		"team": a.team_idx, "lv": lv, "f": 1.0 + 0.07 * float(lv - 1)}

## Consume the team's armed 熱血 for `kind` (attack / dump / set / dig / serve / block) if it applies.
func _try_special(t: MatchTeam, a: Athlete, kind: String) -> Dictionary:
	if not armed[t.idx] or (t.human and not controls(a)):
		return {}
	var id := ""
	match kind:
		"attack":
			id = a.data.special_id()
			if id == "phantom":
				return {}
		"dump":
			id = "phantom" if a.role == "S" else ""
		"set":
			id = "god_set"
		"dig":
			id = "guard" if t.human else ""
		"serve":
			# the AI saves most of its 熱血 for the attack
			id = "comet" if t.human or rng.randf() < 0.35 else ""
		"block":
			id = "sky_wall"
	if id == "":
		return {}
	armed[t.idx] = false
	spirit[t.idx] = 0.0
	if t.human:
		tally["specials"] = int(tally["specials"]) + 1
	var info := _special_info(id, a, sp_level(a))
	info["kind"] = kind
	game_event.emit("special", info)
	return info

## Setter + hitter 組合技 if the team has it unlocked and 熱血 armed.
func _try_combo(t: MatchTeam, setter: Athlete, hitter: Athlete) -> Dictionary:
	if not armed[t.idx] or setter.role != "S":
		return {}
	if t.human and not (controls(setter) or controls(hitter)):
		return {}
	var id := "s_" + hitter.role.to_lower()
	var lv := int((combos[t.idx] as Dictionary).get(id, 0))
	if lv <= 0 or not DB.COMBOS.has(id):
		return {}
	armed[t.idx] = false
	spirit[t.idx] = 0.0
	if t.human:
		tally["specials"] = int(tally["specials"]) + 1
	var info := _special_info(id, hitter, lv)
	info["f"] = 1.0 + 0.1 * float(lv - 1)
	info["combo"] = true
	info["setter"] = setter
	info["kind"] = "combo"
	game_event.emit("special", info)
	return info

func _phantom_check(t: MatchTeam, a: Athlete) -> void:
	var sp := _try_special(t, a, "dump")
	if not sp.is_empty():
		phantom = {"team": t.idx, "until": time + 1.5}

func _claimed() -> bool:
	return human_player != null and int(hum.get("claim", -1)) == rally_touches

## The player wants this ball: re-plan the touch with their athlete. True if they can reach it.
func _claim_ball(act: Athlete) -> bool:
	if phase != "rally" or rally_over or act == last_toucher and touch_team == human_idx:
		return false
	if touch_team == human_idx and touch_count >= 3:
		return false
	hum["claim"] = rally_touches
	replan()
	if act.plan.is_empty():
		hum["claim"] = -1
		replan()
		return false
	game_event.emit("msg", {"text": "我來！"})
	return true

## Manual dive: lunge for the ball (auto-contact if it is reachable) or just in the stick direction.
func _human_dive(t: MatchTeam, act: Athlete, mv: Vector2) -> void:
	var pl := act.plan
	if pl.is_empty() and human_player != null:
		_claim_ball(act)
		pl = act.plan
	var to := Vector3.ZERO
	if not pl.is_empty() and pl.has("stand") and pl.has("t"):
		to = (pl["stand"] as Vector3) - act.ground_pos()
		pl["dive"] = true
		pl["dived"] = true
		if not pl.has("press"):
			pl["press"] = float(pl["t"])
			pl["auto_hit"] = true
	else:
		var d := Vector3(mv.x, 0, -mv.y) * t.s
		if d.length() < 0.2:
			d = act.forward()
		to = d.normalized() * 2.2
	if to.length() < 0.3:
		to = act.forward() * 0.3
	act.start_action("dive", 1.6)
	act.jump(0.18, to.normalized() * clampf(to.length() / 0.32, 3.0, 7.5))
	act.stun = 1.3
	game_event.emit("dive", {"player": act})

## Choose the single athlete the player steers (slot in the line-up, -1 = whole team).
func set_control(slot: int) -> void:
	human_player = null
	if human_idx >= 0 and slot >= 0 and slot < teams[human_idx].players.size():
		human_player = teams[human_idx].players[slot]
	if hum["active"] != null:
		(hum["active"] as Athlete).active = false
	hum["active"] = null

## Does the player steer this athlete? (Everyone on the human team unless a single player was chosen.)
func controls(a: Athlete) -> bool:
	return human_player == null or a == human_player

func _pick_active(t: MatchTeam) -> Athlete:
	if human_player != null:
		return human_player
	if phase == "pre_serve" or phase == "toss":
		if serving == t.idx:
			return t.server()
	for a in t.players:
		if not a.plan.is_empty() and a.plan.has("type"):
			return a
	# defending: control the main blocker until the attack passes
	if phase == "rally" and not t.ai.blockers.is_empty() and (last_attack.is_empty() or time < block_armed_until):
		var best: Athlete = t.ai.blockers[0]
		for b in t.ai.blockers:
			if b.role == "MB":
				best = b
		return best
	return hum["active"] if hum["active"] != null else t.players[1]

func _human_serve(t: MatchTeam, mv: Vector2, a_now: bool, b_now: bool, dt: float) -> void:
	var srv := t.server()
	var stage: int = hum["serve_stage"]
	if phase == "pre_serve":
		if phase_t < 0.8:
			return
		# aim reticle on the opponent court (team-relative)
		var aim: Vector2 = hum["aim"]
		aim.x = clampf(aim.x + mv.x * dt * 4.5, -4.3, 4.3)
		aim.y = clampf(aim.y + mv.y * dt * 4.5, 1.0, 8.8)
		hum["aim"] = aim
		if (a_now or b_now) and (srv.pos - srv.target).length() < 0.5:
			var target := VB.court_to_world(t.s, aim.x, -aim.y, VB.BALL_R)
			hum["gauge"] = 0.0
			hum["serve_stage"] = 1
			_start_toss(srv, "jump" if b_now else "float", target, 0.8, false)
		elif phase_t > 12.0:
			var target2 := VB.court_to_world(t.s, aim.x, -aim.y, VB.BALL_R)
			_start_toss(srv, "float", target2, 0.75, true)
	elif phase == "toss" and stage == 1:
		var hit_at: float = serve_plan["hit_at"]
		hum["gauge"] = clampf(phase_t / (hit_at + 0.3), 0.0, 1.0)
		if (a_now or b_now) and phase_t > 0.2:
			hum["serve_stage"] = 2
			var power: float = hum["gauge"]
			serve_plan["power"] = power
			var lbl := "完美" if absf(power - 0.8) < 0.06 else ("很好" if absf(power - 0.8) < 0.13 else ("太強" if power > 0.8 else "太弱"))
			game_event.emit("timing", {"label": lbl, "player": srv})
			if server_kind == "jump" and not srv.airborne:
				srv.jump(0.65, srv.forward() * 1.2)
				srv.start_action("spike", 1.0)
			_serve_hit(srv, power)

## Test bot that plays the human side through the same input code paths.
## `bot_sigma` is its timing error (s): 0.05 ≈ skilled player, 0.12 ≈ casual.
var bot_sigma := 0.07
var _bot := {}

func _bot_press(key: String) -> void:
	inp[key] = true

func _bot_step(t: MatchTeam) -> void:
	inp["move"] = Vector2.ZERO
	var act: Athlete = hum["active"]
	if spirit_ready(t.idx):
		human_arm()
	if (phase == "pre_serve" or phase == "toss") and serving == t.idx:
		if phase == "pre_serve" and phase_t > 1.2 and int(hum["serve_stage"]) == 0:
			hum["aim"] = Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(4.0, 8.0))
			_bot_press("a" if rng.randf() < 0.6 else "b")
			_bot["gauge"] = clampf(rng.randfn(0.8, bot_sigma), 0.3, 1.0)
		elif phase == "toss" and int(hum["serve_stage"]) == 1 and float(hum["gauge"]) >= float(_bot.get("gauge", 0.8)):
			_bot_press("a")
		return
	if phase != "rally" or act == null:
		return
	var pl := act.plan
	if not pl.is_empty() and pl.has("t"):
		var key := "p%d" % int(float(pl["t"]) * 1000.0)
		if not _bot.has(key):
			_bot[key] = {"err": rng.randfn(0.0, bot_sigma), "err2": rng.randfn(0.0, bot_sigma), "done": 0,
				"dir": Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) if rng.randf() < 0.7 else Vector2.ZERO}
		var b: Dictionary = _bot[key]
		inp["move"] = b["dir"]
		var tc: float = pl["t"]
		if pl["type"] == "attack":
			if int(b["done"]) == 0 and time >= float(pl.get("jump_t", tc - 0.4)) + float(b["err"]):
				_bot_press("b")
				b["done"] = 1
			elif int(b["done"]) == 1 and act.airborne and time >= tc - 0.06 + float(b["err2"]):
				_bot_press("a")
				b["done"] = 2
		elif int(b["done"]) == 0 and time >= tc + float(b["err"]):
			_bot_press("a")
			b["done"] = 1
	elif not act.block_info.is_empty() and not act.airborne and not act.block_info.get("jumped", false):
		var bt: float = act.block_info["t_contact"]
		var key2 := "blk%d" % int(bt * 1000)
		if not _bot.has(key2):
			_bot[key2] = rng.randfn(0.0, bot_sigma)
		var bh := 0.5 + act.data.n("jmp") * 0.35
		if time >= bt + 0.1 - act.time_to_apex(bh) + float(_bot[key2]):
			_bot_press("b")

class_name TeamAI
extends RefCounted
## Tactical brain of one team: formations, who plays the next touch, setter
## distribution, attack target choice, blocking and defensive reads.
## Coordinates are team-relative (lx, d) unless named `world`.

var m: Node             # Match
var team                # MatchTeam
var s := 1
var diff: Dictionary
var rng: RandomNumberGenerator
var last_sets: Array[String] = []
var mode := "base"
var read_hitter: Athlete = null
var read_point := Vector3.ZERO
var pending_mode := ""
var pending_at := -1.0
var blockers: Array[Athlete] = []

const SETTER_SPOT := Vector2(0.8, 0.9)

## Attack lanes, team-relative (lx = right when facing the net, d = metres from the net).
## The setter stands at SETTER_SPOT (right of centre), so C / D quicks are behind the setter.
const LANES := {
	"left": {"name": "left", "contact": Vector2(-3.5, 0.75), "approach": Vector2(-4.1, 3.7), "apex": 1.55, "label": "大砲（左側高球）", "short": "大砲"},
	"quick_a": {"name": "quick_a", "contact": Vector2(0.2, 0.55), "approach": Vector2(0.5, 2.9), "apex": 0.3, "label": "A快（近體快）", "short": "A快", "quick": true},
	"quick_b": {"name": "quick_b", "contact": Vector2(-1.5, 0.6), "approach": Vector2(-1.0, 3.0), "apex": 0.45, "label": "B快（短平快）", "short": "B快", "quick": true},
	"quick_c": {"name": "quick_c", "contact": Vector2(1.6, 0.55), "approach": Vector2(1.3, 2.9), "apex": 0.35, "label": "C快（背快）", "short": "C快", "quick": true},
	"quick_d": {"name": "quick_d", "contact": Vector2(3.0, 0.65), "approach": Vector2(2.3, 3.0), "apex": 0.55, "label": "D快（背溜）", "short": "D快", "quick": true},
	"right": {"name": "right", "contact": Vector2(3.4, 0.8), "approach": Vector2(4.1, 3.7), "apex": 1.1, "label": "背舉（右側）", "short": "背舉"},
	"pipe": {"name": "pipe", "contact": Vector2(-0.2, 3.5), "approach": Vector2(0.1, 6.6), "apex": 1.25, "label": "後排攻擊", "short": "後排", "back": true},
	"pipe_r": {"name": "pipe_r", "contact": Vector2(2.6, 3.5), "approach": Vector2(2.9, 6.6), "apex": 1.25, "label": "後排攻擊（右）", "short": "後排", "back": true},
}
## Set calls the player can choose (pipe covers both back-row lanes).
const CALLS := ["left", "quick_b", "quick_a", "quick_c", "quick_d", "right", "pipe"]

static func call_of(lane_name: String) -> String:
	return "pipe" if lane_name.begins_with("pipe") else lane_name

## The quick the middle is running this rally (decided when the ball is passed).
var quick_pick := "quick_a"

func _init(match_node: Node, t, d: Dictionary, r: RandomNumberGenerator) -> void:
	m = match_node
	team = t
	s = t.s
	diff = d
	rng = r

func W(lx: float, d: float) -> Vector3:
	return VB.court_to_world(s, lx, d)

func lat(p: Vector3) -> float:
	return s * p.x

func dep(p: Vector3) -> float:
	return s * p.z

func react() -> float:
	return diff["react"]

# ------------------------------------------------------------ formations ---

const BASE_LAT := [2.8, 2.6, 0.0, -2.6, -2.8, 0.0]   # by position 1..6

func serve_formation() -> void:
	var srv: Athlete = team.server()
	for a in team.players:
		var p: int = team.position_of(a)
		var lx: float = BASE_LAT[p - 1]
		if a == srv:
			a.set_target(W(clampf(lx, -3.5, 3.5), 9.9), 0.7)
		elif p in [2, 3, 4]:
			a.set_target(W(lx * 0.9, 1.1), 0.7)
		else:
			a.set_target(W(lx, 6.2), 0.7)
	mode = "serve_form"

func receive_formation() -> void:
	var receivers: Array[Athlete] = []
	var setter: Athlete = team.setter()
	for a in team.players:
		if a.role == "OH":
			receivers.append(a)
	for a in team.players:
		if a.role == "MB" and not team.is_front(a):
			receivers.append(a)
	receivers.sort_custom(func(x, y): return BASE_LAT[team.position_of(x) - 1] + team.position_of(x) * 0.01 < BASE_LAT[team.position_of(y) - 1] + team.position_of(y) * 0.01)
	var spots := [Vector2(-2.7, 6.7), Vector2(0.1, 7.3), Vector2(2.7, 6.7)]
	for i in receivers.size():
		receivers[i].set_target(W(spots[i].x, spots[i].y), 0.7)
	for a in team.players:
		if receivers.has(a):
			continue
		var p: int = team.position_of(a)
		if a == setter:
			if team.is_front(a):
				a.set_target(W(1.3, 0.9), 0.7)
			else:
				a.set_target(W(BASE_LAT[p - 1] * 0.7, 3.4), 0.7)
		elif team.is_front(a):
			a.set_target(W(BASE_LAT[p - 1] * 0.75, 1.1), 0.7)
		else:
			a.set_target(W(3.6, 8.2), 0.7)
	mode = "receive_form"

func specialist_base(a: Athlete) -> Vector2:
	if team.is_front(a):
		match a.role:
			"OH":
				return Vector2(-2.6, 0.9)
			"MB":
				return Vector2(0.0, 0.8)
			_:
				return Vector2(2.6, 0.9)
	match a.role:
		"S", "OPP":
			return Vector2(2.8, 6.9)
		"OH":
			return Vector2(0.0, 7.8)
		_:
			return Vector2(-2.8, 6.9)

func defense_base(urg := 0.95) -> void:
	for a in team.players:
		if a.plan.size() > 0:
			continue
		var b := specialist_base(a)
		a.set_target(W(b.x, b.y), urg)
	mode = "def_base"

func freeball_defense() -> void:
	for a in team.players:
		if a.plan.size() > 0:
			continue
		var b := specialist_base(a)
		var d: float = 3.2 if team.is_front(a) else 6.5
		if a == team.setter():
			a.set_target(W(SETTER_SPOT.x, 1.4), 1.0)
		else:
			a.set_target(W(b.x * 1.05, d), 1.0)
	mode = "freeball"

## Offence after our first touch: hitters open up for approach, setter to the spot.
func transition_offense(set_spot: Vector3, setter_player: Athlete) -> void:
	for a in team.players:
		if a.plan.size() > 0:
			continue
		var hp: Variant = hitter_lane(a)
		if hp != null and a != setter_player:
			var ln: Dictionary = hp
			var c: Vector2 = ln["approach"]
			a.set_target(W(c.x, c.y), 1.0)
		elif a != setter_player:
			var b := specialist_base(a)
			a.set_target(W(b.x * 0.8, 5.4), 0.9)
	mode = "offense"

## Coverage around our hitter after the set.
func coverage(hitter: Athlete, contact_w: Vector3) -> void:
	var hl := lat(contact_w)
	var hd := dep(contact_w)
	var spots := [Vector2(hl - 1.3, hd + 1.7), Vector2(hl + 1.3, hd + 1.7), Vector2(hl * 0.5, hd + 3.6), Vector2(hl * 0.2 - 1.5, hd + 5.0), Vector2(hl * 0.2 + 1.5, hd + 5.0)]
	var others: Array[Athlete] = []
	for a in team.players:
		if a != hitter and a.plan.size() == 0:
			others.append(a)
	_assign(others, spots, 0.95)
	mode = "cover"

## Defensive read once the opponent's hitter and set are known.
func read_attack(hitter: Athlete, contact_w: Vector3, t_contact: float, quick: bool) -> void:
	read_hitter = hitter
	read_point = contact_w
	var hl := lat(contact_w)
	var hd := dep(contact_w)   # negative (opponent side)
	var front: Array[Athlete] = []
	var back: Array[Athlete] = []
	for a in team.players:
		if a.plan.size() > 0 and a.plan.get("type", "") != "block":
			continue
		if team.is_front(a):
			front.append(a)
		else:
			back.append(a)
	front.sort_custom(func(x, y): return lat(x.pos) < lat(y.pos))
	# choose blockers
	blockers.clear()
	var back_attack := hd < -VB.ATTACK_LINE + 0.4
	var n_block := 2
	if quick:
		n_block = 1
	elif back_attack:
		n_block = 2 if diff["read"] > 0.6 else 1
	elif diff["read"] > 0.85 and rng.randf() < 0.35:
		n_block = 3
	var t_left: float = t_contact - m.time - react() * (1.25 - diff["read"])
	var cand := front.duplicate()
	cand.sort_custom(func(x, y): return absf(lat(x.pos) - hl) < absf(lat(y.pos) - hl))
	# middle blocker always tries if he can get there
	for a in cand:
		if blockers.size() >= n_block:
			break
		var need: float = absf(lat(a.pos) - hl) / (a.max_speed() * 0.82)
		if need < t_left + 0.15 or blockers.is_empty():
			blockers.append(a)
	var shade := -signf(hl) * 0.15 if absf(hl) > 1.0 else 0.0
	blockers.sort_custom(func(x, y): return lat(x.pos) < lat(y.pos))
	var n := blockers.size()
	for i in n:
		var off := (i - (n - 1) / 2.0) * 0.82
		var bx := clampf(hl + shade + off, -4.2, 4.2)
		var b := blockers[i]
		b.set_target(W(bx, 0.45), 1.0)
		b.block_info = {"t_contact": t_contact, "hitter": hitter, "x": bx}
	# perimeter defence
	var spots: Array[Vector2] = []
	var side_sign := signf(hl) if absf(hl) > 0.8 else (1.0 if rng.randf() < 0.5 else -1.0)
	if absf(hl) > 1.2 and not back_attack:
		spots = [Vector2(side_sign * 3.4, 6.3), Vector2(-side_sign * 2.9, 6.6), Vector2(side_sign * 0.4 * -1.0, 8.1)]
	else:
		spots = [Vector2(-2.9, 6.2), Vector2(2.9, 6.2), Vector2(0.0, 8.2)]
	var non_block: Array[Athlete] = []
	for a in front:
		if not blockers.has(a):
			non_block.append(a)
	var defenders := back.duplicate()
	for a in non_block:
		if spots.size() < defenders.size() + non_block.size():
			spots.append(Vector2(-side_sign * 2.6 if absf(hl) > 1.0 else (2.0 if lat(a.pos) > 0 else -2.0), 3.3))
	defenders.append_array(non_block)
	_assign(defenders, spots, 1.0)
	mode = "read"

func clear_blocks() -> void:
	for b in blockers:
		b.block_info = {}
	blockers.clear()
	read_hitter = null

## Greedy min-distance assignment of players to spots (team-relative).
func _assign(players: Array, spots: Array, urg: float) -> void:
	var free_spots := spots.duplicate()
	var left := players.duplicate()
	while not left.is_empty() and not free_spots.is_empty():
		var best_d := INF
		var bi := 0
		var bj := 0
		for i in left.size():
			for j in free_spots.size():
				var sp: Vector2 = free_spots[j]
				var d: float = (left[i].pos - W(sp.x, sp.y)).length()
				if d < best_d:
					best_d = d
					bi = i
					bj = j
		var spot: Vector2 = free_spots[bj]
		left[bi].set_target(W(clampf(spot.x, -4.6, 4.6), clampf(spot.y, 0.4, 9.5)), urg)
		left.remove_at(bi)
		free_spots.remove_at(bj)

# ---------------------------------------------------------------- attack ---

## Lane info for a potential hitter, or null if he cannot attack now.
func hitter_lane(a: Athlete) -> Variant:
	var front: bool = team.is_front(a)
	if a == team.setter():
		return null
	if front:
		match a.role:
			"OH":
				return LANES["left"]
			"MB":
				return LANES[quick_pick]
			_:
				return LANES["right"]
	if a.role == "OH":
		return LANES["pipe"]
	if a.role == "OPP":
		return LANES["pipe_r"]
	# the player's own athlete is always an option, even a back-row middle
	if a == m.human_player:
		return LANES["pipe"]
	return null

## Pick the middle's quick for this rally and send them to its approach.
func pre_pick(forced := "") -> void:
	if forced != "":
		quick_pick = forced
	else:
		var aggr: float = float(diff.get("aggr", 0.6))
		var r := rng.randf()
		if r < 0.55 - aggr * 0.25:
			quick_pick = "quick_a"
		elif r < 0.78 - aggr * 0.15:
			quick_pick = "quick_b"
		elif r < 0.93 - aggr * 0.08:
			quick_pick = "quick_c"
		else:
			quick_pick = "quick_d"
	for a in team.players:
		if a.role == "MB" and team.is_front(a) and a.plan.is_empty() and not a.airborne:
			var c: Vector2 = LANES[quick_pick]["approach"]
			a.set_target(W(c.x, c.y), 1.0)

## Which set calls have a hitter in this rotation.
func calls_available() -> Dictionary:
	var out := {}
	for a in team.players:
		var ln: Variant = hitter_lane(a)
		if ln == null:
			continue
		var nm: String = (ln as Dictionary)["name"]
		if nm.begins_with("quick"):
			for q in ["quick_a", "quick_b", "quick_c", "quick_d"]:
				out[q] = true
		else:
			out[call_of(nm)] = true
	return out

## Setter's options: Array of {hitter, lane, score}.
func set_options(pass_quality: float, setter_point: Vector3) -> Array:
	var out := []
	var dist_off := Vector2(lat(setter_point) - SETTER_SPOT.x, dep(setter_point) - SETTER_SPOT.y).length()
	for a in team.players:
		if a == m.last_toucher:
			continue
		var ln: Variant = hitter_lane(a)
		if ln == null:
			continue
		var lane: Dictionary = ln
		if lane.get("quick", false) and (pass_quality < 0.55 or dist_off > 1.6):
			continue
		if lane.get("back", false) and (pass_quality < 0.45 or dist_off > 2.2):
			continue
		# can the hitter actually get to the approach in time? (quicks leave almost no time)
		if a.airborne or a.stun > 0.3:
			continue
		var appr: Vector2 = lane["approach"]
		var need: float = a.time_to_reach(W(appr.x, appr.y))
		if need > (0.6 if lane.get("quick", false) else 1.5):
			continue
		var sc: float = a.data.n("atk") * 1.0 + rng.randf() * 0.5
		if lane["name"] == "left":
			sc += 0.25
		if lane.get("quick", false):
			sc += 0.1 + (0.3 if a.data.has_skill("quick") else 0.0)
		if lane["name"] == "right":
			sc += 0.1
		# opposition block matchup
		var opp_block: float = m.block_strength_vs(team.idx, lane)
		sc -= opp_block * 0.35
		# avoid being too predictable
		var reps := last_sets.count(lane["name"])
		sc -= reps * 0.12
		out.append({"hitter": a, "lane": lane, "score": sc})
	out.sort_custom(func(x, y): return x["score"] > y["score"])
	return out

func remember_set(lane_name: String) -> void:
	last_sets.append(lane_name)
	if last_sets.size() > 4:
		last_sets.pop_front()

## Pick an attack target on the opponent court (returns world point) and type.
func choose_attack(hitter: Athlete, contact: Vector3, height_fac: float) -> Dictionary:
	var opp = m.teams[1 - team.idx]
	var acc: float = hitter.data.n("atk") * 0.6 + 0.35 + (0.12 if hitter.data.has_skill("hawk_eye") else 0.0)
	var margin := 0.35 + (1.0 - acc) * 0.9
	var best := Vector3.ZERO
	var best_sc := -INF
	var hl := lat(contact)
	for i in 9:
		for j in 6:
			var tl: float = -4.5 + margin + (9.0 - 2.0 * margin) * i / 8.0
			var td: float = 1.6 + (7.4 - margin - 1.6) * j / 5.0
			var w := W(tl, -td)   # opponent half
			var sc := 0.0
			# distance to the nearest defender (where they'll be)
			var nearest := INF
			for a in opp.players:
				var dd: float = Vector2(a.target.x - w.x, a.target.z - w.z).length() * 0.6 + Vector2(a.pos.x - w.x, a.pos.z - w.z).length() * 0.4
				nearest = minf(nearest, dd)
			sc += minf(nearest, 3.5) * 1.0
			# block shadow: blockers' lateral positions
			var line_x := lerpf(contact.x, w.x, absf(contact.z) / maxf(absf(contact.z) + absf(w.z), 0.1))
			for b in opp.players:
				if b.block_info.size() > 0:
					var bd := absf(b.target.x - line_x)
					if bd < 0.75:
						sc -= (0.75 - bd) * 2.2 * b.data.n("blk")
			# deep shots are harder to dig, cross court gives more room
			sc += td * 0.08
			sc += absf(tl - (-hl)) * 0.05
			sc += rng.randf() * (1.4 - diff["read"])
			if sc > best_sc:
				best_sc = sc
				best = w
	var kind := "spike"
	var r := rng.randf()
	var n_blk := 0
	for b in opp.players:
		if b.block_info.size() > 0:
			n_blk += 1
	if height_fac < 0.25:
		kind = "roll"
	elif n_blk >= 2 and r < 0.10 * diff["aggr"] + 0.04:
		kind = "tip"
	elif r < 0.05:
		kind = "roll"
	if kind == "tip":
		var open_l := -2.5 if rng.randf() < 0.5 else 2.5
		best = W(open_l, -rng.randf_range(1.2, 2.6))
	return {"target": best, "kind": kind}

# ---------------------------------------------------------------- serving ---

func choose_serve(server: Athlete) -> Dictionary:
	var srv: float = server.data.n("srv")
	var jump_p: float = clampf((srv - 0.45) * 1.6 * diff["aggr"], 0.0, 0.85)
	if server.data.has_skill("jump_serve"):
		jump_p = maxf(jump_p, 0.75)
	if server.data.has_skill("float_master"):
		jump_p *= 0.3
	var kind := "jump" if rng.randf() < jump_p else "float"
	var margin := 0.5 + (1.0 - srv) * 1.1
	# aim at seams and weak passers
	var opp = m.teams[1 - team.idx]
	var best := Vector3.ZERO
	var best_sc := -INF
	for i in 7:
		for j in 5:
			var tl: float = -4.5 + margin + (9.0 - 2.0 * margin) * i / 6.0
			var td: float = 3.0 + (9.0 - margin - 3.0) * j / 4.0
			var w := W(tl, -td)
			var near := INF
			var weak := 0.0
			for a in opp.players:
				var dd: float = Vector2(a.target.x - w.x, a.target.z - w.z).length()
				if dd < near:
					near = dd
					weak = 1.0 - a.data.n("rcv")
			var sc: float = minf(near, 2.5) + weak * 1.2 + rng.randf() * 1.2 + td * 0.1
			if sc > best_sc:
				best_sc = sc
				best = w
	return {"kind": kind, "target": best}

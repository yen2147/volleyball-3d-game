class_name VB
extends RefCounted
## Shared constants and ball-flight physics.
## World axes: X = across the court (sidelines at ±4.5), Z = along the court
## (net at z = 0, end lines at ±9), Y = up. The home team plays on z > 0.

const BALL_R := 0.105
const GRAVITY := 9.81
const DRAG_K := 0.026        # quadratic drag (1/m); real ball ≈ 0.036
const MAGNUS_K := 0.0055     # spin × velocity coefficient
const SIM_DT := 1.0 / 120.0  # ball sub-step

const NET_H := 2.43
const NET_BOTTOM := 1.43
const NET_HALF_W := 5.0
const COURT_HALF_W := 4.5
const COURT_HALF_L := 9.0
const ATTACK_LINE := 3.0
const ANTENNA_X := 4.55
const ANTENNA_TOP := 3.23
const FREE_ZONE_W := 8.0
const FREE_ZONE_L := 15.0

enum Touch { SERVE, PASS, SET, ATTACK, BLOCK, DIG, FREE, DEFLECT }

## Convert team-relative court coords (lx: right positive when facing the net,
## d: distance from the net) into world space for a team on side s (+1 / -1).
static func court_to_world(s: int, lx: float, d: float, y := 0.0) -> Vector3:
	return Vector3(s * lx, y, s * d)

static func world_to_court(s: int, p: Vector3) -> Vector2:
	return Vector2(s * p.x, s * p.z)

static func side_of(p: Vector3) -> int:
	return 1 if p.z >= 0.0 else -1

static func in_court(p: Vector3, margin := 0.0) -> bool:
	return absf(p.x) <= COURT_HALF_W + BALL_R + margin and absf(p.z) <= COURT_HALF_L + BALL_R + margin

## Acceleration acting on the ball.
static func accel(v: Vector3, spin: Vector3, wob: Vector4, t: float) -> Vector3:
	var a := Vector3(0.0, -GRAVITY, 0.0)
	var sp := v.length()
	a -= v * (DRAG_K * sp)
	a += spin.cross(v) * MAGNUS_K
	if wob.x > 0.0:
		# Float ("knuckle") serve: unstable side force that grows with speed.
		var k := wob.x * clampf(sp / 16.0, 0.0, 1.4)
		a.x += sin(t * wob.y + wob.z) * k
		a.y += sin(t * wob.y * 0.7 + wob.w) * k * 0.45
	return a

## Simulate a free flight (no collisions) and return samples every `step` s.
## Each sample is Vector4(x, y, z, t). Stops when y < stop_y while descending.
static func simulate(p: Vector3, v: Vector3, spin: Vector3, wob: Vector4, t0: float, stop_y := BALL_R, max_t := 6.0, sample_every := 2) -> PackedVector4Array:
	var out := PackedVector4Array()
	var t := t0
	var i := 0
	out.append(Vector4(p.x, p.y, p.z, t))
	while t - t0 < max_t:
		var a := accel(v, spin, wob, t)
		v += a * SIM_DT
		p += v * SIM_DT
		t += SIM_DT
		i += 1
		if i % sample_every == 0:
			out.append(Vector4(p.x, p.y, p.z, t))
		if p.y <= stop_y and v.y < 0.0:
			out.append(Vector4(p.x, p.y, p.z, t))
			break
	return out

## Landing point (Vector3, y ignored) and flight time to reach height y_end on the way down.
static func land_info(p: Vector3, v: Vector3, spin: Vector3, y_end := BALL_R) -> Vector4:
	var t := 0.0
	var wob := Vector4.ZERO
	while t < 8.0:
		var a := accel(v, spin, wob, t)
		v += a * SIM_DT
		p += v * SIM_DT
		t += SIM_DT
		if p.y <= y_end and v.y < 0.0:
			break
	return Vector4(p.x, p.y, p.z, t)

## Height of the trajectory where it crosses the net plane (z = 0). Returns -1 if it never crosses.
static func net_cross_height(p: Vector3, v: Vector3, spin: Vector3) -> Vector2:
	var t := 0.0
	var wob := Vector4.ZERO
	var sgn := signf(p.z)
	while t < 6.0:
		var a := accel(v, spin, wob, t)
		v += a * SIM_DT
		var np := p + v * SIM_DT
		if signf(np.z) != sgn and sgn != 0.0:
			var f := absf(p.z) / maxf(absf(np.z - p.z), 1e-6)
			var hit := p.lerp(np, f)
			return Vector2(hit.y, hit.x)
		p = np
		t += SIM_DT
		if p.y < 0.0:
			break
	return Vector2(-1.0, 0.0)

## Launch velocity that reaches `target` (descending through target.y) with the
## apex at absolute height `apex_y`. Drag is compensated iteratively.
static func solve_apex(p0: Vector3, target: Vector3, apex_y: float, spin := Vector3.ZERO) -> Vector3:
	apex_y = maxf(apex_y, maxf(p0.y, target.y) + 0.25)
	var up_h := apex_y - p0.y
	var down_h := apex_y - target.y
	var vy := sqrt(2.0 * GRAVITY * up_h)
	var t_flight := vy / GRAVITY + sqrt(2.0 * down_h / GRAVITY)
	var flat := Vector3(target.x - p0.x, 0.0, target.z - p0.z)
	var vh := flat / t_flight
	var v := Vector3(vh.x, vy, vh.z)
	var aim := target
	for _i in 6:
		var li := land_info(p0, v, spin, target.y)
		var err := Vector3(target.x - li.x, 0.0, target.z - li.z)
		if err.length() < 0.03:
			break
		aim += err
		var fl := Vector3(aim.x - p0.x, 0.0, aim.z - p0.z)
		# keep the vertical component, rescale horizontal by actual flight time
		v = Vector3(fl.x / li.w, v.y, fl.z / li.w)
		# drag also eats vertical speed; nudge vy toward desired apex
		var ap := apex_of(p0, v, spin)
		v.y += (apex_y - ap) * 0.9
	return v

static func apex_of(p: Vector3, v: Vector3, spin: Vector3) -> float:
	var t := 0.0
	var top := p.y
	while t < 5.0 and v.y > 0.0:
		var a := accel(v, spin, Vector4.ZERO, t)
		v += a * SIM_DT
		p += v * SIM_DT
		t += SIM_DT
		top = maxf(top, p.y)
	return top

## Launch velocity with a given speed that lands on `target` (y = BALL_R).
## Picks the flattest pitch that still clears `min_net_y` when crossing z = 0
## (pass min_net_y < 0 to ignore the net). Returns Vector3.ZERO if impossible.
static func solve_speed(p0: Vector3, target: Vector3, speed: float, spin_amount: float, min_net_y: float) -> Vector3:
	var flat := Vector3(target.x - p0.x, 0.0, target.z - p0.z)
	var dist := flat.length()
	if dist < 0.1:
		return Vector3.ZERO
	var dir := flat / dist
	var spin := Vector3.UP.cross(dir) * spin_amount
	# range as a function of pitch is increasing on [-80°, ~40°]
	var lo := deg_to_rad(-75.0)
	var hi := deg_to_rad(42.0)
	var range_hi := _range_for(p0, dir, speed, hi, spin)
	if range_hi < dist:
		return Vector3.ZERO
	for _i in 22:
		var mid := (lo + hi) * 0.5
		if _range_for(p0, dir, speed, mid, spin) < dist:
			lo = mid
		else:
			hi = mid
	var pitch := hi
	var v := (dir * cos(pitch) + Vector3.UP * sin(pitch)) * speed
	if min_net_y > 0.0 and signf(p0.z) != signf(target.z):
		var nc := net_cross_height(p0, v, spin)
		if nc.x >= 0.0 and nc.x < min_net_y:
			return Vector3.ZERO
	return v

static func _range_for(p0: Vector3, dir: Vector3, speed: float, pitch: float, spin: Vector3) -> float:
	var v := (dir * cos(pitch) + Vector3.UP * sin(pitch)) * speed
	var li := land_info(p0, v, spin, BALL_R)
	return Vector2(li.x - p0.x, li.z - p0.z).length()

static func topspin_for(v: Vector3, amount: float) -> Vector3:
	var h := Vector3(v.x, 0.0, v.z)
	if h.length() < 0.01:
		return Vector3.ZERO
	return Vector3.UP.cross(h.normalized()) * amount

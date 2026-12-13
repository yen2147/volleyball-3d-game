class_name CameraRig
extends Camera3D
## Broadcast-style camera behind the home end line that follows the play.

var match_ref: Match
var mode := 0
var trauma := 0.0
var _look := Vector3(0, 0.8, -1.5)
var _pos := Vector3(0, 7.0, 17.5)
var _shake_t := 0.0
var orbit := false
var orbit_t := 0.0

func _ready() -> void:
	current = true
	fov = 50.0
	near = 0.1
	far = 120.0

func shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func _process(delta: float) -> void:
	if orbit:
		orbit_t += delta * 0.08
		var r := 19.0
		position = Vector3(sin(orbit_t) * r, 6.5 + sin(orbit_t * 0.7) * 1.2, cos(orbit_t) * r)
		look_at(Vector3(0, 1.2, 0))
		return
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var far_k := clampf(1.78 / aspect, 0.85, 1.5)
	var ball := Vector3.ZERO
	if match_ref and match_ref.ball:
		ball = match_ref.ball.pos
	var bx := clampf(ball.x, -6.0, 6.0)
	var bz := clampf(ball.z, -10.0, 12.0)
	var target_pos: Vector3
	var target_look: Vector3
	if mode == 0:
		fov = 50.0 if aspect > 1.9 else 48.0
		target_pos = Vector3(bx * 0.3, 6.4 + (far_k - 1.0) * 3.0, 15.2 + (far_k - 1.0) * 6.0 + bz * 0.1)
		target_look = Vector3(bx * 0.45, 0.4, -2.6 + bz * 0.22)
		if bz > 8.5 and match_ref and match_ref.phase in ["pre_serve", "toss"]:
			# our server stands behind the end line: keep them in frame
			target_look.z += 1.6
			target_pos.y += 0.8
	else:
		fov = 56.0
		target_pos = Vector3(bx * 0.45, 4.6 + (far_k - 1.0) * 2.0, 13.8 + (far_k - 1.0) * 5.0 + bz * 0.18)
		target_look = Vector3(bx * 0.55, 1.3, -2.5 + bz * 0.3)
	var k := clampf(delta * 2.6, 0.0, 1.0)
	_pos = _pos.lerp(target_pos, k)
	_look = _look.lerp(target_look, k)
	position = _pos
	look_at(_look)
	if trauma > 0.0:
		_shake_t += delta * 40.0
		var s := trauma * trauma * 0.12
		position += Vector3(sin(_shake_t * 1.3), cos(_shake_t * 1.7), 0) * s
		trauma = maxf(0.0, trauma - delta * 1.8)

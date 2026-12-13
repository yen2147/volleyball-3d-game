class_name MenuBackdrop
extends Node3D
## Slowly orbiting view of an arena with athletes warming up, behind menus.

var cam: CameraRig
var arena: Arena
var players: Array[Athlete] = []
var t := 0.0
var ball: Ball

func _ready() -> void:
	arena = Arena.new()
	add_child(arena)
	var tier := clampi(Save.highest_tier_unlocked(), 1, 3)
	arena.build(DB.ARENAS[tier - 1], int(Save.setting("quality")))
	arena.set_score(0, 0, "SPIKE RISE")
	cam = CameraRig.new()
	cam.orbit = true
	cam.orbit_t = 0.6
	add_child(cam)
	var team := Save.my_team
	var spots := [Vector3(-2.5, 0, 2.0), Vector3(0.5, 0, 4.5), Vector3(2.6, 0, 1.2), Vector3(-1.2, 0, 6.5), Vector3(2.0, 0, 7.0), Vector3(-3.3, 0, 5.0)]
	var starters := team.starters()
	for i in 6:
		var a := Athlete.new()
		a.setup(starters[i], 0, 1, team.color1, team.color2, true)
		add_child(a)
		a.teleport(spots[i])
		a.yaw = randf() * TAU
		players.append(a)
	ball = Ball.new()
	add_child(ball)
	ball.place(Vector3(0, 1.0, 3.0))

func _process(delta: float) -> void:
	t += delta
	# simple warm-up: two players pass a ball back and forth
	var a := players[0]
	var b := players[1]
	var period := 1.6
	var ph := fmod(t, period * 2.0)
	var from := a if ph < period else b
	var to := b if ph < period else a
	var k := fmod(ph, period) / period
	var p0 := from.pos + Vector3(0, 0.9, 0)
	var p1 := to.pos + Vector3(0, 0.9, 0)
	ball.pos = p0.lerp(p1, k) + Vector3(0, sin(k * PI) * 4.0, 0)
	if k < 0.12 and from.action == "":
		from.start_action("pass", 0.4)
	for p in players:
		p.face_point = ball.pos
		p.physics_step(delta, t)
	for i in range(2, 6):
		var pl := players[i]
		if randf() < delta * 0.25 and not pl.airborne:
			pl.jump(0.6)
			pl.start_action("block" if randf() < 0.5 else "spike", 1.0)

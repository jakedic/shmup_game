# flower2_squad.gd
#
# A squad of flower enemy 2s (enemies/enemy_flower_2.gd) - spawn it with
# SquadWaveLevel.spawn_flower_2_squad_wave(). Choreography:
#
#   1. ENTER   - the flowers come in packed into a small triangle (one on top,
#                two below, `spacing` px apart - nearly touching), moving
#                together along entry_dir at entry_speed (straight down from
#                the top by default, or in from a side).
#   2. GATHER  - once the triangle's center has come gather_distance px from
#                where it started, they all slide in on each other until they
#                overlap (GATHER_TIME).
#   3. HOLD    - a short beat in a pile (HOLD_TIME).
#   4. SCATTER - they fly out of the pile in different directions: with 3
#                left, one straight at the player and the other two
#                perpendicular to that, one each way; with 2, both
#                perpendicular, one each way; with 1, straight at the player.
#                The side ones only fly SIDE_SCATTER_MULT (half) as far.
#                Each one then drifts toward the player like a single flower
#                enemy 2 (and bursts into roots when it gets close). The squad
#                is done at that point and removes itself.
#
# Killed flowers just drop out; if they're all killed, the squad goes away.
extends Node
class_name Flower2Squad

const GATHER_TIME := 0.4   # seconds to slide together into one pile
const HOLD_TIME := 0.5     # seconds in the pile before they scatter
const SIDE_SCATTER_MULT := 0.5   # the two that fly out to the sides go this much as far as the one that goes at the player

enum Phase { ENTER, GATHER, HOLD }

var members: Array = []          # the flower 2s, in triangle order (top, bottom left, bottom right)
var offsets: Array[Vector2] = [] # each one's spot in the triangle, from the center
var center: Vector2              # the triangle's center (set to its start point)
var entry_dir: Vector2 = Vector2.DOWN
var entry_speed: float = 35.0
var gather_distance: float = 112.0

var _start: Vector2
var _started := false

var _phase: int = Phase.ENTER
var _t := 0.0
var _from: Array[Vector2] = []   # where each one was when GATHER started


func _process(delta: float) -> void:
	var alive := _alive_members()
	if alive.is_empty():
		queue_free()
		return
	if not _started:
		_start = center
		_started = true
	_t += delta
	match _phase:
		Phase.ENTER:
			center += entry_dir.normalized() * entry_speed * delta
			for i in members.size():
				if _is_alive(members[i]):
					members[i].position = center + offsets[i]
			if center.distance_to(_start) >= gather_distance:
				_from.clear()
				for i in members.size():
					_from.append(center + offsets[i])
				_phase = Phase.GATHER
				_t = 0.0
		Phase.GATHER:
			var k := smoothstep(0.0, 1.0, clampf(_t / GATHER_TIME, 0.0, 1.0))
			for i in members.size():
				if _is_alive(members[i]):
					members[i].position = _from[i].lerp(center, k)
			if _t >= GATHER_TIME:
				_phase = Phase.HOLD
				_t = 0.0
		Phase.HOLD:
			for f in alive:
				f.position = center
			if _t >= HOLD_TIME:
				_scatter(alive)
				queue_free()


func _scatter(alive: Array) -> void:
	var to_player := Vector2.DOWN
	var target = alive[0]._player_center()
	if target != null and (target - center).length() > 0.5:
		to_player = (target - center).normalized()
	var perp := Vector2(-to_player.y, to_player.x)
	var dirs: Array = []
	var dists: Array = []   # how far each flies out (the side ones only half as far)
	match alive.size():
		1:
			dirs = [to_player]
			dists = [1.0]
		2:
			dirs = [-perp, perp]
			dists = [SIDE_SCATTER_MULT, SIDE_SCATTER_MULT]
		_:
			dirs = [to_player, -perp, perp]
			dists = [1.0, SIDE_SCATTER_MULT, SIDE_SCATTER_MULT]
	for i in alive.size():
		var k := mini(i, dirs.size() - 1)
		alive[i].scatter(dirs[k], dists[k])


func _alive_members() -> Array:
	return members.filter(func(f): return _is_alive(f))


func _is_alive(f) -> bool:
	return is_instance_valid(f) and f.is_alive

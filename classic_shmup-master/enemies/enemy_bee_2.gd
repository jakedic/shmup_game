# enemy_bee_2.gd
#
# Bee enemy number 2: the normal bee's art recolored (yellow eyes, all-brown
# body, red antennae - enemies/anim/bee2_sheet.png via bee2_frames.tres) with
# its own "sniper" behavior. It keeps to the back (top) of the screen:
#
#   1. ENTER  - glides in from above the top edge to a spot in the back zone.
#   2. MOVE   - MOVES_PER_CYCLE (3) straight-line moves to new spots in the
#               back zone, each heading a clearly different direction from the
#               one before.
#   3. PAUSE  - holds still for PAUSE_TIME.
#   4. CHARGE - goes invincible (flashes) and a red reticle locks onto the
#               player, following them for CHARGE_TIME.
#   5. LOCK   - the reticle stops where the player was and blinks for
#               LOCK_TIME, so the player has a moment to move out of the way.
#   6. ATTACK - attacks 1 and 2: fires a fast stinger (enemy_bullets/
#               bee2_stinger.tscn) at the reticle, then goes back to step 2.
#               Attack 3 (ATTACKS): instead of firing, it dashes straight at
#               the reticle and keeps going off screen, where it's removed.
#
# BANDS: zone_top / zone_bottom (set before begin()) move the back zone up or
# down, so a bee 2 can work the middle or bottom of the screen instead.
#
# SQUADS (SquadWaveLevel.spawn_bee_2_squad_wave()): one leader runs the
# pattern above; the others are followers (State.FOLLOW):
#   - While the leader moves, the followers trail behind it in a line
#     (FOLLOW_GAP apart) and are invincible.
#   - Every time it stops - between moves too (it holds for SQUAD_STOP_TIME)
#     - they close in until they all overlap it, and they're hittable while
#     it's stopped. When it moves off again they peel out of the pile back
#     into the line. They charge (invincible) along with it.
#   - Volleys: the leader fires at its reticle, then each follower fires at
#     the same spot, VOLLEY_GAP apart - one stinger per bee, so 3 bees = 3
#     shots, 2 bees = 2.
#   - The last attack: they all dash through the reticle in a line, each one
#     DASH_GAP after the one ahead of it.
#   - If the leader dies, the next bee in line takes over (keeping its place
#     in the pattern) and the rest stay protected behind it.
#
# It moves itself (no BeeSquad / BeeSolo). Spawn it with
# SquadWaveLevel.spawn_bee_2_wave() (levels/squad_wave_level.gd), or
# instantiate enemies/enemy_bee_2.tscn, add it to the level and call
# begin(from_position).
#
# Everything runs off frame time in custom_process(), so pausing the game,
# the absorb freeze and Sticky (move_speed_mult) all apply to it.
#
# Absorbing one still gives the yellow transformation (get_enemy_type() comes
# from BeeEnemy) - override it here if bee 2 should give something else.
extends BeeEnemy
class_name BeeEnemy2

# ===== BACK ZONE =====
# Where it moves around, as fractions of the screen (0-1). Top = the back.
const ZONE_TOP := 0.08
const ZONE_BOTTOM := 0.32
const ZONE_LEFT := 0.12
const ZONE_RIGHT := 0.88

# ===== MOVING =====
const MOVES_PER_CYCLE := 3        # straight-line moves before each attack
const MOVE_SPEED := 85.0          # px/s
const MOVE_MIN_DISTANCE := 40.0   # each move covers at least this much
const MOVE_MIN_TURN_DEG := 50.0   # each move's direction differs from the last by at least this
const ENTER_SPEED := 70.0         # px/s gliding in from above the screen
const TURN_SPEED := 10.0          # how quickly the body turns to face where it's going

# ===== ATTACKING =====
const ATTACKS := 3                # the last one is the dash, the rest are stingers
const PAUSE_TIME := 0.5           # still, after the last move, before charging
const CHARGE_TIME := 1.2          # invincible, reticle following the player
# The reticle aims at the middle of the ship's body (its hitbox center), plus
# this nudge (px; negative y = higher up).
const RETICLE_AIM_OFFSET := Vector2(0, 0)
const LOCK_TIME := 0.2            # reticle stopped - time to dodge
const INVINCIBLE_DURING_LOCK := true   # stay invincible until the attack goes off
const STINGER_SCENE := preload("res://enemy_bullets/bee2_stinger.tscn")
const STINGER_SPEED := 500.0      # px/s - same as the yellow form's charged stinger
const STINGER_DAMAGE := 4         # same as the normal bee's shot
const DASH_SPEED := 300.0         # px/s
const OFFSCREEN_MARGIN := 24.0    # how far past the edge the dash goes before it's removed

# ===== SQUAD =====
const FOLLOW_GAP := 14.0          # px between bees in the line while moving
const CATCH_UP_SPEED := 120.0     # px/s followers close in on the leader once it stops
const SQUAD_STOP_TIME := 0.4      # a squad leader holds this long between moves so the line can pile up on it
const VOLLEY_GAP := 0.15          # seconds between each bee's stinger in a volley
const DASH_GAP := 0.15            # seconds between each bee starting its dash
const TRAIL_MAX_POINTS := 300     # how much of the leader's path is remembered

const Bee2Reticle := preload("res://enemies/bee2_reticle.gd")

enum State { IDLE, ENTER, MOVE, PAUSE, CHARGE, LOCK, DASH, FOLLOW, DASH_WAIT, HOLD }

# The back zone's top/bottom for this bee (fractions of the screen). Set
# before begin() to put it in another band.
var zone_top: float = ZONE_TOP
var zone_bottom: float = ZONE_BOTTOM

# Squad links (see SQUADS above). A solo bee 2 has neither.
var squad_leader: BeeEnemy2 = null   # followers: the bee they follow
var squad_followers: Array = []      # leader: its followers, in line order
var _trail: Array[Vector2] = []      # leader: where it's been, newest last
var _shot_timer: float = -1.0        # follower: counting down to its volley shot
var _shot_target: Vector2
var _dash_timer: float = -1.0        # follower: counting down to its dash
var _left_squad := false

var _state: int = State.IDLE
var _timer: float = 0.0
var _moves_done: int = 0
var _attacks_done: int = 0
var _move_from: Vector2
var _move_to: Vector2
var _move_t: float = 0.0
var _move_time: float = 0.0
var _last_dir: Vector2 = Vector2.ZERO
var _dash_dir: Vector2 = Vector2.DOWN
var _reticle = null   # bee2_reticle.gd (untyped so lock() resolves)


func _ready():
	super()   # BeeEnemy's setup (health, groups, ...)
	# None of the normal bee's timers / dives / formation-following - this
	# script drives everything itself.
	can_shoot = false
	can_dive = false
	follow_anchor_enabled = false
	# Keeps base_enemy._process() from adding fall speed or "respawning" it
	# when it goes off the bottom during the dash - custom_process() still runs.
	squad_controlled = true
	tree_exiting.connect(_remove_reticle)
	tree_exiting.connect(_leave_squad)


## Start the pattern: appears at `from` (just above the top edge) and glides
## into the back zone.
func begin(from: Vector2) -> void:
	position = from
	rotation = 0.0
	_stop_idle_rock()
	_moves_done = 0
	_attacks_done = 0
	_start_move(_random_zone_point(), ENTER_SPEED)
	_state = State.ENTER


## Squad follower: start trailing `leader` from `from` (the same spot it
## comes in from).
func begin_follow(leader: BeeEnemy2, from: Vector2) -> void:
	position = from
	rotation = 0.0
	_stop_idle_rock()
	squad_leader = leader
	zone_top = leader.zone_top
	zone_bottom = leader.zone_bottom
	_state = State.FOLLOW
	set_invincible(true)


func custom_process(delta: float):
	if not is_alive:
		return
	if _shot_timer >= 0.0:
		_shot_timer -= delta
		if _shot_timer < 0.0:
			_fire_stinger(_shot_target)
	match _state:
		State.ENTER, State.MOVE:
			_process_move(delta)
		State.PAUSE:
			_timer -= delta
			if _timer <= 0.0:
				_start_charge()
		State.HOLD:   # squad leader between moves - the line piles up on it
			_timer -= delta
			if _timer <= 0.0:
				_state = State.MOVE
				_start_move(_next_move_target(), MOVE_SPEED)
		State.CHARGE:
			_aim_reticle_at_player()
			_face(_reticle_pos() - position, delta)
			_timer -= delta
			if _timer <= 0.0:
				_start_lock()
		State.LOCK:
			_face(_reticle_pos() - position, delta)
			_timer -= delta
			if _timer <= 0.0:
				_attack()
		State.DASH:
			_process_dash(delta)
		State.FOLLOW:
			_process_follow(delta)
		State.DASH_WAIT:
			_dash_timer -= delta
			if _dash_timer <= 0.0:
				set_invincible(false)
				_state = State.DASH
	if not squad_followers.is_empty():
		_record_trail()


# ----- Moving -----

func _start_move(target: Vector2, speed: float) -> void:
	_move_from = position
	_move_to = target
	_move_t = 0.0
	_move_time = maxf(position.distance_to(target) / speed, 0.05)
	_last_dir = (target - position).normalized()
	# Squad leader: forget the old path, so the followers (piled up on it)
	# stay put and peel off one by one as it pulls away.
	if not squad_followers.is_empty():
		_trail.clear()
		_trail.append(position)


func _process_move(delta: float) -> void:
	_move_t = minf(_move_t + delta / _move_time, 1.0)
	# Straight line, eased at both ends so it starts and stops smoothly.
	position = _move_from.lerp(_move_to, smoothstep(0.0, 1.0, _move_t))
	_face(_move_to - _move_from, delta)
	if _move_t < 1.0:
		return
	if _state == State.MOVE:
		_moves_done += 1
	if _state == State.MOVE and _moves_done >= MOVES_PER_CYCLE:
		_state = State.PAUSE
		_timer = PAUSE_TIME
	elif not squad_followers.is_empty():
		# Squad leader: stop for a moment so the line can pile up on it.
		_state = State.HOLD
		_timer = SQUAD_STOP_TIME
	else:
		_state = State.MOVE
		_start_move(_next_move_target(), MOVE_SPEED)


## A spot in the back zone at least MOVE_MIN_DISTANCE away, heading a
## different way from the last move.
func _next_move_target() -> Vector2:
	var best := _random_zone_point()
	for i in 30:
		var p := _random_zone_point()
		var d := p - position
		if d.length() < MOVE_MIN_DISTANCE:
			continue
		if _last_dir != Vector2.ZERO and absf(rad_to_deg(_last_dir.angle_to(d))) < MOVE_MIN_TURN_DEG:
			continue
		return p
	return best


func _random_zone_point() -> Vector2:
	var size: Vector2 = get_viewport_rect().size
	return Vector2(randf_range(ZONE_LEFT, ZONE_RIGHT) * size.x, randf_range(zone_top, zone_bottom) * size.y)


## Turn the body toward `dir`. The art faces down at rotation 0.
func _face(dir: Vector2, delta: float) -> void:
	if dir.length() < 0.01:
		return
	var want := dir.angle() - Vector2.DOWN.angle()
	rotation = lerp_angle(rotation, want, 1.0 - exp(-TURN_SPEED * delta))


# ----- Charging + aiming -----

func _start_charge() -> void:
	_state = State.CHARGE
	_timer = CHARGE_TIME
	set_invincible(true)
	_remove_reticle()
	_reticle = Bee2Reticle.new()
	_level_root().add_child(_reticle)
	_aim_reticle_at_player()


func _start_lock() -> void:
	_state = State.LOCK
	_timer = LOCK_TIME
	if is_instance_valid(_reticle):
		_reticle.lock()
	if not INVINCIBLE_DURING_LOCK:
		set_invincible(false)


func _aim_reticle_at_player() -> void:
	if not is_instance_valid(_reticle):
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		# The ship's origin sits below the middle of its body - its hitbox
		# (CollisionShape2D) is centered on the body, so aim there.
		var body := player.get_node_or_null("CollisionShape2D") as Node2D
		var center: Vector2 = body.global_position if body else player.global_position
		_reticle.global_position = center + RETICLE_AIM_OFFSET
	else:
		_reticle.global_position = global_position + Vector2.DOWN * 120.0


func _reticle_pos() -> Vector2:
	if is_instance_valid(_reticle):
		return _reticle.global_position
	return global_position + Vector2.DOWN * 100.0


# ----- Attacking -----

func _attack() -> void:
	_attacks_done += 1
	set_invincible(false)
	var target := _reticle_pos()
	if _attacks_done >= ATTACKS:
		# Last attack: dash through the reticle and off the screen.
		_dash_dir = (target - global_position).normalized()
		if _dash_dir == Vector2.ZERO:
			_dash_dir = Vector2.DOWN
		_state = State.DASH
		_squad_dash()
		return
	_fire_stinger(target)
	_squad_volley(target)
	_remove_reticle()
	# Back to moving around for the next attack.
	_moves_done = 0
	_state = State.MOVE
	_start_move(_next_move_target(), MOVE_SPEED)


func _fire_stinger(target: Vector2) -> void:
	var dir := (target - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	var s = STINGER_SCENE.instantiate()
	PollinatedStatus.tag_shot(s, self)
	GameShell.game_root().add_child(s)
	s.start(global_position + dir * 8.0, dir)
	s.set_speed(STINGER_SPEED)
	s.set_damage(STINGER_DAMAGE)
	enemy_shot.emit(s)


func _process_dash(delta: float) -> void:
	position += _dash_dir * DASH_SPEED * delta
	_face(_dash_dir, delta * 4.0)
	# The reticle goes once the bee has passed through it.
	if is_instance_valid(_reticle) and (_reticle.global_position - global_position).dot(_dash_dir) < 0.0:
		_remove_reticle()
	var size: Vector2 = get_viewport_rect().size
	if position.x < -OFFSCREEN_MARGIN or position.x > size.x + OFFSCREEN_MARGIN \
			or position.y < -OFFSCREEN_MARGIN or position.y > size.y + OFFSCREEN_MARGIN:
		_remove_reticle()
		queue_free()   # flew off - not a kill, so no score


# ----- Squad -----

## Leader: each follower fires one stinger at the same spot, one after
## another.
func _squad_volley(target: Vector2) -> void:
	var i := 0
	for b in squad_followers:
		if is_instance_valid(b) and b.is_alive:
			i += 1
			b._shot_target = target
			b._shot_timer = i * VOLLEY_GAP


## Leader: the followers dash the same way in a line behind it. They're on
## their own from here (nothing to hand over if the leader dies mid-dash).
func _squad_dash() -> void:
	var i := 0
	for b in squad_followers:
		if is_instance_valid(b) and b.is_alive:
			i += 1
			b.squad_leader = null
			b._dash_dir = _dash_dir
			b._dash_timer = i * DASH_GAP
			b._state = State.DASH_WAIT
	squad_followers.clear()


## Leader: remember where it's been, so followers can trail along its path.
func _record_trail() -> void:
	if _trail.is_empty() or position.distance_to(_trail.back()) > 1.0:
		_trail.append(position)
		if _trail.size() > TRAIL_MAX_POINTS:
			_trail.pop_front()


## Leader: the point `dist` px back along its path.
func trail_point(dist: float) -> Vector2:
	var p := position
	var left := dist
	for i in range(_trail.size() - 1, -1, -1):
		var q: Vector2 = _trail[i]
		var seg := p.distance_to(q)
		if seg >= left:
			return p.move_toward(q, left)
		left -= seg
		p = q
	return p


func _leader_is_moving() -> bool:
	return _state == State.ENTER or _state == State.MOVE


## Follower: trail the leader in a line while it moves (invincible); once it
## stops, close in on top of it. Hittable during the pause, invincible again
## while it charges.
func _process_follow(delta: float) -> void:
	var leader := squad_leader
	if not is_instance_valid(leader) or not leader.is_alive:
		return
	if leader._leader_is_moving():
		set_invincible(true)
		var place := leader.squad_followers.find(self) + 1
		var target := leader.trail_point(place * FOLLOW_GAP)
		_face(target - position, delta)
		position = target
	else:
		set_invincible(leader._state == State.CHARGE or leader._state == State.LOCK)
		position = position.move_toward(leader.position, CATCH_UP_SPEED * delta)
		if leader._state == State.CHARGE or leader._state == State.LOCK:
			_face(leader._reticle_pos() - position, delta)
		else:
			rotation = lerp_angle(rotation, leader.rotation, 1.0 - exp(-TURN_SPEED * delta))


## Called when this bee dies or leaves the scene. A follower drops out of the
## line; a leader hands the squad to the next bee in line.
func _leave_squad() -> void:
	if _left_squad:
		return
	_left_squad = true
	if is_instance_valid(squad_leader):
		squad_leader.squad_followers.erase(self)
		squad_leader = null
		return
	var rest := squad_followers.filter(func(b): return is_instance_valid(b) and b.is_alive)
	squad_followers.clear()
	if rest.is_empty():
		return
	var new_leader: BeeEnemy2 = rest.pop_front()
	new_leader._take_over_squad(rest, self)


## The old leader is gone: this bee leads now, picking up the pattern where
## the old leader was.
func _take_over_squad(rest: Array, old: BeeEnemy2) -> void:
	squad_leader = null
	squad_followers = rest
	for b in rest:
		b.squad_leader = self
	_moves_done = old._moves_done
	_attacks_done = old._attacks_done
	_last_dir = old._last_dir
	match old._state:
		State.PAUSE, State.HOLD:
			set_invincible(false)
			_state = old._state
			_timer = old._timer
		State.CHARGE, State.LOCK:
			_start_charge()   # charges again from the start
		_:
			# Moving (or hadn't started yet): carry on to where it was headed.
			set_invincible(false)
			_state = State.ENTER if old._state == State.ENTER else State.MOVE
			var target: Vector2 = old._move_to if old._state == State.ENTER or old._state == State.MOVE else _random_zone_point()
			_start_move(target, ENTER_SPEED if _state == State.ENTER else MOVE_SPEED)
	# Start the trail with where the followers are now, so they don't jump.
	_trail.clear()
	for i in range(rest.size() - 1, -1, -1):
		_trail.append(rest[i].position)
	_trail.append(position)


# ----- Cleanup -----

func custom_die():
	_leave_squad()
	_state = State.IDLE
	_remove_reticle()


func _remove_reticle() -> void:
	if is_instance_valid(_reticle):
		_reticle.queue_free()
	_reticle = null


func _level_root() -> Node:
	var root = GameShell.game_root()
	return root if root else get_parent()

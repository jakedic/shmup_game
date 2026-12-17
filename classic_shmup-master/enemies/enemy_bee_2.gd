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

const Bee2Reticle := preload("res://enemies/bee2_reticle.gd")

enum State { IDLE, ENTER, MOVE, PAUSE, CHARGE, LOCK, DASH }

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


func custom_process(delta: float):
	if not is_alive:
		return
	match _state:
		State.ENTER, State.MOVE:
			_process_move(delta)
		State.PAUSE:
			_timer -= delta
			if _timer <= 0.0:
				_start_charge()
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


# ----- Moving -----

func _start_move(target: Vector2, speed: float) -> void:
	_move_from = position
	_move_to = target
	_move_t = 0.0
	_move_time = maxf(position.distance_to(target) / speed, 0.05)
	_last_dir = (target - position).normalized()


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
	return Vector2(randf_range(ZONE_LEFT, ZONE_RIGHT) * size.x, randf_range(ZONE_TOP, ZONE_BOTTOM) * size.y)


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
		return
	_fire_stinger(target)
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


# ----- Cleanup -----

func custom_die():
	_state = State.IDLE
	_remove_reticle()


func _remove_reticle() -> void:
	if is_instance_valid(_reticle):
		_reticle.queue_free()
	_reticle = null


func _level_root() -> Node:
	var root = GameShell.game_root()
	return root if root else get_parent()

# enemy_flower_2.gd
#
# Flower enemy number 2: the original flower art tinted lilac (TINT, on the
# flower Sprite2D only; 1, 1, 1 = no tint) with its own behavior - no laser:
#
#   1. SEEK  - spins slowly and drifts wistfully toward the player: it steers
#              gently toward them (TURN_RATE) and meanders side to side
#              (WANDER_*), so it wanders in rather than homing straight in.
#              If it drifts off any edge of the screen while chasing, it's
#              removed (no score, no burst).
#   2. ARMED - once within TRIGGER_DISTANCE of the player it stops in place
#              and winds up for ARM_TIME (0.35s): spins faster and pulses.
#   3. BURST - roots (enemy_bullets/flower2_roots.gd) shoot out in a circle
#              around it and the flower is destroyed. Blowing itself up gives
#              no score - shooting it down first does.
#
# In a FLOWER 2 SQUAD (enemies/flower2_squad.gd, spawn_flower_2_squad_wave())
# the squad moves it (Mode.SQUAD - it only spins) until it SCATTERs it:
# it flies straight out in a direction for SCATTER_TIME, then drifts toward
# the player (SEEK) from wherever it ended up, as above.
#
# Spawn it like any flower (spawn_flower_wave({"enemy": FLOWER_2, ...})) -
# it starts at the top and comes in from there. In a FlowerSquad it still
# floats and fires the laser like a normal flower.
#
# Scene: enemies/enemy_flower_2.tscn (inherits enemies/flower_enemy.tscn).
# Note: until get_enemy_type() is overridden here, absorbing one gives the
# same flower transformation as the normal flower.
extends FlowerEnemy
class_name FlowerEnemy2

const TINT := Color(0.86, 0.72, 0.96, 1.0)   # lilac

# ----- Seek -----
const SEEK_SPEED := 68.25         # px/s (30, then +75%, then +30%)
const TURN_RATE := 0.8            # how quickly it turns toward the player (higher = more direct)
const WANDER_SPEED := 50.05       # px/s of side-to-side meander on top of the drift (scaled with SEEK_SPEED)
const WANDER_TIME := 2.4          # seconds for one full side-to-side meander
const ENTRY_Y := 24.0             # drifts straight down until it's this far onto the screen
const SPIN_DEG := 60.0            # slow spin, degrees/second
const LEAVE_MARGIN := 12.0        # once it's been on screen, drifting this far past any edge removes it

# Coming in: it drifts straight down at entry_speed until it's seek_start_y
# px down the screen, then starts going after the player. Defaults = the old
# behavior (SEEK_SPEED until ENTRY_Y). A level can set them per flower, e.g.
# to have it fall inside a ring of astroids at the ring's speed and only
# break out once it's on screen (spawn_flower({..., "entry_speed": 35.0,
# "seek_start_y": 80.0})).
@export var entry_speed: float = SEEK_SPEED
@export var seek_start_y: float = ENTRY_Y

# ----- Arm + burst -----
const TRIGGER_DISTANCE := 60.0    # px from the player's center (was 40)
const ARM_TIME := 0.35            # pause before it bursts (was 0.5)
const ARM_SPIN_DEG := 540.0       # spins up to this by the end of the wind-up
const ARM_PULSE := 0.15           # how much the flower swells while winding up
const Flower2Roots := preload("res://enemy_bullets/flower2_roots.gd")

# ----- Squad scatter (enemies/flower2_squad.gd) -----
const SCATTER_SPEED := 110.0      # px/s flying out of the squad's pile
const SCATTER_TIME := 0.45        # seconds it flies out before it starts drifting toward the player

enum Mode { SEEK, ARMED, SQUAD, SCATTER }

var _scatter_dir := Vector2.DOWN
var _scatter_t := 0.0
var _scatter_time := SCATTER_TIME
var _scatter_grace := false   # off screen after scattering out? It isn't removed until it's been back on screen

var _mode: int = Mode.SEEK
var _heading := Vector2.DOWN
var _wander_t := 0.0
var _arm_t := 0.0
var _spin := 0.0
var _base_scale := Vector2.ONE
var _entered := false   # has it come onto the screen yet (see _left_screen())


func custom_ready():
	super()   # FlowerEnemy's setup (no bullets/dives, laser off, ...)
	# Tint on the sprite rather than the enemy itself, so it stacks with the
	# damage / invincibility flashes (which set the enemy's own modulate).
	var spr := get_node_or_null("Sprite2D") as Node2D
	if spr:
		spr.modulate = TINT
		_base_scale = spr.scale
	_wander_t = randf() * WANDER_TIME
	_spin = randf() * TAU


func custom_process(delta: float):
	# In a FlowerSquad it behaves like a normal flower.
	if _squad_driven:
		super(delta)
		return
	if not _is_floating or not is_alive:
		return
	if _delay_left > 0.0:   # start_delay, same as a normal flower
		_delay_left -= delta
		if _delay_left <= 0.0:
			visible = true
		return
	match _mode:
		Mode.SEEK:
			_process_seek(delta)
		Mode.ARMED:
			_process_armed(delta)
		Mode.SQUAD:   # the squad moves it - it only spins
			_spin += deg_to_rad(SPIN_DEG) * _spin_dir * delta
			rotation = _spin
		Mode.SCATTER:
			_process_scatter(delta)


## Flower 2 squad: the squad positions it from now on.
func squad_hold() -> void:
	_mode = Mode.SQUAD


## Flower 2 squad: fly straight out along `dir` (`distance_mult` x the usual
## SCATTER_SPEED x SCATTER_TIME), then drift toward the player from wherever
## it ends up. If that leaves it off the screen it isn't removed - it only
## counts as leaving once it's come back on (_left_screen()).
func scatter(dir: Vector2, distance_mult: float = 1.0) -> void:
	_mode = Mode.SCATTER
	_scatter_dir = dir.normalized() if dir != Vector2.ZERO else Vector2.DOWN
	_scatter_t = 0.0
	_scatter_time = SCATTER_TIME * maxf(distance_mult, 0.0)
	_heading = _scatter_dir   # carries on smoothly into the drift
	_entered = true
	_scatter_grace = true


func _process_scatter(delta: float) -> void:
	_spin += deg_to_rad(SPIN_DEG) * _spin_dir * delta
	rotation = _spin
	position += _scatter_dir * SCATTER_SPEED * delta
	_scatter_t += delta
	if _scatter_t >= _scatter_time:
		_mode = Mode.SEEK


func _process_seek(delta: float) -> void:
	_spin += deg_to_rad(SPIN_DEG) * _spin_dir * delta
	rotation = _spin
	if _left_screen():
		# Drifted off the screen while chasing - gone, no score.
		is_alive = false
		queue_free()
		return
	var target = _player_center()
	# Come in from the top first, then start drifting toward the player.
	if position.y < seek_start_y or target == null:
		position.y += entry_speed * delta
		return
	_entered = true
	var to_player: Vector2 = target - global_position
	if to_player.length() <= TRIGGER_DISTANCE:
		_mode = Mode.ARMED
		_arm_t = 0.0
		return
	# Gentle steering toward the player...
	var want: Vector2 = to_player.normalized()
	_heading = _heading.slerp(want, clampf(TURN_RATE * delta, 0.0, 1.0)).normalized()
	# ...plus a slow side-to-side meander across that heading.
	_wander_t += delta
	var side := Vector2(-_heading.y, _heading.x) * sin(_wander_t / WANDER_TIME * TAU) * WANDER_SPEED
	position += (_heading * SEEK_SPEED + side) * delta


func _process_armed(delta: float) -> void:
	_arm_t += delta
	var k := clampf(_arm_t / ARM_TIME, 0.0, 1.0)
	# Holds still, spins up and pulses faster and faster.
	_spin += deg_to_rad(lerpf(SPIN_DEG, ARM_SPIN_DEG, k)) * _spin_dir * delta
	rotation = _spin
	var spr := get_node_or_null("Sprite2D") as Node2D
	if spr:
		spr.scale = _base_scale * (1.0 + ARM_PULSE * k * (0.5 + 0.5 * sin(_arm_t * lerpf(10.0, 40.0, k))))
	if _arm_t >= ARM_TIME:
		_burst()


func _burst() -> void:
	var roots := Flower2Roots.new()
	PollinatedStatus.tag_shot(roots, self)   # the flower is gone right after - remember now
	GameShell.game_root().add_child(roots)
	roots.global_position = global_position
	# Gone without dying (no score, no explosion) - the roots are the blast.
	is_alive = false
	queue_free()


## True once it has come onto the screen and then drifted more than
## LEAVE_MARGIN past any edge. (Before it has entered, it's still coming in
## from above the top, which doesn't count.)
func _left_screen() -> bool:
	if not _entered:
		return false
	var size: Vector2 = get_viewport_rect().size
	var off := position.x < -LEAVE_MARGIN or position.x > size.x + LEAVE_MARGIN \
		or position.y < -LEAVE_MARGIN or position.y > size.y + LEAVE_MARGIN
	# Just scattered out of a squad: being off screen doesn't count until it's
	# been back on screen.
	if _scatter_grace:
		if not off:
			_scatter_grace = false
		return false
	return off


## Middle of the player's ship body (its hitbox), or null if there's no player.
func _player_center():
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return null
	var body := player.get_node_or_null("CollisionShape2D") as Node2D
	return body.global_position if body else player.global_position

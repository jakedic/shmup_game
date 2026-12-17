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

# ----- Arm + burst -----
const TRIGGER_DISTANCE := 60.0    # px from the player's center (was 40)
const ARM_TIME := 0.35            # pause before it bursts (was 0.5)
const ARM_SPIN_DEG := 540.0       # spins up to this by the end of the wind-up
const ARM_PULSE := 0.15           # how much the flower swells while winding up
const Flower2Roots := preload("res://enemy_bullets/flower2_roots.gd")

enum Mode { SEEK, ARMED }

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
	if position.y < ENTRY_Y or target == null:
		position.y += SEEK_SPEED * delta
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
	return position.x < -LEAVE_MARGIN or position.x > size.x + LEAVE_MARGIN \
		or position.y < -LEAVE_MARGIN or position.y > size.y + LEAVE_MARGIN


## Middle of the player's ship body (its hitbox), or null if there's no player.
func _player_center():
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return null
	var body := player.get_node_or_null("CollisionShape2D") as Node2D
	return body.global_position if body else player.global_position

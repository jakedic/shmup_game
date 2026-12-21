# enemy_hive_2.gd
#
# Hive enemy number 2: the original hive art tinted orange (TINT, applied to
# the Sprite2D so the body and all three propulsion rings are tinted
# together; 1, 1, 1 = no tint) with its own attack.
#
# Movement is the normal hive's slow creep (enemies/hive_solo.gd - spawn it
# with spawn_hive_solo() / spawn_hive_wave() as usual), but:
#   - it stops only twice on its way down (STOP_FRACTIONS - 20% and 40% of
#     the way across the screen),
#   - at each stop it holds still, then jitters like the normal hive - and as
#     the jitter starts, a circle of flies (enemy_bullets/hive2_swarm.gd)
#     swarms out around it, like the Attracting Flys power-up,
#   - after SWARM_GATHER_TIME (the jitter's length) the swarm shoots off
#     toward the player (where they are at that moment - it doesn't home in),
#     slowly but faster than the hive, and the hive carries on creeping.
#   - it turns to face the player while the swarm gathers (TURN_SPEED),
#     points along the swarm's launch direction as it fires, holds that for
#     AIM_HOLD_TIME, then turns back to face its direction of travel.
#     No honey walls.
# If the hive is killed while its swarm is still circling, the flies scatter
# harmlessly.
#
# The hooks below (hive_path_overrides / hive_jitter_started /
# hive_jitter_ended) are called by HiveSolo - see "Enemy hooks" in
# enemies/hive_solo.gd. A HiveSquad of hive enemy 2s calls the same jitter
# hooks on ONE member when the pair merges (enemies/hive_squad.gd), setting
# swarm_size_mult first - so the pair gathers one swarm, 40% bigger while both
# hives are alive, and fires it at the player instead of the wall volley. The
# squad also uses hive_facing() for both hives, and turns the other hive with
# it (squad_aim_start() / squad_aim_fired()), so the pair faces the player
# while the swarm gathers and points where it fired, like a single one.
#
# Scene: enemies/enemy_hive_2.tscn (inherits enemies/enemy_hive.tscn).
# Note: until get_enemy_type() is overridden here, absorbing one gives the
# same hive transformation as the normal hive.
extends HiveEnemy
class_name HiveEnemy2

const TINT := Color(1.0, 0.6, 0.25, 1.0)

const STOP_FRACTIONS := [0.2, 0.4]                # where it stops along the on-screen part of its path
const SWARM_GATHER_TIME := 1.0                    # seconds the swarm circles (= the jitter) before it launches
const Hive2Swarm := preload("res://enemy_bullets/hive2_swarm.gd")

# Turning toward the player while the swarm gathers / fires.
const TURN_SPEED := 8.0        # higher = snappier turn
const AIM_HOLD_TIME := 0.5     # seconds it keeps pointing where it fired before turning back

var _swarm = null   # hive2_swarm.gd while it's circling
var swarm_size_mult := 1.0   # size of the next swarm (HiveSquad sets 1.4 when both hives merge)
var _tracking := false          # gathering - turning to follow the player
var _aim_hold := 0.0            # after firing - still pointing along the launch
var _launch_rotation := 0.0
var _rot := 0.0
var _rot_ready := false


func _ready():
	super()   # HiveEnemy's setup (health, groups)
	# On the sprite rather than the enemy itself, so it stacks with the damage
	# / invincibility flashes (which set the enemy's own modulate) instead of
	# being wiped by them.
	var spr := get_node_or_null("Sprite2D") as CanvasItem
	if spr:
		spr.modulate = TINT
	tree_exiting.connect(_drop_swarm)


# ----- HiveSolo hooks -----

func hive_path_overrides() -> Dictionary:
	return {"stop_fractions": STOP_FRACTIONS, "jitter_duration": SWARM_GATHER_TIME}


func hive_jitter_started(_dir: Vector2) -> void:
	_drop_swarm()
	_tracking = true
	_swarm = Hive2Swarm.new()
	_swarm.size_mult = swarm_size_mult
	GameShell.game_root().add_child(_swarm)
	_swarm.follow(self)


func hive_jitter_ended(dir: Vector2) -> void:
	if is_instance_valid(_swarm):
		# Aim at the player (middle of the ship's body); straight forward if
		# there's no player.
		var aim := dir
		var to_player = _to_player(_swarm.global_position)
		if to_player != null:
			aim = to_player
		PollinatedStatus.tag_shot(_swarm, self)   # pollinated at launch = weaker swarm
		_swarm.launch(aim)
		# Point the way the swarm went, then turn back after a moment.
		_launch_rotation = HiveSolo.facing_rotation_for(aim)
		_aim_hold = AIM_HOLD_TIME
	_tracking = false
	_swarm = null


func hive_facing(default_rotation: float, delta: float) -> float:
	if not _rot_ready:
		_rot = default_rotation
		_rot_ready = true
	var want := default_rotation
	if _tracking:
		var to_player = _to_player(global_position)
		if to_player != null:
			want = HiveSolo.facing_rotation_for(to_player)
	elif _aim_hold > 0.0:
		_aim_hold -= delta
		want = _launch_rotation
	_rot = lerp_angle(_rot, want, 1.0 - exp(-TURN_SPEED * delta))
	return _rot


## HiveSquad: the hive that ISN'T gathering the swarm turns to follow the
## player along with the one that is...
func squad_aim_start() -> void:
	_tracking = true


## ...then points where the swarm went (`aim_rotation`) for AIM_HOLD_TIME
## before turning back.
func squad_aim_fired(aim_rotation: float) -> void:
	_tracking = false
	_launch_rotation = aim_rotation
	_aim_hold = AIM_HOLD_TIME


## Direction from `from` to the middle of the player's ship body, or null if
## there's no player (or it's right on top of `from`).
func _to_player(from: Vector2):
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return null
	var body := player.get_node_or_null("CollisionShape2D") as Node2D
	var target: Vector2 = body.global_position if body else player.global_position
	var d: Vector2 = target - from
	if d.length() < 0.5:
		return null
	return d.normalized()


# ----- Cleanup -----

func custom_die():
	_drop_swarm()


## A swarm still circling scatters if the hive dies or leaves.
func _drop_swarm() -> void:
	_tracking = false
	if is_instance_valid(_swarm):
		_swarm.disperse()
	_swarm = null

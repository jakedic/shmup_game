# honey_wall_shot.gd
# The player's shot in the hive (orange) form - see
# player/player_hive_shot.gd, which fires three of these at a time. A small
# honey wall, two honey globs wide (the same glob shape as the hive enemy's
# wall, enemy_bullets/honey_glob.gd), flying broadside-first.
#
# It's a normal player bullet in every other way (damage, range, power-ups
# all come from Stats via PlayerShooting.configure_bullet()), plus two extras:
# every enemy it hits becomes STICKY (status_effects/sticky_status.gd -
# 40% slower for 4 seconds), and it BLOCKS enemy bullets. Each honey wall cancels exactly one enemy bullet -
# both are destroyed. This works even though ordinary player shots and enemy
# bullets pass through each other (Bullet.bullet_vs_bullet_collision_enabled
# is off).
#
# The orange power-ups reuse this same shot with different settings (set
# them BEFORE add_child - see PlayerHoneyPowers.spawn_honey_shot()):
#   glob_count            - 1 = a single glob (Secondary Shot: Honey, Sticky
#                           Burst), 5 = a big hive-enemy-sized wall (Gooey
#                           Landing / Liftoff). 2 = the hive form's shot.
#   sticky_duration_mult  - how long the sticky it inflicts lasts vs. normal
#   blocks_enemy_bullets  - false = passes through enemy bullets like a
#                           normal shot
# With Bullet Shield (enemy_bullet_blocks on Bullet) a wall cancels that many
# enemy bullets instead of just one.
extends Bullet

const HoneyGlob := preload("res://enemy_bullets/honey_glob.gd")

# --- Look ---
const GLOB_RADIUS := 3.0     # keep the pair about as wide as the collision shape in honey_wall_shot.tscn (10 x 5)
const GLOB_SPACING := 3.8    # center-to-center distance - less than 2 x GLOB_RADIUS, so the globs run into each other like the enemy's wall
const SHINE_COLOR := Color(1.0, 0.82, 0.4, 0.9)

# Set once this wall has blocked an enemy bullet, so one wall can never
# cancel two bullets that touch it in the same frame.
var _blocked := false
var _blocks_used := 0

var glob_count: int = 2
var sticky_duration_mult: float = 1.0
var blocks_enemy_bullets: bool = true
# The ability (power-up id) that fired this shot, for power alterations
# (player/power_alterations.gd) - added as the sticky's "source".
var source_id: String = ""


func custom_ready():
	add_to_group("honey_wall_shot")
	_build_globs()
	_fit_collision_shape()


func _maybe_inflict_status_effect(target) -> void:
	# Bullet calls this on every enemy hit that the enemy survives - keep
	# whatever the bullet already inflicts (e.g. Cross-Pollination), then
	# make it sticky.
	super(target)
	if target.has_method("apply_status_effect"):
		var data := {"duration_mult": sticky_duration_mult}
		if source_id != "":
			data["source"] = source_id
		target.apply_status_effect(StatusEffects.STICKY, data)


func handle_enemy_bullet_collision(area: Area2D):
	if not blocks_enemy_bullets:
		return
	if _blocked or area.is_queued_for_deletion():
		return
	area.queue_free()
	_blocks_used += 1
	if _blocks_used >= maxi(enemy_bullet_blocks, 1):
		_blocked = true
		queue_free()


func _fit_collision_shape() -> void:
	"""Size the hitbox to the globs (the scene's shape fits the 2-glob wall)."""
	if glob_count == 2:
		return
	var cs := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cs == null:
		return
	var rect := RectangleShape2D.new()   # a new shape - the scene's one is shared
	rect.size = Vector2(GLOB_SPACING * (glob_count - 1) + GLOB_RADIUS * 2.0, GLOB_RADIUS * 2.0 - 1.0)
	cs.shape = rect


func _build_globs() -> void:
	if has_node("Wall"):
		return
	var wall := Node2D.new()
	wall.name = "Wall"
	add_child(wall)
	var n := maxi(glob_count, 1)
	for i in n:
		var glob_root := Node2D.new()
		glob_root.position = Vector2((float(i) - float(n - 1) / 2.0) * GLOB_SPACING, 0.0)
		var radius: float = GLOB_RADIUS + randf_range(-0.2, 0.2)
		glob_root.add_child(HoneyGlob.make_glob(radius))
		var shine := HoneyGlob.make_glob(radius * 0.35, SHINE_COLOR, 6)
		shine.position = Vector2(-radius * 0.35, -radius * 0.35)
		glob_root.add_child(shine)
		wall.add_child(glob_root)

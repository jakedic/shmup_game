# bullet_boomerang.gd
'''extends Area2D

var speed = 300
var direction = Vector2.UP
var returning = false
var target_player = null
var has_hit_enemy = false

# Add these variables for distance tracking
var max_distance = 80  # Adjust this value as needed
var start_position = Vector2.ZERO
var distance_traveled = 0.0

var hit_enemy_type = 0

func _ready():
	# Scale the sprite to be 8 times longer in the Y direction
	$Sprite2D.scale.y = 8
	
	# Make collision shape longer to match the scaled sprite
	$CollisionShape2D.scale.y = 8

func start(pos, player):
	position = pos
	target_player = player
	start_position = pos  # Record starting position

func _physics_process(delta):
	# Calculate how far we've traveled from starting point
	if not returning:
		distance_traveled = position.distance_to(start_position)
		
		# Auto-return if we've traveled far enough
		if distance_traveled >= max_distance:
			returning = true
	
	# Movement logic
	if returning and target_player:
		# Move toward player
		var to_player = target_player.global_position - global_position
		direction = to_player.normalized()
		
		# Check if reached player
		if to_player.length() < 10:
			if  has_hit_enemy and target_player and target_player.has_method("absorb_complete"):
				target_player.absorb_complete(hit_enemy_type)  # Callback to player
			else:
				target_player.absorb_fail()
			queue_free()
	else:
		# Move forward
		direction = Vector2.UP
	
	# Apply movement
	position += direction * speed * delta
	
	# Remove if goes off screen (only when not returning)
	if not returning and position.y < -20:
		queue_free()

func _on_area_entered(area):
	if area.is_in_group("enemies") and not has_hit_enemy:
		area.explode()  # Or whatever enemy destruction method you have
		has_hit_enemy = true
		returning = true
		
		if area.has_method("get_enemy_type"):  # Check if enemy has this method
			hit_enemy_type = area.get_enemy_type()
		else:
			hit_enemy_type = 1'''

# bullet_boomerang.gd
extends Area2D
const TestOptions := preload("res://test_options.gd")   # Test menu switches (see test_options.gd)

var speed = 300
var direction = Vector2.UP
var returning = false
var target_player = null
var has_hit_enemy = false

# Add these variables for distance tracking
var max_distance = 80  # Adjust this value as needed
var start_position = Vector2.ZERO
var distance_traveled = 0.0

var hit_enemy_type = 0
var absorbed_bubble = null   # one of the player's own bubbles, if that's what the beam caught

# Add these variables for scaling effect
var scale_progress = 0.0  # 0 to 1 for growing, then 1 to 0 for shrinking
var scaling_speed = 1.5  # How fast it scales
var max_scale_y = 11.0  # was 8.0 - beam reaches a bit further
var min_scale_y = 1.0
var growing = true  # Whether we're in the growing or shrinking phase
var absorption_active = true  # Whether absorption is still happening

# Option "Absorb nearby": the enemy or bubble the tongue goes to, instead of
# straight ahead. null = the normal beam. See aim_at().
const AIMED_TIME := 0.22   # seconds to get there, and the same to come back
var aimed := false
var aim_target: Area2D = null
var aim_length := 0.0      # px from the ship to the target

# Store the original texture size for positioning calculations
var original_sprite_height = 0.0

func _ready():
	# The whole game freezes (tree paused) while the absorb beam is out - see
	# PlayerAbsorption.absorb() - so the beam itself has to keep running.
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Get the sprite's texture height
	if $Sprite2D.texture:
		original_sprite_height = $Sprite2D.texture.get_size().y
	
	# Start with minimum scale
	$Sprite2D.scale.y = min_scale_y
	
	# Make collision shape match initial sprite scale
	$CollisionShape2D.scale.y = min_scale_y
	
	# Set the initial position so bottom is fixed
	update_sprite_position(min_scale_y)

func start(pos, player):
	position = pos
	target_player = player
	start_position = pos  # Record starting position

## Call right after start(): the tongue goes from `from` (the ship) to `target`,
## catches it and comes back. It can't catch anything else on the way.
func aim_at(from: Vector2, target: Area2D) -> void:
	aimed = true
	aim_target = target
	scaling_speed = 1.0 / AIMED_TIME
	set_deferred("monitoring", false)   # no touching other things - it's caught in _physics_process()
	global_position = from
	var to_target := target.global_position - from
	aim_length = to_target.length()
	if aim_length > 0.01:
		rotation = Vector2.UP.angle_to(to_target)   # the beam is drawn pointing up
	_set_aimed_length(0.0)


# The tongue drawn from the ship to `length` px towards the target.
func _set_aimed_length(length: float) -> void:
	$Sprite2D.scale.y = maxf(length, 0.01) / original_sprite_height
	$Sprite2D.position.y = -length * 0.5


func _physics_process(delta):
	# Only continue scaling if absorption is still active
	if absorption_active:
		# Handle scaling effect
		if has_hit_enemy:
			growing=false
		if growing:
			# Grow from min to max
			scale_progress += scaling_speed * delta
			if scale_progress >= 1.0:
				scale_progress = 1.0
				growing = false  # Switch to shrinking phase
				if aimed and is_instance_valid(aim_target):
					_on_area_entered(aim_target)   # got there
		else:
			# Shrink from max to min
			scale_progress -= scaling_speed * delta
			if scale_progress <= 0.0:
				scale_progress = 0.0
				absorption_active = false  # Stop absorption when small again
				if is_instance_valid(absorbed_bubble) and is_instance_valid(target_player):
					PlayerAbsorption.bubble_absorb_complete(target_player, absorbed_bubble)
				elif has_hit_enemy and not absorbed_bubble and target_player and target_player.has_method("absorb_complete"):
					target_player.absorb_complete(hit_enemy_type)  # Callback to player
				else:
					target_player.absorb_fail()
				queue_free()
		
		# Apply scale based on progress (ease in-out for smoother effect)
		var t = scale_progress
		# Use ease function for smoother transition
		t = smoothstep(0.0, 1.0, t)  # This creates an S-shaped curve
		
		if aimed:
			_set_aimed_length(aim_length * t)
			return

		var current_scale_y = lerp(min_scale_y, max_scale_y, t)
		$Sprite2D.scale.y = current_scale_y
		$CollisionShape2D.scale.y = current_scale_y * 0.75
		
		# Update position to keep bottom fixed
		update_sprite_position(current_scale_y)

		# While the game is frozen the physics server is paused too, so
		# area_entered never fires - look for enemies under the beam by hand.
		if get_tree().paused and not has_hit_enemy:
			_check_overlaps_manually()
	
	# Remove if goes off screen (optional - adjust based on your needs)
	if position.y < -20 or position.y > get_viewport().get_visible_rect().size.y + 20:
		queue_free()
	
	# Auto-remove if absorption is finished
	if not absorption_active:
		queue_free()

# Helper function to update sprite position keeping bottom fixed
func update_sprite_position(current_scale):
	# Calculate the height difference from scaling
	var original_height = original_sprite_height
	var scaled_height = original_height * current_scale
	var height_difference = scaled_height - original_height
	
	# Move the sprite up by half the height difference to keep bottom fixed
	# This works because sprite scaling happens from the center by default
	$Sprite2D.position.y = -height_difference / 2
	
	# Also update collision shape position to match
	$CollisionShape2D.position.y = -height_difference / 2

# Helper function for smooth interpolation
func smoothstep(edge0, edge1, x):
	# Scale, bias and saturate x to 0..1 range
	x = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	# Evaluate polynomial
	return x * x * (3 - 2 * x)

func _check_overlaps_manually() -> void:
	var shape_node: CollisionShape2D = $CollisionShape2D
	if shape_node.shape == null:
		return
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape_node.shape
	params.transform = shape_node.global_transform
	params.collide_with_areas = true
	params.collide_with_bodies = false
	params.collision_mask = collision_mask
	params.exclude = [get_rid()]
	var hits := get_world_2d().direct_space_state.intersect_shape(params, 16)
	for hit in hits:
		var area = hit.get("collider")
		if area is Area2D and is_instance_valid(area):
			if "is_alive" in area and not area.is_alive:
				continue
			_on_area_entered(area)
			if has_hit_enemy:
				return


func _exit_tree():
	# Safety net: if the beam goes away without reporting back (e.g. freed
	# off-screen), still end the absorb so the game unfreezes.
	if is_instance_valid(target_player) and target_player.currently_absorbing:
		target_player.absorb_fail()


func _on_area_entered(area):
	if aimed and area != aim_target:
		return
	# Option "Absorb bubble for power": the player's own bubble gives its power-up.
	if area is Bubble and not has_hit_enemy:
		if area.can_be_reabsorbed():
			absorbed_bubble = area
			hit_enemy_type = ""   # no transformation
			has_hit_enemy = true   # the beam pulls back in, like after catching an enemy
			returning = true
			area.hold_for_reabsorb()
		return
	if area.is_in_group("enemies") and not has_hit_enemy:
		# Test option (TestOptions.ABSORB_ASTROIDS): plain astroids can be
		# absorbed too, and give the gray form.
		var absorb_astroid: bool = area is AstroidEnemy and not area.has_method("get_enemy_type") \
			and TestOptions.is_on(TestOptions.ABSORB_ASTROIDS)
		if not area.has_method("get_enemy_type") and not absorb_astroid:
			# This enemy has no absorbable type (e.g. enemies/yellow_miniboss.gd's
			# BeeMiniboss, which extends BaseEnemy directly and never defines
			# get_enemy_type()). Previously this fell through to
			# `hit_enemy_type = 1`, an int - but absorb_complete() (both here and
			# player.gd's wrapper) types hit_enemy_type as a String, so handing it
			# an int threw a runtime type-mismatch error as soon as the boomerang
			# tried to report the result back. Just let the boomerang pass
			# through untouched instead: the boss isn't hurt or absorbed, and no
			# power is granted.
			return
		# Grab the type first - die() can free/alter the enemy.
		hit_enemy_type = "gray" if absorb_astroid else area.get_enemy_type()
		has_hit_enemy = true
		returning = true
		# Kill the enemy outright. explode() alone only played the animation:
		# it never set is_alive = false or stopped the enemy's move/shoot
		# timers, so a hit enemy could keep acting until it was freed. die()
		# does the full death (and ignores invincibility, e.g. a looping bee).
		if area.has_method("die"):
			area.die()
		else:
			area.explode()

# junk_collectable.gd
#
# A piece of junk to pick up: a spinning, pulsing yellow diamond that drifts
# in a straight line like an astroid. Fly into it to collect it. It can't be
# shot, doesn't hurt, and isn't in the "enemies" group, so it never holds a
# wave up. It can't be picked up mid-jump, but landing on it counts.
#
# Spawn it like an astroid - it has the same launch(start, end, speed):
#
#     const JUNK := preload("res://collectables/junk_collectable.tscn")
#     spawn_drift_wave({"enemy": JUNK, "start_side": Side.TOP, "start_percent": 0.5, "end_side": Side.BOTTOM, "end_percent": 0.5, "speed": 45})
#
# Set show_hint = true before adding it to put white "Collect" text and two
# arrows around it, for the first one the player ever sees.
extends Area2D

signal collected   # the player picked it up

const HALF_WIDTH := 4.8          # diamond size (px, center to corner)
const HALF_HEIGHT := 6.4
const PICKUP_RADIUS := 10.0      # a bit bigger than the diamond, so grabbing it feels easy
const SPIN_SPEED := 3.5          # radians/second
const PULSE_SPEED := 5.0
const PULSE_AMOUNT := 0.12       # grows / shrinks by this fraction
const OFFSCREEN_MARGIN := 64.0   # removed this far past the screen edge
const COLLECT_TIME := 0.2        # pickup pop

const DRAW_Z := 5                # drawn above astroids (0), below the player

const COLOR_LIGHT := Color(1.0, 0.95, 0.5)
const COLOR_MAIN := Color(1.0, 0.82, 0.15)
const COLOR_DARK := Color(0.85, 0.58, 0.05)

const HINT_TEXT := "Collect"
const HINT_FONT_SIZE := 10
const HINT_ARROW_GAP := 10.0     # arrow tip to the diamond's center
const HINT_ARROW_BOB := 3.0      # px the arrows slide in and out

@export var show_hint := false

var velocity := Vector2.ZERO
var _t := 0.0
var _collected := false


func _ready() -> void:
	add_to_group("junk")  # so a level can tell when it's all gone
	z_index = DRAW_Z
	collision_layer = 0   # nothing can hit it...
	collision_mask = 1    # ...it only looks for the player
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # smooth hint text
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	shape.shape.radius = PICKUP_RADIUS
	add_child(shape)
	area_entered.connect(_on_area_entered)


## Same as an astroid's: drift from start_pos toward end_pos (and on past it)
## at `speed` px/second.
func launch(start_pos: Vector2, end_pos: Vector2, speed: float) -> void:
	position = start_pos
	velocity = (end_pos - start_pos).normalized() * speed


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _collected:
		return
	position += velocity * delta
	if not get_viewport_rect().grow(OFFSCREEN_MARGIN).has_point(position):
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _collected or not (area is Player):
		return
	_collected = true
	show_hint = false
	collected.emit()
	# Quick pop, then gone.
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "scale", Vector2(2.0, 2.0), COLLECT_TIME)
	tw.tween_property(self, "modulate:a", 0.0, COLLECT_TIME)
	tw.chain().tween_callback(queue_free)


func _draw() -> void:
	var pulse := 1.0 + PULSE_AMOUNT * sin(_t * PULSE_SPEED)
	var h := HALF_HEIGHT * pulse
	# Spin = the diamond's width narrowing and widening, like a turning coin.
	var turn := cos(_t * SPIN_SPEED)
	var w := maxf(HALF_WIDTH * absf(turn), 1.0) * pulse
	# Lit side and shaded side swap as it turns over.
	var left := COLOR_LIGHT if turn > 0.0 else COLOR_DARK
	var right := COLOR_DARK if turn > 0.0 else COLOR_LIGHT
	draw_colored_polygon(PackedVector2Array([Vector2(0, -h), Vector2(w, 0), Vector2(0, h), Vector2(-w, 0)]), COLOR_MAIN)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -h), Vector2(-w, 0), Vector2(-w * 0.4, 0)]), left)
	draw_colored_polygon(PackedVector2Array([Vector2(0, h), Vector2(w, 0), Vector2(w * 0.4, 0)]), right)
	if show_hint:
		_draw_hint()


## White "Collect" above the diamond and an arrow on each side pointing at it.
func _draw_hint() -> void:
	var font := ThemeDB.fallback_font
	var text_width := font.get_string_size(HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, HINT_FONT_SIZE).x
	draw_string(font, Vector2(-text_width * 0.5, -18.0), HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, HINT_FONT_SIZE, Color.WHITE)
	var gap := HINT_ARROW_GAP + HINT_ARROW_BOB * (0.5 + 0.5 * sin(_t * PULSE_SPEED))
	for side in [-1.0, 1.0]:
		var tip := Vector2(side * gap, 0.0)
		draw_line(tip + Vector2(side * 4.0, 0), tip + Vector2(side * 13.0, 0), Color.WHITE, 2.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(side * 6.0, -4.0), tip + Vector2(side * 6.0, 4.0)]), Color.WHITE)

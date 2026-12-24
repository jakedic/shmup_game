extends Node2D
## White dotted circle around the ship showing how far absorbing reaches
## (Options > "Absorb nearby"). Shown whenever an absorb is ready, together with
## the flashing white border (player/absorb_ready_outline.gd). The size and
## middle come from PlayerAbsorption.nearby_radius() / nearby_center().

const GameOptions := preload("res://game_options.gd")

@export var dot_color: Color = Color(1, 1, 1, 0.4)   # the last number is how solid it is at its brightest (0-1)
@export var dot_radius: float = 1.0     # px
@export var dot_spacing: float = 8.0    # px between dots, around the circle
## Flashes per second (same as the white border, so they flash together), and how
## dim it gets between flashes, as a fraction of its brightest.
@export var flash_rate: float = 3.0
@export var min_alpha: float = 0.15

var _radius := 0.0
var _t := 0.0


func _process(delta: float) -> void:
	var p := get_parent() as Player
	visible = p != null and GameOptions.is_on(GameOptions.NEARBY_ABSORB) and PlayerAbsorption.is_absorb_ready(p)
	if not visible:
		_t = 0.0
		return
	_t += delta
	# Same flash as AbsorbReadyOutline: mostly bright, quick dips.
	modulate.a = lerpf(min_alpha, 1.0, sqrt(0.5 + 0.5 * cos(_t * TAU * flash_rate)))
	# Real screen pixels - the Player node itself is scaled down.
	global_transform = Transform2D(0.0, PlayerAbsorption.nearby_center(p))
	var radius := PlayerAbsorption.nearby_radius()
	if radius != _radius:
		_radius = radius
		queue_redraw()


func _draw() -> void:
	if _radius <= 0.0:
		return
	var dots := maxi(roundi(TAU * _radius / dot_spacing), 8)
	for i in dots:
		draw_circle(Vector2.from_angle(TAU * i / dots) * _radius, dot_radius, dot_color)

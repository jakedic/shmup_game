extends Sprite2D
## Jump border around the ship (Options > "Visual jump indicator"):
##   - can jump:       solid green border
##   - in the air:     no border
##   - recharging:     a gray border that fills in from the top of the ship to
##                     the bottom as the jump cooldown runs, then turns green
## Hidden whenever jumping isn't possible at all (jumping locked by the level,
## planted in hive form, dead).
##
## Mirrors the ship the same way AbsorbReadyOutline does (see
## player/absorb_ready_outline.gd). Sits just before it in player.tscn, so the
## white absorb-ready flash draws over this one.

const GameOptions := preload("res://game_options.gd")

## Border thickness in the ship texture's own pixels (10 ~ 1 play-area px).
@export var outline_width: float = 10.0
@export var ready_color: Color = Color(0.3, 0.95, 0.4, 1.0)
@export var charging_color: Color = Color(0.68, 0.7, 0.74, 1.0)
@export var target_path: NodePath = ^"../Ship"

const SHADER_CODE := """
shader_type canvas_item;
uniform vec4 outline_color : source_color = vec4(1.0);
uniform float width = 10.0;
uniform float fill = 1.0;         // 0 = no border, 1 = all of it, from the top down
uniform float rect_top = 0.0;     // the sprite's own rect, to know how far down a pixel is
uniform float rect_height = 1.0;
varying float down;
void vertex() {
	down = (VERTEX.y - rect_top) / rect_height;
}
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * width;
	float a = 0.0;
	for (int i = 0; i < 16; i++) {
		float ang = 6.2831853 * float(i) / 16.0;
		vec2 d = vec2(cos(ang), sin(ang));
		a = max(a, texture(TEXTURE, UV + d * px).a);
		a = max(a, texture(TEXTURE, UV + d * px * 0.5).a);
	}
	// Ring only: drop whatever the ship itself already covers.
	a = clamp(a - texture(TEXTURE, UV).a, 0.0, 1.0);
	if (down > fill) {
		a = 0.0;
	}
	COLOR = vec4(outline_color.rgb, outline_color.a * a);
}
"""

var _target: Sprite2D
var _mat: ShaderMaterial


func _ready() -> void:
	_target = get_node_or_null(target_path) as Sprite2D
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	material = _mat
	visible = false


func _process(_delta: float) -> void:
	var p := get_parent() as Player
	visible = p != null and is_instance_valid(_target) and _target.visible \
		and GameOptions.is_on(GameOptions.JUMP_INDICATOR) \
		and p.is_alive and p.jump_enabled and not p.is_dashing and not p.hive_planted
	if not visible:
		return
	_sync()
	if p.can_dash:
		_mat.set_shader_parameter("outline_color", ready_color)
		_mat.set_shader_parameter("fill", 1.0)
	else:
		_mat.set_shader_parameter("outline_color", charging_color)
		_mat.set_shader_parameter("fill", _charge(p.dash_cooldown_timer))


## How far along the jump cooldown is: 0 = just landed, 1 = ready.
func _charge(t: Timer) -> float:
	if not is_instance_valid(t) or t.is_stopped() or t.wait_time <= 0.0:
		return 0.0
	return clampf(1.0 - t.time_left / t.wait_time, 0.0, 1.0)


func _sync() -> void:
	var extra: Vector2 = PlayerVisuals.mirror_ship(_target, self)
	rotation = _target.rotation
	scale = _target.scale * extra
	position = _target.position
	# Keep the border the same on-screen thickness whatever texture it hugs.
	_mat.set_shader_parameter("width", outline_width / maxf(extra.x, 0.001))
	var rect := get_rect()
	_mat.set_shader_parameter("rect_top", rect.position.y)
	_mat.set_shader_parameter("rect_height", maxf(rect.size.y, 1.0))

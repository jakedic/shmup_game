# target_hint.gd
#
# White hint text with an arrow on each side pointing in, for showing the
# player what to do with something (same look as the junk collectable's
# "Collect" label). Add it as a child of the thing it points at - it follows
# it, stays upright while it spins, and goes away with it:
#
#     const TargetHint := preload("res://effects/target_hint.gd")
#     var hint := TargetHint.new()
#     hint.text = "Jump On"
#     astroid.add_child(hint)
extends Node2D

var text := ""
var arrow_gap := 14.0      # arrow tips to the target's center (px)
var text_height := 20.0    # text baseline above the target's center (px)

const FONT_SIZE := 10
const ARROW_BOB := 3.0     # px the arrows slide in and out
const BOB_SPEED := 5.0

var _t := 0.0


func _ready() -> void:
	z_index = 5   # above enemies, below the player
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # smooth text


func _process(delta: float) -> void:
	_t += delta
	global_rotation = 0.0
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	draw_string(font, Vector2(-text_width * 0.5, -text_height), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
	var gap := arrow_gap + ARROW_BOB * (0.5 + 0.5 * sin(_t * BOB_SPEED))
	for side in [-1.0, 1.0]:
		var tip := Vector2(side * gap, 0.0)
		draw_line(tip + Vector2(side * 4.0, 0), tip + Vector2(side * 13.0, 0), Color.WHITE, 2.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(side * 6.0, -4.0), tip + Vector2(side * 6.0, 4.0)]), Color.WHITE)

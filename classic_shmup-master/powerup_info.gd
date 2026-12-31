# powerup_info.gd
#
# The info icon ("i" in a circle) and the box it opens, with a power-up's detailed
# description (PlayerPowerUps.get_details()). Used wherever a power-up is picked: the
# pickup popup, the end-of-level choice, and the shop. The I key or a click on the icon
# opens and closes it - each screen handles that and draws with these functions.
#
# draw_rich() is also used by the Abilities menu: it wraps and draws text, with
# anything between *asterisks* bold and underlined.
#
# Load it with `const PowerupInfo := preload("res://powerup_info.gd")`.
extends RefCounted

const ICON_R := 5.0
const FONT := 8
const PAD := 6.0
const TEXT := Color(0.85, 0.87, 0.93)
const VALUE := Color(1, 1, 1)

static var _bold: FontVariation


## True for a fresh press of the info key.
static func is_info_key(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo \
		and (event.physical_keycode == KEY_I or event.keycode == KEY_I)


## True for a left click on the icon at `center` (`event` in the same coordinates).
static func is_icon_click(event: InputEvent, center: Vector2) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
		and event.position.distance_to(center) <= ICON_R + 3.0


static func draw_icon(on: CanvasItem, center: Vector2, open: bool, show_key: bool = true, key_above: bool = false) -> void:
	var font := ThemeDB.fallback_font
	var color := Color(1.0, 0.85, 0.35) if open else Color(0.75, 0.85, 1.0)
	on.draw_circle(center, ICON_R, Color(0.05, 0.06, 0.14), true, -1.0, true)
	on.draw_circle(center, ICON_R, color, false, 1.0, true)
	on.draw_string(font, center + Vector2(-ICON_R, 2.7), "i", HORIZONTAL_ALIGNMENT_CENTER, ICON_R * 2.0, 8, color)
	if show_key and key_above:
		on.draw_string(font, center + Vector2(-15, -ICON_R - 2.5), "I KEY", HORIZONTAL_ALIGNMENT_CENTER, 30, 5, Color(color, 0.8))
	elif show_key:
		on.draw_string(font, center + Vector2(-ICON_R - 32.0, 2.0), "I KEY", HORIZONTAL_ALIGNMENT_RIGHT, 30, 5, Color(color, 0.8))


## The detailed-description box for a power-up at `level`: under `beside` if it fits
## inside `area`, otherwise above it.
static func draw_box(on: CanvasItem, powerup: Dictionary, level: int, beside: Rect2, area: Rect2, width := 200.0) -> void:
	var font := ThemeDB.fallback_font
	var color := PlayerPowerUps.get_accent_color_for_powerup_id(String(powerup.get("id", ""))).lightened(0.25)
	var text := PlayerPowerUps.get_details(powerup, level)
	var w := minf(width, area.size.x - 8.0)
	var h := rich_height(text, w - PAD * 2.0, FONT) + PAD * 2.0
	var pos := Vector2(beside.get_center().x - w / 2.0, beside.end.y + 4.0)
	if pos.y + h > area.end.y - 2.0:
		pos.y = beside.position.y - h - 4.0
	pos.x = clampf(pos.x, area.position.x + 4.0, area.end.x - w - 4.0)
	pos.y = clampf(pos.y, area.position.y + 2.0, maxf(area.end.y - h - 2.0, area.position.y + 2.0))
	var box := Rect2(pos, Vector2(w, h))
	on.draw_rect(box, Color(0.04, 0.05, 0.12, 0.98), true)
	on.draw_rect(box, color, false, 1.0)
	draw_rich(on, box.position + Vector2(PAD, PAD), text, w - PAD * 2.0, FONT, TEXT)


# ----- text with bold, underlined parts -----

static func bold_font() -> Font:
	if _bold == null or _bold.base_font != ThemeDB.fallback_font:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
	return _bold


## Lines of words; a word is a list of [text, is_bold] pieces.
static func _wrap(text: String, width: float, size: int) -> Array:
	var lines: Array = [[]]
	var x := 0.0
	var space := _space(size)
	var bold := false
	for word in text.split(" ", false):
		var pieces: Array = []
		var parts := word.split("*")
		for i in parts.size():
			if i > 0:
				bold = not bold
			if parts[i] != "":
				pieces.append([parts[i], bold])
		var w := _word_width(pieces, size)
		if x > 0.0 and x + space + w > width:
			lines.append([])
			x = 0.0
		lines[-1].append(pieces)
		x += w + (space if x > 0.0 else 0.0)
	return lines


static func _space(size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func _word_width(pieces: Array, size: int) -> float:
	var w := 0.0
	for piece in pieces:
		w += (bold_font() if piece[1] else ThemeDB.fallback_font).get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return w


static func rich_height(text: String, width: float, size: int) -> float:
	return _wrap(text, width, size).size() * ThemeDB.fallback_font.get_height(size)


## Draws `text` from its top left corner, wrapped to `width`.
static func draw_rich(on: CanvasItem, at: Vector2, text: String, width: float, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var y := at.y + font.get_ascent(size)
	for line in _wrap(text, width, size):
		var x := at.x
		for pieces in line:
			for piece in pieces:
				var f: Font = bold_font() if piece[1] else font
				var w := f.get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
				on.draw_string(f, Vector2(x, y), piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, VALUE if piece[1] else color)
				if piece[1]:
					on.draw_line(Vector2(x, y + 1.6), Vector2(x + w - 0.5, y + 1.6), VALUE, 0.8)
				x += w
			x += _space(size)
		y += font.get_height(size)

extends Control

## The power-up display in GameShell's LEFT side panel, above the portrait
## (see game_shell.gd - _build_powerup_hud() / _layout()). Rebuilt
## 2026-12-18 to mirror the pause menu's Abilities screen. Two sections,
## stacked so the bottom one sits right above the portrait:
##
##   ABILITIES   - the ability boxes, like the top of the Abilities screen
##                 (active_abilities_menu.gd): one box per GameOptions.slot_types()
##                 entry, its modifier box under it (if Options "Ability
##                 modifier boxes" is on), empty boxes outlined in their type's
##                 color. With Options "Limit active abilities" OFF there are
##                 no boxes to fill, so it's simply every power-up kept for
##                 the run.
##   THIS LEVEL  - the new power-ups picked up during this level
##                 (Stats.level_new_pickups). With Options "Keep last 3 per
##                 level" on that's at most 3 - a 4th drops the oldest - so 3
##                 slots are always drawn and the empty ones are outlined.
##
## A filled box: fill = the power-up's type color, border = its level color
## (blue 1 / red 2 / gold 3 - PlayerPowerUps.LEVEL_COLORS). A filled modifier
## box: the modifier's color with a purple edge.
##
## Hovering the mouse over a box (any time) shows a tooltip: the power-up -
## or, for a modifier box, the ALTERATION it gives the ability above it (same
## as the Abilities screen). From the pause menu the keyboard can browse the
## boxes too: Left/A selects them (browse_begin()), WASD/arrows move
## (browse_move()) - see pause_menu_keys.gd.

const GameOptions := preload("res://game_options.gd")
const Upgrades := preload("res://upgrades.gd")
const PowerAlterations := preload("res://player/power_alterations.gd")

const MAX_BOX := 22.0       # ability box size, in shell UI units (shrinks to fit)
const MIN_BOX := 10.0
const GAP := 4.0            # between boxes
const MOD_RATIO := 0.55     # modifier box height, x the box size
const MOD_GAP := 2.0        # between a box and its modifier box
const ROW_GAP := 5.0        # between rows of boxes
const MAX_COLS := 6
const TITLE_FONT := 7
const TITLE_H := 10.0       # section title line
const SECTION_GAP := 8.0
const BORDER := 2.0
const TITLE_COLOR := Color(0.75, 0.78, 0.9)
const EMPTY_FILL := Color(1, 1, 1, 0.04)
const EMPTY_EDGE := Color(0.4, 0.42, 0.5, 0.8)
# Same as the Abilities screen (active_abilities_menu.gd) - keep in step.
const MOD_COLOR := Color(0.75, 0.6, 1.0)
const TYPE_COLORS := {
	"primary": Color(1.0, 0.8, 0.4),
	"secondary": Color(0.85, 0.65, 1.0),
	"bubble": Color(0.5, 0.85, 1.0),
	"jump": Color(0.5, 0.95, 0.6),
	"stats": Color(0.75, 0.78, 0.85),
}

const TOOLTIP_MAX_WIDTH := 150.0  # narrowed to the side panel so it never covers the pause menu
const TOOLTIP_PAD := 5.0
const TOOLTIP_FONT := 8
const TOOLTIP_TITLE_FONT := 9
const REFRESH_EVERY := 0.25       # seconds - also refreshed on Stats.powerup_levels_changed

var _area := Rect2()          # the whole strip above the portrait, in shell UI coordinates
# Everything drawn, in browsing order (top-left to bottom-right). Each:
#   {rect, kind: "ability"|"mod"|"level"|"title", id, main (mods: the ability
#    above it), box_type, empty: bool, text (titles)}
var _items: Array = []
var _hover := -1              # index into _items under the mouse/keyboard, -1 = none
var _keyboard_index := -1     # item picked with the keyboard, -1 = not browsing
var _refresh_t := 0.0
var _signature := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS   # hover has to work while paused
	Stats.powerup_levels_changed.connect(_refresh)
	_refresh()


func set_layout(area: Rect2) -> void:
	"""area = the strip from the top of the left panel down to just above the
	portrait. The boxes sit at the BOTTOM of it."""
	_area = area
	_refresh()


# ---------- What to show ----------

func _ability_boxes() -> Array:
	"""[{id, mod, box_type}] for the ABILITIES section."""
	var out: Array = []
	if GameOptions.is_on(GameOptions.ACTIVE_LIMIT):
		var types := GameOptions.slot_types()
		var mods := GameOptions.modifiers_on()
		for i in types.size():
			var id := String(Stats.active_slots[i]) if i < Stats.active_slots.size() else ""
			var mod := ""
			if mods:
				mod = String(Stats.modifier_slots[i]) if i < Stats.modifier_slots.size() else ""
			out.append({"id": id, "mod": mod, "box_type": String(types[i]), "has_mod": mods})
	else:
		for id in Stats.run_powerup_ids():
			out.append({"id": String(id), "mod": "", "box_type": "", "has_mod": false})
	return out


func _level_boxes() -> Array:
	"""Ids for the THIS LEVEL section (oldest first), padded with "" to the
	keep limit when Options "Keep last 3 per level" is on."""
	var out: Array = []
	for id in Stats.level_new_pickups:
		if Stats.get_owned_level(String(id)) > 0:
			out.append(String(id))
	if GameOptions.is_on(GameOptions.LAST_3_PER_LEVEL):
		while out.size() < GameOptions.LEVEL_KEEP_COUNT:
			out.append("")
	return out


# ---------- Layout ----------

func _refresh() -> void:
	var abilities := _ability_boxes()
	var level := _level_boxes()
	_items.clear()
	# Nothing here at all until power-ups can be earned and kept.
	if not Upgrades.ability_unlocked(Upgrades.BUBBLES):
		_keyboard_index = -1
		_hover = -1
		_signature = _make_signature()
		queue_redraw()
		return
	if _area.size.x <= 0.0:
		queue_redraw()
		return
	var cols := MAX_COLS
	var mods := false
	for a in abilities:
		mods = mods or a.has_mod
	var a_rows := ceili(abilities.size() / float(cols))
	var l_rows := ceili(level.size() / float(cols))
	# Box size: as big as fits across, then shrunk if the stack is too tall.
	var box := minf(MAX_BOX, (_area.size.x - GAP * (cols - 1)) / cols)
	for _i in 8:
		var need := _stack_height(box, a_rows, l_rows, mods)
		if need <= _area.size.y or box <= MIN_BOX:
			break
		box = maxf(box * _area.size.y / need, MIN_BOX)
	var mod_h := roundf(box * MOD_RATIO)
	var x0 := _area.position.x
	var y := _area.end.y - _stack_height(box, a_rows, l_rows, mods)

	# ABILITIES
	_items.append({"kind": "title", "rect": Rect2(x0, y, _area.size.x, TITLE_H), "text": "ABILITIES"})
	y += TITLE_H
	if abilities.is_empty():
		_items.append({"kind": "title", "rect": Rect2(x0, y, _area.size.x, box), "text": "  none yet", "dim": true})
	for i in abilities.size():
		var a: Dictionary = abilities[i]
		var col := i % cols
		var row := i / cols
		var row_h := box + ((MOD_GAP + mod_h) if mods else 0.0) + ROW_GAP
		var r := Rect2(x0 + col * (box + GAP), y + row * row_h, box, box)
		_items.append({"kind": "ability", "rect": r, "id": a.id, "box_type": a.box_type, "box": i,
			"limit": GameOptions.is_on(GameOptions.ACTIVE_LIMIT)})
		if a.has_mod:
			_items.append({"kind": "mod", "rect": Rect2(r.position.x, r.end.y + MOD_GAP, box, mod_h),
				"id": a.mod, "main": a.id, "box": i})
	y += maxi(a_rows, 1) * (box + ((MOD_GAP + mod_h) if mods else 0.0) + ROW_GAP) - ROW_GAP + SECTION_GAP

	# THIS LEVEL
	var title := "THIS LEVEL"
	if GameOptions.is_on(GameOptions.LAST_3_PER_LEVEL):
		title += " (last %d)" % GameOptions.LEVEL_KEEP_COUNT
	_items.append({"kind": "title", "rect": Rect2(x0, y, _area.size.x, TITLE_H), "text": title})
	y += TITLE_H
	if level.is_empty():
		_items.append({"kind": "title", "rect": Rect2(x0, y, _area.size.x, box), "text": "  none yet", "dim": true})
	for i in level.size():
		var r := Rect2(x0 + (i % cols) * (box + GAP), y + (i / cols) * (box + ROW_GAP), box, box)
		_items.append({"kind": "level", "rect": r, "id": level[i]})

	if _keyboard_index >= _items.size() or (_keyboard_index >= 0 and not _browsable(_keyboard_index)):
		_keyboard_index = -1
	_signature = _make_signature()
	queue_redraw()


func _stack_height(box: float, a_rows: int, l_rows: int, mods: bool) -> float:
	var mod_h := roundf(box * MOD_RATIO)
	var a_h := maxi(a_rows, 1) * (box + ((MOD_GAP + mod_h) if mods else 0.0) + ROW_GAP) - ROW_GAP
	var l_h := maxi(l_rows, 1) * (box + ROW_GAP) - ROW_GAP
	return TITLE_H + a_h + SECTION_GAP + TITLE_H + l_h


func _make_signature() -> String:
	return "%s|%s|%s|%s|%s|%s" % [Upgrades.ability_unlocked(Upgrades.BUBBLES), _ability_boxes(), _level_boxes(), GameOptions.slot_types(),
		GameOptions.modifiers_on(), Stats.level_new_pickups.size()]


func _browsable(i: int) -> bool:
	return i >= 0 and i < _items.size() and String(_items[i].kind) != "title"


# ---------- Keyboard browsing (from the pause menu) ----------

func browse_begin() -> bool:
	"""Select the bottom-right box (the one nearest the pause menu). False if
	there's nothing to select."""
	for i in range(_items.size() - 1, -1, -1):
		if _browsable(i):
			_keyboard_index = i
			queue_redraw()
			return true
	return false


func browse_move(dir: Vector2i) -> bool:
	"""dir: x -1 left / +1 right, y -1 up / +1 down. Moves to the nearest box
	that way. Returns false when moving right with nothing to the right (=
	leave the boxes, back to the pause menu)."""
	if not _browsable(_keyboard_index):
		return false
	var from: Rect2 = _items[_keyboard_index].rect
	var c := from.get_center()
	var best := -1
	var best_score := INF
	for i in _items.size():
		if i == _keyboard_index or not _browsable(i):
			continue
		var d: Vector2 = (_items[i].rect as Rect2).get_center() - c
		var along: float = d.x * dir.x + d.y * dir.y   # distance in the direction pressed
		if along <= 1.0:
			continue
		var across: float = absf(d.x * dir.y) + absf(d.y * dir.x)
		var score := along + across * 3.0
		if score < best_score:
			best_score = score
			best = i
	if best < 0:
		if dir.x > 0:
			browse_end()
			return false
		return true
	_keyboard_index = best
	queue_redraw()
	return true


func browse_end() -> void:
	_keyboard_index = -1
	queue_redraw()


func _process(delta: float) -> void:
	_refresh_t += delta
	if _refresh_t >= REFRESH_EVERY:
		_refresh_t = 0.0
		if _make_signature() != _signature:
			_refresh()
	var new_hover := -1
	if _keyboard_index >= 0 and not _is_pause_menu_open():
		_keyboard_index = -1   # menu closed some other way
	if _keyboard_index >= 0:
		new_hover = _keyboard_index
	elif visible:
		var mouse := get_local_mouse_position()
		for i in _items.size():
			if _browsable(i) and (_items[i].rect as Rect2).grow(1.0).has_point(mouse):
				new_hover = i
				break
	if new_hover != _hover:
		_hover = new_hover
		queue_redraw()


func _is_pause_menu_open() -> bool:
	var scene: Node = GameShell.current_scene()
	return scene != null and "is_paused" in scene and scene.is_paused


# ---------- Drawing ----------

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for i in _items.size():
		var it: Dictionary = _items[i]
		var r: Rect2 = it.rect
		match String(it.kind):
			"title":
				draw_string(font, Vector2(r.position.x, r.position.y + font.get_ascent(TITLE_FONT)), String(it.text),
					HORIZONTAL_ALIGNMENT_LEFT, r.size.x, TITLE_FONT, TITLE_COLOR.darkened(0.35) if it.get("dim", false) else TITLE_COLOR)
			"mod":
				_draw_mod(r, String(it.id), i == _hover)
			_:
				_draw_box(font, r, String(it.id), String(it.get("box_type", "")), i == _hover)
		if i == _keyboard_index:
			draw_rect(r.grow(2.0), Color(1, 1, 1), false, 1.0)   # keyboard cursor
	if _hover >= 0 and _hover < _items.size():
		_draw_tooltip(_tooltip_for(_items[_hover]), _items[_hover].rect)


func _draw_box(font: Font, r: Rect2, id: String, box_type: String, hovered: bool) -> void:
	if id == "":
		var edge: Color = TYPE_COLORS.get(box_type, EMPTY_EDGE)
		if box_type != "":
			edge = edge.darkened(0.25)
		draw_rect(r, EMPTY_FILL if not hovered else Color(1, 1, 1, 0.12), true)
		draw_rect(r, edge, false, 1.0)
		var fs := maxi(int(r.size.x * 0.4), 6)
		var ms: Vector2 = font.get_string_size("+", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(r.position.x + (r.size.x - ms.x) / 2.0, r.position.y + r.size.y / 2.0 + fs * 0.35),
			"+", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, edge)
		return
	var fill: Color = PlayerPowerUps.get_accent_color_for_powerup_id(id)
	if hovered:
		fill = fill.lightened(0.3)
	draw_rect(r, fill, true)
	draw_rect(r.grow(-BORDER / 2.0), PlayerPowerUps.level_color(Stats.get_owned_level(id)), false, BORDER)


func _draw_mod(r: Rect2, id: String, hovered: bool) -> void:
	var mod_color: Color = MOD_COLOR
	if id == "":
		draw_rect(r, EMPTY_FILL if not hovered else Color(1, 1, 1, 0.12), true)
		draw_rect(r, mod_color.darkened(0.45), false, 1.0)
		return
	var fill: Color = PlayerPowerUps.get_accent_color_for_powerup_id(id).darkened(0.15)
	if hovered:
		fill = fill.lightened(0.3)
	draw_rect(r, fill, true)
	draw_rect(r.grow(-0.5), mod_color, false, 1.0)


# ---------- Tooltip ----------

func _tooltip_for(it: Dictionary) -> Dictionary:
	"""{title, accent, border, level_text, summary, desc, powerup (for status
	notes, or {})}."""
	var id := String(it.get("id", ""))
	var kind := String(it.kind)
	if kind == "mod":
		if id == "":
			return {"title": "MODIFIER BOX", "accent": MOD_COLOR.darkened(0.3), "border": MOD_COLOR,
				"desc": "Empty. A power-up placed here (pause menu > Abilities) alters the ability above it instead of being on by itself."}
		var pname := String(PlayerPowerUps.get_powerup_by_id(id).get("name", id))
		var lv := Stats.get_run_powerup_level(id)
		return {"title": "MODIFIER: " + pname.to_upper(), "accent": PlayerPowerUps.get_accent_color_for_powerup_id(id),
			"border": MOD_COLOR, "level_text": "LEVEL %d" % lv,
			"summary": PowerAlterations.level_text(String(it.get("main", "")), id),
			"desc": PowerAlterations.describe(String(it.get("main", "")), id)}
	if id == "":
		if kind == "level":
			return {"title": "EMPTY", "accent": EMPTY_EDGE, "border": EMPTY_EDGE,
				"desc": "A new power-up picked up this level goes here. Only the last %d are kept - a new one drops the oldest." % GameOptions.LEVEL_KEEP_COUNT}
		var bt := String(it.get("box_type", ""))
		var tname := GameOptions.box_type_label(bt, false)
		return {"title": ("EMPTY %s BOX" % tname).to_upper(), "accent": TYPE_COLORS.get(bt, EMPTY_EDGE),
			"border": EMPTY_EDGE,
			"desc": "Fill it from the pause menu's Abilities with %s power-up." % ("any" if bt == "" else "a " + tname.to_lower())}
	var level := Stats.get_owned_level(id)
	var p: Dictionary = PlayerPowerUps.with_level_info(PlayerPowerUps.get_powerup_by_id(id), level)
	var max_level: int = p.get("max_level", 1)
	var level_text := "LEVEL %d / %d" % [level, max_level]
	if level >= max_level and max_level > 1:
		level_text += " - MAX"
	if kind == "ability" and bool(it.get("limit", false)):
		level_text = "BOX %d (%s)   " % [int(it.box) + 1, GameOptions.box_type_label(String(it.get("box_type", "")))] + level_text
	elif kind == "level":
		level_text = "THIS LEVEL   " + level_text
	return {"title": String(p.get("name", id)).to_upper(), "accent": PlayerPowerUps.get_accent_color_for_powerup_id(id),
		"border": PlayerPowerUps.level_color(level), "level_text": level_text,
		"level_color": PlayerPowerUps.level_color(level),
		"summary": String(p.get("level_summary", "")), "desc": String(p.get("description", "")), "powerup": p}


# Status note boxes beside the tooltip (small).
const NOTE_WIDTH := 80.0
const NOTE_PAD := 3.0
const NOTE_TITLE_FONT := 7
const NOTE_FONT := 6

func _draw_tooltip(t: Dictionary, anchor: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var tooltip_w := minf(TOOLTIP_MAX_WIDTH, maxf(_area.size.x, 80.0))
	var inner_w := tooltip_w - TOOLTIP_PAD * 2.0
	var name_text := String(t.get("title", ""))
	var level_text := String(t.get("level_text", ""))
	var summary := String(t.get("summary", ""))
	var desc := String(t.get("desc", ""))

	var name_h := font.get_multiline_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_TITLE_FONT).y
	var line_h := font.get_multiline_string_size(level_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_FONT).y if level_text != "" else 0.0
	var summary_h := font.get_multiline_string_size(summary, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_FONT).y if summary != "" else 0.0
	var desc_h := font.get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_FONT).y if desc != "" else 0.0
	var h := TOOLTIP_PAD * 2.0 + name_h + 4.0 + line_h + summary_h + desc_h + 6.0

	# Above the box if there's room, otherwise below; kept inside the window.
	var pos := Vector2(_area.position.x, anchor.position.y - h - 4.0)
	if pos.y < 2.0:
		pos.y = anchor.end.y + 4.0
	pos.x = clampf(pos.x, 2.0, maxf(size.x - tooltip_w - 2.0, 2.0))
	pos.y = clampf(pos.y, 2.0, maxf(size.y - h - 2.0, 2.0))
	var box := Rect2(pos, Vector2(tooltip_w, h))

	var accent: Color = t.get("accent", EMPTY_EDGE)
	var border: Color = t.get("border", EMPTY_EDGE)
	# Same look as the pickup popup: a title bar in the power-up's TYPE color,
	# the rest of the border in its LEVEL color.
	draw_rect(box, Color(0.05, 0.05, 0.1, 0.95), true)
	var bar := Rect2(box.position, Vector2(box.size.x, TOOLTIP_PAD + name_h + 2.0))
	draw_rect(bar, accent, true)
	draw_rect(box, border, false, 2.0)
	draw_rect(bar.grow_individual(-2.0, -2.0, -2.0, 0.0), accent, true)   # bar sits inside the border

	var x := box.position.x + TOOLTIP_PAD
	var y := box.position.y + TOOLTIP_PAD
	var luminance := 0.299 * accent.r + 0.587 * accent.g + 0.114 * accent.b
	var name_color := Color(0.08, 0.08, 0.11) if luminance > 0.6 else Color(0.95, 0.95, 0.97)
	draw_multiline_string(font, Vector2(x, y + font.get_ascent(TOOLTIP_TITLE_FONT) - 2.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_TITLE_FONT, -1, name_color)
	y += name_h + 4.0
	if level_text != "":
		draw_multiline_string(font, Vector2(x, y + font.get_ascent(TOOLTIP_FONT)), level_text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_FONT, -1, t.get("level_color", border))
		y += line_h
	if summary != "":
		draw_multiline_string(font, Vector2(x, y + font.get_ascent(TOOLTIP_FONT)), summary, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_FONT, -1, Color(1, 1, 1))
		y += summary_h
	y += 6.0
	if desc != "":
		draw_multiline_string(font, Vector2(x, y + font.get_ascent(TOOLTIP_FONT)), desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, TOOLTIP_FONT, -1, Color(0.8, 0.82, 0.9))

	# Statuses this power-up involves: small boxes to the right of the
	# tooltip saying what each does (PlayerPowerUps.status_notes()).
	var p: Dictionary = t.get("powerup", {})
	if p.is_empty():
		return
	var notes: Array = PlayerPowerUps.status_notes(p)
	if notes.is_empty():
		return
	var heights: Array = []
	var total := 0.0
	for note: Dictionary in notes:
		var nh := NOTE_PAD * 2.0 + font.get_height(NOTE_TITLE_FONT) + 1.0 \
			+ font.get_multiline_string_size(String(note.text), HORIZONTAL_ALIGNMENT_LEFT, NOTE_WIDTH - NOTE_PAD * 2.0, NOTE_FONT).y
		heights.append(nh)
		total += nh + 3.0
	var nx := box.end.x + 4.0
	var ny := clampf(box.position.y, 2.0, maxf(size.y - total - 2.0, 2.0))
	for i in notes.size():
		var note: Dictionary = notes[i]
		var note_h: float = heights[i]
		var nbox := Rect2(nx, ny, NOTE_WIDTH, note_h)
		draw_rect(nbox, Color(0.03, 0.03, 0.08, 0.97), true)
		draw_rect(nbox, note.color, false, 1.0)
		var ty := ny + NOTE_PAD + font.get_ascent(NOTE_TITLE_FONT)
		draw_string(font, Vector2(nx + NOTE_PAD, ty), String(note.name), HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_TITLE_FONT, note.color)
		draw_multiline_string(font, Vector2(nx + NOTE_PAD, ty + font.get_height(NOTE_TITLE_FONT)), String(note.text),
			HORIZONTAL_ALIGNMENT_LEFT, NOTE_WIDTH - NOTE_PAD * 2.0, NOTE_FONT, -1, Color(0.85, 0.87, 0.93))
		ny += note_h + 3.0

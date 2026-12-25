extends Control
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const GameOptions := preload("res://game_options.gd")
const PowerAlterations := preload("res://player/power_alterations.gd")

## ABILITIES menu for the Options switch "Limit active abilities"
## (GameOptions.ACTIVE_LIMIT).
##
## Top: GameOptions.max_active() ability boxes (Options "Ability boxes"), in
## rows of up to COLS - your active abilities (Stats.active_slots). With
## Options "Ability modifier boxes" on, each box has a smaller MODIFIER box
## under it (Stats.modifier_slots): a power-up there is benched as an ability
## of its own and will change the ability above it instead (effects not
## designed yet - see Stats.get_modifier_for()).
## Below: every power-up kept for the run. Pick a box, then a power-up to put
## it there:
##   - empty box            -> it goes in (switched on for an ability box)
##   - box with something   -> the old one is benched, the new one goes in
##   - power-up already in another box -> the two boxes swap
##   - "Empty this box" (top of the list while picking) -> empties the box
## A modifier box can only be filled once the ability box above it has
## something in it.
## Options "Box types" (on by default): each ability box only takes one kind
## of power-up - primary shot, secondary shot, bubble, jump or stats - shown
## under the box (GameOptions.slot_types(), PlayerPowerUps.POWERUP_CATEGORIES).
## While picking a typed box, power-ups that don't fit are dimmed and can't be
## chosen. Modifier boxes take any type.
## Shortcut: selecting a power-up without picking a box first puts it in the
## first empty ability box, or takes it out of whatever box it's in.
## Changes apply right away.
##
## Opened from:
##   - the pause menu's "Abilities" button (BaseLevel._add_abilities_button())
##   - by itself, "forced", when a newly kept power-up would go over the limit
##     (end-of-level pick in BaseLevel, buying in the shop). Opening it
##     benches whatever doesn't fit in a box (Stats.sync_active_slots()) and
##     points out the new one so the player can swap it in.
## Power-ups picked up during the current level aren't listed - they're
## always on until the level ends.
##
##   - by itself, the first time a power-up is kept (needs_explaining())
##
## The first time it's open with a kept power-up (GameProgress.abilities_hint_seen): two
## explainer boxes, one after another, before the menu can be used, just under the
## ability boxes.
## The first time it opens with modifier boxes (the Modifications permanent
## upgrade - GameProgress.modifier_hint_seen): a third one, under the first
## modifier box. Any key or click moves to the next one.
##
## Keyboard: arrows/WASD to move around the boxes and list, J/Space/Enter to
##           pick, Esc cancels a pick, P (pause) or Esc = DONE.
## Mouse:    click a box, then a power-up. Right-click a box to empty it.
##           Drawn in code like test_powerup_picker.gd.
signal closed

enum Area { SLOTS, LIST, DONE }

const PANEL_W := 240.0
const COLS := 6              # boxes per row
const SLOT_SIZE := 30.0
const SLOT_GAP := 8.0
const SLOTS_TOP := 44.0
const NUM_H := 12.0          # space under an ability box for its number
const MOD_H := 18.0          # modifier box height (same width as SLOT_SIZE)
const ROW_GAP := 8.0         # between rows of boxes
const ROW_HEIGHT := 13.0     # list rows
const INFO_H := 40.0         # description box above DONE
const BUTTON_W := 96.0
const BUTTON_H := 18.0
const EMPTY_ENTRY := ""      # list entry for "Empty this box" while picking
const MOD_COLOR := Color(0.75, 0.6, 1.0)
# Label color under a box, by the type it takes (Options "Box types").
const TYPE_COLORS := {
	"primary": Color(1.0, 0.8, 0.4),
	"secondary": Color(0.85, 0.65, 1.0),
	"bubble": Color(0.5, 0.85, 1.0),
	"jump": Color(0.5, 0.95, 0.6),
	"stats": Color(0.75, 0.78, 0.85),
}

var forced := false
var ids: Array = []          # Stats.run_powerup_ids() when opened
var area := Area.SLOTS
var cell_line := 0           # box cursor: which line of boxes (see _line_info())
var cell_col := 0            #             and which column
var list_cursor := 0         # index into _entries()
var picking_box := -1        # box chosen, waiting for a power-up (-1 = none)
var picking_mod := false     # ...and whether it's the modifier box under it
var scroll := 0              # first list row shown
var _message := ""
var _opened_msec := 0

# ----- first-time explainer boxes -----
const HINT_TEXTS := [
	"In the ability menu you can select which power-ups to equip to your ship. All others become inactive until they are equipped.",
	"You have %d ability boxes, but only certain types of abilities can go in each box. Power-ups that can fit in a power-up slot are highlighted when the slot is selected.",
	"Your slots now have modifier slots. Placing a power-up in the modifier slot modifies the main power-up. The modification is dependent on the color of the power-up placed in the modifier slot.",
]
const HINT_FONT := 6
const HINT_PAD := 5.0
var _hint := -1   # which explainer box is showing (-1 = none)
var _hint_queue: Array = []   # the ones to show this time, in order (index into HINT_TEXTS)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()


func open(is_forced: bool = false) -> void:
	# Cover the whole screen (anchors alone don't size a Control directly
	# under a CanvasLayer).
	position = Vector2.ZERO
	size = get_viewport_rect().size
	forced = is_forced
	var benched: Array = Stats.sync_active_slots()
	ids = Stats.run_powerup_ids()
	area = Area.SLOTS
	cell_line = 0
	cell_col = 0
	list_cursor = 0
	picking_box = -1
	picking_mod = false
	scroll = 0
	_message = ""
	if not benched.is_empty():
		var names: PackedStringArray = []
		for id in benched:
			names.append(String(PlayerPowerUps.get_powerup_by_id(id).get("name", id)))
		_message = "New: %s is off - pick a box to swap it in." % ", ".join(names)
		# Point the list at the (first) new one, ready for a swap.
		list_cursor = maxi(ids.find(benched[0]), 0)
	_opened_msec = Time.get_ticks_msec()
	# First time: the explainer boxes.
	_hint_queue = []
	if needs_explaining():
		_hint_queue.append_array([0, 1])
	if _mods() and not GameProgress.modifier_hint_seen:
		_hint_queue.append(2)
	_hint = _hint_queue[0] if not _hint_queue.is_empty() else -1
	show()
	queue_redraw()


## True until the first two explainer boxes have been shown. They wait until there's a kept
## power-up to equip; then the level (or shop) opens the menu by itself to show them.
func needs_explaining() -> bool:
	return not GameProgress.abilities_hint_seen and GameOptions.is_on(GameOptions.ACTIVE_LIMIT) \
		and not Stats.run_powerup_ids().is_empty()


## Next explainer box (or done - remembered so they never show again).
func _next_hint() -> void:
	var next := _hint_queue.find(_hint) + 1
	if next < _hint_queue.size():
		_hint = _hint_queue[next]
	else:
		_hint = -1
		if _hint_queue.has(0):
			GameProgress.mark_abilities_hint_seen()
		if _hint_queue.has(2):
			GameProgress.mark_modifier_hint_seen()
	queue_redraw()


## Where explainer box `i` points: the first two right under the first row of
## ability boxes (just below their numbers - covering the modifier boxes),
## the third just under the first modifier box.
## Returns [top y of the box, x its little pointer points at].
func _hint_anchor(i: int) -> Array:
	if i == 2:
		var m := _mod_rect(0)
		return [m.end.y + 6.0, m.get_center().x]
	return [_slot_rect(0).end.y + NUM_H, _left() + PANEL_W / 2.0]


func _draw_hint(font: Font) -> void:
	var anchor := _hint_anchor(_hint)
	var top: float = anchor[0]
	var point_x: float = anchor[1]
	var w := PANEL_W - 20.0
	var x := _left() + 10.0
	var text: String = HINT_TEXTS[_hint]
	if "%d" in text:
		text = text % _box_count()
	var text_size: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w - HINT_PAD * 2.0, HINT_FONT)
	var h := text_size.y + HINT_PAD * 2.0 + 9.0
	var gold := Color(1.0, 0.85, 0.35)
	# Little pointer up toward what it's about.
	draw_colored_polygon(PackedVector2Array([Vector2(point_x - 4, top + 1), Vector2(point_x + 4, top + 1), Vector2(point_x, top - 4)]), gold)
	var r := Rect2(x, top, w, h)
	draw_rect(r, Color(0.05, 0.06, 0.14, 0.97), true)
	draw_rect(r, gold, false, 1.0)
	draw_multiline_string(font, Vector2(x + HINT_PAD, top + HINT_PAD + HINT_FONT), text, HORIZONTAL_ALIGNMENT_LEFT, w - HINT_PAD * 2.0, HINT_FONT, -1, Color(0.9, 0.92, 1.0))
	var more := "%d/%d  -  any key or click" % [_hint_queue.find(_hint) + 1, _hint_queue.size()]
	var ms: Vector2 = font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, 5)
	draw_string(font, Vector2(r.end.x - ms.x - HINT_PAD, r.end.y - 3), more, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, gold)


# ----- box grid -----

func _box_count() -> int:
	return GameOptions.max_active()


func _mods() -> bool:
	return GameOptions.modifiers_on()


func _box_rows() -> int:
	return ceili(float(_box_count()) / COLS)


func _lines_per_row() -> int:
	return 2 if _mods() else 1


func _line_count() -> int:
	return _box_rows() * _lines_per_row()


func _line_info(line: int) -> Dictionary:
	"""A line of boxes: which row of boxes it's in, whether it's the
	modifier line, and how many boxes it has."""
	var row := line / _lines_per_row()
	return {"row": row, "mod": _mods() and line % 2 == 1,
		"count": mini(COLS, _box_count() - row * COLS)}


func _cursor_box() -> int:
	return _line_info(cell_line)["row"] * COLS + cell_col


func _cursor_is_mod() -> bool:
	return _line_info(cell_line)["mod"]


func _set_cursor_to(box: int, mod: bool) -> void:
	cell_line = (box / COLS) * _lines_per_row() + (1 if mod and _mods() else 0)
	cell_col = box % COLS


func _row_height() -> float:
	return SLOT_SIZE + NUM_H + (MOD_H if _mods() else 0.0) + ROW_GAP


# ----- layout -----

func _left() -> float:
	return (size.x - PANEL_W) / 2.0


func _slot_rect(box: int) -> Rect2:
	var cols := mini(_box_count(), COLS)
	var total := cols * SLOT_SIZE + (cols - 1) * SLOT_GAP
	var x := _left() + (PANEL_W - total) / 2.0 + (box % COLS) * (SLOT_SIZE + SLOT_GAP)
	var y := SLOTS_TOP + (box / COLS) * _row_height()
	return Rect2(x, y, SLOT_SIZE, SLOT_SIZE)


func _mod_rect(box: int) -> Rect2:
	var r := _slot_rect(box)
	return Rect2(r.position.x, r.end.y + NUM_H, SLOT_SIZE, MOD_H)


func _list_top() -> float:
	# Below the last row of boxes, with room for the "YOUR POWER-UPS" label
	# so it never sits on top of the box numbers.
	var slots_bottom := SLOTS_TOP + _box_rows() * _row_height() - ROW_GAP
	return slots_bottom + 26.0


func _entries() -> Array:
	"""The list rows: every kept power-up, plus "Empty this box" on top
	while picking a box that has something in it."""
	if picking_box >= 0 and _box_id(picking_box, picking_mod) != "":
		return [EMPTY_ENTRY] + ids
	return ids


func _box_id(box: int, mod: bool) -> String:
	var slots: Array = Stats.modifier_slots if mod else Stats.active_slots
	if box < 0 or box >= slots.size():
		return ""
	var id = slots[box]
	return "" if id == null else String(id)


func _visible_rows() -> int:
	var list_bottom := size.y - BUTTON_H - INFO_H - 14.0
	return maxi(int((list_bottom - _list_top()) / ROW_HEIGHT) + 1, 1)


func _row_y(i: int) -> float:
	return _list_top() + (i - scroll) * ROW_HEIGHT


func _row_rect(i: int) -> Rect2:
	return Rect2(_left() + 8, _row_y(i) - 10.0, PANEL_W - 16, ROW_HEIGHT)


func _done_rect() -> Rect2:
	return Rect2(_left() + (PANEL_W - BUTTON_W) / 2.0, size.y - BUTTON_H - 6.0, BUTTON_W, BUTTON_H)


func _keep_cursor_visible() -> void:
	if area != Area.LIST:
		return
	if list_cursor < scroll:
		scroll = list_cursor
	elif list_cursor >= scroll + _visible_rows():
		scroll = list_cursor - _visible_rows() + 1


# ----- input -----

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	# Explainer boxes showing: any key press moves on, nothing else happens.
	if _hint >= 0:
		if event.is_pressed() and not event.is_echo() and not MenuKeys.too_soon(_opened_msec, 200):
			_next_hint()
		get_viewport().set_input_as_handled()
		return
	var count := _entries().size()
	if area == Area.SLOTS and event.is_action_pressed("left"):
		cell_col = wrapi(cell_col - 1, 0, _line_info(cell_line)["count"])
	elif area == Area.SLOTS and event.is_action_pressed("right"):
		cell_col = wrapi(cell_col + 1, 0, _line_info(cell_line)["count"])
	elif event.is_action_pressed("down"):
		match area:
			Area.SLOTS:
				if cell_line + 1 < _line_count():
					cell_line += 1
					cell_col = mini(cell_col, _line_info(cell_line)["count"] - 1)
				elif count > 0:
					area = Area.LIST
					list_cursor = clampi(list_cursor, 0, count - 1)
				else:
					area = Area.DONE
			Area.LIST:
				if list_cursor + 1 < count:
					list_cursor += 1
				else:
					area = Area.DONE
			Area.DONE:
				area = Area.SLOTS
				cell_line = 0
	elif event.is_action_pressed("up"):
		match area:
			Area.SLOTS:
				if cell_line > 0:
					cell_line -= 1
				else:
					area = Area.DONE
			Area.LIST:
				if list_cursor > 0:
					list_cursor -= 1
				else:
					area = Area.SLOTS
					cell_line = _line_count() - 1
					cell_col = mini(cell_col, _line_info(cell_line)["count"] - 1)
			Area.DONE:
				if count > 0:
					area = Area.LIST
					list_cursor = count - 1
				else:
					area = Area.SLOTS
	elif MenuKeys.is_confirm(event):
		if not MenuKeys.too_soon(_opened_msec, 200):
			_confirm()
	elif event.is_action_pressed("ui_cancel") and picking_box >= 0:
		_cancel_pick()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if not MenuKeys.too_soon(_opened_msec, 200):
			_close()
	else:
		return
	_keep_cursor_visible()
	get_viewport().set_input_as_handled()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _hint >= 0:
		if event is InputEventMouseButton and event.pressed:
			_next_hint()
		accept_event()
		return
	if event is InputEventMouseMotion:
		_hover(event.position)
		return
	if not (event is InputEventMouseButton and event.pressed):
		return
	var entries := _entries()
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		scroll = clampi(scroll + 1, 0, maxi(entries.size() - _visible_rows(), 0))
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
		scroll = maxi(scroll - 1, 0)
	elif event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
		var p: Vector2 = event.position
		var right: bool = event.button_index == MOUSE_BUTTON_RIGHT
		for b in _box_count():
			for mod in ([false, true] if _mods() else [false]):
				var rect := _mod_rect(b) if mod else _slot_rect(b)
				if not rect.grow(2.0).has_point(p):
					continue
				area = Area.SLOTS
				_set_cursor_to(b, mod)
				if right:
					_clear_box(b, mod)
				elif picking_box == b and picking_mod == mod:
					_cancel_pick()
				else:
					_confirm()
				accept_event()
				queue_redraw()
				return
		if not right:
			for i in range(scroll, mini(scroll + _visible_rows(), entries.size())):
				if _row_rect(i).has_point(p):
					area = Area.LIST
					list_cursor = i
					_confirm()
					break
			if _done_rect().has_point(p):
				area = Area.DONE
				_confirm()
	accept_event()
	queue_redraw()


func _hover(p: Vector2) -> void:
	"""Mouse over a box or a list row highlights it (like the keyboard
	cursor), so the info line describes it - e.g. a filled modifier box shows
	its power alteration."""
	for b in _box_count():
		for mod in ([false, true] if _mods() else [false]):
			var rect := _mod_rect(b) if mod else _slot_rect(b)
			if rect.grow(2.0).has_point(p):
				if area != Area.SLOTS or _cursor_box() != b or _cursor_is_mod() != mod:
					area = Area.SLOTS
					_set_cursor_to(b, mod)
					queue_redraw()
				return
	var entries := _entries()
	for i in range(scroll, mini(scroll + _visible_rows(), entries.size())):
		if _row_rect(i).has_point(p):
			if area != Area.LIST or list_cursor != i:
				area = Area.LIST
				list_cursor = i
				queue_redraw()
			return


func _confirm() -> void:
	if area == Area.SLOTS:
		_pick_box(_cursor_box(), _cursor_is_mod())
	elif area == Area.LIST:
		_pick_entry(list_cursor)
	else:
		_close()


func _pick_box(box: int, mod: bool) -> void:
	"""Choose this box; next, pick what goes in it."""
	_message = ""
	if ids.is_empty():
		_message = "No power-ups kept for this run yet."
		return
	if mod and _box_id(box, false) == "":
		_message = "Put an ability in box %d first." % (box + 1)
		return
	picking_box = box
	picking_mod = mod
	area = Area.LIST
	var rows := _entries()
	# Start on what's in the box now (or where the list cursor already was).
	var here := _box_id(box, mod)
	if here != "":
		list_cursor = maxi(rows.find(here), 0)
	else:
		list_cursor = clampi(list_cursor, 0, rows.size() - 1)


func _pick_entry(index: int) -> void:
	var rows := _entries()
	if index < 0 or index >= rows.size():
		return
	var id: String = rows[index]
	_message = ""
	if picking_box < 0:
		_quick_toggle(id)
		return
	if picking_mod:
		if id == EMPTY_ENTRY:
			Stats.clear_modifier(picking_box)
		elif _box_id(picking_box, false) == id:
			_message = "An ability can't modify itself."
			return
		else:
			Stats.place_in_modifier(picking_box, id)
	else:
		if id == EMPTY_ENTRY:
			Stats.clear_slot(picking_box)
		elif not PlayerPowerUps.fits_box(id, Stats.slot_type(picking_box)):
			_message = "%s isn't a %s power-up." % [String(PlayerPowerUps.get_powerup_by_id(id).get("name", id)),
				GameOptions.box_type_label(Stats.slot_type(picking_box), false)]
			return
		else:
			Stats.place_in_slot(picking_box, id)
	# Back to the boxes, on the box just filled. The list cursor stays on the
	# same power-up (the "Empty this box" row may have come or gone).
	_set_cursor_to(picking_box, picking_mod)
	picking_box = -1
	picking_mod = false
	area = Area.SLOTS
	list_cursor = maxi(ids.find(id), 0)


func _quick_toggle(id: String) -> void:
	"""Power-up selected without picking a box first."""
	var box: int = Stats.active_slots.find(id)
	if box >= 0:
		Stats.clear_slot(box)
		return
	var mod_box: int = Stats.modifier_slots.find(id)
	if mod_box >= 0:
		Stats.clear_modifier(mod_box)
		return
	var empty: int = Stats.first_free_box_for(id)
	if empty < 0:
		if GameOptions.box_types_on():
			_message = "No free box for it - pick a box first to swap."
		else:
			_message = "All %d boxes full - pick a box first to swap." % _box_count()
		return
	Stats.place_in_slot(empty, id)


func _clear_box(box: int, mod: bool) -> void:
	if mod:
		Stats.clear_modifier(box)
	else:
		Stats.clear_slot(box)
	picking_box = -1
	picking_mod = false
	_message = ""
	list_cursor = clampi(list_cursor, 0, maxi(ids.size() - 1, 0))


func _cancel_pick() -> void:
	var had_empty_row := _entries().size() > ids.size()
	_set_cursor_to(picking_box, picking_mod)
	picking_box = -1
	picking_mod = false
	if had_empty_row:
		list_cursor = maxi(list_cursor - 1, 0)
	area = Area.SLOTS


func _close() -> void:
	# Boxes and "on" always match after any change here, but sync once more
	# in case something was kept while the menu was open.
	Stats.sync_active_slots()
	picking_box = -1
	picking_mod = false
	hide()
	closed.emit()


# ----- drawing -----

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.88))
	var font := ThemeDB.fallback_font
	var dim := Color(0.6, 0.65, 0.75)
	var gold := Color(1.0, 0.85, 0.35)
	var green := Color(0.4, 0.9, 0.55)
	var x0 := _left()
	var on_count := Stats.active_run_count()
	draw_string(font, Vector2(x0 + 10, 16), "ABILITIES", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.85, 0.2))
	draw_string(font, Vector2(x0 + PANEL_W - 62, 16), "ON %d/%d" % [on_count, _box_count()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9, green)
	var sub := "Pick a box, then a power-up to put in it."
	if picking_box >= 0:
		sub = "Now pick a power-up for %s %d (Esc to cancel)." % ["modifier" if picking_mod else "box", picking_box + 1]
	draw_string(font, Vector2(x0 + 10, 28), sub, HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 20, 6, dim)
	if _message != "":
		draw_string(font, Vector2(x0 + 10, 38), _message, HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 20, 6, gold)

	# --- the boxes ---
	for b in _box_count():
		var r := _slot_rect(b)
		_draw_box(font, r, _box_id(b, false), false)
		# Box number and the type it takes ("Any" takes anything) in the gap under it.
		var on_this := (area == Area.SLOTS and _cursor_box() == b) or picking_box == b
		var btype := Stats.slot_type(b)
		var n := str(b + 1)
		var label_color: Color = gold if on_this else dim
		var fs := 6
		if GameOptions.box_types_on():
			n = "%d %s" % [b + 1, GameOptions.box_type_label(btype)]   # "" -> "Any"
			fs = 5
			if not on_this:
				label_color = TYPE_COLORS.get(btype, dim)
		var ns: Vector2 = font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(r.position.x + (r.size.x - ns.x) / 2.0, r.end.y + 9), n,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, label_color)
		_draw_box_cursor(r, b, false, gold)
		if _mods():
			var mr := _mod_rect(b)
			_draw_box(font, mr, _box_id(b, true), true)
			_draw_box_cursor(mr, b, true, gold)

	# --- the list ---
	var rows := _entries()
	var list_top := _list_top()
	draw_string(font, Vector2(x0 + 10, list_top - 13), "YOUR POWER-UPS", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)
	if rows.is_empty():
		draw_string(font, Vector2(x0 + 10, list_top), "No power-ups kept for this run yet.", HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 20, 7, dim)
	for i in range(scroll, mini(scroll + _visible_rows(), rows.size())):
		var id: String = rows[i]
		var y := _row_y(i)
		var selected := area == Area.LIST and list_cursor == i
		# Picking a typed ability box: power-ups that fit it are lit up in the
		# box type's color, ones that don't are dimmed (below).
		var pick_type := Stats.slot_type(picking_box) if picking_box >= 0 and not picking_mod else ""
		var fits_pick := pick_type != "" and id != EMPTY_ENTRY and PlayerPowerUps.fits_box(id, pick_type)
		if fits_pick:
			var tc: Color = TYPE_COLORS.get(pick_type, gold)
			draw_rect(_row_rect(i), Color(tc.r, tc.g, tc.b, 0.16))
			draw_rect(Rect2(_row_rect(i).position, Vector2(2, ROW_HEIGHT)), tc)   # bar on the left edge
		if selected:
			draw_rect(_row_rect(i), Color(1, 1, 1, 0.08))
		if id == EMPTY_ENTRY:
			draw_string(font, Vector2(x0 + 25, y), "- Empty this box -", HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 95, 8,
				gold if selected else dim)
			continue
		var powerup := PlayerPowerUps.get_powerup_by_id(id)
		var box: int = Stats.active_slots.find(id)
		var mod_box: int = Stats.modifier_slots.find(id)
		var accent := PlayerPowerUps.get_accent_color_for_powerup_id(id)
		var swatch := accent if (box >= 0 or fits_pick) else accent.darkened(0.5)
		if pick_type != "" and not fits_pick:
			swatch = accent.darkened(0.75)
		draw_rect(Rect2(x0 + 12, y - 7, 7, 7), swatch, true)
		var placed := box >= 0 or mod_box >= 0
		var text_color := gold if selected else (Color(0.85, 0.87, 0.93) if placed else dim.darkened(0.2))
		# Picking a typed ability box: ones that fit are bright, ones that don't are dimmed.
		if fits_pick and not selected:
			text_color = Color(1, 1, 1)
		elif pick_type != "" and not fits_pick:
			text_color = dim.darkened(0.5)
		draw_string(font, Vector2(x0 + 25, y), powerup.get("name", id), HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 95, 8, text_color)
		var lv := Stats.get_run_powerup_level(id)
		draw_string(font, Vector2(x0 + PANEL_W - 68, y), "LV %d" % lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, PlayerPowerUps.level_color(lv))
		var status := "OFF"
		var status_color := dim
		if box >= 0:
			status = "BOX %d" % (box + 1)
			status_color = green
		elif mod_box >= 0:
			status = "MOD %d" % (mod_box + 1)
			status_color = MOD_COLOR
		draw_string(font, Vector2(x0 + PANEL_W - 40, y), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, status_color)
	# Scroll hints.
	if scroll > 0:
		draw_string(font, Vector2(x0 + PANEL_W / 2.0 - 4, list_top - 11), "^", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)
	if scroll + _visible_rows() < rows.size():
		draw_string(font, Vector2(x0 + PANEL_W / 2.0 - 4, _row_y(scroll + _visible_rows()) + 1), "v", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, dim)

	# --- description of the highlighted box / power-up ---
	var info_top := _done_rect().position.y - INFO_H - 4.0
	draw_rect(Rect2(x0 + 8, info_top, PANEL_W - 16, INFO_H), Color(1, 1, 1, 0.04), true)
	var info := _info_text(rows)
	if info != "":
		draw_multiline_string(font, Vector2(x0 + 12, info_top + 9), info, HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 24, 6, 5, Color(0.8, 0.82, 0.9))

	# --- DONE ---
	var r := _done_rect()
	var done_selected := area == Area.DONE
	var accent_done := Color(0.4, 0.85, 0.55)
	draw_rect(r, Color(0.12, 0.12, 0.06) if done_selected else Color(0.06, 0.07, 0.15), true)
	draw_rect(r, accent_done if done_selected else Color(0.4, 0.42, 0.5, 0.7), false, 2.0 if done_selected else 1.0)
	var label := "> DONE <" if done_selected else "DONE"
	var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	draw_string(font, Vector2(r.position.x + (r.size.x - ts.x) / 2.0, r.position.y + 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
		accent_done if done_selected else Color(0.75, 0.77, 0.85))

	# --- first-time explainer box, on top of everything ---
	if _hint >= 0:
		_draw_hint(font)


func _draw_box(font: Font, r: Rect2, id: String, mod: bool) -> void:
	if id == "":
		draw_rect(r, Color(1, 1, 1, 0.03), true)
		draw_rect(r, (MOD_COLOR.darkened(0.4) if mod else Color(0.4, 0.42, 0.5, 0.8)), false, 1.0)
		var mark := "MOD" if mod else "+"
		var fs := 5 if mod else 9
		var ms: Vector2 = font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(r.position.x + (r.size.x - ms.x) / 2.0, r.position.y + r.size.y / 2.0 + fs / 2.0 - 1.0),
			mark, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MOD_COLOR.darkened(0.3) if mod else Color(0.4, 0.42, 0.5))
		return
	var accent := PlayerPowerUps.get_accent_color_for_powerup_id(id)
	var lv := Stats.get_run_powerup_level(id)
	var pname := String(PlayerPowerUps.get_powerup_by_id(id).get("name", id))
	draw_rect(r, accent.darkened(0.35), true)
	if mod:
		draw_rect(r.grow(-1.0), MOD_COLOR, false, 1.0)
		draw_string(font, Vector2(r.position.x + 2, r.position.y + 8), pname, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 3, 5, Color(1, 1, 1))
		draw_string(font, Vector2(r.position.x + 2, r.end.y - 3), "LV%d" % lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, PlayerPowerUps.level_color(lv))
	else:
		draw_rect(r.grow(-1.0), PlayerPowerUps.level_color(lv), false, 2.0)
		draw_multiline_string(font, Vector2(r.position.x + 3, r.position.y + 9), pname,
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 5, 5, 2, Color(1, 1, 1))
		draw_string(font, Vector2(r.position.x + 3, r.end.y - 3), "LV%d" % lv,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 5, PlayerPowerUps.level_color(lv))


func _draw_box_cursor(r: Rect2, box: int, mod: bool, gold: Color) -> void:
	if picking_box == box and picking_mod == mod:
		draw_rect(r.grow(3.0), gold, false, 2.0)
	elif area == Area.SLOTS and _cursor_box() == box and _cursor_is_mod() == mod:
		draw_rect(r.grow(2.0), Color(1, 1, 1), false, 1.0)


func _info_text(rows: Array) -> String:
	var id := ""
	var mod_of := -1    # set when describing a modifier box
	if area == Area.LIST and list_cursor < rows.size():
		id = rows[list_cursor]
		# Picking a modifier box: show the alteration this power-up would give.
		if picking_box >= 0 and picking_mod and id != EMPTY_ENTRY:
			return "As a modifier: " + PowerAlterations.describe(_box_id(picking_box, false), id)
	elif area == Area.SLOTS:
		var b := _cursor_box()
		if _cursor_is_mod():
			mod_of = b
			id = _box_id(b, true)
			if id == "":
				return "Modifier box: a power-up here alters the ability in box %d (by its color and level) instead of being on by itself." % (b + 1)
			# A filled modifier box describes the ALTERATION, not the power-up in it.
			return PowerAlterations.describe(_box_id(b, false), id)
		else:
			id = _box_id(b, false)
			if id == "":
				var bt := Stats.slot_type(b)
				if bt != "":
					return "Empty %s box - select it to fill it with a %s power-up." % [
						GameOptions.box_type_label(bt, false), GameOptions.box_type_label(bt, false).to_lower()]
				return "Empty Any box - select it to fill it with any power-up."
	if id == "":
		return ""
	var hp := PlayerPowerUps.get_powerup_by_id(id)
	var summary := PlayerPowerUps.get_level_summary(hp, Stats.get_run_powerup_level(id))
	var text: String = String(hp.get("name", id)) + ": " + String(hp.get("description", ""))
	if summary != "":
		text += "  (" + summary + ")"
	if GameOptions.box_types_on():
		var fits: PackedStringArray = []
		for c in PlayerPowerUps.get_categories(id):
			fits.append(GameOptions.box_type_label(c, false))
		fits.append("Any")
		text += "  Fits: " + ", ".join(fits) + " boxes."
	if mod_of >= 0:
		text = "Modifying box %d. " % (mod_of + 1) + text
	return text

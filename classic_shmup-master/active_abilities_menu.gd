extends Control
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const GameOptions := preload("res://game_options.gd")
const PowerAlterations := preload("res://player/power_alterations.gd")

## ABILITIES menu for the Options switch "Limit active abilities"
## (GameOptions.ACTIVE_LIMIT).
##
## Covers the whole window, side panels included (GameShell.add_overlay()):
##
##   ABILITIES
##        ship        PRIMARY SHOT           COLLECTED    PLACED
##     (blown up)  -----[ability ] [MOD]     POWER-UPS        IN
##                    SECONDARY SHOT         the list
##                   -----[ability ] [MOD]   ...
##                      description of whatever is highlighted
##                               DONE
##
## Ship: the player's idle animation. A thin line goes from each box to the part of
## the ship it's for (ANCHORS), in the box type's color; the highlighted box's line
## lights up. Any boxes have no line.
## The part of the ship for the highlighted box / power-up turns red (PARTS).
## A power-up in the list turns every part it could go on red.
## Picking a box zooms in on its part and grows the box over the others. It stays zoomed
## in, whatever is put in it, until Esc / BACK.
## An ability with a working modifier has a border in the modifier's color; it runs around
## the box when the modifier is put in (_draw_modifier_border()).
## Boxes: GameOptions.max_active() ability boxes (Options "Ability boxes") - your
## active abilities (Stats.active_slots). With Options "Ability modifier boxes" on,
## each box has a smaller MODIFIER box next to it (Stats.modifier_slots): a power-up
## there is benched as an ability of its own and changes the ability in the box
## instead (see Stats.get_modifier_for()).
## List: every power-up kept for the run. Pick a box, then a power-up to put
## it there:
##   - empty box            -> it goes in (switched on for an ability box)
##   - box with something   -> the old one is benched, the new one goes in
##   - power-up already in another box -> the two boxes swap
##   - "Empty this box" (top of the list while picking) -> empties the box
## A modifier box can only be filled once the ability box next to it has
## something in it.
## Options "Box types" (on by default): each ability box only takes one kind
## of power-up - primary shot, secondary shot, bubble, jump or stats - shown
## above the box (GameOptions.slot_types(), PlayerPowerUps.POWERUP_CATEGORIES).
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
## first ability box.
## The first time it opens with modifier boxes (the Modifications permanent
## upgrade - GameProgress.modifier_hint_seen): a third one, under the first
## modifier box. Any key or click moves to the next one.
##
## Keyboard: up/down through the boxes, right to the modifier box / the list, left
##           back again, J/Space/Enter to pick, P (pause) or Esc = DONE. Zoomed in: left goes from the list
##           to the big box(es), left again / Esc zooms back out.
## Mouse:    click a box, then a power-up. Right-click a box to empty it.
##           Drawn in code like test_powerup_picker.gd.
##
## Box titles and list headings are in capitals and bigger than the power-up names.
## The boxes have a power-up's short description. Zoomed in, the text at the bottom is the
## detailed one (PlayerPowerUps.get_details()) while the mouse / keyboard is on a filled
## big box, or on the row of the power-up that's in it.
signal closed

const PowerupInfo := preload("res://powerup_info.gd")   # draws the detailed text

enum Area { SLOTS, LIST, DONE }

# Layout, in the 480x320 the menu is designed for. Wider windows give the extra room to
# the ship and the list.
const MIN_W := 480.0
const MAX_W := 600.0
const DESIGN_H := 320.0
const TOP := 14.0            # boxes and list start here...
const BOTTOM := 246.0        # ...and end here
const SHIP_TOP := 34.0
const SHIP_W := 205.0        # room for the ship on the left
const SHIP_BOTTOM := 300.0
const BOXES_W := 120.0       # the column of boxes (modifier boxes included)
const COLUMN_GAP := 14.0
const MAX_ROWS := 7          # more boxes than this go in two columns
const ROW_PITCH := 47.0      # most a row of boxes takes up (less with a lot of them)
const LABEL_H := 15.0        # a box's title, above it
const TITLE_FONT := 9        # box titles and list headings: bigger than the power-up names
const TITLE_FONT_BIG := 12   # a box title while zoomed in
const MOD_W := 0.34          # modifier box, share of a box's width
const LIST_LABEL_H := 25.0
const LIST_ROW_H := 19.0
const INFO_H := 42.0         # description box above DONE
const BUTTON_W := 96.0
const BUTTON_H := 18.0

# The ship: idle animation frames, the part of a frame that has art in it, and where on
# it each box type points (all in the frame's own pixels, 278x298).
const SHIP_FRAMES := preload("res://player/anim/player_ship_frames.tres")
const SHIP_ANIM := &"idle"
const SHIP_ART := Rect2(22, 12, 233, 255)
const ANCHORS := {
	"primary": Vector2(174, 38),     # front
	"secondary": Vector2(216, 66),   # side
	"bubble": Vector2(138, 62),      # center
	"jump": Vector2(214, 165),       # leg
	"stats": Vector2(138, 128),      # back
}
# The armor plates that turn red for each box type: outlines in frame pixels, along the
# black lines of the art. Parts in MIRRORED_PARTS also get the same plates on the other side.
const PARTS := {
	"primary": [[Vector2(155, 18), Vector2(175, 23), Vector2(190, 31), Vector2(198, 39), Vector2(193, 55), Vector2(191, 71), Vector2(159, 70), Vector2(157, 60), Vector2(152, 44), Vector2(152, 32)]],
	"secondary": [
		[Vector2(198, 38), Vector2(212, 42), Vector2(227, 58), Vector2(226, 74), Vector2(191, 71), Vector2(193, 55)],
		[Vector2(225, 83), Vector2(226, 92), Vector2(216, 112), Vector2(202, 121), Vector2(198, 120), Vector2(191, 98), Vector2(206, 94)],
	],
	"bubble": [[Vector2(120, 18), Vector2(138, 15), Vector2(155, 18), Vector2(152, 32), Vector2(152, 44), Vector2(157, 60), Vector2(159, 72), Vector2(154, 89), Vector2(138, 88), Vector2(122, 89), Vector2(118, 72), Vector2(119, 60), Vector2(124, 44), Vector2(124, 32)]],
	"jump": [[Vector2(209, 117), Vector2(219, 128), Vector2(226, 150), Vector2(229, 180), Vector2(230, 206), Vector2(209, 207), Vector2(198, 175), Vector2(193, 158), Vector2(189, 137)]],
	"stats": [[Vector2(122, 90), Vector2(138, 88), Vector2(154, 90), Vector2(168, 95), Vector2(191, 98), Vector2(199, 123), Vector2(181, 135), Vector2(153, 145), Vector2(149, 146), Vector2(127, 146), Vector2(123, 145), Vector2(95, 135), Vector2(77, 123), Vector2(85, 98), Vector2(108, 95)]],
}
const MIRRORED_PARTS := ["primary", "secondary", "jump"]
const MIRROR_X := 276.0      # x on the other side = this - x
const PART_RED := Color(1.6, 0.2, 0.18)   # multiplies the art, so the black lines stay
# What the zoom frames for each box type (frame pixels), and how long it takes.
const ZOOM_ON := {
	"primary": Rect2(76, 8, 124, 68),
	"secondary": Rect2(180, 34, 56, 92),
	"bubble": Rect2(108, 8, 60, 88),
	"jump": Rect2(180, 112, 60, 100),
	"stats": Rect2(74, 84, 128, 66),
}
const ZOOM_TIME := 0.28
const BORDER_TIME := 0.75    # a new modifier's border: runs around the ability...
const BORDER_RUN := 0.65     # ...for this share of it, then flashes
const BACKGROUND := Color(0.02, 0.02, 0.05)
const LINE_LEAD := 9.0       # px a line goes straight out of its box before turning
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
var cursor_box := 0          # box cursor
var cursor_mod := false      # ...on its modifier box
var list_cursor := 0         # index into _entries()
var picking_box := -1        # box chosen, waiting for a power-up (-1 = none)
var picking_mod := false     # ...and whether it's its modifier box
var scroll := 0              # first list row shown
var _message := ""           # shown at the bottom instead of the description, until the next move
var _new_ids: Array = []      # power-ups that just came in without a free box ("NEW" in the list)
var _hover_big := -1          # zoomed in: the big box the mouse is on (0 ability, 1 modifier, -1 none)
var _opened_msec := 0
var _zoom := 0.0             # 0 = whole ship and all boxes, 1 = zoomed in on one
var _zoom_box := 0           # the box it's for (kept while zooming back out)
var _zoom_part := ""         # and the part of the ship ("" = the ship stays as it is)
var _border := 1.0           # the new modifier border on _zoom_box: 0 = just put in, 1 = done
var _border_old := Color.TRANSPARENT   # the border it had before that
var _ship_view: Control      # draws the ship, cut off at the edges of its space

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
	# Behind everything drawn in _draw(): the background, then the ship.
	var bg := ColorRect.new()
	bg.color = BACKGROUND
	bg.show_behind_parent = true
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ship_view = Control.new()
	_ship_view.clip_contents = true
	_ship_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # smooth when blown up
	_ship_view.show_behind_parent = true
	_ship_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ship_view.draw.connect(_draw_ship)
	add_child(_ship_view)
	hide()
	get_viewport().size_changed.connect(_cover_window)


func _cover_window() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	var room := _ship_room()
	_ship_view.position = room.position
	_ship_view.size = room.size
	queue_redraw()


# Keeps the ship animating, and zooms in / out.
func _process(delta: float) -> void:
	if visible:
		_zoom = move_toward(_zoom, 1.0 if picking_box >= 0 else 0.0, delta / ZOOM_TIME)
		_border = move_toward(_border, 1.0, delta / BORDER_TIME)
		queue_redraw()
		_ship_view.queue_redraw()


func open(is_forced: bool = false) -> void:
	_cover_window()
	forced = is_forced
	var benched: Array = Stats.sync_active_slots()
	ids = Stats.run_powerup_ids()
	area = Area.SLOTS
	cursor_box = 0
	cursor_mod = false
	list_cursor = 0
	picking_box = -1
	picking_mod = false
	_zoom = 0.0
	_border = 1.0
	scroll = 0
	_message = ""
	_new_ids = benched
	_hover_big = -1
	if not benched.is_empty():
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


## Where explainer box `i` points: the first two right under the first ability box, the
## third under the first modifier box.
## Returns [top y of the box, x its little pointer points at].
func _hint_anchor(i: int) -> Array:
	var r := _mod_rect(0) if i == 2 else _slot_rect(0)
	return [r.end.y + 6.0, r.get_center().x]


func _draw_hint(font: Font) -> void:
	var anchor := _hint_anchor(_hint)
	var top: float = anchor[0]
	var point_x: float = anchor[1]
	var w := 220.0
	var x := clampf(point_x - w / 2.0, _origin().x + 10.0, _origin().x + _width() - w - 10.0)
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


# ----- boxes -----

func _box_count() -> int:
	return GameOptions.max_active()


func _mods() -> bool:
	return GameOptions.modifiers_on()


## A power-up's name in this menu: the box already says that it's a secondary shot.
func _name(id: String) -> String:
	return String(PlayerPowerUps.get_powerup_by_id(id).get("name", id)).trim_prefix("Secondary Shot: ")


## A box's title: its type, with a number only if there's more than one like it.
func _box_title(box: int) -> String:
	if not GameOptions.box_types_on():
		return "BOX %d" % (box + 1)
	var type := Stats.slot_type(box)
	var same := 0
	var nth := 0
	for b in _box_count():
		if Stats.slot_type(b) == type:
			same += 1
			if b <= box:
				nth += 1
	var title := GameOptions.box_type_label(type, false).to_upper()   # "" -> "ANY"
	return title if same == 1 else "%s %d" % [title, nth]


func _set_cursor_to(box: int, mod: bool) -> void:
	cursor_box = box
	cursor_mod = mod and _mods()


# ----- layout -----

func _width() -> float:
	return clampf(size.x, MIN_W, MAX_W)


func _origin() -> Vector2:
	return ((size - Vector2(_width(), DESIGN_H)) / 2.0).floor()


## The space for the ship, on the left.
func _ship_room() -> Rect2:
	return Rect2(_origin() + Vector2(8, SHIP_TOP), Vector2(SHIP_W + (_width() - MIN_W) * 0.5 - 8.0, SHIP_BOTTOM - SHIP_TOP))


## `part` of the ship (frame pixels), as big as fits in its space and centered: where that
## puts the whole of the ship's art.
func _ship_rect_for(part: Rect2) -> Rect2:
	var room := _ship_room()
	var s := minf(room.size.x / part.size.x, room.size.y / part.size.y)
	return Rect2(room.get_center() - (part.get_center() - SHIP_ART.position) * s, SHIP_ART.size * s)


## The zoom, eased.
func _zoomed() -> float:
	return smoothstep(0.0, 1.0, _zoom)


## Where the ship's art is right now.
func _ship_rect() -> Rect2:
	var whole := _ship_rect_for(SHIP_ART)
	if _zoom_part == "":
		return whole
	var close := _ship_rect_for(ZOOM_ON[_zoom_part])
	return Rect2(whole.position.lerp(close.position, _zoomed()), whole.size.lerp(close.size, _zoomed()))


## A point on the ship, from the frame's pixels to the screen.
func _on_ship(p: Vector2) -> Vector2:
	var r := _ship_rect()
	return r.position + (p - SHIP_ART.position) * (r.size.x / SHIP_ART.size.x)


func _boxes_x() -> float:
	return _origin().x + SHIP_W + (_width() - MIN_W) * 0.5 + COLUMN_GAP


func _box_columns() -> int:
	return 1 if _box_count() <= MAX_ROWS else 2


## The whole space of a box: label on top, ability box, modifier box.
func _cell_rect(box: int) -> Rect2:
	var cols := _box_columns()
	var rows := ceili(float(_box_count()) / cols)
	var pitch := minf((BOTTOM - TOP) / rows, ROW_PITCH)
	var w := (BOXES_W - 6.0 * (cols - 1)) / cols
	return Rect2(_boxes_x() + (box / rows) * (w + 6.0), _origin().y + TOP + (box % rows) * pitch, w, pitch - 4.0)


func _slot_rect(box: int) -> Rect2:
	var c := _cell_rect(box)
	var w := c.size.x * (1.0 - MOD_W) - 4.0 if _mods() else c.size.x
	return Rect2(c.position.x, c.position.y + LABEL_H, w, c.size.y - LABEL_H)


func _mod_rect(box: int) -> Rect2:
	var c := _cell_rect(box)
	var w := c.size.x * MOD_W
	return Rect2(c.end.x - w, c.position.y + LABEL_H, w, c.size.y - LABEL_H)


## A box while it's zoomed in on: it takes up the whole column, with its modifier box
## at the bottom.
func _big_rect(mod: bool) -> Rect2:
	var top := _origin().y + TOP + LABEL_H
	var h := BOTTOM - TOP - LABEL_H - 4.0
	if not _mods():
		return Rect2(_boxes_x(), top, BOXES_W, h)
	var mod_h := h * 0.41
	if mod:
		return Rect2(_boxes_x(), top + h - mod_h, BOXES_W, mod_h)
	return Rect2(_boxes_x(), top, BOXES_W, h - mod_h - 9.0)


## Where a box is drawn right now, zoom included.
func _box_rect(box: int, mod: bool) -> Rect2:
	var r := _mod_rect(box) if mod else _slot_rect(box)
	if box != _zoom_box or _zoom <= 0.0:
		return r
	var big := _big_rect(mod)
	return Rect2(r.position.lerp(big.position, _zoomed()), r.size.lerp(big.size, _zoomed()))


func _list_rect() -> Rect2:
	var x := _boxes_x() + BOXES_W + COLUMN_GAP
	return Rect2(x, _origin().y + TOP, _origin().x + _width() - 10.0 - x, BOTTOM - TOP)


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
	return maxi(int((_list_rect().size.y - LIST_LABEL_H) / LIST_ROW_H), 1)


func _row_rect(i: int) -> Rect2:
	var l := _list_rect()
	return Rect2(l.position.x, l.position.y + LIST_LABEL_H + (i - scroll) * LIST_ROW_H, l.size.x, LIST_ROW_H - 1.0)


func _info_rect() -> Rect2:
	return Rect2(_boxes_x(), _origin().y + BOTTOM + 6.0, _list_rect().end.x - _boxes_x(), INFO_H)


func _done_rect() -> Rect2:
	var info := _info_rect()
	return Rect2(info.get_center().x - BUTTON_W / 2.0, info.end.y + 5.0, BUTTON_W, BUTTON_H)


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
	if event.is_pressed():
		_message = ""
		_hover_big = -1
	if event.is_action_pressed("left"):
		match area:
			Area.SLOTS:
				if picking_box >= 0:
					_cancel_pick()
				cursor_mod = false
			Area.LIST:
				if picking_box >= 0 and not _mods():
					_cancel_pick()
				elif picking_box >= 0:
					_set_cursor_to(picking_box, picking_mod)   # to the big boxes
				area = Area.SLOTS
	elif event.is_action_pressed("right"):
		if area == Area.SLOTS:
			if picking_box >= 0:
				_confirm()
			elif _mods() and not cursor_mod:
				cursor_mod = true
			elif count > 0:
				area = Area.LIST
				list_cursor = clampi(list_cursor, 0, count - 1)
	elif event.is_action_pressed("down"):
		match area:
			Area.SLOTS:
				if picking_box >= 0:
					if cursor_mod or not _switch_pick(true):
						area = Area.DONE
				elif cursor_box + 1 < _box_count():
					cursor_box += 1
				else:
					area = Area.DONE
			Area.LIST:
				if list_cursor + 1 < count:
					list_cursor += 1
				else:
					area = Area.DONE
			Area.DONE:
				if picking_box >= 0:
					area = Area.LIST
					list_cursor = 0
				else:
					area = Area.SLOTS
					cursor_box = 0
	elif event.is_action_pressed("up"):
		match area:
			Area.SLOTS:
				if picking_box >= 0:
					_switch_pick(false)
				elif cursor_box > 0:
					cursor_box -= 1
				else:
					area = Area.DONE
			Area.LIST:
				if list_cursor > 0:
					list_cursor -= 1
			Area.DONE:
				if picking_box >= 0:
					area = Area.LIST
					list_cursor = count - 1
				else:
					area = Area.SLOTS
					cursor_box = _box_count() - 1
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
			if picking_box >= 0 and b != picking_box:
				continue   # hidden behind the big one
			for mod in ([false, true] if _mods() else [false]):
				if not _box_rect(b, mod).grow(2.0).has_point(p):
					continue
				area = Area.SLOTS
				_set_cursor_to(b, mod)
				if right:
					_clear_box(b, mod)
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
	var was := _hover_big
	_hover_big = -1
	if picking_box >= 0:
		for i in (2 if _mods() else 1):
			if _box_rect(picking_box, i == 1).has_point(p):
				_hover_big = i
	if _hover_big != was:
		_message = ""
	for b in _box_count():
		if picking_box >= 0:
			break   # only the list then, and which big box it's on (for the text)
		for mod in ([false, true] if _mods() else [false]):
			if _box_rect(b, mod).grow(2.0).has_point(p):
				if area != Area.SLOTS or cursor_box != b or cursor_mod != mod:
					area = Area.SLOTS
					_message = ""
					_set_cursor_to(b, mod)
					queue_redraw()
				return
	var entries := _entries()
	for i in range(scroll, mini(scroll + _visible_rows(), entries.size())):
		if _row_rect(i).has_point(p):
			if area != Area.LIST or list_cursor != i:
				area = Area.LIST
				_message = ""
				list_cursor = i
				queue_redraw()
			return


func _confirm() -> void:
	if area == Area.SLOTS:
		_pick_box(cursor_box, cursor_mod)
	elif area == Area.LIST:
		_pick_entry(list_cursor)
	elif picking_box >= 0:
		_cancel_pick()   # the button says BACK
	else:
		_close()


func _pick_box(box: int, mod: bool) -> void:
	"""Choose this box; next, pick what goes in it."""
	_message = ""
	if ids.is_empty():
		_message = "No power-ups kept for this run yet."
		return
	if mod and _box_id(box, false) == "":
		_message = "Put an ability in this box first."
		return
	if _zoom_box != box:
		_zoom = 0.0   # still zooming out of another one
	_zoom_box = box
	_zoom_part = _part_for_box(box)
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


## Zoomed in: go to the modifier box / the ability box of the same box. False if it can't
## be filled yet (no ability to modify).
func _switch_pick(mod: bool) -> bool:
	if mod and _box_id(picking_box, false) == "":
		return false
	picking_mod = mod
	cursor_mod = mod
	list_cursor = maxi(_entries().find(_box_id(picking_box, mod)), 0)
	return true


func _pick_entry(index: int) -> void:
	var rows := _entries()
	if index < 0 or index >= rows.size():
		return
	var id: String = rows[index]
	_message = ""
	if picking_box < 0:
		_quick_toggle(id)
		return
	if id != EMPTY_ENTRY and id == _box_id(picking_box, picking_mod):
		return   # already in there
	if picking_mod:
		if id == EMPTY_ENTRY:
			Stats.clear_modifier(picking_box)
		elif _box_id(picking_box, false) == id:
			_message = "An ability can't modify itself."
			return
		else:
			_border_old = _modifier_color(picking_box)
			Stats.place_in_modifier(picking_box, id)
			_border = 0.0 if _modifier_color(picking_box) != Color.TRANSPARENT else 1.0
	else:
		if id == EMPTY_ENTRY:
			Stats.clear_slot(picking_box)
		elif not PlayerPowerUps.fits_box(id, Stats.slot_type(picking_box)):
			_message = "%s doesn't go in a %s box." % [_name(id),
				GameOptions.box_type_label(Stats.slot_type(picking_box), false).to_lower()]
			return
		else:
			Stats.place_in_slot(picking_box, id)
	# Stays zoomed in on the box. The list cursor stays on the same power-up (the "Empty
	# this box" row may have come or gone).
	list_cursor = maxi(_entries().find(id), 0)
	_zoom_part = _part_for_box(picking_box)   # (an Any box goes by what's in it)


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
	_message = ""
	if picking_box >= 0 and _box_id(picking_box, false) == "":
		picking_mod = false   # nothing left to modify
	_set_cursor_to(box, picking_mod if picking_box >= 0 else mod)
	list_cursor = clampi(list_cursor, 0, maxi(_entries().size() - 1, 0))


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

const DIM_TEXT := Color(0.6, 0.65, 0.75)
const HEADING := Color(0.8, 0.84, 0.95)
const GOLD := Color(1.0, 0.85, 0.35)
const GREEN := Color(0.4, 0.9, 0.55)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var o := _origin()
	draw_string(font, o + Vector2(12, 20), "ABILITIES", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.85, 0.2))

	var x := _boxes_x()
	var zoomed := _zoomed()
	if zoomed > 0.0 and _zoom_part != "":   # a frame around the close-up
		draw_rect(_ship_room(), Color(TYPE_COLORS[_zoom_part], 0.5 * zoomed), false, 1.0)
	for b in _box_count():
		if not _lit(b):
			_draw_line_to_ship(b)
	for b in _box_count():
		if zoomed <= 0.0 or b != _zoom_box:
			_draw_cell(font, b)
	if zoomed > 0.0:
		# The other boxes fade out, and the chosen one grows over them.
		draw_rect(Rect2(x - 5.0, o.y + TOP - 4.0, BOXES_W + 10.0, BOTTOM - TOP + 6.0), Color(BACKGROUND, minf(zoomed * 1.6, 1.0)))
	for b in _box_count():   # the highlighted line over the others
		if _lit(b):
			_draw_line_to_ship(b)
	if zoomed > 0.0:
		_draw_cell(font, _zoom_box)
	_draw_list(font)
	_draw_info(font)
	_draw_done(font)

	# --- first-time explainer box, on top of everything ---
	if _hint >= 0:
		_draw_hint(font)


## Draws on _ship_view, not on the menu itself.
func _draw_ship() -> void:
	var frame := int(Time.get_ticks_msec() / 1000.0 * SHIP_FRAMES.get_animation_speed(SHIP_ANIM)) % SHIP_FRAMES.get_frame_count(SHIP_ANIM)
	var texture: AtlasTexture = SHIP_FRAMES.get_frame_texture(SHIP_ANIM, frame)
	var rect := _ship_rect()
	rect.position -= _ship_view.position
	_ship_view.draw_texture_rect_region(texture, rect, SHIP_ART)
	# The highlighted parts: the same art again, in red, cut to their plates.
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
	var red := Color(PART_RED.r * pulse, PART_RED.g, PART_RED.b)
	var sheet_size := texture.atlas.get_size()
	for part in _red_parts():
		for plate in PARTS[part]:
			for mirrored in ([false, true] if part in MIRRORED_PARTS else [false]):
				var points := PackedVector2Array()
				var uvs := PackedVector2Array()
				for p: Vector2 in plate:
					if mirrored:
						p.x = MIRROR_X - p.x
					points.append(rect.position + (p - SHIP_ART.position) * (rect.size.x / SHIP_ART.size.x))
					uvs.append((texture.region.position + p) / sheet_size)
				_ship_view.draw_colored_polygon(points, red, uvs, texture.atlas)


## The part of the ship for a power-up: the first type of box it fits, Stats last (nearly
## everything fits there).
func _part_for_powerup(id: String) -> String:
	for type in PlayerPowerUps.get_categories(id):
		if type != "stats" and PARTS.has(type):
			return type
	return "stats" if id != "" else ""


## The part for a box: its type, or for an Any box whatever is in it.
func _part_for_box(box: int) -> String:
	var type := Stats.slot_type(box)
	return type if PARTS.has(type) else _part_for_powerup(_box_id(box, false))


## The parts of the ship to show in red right now.
func _red_parts() -> Array:
	if picking_box >= 0:
		return [_zoom_part] if _zoom_part != "" else []
	if area == Area.SLOTS:
		var part := _part_for_box(cursor_box)
		return [part] if part != "" else []
	var id := _list_id()
	if id == "":
		return []
	# Everywhere it could go: the part of each box it fits in.
	var parts: Array = []
	for b in _box_count():
		var type := Stats.slot_type(b)
		if PARTS.has(type) and not parts.has(type) and PlayerPowerUps.fits_box(id, type):
			parts.append(type)
	return parts if not parts.is_empty() else [_part_for_powerup(id)]   # (only Any boxes)


## The power-up highlighted in the list while no box is picked ("" = none).
func _list_id() -> String:
	return ids[list_cursor] if picking_box < 0 and area == Area.LIST and list_cursor < ids.size() else ""


## Is this the box the player is on (or filling), or one the power-up highlighted in the
## list could go in?
func _lit(box: int) -> bool:
	var id := _list_id()
	if id != "":
		return PlayerPowerUps.fits_box(id, Stats.slot_type(box))
	return picking_box == box or (picking_box < 0 and area == Area.SLOTS and cursor_box == box)


func _box_color(box: int) -> Color:
	return TYPE_COLORS.get(Stats.slot_type(box), DIM_TEXT)


func _draw_line_to_ship(box: int) -> void:
	var type := Stats.slot_type(box)
	if not ANCHORS.has(type) or _slot_rect(box).position.x > _boxes_x() + 1.0:
		return   # an Any box, or in the second column
	var lit := _lit(box)
	var color := _box_color(box)
	if not lit:
		color = color.darkened(0.15)
	var fade := 1.0
	if box != _zoom_box:
		fade = 1.0 - minf(_zoomed() * 2.0, 1.0)
	if fade <= 0.0:
		return
	var r := _box_rect(box, false)
	var start := Vector2(r.position.x, r.get_center().y)
	var spot := _on_ship(ANCHORS[type])
	var points := PackedVector2Array([start, start - Vector2(LINE_LEAD, 0), spot])
	# Dark underneath, so it stands out on the ship too.
	color.a = fade
	draw_polyline(points, Color(BACKGROUND, 0.8 * fade), 3.0 if lit else 2.2, true)
	draw_polyline(points, color, 1.5 if lit else 0.8, true)
	var dot := 3.5 + sin(Time.get_ticks_msec() * 0.008) * 0.8 if lit else 2.4
	draw_circle(spot, dot + 1.2, Color(BACKGROUND, 0.9 * fade), true, -1.0, true)
	draw_circle(spot, dot, color, true, -1.0, true)


func _draw_cell(font: Font, box: int) -> void:
	var r := _box_rect(box, false)
	var big := _zoomed() if box == _zoom_box else 0.0
	var title := _box_title(box)
	var title_w := lerpf(_cell_rect(box).size.x, BOXES_W, big)
	draw_string(font, Vector2(r.position.x, r.position.y - lerpf(5.0, 6.0, big)), title, HORIZONTAL_ALIGNMENT_LEFT, -1,
		PlayerPowerUps.fit_font_size(title.replace(" ", "_"), title_w, roundi(lerpf(TITLE_FONT, TITLE_FONT_BIG, big)), 5),
		GOLD if _lit(box) else _box_color(box))
	_draw_box(font, r, _box_id(box, false), false, _box_color(box), big)
	_draw_modifier_border(r, box, big)
	_draw_box_cursor(r, box, false)
	if _mods():
		var mr := _box_rect(box, true)
		_draw_box(font, mr, _box_id(box, true), true, MOD_COLOR, big, _box_id(box, false))
		_draw_box_cursor(mr, box, true)


## The color of the modifier working on a box's ability (transparent = none).
func _modifier_color(box: int) -> Color:
	var id := _box_id(box, true)
	if id == "" or not _modifier_works(_box_id(box, false), id):
		return Color.TRANSPARENT
	var color := PlayerPowerUps.get_accent_color_for_powerup_id(id)
	return color.lightened(0.35) if color.get_luminance() < 0.45 else color   # gray shows up better lighter


## The border an ability gets from its modifier. Just put in: it starts at the modifier
## box, runs around the ability both ways, and flashes when it's all the way around.
func _draw_modifier_border(r: Rect2, box: int, big: float) -> void:
	var color := _modifier_color(box)
	if color == Color.TRANSPARENT:
		return
	var width := lerpf(2.0, 3.5, big)
	var line := r.grow(-width / 2.0 + 2.5 * big)   # further out when it's thick, clear of the text
	if box != _zoom_box or _border >= 1.0:
		draw_rect(line, color, false, width)
		return
	if _border >= BORDER_RUN:
		var flash := (_border - BORDER_RUN) / (1.0 - BORDER_RUN)
		draw_rect(r, Color(color, 0.45 * (1.0 - flash)), true)
		draw_rect(line, color.lerp(Color.WHITE, 1.0 - flash), false, width)
		draw_rect(r.grow(8.0 * flash), Color(color, 1.0 - flash), false, 2.0)
		return
	if _border_old != Color.TRANSPARENT:
		draw_rect(line, _border_old, false, width)
	var left := _border / BORDER_RUN * (line.size.x + line.size.y)   # half the way around
	var side := line.size.x / 2.0
	for dir: float in [-1.0, 1.0]:
		var at := Vector2(line.get_center().x, line.end.y)
		var points := PackedVector2Array([at])
		var todo := left
		for step: Vector2 in [Vector2(dir * side, 0), Vector2(0, -line.size.y), Vector2(-dir * side, 0)]:
			var go := minf(todo, step.length())
			at += step.normalized() * go
			points.append(at)
			todo -= go
			if todo <= 0.0:
				break
		draw_polyline(points, color, width)
		draw_circle(at, width * 1.6, Color(color, 0.5), true, -1.0, true)
		draw_circle(at, width * 0.9, Color.WHITE, true, -1.0, true)


## `big`: 0 = normal size, 1 = zoomed in on (bigger text, and what it does). `modifies`:
## for a modifier box, the power-up it changes - the box shows what the modifier does to
## it ("Booming Beam"), not the name of the power-up in it.
func _draw_box(font: Font, r: Rect2, id: String, mod: bool, color: Color, big := 0.0, modifies := "") -> void:
	if id == "":
		draw_rect(r, Color(1, 1, 1, 0.03), true)
		draw_rect(r, color.darkened(0.45), false, 1.0)
		draw_string(font, Vector2(r.position.x, r.get_center().y + 3.0), "MOD" if mod else "+",
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(lerpf(6 if mod else 10, 12 if mod else 22, big)), color.darkened(0.3))
		return
	var lv := Stats.get_run_powerup_level(id)
	var powerup_name := _name(id)
	var pname := powerup_name
	var works := not mod or _modifier_works(modifies, id)
	if mod:
		pname = String(PowerAlterations.lookup(modifies, id)["name"]) if works else "No effect"
	draw_rect(r, PlayerPowerUps.get_accent_color_for_powerup_id(id).darkened(0.62), true)
	draw_rect(r.grow(-0.75), MOD_COLOR if mod else PlayerPowerUps.level_color(lv), false, 1.5)
	# As big as fits: every word on one line, and the whole name in the room above the level.
	var w := r.size.x - 8.0
	var room := lerpf(r.size.y - 11.0, minf(r.size.y - 11.0, 34.0), big)
	var fs := PlayerPowerUps.fit_font_size(pname, w, int(lerpf(7 if mod else 8, 9 if mod else 10, big)), 3)
	while fs > 3 and font.get_multiline_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y > room:
		fs -= 1
	draw_multiline_string(font, Vector2(r.position.x + 4, r.position.y + 2.5 + font.get_ascent(fs)), pname,
		HORIZONTAL_ALIGNMENT_LEFT, w, fs, maxi(int(room / font.get_height(fs)), 1), Color(1, 1, 1) if works else DIM_TEXT)
	draw_string(font, Vector2(r.position.x + 4, r.end.y - 3.5), "LV%d" % lv, HORIZONTAL_ALIGNMENT_LEFT, -1, int(lerpf(5, 7, big)), PlayerPowerUps.level_color(lv).lightened(0.35))
	if big < 0.7:
		return
	# What it does, between the name and the level.
	var about := _describe(id)
	if mod:   # the title already has the alteration's name
		about = "From %s. %s" % [powerup_name, PowerAlterations.describe(modifies, id)]
	var top := r.position.y + 6.0 + font.get_multiline_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y
	var space := r.end.y - 13.0 - top
	var afs := 7
	while afs > 4 and font.get_multiline_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, w, afs).y > space:
		afs -= 1
	draw_multiline_string(font, Vector2(r.position.x + 4, top + font.get_ascent(afs)), about, HORIZONTAL_ALIGNMENT_LEFT, w, afs,
		maxi(int(space / font.get_height(afs)), 1), Color(0.85, 0.87, 0.93, (big - 0.7) / 0.3))


func _draw_box_cursor(r: Rect2, box: int, mod: bool) -> void:
	if picking_box == box and picking_mod == mod:
		# White, not gold: a yellow modifier's border would look the same. Thicker while the
		# keyboard is on the big boxes instead of the list.
		draw_rect(r.grow(3.5), Color(1, 1, 1), false, 2.0 if area == Area.SLOTS else 1.0)
	elif area == Area.SLOTS and cursor_box == box and cursor_mod == mod:
		draw_rect(r.grow(2.0), Color(1, 1, 1), false, 1.0)


func _draw_list(font: Font) -> void:
	var rows := _entries()
	var l := _list_rect()
	for i in 2:   # two short lines each: the column is narrow
		draw_string(font, Vector2(l.position.x, l.position.y + 8.5 + i * 11.0), ["COLLECTED", "POWER-UPS"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT, HEADING)
		draw_string(font, Vector2(l.position.x, l.position.y + 8.5 + i * 11.0), ["PLACED", "IN"][i], HORIZONTAL_ALIGNMENT_RIGHT, l.size.x - 3.0, TITLE_FONT, HEADING)
	if rows.is_empty():
		draw_multiline_string(font, Vector2(l.position.x, l.position.y + LIST_LABEL_H + 10), "No power-ups kept for this run yet.",
			HORIZONTAL_ALIGNMENT_LEFT, l.size.x, 7, -1, DIM_TEXT)
	# Picking a typed ability box: power-ups that fit it are lit up in the box
	# type's color, ones that don't are dimmed.
	# Picking a modifier box: the same, by whether it would change the ability.
	var picking_modifier := picking_box >= 0 and picking_mod
	var pick_type := Stats.slot_type(picking_box) if picking_box >= 0 and not picking_mod else ""
	for i in range(scroll, mini(scroll + _visible_rows(), rows.size())):
		var id: String = rows[i]
		var r := _row_rect(i)
		var selected := area == Area.LIST and list_cursor == i
		var checking := (pick_type != "" or picking_modifier) and id != EMPTY_ENTRY
		var fits_pick := checking and (_modifier_works(_box_id(picking_box, false), id) if picking_modifier else PlayerPowerUps.fits_box(id, pick_type))
		var no_fit := checking and not fits_pick
		draw_rect(r, Color(1, 1, 1, 0.1 if selected else 0.03))
		if fits_pick:
			var tc: Color = MOD_COLOR if picking_modifier else TYPE_COLORS.get(pick_type, GOLD)
			draw_rect(r, Color(tc, 0.16))
			draw_rect(Rect2(r.position, Vector2(2, r.size.y)), tc)   # bar on the left edge
		if selected:
			draw_rect(r, GOLD, false, 1.0)
		var tx := r.position.x + 14.0
		if id == EMPTY_ENTRY:
			draw_string(font, Vector2(tx, r.get_center().y + 2.5), "- Empty this box -", HORIZONTAL_ALIGNMENT_LEFT, -1, 7,
				GOLD if selected else DIM_TEXT)
			continue
		var box: int = Stats.active_slots.find(id)
		var mod_box: int = Stats.modifier_slots.find(id)
		var placed := box >= 0 or mod_box >= 0
		var accent := PlayerPowerUps.get_accent_color_for_powerup_id(id)
		if no_fit:
			accent = accent.darkened(0.75)
		elif not placed and not fits_pick:
			accent = accent.darkened(0.4)
		draw_rect(Rect2(r.position.x + 5, r.position.y + 3, 6, 6), accent, true)
		var text_color := Color(0.85, 0.87, 0.93) if placed else DIM_TEXT
		if no_fit:
			text_color = DIM_TEXT.darkened(0.5)
		elif selected:
			text_color = GOLD
		elif fits_pick:
			text_color = Color(1, 1, 1)
		var pname := _name(id)
		var tw := r.end.x - tx - 3.0
		draw_string(font, Vector2(tx, r.position.y + 8.5), pname, HORIZONTAL_ALIGNMENT_LEFT, -1,
			PlayerPowerUps.fit_font_size(pname.replace(" ", "_"), tw, 7, 4), text_color)
		var lv := Stats.get_run_powerup_level(id)
		draw_string(font, Vector2(tx, r.position.y + 15.5), "LV %d" % lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, PlayerPowerUps.level_color(lv))
		var status := "NEW" if id in _new_ids else "OFF"
		var status_color := GOLD if id in _new_ids else DIM_TEXT
		if box >= 0:
			status = _box_title(box)
			status_color = GREEN
		elif mod_box >= 0:
			status = _box_title(mod_box) + " MOD"
			status_color = MOD_COLOR
		draw_string(font, Vector2(tx, r.position.y + 15.5), status, HORIZONTAL_ALIGNMENT_RIGHT, tw, 5, status_color)
	# Scroll hints.
	if scroll > 0:
		draw_string(font, Vector2(l.position.x, l.position.y + LIST_LABEL_H - 1.0), "^", HORIZONTAL_ALIGNMENT_CENTER, l.size.x, 7, DIM_TEXT)
	if scroll + _visible_rows() < rows.size():
		draw_string(font, Vector2(l.position.x, l.end.y + 4), "v", HORIZONTAL_ALIGNMENT_CENTER, l.size.x, 7, DIM_TEXT)


## The text at the bottom (see _info_text()), or a message about what was just tried.
func _draw_info(font: Font) -> void:
	var r := _info_rect()
	draw_rect(r, Color(1, 1, 1, 0.05), true)
	var info := _message if _message != "" else _info_text(_entries())
	if info == "":
		return
	var w := r.size.x - 10.0
	var fs := 7
	while fs > 5 and PowerupInfo.rich_height(info, w, fs) > r.size.y - 4.0:
		fs -= 1
	PowerupInfo.draw_rich(self, r.position + Vector2(5, 2.5), info, w, fs, GOLD if _message != "" else Color(0.8, 0.82, 0.9))


func _draw_done(font: Font) -> void:
	var r := _done_rect()
	var selected := area == Area.DONE
	var accent := Color(0.4, 0.85, 0.55)
	draw_rect(r, Color(0.12, 0.12, 0.06) if selected else Color(0.06, 0.07, 0.15), true)
	draw_rect(r, accent if selected else Color(0.4, 0.42, 0.5, 0.7), false, 2.0 if selected else 1.0)
	draw_string(font, Vector2(r.position.x, r.position.y + 13), ("> %s <" if selected else "%s") % ("BACK" if picking_box >= 0 else "DONE"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 9,
		accent if selected else Color(0.75, 0.77, 0.85))


## Would this power-up change the ability if it was in its modifier box? No if it's the
## ability itself, or their type and color have no alteration (mixed power-ups).
func _modifier_works(ability_id: String, modifier_id: String) -> bool:
	return ability_id != modifier_id and PowerAlterations.lookup(ability_id, modifier_id).get("implemented", false)


## What a power-up does: the short description.
func _describe(id: String) -> String:
	return String(PlayerPowerUps.get_powerup_by_id(id).get("description", ""))


## Text for the highlighted box or list row, with anything to draw bold and underlined
## between *asterisks*.
func _info_text(rows: Array) -> String:
	if picking_box >= 0:
		return _zoomed_info(rows)
	if area == Area.LIST and list_cursor < rows.size():
		return "%s: %s" % [_name(rows[list_cursor]), _describe(rows[list_cursor])]
	if area == Area.SLOTS:
		return _box_info(cursor_box, cursor_mod, false)
	return ""


func _zoomed_info(rows: Array) -> String:
	if _hover_big >= 0:
		return _box_info(picking_box, _hover_big == 1, true)
	if area == Area.SLOTS:
		return _box_info(picking_box, cursor_mod, true)
	if area != Area.LIST or list_cursor >= rows.size() or rows[list_cursor] == EMPTY_ENTRY:
		return ""
	var id: String = rows[list_cursor]
	if id == _box_id(picking_box, picking_mod):
		return _box_info(picking_box, picking_mod, true)   # the big box has the short one
	if picking_mod:
		return "As a modifier: " + _modifier_text(_box_id(picking_box, false), id, false)
	return "%s: %s" % [_name(id), _describe(id)]


func _box_info(box: int, mod: bool, detailed: bool) -> String:
	var id := _box_id(box, mod)
	if mod:
		if id == "":
			return "Empty modifier box - a power-up here changes the ability next to it, instead of being on by itself."
		return _modifier_text(_box_id(box, false), id, detailed)
	if id == "":
		var type := Stats.slot_type(box)
		if type == "":
			return "Empty box - select it to fill it with any power-up."
		return "Empty %s box - select it to fill it." % GameOptions.box_type_label(type, false).to_lower()
	var text := _describe(id)
	if detailed:
		text = PlayerPowerUps.get_details(PlayerPowerUps.get_powerup_by_id(id), Stats.get_run_powerup_level(id))
	return "%s: %s" % [_name(id), text]


## "Booming Beam: what it does", for a modifier on an ability.
func _modifier_text(ability_id: String, modifier_id: String, detailed: bool) -> String:
	if ability_id == modifier_id:
		return "An ability can't modify itself."
	var text := PowerAlterations.describe(ability_id, modifier_id, detailed)
	var title := String(PowerAlterations.lookup(ability_id, modifier_id).get("name", ""))
	return text if title == "" else title + ": " + text

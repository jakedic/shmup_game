# upgrades_menu.gd
#
# The permanent upgrades menu - where medals (from level missions) are spent.
# Opens at the start of every run started with Continue (title screen ->
# here -> overworld); New Game skips it and goes straight to the run.
#
# One upgrade per page (upgrades.gd ALL, in order):
#
#   PERMANENT UPGRADES               (o) 7     <- medals you have
#   <           1 / 2           >
#   FIELD REPAIRS
#   description...
#   [#][#][#][ ][ ][ ][ ][ ][ ][ ]  3 / 10     <- levels bought
#   Now: 3% of max health after each level
#   Next: 4% of max health after each level
#   (requirements, if an upgrade has any)
#   [ Buy  (o) 1 ]
#   [ Start Run  ]
#
#   Left / Right  - flip pages
#   Up / Down     - Buy / Start Run
#   J / Space / Enter - press
#
# Everything is built in code (the .tscn is just this script on a Control).
extends Control

const MenuKeys := preload("res://menu_keys.gd")
const Upgrades := preload("res://upgrades.gd")

const OVERWORLD_SCENE := "res://levels/overworld.tscn"

const BG_COLOR := Color(0, 0, 0, 1)
const BOX_COLOR := Color(0.05, 0.05, 0.11, 0.94)
const BOX_BORDER_COLOR := Color(0.55, 0.55, 0.8)
const TITLE_COLOR := Color(1.0, 0.85, 0.3)
const TEXT_COLOR := Color(1, 1, 1)
const DIM_COLOR := Color(0.55, 0.55, 0.8)
const BAD_COLOR := Color(1.0, 0.45, 0.4)
const GOOD_COLOR := Color(0.35, 0.95, 0.45)
const SILVER := Color(0.82, 0.84, 0.9)
const SILVER_DARK := Color(0.55, 0.57, 0.65)

const SCREEN := Vector2(240, 320)
const MARGIN := 12.0

var _page := 0
var _opened_msec := 0
var _flash_t := 999.0   # "Not enough medals" / bought flash

var _medal_count: Label
var _page_label: Label
var _name: Label
var _desc: Label
var _pips: Control
var _level_label: Label
var _now: Label
var _next: Label
var _reqs: Label
var _status: Label
var _buy: Button
var _start: Button


func _ready() -> void:
	_build()
	_refresh()
	_buy.grab_focus()
	_opened_msec = Time.get_ticks_msec()


func _input(event: InputEvent) -> void:
	if MenuKeys.is_confirm(event) and MenuKeys.too_soon(_opened_msec):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("left"):
		_flip(-1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("right"):
		_flip(1)
		get_viewport().set_input_as_handled()
		return
	MenuKeys.handle_buttons(event, [_buy, _start])


func _process(delta: float) -> void:
	if _flash_t < 1.2:
		_flash_t += delta
		if _flash_t >= 1.2:
			_status.text = ""


func _flip(step: int) -> void:
	var n: int = Upgrades.ALL.size()
	if n <= 1:
		return
	var had_buy_focus := get_viewport().gui_get_focus_owner() == _buy
	_page = wrapi(_page + step, 0, n)
	_status.text = ""
	_refresh()
	if had_buy_focus or get_viewport().gui_get_focus_owner() == null:
		(_buy if not _buy.disabled else _start).grab_focus()


func _on_buy_pressed() -> void:
	var u: Dictionary = Upgrades.ALL[_page]
	if Upgrades.buy(u):
		_status.text = "Bought!"
		_status.add_theme_color_override("font_color", GOOD_COLOR)
	else:
		_status.text = "Not enough medals" if Upgrades.cannot_buy_reason(u) == "medals" else ""
		_status.add_theme_color_override("font_color", BAD_COLOR)
	_flash_t = 0.0
	_refresh()
	if _buy.disabled:
		_start.grab_focus()


func _on_start_pressed() -> void:
	GameShell.change_scene(OVERWORLD_SCENE)


func _refresh() -> void:
	var u: Dictionary = Upgrades.ALL[_page]
	var level: int = Upgrades.level_of(u.id)
	var max_level: int = int(u.max_level)
	_medal_count.text = str(GameProgress.medals)
	_page_label.text = "<   %d / %d   >" % [_page + 1, Upgrades.ALL.size()]
	_name.text = String(u.name).to_upper()
	_desc.text = String(u.description)
	_level_label.text = "%d / %d" % [level, max_level]
	_pips.set_meta("level", level)
	_pips.set_meta("max", max_level)
	_pips.queue_redraw()
	_now.text = "Now: " + Upgrades.value_text(u, level)
	if level >= max_level:
		_next.text = "Maxed out"
	else:
		_next.text = "Next: " + Upgrades.value_text(u, level + 1)

	# Requirements on top of medals (none yet - see upgrades.gd).
	var reqs: Array = Upgrades.unmet_requirements(u, level + 1) if level < max_level else []
	if reqs.is_empty():
		_reqs.text = ""
		_reqs.visible = false
	else:
		var lines: Array = ["Also needs:"]
		for r in reqs:
			lines.append("- " + String(r.get("text", "")))
		_reqs.text = "\n".join(lines)
		_reqs.visible = true

	var reason: String = Upgrades.cannot_buy_reason(u)
	if reason == "maxed":
		_buy.text = "Maxed"
	else:
		_buy.text = "Buy   (%d medal%s)" % [int(u.cost), "" if int(u.cost) == 1 else "s"]
	_buy.disabled = reason == "maxed" or reason == "requirements"


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------

func _label(font_size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.position = Vector2.ZERO
	bg.size = SCREEN
	add_child(bg)

	var vb := VBoxContainer.new()
	vb.position = Vector2(MARGIN, MARGIN)
	vb.size = Vector2(SCREEN.x - MARGIN * 2.0, SCREEN.y - MARGIN * 2.0)
	vb.add_theme_constant_override("separation", 5)
	add_child(vb)

	# Header: title + medal count.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	vb.add_child(header)
	var title := _label(14, TITLE_COLOR)
	title.text = "PERMANENT UPGRADES"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var medal := Control.new()
	medal.custom_minimum_size = Vector2(12, 12)
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	medal.draw.connect(func():
		var c := Vector2(6, 6)
		medal.draw_circle(c, 6.0, SILVER)
		medal.draw_arc(c, 6.0, 0.0, TAU, 20, SILVER_DARK, 1.0)
		medal.draw_circle(c + Vector2(-2, -2), 1.6, Color(1, 1, 1, 0.85)))
	header.add_child(medal)
	_medal_count = _label(12, SILVER)
	header.add_child(_medal_count)

	_page_label = _label(10, DIM_COLOR)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_page_label)

	# The upgrade's page.
	var box := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = BOX_COLOR
	s.border_color = BOX_BORDER_COLOR
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel", s)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(box)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	box.add_child(page)

	_name = _label(12, TITLE_COLOR, true)
	page.add_child(_name)
	_desc = _label(9, TEXT_COLOR, true)
	page.add_child(_desc)

	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 6)
	page.add_child(level_row)
	_pips = Control.new()
	_pips.custom_minimum_size = Vector2(130, 10)
	_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pips.draw.connect(_draw_pips)
	level_row.add_child(_pips)
	_level_label = _label(9, DIM_COLOR)
	level_row.add_child(_level_label)

	_now = _label(9, TEXT_COLOR, true)
	page.add_child(_now)
	_next = _label(9, DIM_COLOR, true)
	page.add_child(_next)
	_reqs = _label(9, BAD_COLOR, true)
	page.add_child(_reqs)

	_status = _label(9, GOOD_COLOR)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_status)

	_buy = Button.new()
	_buy.custom_minimum_size = Vector2(0, 26)
	_buy.pressed.connect(_on_buy_pressed)
	vb.add_child(_buy)
	_start = Button.new()
	_start.text = "Start Run"
	_start.custom_minimum_size = Vector2(0, 26)
	_start.pressed.connect(_on_start_pressed)
	vb.add_child(_start)

	var hint := _label(8, DIM_COLOR)
	hint.text = "Left/Right: pages   Up/Down: choose"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)


func _draw_pips() -> void:
	"""One small box per level: filled silver up to the level bought."""
	var level: int = _pips.get_meta("level", 0)
	var max_level: int = maxi(int(_pips.get_meta("max", 10)), 1)
	var gap := 2.0
	var w: float = (_pips.size.x - gap * (max_level - 1)) / max_level
	for i in max_level:
		var r := Rect2(Vector2(i * (w + gap), 0), Vector2(w, _pips.size.y))
		if i < level:
			_pips.draw_rect(r, SILVER, true)
		_pips.draw_rect(r, SILVER_DARK if i < level else DIM_COLOR, false, 1.0)

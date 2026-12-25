# mission_panel.gd
# Built and owned by GameShell (game_shell.gd), like tutorial_panel.gd -
# levels never touch it directly, they call GameShell.set_missions() /
# GameShell.clear_missions() (BaseLevel does this - see "MISSIONS" in
# levels/base_level.gd).
#
# A box at the TOP of the RIGHT side panel (same spot as the tutorial's
# panel, which never shows at the same time):
#
#   MISSIONS              (o) 12   <- total medals earned (GameProgress.medals)
#   ( ) Complete the level
#   (o) Destroy 5 enemies by popping a bubble  (5/5)
#   ( ) Collect at least 4 power-ups this level  (1/4)
#
# Each mission has a medal slot: an empty ring while it's in progress, a
# silver medal once it's done (with a little pop). Hidden when there are no
# missions. Cleared on every scene change.
extends Control

const BOX_COLOR := Color(0.05, 0.05, 0.11, 0.94)
const BOX_BORDER_COLOR := Color(0.55, 0.55, 0.8)
const TITLE_COLOR := Color(1.0, 0.85, 0.3)
const TEXT_COLOR := Color(1, 1, 1)
const DONE_TEXT_COLOR := Color(0.75, 0.78, 0.85)
const PROGRESS_COLOR := Color(0.55, 0.55, 0.8)
const SILVER := Color(0.82, 0.84, 0.9)
const SILVER_DARK := Color(0.55, 0.57, 0.65)
const SILVER_SHINE := Color(1, 1, 1, 0.85)
const EMPTY_RING := Color(0.55, 0.55, 0.8)

const MAX_WIDTH := 200.0
const TITLE_FONT_SIZE := 9
const TEXT_FONT_SIZE := 8
const COUNT_FONT_SIZE := 9
const MEDAL_SIZE := 9.0
const POP_TIME := 0.3
const POP_SCALE := 1.8

var _area := Rect2(0, 0, 100, 200)   # set by GameShell._layout()
var _play_area := Rect2(0, 0, 240, 320)   # same
const PanelIntro := preload("res://panel_intro.gd")
var _intro := PanelIntro.new()   # shows it in the middle of the screen first
# highlight(): a pulsing gold outline around the box for this many seconds.
const HIGHLIGHT_COLOR := Color(1.0, 0.85, 0.3)
var _highlight_left := 0.0

var _panel: PanelContainer
var _rows: VBoxContainer
var _count_label: Label
var _count_medal: Control
var _row_nodes: Array = []   # [{medal: Control, label: Label, done: bool, pop_t: float}]
var _count_pop_t := 999.0
var _last_count := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	clear()


## missions: Array of {"text", "progress", "goal", "done"} (see
## levels/missions.gd). medals: total medals earned (shown in the header).
func set_missions(missions: Array, medals: int) -> void:
	# Rebuild the rows only when the number of missions changes; otherwise
	# update in place so the medal pop can play.
	if missions.size() != _row_nodes.size():
		for r in _row_nodes:
			r.row.queue_free()
		_row_nodes.clear()
		for i in missions.size():
			_row_nodes.append(_make_row())
	for i in missions.size():
		var m: Dictionary = missions[i]
		var r: Dictionary = _row_nodes[i]
		var goal: int = int(m.get("goal", 1))
		var progress: int = mini(int(m.get("progress", 0)), goal)
		var done: bool = m.get("done", false)
		var text: String = String(m.get("text", ""))
		if goal > 1 and not done:
			text += "  (%d/%d)" % [progress, goal]
		r.label.text = text
		r.label.add_theme_color_override("font_color", DONE_TEXT_COLOR if done else TEXT_COLOR)
		if done and not r.done:
			r.pop_t = 0.0
		r.done = done
		r.medal.queue_redraw()
	if _last_count >= 0 and medals > _last_count:
		_count_pop_t = 0.0
	_last_count = medals
	_count_label.text = str(medals)
	_count_medal.queue_redraw()
	_panel.visible = not missions.is_empty()
	_fit()


func clear() -> void:
	_intro.stop()
	for r in _row_nodes:
		r.row.queue_free()
	_row_nodes.clear()
	_last_count = -1
	if _panel:
		_panel.visible = false


func highlight(seconds: float) -> void:
	"""Draw attention to the box (the medals message - BaseLevel
	_show_medal_hint_once()): a pulsing gold outline for `seconds`."""
	_highlight_left = seconds
	queue_redraw()


func _draw() -> void:
	_intro.draw_dim(self, _play_area)
	if _highlight_left <= 0.0 or not _panel or not _panel.visible:
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.5)
	var c := HIGHLIGHT_COLOR
	c.a = 0.45 + 0.55 * pulse
	draw_rect(Rect2(_panel.position, _panel.size).grow(2.0 + pulse * 1.5), c, false, 2.0)


## Show it big in the middle of the screen for `hold` seconds, then move it to its
## normal spot. Finishes when it's there.
func intro(hold: float) -> void:
	_intro.start(hold)
	_fit()
	queue_redraw()
	await _intro.finished
	_panel.modulate.a = 1.0
	_fit()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _intro.skip(event):
		get_viewport().set_input_as_handled()


func set_layout(area: Rect2, play_area: Rect2) -> void:
	_area = area
	_play_area = play_area
	_fit()


func _process(delta: float) -> void:
	if _intro.active:
		_intro.update(delta)
		queue_redraw()
	if _highlight_left > 0.0:
		_highlight_left -= delta
		queue_redraw()
	for r in _row_nodes:
		if r.pop_t < POP_TIME:
			r.pop_t += delta
			r.medal.queue_redraw()
	if _count_pop_t < POP_TIME:
		_count_pop_t += delta
		_count_medal.queue_redraw()
	_fit()


func _fit() -> void:
	if not _panel:
		return
	var w: float = min(_area.size.x, MAX_WIDTH)
	var inner: float = max(w - 14.0, 10.0)
	for r in _row_nodes:
		r.label.custom_minimum_size.x = max(inner - MEDAL_SIZE - 4.0, 10.0)
	_panel.size = Vector2(w, 0)
	_intro.place(_panel, Vector2(_area.position.x + (_area.size.x - w) * 0.5, _area.position.y), _play_area)


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------

func _make_label(font_size: int, color: Color, wrap: bool) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "MissionPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = BOX_COLOR
	s.border_color = BOX_BORDER_COLOR
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 5
	s.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", s)
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	_panel.add_child(vb)

	# Header: "MISSIONS" on the left, medal total on the right.
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 3)
	vb.add_child(header)
	var title := _make_label(TITLE_FONT_SIZE, TITLE_COLOR, false)
	title.text = "MISSIONS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_count_medal = Control.new()
	_count_medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_medal.custom_minimum_size = Vector2(MEDAL_SIZE, MEDAL_SIZE)
	_count_medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count_medal.draw.connect(func(): _draw_medal(_count_medal, true, _count_pop_t))
	header.add_child(_count_medal)
	_count_label = _make_label(COUNT_FONT_SIZE, SILVER, false)
	header.add_child(_count_label)

	var divider := ColorRect.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.color = Color(BOX_BORDER_COLOR, 0.5)
	divider.custom_minimum_size = Vector2(0, 1)
	vb.add_child(divider)

	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 3)
	vb.add_child(_rows)


func _make_row() -> Dictionary:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	_rows.add_child(row)
	var medal := Control.new()
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.custom_minimum_size = Vector2(MEDAL_SIZE, MEDAL_SIZE)
	medal.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(medal)
	var label := _make_label(TEXT_FONT_SIZE, TEXT_COLOR, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var r := {"row": row, "medal": medal, "label": label, "done": false, "pop_t": 999.0}
	medal.draw.connect(func(): _draw_medal(medal, r.done, r.pop_t))
	return r


func _draw_medal(ci: Control, earned: bool, pop_t: float) -> void:
	"""A silver medal (just a circle for now) when earned, an empty ring when
	not. Pops bigger for a moment right after it's earned."""
	var k := 1.0
	if pop_t < POP_TIME:
		var p := pop_t / POP_TIME
		k = lerpf(POP_SCALE, 1.0, p * p)
	var c := Vector2(MEDAL_SIZE, MEDAL_SIZE) * 0.5 + Vector2(0, 1)
	var r := MEDAL_SIZE * 0.5 * k
	if earned:
		ci.draw_circle(c, r, SILVER)
		ci.draw_arc(c, r, 0.0, TAU, 20, SILVER_DARK, 1.0)
		ci.draw_circle(c + Vector2(-r, -r) * 0.3, r * 0.28, SILVER_SHINE)
	else:
		ci.draw_arc(c, r - 0.5, 0.0, TAU, 20, EMPTY_RING, 1.0)

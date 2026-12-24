# upgrades_menu.gd
#
# The permanent upgrades menu - where medals (from level missions) are spent.
# Opens at the start of every run started with Continue (title screen ->
# here -> overworld); New Game skips it and goes straight to the run.
#
# One page per chain of upgrades (upgrades.gd - "PAGES AND STEPS"). A page
# shows its current step: usually one upgrade, but some show two or three
# (page 10, Fusion Powers), each with its own Buy button. Locked upgrades
# (Upgrades.is_locked() - everything until Phase Absorption is bought) show
# their name, a lock and what has to happen first, nothing else about the upgrade.
#
#   PERMANENT UPGRADES               (o) 7     <- medals you have
#   <      1 / 9  -  Step 1 of 2      >
#   ONSITE REPAIRS
#   description...
#   [#][#][#][ ][ ][ ][ ][ ][ ][ ]  3 / 10     <- levels bought
#   Now: 3% of max health after each level
#   Next: 4% of max health after each level
#   Needs: Heal 50 health in total (12 / 50)   <- red until done, then green
#   [ Buy  (o) 1 ]
#   Then: Upgraded Onsite Repairs              <- the page's next step
#   [ Start Run  ]
#
#   Left / Right  - flip pages
#   Up / Down     - Buy button(s) / Start Run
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
const MARGIN := 10.0

var _page_index := 0
var _opened_msec := 0
var _flash_t := 999.0   # "Not enough medals" / bought flash

var _medal_count: Label
var _page_label: Label
var _page_box: VBoxContainer     # rebuilt by _refresh()
var _status: Label
var _start: Button
var _buy_buttons: Array = []     # one per upgrade shown on the page
var _shown: Array = []           # the upgrades on the page right now


func _ready() -> void:
	_build()
	_refresh()
	_focus_default()
	_opened_msec = Time.get_ticks_msec()


func _pages() -> Array:
	return Upgrades.pages()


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
	MenuKeys.handle_buttons(event, _buy_buttons + [_start])


func _process(delta: float) -> void:
	if _flash_t < 1.2:
		_flash_t += delta
		if _flash_t >= 1.2:
			_status.text = ""


func _flip(step: int) -> void:
	var n: int = _pages().size()
	if n <= 1:
		return
	_page_index = wrapi(_page_index + step, 0, n)
	_status.text = ""
	_refresh()
	_focus_default()


func _focus_default() -> void:
	var usable := MenuKeys.usable(_buy_buttons)
	if not usable.is_empty():
		usable[0].grab_focus()
	else:
		_start.grab_focus()


func _on_buy_pressed(upgrade_index: int) -> void:
	var u: Dictionary = _shown[upgrade_index]
	if Upgrades.buy(u):
		_status.text = "Bought!"
		_status.add_theme_color_override("font_color", GOOD_COLOR)
	else:
		_status.text = "Not enough medals" if Upgrades.cannot_buy_reason(u) == "medals" else ""
		_status.add_theme_color_override("font_color", BAD_COLOR)
	_flash_t = 0.0
	_refresh()
	# Keep the highlight on the same Buy button if it's still usable.
	if upgrade_index < _buy_buttons.size() and not _buy_buttons[upgrade_index].disabled:
		_buy_buttons[upgrade_index].grab_focus()
	else:
		_focus_default()


func _on_start_pressed() -> void:
	GameShell.change_scene(OVERWORLD_SCENE)


# ---------------------------------------------------------------------------
# Page contents
# ---------------------------------------------------------------------------

func _refresh() -> void:
	var pages := _pages()
	var page: int = pages[_page_index]
	var steps: Array = Upgrades.page_steps(page)
	var step: int = Upgrades.current_step(page)
	_medal_count.text = str(GameProgress.medals)
	_shown = Upgrades.current_entries(page)
	var locked := true   # only names on this page for now
	for u in _shown:
		if not Upgrades.is_locked(u):
			locked = false
	var step_text := ""
	if steps.size() > 1 and not locked:
		step_text = "  -  Step %d of %d" % [steps.find(step) + 1, steps.size()]
	_page_label.text = "<   %d / %d%s   >" % [_page_index + 1, pages.size(), step_text]

	for c in _page_box.get_children():
		_page_box.remove_child(c)
		c.queue_free()
	_buy_buttons.clear()
	if locked:
		_add_lock(_shown)
		return
	var compact := _shown.size() > 1
	for i in _shown.size():
		if i > 0:
			var sep := HSeparator.new()
			_page_box.add_child(sep)
		_add_upgrade(_shown[i], i, compact)

	# The page's next step, so the player knows what's coming.
	var next_index := steps.find(step) + 1
	if next_index < steps.size():
		var names: Array = []
		for u in Upgrades.ALL:
			if int(u.page) == page and int(u.step) == int(steps[next_index]):
				names.append(String(u.name))
		var then := _label(8, DIM_COLOR, true)
		then.text = "Then: " + ", ".join(names)
		_page_box.add_child(then)


func _add_lock(upgrades: Array) -> void:
	"""A locked page: the name of each upgrade on it, a lock and what to buy
	first, and nothing else."""
	# Several on one page share the first half of their name ("Amalgamation
	# Augmentations: Honeyed Pollen") - that part is only written once.
	var shared := ""
	if upgrades.size() > 1 and ": " in String(upgrades[0].name):
		shared = String(upgrades[0].name).get_slice(": ", 0)
		var heading := _label(10, TITLE_COLOR, true)
		heading.text = shared.to_upper()
		_page_box.add_child(heading)
	var names: Array = []
	for u in upgrades:
		names.append(String(u.name).trim_prefix(shared + ": ").to_upper())
	var upgrade_names := _label(8 if upgrades.size() > 1 else 12, TITLE_COLOR, true)
	upgrade_names.text = ", ".join(names)
	_page_box.add_child(upgrade_names)
	var top := Control.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.add_child(top)
	var lock := Control.new()
	lock.custom_minimum_size = Vector2(0, 54)
	lock.draw.connect(_draw_lock.bind(lock))
	_page_box.add_child(lock)
	var title := _label(12, SILVER)
	title.text = "LOCKED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_box.add_child(title)
	var hint := _label(8, DIM_COLOR, true)
	hint.text = Upgrades.lock_text(upgrades[0])
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_box.add_child(hint)
	var bottom := Control.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.add_child(bottom)


func _draw_lock(ci: Control) -> void:
	var c := Vector2(ci.size.x * 0.5, 0.0)
	# Shackle, then the body over its ends, then the keyhole.
	ci.draw_arc(c + Vector2(0, 18), 11.0, PI, TAU, 24, SILVER_DARK, 5.0, true)
	ci.draw_line(c + Vector2(-11, 17.5), c + Vector2(-11, 28), SILVER_DARK, 5.0)
	ci.draw_line(c + Vector2(11, 17.5), c + Vector2(11, 28), SILVER_DARK, 5.0)
	ci.draw_rect(Rect2(c + Vector2(-18, 26), Vector2(36, 28)), SILVER, true)
	ci.draw_rect(Rect2(c + Vector2(-18, 26), Vector2(36, 28)), SILVER_DARK, false, 1.5)
	ci.draw_circle(c + Vector2(0, 37), 4.0, BOX_COLOR)
	ci.draw_rect(Rect2(c + Vector2(-1.75, 38), Vector2(3.5, 9)), BOX_COLOR, true)


func _add_upgrade(u: Dictionary, index: int, compact: bool) -> void:
	var level: int = Upgrades.level_of(u.id)
	var max_level: int = int(u.max_level)

	var name_label := _label(10 if compact else 12, TITLE_COLOR, true)
	name_label.text = String(u.name).to_upper()
	_page_box.add_child(name_label)
	var desc := _label(8 if compact else 9, TEXT_COLOR, true)
	desc.text = String(u.description)
	_page_box.add_child(desc)

	if max_level > 1:
		var level_row := HBoxContainer.new()
		level_row.add_theme_constant_override("separation", 6)
		_page_box.add_child(level_row)
		var pips := Control.new()
		pips.custom_minimum_size = Vector2(130, 9)
		pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pips.set_meta("level", level)
		pips.set_meta("max", max_level)
		pips.draw.connect(_draw_pips.bind(pips))
		level_row.add_child(pips)
		var level_label := _label(9, DIM_COLOR)
		level_label.text = "%d / %d" % [level, max_level]
		level_row.add_child(level_label)

	if not compact:
		var now := _label(9, TEXT_COLOR, true)
		now.text = ("Now: " if max_level > 1 else "") + Upgrades.value_text(u, level)
		if max_level == 1 and level > 0:
			now.add_theme_color_override("font_color", GOOD_COLOR)
		_page_box.add_child(now)
	if max_level > 1:
		var next := _label(9, DIM_COLOR, true)
		next.text = "Maxed out" if level >= max_level else "Next: " + Upgrades.value_text(u, level + 1)
		_page_box.add_child(next)

	if level < max_level:
		# Things to have done (shown with progress; green once done).
		for req in Upgrades.requirements_for(u, level + 1):
			var line := _label(8, GOOD_COLOR if Upgrades.requirement_met(req) else BAD_COLOR, true)
			line.text = "Needs: " + Upgrades.requirement_line(req)
			_page_box.add_child(line)

	var buy := Button.new()
	buy.custom_minimum_size = Vector2(0, 20 if compact else 24)
	var reason: String = Upgrades.cannot_buy_reason(u)
	if reason == "maxed":
		buy.text = "Maxed" if max_level > 1 else "Bought"
	else:
		buy.text = "Buy   (%d medal%s)" % [int(u.cost), "" if int(u.cost) == 1 else "s"]
	buy.disabled = reason == "maxed" or reason == "requirements" or reason == "locked"
	buy.pressed.connect(_on_buy_pressed.bind(index))
	_page_box.add_child(buy)
	_buy_buttons.append(buy)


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
	vb.add_theme_constant_override("separation", 4)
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

	_page_label = _label(9, DIM_COLOR)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_page_label)

	# The page (rebuilt every _refresh()).
	var box := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = BOX_COLOR
	s.border_color = BOX_BORDER_COLOR
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 5
	s.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", s)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(box)
	_page_box = VBoxContainer.new()
	_page_box.add_theme_constant_override("separation", 4)
	box.add_child(_page_box)

	_status = _label(9, GOOD_COLOR)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_status)

	_start = Button.new()
	_start.text = "Start Run"
	_start.custom_minimum_size = Vector2(0, 24)
	_start.pressed.connect(_on_start_pressed)
	vb.add_child(_start)

	var hint := _label(8, DIM_COLOR)
	hint.text = "Left/Right: pages   Up/Down: choose"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)


func _draw_pips(pips: Control) -> void:
	"""One small box per level: filled silver up to the level bought."""
	var level: int = pips.get_meta("level", 0)
	var max_level: int = maxi(int(pips.get_meta("max", 10)), 1)
	var gap := 2.0
	var w: float = (pips.size.x - gap * (max_level - 1)) / max_level
	for i in max_level:
		var r := Rect2(Vector2(i * (w + gap), 0), Vector2(w, pips.size.y))
		if i < level:
			pips.draw_rect(r, SILVER, true)
		pips.draw_rect(r, SILVER_DARK if i < level else DIM_COLOR, false, 1.0)

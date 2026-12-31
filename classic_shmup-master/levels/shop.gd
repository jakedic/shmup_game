extends Control
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const POWERUP_POPUP_SCENE := preload("res://powerup_popup.tscn")
const TestOptions := preload("res://test_options.gd")
const Upgrades := preload("res://upgrades.gd")
const PowerupInfo := preload("res://powerup_info.gd")   # info icon (I key): the detailed description
const ACTIVE_ABILITIES_MENU_SCRIPT := preload("res://active_abilities_menu.gd")
const MAP_PAUSE_MENU_SCRIPT := preload("res://map_pause_menu.gd")   # P: Continue / Abilities / Quit

## Space-themed shop screen, reached by landing on an overworld shop node
## (GameProgress.is_shop_node()). Uses the whole screen to the right of the
## left side panel (GameShell.set_wide_mode()); the left panel keeps the
## portrait and the power-up squares, like during a level.
##
## Everything is bought with currency (earned from level score - see
## BaseLevel.change_levels()), and everything bought is kept for the rest of
## the run, like an end-of-level pick (PlayerPowerUps.grant_for_run()).
## Every item can be bought once per visit. The full list of shop items is
## kept in the "Shop Items" tab of the Powerup Ideas Google Sheet.
##
##   +---------------------------------------------+---------------+
##   | * SHOP *                          $ 5000     |               |
##   |  [power-up] [power-up] [power-up]  ($ each) |  [pack] 1500  |
##   |                                             |  [pack] 1500  |
##   |  [bottom item]        [bottom item]         |               |
##   |                    [ LEAVE SHOP ]                           |
##   +-------------------------------------------------------------+
##
##   Power-ups (3)  - random power-ups (PlayerPowerUps.get_random_shop_offers()),
##                    card border and name in the power-up's color. Each power-up has
##                    its own price: PlayerPowerUps.SHOP_PRICES (default
##                    DEFAULT_SHOP_PRICE), the "Shop price" column of the sheet.
##   Packs (2)      - a colored square; buying it gives a random power-up of
##                    that color (yellow / orange / white / gray). Each pack
##                    also rolls a rarity (RARITY_WEIGHTS): common = +1 level
##                    ($1500), rare (red border) = the power-up at Lv2
##                    ($2000), limited edition (gold border) = Lv3 ($2500).
##                    See PACK_TIERS.
##   Bottom (2)     - two of BOTTOM_ITEMS, drawn by rarity weight, as simple shapes:
##                    upgrade a random power-up you own, upgrade one you
##                    choose, a random gray power-up, or a gray power-up you
##                    choose. The "choose" ones open a list first; you only
##                    pay once you've picked.
##
## Highlighting a pack or bottom item pops up a box saying what it does; in
## a choice list, the highlighted power-up's description shows under it.
## Anything random (a pack, Random Upgrade, Gray Booster) shows what you got
## in the same popup as picking up a power-up in a level (powerup_popup.tscn).
## When a power-up involves a status (pollinated / sticky / seeded), a small
## box beside its description explains the status
## (PlayerPowerUps.status_notes()).
##
## Arrow keys / WASD move the highlight to the nearest item that way;
## J / Space / Enter buys (or leaves). Left from the left-most item moves
## into the power-up squares on the left panel (GameShell powerup browsing,
## same as the pause menu) to look at what you already have; Right off the
## squares, or J / Esc, comes back. In a choice list: Up/Down to move,
## J / Space / Enter to pick, Left (or Esc) to cancel.
##
## RARITY: every pack and bottom item has a rarity ("common", "rare",
## "very rare"); RARITY_WEIGHTS sets how often each turns up. The draw rates
## these give are written out in the "Shop Items" tab of the sheet (Weight /
## Chance columns and the DRAW RATES block under the items) - update it if
## you change the weights.

const STAR_COUNT := 70
const PACK_COST := 1500   # common pack - see PACK_TIERS
const OFFER_COUNT := 3
const PACK_COUNT := 2     # +1 with the Extra Inventory permanent upgrade
const BOTTOM_COUNT := 2   # +1 with Extra Inventory II

# Colors a pack can be: enemy type ("gray" = the gray pool).
const PACK_TYPES := ["yellow", "hive", "flower", "gray"]

# How likely each rarity is. For packs: each pack rolls its tier with these
# odds (70% common / 25% rare / 5% limited edition). For bottom items: each
# slot draws an item with chance (its weight / total weight of the items
# still left), so a rare item is 25/70 as likely as a common one.
const RARITY_WEIGHTS := {"common": 70, "rare": 25, "very rare": 5}

# Pack tiers by rarity: price, the level of power-up it gives, the label
# under the pack and the border color.
const PACK_TIERS := {
	"common": {"cost": 1500, "level": 1, "prefix": "", "label": "", "border": Color(1, 1, 1, 0.5)},
	"rare": {"cost": 2000, "level": 2, "prefix": "PRECIOUS ", "label": "RARE", "border": Color(0.95, 0.25, 0.25)},
	"very rare": {"cost": 2500, "level": 3, "prefix": "PRIZED ", "label": "LIMITED", "border": Color(1.0, 0.85, 0.35)},
}

# What a power-up you own is worth when scrapped: its shop price
# (PlayerPowerUps.get_shop_price()) times this, by level (index = level).
# Lv1 = the price, Lv2 = 1.5x, Lv3 = 2x. Gray power-ups have prices there too
# (scrap only); mixed (two-color) ones use the default price and count as Lv1.
const SCRAP_LEVEL_MULT := [0.0, 1.0, 1.5, 2.0]

# Bottom-row items (BOTTOM_COUNT of these, different, drawn by rarity).
const BOTTOM_ITEMS := [
	{"id": "upgrade_random", "name": "Unknown Upgrade", "cost": 1000, "rarity": "common",
		"description": "Raises a random power-up you have by 1 level."},
	{"id": "upgrade_choice", "name": "Useful Upgrade", "cost": 3000, "rarity": "common",
		"description": "Raise a power-up of your choice by 1 level."},
	{"id": "gray_random", "name": "Erratic Enhancement", "cost": 1000, "rarity": "common",
		"description": "A random gray stat power-up (or +1 level if you have it)."},
	{"id": "gray_choice", "name": "Elective Enhancement", "cost": 3000, "rarity": "common",
		"description": "A gray stat power-up of your choice (or +1 level if you have it)."},
	{"id": "scrap_random", "name": "Scrapper's Selection", "cost": 500, "rarity": "common",
		"description": "Scraps a random power-up you own for its full worth (its shop price; x1.5 at Lv2, x2 at Lv3)."},
	{"id": "scrap_choice", "name": "Selected Scrap", "cost": 500, "rarity": "common",
		"description": "Scrap a power-up of your choice for half its worth (half its shop price; x1.5 at Lv2, x2 at Lv3)."},
	{"id": "recycler", "name": "Recycler", "cost": 1500, "rarity": "common",
		"description": "Lower one power-up by 1 level (lost if it's Lv1) to raise another you own by 2 levels."},
	{"id": "heal_common", "name": "Regular Recovery", "cost": 1000, "rarity": "common", "heal": 0.2,
		"description": "Heal 20% of your max health."},
	{"id": "heal_rare", "name": "Rare Recovery", "cost": 2000, "rarity": "common", "heal": 0.4,
		"description": "Heal 40% of your max health."},
]

const MARGIN := 8.0
const HEADER_H := 30.0
const CARD_W := 68.0
const CARD_H := 188.0
const CARD_GAP := 6.0
const PACK_SIZE := 40.0
const BOTTOM_W := 74.0
const BOTTOM_H := 48.0
const SHAPE_SIZE := 22.0
const TIP_W := 150.0
const LEAVE_W := 118.0
const LEAVE_H := 22.0

const BG := Color(0, 0, 0, 1)
const BOX := Color(0.06, 0.07, 0.15, 1.0)
const DIM_BORDER := Color(0.35, 0.37, 0.5, 0.7)
const GOLD := Color(1.0, 0.85, 0.35)
const TEXT := Color(0.85, 0.87, 0.95)
const SUBTEXT := Color(0.7, 0.72, 0.8)
const SOLD := Color(0.4, 0.85, 0.55)
const TOO_POOR := Color(0.85, 0.4, 0.4)

var stars: Array = []
var pulse_time: float = 0.0

# Every selectable thing on screen: {kind, index, rect}. kind is "card",
# "pack", "bottom" or "leave". Built by _layout_slots().
var _slots: Array = []
var _cursor: int = 0

var offered: Array = []        # power-up dicts on the cards
var card_bought: Array = []
var packs: Array = []          # {type, rarity, bought, result}
var bottom: Array = []         # {item (BOTTOM_ITEMS entry), bought, result}

# Choice list (for the "choose" bottom items): empty when closed.
# {bottom_index (-1 = Bogo Pogo freebie), item, free, mode,
#  options: Array[power-up dicts], cursor, scroll, lower_id}
# mode: "grant" (Chosen Upgrade / Gray Pick), "scrap" (Targeted Scrapper),
# "recycle_lower" then "recycle_raise" (Recycler).
var _picker: Dictionary = {}

# Browsing the power-up squares on the left panel (see _start_browse()).
# powerup_hud.gd only keeps its keyboard highlight while the current scene
# says it's paused, so this doubles as that flag.
var is_paused := false

var _popup: Control             # powerup_popup.tscn - "you got X" after random buys
var _bogo_pending := 0          # Bogo Pogo free items still to hand out (_give_free_item())

var _message := ""             # short line under the header ("Not enough $")
var _message_t := 999.0

var _opened_msec := Time.get_ticks_msec()   # see MenuKeys.too_soon()

# Options "Limit active abilities": buying a new power-up that makes it more
# than the limit switched on opens the Abilities menu (active_abilities_menu.gd) once any
# result popup / picker is closed - see _process().
var _abilities_menu: Control
var _info_open := false   # the highlighted power-up's detailed description
var _abilities_pending := false
var _pause_menu: Control   # map_pause_menu.gd, opened with P


func _ready() -> void:
	GameShell.set_wide_mode(true)

	offered = PlayerPowerUps.get_random_shop_offers(OFFER_COUNT)
	card_bought.clear()
	for i in offered.size():
		card_bought.append(false)

	var pack_types: Array = PACK_TYPES.duplicate()
	pack_types.shuffle()
	packs.clear()
	for i in mini(_pack_count(), pack_types.size()):
		packs.append({"type": pack_types[i], "rarity": _roll_rarity(), "bought": false, "result": ""})

	var items: Array = BOTTOM_ITEMS.duplicate()
	bottom.clear()
	for i in mini(_bottom_count(), items.size()):
		var pick := _weighted_index(items)
		bottom.append({"item": items[pick], "bought": false, "result": ""})
		items.remove_at(pick)

	_popup = POWERUP_POPUP_SCENE.instantiate()
	add_child(_popup)
	_popup.continue_pressed.connect(func(): _popup.hide())

	_abilities_menu = ACTIVE_ABILITIES_MENU_SCRIPT.new()
	GameShell.add_overlay(_abilities_menu, self)
	_abilities_menu.closed.connect(func(): _opened_msec = Time.get_ticks_msec())
	Stats.active_limit_exceeded.connect(_on_active_limit_exceeded)

	_pause_menu = MAP_PAUSE_MENU_SCRIPT.new()
	add_child(_pause_menu)
	_pause_menu.closed.connect(func(): _opened_msec = Time.get_ticks_msec())

	resized.connect(_on_resized)
	_on_resized()
	set_process(true)


func _on_active_limit_exceeded() -> void:
	_abilities_pending = true


func _pack_count() -> int:
	return PACK_COUNT + (1 if Upgrades.owns(Upgrades.EXTRA_PACKS) else 0)


func _bottom_count() -> int:
	return BOTTOM_COUNT + (1 if Upgrades.owns(Upgrades.EXTRA_BOTTOM) else 0)


func _rarity_weight(rarity: String) -> int:
	return int(RARITY_WEIGHTS.get(rarity, RARITY_WEIGHTS["common"]))


func _roll_rarity() -> String:
	"""A pack's tier: common / rare / very rare, by RARITY_WEIGHTS."""
	var total := 0
	for r in RARITY_WEIGHTS:
		total += int(RARITY_WEIGHTS[r])
	var roll := randi() % maxi(total, 1)
	for r in RARITY_WEIGHTS:
		roll -= int(RARITY_WEIGHTS[r])
		if roll < 0:
			return String(r)
	return "common"


func _weighted_index(entries: Array) -> int:
	"""Index of one entry, picked with chance weight / total weight (by each
	entry's "rarity")."""
	var total := 0
	for e: Dictionary in entries:
		total += _rarity_weight(String(e.get("rarity", "common")))
	if total <= 0:
		return randi() % entries.size()
	var roll := randi() % total
	for i in entries.size():
		roll -= _rarity_weight(String((entries[i] as Dictionary).get("rarity", "common")))
		if roll < 0:
			return i
	return entries.size() - 1


func _pack_tier(pack: Dictionary) -> Dictionary:
	return PACK_TIERS.get(String(pack.get("rarity", "common")), PACK_TIERS["common"])


func _on_resized() -> void:
	stars.clear()
	for i in range(STAR_COUNT):
		stars.append(Vector2(randf() * size.x, randf() * size.y))
	var old_kind := ""
	var old_index := -1
	if _cursor < _slots.size():
		old_kind = _slots[_cursor].kind
		old_index = _slots[_cursor].index
	_layout_slots()
	_cursor = 0
	for i in _slots.size():
		if _slots[i].kind == old_kind and _slots[i].index == old_index:
			_cursor = i


func _process(delta: float) -> void:
	pulse_time += delta
	if (_abilities_menu and _abilities_menu.visible) or (_pause_menu and _pause_menu.visible):
		queue_redraw()
		return
	if _abilities_pending and _picker.is_empty() and not (_popup and _popup.visible):
		_abilities_pending = false
		if Stats.is_over_active_limit():
			_abilities_menu.open(true)
			return
	# The first power-up ever kept was bought here: the Abilities menu explains itself.
	if _abilities_menu.needs_explaining() and _picker.is_empty() and not (_popup and _popup.visible):
		_abilities_menu.open()
		return
	# Bogo Pogo free items, one at a time once nothing else is open.
	if _bogo_pending > 0 and _picker.is_empty() and not (_popup and _popup.visible):
		_bogo_pending -= 1
		_give_free_item()
	if _message_t < 2.0:
		_message_t += delta
		if _message_t >= 2.0:
			_message = ""
	queue_redraw()


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

func _right_col_x() -> float:
	"""Left edge of the packs column (the old right side panel area)."""
	return maxf(size.x - (PACK_SIZE + 70.0) - MARGIN, MARGIN + 3.0 * (CARD_W + CARD_GAP))


func _layout_slots() -> void:
	_slots.clear()
	var top := HEADER_H + 4.0
	# Cards, centered in the space left of the packs column.
	var main_w := _right_col_x() - MARGIN * 2.0
	var cards_w := offered.size() * CARD_W + maxi(offered.size() - 1, 0) * CARD_GAP
	var x0 := MARGIN + (main_w - cards_w) * 0.5
	for i in offered.size():
		_slots.append({"kind": "card", "index": i,
			"rect": Rect2(x0 + i * (CARD_W + CARD_GAP), top, CARD_W, CARD_H)})
	# Packs, stacked down the right column.
	var px := _right_col_x()
	var pack_gap := 34.0 if packs.size() <= 2 else 26.0   # tighter with Extra Inventory's third pack
	for i in packs.size():
		_slots.append({"kind": "pack", "index": i,
			"rect": Rect2(px, top + 16.0 + i * (PACK_SIZE + pack_gap), size.x - px - MARGIN, PACK_SIZE)})
	# Bottom items: small shapes in a row under the cards (narrower gaps
	# with Extra Inventory II's third item).
	var by := top + CARD_H + 8.0
	var n := bottom.size()
	var gap := 24.0
	if n > 1:
		gap = clampf((main_w - n * BOTTOM_W) / (n - 1), 4.0, 24.0)
	var row_w := n * BOTTOM_W + maxi(n - 1, 0) * gap
	var bx := MARGIN + (main_w - row_w) * 0.5
	for i in n:
		_slots.append({"kind": "bottom", "index": i,
			"rect": Rect2(bx + i * (BOTTOM_W + gap), by, BOTTOM_W, BOTTOM_H)})
	# Leave button.
	_slots.append({"kind": "leave", "index": 0,
		"rect": Rect2((size.x - LEAVE_W) * 0.5, size.y - LEAVE_H - 8.0, LEAVE_W, LEAVE_H)})


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _abilities_menu and _abilities_menu.visible:
		return   # the Abilities menu handles its own keys
	if _pause_menu and _pause_menu.visible:
		return   # so does the pause menu
	if _popup and _popup.visible:
		return   # the popup handles its own "press any button"
	if event.is_action_pressed("pause") and _picker.is_empty():
		if is_paused:
			_end_browse()
		_pause_menu.open()
		get_viewport().set_input_as_handled()
		return
	if not is_paused and _info_input(event):
		get_viewport().set_input_as_handled()
		return
	if not _picker.is_empty():
		_picker_input(event)
		get_viewport().set_input_as_handled()
		return
	if is_paused:
		_browse_input(event)
		return

	var dir := Vector2.ZERO
	if event.is_action_pressed("right"):
		dir = Vector2.RIGHT
	elif event.is_action_pressed("left"):
		dir = Vector2.LEFT
	elif event.is_action_pressed("down"):
		dir = Vector2.DOWN
	elif event.is_action_pressed("up"):
		dir = Vector2.UP
	if dir != Vector2.ZERO:
		_move_cursor(dir)
		get_viewport().set_input_as_handled()
		return

	if MenuKeys.is_confirm(event) and not MenuKeys.too_soon(_opened_msec):
		get_viewport().set_input_as_handled()
		_activate(_slots[_cursor])


## The power-up the info icon is about: the highlighted card, or the highlighted row of
## the choice list. {} = none.
func _info_powerup() -> Dictionary:
	if not _picker.is_empty():
		var options: Array = _picker.options
		return options[clampi(int(_picker.cursor), 0, options.size() - 1)] if not options.is_empty() else {}
	if _cursor < _slots.size() and _slots[_cursor].kind == "card":
		return offered[int(_slots[_cursor].index)]
	return {}


## The level its numbers are shown at: the one buying it gives (or the one you have, for
## selling / recycling it or once it's bought).
func _info_level(powerup: Dictionary) -> int:
	var level: int = Stats.get_run_powerup_level(String(powerup.get("id", "")))
	var gain := 1
	if not _picker.is_empty():
		match String(_picker.get("mode", "grant")):
			"grant": gain = 1
			"recycle_raise": gain = 2
			_: gain = 0
	elif card_bought[int(_slots[_cursor].index)]:
		gain = 0
	return clampi(level + gain, 1, PlayerPowerUps.get_max_level(powerup))


func _info_input(event: InputEvent) -> bool:
	var toggle := PowerupInfo.is_info_key(event)
	if event is InputEventMouseButton and _info_center != Vector2.INF:
		toggle = PowerupInfo.is_icon_click(make_input_local(event), _info_center)
	if not toggle or _info_powerup().is_empty():
		return false
	_info_open = not _info_open
	return true


var _info_center := Vector2.INF   # where the icon was drawn last

func _draw_info(beside: Rect2) -> void:
	_info_center = beside.end - Vector2(10, 10)
	PowerupInfo.draw_icon(self, _info_center, _info_open, true, _picker.is_empty())
	if _info_open:
		var p := _info_powerup()
		PowerupInfo.draw_box(self, p, _info_level(p), beside, Rect2(Vector2.ZERO, size), 230.0)


func _move_cursor(dir: Vector2) -> void:
	"""Highlight the closest item in direction `dir` (favoring ones straight
	that way). Nothing that way -> stays put."""
	var from: Vector2 = (_slots[_cursor].rect as Rect2).get_center()
	var best := -1
	var best_score := INF
	for i in _slots.size():
		if i == _cursor:
			continue
		var delta: Vector2 = (_slots[i].rect as Rect2).get_center() - from
		var along := delta.dot(dir)
		if along <= 1.0:
			continue
		var score := along + absf(delta.cross(dir)) * 2.0
		if score < best_score:
			best_score = score
			best = i
	if best >= 0:
		_cursor = best
	elif dir == Vector2.LEFT:
		_start_browse()


# ----- Browsing your power-ups (left panel squares) -----

func _start_browse() -> void:
	if GameShell.powerup_browse_begin():
		is_paused = true
	else:
		_say("No power-ups yet")


func _end_browse() -> void:
	GameShell.powerup_browse_end()
	is_paused = false


func _browse_input(event: InputEvent) -> void:
	var dir := Vector2i.ZERO
	if event.is_action_pressed("right"):
		dir = Vector2i.RIGHT
	elif event.is_action_pressed("left"):
		dir = Vector2i.LEFT
	elif event.is_action_pressed("up"):
		dir = Vector2i.UP
	elif event.is_action_pressed("down"):
		dir = Vector2i.DOWN
	if dir != Vector2i.ZERO:
		if not GameShell.powerup_browse_move(dir):
			_end_browse()   # moved right off the squares - back to the shop
		get_viewport().set_input_as_handled()
	elif MenuKeys.is_confirm(event) or event.is_action_pressed("ui_cancel"):
		_end_browse()
		get_viewport().set_input_as_handled()


func _activate(slot: Dictionary) -> void:
	match String(slot.kind):
		"leave":
			_leave_shop()
		"card":
			_buy_card(int(slot.index))
		"pack":
			_buy_pack(int(slot.index))
		"bottom":
			_buy_bottom(int(slot.index))


func _show_got(powerup_id: String) -> void:
	"""The level pickup popup, for something bought at random."""
	var powerup := PlayerPowerUps.with_level_info(PlayerPowerUps.get_powerup_by_id(powerup_id), Stats.get_owned_level(powerup_id))
	_popup.show_powerup(powerup, PlayerPowerUps.get_accent_color_for_powerup_id(powerup_id))


func _say(text: String) -> void:
	_message = text
	_message_t = 0.0


func _pay(cost: int) -> bool:
	if Stats.spend_currency(cost):
		# Counts toward the "spend $X at the shop" upgrade requirements, and
		# toward Bogo Pogo's free items.
		_bogo_pending += GameProgress.record_shop_spend(cost)
		return true
	_say("Not enough $")
	return false


func _grant(powerup_id: String) -> void:
	"""Keep a power-up for the run (+1 level) and count it as gained."""
	PlayerPowerUps.grant_for_run(powerup_id)
	GameProgress.record_powerup_acquired(powerup_id)


# ---------------------------------------------------------------------------
# Buying
# ---------------------------------------------------------------------------

func _buy_card(i: int) -> void:
	if card_bought[i]:
		return
	if not _pay(_card_cost(i)):
		return
	_grant(offered[i].get("id", ""))
	card_bought[i] = true


func _card_cost(i: int) -> int:
	return PlayerPowerUps.get_shop_price(String(offered[i].get("id", "")))


func _pack_pool(pack_type: String, target_level: int = 1) -> Array:
	"""Power-ups a pack of this color can give right now (eligible, not
	maxed). Rare / limited packs (target_level 2 / 3) only give power-ups
	that have levels and that you don't already have at that level."""
	var base: Array = _gray_pool() if pack_type == "gray" else PlayerPowerUps.get_available_powerups_for_enemy_type(pack_type)
	if target_level <= 1:
		return base
	var out: Array = []
	for p: Dictionary in base:
		if not PlayerPowerUps.is_leveled(p):
			continue
		var target := mini(target_level, PlayerPowerUps.get_max_level(p))
		if Stats.get_run_powerup_level(String(p.get("id", ""))) < target:
			out.append(p)
	return out


func _gray_pool() -> Array:
	var out: Array = []
	for p: Dictionary in PlayerPowerUps.GRAY_POWERUPS:
		if not PlayerPowerUps.is_maxed(p.get("id", "")) and not PlayerPowerUps.is_locked(p.get("id", "")):
			out.append(p)
	return out


func _owned_upgradable() -> Array:
	"""Power-ups kept for the run that can still go up a level."""
	var out: Array = []
	for p: Dictionary in PlayerPowerUps.get_every_powerup():
		var pid: String = p.get("id", "")
		if not PlayerPowerUps.is_leveled(p):
			continue
		if Stats.get_run_powerup_level(pid) > 0 and not PlayerPowerUps.is_maxed(pid):
			out.append(p)
	return out


func _owned_run_powerups() -> Array:
	"""Every power-up kept for the run (what can be scrapped / recycled)."""
	var out: Array = []
	for p: Dictionary in PlayerPowerUps.get_every_powerup():
		if _owned_level(p) > 0:
			out.append(p)
	return out


func _owned_level(p: Dictionary) -> int:
	"""Run level of a power-up you own (plain, non-leveled ones count as Lv1);
	0 = don't own it."""
	var pid: String = p.get("id", "")
	if PlayerPowerUps.is_leveled(p):
		return Stats.get_run_powerup_level(pid)
	return 1 if Stats.count_powerup_copies(pid) > 0 else 0


func _scrap_worth(p: Dictionary) -> int:
	var lv := clampi(_owned_level(p), 1, SCRAP_LEVEL_MULT.size() - 1)
	return int(round(PlayerPowerUps.get_shop_price(String(p.get("id", ""))) * SCRAP_LEVEL_MULT[lv]))


func _scrap(p: Dictionary, full: bool) -> int:
	"""Take the power-up away and pay out its worth (half if not `full`)."""
	var worth := _scrap_worth(p)
	if not full:
		worth /= 2
	Stats.remove_powerup_completely(String(p.get("id", "")))
	Stats.add_currency(worth)
	return worth


func _recycle_raise_options(lower_id: String) -> Array:
	var out: Array = []
	for p: Dictionary in _owned_upgradable():
		if String(p.get("id", "")) != lower_id:
			out.append(p)
	return out


func _buy_pack(i: int) -> void:
	var pack: Dictionary = packs[i]
	if pack.bought:
		return
	var tier := _pack_tier(pack)
	var pool := _pack_pool(String(pack.type), int(tier.level))
	if pool.is_empty():
		_say("Nothing left in this pack")
		return
	if not _pay(int(tier.cost)):
		return
	var got: Dictionary = pool[randi() % pool.size()]
	PlayerPowerUps.grant_for_run_to_level(got.get("id", ""), int(tier.level))
	GameProgress.record_powerup_acquired(got.get("id", ""))
	pack.bought = true
	pack.result = String(got.get("name", ""))
	_show_got(got.get("id", ""))


func _bottom_options(item_id: String) -> Array:
	match item_id:
		"upgrade_random", "upgrade_choice":
			return _owned_upgradable()
		"gray_random", "gray_choice":
			return _gray_pool()
		"scrap_random", "scrap_choice":
			return _owned_run_powerups()
		"heal_common", "heal_rare":
			# Only when you're not already at full health.
			return [{}] if _health_fraction() < 1.0 else []
		"recycler":
			# Needs something to give up AND a different power-up to raise.
			if _owned_upgradable().is_empty() or _owned_run_powerups().size() < 2:
				return []
			return _owned_run_powerups()
	return []


func _empty_message(item_id: String) -> String:
	if item_id.begins_with("upgrade"):
		return "Nothing to upgrade yet"
	if item_id.begins_with("gray"):
		return "No gray power-ups left"
	if item_id == "recycler":
		return "Need 2 power-ups (one can level up)"
	if item_id.begins_with("heal"):
		return "Health is already full"
	return "No power-ups to scrap"


func _buy_bottom(i: int) -> void:
	var entry: Dictionary = bottom[i]
	if entry.bought:
		return
	var item: Dictionary = entry.item
	var options := _bottom_options(String(item.id))
	if options.is_empty():
		_say(_empty_message(String(item.id)))
		return
	var item_id := String(item.id)
	if item_id.ends_with("_choice") or item_id == "recycler":
		if Stats.currency < int(item.cost):
			_say("Not enough $")
			return
		# Pay only once something is picked (see _picker_input()).
		_open_picker(i, item, options, false)
		return
	if not _pay(int(item.cost)):
		return
	entry.bought = true
	entry.result = _apply_random_bottom(item_id, options)


func _picker_mode(item_id: String) -> String:
	if item_id == "scrap_choice":
		return "scrap"
	if item_id == "recycler":
		return "recycle_lower"
	return "grant"


func _open_picker(bottom_index: int, item: Dictionary, options: Array, free: bool) -> void:
	"""The choice list. bottom_index -1 = a Bogo Pogo freebie (free = true:
	nothing to pay)."""
	_picker = {"bottom_index": bottom_index, "item": item, "free": free, "mode": _picker_mode(String(item.id)),
		"options": options, "cursor": 0, "scroll": 0, "lower_id": ""}


func _apply_random_bottom(item_id: String, options: Array) -> String:
	"""Random Upgrade / Gray Booster / Scrapper's Choice: do it now and
	return what it gave (for the "Got:" text)."""
	if item_id.begins_with("heal"):
		return _heal(item_id)
	var got: Dictionary = options[randi() % options.size()]
	var got_name := String(got.get("name", ""))
	if item_id == "scrap_random":
		var worth := _scrap(got, true)
		_say("Scrapped %s: +$ %d" % [got_name, worth])
		return "%s (+$%d)" % [got_name, worth]
	_grant(got.get("id", ""))
	_show_got(got.get("id", ""))
	return got_name


func _health_fraction() -> float:
	"""Health you'll start the next level with, as a fraction of max
	(GameProgress.run_health_fraction; -1 = nothing carried = full)."""
	var f := GameProgress.run_health_fraction
	return 1.0 if f < 0.0 else f


func _heal(item_id: String) -> String:
	"""Common / Rare Recovery: heal a fraction of max health. Health between
	levels is kept as a % of max, so this raises that % (capped at full)."""
	var amount := 0.0
	for it: Dictionary in BOTTOM_ITEMS:
		if String(it.id) == item_id:
			amount = float(it.get("heal", 0.0))
	var before := _health_fraction()
	var after := minf(1.0, before + amount)
	GameProgress.run_health_fraction = after
	var text := "Health %d%% -> %d%%" % [roundi(before * 100.0), roundi(after * 100.0)]
	_say(text)
	return text


func _give_free_item() -> void:
	"""Bogo Pogo (permanent upgrade): a free random item from the bottom of
	the shop (by rarity, any it could give right now). One you'd pick from
	opens its list for free."""
	var items: Array = []
	for it: Dictionary in BOTTOM_ITEMS:
		if not _bottom_options(String(it.id)).is_empty():
			items.append(it)
	if items.is_empty():
		_say("Bogo Buyer: nothing to give you right now")
		return
	var item: Dictionary = items[_weighted_index(items)]
	var item_id := String(item.id)
	var options := _bottom_options(item_id)
	_say("BOGO BUYER! Free %s" % String(item.name))
	if item_id.ends_with("_choice") or item_id == "recycler":
		_open_picker(-1, item, options, true)
		return
	_apply_random_bottom(item_id, options)


func _picker_input(event: InputEvent) -> void:
	var options: Array = _picker.options
	if event.is_action_pressed("down"):
		_picker.cursor = wrapi(int(_picker.cursor) + 1, 0, options.size())
	elif event.is_action_pressed("up"):
		_picker.cursor = wrapi(int(_picker.cursor) - 1, 0, options.size())
	elif event.is_action_pressed("left") or event.is_action_pressed("ui_cancel"):
		if String(_picker.get("mode", "")) == "recycle_raise":
			# Back to choosing what to give up.
			_picker.mode = "recycle_lower"
			_picker.options = _owned_run_powerups()
			_picker.cursor = 0
			_picker.scroll = 0
			_picker.lower_id = ""
		elif bool(_picker.get("free", false)):
			_say("Free item skipped")
			_picker = {}
		else:
			_picker = {}
	elif MenuKeys.is_confirm(event):
		# A Bogo Pogo freebie has no shop slot - results go nowhere.
		var bi := int(_picker.bottom_index)
		var entry: Dictionary = bottom[bi] if bi >= 0 else {"bought": false, "result": ""}
		var item: Dictionary = _picker.item
		var got: Dictionary = options[int(_picker.cursor)]
		var got_name := String(got.get("name", ""))
		match String(_picker.get("mode", "grant")):
			"recycle_lower":
				var raise := _recycle_raise_options(String(got.get("id", "")))
				if raise.is_empty():
					_say("Nothing else to raise")
					return
				_picker.mode = "recycle_raise"
				_picker.lower_id = String(got.get("id", ""))
				_picker.options = raise
				_picker.cursor = 0
				_picker.scroll = 0
				return
			"recycle_raise":
				if _picker_pay(item):
					var lower_id := String(_picker.lower_id)
					var lower_name := String(PlayerPowerUps.get_powerup_by_id(lower_id).get("name", ""))
					Stats.lower_run_powerup_level(lower_id)
					Stats.add_leveled_powerup(String(got.get("id", "")), true, 2)
					entry["bought"] = true
					entry["result"] = "%s -1, %s +2" % [lower_name, got_name]
			"scrap":
				if _picker_pay(item):
					var worth := _scrap(got, false)
					entry["bought"] = true
					entry["result"] = "%s (+$%d)" % [got_name, worth]
					_say("Scrapped %s: +$ %d" % [got_name, worth])
			_:
				if _picker_pay(item):
					_grant(got.get("id", ""))
					entry["bought"] = true
					entry["result"] = got_name
		_picker = {}


func _picker_pay(item: Dictionary) -> bool:
	if bool(_picker.get("free", false)):
		return true
	return _pay(int(item.cost))


func _leave_shop() -> void:
	set_process(false)
	if is_paused:
		_end_browse()
	# Opened from the Test menu (a_test's shop test), not a run - go back.
	if TestOptions.launched_from_test_menu and not GameProgress.is_active():
		GameShell.change_scene("res://levels/test_menu.tscn")
		return
	GameProgress.on_level_won()


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _pack_color(pack_type: String) -> Color:
	if pack_type == "gray":
		return PlayerPowerUps.GRAY_ACCENT_COLOR
	return PlayerPowerUps.ENEMY_TYPE_ACCENT_COLORS.get(pack_type, PlayerPowerUps.DEFAULT_ACCENT_COLOR)


func _pack_name(pack: Dictionary) -> String:
	"""Shown name of a pack (the sheet calls them Parts): "YELLOW PART",
	"PRECIOUS YELLOW PART" (rare), "PRIZED YELLOW PART" (limited)."""
	return String(_pack_tier(pack).get("prefix", "")) + _pack_title(String(pack.type)) + " PART"


func _pack_title(pack_type: String) -> String:
	if pack_type == "gray":
		return "GRAY"
	return PlayerPowerUps.ENEMY_TYPE_TITLES.get(pack_type, pack_type.to_upper())


func _selected(kind: String, index: int) -> bool:
	if _cursor >= _slots.size():
		return false
	return _slots[_cursor].kind == kind and int(_slots[_cursor].index) == index


func _pulse_border() -> Color:
	return Color(GOLD, 0.6 + 0.4 * sin(pulse_time * 4.0))


func _price_color(cost: int, bought: bool) -> Color:
	if bought:
		return SOLD
	return GOLD if Stats.currency >= cost else TOO_POOR


func _draw() -> void:
	_info_center = Vector2.INF
	if _info_powerup().is_empty():
		_info_open = false
	draw_rect(Rect2(Vector2.ZERO, size), BG, true)
	for star in stars:
		draw_circle(star, 1.0, Color(1, 1, 1, 0.5))

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(MARGIN, 20), "* SHOP *", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
	var money := "$ %d" % Stats.currency
	var mw := font.get_string_size(money, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, Vector2(size.x - MARGIN - mw, 20), money, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.9, 1.0))
	if _message != "":
		var w := font.get_string_size(_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_string(font, Vector2((size.x - w) * 0.5, 20), _message, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, TOO_POOR)

	if offered.is_empty():
		draw_string(font, Vector2(MARGIN + 10, HEADER_H + 40), "No power-ups left to sell you!", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, SUBTEXT)

	# Packs column heading.
	var px := _right_col_x()
	draw_string(font, Vector2(px, HEADER_H + 14), "PACKS", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, SUBTEXT)

	for slot in _slots:
		match String(slot.kind):
			"card":
				_draw_card(int(slot.index), slot.rect, font)
			"pack":
				_draw_pack(int(slot.index), slot.rect, font)
			"bottom":
				_draw_bottom(int(slot.index), slot.rect, font)
			"leave":
				_draw_leave(slot.rect, font)

	# What the highlighted pack / bottom item does; status notes beside the
	# highlighted card.
	if _picker.is_empty() and not is_paused and _cursor < _slots.size():
		var slot: Dictionary = _slots[_cursor]
		if slot.kind == "pack" or slot.kind == "bottom":
			_draw_item_tip(slot, font)
		elif slot.kind == "card":
			_draw_status_notes(PlayerPowerUps.status_notes(offered[int(slot.index)]), slot.rect, font)
			_draw_info(slot.rect)

	var hint := "Left: your power-ups" if not is_paused else "Right / J / Esc: back to the shop"
	draw_string(font, Vector2(MARGIN, size.y - 10), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, SUBTEXT)

	if not _picker.is_empty():
		_draw_picker(font)


func _draw_card(index: int, rect: Rect2, font: Font) -> void:
	var powerup: Dictionary = offered[index]
	var pid: String = powerup.get("id", "")
	var color := PlayerPowerUps.get_accent_color_for_powerup_id(pid)
	var bought: bool = card_bought[index]
	var selected := _selected("card", index)

	# Background tinted with the power-up's color, border in its color.
	draw_rect(rect, BOX, true)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 14)), Color(color, 0.85), true)
	draw_rect(rect, _pulse_border() if selected else Color(color, 0.9), false, 3.0 if selected else 2.0)

	var x := rect.position.x + 5
	var w := rect.size.x - 10
	# Name: shrink until every word fits the card's width (long names like
	# CROSS-POLLINATION), then wrap.
	var name_text := String(powerup.get("name", "?")).to_upper()
	var name_size := PlayerPowerUps.fit_font_size(name_text, w, 8, 5)
	var name_lines := _wrap_lines(font, name_text, w, name_size)
	var y := rect.position.y + 26.0
	for line in name_lines:
		draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, color)
		y += name_size + 3.0
	# Description: below the name, shrunk if needed so it ends above the
	# level badge / price at the bottom of the card.
	var desc := String(powerup.get("description", ""))
	var desc_top := y + 6.0
	var desc_bottom := rect.end.y - 28.0
	var desc_size := PlayerPowerUps.fit_font_size(desc, w, 7, 5)
	while desc_size > 5 and _wrap_lines(font, desc, w, desc_size).size() * (desc_size + 3.0) > desc_bottom - desc_top:
		desc_size -= 1
	_draw_wrapped_text(font, desc, x, desc_top + desc_size, w, desc_size, SUBTEXT)

	if PlayerPowerUps.is_leveled(powerup):
		var shown_level: int = Stats.get_run_powerup_level(pid) + (0 if bought else 1)
		var badge := PlayerPowerUps.level_badge_text(shown_level, PlayerPowerUps.get_max_level(powerup))
		draw_string(font, Vector2(x, rect.end.y - 18), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, PlayerPowerUps.level_color(shown_level))
	var price := PlayerPowerUps.get_shop_price(pid)
	var status := "OWNED" if bought else "$ %d" % price
	draw_string(font, Vector2(x, rect.end.y - 6), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, _price_color(price, bought))


func _draw_pack(index: int, rect: Rect2, font: Font) -> void:
	var pack: Dictionary = packs[index]
	var tier := _pack_tier(pack)
	var cost := int(tier.cost)
	var color := _pack_color(String(pack.type))
	var selected := _selected("pack", index)
	var sq := Rect2(rect.position, Vector2(PACK_SIZE, PACK_SIZE))
	draw_rect(sq, Color(color, 0.35) if pack.bought else color, true)
	# Rarity border (red = rare, gold = limited edition) inside; the
	# highlight goes outside it so both show.
	var tier_border: Color = tier.border
	var is_special := String(tier.label) != ""
	draw_rect(sq.grow(-1.5), tier_border, false, 3.0 if is_special else 1.0)
	if selected:
		draw_rect(sq.grow(2.0), _pulse_border(), false, 2.0)
	if pack.bought:
		draw_string(font, Vector2(sq.position.x + 4, sq.get_center().y + 3), "SOLD", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, SOLD)
	var tx := sq.end.x + 5
	var tw := rect.end.x - tx
	var ptext := _pack_name(pack)
	draw_string(font, Vector2(tx, rect.position.y + 10), ptext, HORIZONTAL_ALIGNMENT_LEFT, -1,
		PlayerPowerUps.fit_font_size(ptext.replace(" ", "_"), tw, 8, 5), color)
	if is_special:
		var label := "%s - Lv %d" % [String(tier.label), int(tier.level)]
		draw_string(font, Vector2(tx, rect.position.y + 22), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			PlayerPowerUps.fit_font_size(label.replace(" ", "_"), tw, 7, 5), tier_border)
	else:
		draw_string(font, Vector2(tx, rect.position.y + 22), "Random power-up", HORIZONTAL_ALIGNMENT_LEFT, -1,
			PlayerPowerUps.fit_font_size("Random_power-up", tw, 7, 5), SUBTEXT)
	draw_string(font, Vector2(tx, rect.position.y + 36), "BOUGHT" if pack.bought else "$ %d" % cost,
		HORIZONTAL_ALIGNMENT_LEFT, tw, 8, _price_color(cost, pack.bought))
	if pack.bought and pack.result != "":
		_draw_wrapped_text(font, "Got: " + String(pack.result), rect.position.x, rect.end.y + 10, rect.size.x, 7, color)


func _draw_bottom(index: int, rect: Rect2, font: Font) -> void:
	"""A simple shape per item (description pops up when highlighted -
	_draw_item_tip()): Random Upgrade = up arrow, Chosen Upgrade = up arrow
	in a ring, Gray Booster = gray circle, Gray Pick = gray diamond,
	Common Recovery = red plus, Rare Recovery = red plus in a ring."""
	var entry: Dictionary = bottom[index]
	var item: Dictionary = entry.item
	var color := _bottom_color(String(item.id))
	if entry.bought:
		color = Color(color, 0.35)
	var selected := _selected("bottom", index)
	var c := Vector2(rect.get_center().x, rect.position.y + SHAPE_SIZE * 0.5 + 2.0)
	var r := SHAPE_SIZE * 0.5
	if selected:
		draw_arc(c, r + 4.0, 0.0, TAU, 32, _pulse_border(), 2.0)
	match String(item.id):
		"upgrade_random":
			_draw_up_arrow(c, r, color)
		"upgrade_choice":
			draw_arc(c, r, 0.0, TAU, 32, color, 2.0)
			_draw_up_arrow(c, r * 0.7, color)
		"gray_random":
			draw_circle(c, r, color)
		"gray_choice":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), color)
		"scrap_random":
			_draw_coin(c, r, color, font)
		"scrap_choice":
			draw_arc(c, r, 0.0, TAU, 32, color, 2.0)
			_draw_coin(c, r * 0.7, color, font)
		"recycler":
			_draw_recycle(c, r, color)
		"heal_common":
			_draw_cross(c, r * 0.8, color)
		"heal_rare":
			draw_arc(c, r, 0.0, TAU, 32, color, 2.0)
			_draw_cross(c, r * 0.7, color)
	if entry.bought:
		draw_string(font, c + Vector2(-11, 3), "SOLD", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, SOLD)
	var name_text := String(item.name).to_upper()
	var name_fs := PlayerPowerUps.fit_font_size(name_text.replace(" ", "_"), rect.size.x, 7, 5)
	var nw := font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
	draw_string(font, Vector2(rect.get_center().x - nw * 0.5, rect.position.y + SHAPE_SIZE + 13), name_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs, GOLD if selected else TEXT)
	var price := "BOUGHT" if entry.bought else "$ %d" % int(item.cost)
	var pw := font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_string(font, Vector2(rect.get_center().x - pw * 0.5, rect.end.y), price, HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
		_price_color(int(item.cost), entry.bought))


func _bottom_color(item_id: String) -> Color:
	if item_id.begins_with("gray"):
		return PlayerPowerUps.GRAY_ACCENT_COLOR
	if item_id.begins_with("scrap"):
		return Color(1.0, 0.78, 0.3)
	if item_id == "recycler":
		return Color(0.45, 0.9, 0.5)
	if item_id.begins_with("heal"):
		return Color(1.0, 0.4, 0.45)
	return Color(0.55, 0.85, 1.0)


func _draw_cross(c: Vector2, r: float, color: Color) -> void:
	"""Recovery items: a plus sign (Rare Recovery adds a ring around it)."""
	var t := r * 0.38
	draw_rect(Rect2(c + Vector2(-t, -r), Vector2(t * 2.0, r * 2.0)), color, true)
	draw_rect(Rect2(c + Vector2(-r, -t), Vector2(r * 2.0, t * 2.0)), color, true)


func _draw_coin(c: Vector2, r: float, color: Color, font: Font) -> void:
	"""Scrapper items: a coin with a $ on it."""
	draw_circle(c, r * 0.8, color)
	draw_arc(c, r * 0.8, 0.0, TAU, 24, Color(0, 0, 0, 0.5), 1.0)
	var fs := maxi(int(r * 1.1), 6)
	var dw := font.get_string_size("$", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, c + Vector2(-dw * 0.5, fs * 0.35), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.15, 0.1, 0.0))


func _draw_recycle(c: Vector2, r: float, color: Color) -> void:
	"""Recycler: a down arrow (left) and an up arrow (right)."""
	var a := r * 0.45
	var lx := c.x - r * 0.5
	var rx := c.x + r * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(lx, c.y + r * 0.8), Vector2(lx - a, c.y), Vector2(lx + a, c.y)]), Color(color, 0.6))
	draw_rect(Rect2(Vector2(lx - a * 0.4, c.y - r * 0.7), Vector2(a * 0.8, r * 0.7)), Color(color, 0.6), true)
	draw_colored_polygon(PackedVector2Array([Vector2(rx, c.y - r * 0.8), Vector2(rx - a, c.y), Vector2(rx + a, c.y)]), color)
	draw_rect(Rect2(Vector2(rx - a * 0.4, c.y), Vector2(a * 0.8, r * 0.7)), color, true)


func _draw_up_arrow(c: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, 0), c + Vector2(-r * 0.8, 0)]), color)
	draw_rect(Rect2(c + Vector2(-r * 0.3, 0), Vector2(r * 0.6, r * 0.8)), color, true)


func _draw_item_tip(slot: Dictionary, font: Font) -> void:
	"""Box describing the highlighted pack / bottom item, next to it."""
	var title := ""
	var body := ""
	var color := TEXT
	var index := int(slot.index)
	if slot.kind == "pack":
		var pack: Dictionary = packs[index]
		var tier := _pack_tier(pack)
		color = _pack_color(String(pack.type))
		var tname := _pack_title(String(pack.type))
		match String(pack.get("rarity", "common")):
			"rare":
				title = _pack_name(pack) + " - $ %d" % int(tier.cost)
				body = "Gives a random %s power-up at level 2 (raised to Lv2 if you have it lower)." % tname.to_lower()
			"very rare":
				title = _pack_name(pack) + " - $ %d" % int(tier.cost)
				body = "Limited edition! Gives a random %s power-up at level 3 (its max if lower)." % tname.to_lower()
			_:
				title = _pack_name(pack) + " - $ %d" % int(tier.cost)
				body = "Gives a random %s power-up you can get right now (new, or +1 level if you already have it)." % tname.to_lower()
		if pack.bought:
			body = "Got: " + String(pack.result)
	else:
		var entry: Dictionary = bottom[index]
		var item: Dictionary = entry.item
		color = _bottom_color(String(item.id))
		title = String(item.name).to_upper() + " - $ %d" % int(item.cost)
		body = String(item.description)
		if entry.bought:
			body = "Got: " + String(entry.result)
	var lines := _wrap_lines(font, body, TIP_W - 12, 7)
	var h := 22.0 + lines.size() * 10.0
	var anchor: Rect2 = slot.rect
	# Packs (right column): to the left of the pack. Bottom items: above.
	var pos: Vector2
	if slot.kind == "pack":
		pos = Vector2(anchor.position.x - TIP_W - 6.0, anchor.position.y)
	else:
		pos = Vector2(anchor.get_center().x - TIP_W * 0.5, anchor.position.y - h - 6.0)
	pos.x = clampf(pos.x, 2.0, size.x - TIP_W - 2.0)
	pos.y = clampf(pos.y, 2.0, size.y - h - 2.0)
	var box := Rect2(pos, Vector2(TIP_W, h))
	draw_rect(box, Color(0.03, 0.03, 0.08, 0.97), true)
	draw_rect(Rect2(box.position, Vector2(TIP_W, 3)), color, true)
	draw_rect(box, Color(color, 0.9), false, 1.0)
	var title_size := 8
	while title_size > 5 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > TIP_W - 12:
		title_size -= 1
	draw_string(font, pos + Vector2(6, 15), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, color)
	for i in lines.size():
		draw_string(font, pos + Vector2(6, 27 + i * 10.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, TEXT)


const NOTE_W := 80.0

func _status_notes_size(notes: Array, font: Font) -> Vector2:
	var h := 0.0
	for note: Dictionary in notes:
		h += 14.0 + _wrap_lines(font, String(note.text), NOTE_W - 8.0, 6).size() * 8.0 + 3.0
	return Vector2(NOTE_W, maxf(h - 3.0, 0.0))


func _draw_status_notes(notes: Array, anchor: Rect2, font: Font) -> void:
	"""Small boxes explaining the statuses a power-up involves, stacked
	(with a gap, never overlapping) to the right of `anchor`, or to its left
	if there's no room on the right."""
	if notes.is_empty():
		return
	var total := _status_notes_size(notes, font)
	var x := anchor.end.x + 4.0
	if x + NOTE_W > size.x - 2.0:
		x = anchor.position.x - NOTE_W - 4.0
	x = clampf(x, 2.0, size.x - NOTE_W - 2.0)
	var y := clampf(anchor.position.y, 2.0, maxf(size.y - total.y - 2.0, 2.0))
	for note: Dictionary in notes:
		var lines := _wrap_lines(font, String(note.text), NOTE_W - 8.0, 6)
		var h := 14.0 + lines.size() * 8.0
		var box := Rect2(x, y, NOTE_W, h)
		draw_rect(box, Color(0.03, 0.03, 0.08, 0.97), true)
		draw_rect(box, note.color, false, 1.0)
		draw_string(font, Vector2(x + 4, y + 9), String(note.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, note.color)
		for i in lines.size():
			draw_string(font, Vector2(x + 4, y + 17 + i * 8.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, TEXT)
		y += h + 3.0


func _wrap_lines(font: Font, text: String, max_width: float, font_size: int) -> Array:
	var out: Array = []
	var line := ""
	for word in text.split(" "):
		var candidate := line + (" " if line != "" else "") + word
		if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width and line != "":
			out.append(line)
			line = word
		else:
			line = candidate
	if line != "":
		out.append(line)
	return out


func _draw_leave(rect: Rect2, font: Font) -> void:
	var selected := _selected("leave", 0)
	draw_rect(rect, Color(0.18, 0.15, 0.05, 1.0) if selected else BOX, true)
	draw_rect(rect, _pulse_border() if selected else Color(0.5, 0.52, 0.62, 0.9), false, 3.0 if selected else 2.0)
	var label := "> LEAVE SHOP <" if selected else "LEAVE SHOP"
	var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	draw_string(font, Vector2(rect.position.x + (rect.size.x - ts.x) * 0.5, rect.get_center().y + ts.y * 0.35),
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, GOLD if selected else TEXT)


const PICKER_ROWS := 10
const PICKER_ROW_H := 14.0

func _draw_picker(font: Font) -> void:
	"""The choice list for "Chosen Upgrade" / "Gray Pick" / "Targeted
	Scrapper" / "Recycler" (two steps)."""
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6), true)
	var options: Array = _picker.options
	var item: Dictionary = _picker.item
	var free := bool(_picker.get("free", false))
	var rows := mini(options.size(), PICKER_ROWS)
	# Description of the highlighted power-up.
	var hp: Dictionary = options[clampi(int(_picker.cursor), 0, options.size() - 1)]
	# Leave room beside the list for its status notes, so they never cover it.
	var hp_notes: Array = PlayerPowerUps.status_notes(hp)
	var notes_room := (NOTE_W + 6.0) if not hp_notes.is_empty() else 0.0
	var w := minf(size.x - 40.0 - notes_room, 260.0)
	var mode := String(_picker.get("mode", "grant"))
	var desc := String(hp.get("description", ""))
	var desc_lines := _wrap_lines(font, desc, w - 16, 7)
	var desc_h := 8.0 + desc_lines.size() * 10.0
	var h := 40.0 + rows * PICKER_ROW_H + desc_h
	var box := Rect2((size.x - w - notes_room) * 0.5, (size.y - h) * 0.5, w, h)
	draw_rect(box, BOX, true)
	draw_rect(box, GOLD, false, 2.0)
	var ptitle := "%s - $ %d" % [String(item.name).to_upper(), int(item.cost)]
	if mode == "recycle_lower":
		ptitle = "RECYCLER: GIVE UP 1 LEVEL OF..."
	elif mode == "recycle_raise":
		ptitle = "RECYCLER: RAISE BY 2 ($ %d)" % int(item.cost)
	if free:
		ptitle = "BOGO BUYER: FREE " + String(item.name).to_upper()
	var ptitle_size := 9
	while ptitle_size > 6 and font.get_string_size(ptitle, HORIZONTAL_ALIGNMENT_LEFT, -1, ptitle_size).x > w - 16:
		ptitle_size -= 1
	draw_string(font, box.position + Vector2(8, 14), ptitle, HORIZONTAL_ALIGNMENT_LEFT, -1, ptitle_size, GOLD)
	draw_string(font, box.position + Vector2(8, h - 6), "J/Space: pick    Left/Esc: cancel",
		HORIZONTAL_ALIGNMENT_LEFT, w - 16, 7, SUBTEXT)
	# Description area, under the list.
	var dy := box.position.y + 22.0 + rows * PICKER_ROW_H + 2.0
	draw_line(Vector2(box.position.x + 6, dy), Vector2(box.end.x - 6, dy), Color(GOLD, 0.3), 1.0)
	for i in desc_lines.size():
		draw_string(font, Vector2(box.position.x + 8, dy + 11.0 + i * 10.0), desc_lines[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 7, TEXT)
	_draw_status_notes(hp_notes, box, font)

	# Keep the highlighted row in view.
	var cur := int(_picker.cursor)
	var scroll := int(_picker.scroll)
	if cur < scroll:
		scroll = cur
	elif cur >= scroll + rows:
		scroll = cur - rows + 1
	_picker.scroll = scroll

	for r in rows:
		var i := scroll + r
		if i >= options.size():
			break
		var p: Dictionary = options[i]
		var pid: String = p.get("id", "")
		var y := box.position.y + 22.0 + r * PICKER_ROW_H
		var row := Rect2(box.position.x + 4, y, w - 8, PICKER_ROW_H - 2)
		if i == cur:
			draw_rect(row, Color(GOLD, 0.2), true)
		var color := PlayerPowerUps.get_accent_color_for_powerup_id(pid)
		draw_rect(Rect2(row.position + Vector2(3, 3), Vector2(6, 6)), color, true)
		var pname := String(p.get("name", "?"))
		var pname_size := 8
		while pname_size > 5 and font.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, pname_size).x > w - 72:
			pname_size -= 1
		draw_string(font, row.position + Vector2(13, 9), pname, HORIZONTAL_ALIGNMENT_LEFT, -1, pname_size,
			GOLD if i == cur else TEXT)
		var to_text := _picker_row_text(p, mode)
		var lv: int = Stats.get_run_powerup_level(pid)
		draw_string(font, Vector2(row.end.x - 52, row.position.y + 9), to_text, HORIZONTAL_ALIGNMENT_LEFT, 50, 7,
			GOLD if mode == "scrap" else PlayerPowerUps.level_color(lv + 1))
	_draw_info(box)


func _picker_row_text(p: Dictionary, mode: String) -> String:
	"""Right-hand text on a choice-list row."""
	var lv := _owned_level(p)
	match mode:
		"scrap":
			return "+$ %d" % (_scrap_worth(p) / 2)
		"recycle_lower":
			return "Lv %d -> %d" % [lv, lv - 1] if lv > 1 else "Lose it"
		"recycle_raise":
			var top := PlayerPowerUps.get_max_level(p)
			return "Lv %d -> %d" % [lv, mini(lv + 2, top)]
	return "Lv %d -> %d" % [lv, lv + 1] if lv > 0 else "New"


func _draw_wrapped_text(font: Font, text: String, x: float, y: float, max_width: float, font_size: int, color: Color) -> void:
	"""Manual word-wrap since these cards are hand-drawn rather than backed
	by a Label's autowrap."""
	var words := text.split(" ")
	var line := ""
	var line_y := y
	var line_height := font_size + 3
	for word in words:
		var candidate := line + (" " if line != "" else "") + word
		var w: float = font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if w > max_width and line != "":
			draw_string(font, Vector2(x, line_y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			line = word
			line_y += line_height
		else:
			line = candidate
	if line != "":
		draw_string(font, Vector2(x, line_y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

extends Control
const MenuKeys := preload("res://menu_keys.gd")   # shared menu keys: WASD/arrows + J/Space/Enter
const POWERUP_POPUP_SCENE := preload("res://powerup_popup.tscn")
const TestOptions := preload("res://test_options.gd")
const Upgrades := preload("res://upgrades.gd")
const PowerupInfo := preload("res://powerup_info.gd")   # info icon (I key): the detailed description
const ACTIVE_ABILITIES_MENU_SCRIPT := preload("res://active_abilities_menu.gd")
const MAP_PAUSE_MENU_SCRIPT := preload("res://map_pause_menu.gd")   # P: Continue / Abilities / Quit

## The shop: a self checkout screen, reached by landing on an overworld shop node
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
##   +-------------------------------------------------+
##   | SELF CHECKOUT                    BALANCE $ 5000 |
##   | [A LA CARTE   ]  | A LA CARTE                 | |
##   | [SURPRISE ME  ]  | [] name, description  $    | |
##   | [BITS AND BOBS]  | [] name, description  $    | |
##   | [TAKEOUT ITEMS]  | details / status notes     | |
##   | ITEMS 0 TOTAL $0 [         CHECKOUT           ] |
##   +-------------------------------------------------+
##
## The boxes on the left are the CATEGORIES; highlighting one shows what's in it on the
## right. Takeout items is empty for now. Checkout leaves the shop. Buying anything asks
## "All purchases are final..." first (_ask()) - for an item with a choice list, once
## something is picked from it. Free items (Bogo) don't ask. Only boxes and text, all
## drawn in code: colors are the constants under "Look".
##
##   A la carte (3) - random power-ups (PlayerPowerUps.get_random_shop_offers()),
##                    with a box in the power-up's color. Each power-up has
##                    its own price: PlayerPowerUps.SHOP_PRICES (default
##                    DEFAULT_SHOP_PRICE), the "Shop price" column of the sheet.
##   Surprise me (2) - packs: a colored square; buying it gives a random power-up of
##                    that color (yellow / orange / white / gray). Each pack
##                    also rolls a rarity (RARITY_WEIGHTS): common = +1 level
##                    ($1500), rare (red border) = the power-up at Lv2
##                    ($2000), limited edition (gold border) = Lv3 ($2500).
##                    See PACK_TIERS.
##   Bits and bobs (2) - two of BOTTOM_ITEMS ("bottom" in the code), drawn by rarity weight:
##                    upgrade a random power-up you own, upgrade one you
##                    choose, a random gray power-up, or a gray power-up you
##                    choose. The "choose" ones open a list first; you only
##                    pay once you've picked.
##
## Anything random (a pack, Random Upgrade, Gray Booster) shows what you got
## in the same popup as picking up a power-up in a level (powerup_popup.tscn).
## When the highlighted power-up involves a status (pollinated / sticky / seeded), the
## space under the list explains it (PlayerPowerUps.status_notes()). The I key or the info
## icon shows its detailed description there instead.
##
## Mouse: hover and click. Keys: arrows / WASD to move, J / Space / Enter to select. Right
## goes from the categories to the items, left goes back. Left from the categories moves
## into the power-up squares on the left panel (GameShell powerup browsing, same as the
## pause menu); Right off the squares, or J / Esc, comes back. In a choice list: Up/Down to
## move, J / Space / Enter to pick, Left (or Esc) to cancel.
##
## RARITY: every pack and bottom item has a rarity ("common", "rare",
## "very rare"); RARITY_WEIGHTS sets how often each turns up. The draw rates
## these give are written out in the "Shop Items" tab of the sheet (Weight /
## Chance columns and the DRAW RATES block under the items) - update it if
## you change the weights.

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

# ----- Look -----
const CATEGORIES := [
	{"kind": "card", "title": "A LA CARTE", "color": Color(0.16, 0.42, 0.82)},
	{"kind": "pack", "title": "SURPRISE ME", "color": Color(0.82, 0.24, 0.4)},
	{"kind": "bottom", "title": "BITS AND BOBS", "color": Color(0.5, 0.3, 0.75)},
	{"kind": "takeout", "title": "TAKEOUT ITEMS", "color": Color(0.05, 0.52, 0.55)},
]
const BG := Color(1, 1, 1)                      # the whole screen
const PANEL := Color(0.93, 0.94, 0.96)          # behind the items
const BOX := Color(1, 1, 1)                     # an item, a popup
const LINE := Color(0.72, 0.75, 0.8)            # thin borders
const TEXT := Color(0.1, 0.12, 0.17)
const SUBTEXT := Color(0.36, 0.39, 0.46)
const BUY := Color(0.1, 0.58, 0.3)              # price box, checkout, YES
const TOO_POOR := Color(0.78, 0.2, 0.2)         # price you can't pay, NO, messages
const SOLD := Color(0.6, 0.63, 0.68)

const MARGIN := 8.0
const TOP := 34.0            # categories and items start here (title and messages above)
const CAT_W := 94.0
const CAT_GAP := 6.0
const FOOTER_H := 26.0       # checkout
const HEADING_H := 18.0
const ROW_H := 52.0
const ROW_GAP := 4.0
const PRICE_W := 52.0
const CONFIRM_TEXT := "All purchases are final. Are you confident in your selection?"

enum Area { CATEGORIES, ITEMS, CHECKOUT }
var _area: int = Area.CATEGORIES
var _category := 0
var _item := 0               # highlighted row of the category
var _items_bought := 0       # this visit, for the total at the bottom
var _spent := 0

# "Are you confident": {title, price, yes (Callable), cursor (0 yes / 1 no), opened}.
# Empty when closed.
var _confirm: Dictionary = {}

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

# The Abilities menu (active_abilities_menu.gd) opens by itself only at checkout, and only
# if something bought has no free box, or it's the first power-up ever kept (it explains
# itself then) - see _leave_shop(). Before that: P (pause) > Abilities.
var _abilities_menu: Control
var _info_open := false   # the highlighted power-up's detailed description
var _leaving := false      # checked out; waiting for the Abilities menu to be closed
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
	_abilities_menu.closed.connect(_on_abilities_menu_closed)

	_pause_menu = MAP_PAUSE_MENU_SCRIPT.new()
	add_child(_pause_menu)
	_pause_menu.closed.connect(func(): _opened_msec = Time.get_ticks_msec())

	set_process(true)


func _on_abilities_menu_closed() -> void:
	_opened_msec = Time.get_ticks_msec()
	if _leaving:
		_leave_shop()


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


func _process(delta: float) -> void:
	if (_abilities_menu and _abilities_menu.visible) or (_pause_menu and _pause_menu.visible):
		queue_redraw()
		return
	# Bogo Pogo free items, one at a time once nothing else is open.
	if _bogo_pending > 0 and _picker.is_empty() and _confirm.is_empty() and not (_popup and _popup.visible):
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

func _category_rect(i: int) -> Rect2:
	var h := (size.y - TOP - FOOTER_H - MARGIN * 2.0 - CAT_GAP * (CATEGORIES.size() - 1)) / CATEGORIES.size()
	return Rect2(MARGIN, TOP + i * (h + CAT_GAP), CAT_W, h)


func _panel_rect() -> Rect2:
	var x := MARGIN * 2.0 + CAT_W
	return Rect2(x, TOP, size.x - x - MARGIN, size.y - TOP - FOOTER_H - MARGIN * 2.0)


func _row_rect(i: int) -> Rect2:
	var panel := _panel_rect()
	return Rect2(panel.position.x + 4.0, panel.position.y + HEADING_H + 4.0 + i * (ROW_H + ROW_GAP), panel.size.x - 8.0, ROW_H)


## Under the items: the detailed description or the status notes.
func _notes_rect() -> Rect2:
	var panel := _panel_rect()
	var y := _row_rect(maxi(_item_count(), 1)).position.y
	return Rect2(panel.position.x + 4.0, y, panel.size.x - 8.0, panel.end.y - y - 4.0)


func _checkout_rect() -> Rect2:
	var panel := _panel_rect()
	return Rect2(panel.position.x, size.y - MARGIN - FOOTER_H, panel.size.x, FOOTER_H)


func _confirm_rect() -> Rect2:
	var box := Vector2(minf(220.0, size.x - 20.0), 118.0)
	return Rect2(((size - box) / 2.0).floor(), box)


## The YES (0) / NO (1) button.
func _answer_rect(i: int) -> Rect2:
	var box := _confirm_rect()
	var w := (box.size.x - 30.0) / 2.0
	return Rect2(box.position.x + 10.0 + i * (w + 10.0), box.end.y - 32.0, w, 22.0)


func _kind() -> String:
	return CATEGORIES[_category].kind


func _item_count() -> int:
	match _kind():
		"card": return offered.size()
		"pack": return packs.size()
		"bottom": return bottom.size()
	return 0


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
	if event.is_action_pressed("pause") and _picker.is_empty() and _confirm.is_empty():
		if is_paused:
			_end_browse()
		_pause_menu.open()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		return   # _gui_input()
	if not is_paused and PowerupInfo.is_info_key(event) and _toggle_info():
		get_viewport().set_input_as_handled()
		return
	if not _confirm.is_empty():
		_confirm_input(event)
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
		_select()


## The power-up the info icon is about: the highlighted card, or the highlighted row of
## the choice list. {} = none.
func _info_powerup() -> Dictionary:
	if not _picker.is_empty():
		var options: Array = _picker.options
		return options[clampi(int(_picker.cursor), 0, options.size() - 1)] if not options.is_empty() else {}
	if _area == Area.ITEMS and _kind() == "card" and _item < offered.size():
		return offered[_item]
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
	elif card_bought[_item]:
		gain = 0
	return clampi(level + gain, 1, PlayerPowerUps.get_max_level(powerup))


func _toggle_info() -> bool:
	if _info_powerup().is_empty():
		return false
	_info_open = not _info_open
	return true


var _info_center := Vector2.INF   # where the info icon was drawn last

func _move_cursor(dir: Vector2) -> void:
	match _area:
		Area.CATEGORIES:
			if dir == Vector2.LEFT:
				_start_browse()
			elif dir == Vector2.RIGHT:
				_enter_items()
			elif dir == Vector2.UP:
				_category = maxi(_category - 1, 0)
			elif _category + 1 < CATEGORIES.size():
				_category += 1
			else:
				_area = Area.CHECKOUT
		Area.ITEMS:
			if dir == Vector2.LEFT:
				_area = Area.CATEGORIES
			elif dir == Vector2.UP:
				_item = maxi(_item - 1, 0)
			elif dir == Vector2.DOWN:
				if _item + 1 < _item_count():
					_item += 1
				else:
					_area = Area.CHECKOUT
		Area.CHECKOUT:
			if dir == Vector2.UP:
				if _item_count() > 0:
					_area = Area.ITEMS
					_item = _item_count() - 1
				else:
					_area = Area.CATEGORIES
			elif dir == Vector2.LEFT:
				_area = Area.CATEGORIES


func _enter_items() -> void:
	if _item_count() > 0:
		_area = Area.ITEMS
		_item = clampi(_item, 0, _item_count() - 1)


func _select() -> void:
	match _area:
		Area.CATEGORIES:
			_enter_items()
		Area.ITEMS:
			_try_to_buy(_kind(), _item)
		Area.CHECKOUT:
			_leave_shop()


# ----- Mouse -----

func _gui_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not click and not event is InputEventMouseMotion:
		return
	if click and MenuKeys.too_soon(_opened_msec):
		return
	var at: Vector2 = event.position
	if not _confirm.is_empty():
		for i in 2:
			if _answer_rect(i).has_point(at):
				_confirm.cursor = i
				if click:
					_answer(i == 0)
				return
		return
	if click and _info_center != Vector2.INF and PowerupInfo.is_icon_click(event, _info_center):
		_toggle_info()
		return
	if not _picker.is_empty():
		var layout := _picker_layout()
		for row in int(layout.rows):
			var i: int = int(_picker.scroll) + row
			if i < _picker.options.size() and _picker_row_rect(layout, row).has_point(at):
				_picker.cursor = i
				if click:
					_picker_pick()
				return
		if click and not (layout.box as Rect2).has_point(at):
			_picker_back()
		return
	if is_paused:
		if not click:
			return
		_end_browse()
	for i in CATEGORIES.size():
		if _category_rect(i).has_point(at):
			if _category != i or _area != Area.CATEGORIES:
				_category = i
				_area = Area.CATEGORIES
			return
	for i in _item_count():
		if _row_rect(i).has_point(at):
			_area = Area.ITEMS
			_item = i
			if click:
				_select()
			return
	if _checkout_rect().has_point(at):
		_area = Area.CHECKOUT
		if click:
			_select()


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


## Something was selected: check that it can be bought, then ask.
func _try_to_buy(kind: String, i: int) -> void:
	match kind:
		"card":
			if card_bought[i]:
				return
			_ask_to_buy(String(offered[i].get("name", "")), _card_cost(i), _buy_card.bind(i))
		"pack":
			var pack: Dictionary = packs[i]
			if pack.bought:
				return
			var tier := _pack_tier(pack)
			if _pack_pool(String(pack.type), int(tier.level)).is_empty():
				_say("Nothing left in this pack")
				return
			_ask_to_buy(_pack_name(pack), int(tier.cost), _buy_pack.bind(i))
		"bottom":
			if bottom[i].bought:
				return
			var item: Dictionary = bottom[i].item
			var item_id := String(item.id)
			if _bottom_options(item_id).is_empty():
				_say(_empty_message(item_id))
			elif item_id.ends_with("_choice") or item_id == "recycler":
				_buy_bottom(i)   # opens the choice list, which asks once something is picked
			else:
				_ask_to_buy(String(item.name), int(item.cost), _buy_bottom.bind(i))


func _ask_to_buy(title: String, price: int, yes: Callable) -> void:
	if Stats.currency < price:
		_say("Not enough $")
		return
	_confirm = {"title": title, "price": price, "yes": yes, "cursor": 1, "opened": Time.get_ticks_msec()}


func _confirm_input(event: InputEvent) -> void:
	if event.is_action_pressed("left"):
		_confirm.cursor = 0
	elif event.is_action_pressed("right"):
		_confirm.cursor = 1
	elif event.is_action_pressed("ui_cancel"):
		_answer(false)
	elif MenuKeys.is_confirm(event) and not MenuKeys.too_soon(int(_confirm.opened), 200):
		_answer(int(_confirm.cursor) == 0)


func _answer(yes: bool) -> void:
	var action: Callable = _confirm.yes
	_confirm = {}
	if yes:
		action.call()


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
		_items_bought += 1
		_spent += cost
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
		_picker_back()
	elif MenuKeys.is_confirm(event):
		_picker_pick()


func _picker_back() -> void:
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


## The highlighted row was picked: the Recycler goes on to its second list, everything
## else asks to buy (free items don't).
func _picker_pick() -> void:
	var item: Dictionary = _picker.item
	var got: Dictionary = _picker.options[int(_picker.cursor)]
	if String(_picker.get("mode", "")) == "recycle_lower":
		var raise := _recycle_raise_options(String(got.get("id", "")))
		if raise.is_empty():
			_say("Nothing else to raise")
			return
		_picker.mode = "recycle_raise"
		_picker.lower_id = String(got.get("id", ""))
		_picker.options = raise
		_picker.cursor = 0
		_picker.scroll = 0
	elif bool(_picker.get("free", false)):
		_picker_buy()
	else:
		_ask_to_buy("%s: %s" % [String(item.name), String(got.get("name", "")).trim_prefix("Secondary Shot: ")], int(item.cost), _picker_buy)


func _picker_buy() -> void:
	var options: Array = _picker.options
	# A Bogo Pogo freebie has no shop slot - results go nowhere.
	var bi := int(_picker.bottom_index)
	var entry: Dictionary = bottom[bi] if bi >= 0 else {"bought": false, "result": ""}
	var item: Dictionary = _picker.item
	var got: Dictionary = options[int(_picker.cursor)]
	var got_name := String(got.get("name", ""))
	match String(_picker.get("mode", "grant")):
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
	# Pick what's on before going (once - closing the menu comes back here).
	if not _leaving:
		_leaving = true
		var too_many := Stats.is_over_active_limit()
		if too_many or _abilities_menu.needs_explaining():
			_abilities_menu.open(too_many)
			return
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


func _price_color(cost: int, bought: bool) -> Color:
	if bought:
		return SOLD
	return BUY if Stats.currency >= cost else TOO_POOR


func _draw() -> void:
	_info_center = Vector2.INF
	if _info_powerup().is_empty():
		_info_open = false
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), BG, true)

	draw_string(font, Vector2(MARGIN, 18), "SELF CHECKOUT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	draw_string(font, Vector2(MARGIN, 18), "BALANCE $ %d" % Stats.currency, HORIZONTAL_ALIGNMENT_RIGHT, size.x - MARGIN * 2.0, 10, TEXT)
	if _message != "":
		draw_string(font, Vector2(MARGIN, 29), _message, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, TOO_POOR)
	elif is_paused:
		draw_string(font, Vector2(MARGIN, 29), "Right / J / Esc: back to the shop", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, SUBTEXT)

	for i in CATEGORIES.size():
		_draw_category(font, i)
	_draw_items(font)
	_draw_footer(font)
	if not _confirm.is_empty():
		_draw_confirm(font)
	elif not _picker.is_empty():
		_draw_picker(font)


func _draw_category(font: Font, i: int) -> void:
	var r := _category_rect(i)
	var color: Color = CATEGORIES[i].color
	var open := i == _category
	if open:
		# Joined to the panel it opened.
		draw_rect(Rect2(r.end.x - 1.0, r.position.y, _panel_rect().position.x - r.end.x + 1.0, r.size.y), color, true)
	draw_rect(r, color if open else color.lerp(Color.WHITE, 0.25), true)
	if open and _area == Area.CATEGORIES and not is_paused:
		draw_rect(r.grow(-1.0), TEXT, false, 2.0)
	_draw_centered(font, r.grow(-6.0), CATEGORIES[i].title, 11, Color.WHITE)


## Wrapped text in the middle of a box, as big as fits (up to `font_size`).
func _draw_centered(font: Font, r: Rect2, text: String, font_size: int, color: Color) -> void:
	var fs := PlayerPowerUps.fit_font_size(text, r.size.x, font_size, 5)
	var h := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs).y
	draw_multiline_string(font, Vector2(r.position.x, r.get_center().y - h / 2.0 + font.get_ascent(fs)), text,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, -1, color)


## The right side: what's in the highlighted category.
func _draw_items(font: Font) -> void:
	var panel := _panel_rect()
	var color: Color = CATEGORIES[_category].color
	draw_rect(panel, PANEL, true)
	draw_rect(Rect2(panel.position, Vector2(panel.size.x, HEADING_H)), color, true)
	draw_rect(panel.grow(-1.0), color, false, 2.0)
	draw_string(font, panel.position + Vector2(8, 13), CATEGORIES[_category].title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	if _item_count() == 0:
		_draw_centered(font, Rect2(panel.position + Vector2(0, HEADING_H), panel.size - Vector2(0, HEADING_H)),
			"Nothing here yet", 9, SUBTEXT)
	for i in _item_count():
		match _kind():
			"card":
				_draw_card(font, i)
			"pack":
				_draw_pack(font, i)
			"bottom":
				_draw_bottom(font, i)
	if _picker.is_empty():
		_draw_notes(font)


func _draw_card(font: Font, i: int) -> void:
	var powerup: Dictionary = offered[i]
	var pid := String(powerup.get("id", ""))
	var bought: bool = card_bought[i]
	var badge := ""
	if PlayerPowerUps.is_leveled(powerup):
		badge = "LV %d/%d" % [Stats.get_run_powerup_level(pid) + (0 if bought else 1), PlayerPowerUps.get_max_level(powerup)]
	_draw_row(font, i, String(powerup.get("name", "?")), String(powerup.get("description", "")), badge,
		PlayerPowerUps.get_accent_color_for_powerup_id(pid), LINE.darkened(0.45), _card_cost(i), bought)
	if _area == Area.ITEMS and _item == i and _picker.is_empty():
		_info_center = _row_rect(i).end - Vector2(12, 11)
		_draw_info_icon(font)


func _draw_info_icon(font: Font) -> void:
	PowerupInfo.draw_icon(self, _info_center, _info_open, false)
	draw_string(font, _info_center + Vector2(-38, 2.0), "I KEY", HORIZONTAL_ALIGNMENT_RIGHT, 30, 5, SUBTEXT)


func _draw_pack(font: Font, i: int) -> void:
	var pack: Dictionary = packs[i]
	var tier := _pack_tier(pack)
	var special := String(tier.label) != ""
	var about := "A random %s power-up." % _pack_title(String(pack.type)).to_lower()
	if special:
		about = "%s: a random %s power-up at level %d." % [String(tier.label).capitalize(), _pack_title(String(pack.type)).to_lower(), int(tier.level)]
	if pack.bought:
		about = "Got: " + String(pack.result)
	_draw_row(font, i, _pack_name(pack).capitalize(), about, "LV %d" % int(tier.level), _pack_color(String(pack.type)),
		tier.border if special else LINE.darkened(0.45), int(tier.cost), pack.bought)


func _draw_bottom(font: Font, i: int) -> void:
	var entry: Dictionary = bottom[i]
	var item: Dictionary = entry.item
	var about := String(item.description) if not entry.bought else "Got: " + String(entry.result)
	_draw_row(font, i, String(item.name), about, "", _bottom_color(String(item.id)), LINE.darkened(0.45), int(item.cost), entry.bought)


## One item: a colored box, its name and description, and the price.
func _draw_row(font: Font, i: int, title: String, about: String, badge: String, color: Color, edge: Color, price: int, bought: bool) -> void:
	var r := _row_rect(i)
	var lit := _area == Area.ITEMS and _item == i
	draw_rect(r, BOX if not bought else PANEL, true)
	draw_rect(r.grow(-1.0) if lit else r, TEXT if lit else LINE, false, 2.0 if lit else 1.0)

	var swatch := Rect2(r.position + Vector2(7, 7), Vector2(28, 28))
	draw_rect(swatch, color if not bought else color.lerp(PANEL, 0.6), true)
	draw_rect(swatch, edge, false, 2.0)
	if badge != "":
		draw_string(font, Vector2(r.position.x + 3, r.end.y - 6), badge, HORIZONTAL_ALIGNMENT_CENTER, 36, 6, SUBTEXT)

	var x := swatch.end.x + 7.0
	var w := r.end.x - PRICE_W - 10.0 - x
	var name_size := PlayerPowerUps.fit_font_size(title.replace(" ", "_"), w, 9, 6)
	draw_string(font, Vector2(x, r.position.y + 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, TEXT if not bought else SOLD)
	var room := r.size.y - 19.0
	var fs := 7
	while fs > 4 and font.get_multiline_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y > room:
		fs -= 1
	draw_multiline_string(font, Vector2(x, r.position.y + 17 + font.get_ascent(fs)), about, HORIZONTAL_ALIGNMENT_LEFT, w, fs, -1,
		SUBTEXT if not bought else SOLD)

	var tag := Rect2(r.end.x - PRICE_W - 6.0, r.position.y + 7.0, PRICE_W, 17.0)
	draw_rect(tag, _price_color(price, bought), true)
	_draw_centered(font, tag, "SOLD" if bought else "$ %d" % price, 9, Color.WHITE)


## Under the items: what the highlighted power-up's statuses do, or its detailed
## description while the info icon is on.
func _draw_notes(font: Font) -> void:
	var powerup := _info_powerup()
	if powerup.is_empty():
		return
	var r := _notes_rect()
	if _info_open:
		draw_rect(r, BOX, true)
		draw_rect(r, LINE, false, 1.0)
		var details := PlayerPowerUps.get_details(powerup, _info_level(powerup))
		var fs := 7
		while fs > 5 and PowerupInfo.rich_height(details, r.size.x - 10.0, fs) > r.size.y - 4.0:
			fs -= 1
		PowerupInfo.draw_rich(self, r.position + Vector2(5, 3), details, r.size.x - 10.0, fs, SUBTEXT, TEXT)
		return
	var y := r.position.y + 2.0
	for note: Dictionary in PlayerPowerUps.status_notes(powerup):
		var text := "*%s*: %s" % [String(note.name), String(note.text)]
		PowerupInfo.draw_rich(self, Vector2(r.position.x + 2.0, y), text, r.size.x - 4.0, 6, SUBTEXT, TEXT)
		y += PowerupInfo.rich_height(text, r.size.x - 4.0, 6) + 2.0


func _draw_footer(font: Font) -> void:
	var r := _checkout_rect()
	draw_string(font, Vector2(MARGIN, r.position.y + 10), "ITEMS %d" % _items_bought, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, SUBTEXT)
	draw_string(font, Vector2(MARGIN, r.position.y + 21), "TOTAL $ %d" % _spent, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, TEXT)
	var lit := _area == Area.CHECKOUT
	draw_rect(r, BUY, true)
	if lit:
		draw_rect(r.grow(-1.0), TEXT, false, 2.0)
	_draw_centered(font, r, "> CHECKOUT <" if lit else "CHECKOUT", 13, Color.WHITE)


## A white box in the middle, with the rest of the screen dimmed.
func _draw_popup_box(box: Rect2, color: Color) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45), true)
	draw_rect(box, BOX, true)
	draw_rect(Rect2(box.position, Vector2(box.size.x, HEADING_H)), color, true)
	draw_rect(box, color, false, 2.0)


func _draw_confirm(font: Font) -> void:
	var box := _confirm_rect()
	_draw_popup_box(box, CATEGORIES[_category].color)
	var title := "%s - $ %d" % [String(_confirm.title), int(_confirm.price)]
	draw_string(font, box.position + Vector2(8, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1,
		PlayerPowerUps.fit_font_size(title.replace(" ", "_"), box.size.x - 16.0, 9, 5), Color.WHITE)
	_draw_centered(font, Rect2(box.position + Vector2(10, HEADING_H), Vector2(box.size.x - 20.0, box.size.y - HEADING_H - 34.0)),
		CONFIRM_TEXT, 10, TEXT)
	for i in 2:
		var r := _answer_rect(i)
		draw_rect(r, BUY if i == 0 else TOO_POOR, true)
		if int(_confirm.cursor) == i:
			draw_rect(r.grow(2.0), TEXT, false, 2.0)
		_draw_centered(font, r, ["YES", "NO"][i], 10, Color.WHITE)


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


const PICKER_ROWS := 10
const PICKER_ROW_H := 14.0

## Size and place of the choice list: {box, rows, desc_h}.
func _picker_layout() -> Dictionary:
	var options: Array = _picker.options
	var rows := mini(options.size(), PICKER_ROWS)
	var hp := _info_powerup()
	var w := minf(size.x - 30.0, 270.0)
	var text := PlayerPowerUps.get_details(hp, _info_level(hp)) if _info_open else String(hp.get("description", ""))
	var desc_h := maxf(PowerupInfo.rich_height(text, w - 36.0, 7), 27.0) + 8.0
	var h := HEADING_H + 4.0 + rows * PICKER_ROW_H + desc_h + 14.0
	return {"box": Rect2(((size - Vector2(w, h)) / 2.0).floor(), Vector2(w, h)), "rows": rows, "text": text, "desc_h": desc_h}


func _picker_row_rect(layout: Dictionary, row: int) -> Rect2:
	var box: Rect2 = layout.box
	return Rect2(box.position.x + 4.0, box.position.y + HEADING_H + 3.0 + row * PICKER_ROW_H, box.size.x - 8.0, PICKER_ROW_H - 1.0)


func _draw_picker(font: Font) -> void:
	"""The choice list for "Chosen Upgrade" / "Gray Pick" / "Targeted
	Scrapper" / "Recycler" (two steps)."""
	var options: Array = _picker.options
	var item: Dictionary = _picker.item
	var mode := String(_picker.get("mode", "grant"))
	var layout := _picker_layout()
	var box: Rect2 = layout.box
	var rows: int = layout.rows
	_draw_popup_box(box, CATEGORIES[2].color)

	var title := "%s - $ %d" % [String(item.name).to_upper(), int(item.cost)]
	if mode == "recycle_lower":
		title = "RECYCLER: GIVE UP 1 LEVEL OF..."
	elif mode == "recycle_raise":
		title = "RECYCLER: RAISE BY 2 ($ %d)" % int(item.cost)
	if bool(_picker.get("free", false)):
		title = "BOGO BUYER: FREE " + String(item.name).to_upper()
	draw_string(font, box.position + Vector2(8, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1,
		PlayerPowerUps.fit_font_size(title.replace(" ", "_"), box.size.x - 16.0, 9, 6), Color.WHITE)

	# Keep the highlighted row in view.
	var cur := int(_picker.cursor)
	_picker.scroll = clampi(int(_picker.scroll), cur - rows + 1, cur)

	for row in rows:
		var i: int = int(_picker.scroll) + row
		if i >= options.size():
			break
		var p: Dictionary = options[i]
		var r := _picker_row_rect(layout, row)
		if i == cur:
			draw_rect(r, PANEL, true)
			draw_rect(r, TEXT, false, 1.0)
		var swatch := Rect2(r.position + Vector2(4, 3.5), Vector2(6, 6))
		draw_rect(swatch, PlayerPowerUps.get_accent_color_for_powerup_id(String(p.get("id", ""))), true)
		draw_rect(swatch, LINE.darkened(0.45), false, 1.0)
		var pname := String(p.get("name", "?"))
		draw_string(font, r.position + Vector2(15, 9.5), pname, HORIZONTAL_ALIGNMENT_LEFT, -1,
			PlayerPowerUps.fit_font_size(pname.replace(" ", "_"), r.size.x - 75.0, 8, 5), TEXT)
		draw_string(font, r.position + Vector2(r.size.x - 58.0, 9.5), _picker_row_text(p, mode), HORIZONTAL_ALIGNMENT_RIGHT, 54, 7, SUBTEXT)

	# The highlighted power-up's description, short or detailed, under the list.
	var y := box.end.y - 14.0 - float(layout.desc_h)
	draw_line(Vector2(box.position.x + 6, y), Vector2(box.end.x - 6, y), LINE, 1.0)
	PowerupInfo.draw_rich(self, Vector2(box.position.x + 8, y + 4.0), layout.text, box.size.x - 36.0, 7, SUBTEXT, TEXT)
	draw_string(font, Vector2(box.position.x + 8, box.end.y - 6), "J/Space: pick    Left/Esc: cancel", HORIZONTAL_ALIGNMENT_LEFT, -1, 6, SUBTEXT)
	_info_center = box.end - Vector2(12, 11)
	_draw_info_icon(font)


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

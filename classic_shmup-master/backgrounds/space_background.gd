# space_background.gd
#
# The level background (backgrounds/space_background.tscn). Every level scene
# has one of these as its "Background" node.
#
# Layers, back to front:
#   1. Base           - "Base_space_background.jpg". Fixed, never moves.
#   2. DarkStars      - "Dark_Stars_N.png". Slowest scroll (farthest away).
#   3. ScatteredStars - "Scattered_Stars_N.png".
#   4. CentralStars   - "Centeral_Stars.png".
#   5. BrightStars    - "Bright_Stars_N.png". Fastest scroll (closest).
# Each star layer scrolls down at its own speed, so they read as layers of
# stars at different distances (parallax).
#
# Each star layer is a StarScroller: a column of screen-sized star images
# stacked on top of each other, scrolling down. When the lowest one has fully
# left the bottom of the screen it's recycled above the top one with a new
# randomly-picked image (never the same image twice in a row when the layer
# has more than one), so one follows the next with no visible loop.
#
# Most of the star art is a cluster in the middle of a mostly-empty 720x960
# image. star_gap_keep squeezes the empty space between one image's stars
# and the next image's stars: 0.3 keeps 30% of that gap (cuts it by 70%).
# Layers whose stars already fill the whole image (the dark and scattered
# stars) are barely affected.
#
# The art is 720x960 (3x the 240x320 play area), so everything is drawn at
# 1/3 scale. The whole node is scaled up 1.1x (like the old background) so
# camera shake never shows an edge.
extends Node2D
class_name SpaceBackground

const PLAY_SIZE := Vector2(240, 320)
const ART_SCALE := 1.0 / 3.0

const BASE_TEXTURE := preload("res://Art assets/background art/Base_space_background.jpg")
const DARK_STAR_TEXTURES: Array[Texture2D] = [
	preload("res://Art assets/background art/Dark_Stars_1.png"),
	preload("res://Art assets/background art/Dark_Stars_2.png"),
	preload("res://Art assets/background art/Dark_Stars_3.png"),
]
const SCATTERED_STAR_TEXTURES: Array[Texture2D] = [
	preload("res://Art assets/background art/Scattered_Stars_1.png"),
	preload("res://Art assets/background art/Scattered_Stars_2.png"),
	preload("res://Art assets/background art/Scattered_Stars_3.png"),
]
const CENTRAL_STAR_TEXTURES: Array[Texture2D] = [
	preload("res://Art assets/background art/Centeral_Stars.png"),
]
const BRIGHT_STAR_TEXTURES: Array[Texture2D] = [
	preload("res://Art assets/background art/Bright_Stars_1.png"),
	preload("res://Art assets/background art/Bright_Stars_2.png"),
	preload("res://Art assets/background art/Bright_Stars_3.png"),
]

## Speeds up or slows down ALL the star layers at once, keeping their speeds
## relative to each other (2.0 = everything twice as fast, 0.5 = half speed).
@export var overall_speed: float = 1.0

## Scroll speeds, in play-area px per second (before overall_speed). Keep
## them different from each other - that's what makes the layers feel like
## they're at different depths.
@export var dark_star_speed: float = 3.0
@export var scattered_star_speed: float = 4.0
@export var central_star_speed: float = 5.0
@export var bright_star_speed: float = 8.0
## How much of the empty space between one star image's stars and the next
## to keep (0.3 = cut it by 70%; 1.0 = no squeeze).
@export_range(0.0, 1.0) var star_gap_keep: float = 0.3


func _ready() -> void:
	var base := Sprite2D.new()
	base.name = "Base"
	base.texture = BASE_TEXTURE
	base.scale = Vector2.ONE * ART_SCALE
	add_child(base)

	_add_layer("DarkStars", DARK_STAR_TEXTURES, dark_star_speed)
	_add_layer("ScatteredStars", SCATTERED_STAR_TEXTURES, scattered_star_speed)
	_add_layer("CentralStars", CENTRAL_STAR_TEXTURES, central_star_speed)
	_add_layer("BrightStars", BRIGHT_STAR_TEXTURES, bright_star_speed)


func _add_layer(layer_name: String, textures: Array[Texture2D], speed: float) -> void:
	var layer := StarScroller.new()
	layer.name = layer_name
	layer.textures = textures
	layer.speed = speed * overall_speed
	layer.gap_keep = star_gap_keep
	add_child(layer)


## One scrolling column of star images. See the header comment above.
class StarScroller extends Node2D:
	var textures: Array[Texture2D] = []
	var speed: float = 8.0
	var gap_keep: float = 0.3

	# Bottom-most tile first.
	var _tiles: Array[Sprite2D] = []
	var _pool: Array[Sprite2D] = []
	# texture -> Vector2(empty px above its stars, empty px below its stars),
	# in play-area px.
	static var _empty_cache: Dictionary = {}

	func _ready() -> void:
		var first := _new_tile(null)
		# Start partway through so every level doesn't open on the same view.
		first.position.y = randf_range(0.0, PLAY_SIZE.y)
		_tiles.append(first)
		_fill_above()

	func _process(delta: float) -> void:
		var step := speed * delta
		for t in _tiles:
			t.position.y += step
		# Recycle tiles whose stars have all gone past the bottom.
		while _tiles.size() > 1 and _content_top(_tiles[0]) >= PLAY_SIZE.y * 0.5:
			var gone: Sprite2D = _tiles.pop_front()
			gone.visible = false
			_pool.append(gone)
		_fill_above()

	func _fill_above() -> void:
		# Keep stacking new images on top until the top one's stars start
		# above the top of the screen - the next one is always ready.
		while _content_top(_tiles.back()) > -PLAY_SIZE.y * 0.5:
			var below: Sprite2D = _tiles.back()
			var tile := _new_tile(below.texture)
			var below_empty := _empty(below.texture)
			var new_empty := _empty(tile.texture)
			var gap := gap_keep * (below_empty.x + new_empty.y)
			# Put the new tile's stars `gap` px above the lower tile's stars.
			var stars_bottom := _content_top(below) - gap
			tile.position.y = stars_bottom - PLAY_SIZE.y * 0.5 + new_empty.y
			_tiles.append(tile)

	func _content_top(tile: Sprite2D) -> float:
		return tile.position.y - PLAY_SIZE.y * 0.5 + _empty(tile.texture).x

	func _new_tile(avoid: Texture2D) -> Sprite2D:
		var tile: Sprite2D
		if _pool.is_empty():
			tile = Sprite2D.new()
			tile.scale = Vector2.ONE * ART_SCALE
			add_child(tile)
		else:
			tile = _pool.pop_back()
			tile.visible = true
		tile.texture = _pick(avoid)
		return tile

	func _pick(avoid: Texture2D) -> Texture2D:
		var choices := textures.filter(func(t): return t != avoid)
		if choices.is_empty():
			choices = textures
		return choices.pick_random()

	static func _empty(tex: Texture2D) -> Vector2:
		if _empty_cache.has(tex):
			return _empty_cache[tex]
		var result := Vector2.ZERO
		var img := tex.get_image()
		if img:
			var used := img.get_used_rect()
			if used.size.y > 0:
				result = Vector2(used.position.y, img.get_height() - used.end.y) * ART_SCALE
		_empty_cache[tex] = result
		return result

# tutorial_cards.gd
#
# Every tutorial card ("how to play" panel with a looping clip and the keys
# that light up in time with it) in one place. Shown by:
#   - the tutorial level (levels/tutorial.gd), each at the start of its wave:
#       await show_info(TutorialCards.MOVEMENT)
#   - the main menu's Tutorial screen (levels/tutorial_screen.gd), which lists
#     ALL in order so the player can look any of them up.
# Change a card here and both places update. See info_card.gd for every key a
# card config can have ("title", "video", "keys", "key_timeline",
# "key_cooldowns", "text", "sections").
# Load it with `const TutorialCards := preload("res://levels/tutorial_cards.gd")`.
extends RefCounted

# Card clips (Art assets/Tutorial). movement.ogv is a placeholder
# recording of the ship dodging astroids - replace the file to update it.
const TUTORIAL_MOVEMENT_VIDEO := "res://Art assets/Tutorial/movement.ogv"
# When each key is pressed in movement.ogv - [key, from, to] in seconds of
# the clip - so the W/A/S/D caps light up in sync with the ship. Nudge these
# if you re-record the clip.
const TUTORIAL_MOVEMENT_KEYS := [
	["A", 0.25, 0.85],   # left
	["D", 1.15, 1.85],   # back right
	["W", 2.00, 2.55],   # up
	["S", 2.95, 3.65],   # down
]

# Jump card clip (a later part of the same recording): two jumps with the
# full cooldown wait between them. Times are seconds of jump.ogv.
const TUTORIAL_JUMP_VIDEO := "res://Art assets/Tutorial/jump.ogv"
const TUTORIAL_JUMP_KEYS := [
	["L", 0.35, 0.55],   # first jump (lands at ~1.23)
	["L", 3.05, 3.25],   # second jump (lands at ~3.93)
]
# Landing + cooldown after each jump (landing pause 0.25 + dash_cooldown 1.5
# in stats.gd) - the L cap dims and refills during these.
const TUTORIAL_JUMP_COOLDOWNS := [
	["L", 1.23, 2.98],
	["L", 3.93, 5.68],
]

# Shooting card clip: holding SPACE and firing a stream of shots.
const TUTORIAL_SHOOT_VIDEO := "res://Art assets/Tutorial/shoot.ogv"
const TUTORIAL_SHOOT_KEYS := [
	["SPACE", 0.6, 2.75],
]

# Absorb card clip: a gray bee drifts in, K fires the absorb beam, the ship
# takes on its form.
const TUTORIAL_ABSORB_VIDEO := "res://Art assets/Tutorial/absorb.ogv"
const TUTORIAL_ABSORB_KEYS := [
	["K", 1.75, 1.95],
]

# Transformation card clip: the gray ship flashing as the form runs out, then
# reverting to normal. No keys - it's just showing the timer running down.
const TUTORIAL_RUNOUT_VIDEO := "res://Art assets/Tutorial/transform_runout.ogv"

# Bubble card clip: K gives up the gray form and shoots out a bubble, which
# then bounces around the level.
const TUTORIAL_BUBBLE_VIDEO := "res://Art assets/Tutorial/bubble.ogv"
const TUTORIAL_BUBBLE_KEYS := [
	["K", 0.85, 1.05],
]

# "Using Bubbles" card - one short clip per way to use a bubble:
#   bubble_jump.ogv    - jump next to a falling bubble; the landing charges it
#                        and it flies into a ring and sets off the bomb
#   bubble_shoot.ogv   - fire a bubble and shoot it: big explosion
#   bubble_combine.ogv - two bubbles merge (Penetrator Rounds), then shots go
#                        through a ring to hit the bomb
const TUTORIAL_BUBBLE_JUMP_VIDEO := "res://Art assets/Tutorial/bubble_jump.ogv"
const TUTORIAL_BUBBLE_SHOOT_VIDEO := "res://Art assets/Tutorial/bubble_shoot.ogv"
const TUTORIAL_BUBBLE_COMBINE_VIDEO := "res://Art assets/Tutorial/bubble_combine.ogv"

# Wave 5a card clip: K shoots out a bubble, J shots power it up, and it flies
# up and destroys an astroid. Recorded in the old cosmic storm version of the
# wave - re-record to show the green astroids. Times are seconds of
# bubble_storm_shoot.ogv.
const TUTORIAL_BUBBLE_SHOOT_CARD_VIDEO := "res://Art assets/Tutorial/bubble_storm_shoot.ogv"
const TUTORIAL_BUBBLE_SHOOT_CARD_KEYS := [
	["J", 0.75, 1.65],
]

# Wave 5b card clip (recorded with the old caged bubble): jumping on a bubble pops it and the explosion
# takes out the armored ring. Times are seconds of bubble_jump_on.ogv.
const TUTORIAL_JUMP_ON_VIDEO := "res://Art assets/Tutorial/bubble_jump_on.ogv"
const TUTORIAL_JUMP_ON_KEYS := [
	["L", 0.65, 0.85],
]


# ===== THE CARDS (in the order the tutorial teaches them) =====

const MOVEMENT := {
	"title": "Movement",
	"video": TUTORIAL_MOVEMENT_VIDEO,
	"keys": [["W"], ["A", "S", "D"]],
	"key_timeline": TUTORIAL_MOVEMENT_KEYS,
}

const JUMP := {
	"title": "Jump",
	"video": TUTORIAL_JUMP_VIDEO,
	"keys": [["L"]],
	"key_timeline": TUTORIAL_JUMP_KEYS,
	"key_cooldowns": TUTORIAL_JUMP_COOLDOWNS,
	"text": "Press L to jump. After you land, the jump needs a moment to recharge before you can use it again.",
}

const SHOOT := {
	"title": "Shoot",
	"video": TUTORIAL_SHOOT_VIDEO,
	"keys": [["J"]],
	"key_timeline": TUTORIAL_SHOOT_KEYS,
	"text": "Hold J to fire. Damaging enemies fills your multiplier.",
}

const ABSORB := {
	"title": "Absorb",
	"video": TUTORIAL_ABSORB_VIDEO,
	"keys": [["K"]],
	"key_timeline": TUTORIAL_ABSORB_KEYS,
	"text": "Shoot asteroids without taking damage to charge up your multiplier. At 4x multiplier (when your ship glows), press K to fire an absorb beam. Hit an enemy ship with an absorb beam to temporarily absorb its ability.",
}

const TRANSFORMATIONS := {
	"title": "Transformations",
	"video": TUTORIAL_RUNOUT_VIDEO,
	"text": "Transformations give you different boosts, but they're temporary. When your ship starts flashing, the transformation is about to run out.",
}

const BUBBLES := {
	"title": "Bubbles",
	"video": TUTORIAL_BUBBLE_VIDEO,
	"keys": [["K"]],
	"key_timeline": TUTORIAL_BUBBLE_KEYS,
	"text": "While transformed, press K to give up the transformation and shoot it out as a bubble. Bounce the bubble off your ship into the green bubbles to capture them.",
}

const BUBBLE_SHOOT := {
	"title": "Using Bubbles: Shoot",
	"video": TUTORIAL_BUBBLE_SHOOT_CARD_VIDEO,
	"keys": [["J"]],
	"key_timeline": TUTORIAL_BUBBLE_SHOOT_CARD_KEYS,
	"text": "Shoot (J) a bubble to power it up. A powered-up bubble damages the enemies and objects it hits.",
}

const BUBBLE_JUMP := {
	"title": "Using Bubbles: Jump",
	"video": TUTORIAL_JUMP_ON_VIDEO,
	"keys": [["L"]],
	"key_timeline": TUTORIAL_JUMP_ON_KEYS,
	"text": "Jump (L) on a bubble to pop it in a big explosion.",
}

const BUBBLE_COMBINE := {
	"title": "Using Bubbles: Combine",
	"video": TUTORIAL_BUBBLE_COMBINE_VIDEO,
	"text": "Combine two bubbles to get a permanent buff.",
}

# Shown in place of BUBBLE_COMBINE while the option "Absorb bubble for power"
# (GameOptions.BUBBLE_REABSORB) is on. No clip yet.
const BUBBLE_ABSORB := {
	"title": "Using Bubbles: Absorb",
	"keys": [["K"]],
	"text": "Get your multiplier back up to 4x, then press K to absorb your own bubble. It gives you a permanent buff.",
}

const GameOptions := preload("res://game_options.gd")


## The card for getting a buff out of bubbles, whichever way the option is set.
static func bubble_buff_card() -> Dictionary:
	return BUBBLE_ABSORB if GameOptions.is_on(GameOptions.BUBBLE_REABSORB) else BUBBLE_COMBINE


## Every card, in tutorial order - the Tutorial screen lists these, plus
## bubble_buff_card() at the end.
const ALL := [
	MOVEMENT,
	JUMP,
	SHOOT,
	ABSORB,
	TRANSFORMATIONS,
	BUBBLES,
	BUBBLE_SHOOT,
	BUBBLE_JUMP,
]

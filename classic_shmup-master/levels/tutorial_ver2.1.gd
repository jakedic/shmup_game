# tutorial_ver2.1.gd
#
# TUTORIAL VERSION 2.1 (2026-12-22) - the reworked tutorial: no absorbing or
# bubbles, asteroid cleanup story, shooting before jumping, the junk collecting
# wave after shooting and the green-border "Jump On" wave after jumping (both
# built in levels/a_test.gd). The first level of a new game
# (GameProgress.get_level_scene()).
#
# Waves:
#   _movement_wave     talk + Movement card, dodge astroids
#   _shoot_wave        talk + Shoot card, destroy 10 astroids
#   _junk_wave         collect 10 pieces of junk (Red Frog talks in the side box)
#   _jump_wave         talk + Jump card, jump over astroids 3 times
#   _jump_on_wave      jump on green-bordered astroids, destroy 50 (side box talk)
#   _final_exam_wave   talk, then a random gauntlet: tunnel, ambush, spiral, gates, meteors
#                      (any astroid in it can have a green border)
#   _outro_wave        talk, end of the level
#
# Taken out: waves 3 (absorb), 3b (green bubbles) and 5a-5c (using bubbles),
# plus the final exam's gray ships (only there to absorb) and its bomb ring
# (bombs were taught in 5c, with bubbles). The absorb button stays off all
# level.
#
# Meeting a wave's goal early doesn't cut it short: everything still comes in, and
# the next wave starts once most of it has gone past. The last few drift on into the
# next wave (see WAVE ENDS below).
#
# The dialogue and challenges are in this file. The movement, shoot and jump
# waves' spawns are shared with the real tutorial and level_0 (waves/asteroid_*_wave_1.gd) -
# to change them, put new spawn calls here instead of editing those files.
# Challenges, retries and "no dying in the tutorial" come from TutorialLevel.
extends TutorialLevel

# --- Junk wave ---
const JUNK := preload("res://collectables/junk_collectable.tscn")
const JunkCollectable := preload("res://collectables/junk_collectable.gd")

const CHALLENGE_COLLECT_JUNK := "collect_junk"
const JUNK_GOAL := 10         # how many the player needs
const JUNK_TOTAL := 12        # how many spawn
const GUARDED_JUNK := 4       # the last this many have astroids in front of them
const GUARD_DISTANCE := 20.0  # px from the junk to its guard astroids
const GUARD_ANGLES := [-50.0, 0.0, 50.0]   # degrees off the way it's heading
const JUNK_SPEED := 45.0      # px/s - same as the tutorial's small astroids
const OPENING_LINE_LEAD := 1.5   # seconds of talking before the first piece / astroid comes in (junk + Jump On waves)
const JUNK_INTERVAL := 3.0    # seconds between pieces, after the first one
const ASTROID_INTERVAL := 0.5 # seconds between small astroids, once the first piece is gone

# --- Jump On wave ---
const TargetHint := preload("res://effects/target_hint.gd")

const ASTROID_GOAL := 50
const JUMP_ASTROID_SPEED := 45.0   # px/s - same as the tutorial's small astroids
const NEXT_ASTROID_DELAY := 1.0    # seconds between one labeled astroid leaving and the next
# Loose astroids that drop at random spots while the formations are coming.
const MEDIUM_INTERVAL := 4.0       # seconds between medium ones
const SMALL_INTERVAL := 1.5        # seconds between small ones
const FORMATION_COUNT := 6
const FORMATION_ASTROIDS := 9      # normal astroids in the ring around the green one
# Ring size: a normal landing (30px shockwave) only gets the few astroids next
# to it, the green one (72px) reaches the whole ring.
const FORMATION_RADIUS := 55.0
const FORMATION_GAP_MIN := 3.5     # seconds between formations (random between these)
const FORMATION_GAP_MAX := 5.0


const Upgrades := preload("res://upgrades.gd")

## The abilities the player has in this level (Upgrades.ability_unlocked()), also
## when it's started from the Test menu. None yet.
func taught_abilities() -> Array:
	return []


func _ready() -> void:
	super._ready()   # TutorialLevel sets up its full wave list + challenge hooks...
	waves = [_movement_wave, _shoot_wave, _junk_wave, _jump_wave, _jump_on_wave, _final_exam_wave, _outro_wave]   # ...then swap in the reworked one
	max_waves = waves.size()


## Fills in {count} in a wave's retry line with its challenge progress so far,
## then replays the wave as usual. A wave's optional "retry_reply" is Frog's
## answer, right after that line.
func _retry_wave() -> void:
	if _challenge.has("retry_line"):
		_challenge["retry_line"] = _challenge["retry_line"].format({"count": _challenge_count})
	var reply: String = _challenge.get("retry_reply", "")
	super()   # says the retry line right away, replays the wave a bit later
	if reply != "":
		say(reply, {"speaker": "Frog", "portrait": FACE_NEUTRAL, "duration": 2.0})


# ===== WAVE ENDS =====
# Every wave finishes with these two lines:
#     await _wait_until_over(...)   everything has come in and mostly gone past
#     _wave_over()                  on to the next wave, or replay this one
const GOAL_MET_HOLD := 0.8   # seconds the ticked box stays up before the next wave
# An astroid has gone past once it's this far beyond the middle of the screen, the way
# it's heading (in screen heights: 0 = the middle, 0.5 = the bottom edge).
const PAST_GOAL_MET := 0.2   # goal met - smaller = the next wave starts sooner
const PAST_SURVIVE := 0.3    # dodging waves
const PAST_MISSED := 0.5     # goal not met yet - still time to get there
const LEFT_OVER := 3         # the wave is over once this few haven't gone past

## Waits until every astroid has come in and no more than `left` of them still
## have to go past. Stops right away if the challenge is failed (all health lost).
func _wait_until_over(left: int = LEFT_OVER, past: float = PAST_MISSED) -> void:
	while is_inside_tree() and _challenge_state != ChallengeState.FAILED:
		var limit := PAST_GOAL_MET if _challenge_state == ChallengeState.DONE else past
		var coming := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is AstroidEnemy and not e.is_queued_for_deletion() and not _has_gone_past(e, limit):
				coming += 1
		if _pending_spawns == 0 and coming <= left:
			return
		await wait(0.1)


func _has_gone_past(astroid: AstroidEnemy, limit: float) -> bool:
	var size := get_viewport_rect().size
	var from_middle: Vector2 = astroid.global_position - size * 0.5
	var heading: Vector2 = astroid.travel_velocity.normalized()
	if from_middle.dot(heading) >= limit * size.y:
		return true
	# Off the screen already and moving away from it.
	return not Rect2(Vector2.ZERO, size).grow(10.0).has_point(astroid.global_position) and from_middle.dot(heading) > 0.0


## Ends the wave now, without waiting for the screen to clear.
func _wave_over() -> void:
	if not is_inside_tree():
		return
	cancel_pending_astroids()
	if _challenge_pending(CHALLENGE_SURVIVE):
		_complete_challenge()   # made it to the end
	if _challenge_state == ChallengeState.DONE:
		_end_wave_early(GOAL_MET_HOLD)
	else:
		_retry_wave()   # not awaited - says the retry line, then replays the wave


# Every astroid destroyed so far this tutorial, replayed waves included - Red
# Frog says the number at the start of the final exam.
var _astroids_destroyed := 0

func _on_astroid_destroyed(value: int, astroid: Node = null) -> void:
	_astroids_destroyed += 1
	super(value, astroid)


# Red Frog says hi, then dodging. Movement only.
func _movement_wave() -> void:
	_set_abilities(false, false, false)   # movement only - no shooting, jumping or absorbing
	begin_challenge({
		"title": "Movement",
		"text": "Move with W A S D. Dodge everything coming your way.",
		"challenge": "Avoid the asteroids without losing all your health",
		"kind": CHALLENGE_SURVIVE,
		"retry_line": "Let's try that again. You got this!",
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "Howdy new friend!", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Er, I mean old friend.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Well, I mean, I guess we're not friends, but I've seen you around at the conferences. Great field research on the indigenous hexagonal lotus root by the way.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Where are my manners? I'm Red Frog. And you are?", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Frog.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Oh, so you do speak! I thought your coms were fried for a second. More of the strong and almost silent type, eh.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Anyway, looks like you're on asteroid cleanup duty too. I know it's a drag but should go a little faster having someone to talk to.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Or um, I guess we can just talk to ourselves, in our heads, next to each other, at the same time. It's basically the same thing.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "First let's make our way deeper into the field, that's where all the action is and by action I just mean more asteroids.", "portrait": FACE_RED,"speaker": "Red Frog"},
		], FROG)

		# Tutorial card: how to move. Pauses until the player closes it.
		await show_info(TutorialCards.MOVEMENT)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	AsteroidDodgeWave1.run(self)   # spawns live in waves/asteroid_dodge_wave_1.gd
	await _wait_until_over(0, PAST_SURVIVE)
	_wave_over()


# Shooting unlocked, no jumping.
func _shoot_wave() -> void:
	_set_abilities(true, false, false)    # shooting unlocked, no jumping yet
	begin_challenge({
		"title": "Shoot",
		"text": "Hold J to fire. Damaging enemies fills your multiplier.",
		"challenge": "Destroy 10 astroids",
		"kind": CHALLENGE_DESTROY_ASTROIDS,
		"target": 10,
		# {count} = how many astroids they destroyed (see _retry_wave()).
		"retry_line": "Only {count}?! I was going easy on you too. Why don't I give you another chance to redeem yourself.",
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "Here we are. In a different portion of the vast vacuum of space. Time to do the equivalent of mopping the floors, but in giant mechanical war machines.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Want to make it into a competition to see who can clear out the most debris?", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "I will take that stoic silence as a yes!", "portrait": FACE_RED,"speaker": "Red Frog"},
		], FROG)

		# Tutorial card: shooting. Pauses until the player closes it.
		await show_info(TutorialCards.SHOOT)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	AsteroidShootWave1.run(self)   # spawns live in waves/asteroid_shoot_wave_1.gd

	await _wait_until_over()
	_wave_over()


# Red Frog drops his junk: up to JUNK_TOTAL spinning yellow diamonds
# (collectables/junk_collectable.gd) drift across the screen - the first alone
# with a "Collect" label, the rest through a steady fall of small astroids, the
# last GUARDED_JUNK behind 3 astroids to shoot through. Shooting only, no
# jumping yet.
func _junk_wave() -> void:
	_set_abilities(true, false, false)   # shooting only - jumping is taught in the next wave
	begin_challenge({
		"title": "Collect",
		"text": "Fly into the junk to pick it up.",
		"challenge": "Collect %d pieces of junk" % JUNK_GOAL,
		"kind": CHALLENGE_COLLECT_JUNK,
		"target": JUNK_GOAL,
		# Said in the side box when the wave ends with fewer than JUNK_GOAL.
		"retry_line": "Sorry, I just lost all of the junk you collected. This dang trunk lock. Could you be a friend and just collect a few more?",
	})
	if not is_retry():   # opening line only the first time
		# Side box, so the game keeps going while he talks.
		say("Oh bunk! That clunk sound was a hunk of junk that slunk out of my trunk. We can't just leave it out there to run a munk, I mean muck!", RED_FROG)
		await wait(OPENING_LINE_LEAD)
	show_challenge()   # mission fades in

	# The first piece comes down the middle with "Collect" and two arrows on it.
	var first = JUNK.instantiate()
	first.show_hint = true
	add_child(first)
	first.launch(_side_point(Side.TOP, LANE_CENTER), _side_point(Side.BOTTOM, LANE_CENTER), JUNK_SPEED)
	while is_instance_valid(first) and is_inside_tree():   # until it's collected or missed
		await wait(0.1)

	# The other pieces, repeating: top left to bottom right, top right to
	# bottom left, then straight down a random lane. The diagonals start and
	# end at a slightly different spot each time. Small astroids fall in random
	# lanes the whole time. All of them come, also once the mission is done.
	for i in JUNK_TOTAL - 1:
		var from := randf_range(0.15, 0.85)
		var to := from
		match i % 3:
			0:
				from = randf_range(0.0, 0.3)
				to = randf_range(0.7, 1.0)
			1:
				from = randf_range(0.7, 1.0)
				to = randf_range(0.0, 0.3)
		var start := _side_point(Side.TOP, from)
		var end := _side_point(Side.BOTTOM, to)
		spawn_astroid({"scene": JUNK, "start": start, "end": end, "speed": JUNK_SPEED})
		# The last few hide behind astroids that travel along with them.
		if i >= JUNK_TOTAL - 1 - GUARDED_JUNK:
			for angle in GUARD_ANGLES:
				var offset: Vector2 = (end - start).normalized().rotated(deg_to_rad(angle)) * GUARD_DISTANCE
				spawn_astroid({"scene": ASTROID_SMALL, "start": start + offset, "end": end + offset, "speed": JUNK_SPEED})
		await _drop_astroids(JUNK_INTERVAL)

	# Keep the astroids coming until the last piece is collected or missed.
	while is_inside_tree() and _challenge_pending(CHALLENGE_COLLECT_JUNK) and not get_tree().get_nodes_in_group("junk").is_empty():
		await _drop_astroids(ASTROID_INTERVAL)

	if _challenge_state == ChallengeState.DONE:
		await _wait_until_over()
	_wave_over()   # got enough: next wave. Fell short: replay.


## One small astroid straight down a random lane every ASTROID_INTERVAL, for
## `seconds`.
func _drop_astroids(seconds: float) -> void:
	for i in roundi(seconds / ASTROID_INTERVAL):
		if not is_inside_tree():
			return
		var lane := randf_range(0.05, 0.95)
		spawn_drift_wave({"enemy": ASTROID_SMALL, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": JUNK_SPEED})
		await wait(ASTROID_INTERVAL)


# Every piece of junk counts toward the mission when it's picked up.
func _on_node_added(node: Node) -> void:
	super(node)
	if node is JunkCollectable:
		node.collected.connect(_on_junk_collected)
	elif _exam_greens_on and node is AstroidEnemy and randf() < EXAM_GREEN_CHANCE:
		# Final gauntlet. The border can only be added once it's ready.
		node.ready.connect(func(): node.set_jump_kill(true), CONNECT_ONE_SHOT)


func _on_junk_collected() -> void:
	if _challenge_pending(CHALLENGE_COLLECT_JUNK):
		_add_challenge_progress()


# Adds the "3/10" count to the mission panel (TutorialLevel only does that for
# its own challenges).
func _refresh_challenge_panel() -> void:
	super()
	if _challenge_shown and _challenge_kind() == CHALLENGE_COLLECT_JUNK:
		GameShell.set_tutorial_panel(_challenge["title"], _challenge["text"], _challenge["challenge"],
			"%d/%d" % [mini(_challenge_count, JUNK_GOAL), JUNK_GOAL], _challenge_state)


# Jumping unlocked, shooting switched off for this wave.
func _jump_wave() -> void:
	_set_abilities(false, true, false)    # jumping unlocked, shooting off so astroids have to be jumped
	begin_challenge({
		"title": "Jump",
		"text": "Press L to jump. After you land, the jump needs a moment to recharge before you can use it again.",
		"challenge": "Jump over astroids 3 times",
		"kind": CHALLENGE_JUMP_OVER,
		"target": 3,
		"retry_line": "Let's give it another hop!",
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "Nice collecting partner 🤠", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Hmmm, says here your ship is equipped with hyperdimensional optimized propulsion. Oh I get it H.O.P.! Cause you're a frog.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "...","portrait": FACE_NEUTRAL,"speaker": "Frog"},
			{"text": "Seems like you have more of a sense of humor than you let on. Would love to see H.O.P. in action! I don't think I've seen modifications this advance on such an old model.", "portrait": FACE_RED,"speaker": "Red Frog"},
			{"text": "Oh um, not old model like old old. I meant more like vintage. Or um, distinguished.", "portrait": FACE_RED,"speaker": "Red Frog"},
		], FROG)

		# Tutorial card: jumping + its cooldown. Pauses until the player closes it.
		await show_info(TutorialCards.JUMP)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	AsteroidJumpWave1.run(self)   # spawns live in waves/asteroid_jump_wave_1.gd

	await _wait_until_over()
	_wave_over()


# Jumping on green-bordered astroids (BaseEnemy.set_jump_kill(): only a jump on
# or right next to one can kill it, and that sets off a big green shockwave):
#   1. A labeled one down the middle, again and again until it's been jumped on.
#   2. Then FORMATION_COUNT formations, a green one inside a ring of normal ones,
#      every other one crossing diagonally - plus loose medium and small astroids
#      at random spots.
# Shooting + jumping on.
func _jump_on_wave() -> void:
	_set_abilities(true, true, false)   # shooting + jumping, no absorbing
	begin_challenge({
		"title": "Jump On",
		"text": "Jump on asteroids with a green border to destroy them.",
		"challenge": "Destroy %d asteroids" % ASTROID_GOAL,
		"kind": CHALLENGE_DESTROY_ASTROIDS,
		"target": ASTROID_GOAL,
		"retry_line": "Guess I won this round. Want to go again?",
		"retry_reply": "Once more.",
	})
	if not is_retry():
		# Side box, so the game keeps going while they talk (the lines queue up).
		say("Destruction competition part 2? I know you had fun last time. Who hates winning?", {"speaker": "Red Frog", "portrait": FACE_RED, "duration": 2.5})
		say("Adding a challenge couldn't hurt.", {"speaker": "Frog", "portrait": FACE_NEUTRAL, "duration": 2.5})
	await wait(OPENING_LINE_LEAD)
	show_challenge()   # mission fades in

	# 1. The labeled one, until it's been jumped on (nothing else kills it).
	# Skipped on a replay - they've done it by then.
	var jumped_on := [is_retry()]   # in an array so the signal below can change it
	while not jumped_on[0] and is_inside_tree():
		var a = ASTROID_SMALL.instantiate()
		add_child(a)
		a.set_jump_kill(true)   # green border
		var hint := TargetHint.new()
		hint.text = "Jump On"
		a.add_child(hint)
		a.died.connect(_on_enemy_died)
		a.died.connect(func(_value): jumped_on[0] = true)
		a.launch(_side_point(Side.TOP, LANE_CENTER), _side_point(Side.BOTTOM, LANE_CENTER), JUMP_ASTROID_SPEED)
		while is_instance_valid(a) and is_inside_tree():   # until it's jumped on or gone
			await wait(0.1)
		if is_inside_tree():
			await wait(NEXT_ASTROID_DELAY)

	# 2. Formations, each ring turned a random way: one straight down at a random
	# spot, the next diagonal from a random top corner, and so on. All of them
	# come, also once the mission is done.
	_loose_astroids_coming = true
	_drop_loose_astroids(ASTROID_MEDIUM, MEDIUM_INTERVAL)   # not awaited - these run alongside the formations
	_drop_loose_astroids(ASTROID_SMALL, SMALL_INTERVAL)
	for i in FORMATION_COUNT:
		if not is_inside_tree():
			return
		var from := randf_range(0.28, 0.72)   # across the screen, 0-1
		var to := from
		if i % 2 == 1:
			from = randf_range(-0.05, 0.1)
			to = randf_range(0.9, 1.05)
			if randf() < 0.5:   # right to left instead
				from = 1.0 - from
				to = 1.0 - to
		_spawn_formation(from, to)
		await wait(randf_range(FORMATION_GAP_MIN, FORMATION_GAP_MAX))
	_loose_astroids_coming = false

	await _wait_until_over()
	_wave_over()


var _loose_astroids_coming := false

## One astroid straight down a random lane every `interval` seconds, until the
## formations are done.
func _drop_loose_astroids(astroid: PackedScene, interval: float) -> void:
	var attempt := _wave_serial   # a replay starts its own - this one stops
	while attempt == _wave_serial and _loose_astroids_coming and is_inside_tree():
		var lane := randf_range(0.1, 0.9)
		spawn_drift_wave({"enemy": astroid, "start_side": Side.TOP, "start_percent": lane, "end_side": Side.BOTTOM, "end_percent": lane, "speed": JUMP_ASTROID_SPEED})
		await wait(interval)


## A green-bordered astroid inside a ring of FORMATION_ASTROIDS normal ones,
## turned a random way. Goes from `from` at the top of the screen to `to` at the
## bottom (0 = left edge, 1 = right edge).
func _spawn_formation(from: float, to: float) -> void:
	var size := get_viewport_rect().size
	var center := Vector2(size.x * from, -FORMATION_RADIUS - 12.0)
	var end := Vector2(size.x * to, size.y)
	# Everything falls at JUMP_ASTROID_SPEED; diagonal ones also move sideways.
	var velocity := (end - center) * JUMP_ASTROID_SPEED / (end.y - center.y)
	var turn := randf() * TAU
	_spawn_formation_astroid(center, velocity, true)
	for j in FORMATION_ASTROIDS:
		_spawn_formation_astroid(center + Vector2.from_angle(turn + TAU * j / FORMATION_ASTROIDS) * FORMATION_RADIUS, velocity)


## One small astroid of a formation, moving at `velocity` from `at`.
func _spawn_formation_astroid(at: Vector2, velocity: Vector2, green: bool = false) -> void:
	var a = ASTROID_SMALL.instantiate()
	a.offscreen_despawn_margin = FORMATION_RADIUS * 2.0 + 32.0   # the back ones start well above the screen
	add_child(a)
	if green:
		a.set_jump_kill(true)
	a.died.connect(_on_enemy_died)
	a.launch(at, at + velocity, velocity.length())


# The final gauntlet: patterns that aren't in the earlier waves, in a new order
# and with new positions every time (replays too). Jumping and shooting both on.
# Medium astroids keep drifting through the whole time, and every astroid has an
# EXAM_GREEN_CHANCE chance of a green border (medium ones and the pieces they
# break into too). Losing all your health stops it right away and starts a new
# shuffle.
func _final_exam_wave() -> void:
	_set_abilities(true, true, false)
	begin_challenge({
		"title": "Final Exam",
		"text": "Use everything you've learned: move, jump and shoot.",
		"challenge": "Make it to the end without losing all your health",
		"kind": CHALLENGE_SURVIVE,
	})
	# Dialogue + card only the first time (not when the wave replays).
	if not is_retry():
		await talk([
			{"text": "I'm calling it, we must have gotten 3 days worth of asteroids in this run. There's no way Tad and Todd have cleaned %d pieces of debris and they're sent to clean all the time." % _astroids_destroyed},
			{"text": "Guess all that's left is for us to get the frog out of here."},
			{"text": "No sweat.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		], RED_FROG)
	show_challenge()   # instructions + challenge fade in now that the talking's done

	_exam_greens_on = true
	_exam_mediums_coming = true
	_exam_mediums()   # not awaited - runs alongside the sections

	var sections: Array[Callable] = [_exam_tunnel, _exam_ambush, _exam_spiral, _exam_gates, _exam_meteors]
	sections.shuffle()
	for section in sections:
		await section.call()
		await _wait_while_challenge_pending(randf_range(EXAM_GAP_MIN, EXAM_GAP_MAX))
		if not _exam_going():
			break
	_exam_mediums_coming = false

	await _wait_until_over(0, PAST_SURVIVE)
	_wave_over()


const EXAM_GREEN_CHANCE := 0.05    # 0-1, for every astroid in the gauntlet
const EXAM_GAP_MIN := 0.8          # seconds between sections (random between these)
const EXAM_GAP_MAX := 1.6
const EXAM_MEDIUM_INTERVAL := 6.0  # seconds between the medium astroids drifting through
# Tunnel: rows across the whole screen with one opening that wanders.
const TUNNEL_ROWS := 18
const TUNNEL_SPEED := 55.0         # px/s
const TUNNEL_SPACING := 24.0       # px between rows, and between astroids in a row
const TUNNEL_OPENING := 78.0       # px wide
const TUNNEL_DRIFT := 14.0         # most the opening moves from one row to the next, px
# Ambush: astroids from the top and both sides, all aimed at where the ship is.
const AMBUSH_VOLLEYS := 3
const AMBUSH_COUNT := 9           # astroids in a volley
const AMBUSH_TIME := 2.8           # seconds until they all meet
const AMBUSH_INTERVAL := 2.8       # seconds between volleys
# Spiral: a spinning spray from a spot at the top of the screen.
const SPIRAL_TIME := 6.5           # seconds
const SPIRAL_INTERVAL := 0.34      # seconds between shots, each sends one per arm
const SPIRAL_ARMS := 2
const SPIRAL_TURN := 23.0          # degrees it turns between shots
const SPIRAL_SPEED := 65.0
# Gates: thick walls across the whole screen.
const GATE_COUNT := 2
const GATE_ROWS := 3
const GATE_SPACING := 17.0         # px between astroids
const GATE_SPEED := 45.0
const GATE_INTERVAL := 4.2         # seconds between gates
# Meteors: fast ones, all slanting the same way.
const METEOR_TIME := 6.0           # seconds
const METEOR_INTERVAL := 0.32      # seconds between them
const METEOR_SPEED_MIN := 105.0
const METEOR_SPEED_MAX := 135.0

var _exam_mediums_coming := false
var _exam_greens_on := false   # see _on_node_added()


## False once the player has lost all their health (or left).
func _exam_going() -> bool:
	return is_inside_tree() and _challenge_pending(CHALLENGE_SURVIVE)


## One small astroid from `start` moving at `velocity`.
func _exam_astroid(start: Vector2, velocity: Vector2) -> void:
	spawn_astroid({"scene": ASTROID_SMALL, "start": start, "end": start + velocity, "speed": velocity.length()})


## A medium astroid from a random spot at the top to a random spot at the bottom,
## over and over.
func _exam_mediums() -> void:
	while _exam_mediums_coming and _exam_going():
		await _wait_while_challenge_pending(EXAM_MEDIUM_INTERVAL)
		if _exam_mediums_coming and _exam_going():
			spawn_astroid({"scene": ASTROID_MEDIUM, "start": _side_point(Side.TOP, randf_range(0.1, 0.9)), "end": _side_point(Side.BOTTOM, randf_range(0.1, 0.9)), "speed": 32.0})


func _exam_tunnel() -> void:
	var width := get_viewport_rect().size.x
	var half := TUNNEL_OPENING * 0.5
	var opening := randf_range(half + 10.0, width - half - 10.0)
	var drift := TUNNEL_DRIFT if randf() < 0.5 else -TUNNEL_DRIFT
	for row in TUNNEL_ROWS:
		if not _exam_going():
			return
		var x := TUNNEL_SPACING * (0.25 if row % 2 == 0 else 0.75)
		while x < width:
			if absf(x - opening) > half:
				_exam_astroid(Vector2(x, -12.0), Vector2.DOWN * TUNNEL_SPEED)
			x += TUNNEL_SPACING
		# Turns back at the edges, and now and then on its own.
		if randf() < 0.15:
			drift = -drift
		opening += drift * randf_range(0.5, 1.0)
		if opening < half + 6.0 or opening > width - half - 6.0:
			drift = -drift
			opening = clampf(opening, half + 6.0, width - half - 6.0)
		await wait(TUNNEL_SPACING / TUNNEL_SPEED)


func _exam_ambush() -> void:
	for volley in AMBUSH_VOLLEYS:
		if not _exam_going() or not is_instance_valid(player):
			return
		var target: Vector2 = player.global_position
		var area := Rect2(Vector2.ZERO, get_viewport_rect().size).grow(14.0)
		var turn := randf_range(-6.0, 6.0)
		for i in AMBUSH_COUNT:
			# From straight left, over the top, to straight right.
			var out := Vector2.LEFT.rotated(deg_to_rad(180.0 * i / (AMBUSH_COUNT - 1) + turn))
			# How far it is to the edge of the screen that way.
			var reach := INF
			if absf(out.x) > 0.001:
				reach = minf(reach, ((area.end.x if out.x > 0.0 else area.position.x) - target.x) / out.x)
			if out.y < -0.001:
				reach = minf(reach, (area.position.y - target.y) / out.y)
			if reach < 50.0 or reach == INF:
				continue   # would pop in right next to the ship
			_exam_astroid(target + out * reach, -out * reach / AMBUSH_TIME)
		await _wait_while_challenge_pending(AMBUSH_INTERVAL)


func _exam_spiral() -> void:
	var from := _side_point(Side.TOP, randf_range(0.3, 0.7))
	var turn := SPIRAL_TURN if randf() < 0.5 else -SPIRAL_TURN
	var angle := randf() * 180.0
	for shot in roundi(SPIRAL_TIME / SPIRAL_INTERVAL):
		if not _exam_going():
			return
		for arm in SPIRAL_ARMS:
			# Only the half that points down the screen.
			var a := fposmod(angle + 180.0 * arm / SPIRAL_ARMS, 180.0)
			if a > 12.0 and a < 168.0:
				_exam_astroid(from, Vector2.from_angle(deg_to_rad(a)) * SPIRAL_SPEED)
		angle += turn
		await wait(SPIRAL_INTERVAL)


func _exam_gates() -> void:
	var width := get_viewport_rect().size.x
	var columns := int(width / GATE_SPACING) + 1
	for gate in GATE_COUNT:
		if not _exam_going():
			return
		for row in GATE_ROWS:
			for column in columns:
				var at := Vector2(column * GATE_SPACING, -12.0 - row * GATE_SPACING)
				_exam_astroid(at, Vector2.DOWN * GATE_SPEED)
		await _wait_while_challenge_pending(GATE_INTERVAL)


func _exam_meteors() -> void:
	var slant := randf_range(0.25, 0.55) * (1.0 if randf() < 0.5 else -1.0)   # sideways for every 1 down
	var size := get_viewport_rect().size
	for i in roundi(METEOR_TIME / METEOR_INTERVAL):
		if not _exam_going():
			return
		# Aimed at a random spot along the ship's part of the screen.
		var to := Vector2(randf_range(0.0, size.x), size.y * 0.8)
		var velocity := Vector2(slant, 1.0).normalized() * randf_range(METEOR_SPEED_MIN, METEOR_SPEED_MAX)
		var start := to - velocity * ((to.y + 12.0) / velocity.y)
		var a_side := clampf(start.x, -12.0, size.x + 12.0)
		if a_side != start.x:   # comes in from the side instead
			start = Vector2(a_side, start.y + (a_side - start.x) * velocity.y / velocity.x)
		_exam_astroid(start, velocity)
		await wait(METEOR_INTERVAL)


# The goodbye - no challenge, so the right panel goes away. Then the medal for
# finishing: it shows up in the missions box, top right, with Red Frog's last line.
func _outro_wave() -> void:
	_set_abilities(true, true, false)
	clear_challenge()
	await talk([
		{"text": "A+, gold star, some third thing!"},
		{"text": "Let's celebrate a job well done, root beer floating flies on me!"},
		{"text": "Can't.", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		{"text": "Oh yeah, of course. I'm sure you have a ton of other work to do."},
		{"text": "...", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		{"text": "..."},
		{"text": "Maybe next time?", "portrait": FACE_NEUTRAL,"speaker": "Frog"},
		{"text": "Next time would be great! I'll hold you to it."},
	], RED_FROG)
	award_level_medal("Complete the tutorial")
	await talk([
		{"text": "In the meantime don't forget your medal for cleanup duty. I wish we got paid in actual money but at least the bunker will trade these for some upgrades."},
	], RED_FROG)
	# Done: leftovers from the final exam mustn't hold up the end of the level.
	get_tree().call_group("enemies", "queue_free")

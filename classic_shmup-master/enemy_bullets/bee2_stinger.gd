# bee2_stinger.gd
#
# The stinger bee enemy 2 (enemies/enemy_bee_2.gd) fires at its reticle.
# Looks and moves like the yellow form's charged shot
# (player/player_charge_shot.gd): it reuses that shot's StingerLook (black
# triangle with a thin yellow edge, pointing forward), so if that
# placeholder gets real art both change together. Flies dead straight (no
# wobble like enemy_bullet.gd). Speed and damage are set by the bee after
# it's added (set_speed / set_damage).
extends EnemyBullet


func _ready():
	speed = 500.0   # same as the yellow charged shot (bullet speed 250 x2)
	damage = 4
	max_distance = 800.0
	add_to_group("enemy_bullet")
	z_index = 5
	add_child(PlayerChargeShot.StingerLook.new())


func custom_start():
	# StingerLook points up (-y), so turn that toward the flight direction.
	rotation = direction.angle() + PI * 0.5

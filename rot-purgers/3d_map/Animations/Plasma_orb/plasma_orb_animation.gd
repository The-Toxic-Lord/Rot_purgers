extends Skill_animation_3d

class_name Plasma_orb_animation

@onready var player: AnimationPlayer = %Player
@onready var plasma_orb: Magic_orb_VFX = %Plasma_orb

var explosion_scene
@warning_ignore("unused_parameter")
func start(target : Vector3, cells : Array[Vector2i] = []):
	plasma_orb.scale = Vector3.ZERO
	plasma_orb.show()
	var tween := create_tween()
	tween.tween_property(plasma_orb, "scale", Vector3(1,1,1), 1.0)
	tween.tween_callback(send.bind(target))

func send(target : Vector3):
	explosion_scene = preload("uid://chqijevfxuhpd")
	await get_tree().create_timer(0.5).timeout
	var tween := create_tween()
	tween.tween_property(plasma_orb, "global_position", target, 0.5)
	tween.tween_callback(explode)
	projectile_send.emit()

func explode():
	plasma_orb.hide()
	var explosion = explosion_scene.instantiate()
	add_child(explosion)
	explosion.global_position = plasma_orb.global_position
	explosion.play()
	SoundHandler.play_sfx(preload("uid://cxq4nhsux8vm1"))
	await get_tree().create_timer(1.0).timeout
	animation_finished.emit()

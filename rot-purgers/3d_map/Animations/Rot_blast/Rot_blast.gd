extends Skill_animation_3d

var ball_sc
var target_pos : Vector3

func _ready() -> void:
	super()
	ball_sc = preload("uid://15m81yerkfwt")

@warning_ignore("unused_parameter")
func start(target : Vector3, cells : Array[Vector2i] = []) -> void:
	@warning_ignore("narrowing_conversion")
	var target_cell : Vector2i = Vector2i(target.x / 2.0, target.z / 2.0)
	await get_tree().process_frame
	var start_node : Node3D = get_parent().spell_start
	var ball = ball_sc.instantiate()
	add_child(ball)
	global_position = start_node.global_position
	await get_tree().process_frame
	target_pos = target + Vector3(0,1,0)
	look_at(target_pos)
	
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_IN)
	tween.tween_property(self, "global_position", target_pos, 0.5)
	tween.tween_callback(ObjectLink.map_gen.spawn_rot_zone.bind(target_cell))
	var sfx : AudioStream = preload("res://sound/SFX/EMP_01_s01.wav")
	tween.tween_callback(SoundHandler.play_sfx.bind(sfx, -6))
	tween.tween_callback(animation_finished.emit)
	projectile_send.emit()











#

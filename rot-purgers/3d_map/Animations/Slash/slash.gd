extends Skill_animation_3d

func _ready() -> void:
	return

func start(_target : Vector3, _cells : Array[Vector2i] = []) -> void:
	var char_node : Character_node = get_parent()
	#var dir : Vector3 = _target - char_node.position
	#dir *= 2
	#@warning_ignore("narrowing_conversion")
	#var move_cell : Vector2i = Vector2i(dir.x / 2, dir.z / 2)
	
	await get_tree().process_frame
	var player : AnimationPlayer = char_node.char_animation
	player.play("Attack_1_windup")
	await player.animation_finished
	
	animation_finished.emit()
	player.play("Attack_1")
	await player.animation_finished
	player.play("Attack_1_back")
	await player.animation_finished
	player.play("Idle")
	queue_free()













#

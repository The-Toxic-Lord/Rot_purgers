extends Skill_animation_3d


@onready var beam: Beam_vfx = %BaseBeamVFX

@warning_ignore("unused_parameter")
func start(target : Vector3, cells : Array[Vector2i] = []) -> void:
	var target_pos := target + Vector3(0,1,0)
	beam.look_at(target_pos)
	
	var start_node : Node3D = get_parent().spell_start
	global_position = start_node.global_position
	await get_tree().process_frame
	beam.look_at(target_pos)
	beam.beam_length = (target_pos - global_position).length()
	await get_tree().process_frame
	beam.show()
	beam.audio_playing = true
	
	projectile_send.emit()
	await get_tree().create_timer(0.5).timeout
	beam.audio_playing = false
	beam.hide()
	animation_finished.emit()











#

extends Skill_animation_3d

var beam_scene : PackedScene

func _ready() -> void:
	super()
	beam_scene = preload("uid://ck687ew7wqr4l")
	set_physics_process(false)

var beams : Dictionary[Vector2i, Beam_vfx] = {}
var rays : Dictionary[Vector2i, RayCast3D] = {}
var neib_s : Array[Vector2i]

@warning_ignore("unused_parameter")
func start(target : Vector3, cells : Array[Vector2i] = []) -> void:
	var start_node : Node3D = get_parent().spell_start
	global_position = start_node.global_position
	
	var map_pos : Vector2i = get_parent().map_pos
	neib_s = [Vector2i(-1,-1), Vector2i(1,-1),
	Vector2i(-1,1), Vector2i(1,1)]
	var n_q : Dictionary[Vector2i, Quaternion] = {}
	beams = {}
	
	for neib in neib_s:
		var beam : Beam_vfx = beam_scene.duplicate(true).instantiate()
		add_child(beam)
		beam.hide()
		var ray := RayCast3D.new()
		beam.add_child(ray)
		ray.target_position = Vector3(0,0, -100)
		ray.collision_mask = 0x0002
		ray.collide_with_areas = true
		rays[neib] = ray
		beams[neib] = beam
		var t_v := map_pos + neib
		var start_target := Vector3(t_v.x * 2.0, 0.0, t_v.y * 2.0)
		start_target.y = global_position.y
		beam.look_at(start_target)
		n_q[neib] = beam.quaternion
		start_target = Vector3(map_pos.x * 2.0 + neib.x, 0.0, map_pos.y * 2.0 + neib.y)
		start_target.y = get_parent().position.y
		beam.look_at(start_target)
		beam.beam_length = (start_target - global_position).length()
	
	await get_tree().process_frame
	for neib in neib_s:
		var tween := create_tween()
		tween.tween_property(beams[neib], "quaternion", n_q[neib], 1.0)
		beams[neib].show()
	
	set_physics_process(true)
	beams.values()[0].audio_playing = true
	
	await get_tree().create_timer(0.5).timeout
	projectile_send.emit()
	await get_tree().create_timer(0.5).timeout
	animation_finished.emit()

@warning_ignore("unused_parameter")
func _physics_process(delta: float) -> void:
	for neib in neib_s:
		var ray : RayCast3D = rays[neib]
		if ray.is_colliding():
			var target : Vector3 = ray.get_collision_point()
			beams[neib].beam_length = (target - global_position).length()
		else:
			beams[neib].beam_length = 100.0






#

extends Skill_animation_3d

var camera : Camera3D
@export var max_angle := 0.4
@export var duration := 1.0

@warning_ignore("unused_parameter")
func start(target : Vector3, cells : Array[Vector2i] = []) -> void:
	var camera_c : Camera_controller = ObjectLink.map_camera
	camera = camera_c.camera
	shake()
	await get_tree().process_frame
	projectile_send.emit()

func shake():
	var max_rot : float = deg_to_rad(max_angle)
	var time_left := duration
	var start_rotation := camera.rotation
	
	while time_left > 0.0:
		time_left -= get_physics_process_delta_time()
		
		var offset_x = randf_range(-max_rot, max_rot)
		var offset_y = randf_range(-max_rot, max_rot)
		
		camera.rotation.x = start_rotation.x + offset_x
		camera.rotation.y = start_rotation.y + offset_y
		await get_tree().process_frame
	
	await reset()
	animation_finished.emit()

func reset():
	camera.quaternion = Quaternion.IDENTITY







#

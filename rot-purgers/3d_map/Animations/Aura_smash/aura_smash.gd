extends Skill_animation_3d

var camera : Camera3D
@export var max_angle := 0.4
@export var duration := 2.0

@onready var audio_stream_player: AudioStreamPlayer = $AudioStreamPlayer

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
	
	var env : WorldEnvironment
	var effect := PostProcessCausticLensFocus.new()
	if ObjectLink.map_gen.env_node:
		env = ObjectLink.map_gen.env_node.find_child("WorldEnvironment")
	
	if env:
		var comp := Compositor.new()
		env.compositor = comp
		effect.distortion_mode = PostProcessCausticLensFocus.DistortionMode.TANGENTIAL
		effect.falloff_radius = 0.01
		comp.compositor_effects = [effect]
		effect.enabled = true
	
	audio_stream_player.play()
	
	while time_left > 0.0:
		time_left -= get_physics_process_delta_time()
		
		var d : float = (duration - time_left) / duration
		
		var c_m_r := lerpf(0.0, max_rot, d)
		var offset_x = randf_range(-c_m_r, c_m_r)
		var offset_y = randf_range(-c_m_r, c_m_r)
		
		camera.rotation.x = start_rotation.x + offset_x
		camera.rotation.y = start_rotation.y + offset_y
		
		if env:
			effect.falloff_radius = lerpf(0.0, 2.0, d)
			effect.aberration_spread = lerpf(0.0, 2.0, d)
		
		await get_tree().process_frame
	
	var tween := create_tween()
	tween.tween_property(effect, "falloff_radius", 0.01, 0.5)
	tween.parallel().tween_property(effect, "aberration_spread", 0.0, 0.5)
	
	await tween.finished
	
	if env:
		env.compositor = null
	
	await reset()
	animation_finished.emit()

func reset():
	camera.quaternion = Quaternion.IDENTITY







#

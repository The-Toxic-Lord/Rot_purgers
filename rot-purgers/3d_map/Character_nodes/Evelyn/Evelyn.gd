extends Character_node

@onready var animation_tree: AnimationTree = $AnimationTree

signal flick_finished

func _ready() -> void:
	var obs : AnimationNodeObserverOneShot = animation_tree.get("parameters/flick/observer")
	obs.finished.connect(flick_finished.emit)

@warning_ignore("unused_parameter")
func move_normal(pos : Vector3, time := 0.5, path : Array[Vector2i] = []):
	var tween_blend := create_tween()
	tween_blend.tween_property(animation_tree, "parameters/walk_blend/blend_amount", 1.0, 0.25)
	
	var tween := create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, "position", pos, time)
	await tween.finished
	
	tween_blend = create_tween()
	tween_blend.tween_property(animation_tree, "parameters/walk_blend/blend_amount", 0.0, 0.25)

@onready var flick: AudioStreamPlayer = %flick

func skill_windup(id := 0):
	current_id = id
	animation_tree.set("parameters/flick/request", 1.0)
	await flick_finished
	flick.play()

@warning_ignore("unused_parameter")
func animate_skill(skill_node : Skill_animation_3d):
	await get_tree().process_frame
	animation_tree.set("parameters/flick_back/request", 1.0)
	if skill_node == null:
		projectile_hit.emit()
	elif skill_node != null:
		await skill_node.animation_finished
	else:
		projectile_hit.emit()
	await get_tree().process_frame
	skill_animated.emit()



#

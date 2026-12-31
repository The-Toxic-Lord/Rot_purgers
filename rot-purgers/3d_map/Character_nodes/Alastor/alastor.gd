extends Character_node

@warning_ignore("unused_parameter")
func animate_skill(skill_node : Skill_animation_3d):
	match current_id:
		0:
			char_animation.play("Spell_UP_2")
			await char_animation.animation_finished
			char_animation.play("Spell_UP_back")
			await char_animation.animation_finished
		1:
			await skill_node.animation_finished
			char_animation.play("Spell_UP_3_back")
			await char_animation.animation_finished
	char_animation.play("Idle")

@warning_ignore("unused_parameter")
func skill_windup(id := 0):
	current_id = id
	match current_id:
		0:
			char_animation.play("Spell_UP_1")
		1:
			char_animation.play("Spell_UP_3")
	await char_animation.animation_finished

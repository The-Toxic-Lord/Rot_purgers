extends Node

class_name Damage_manager

var map_gen : Map_generator

signal order_ended

enum hit_types { MISS, NORMAL, NICK, BULLSEYE }

func _ready() -> void:
	ObjectLink.damage_manager = self

func calc_hit_chance(target : Character_node, attacker : Character_node, acc_mod : float = 0.0) -> float:
	var chance = float(attacker.stats.get_stat_boosted(Character_stats.stats.accuracy))/\
	clampf(float(target.stats.get_stat_boosted(Character_stats.stats.speed)), 1.0, INF) + acc_mod
	return chance

func calc_hit_type(chance : float) -> hit_types:
	if chance >= 1.0:
		if randf() < chance - 1.0:
			return hit_types.BULLSEYE
		else:
			return hit_types.NORMAL
	elif randf() < chance:
		return hit_types.NORMAL
	elif randf() < chance:
		return hit_types.NICK
	else:
		return hit_types.MISS

func cals_hit_acc_dmg_bonus(chance : float):
	if chance >= 1.0:
		return 1.0 + (chance - 1.0) / 2.0
	elif randf() < chance:
		return 1.0
	elif randf() < chance:
		return 0.5
	else:
		return 0.0

func check_same_team(actor_1 : Character_node, actor_2 : Character_node) -> bool:
	var ac_1 := 0
	var ac_2 := 0
	if BattleHandler.allies.has(actor_1):
		ac_1 = 1
	if BattleHandler.allies.has(actor_2):
		ac_2 = 1
	if ac_1 == ac_2:
		return true
	else:
		return false

func deflect_check(target : Character_node, attacker : Character_node) -> Dictionary:
	var points : Array[Vector2i] = Geometry2D.bresenham_line(attacker.map_pos, target.map_pos)
	var closest_char : Character_node
	var closest_cell : Vector2i
	for char_node in BattleHandler.protected_cells:
		if check_same_team(attacker, char_node):
			continue
		var cells : Array[Vector2i] = BattleHandler.protected_cells[char_node]
		for v in points:
			if !cells.has(v):
				continue
			@warning_ignore("unassigned_variable")
			if closest_char == null:
				closest_cell = v
				closest_char = char_node
				continue
			if (v - attacker.map_pos).length_squared() <\
			 (closest_cell - attacker.map_pos).length_squared():
				closest_cell = v
				closest_char = char_node
	if closest_char != null:
		closest_char.deflects_left -= 1
		if closest_char.deflects_left == 0:
			BattleHandler.protected_cells.erase(closest_char)
		return {"deflector" : closest_char, "success" : true}
	return {"success" : false}

var rot_stage_to_spread : Array[float] = [
	0.0, 0.1, 0.2, 0.4
]

func attack_damage(target : Character_node, attacker : Character_node):
	attacker.attack(target.map_pos)
	await attacker.attack_finished
	#if (target.map_pos - attacker.map_pos).length() > 1:
	var deflect_dir : Dictionary = deflect_check(target, attacker)
	if deflect_dir["success"]:
		print(attacker.name + " attack deflected by " + deflect_dir["deflector"].name)
		deflect_dir["deflector"].deflect()
		await deflect_dir["deflector"].attack_finished
		order_ended.emit()
		return
	map_gen.set_camera_target(target)
	map_gen.set_selector(target.map_pos)
	await get_tree().process_frame
	var hit_chance : float = calc_hit_chance(target, attacker)
	var acc_dmg_mod : float = cals_hit_acc_dmg_bonus(hit_chance)
	if acc_dmg_mod == 0.0:
		target.damage(-1)
	else:
		var damage : float = calc_atk_damage(target, attacker, acc_dmg_mod)
		target.damage(damage, true)
		if attacker.stats.rot_stage > 0:
			var chance : float = rot_stage_to_spread[attacker.stats.rot_stage]
			if randf() < chance:
				target.change_rot(1)
	await target.animation_ended
	await get_tree().process_frame
	order_ended.emit()

func calc_atk_damage(target : Character_node, attacker : Character_node, acc_dmg_mod : float) -> float:
	var damage : float = attacker.stats.get_stat_boosted(attacker.stats.attack_stat)
	damage *= acc_dmg_mod
	if target.is_defending:
		damage -= target.stats.get_stat_boosted(attacker.stats.defender_stat)
	else:
		damage -= (float(target.stats.get_stat_boosted(attacker.stats.defender_stat)) / 2)
	if damage < 0:
		damage = 0
	
	return damage

func skill_mass(order : Order_skill_data):
	await get_tree().process_frame
	var attacker : Character_node = get_node(order.attacker)
	if map_gen.map_data != null:
		attacker.magic_cost(int(order.skill.magic_cost * GlobalData.map_magic_cost_adjustment))
	else:
		attacker.magic_cost(int(order.skill.magic_cost))
	map_gen.set_selector(attacker.map_pos)
	attacker.skill(order.selected_cell, order.skill, order.skill.animation_jump, order.damage_cells)
	await attacker.attack_finished
	var target_damage : Dictionary[Character_node, float] = {}
	for cell in order.damage_cells:
		if map_gen.char_positions.has(cell):
			if order.skill.line_of_sight_check:
				if !ObjectLink.enemy_manager.pretend_fire(attacker.position, 
				map_gen.char_positions[cell].position):
					continue
			var height : float = map_gen.char_positions[cell].position.y
			if abs(height - attacker.position.y) <= attacker.stats.attack_height * 0.1:
				target_damage[map_gen.char_positions[cell]] = \
				skill_damage(map_gen.char_positions[cell], attacker, order.skill)
	if !target_damage.is_empty():
		for target : Character_node in target_damage.keys():
			map_gen.set_camera_target(target)
			map_gen.set_selector(target.map_pos)
			target.damage(target_damage[target], true)
			await target.animation_ended
			if order.skill.skill_type == Skill_base.skill_types.ROT:
				target.change_rot(order.skill.rot_stage_add)
		await target_damage.keys()[0].animation_ended
		await get_tree().process_frame
		#while true:
			#var dead_check := true
			#for target in target_damage.keys():
				#if target != null:
					#if target.is_dead:
						#dead_check = false
			#if dead_check:
				#break
	
	order_ended.emit()

func skill_oneshot(order : Order_skill_data):
	await get_tree().process_frame
	var targets : Array[Character_node] = []
	var attacker : Character_node = get_node(order.attacker)
	for cell in order.damage_cells:
		if map_gen.char_positions.has(cell):
			if order.skill.line_of_sight_check:
				if !ObjectLink.enemy_manager.pretend_fire(attacker.position, 
				map_gen.char_positions[cell].position):
					continue
			var height : float = map_gen.char_positions[cell].position.y
			if abs(height - attacker.position.y) <= order.skill.max_height_difference * 0.1:
				targets.append(map_gen.char_positions[cell])
	if order.skill.can_be_deflected:
		for target in targets:
			if deflect_check(target, attacker):
				order_ended.emit()
				return
	if map_gen.map_data != null:
		attacker.magic_cost(int(order.skill.magic_cost * GlobalData.map_magic_cost_adjustment))
	else:
		attacker.magic_cost(int(order.skill.magic_cost))
	map_gen.set_selector(attacker.map_pos)
	attacker.skill(order.selected_cell, order.skill, order.skill.animation_jump, order.damage_cells)
	await attacker.attack_finished
	if targets.is_empty():
		if order.skill.move_mode == Skill_base.move.SELF:
			await handle_skill_movement(order, attacker)
		order_ended.emit()
		return
	var target_damage : Dictionary[Character_node, float] = {}
	await handle_skill_movement(order, attacker, targets[0])
	for target in targets:
		target_damage[target] = skill_damage(target, attacker, order.skill)
	for target in targets:
		if order.skill.skill_type != Skill_base.skill_types.ANNIHILATION:
			target.damage(target_damage[target])
			if order.skill.skill_type == Skill_base.skill_types.ROT:
				target.change_rot(order.skill.rot_stage_add)
		else:
			target.kill()
	
	if !targets.is_empty():
		await targets[0].animation_ended
		await get_tree().process_frame
		#while true:
			#var dead_check := true
			#for target in targets:
				#if target != null:
					#if target.is_dead:
						#dead_check = false
			#if dead_check:
				#break
	
	order_ended.emit()

func skill_damage(target : Character_node, attacker : Character_node, skill : Skill_base) -> float:
	var hit_chance : float = calc_hit_chance(target, attacker, skill.accuracy_modifier)
	var hit_type : hit_types = calc_hit_type(hit_chance)
	match hit_type:
		hit_types.MISS:
			return -1
		_:
			var damage := 0.0
			damage += float(skill.get_attack_stat_used(attacker.stats))
			damage *= skill.damage
			if skill.defence_stat == Character_stats.stats.defence:
				if target.is_defending:
					damage -= float(skill.get_defence_stat_used(target.stats))
				else:
					damage -= float(skill.get_defence_stat_used(target.stats)) / 2
			elif skill.defence_stat == Character_stats.stats.magic_strength:
				damage -= float(skill.get_defence_stat_used(target.stats)) / 2
				damage *= 1 - target.stats.magic_resist
			if damage < 0.0:
				damage = 0.0
			return damage

func heal(order : Order_heal):
	await get_tree().process_frame
	var attacker : Character_node = get_node(order.attacker)
	if map_gen.map_data != null:
		attacker.magic_cost(int(order.skill.magic_cost * GlobalData.map_magic_cost_adjustment))
	else:
		attacker.magic_cost(int(order.skill.magic_cost))
	attacker.heal(order.skill.heal_value)
	await attacker.animation_ended
	order_ended.emit()

func handle_skill_movement(order : Order_skill_data, 
attacker : Character_node, target : Character_node = null):
	#attacker.position = map_gen.map_cells[order.move_cells[0]].position
	match order.skill.move_mode:
		Skill_base.move.SELF:
			map_gen.teleport_char(attacker, order.move_target)
		Skill_base.move.TARGET:
			map_gen.teleport_char(target, order.move_target)

func skill_annihilate(order : Order_skill_data):
	await get_tree().process_frame
	var targets : Array[Character_node] = []
	var attacker : Character_node = get_node(order.attacker)
	for cell in order.damage_cells:
		if map_gen.char_positions.has(cell):
			var height : float = map_gen.char_positions[cell].position.y
			if abs(height - attacker.position.y) <= order.skill.max_height_difference * 0.1:
				targets.append(map_gen.char_positions[cell])
	if map_gen.map_data != null:
		attacker.magic_cost(int(order.skill.magic_cost * GlobalData.map_magic_cost_adjustment))
	else:
		attacker.magic_cost(int(order.skill.magic_cost))
	map_gen.set_selector(attacker.map_pos)
	attacker.skill(order.selected_cell, order.skill, order.skill.animation_jump, order.damage_cells)
	await attacker.attack_finished
	if targets.is_empty():
		if order.skill.move_mode == Skill_base.move.SELF:
			await handle_skill_movement(order, attacker)
		order_ended.emit()
		return







#

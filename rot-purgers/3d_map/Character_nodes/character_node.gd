extends Node3D

class_name Character_node

@export var stats : Character_stats
@export var base_stats : Character_stats
@export var material : Material
@export var texture : Texture2D
@export var char_animation : AnimationPlayer
@export var char_model_node : Node3D
@export var skeleton : Node3D
@export var attack_trail : Weapon_trail
var heal_material : ShaderMaterial

var can_move := true
var can_attack := true
var is_defending := false
var has_order := false:
	set(value):
		has_order = value
		if value:
			%Executed_order.show()
		else:
			%Executed_order.hide()
var map_pos : Vector2i
var previous_map_pos : Vector2i
var pre_move_dir : Map_generator.directions
var can_undo_move := false
var is_enemy := true
var can_rearrange := true
var is_dead := false
var deflects_left : int = 0

var rot_pre_move : int = 0
var rot_cells_checks : Dictionary[Vector2i, bool] = {}

var previous_direction : Map_generator.directions = Map_generator.directions.N
var current_direction : Map_generator.directions = Map_generator.directions.N
var move_to_direction: Dictionary[Vector2i, Map_generator.directions] = {
	Vector2i(0, -1) : Map_generator.directions.N,
	Vector2i(0, 1) : Map_generator.directions.S,
	Vector2i(1, 0) : Map_generator.directions.E,
	Vector2i(-1, 0) : Map_generator.directions.W
}
var dir_to_angle : Dictionary[Map_generator.directions, float] = {
	Map_generator.directions.N : 0.0,
	Map_generator.directions.E : -PI/2,
	Map_generator.directions.W : PI/2,
	Map_generator.directions.S : PI
}
signal direction_changed
signal move_finished
signal attack_finished
signal animation_ended
signal skill_animated

@export var spell_start: Node3D
@export var dead_tree : AnimationTree

func set_rot(stage : int):
	if material is ShaderMaterial:
		material.set_shader_parameter("rot_stage", stage)
	else:
		push_error("wrong material")

func set_stats(char_stat : Character_stats):
	stats = char_stat.duplicate()
	stats.new()
	stats.self_node = self
	base_stats = char_stat.duplicate()
	ready()
	set_rot(stats.rot_stage)

func ready() -> void:
	material = load("uid://djueu0s6ee3mk").duplicate(true)
	material.set_shader_parameter("texture_albedo", texture)
	heal_material = load("uid://vtf56w5imft0").duplicate()
	if char_animation.has_animation("Idle"):
		char_animation.play("Idle")
	if skeleton == null:
		var temp = find_child("Skeleton3D", true)
		if temp != null:
			skeleton = temp
	if skeleton != null:
		for child in skeleton.get_children():
			if child is MeshInstance3D:
				child.set_surface_override_material(0, material)
				child.material_overlay = heal_material
	if material is ShaderMaterial:
		var noise_texture : NoiseTexture2D = NoiseTexture2D.new()
		noise_texture.seamless = true
		var noise = FastNoiseLite.new()
		noise.frequency = 0.02
		noise.seed = randi()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise_texture.noise = noise
		material.set_shader_parameter("rot_noise", noise_texture)

func new_round():
	can_move = true
	can_attack = true
	is_defending = false
	has_order = false
	can_undo_move = false
	can_rearrange = stats.can_rearrange_stats
	previous_map_pos = Vector2i(-1, -1)
	rot_cells_checks.clear()
	rot_pre_move = stats.rot_stage
	stats.health_pre_rot = stats.health
	
	stats.magic = clampi(stats.magic + int(stats.max_magic * 0.05), 0, stats.max_magic)
	stats.apply_boost_magic_cost()

func damage(value : float, display_mini := false):
	await get_tree().process_frame
	if value == -1:
		%Damage_numbers.text = "miss"
		%Damage_numbers.modulate = Color("ffffffff")
	else:
		stats.health = clampi(stats.health - int(value), 0, stats.max_health)
		%Damage_numbers.text = str(int(value))
		%Damage_numbers.modulate = Color("e80029")
		if display_mini:
			ObjectLink.mini_char_stats.display_damage(stats.health)
	if BattleHandler.enemies.has(self):
		if stats.AI_type == Character_stats.AI_types.NORMAL:
			stats.AI_type = Character_stats.AI_types.CHARGER
	display_damage(display_mini)

func display_damage(display_mini := false, is_heal := false):
	await get_tree().process_frame
	%Damage_numbers.show()
	if is_heal and display_mini:
		ObjectLink.mini_char_stats.display_damage(stats.health)
	if is_heal:
		await get_tree().create_timer(0.5).timeout
	else:
		SoundHandler.play_damage()
		if $AnimationPlayer.has_animation("Movement_anim/Damage"):
			$AnimationPlayer.play("Movement_anim/Damage")
		if char_animation.has_animation("Damage"):
			char_animation.play("Damage")
			await char_animation.animation_finished
			char_animation.play("Idle")
		else:
			await get_tree().create_timer(0.5).timeout
	check_dead()
	await data_removed
	animation_ended.emit()
	%Damage_numbers.hide()

signal data_removed
signal battle_can_over
func check_dead(display_mini = false):
	await get_tree().process_frame
	if stats.health == 0:
		await ObjectLink.map_gen.remove_enemy(self)
		BattleHandler.char_dies(self)
		is_dead = true
		data_removed.emit()
		if display_mini:
			ObjectLink.mini_char_stats.play_dead()
		if dead_tree:
			dead_tree.active = true
			var tween := create_tween()
			tween.tween_property(dead_tree, "parameters/dead/blend_amount", 1.0, 0.5)
			await tween.finished
		else:
			$AnimationPlayer.play("Movement_anim/Death")
			await $AnimationPlayer.animation_finished
		animation_ended.emit()
		battle_can_over.emit()
		if !dead_tree:
			queue_free()
	else:
		data_removed.emit()

func kill():
	stats.health = 0
	check_dead()

@warning_ignore("unused_parameter")
func move(target_cell : Vector2i, terrain_map : Dictionary[Vector2i, Terrain_data], 
select_zones : Array[Vector2i], map_boundary : Rect2i, map_cells : Dictionary[Vector2i, Map_cell]):
	pre_move_dir = current_direction
	rot_pre_move = stats.rot_stage
	var move_zones : Array[Vector2i]
	var dist : int = stats.get_stat_boosted(Character_stats.stats.move_speed)
	var jump : int = stats.get_stat_boosted(Character_stats.stats.jump_height)
	if BattleHandler.enemies.has(self):
		move_zones = ObjectLink.map_gen.get_flow_cells(
			map_pos, dist, false, true, jump, false
		)
	else:
		move_zones = ObjectLink.map_gen.get_flow_cells(
			map_pos, dist, false, false, jump
		)
	var path := find_flow_path(target_cell, move_zones, terrain_map)
	previous_map_pos = map_pos
	if path == []:
		var a_star := AStarGrid2D.new()
		a_star.region = map_boundary
		a_star.cell_size = Vector2i(1,1)
		a_star.default_compute_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
		a_star.default_estimate_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
		a_star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		a_star.update()
		
		a_star.fill_solid_region(a_star.region)
		for cell in move_zones:
			a_star.set_point_solid(cell, false)
		if BattleHandler.allies.has(self):
			for ally in BattleHandler.allies:
				a_star.set_point_solid(ally.map_pos, false)
		else:
			for enemy in BattleHandler.enemies:
				a_star.set_point_solid(enemy.map_pos, false)
		a_star.update()
		
		path = a_star.get_id_path(map_pos, target_cell)
	
	var prev_pos : Vector2i = map_pos
	
	path.remove_at(0)
	if path != []:
		turn(move_to_direction[path[0] - prev_pos], true, true)
		await self.direction_changed
		current_direction = move_to_direction[path[0] - prev_pos]
	
	for cell in path:
		var str_check := move_straight_check(cell, terrain_map, prev_pos)
		if str_check:
			prev_pos = map_pos
			if cell != path.back():
				continue
		if move_straight_list != []:
			var pos : Vector3 = Vector3(move_straight_list.back().x * 2.0, 0.0, move_straight_list.back().y * 2.0)
			pos.y = ObjectLink.map_gen.map_cells[move_straight_list.back()].position.y
			await move_normal(pos, move_straight_list.size() * 0.5, move_straight_list)
			move_straight_list = []
			if cell == path.back() and str_check:
				break
		previous_direction = current_direction
		turn(move_to_direction[cell - prev_pos], true)
		await self.direction_changed
		current_direction = move_to_direction[cell - prev_pos]
		await move_next(cell, terrain_map, map_cells, prev_pos)
		prev_pos = map_pos
	can_undo_move = true
	char_animation.play("Idle")
	check_stepped_cell()
	move_finished.emit()

var making_move := false
func make_planned_move(move_data : Planned_move_data):
	making_move = true
	var map_gen : Map_generator = ObjectLink.map_gen
	move(move_data.target_cell, map_gen.terrain_map, move_data.select_zones,
	map_gen.selector_boundary, map_gen.map_cells)
	await self.move_finished
	
	#turn(move_data.dir)
	#await self.direction_changed
	making_move = false

var neighbors_sides : Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.LEFT,
]

func find_flow_path(target_cell : Vector2i, select_zones : Array[Vector2i], 
terrain_map : Dictionary[Vector2i, Terrain_data]) -> Array:
	var paths : Array[Array] = [[map_pos]]
	var path : Array
	var iter := stats.move_speed
	var border : Array[Vector2i] = [map_pos]
	while true and iter >= 0:
		var new_paths : Array[Array] = []
		for old_path : Array[Vector2i] in paths:
			for n_c in neighbors_sides:
				var new_cell : Vector2i = n_c + old_path.back()
				if !select_zones.has(new_cell):
					continue
				if border.has(new_cell):
					continue
				var h1 : int = terrain_map[new_cell].height
				var h2 : int = terrain_map[old_path.back()].height
				if h1 - h2 > stats.jump_height:
					continue
				var new_path : Array = old_path.duplicate(true)
				new_path.append(new_cell)
				new_paths.append(new_path)
		paths = new_paths
		for check_path in paths:
			if !border.has(check_path.back()):
				border.append(check_path.back())
			if check_path.back() == target_cell:
				path = check_path
				break
		iter -= 1
	return path

var move_straight_list : Array[Vector2i] = []
func move_straight_check(target_cell : Vector2i, terrain_map : Dictionary[Vector2i, Terrain_data],
prev_pos : Vector2i) -> bool:
	if move_to_direction[target_cell - prev_pos] != current_direction:
		return false
	if terrain_map[prev_pos].height != terrain_map[target_cell].height:
		return false
	move_straight_list.append(target_cell)
	map_pos = target_cell
	return true

func move_next(target_cell : Vector2i, terrain_map : Dictionary[Vector2i, Terrain_data],
map_cells : Dictionary[Vector2i, Map_cell], prev_pos : Vector2i):
	if terrain_map[prev_pos].height == terrain_map[target_cell].height:
		await move_normal(map_cells[target_cell].position, 0.5, [target_cell])
	else:
		var height : int = terrain_map[target_cell].height - terrain_map[prev_pos].height
		if height >=-5 and height <= 5:
			await move_step(map_cells[target_cell].position)
		elif height > 0:
			await move_jump(map_cells[target_cell].position)
		else:
			await move_drop(map_cells[target_cell].position)
	map_pos = target_cell

func check_stepped_cell():
	if rot_cells_checks.has(map_pos):
		if rot_cells_checks[map_pos]:
			return
		await stats.change_rot(1)
		set_rot(stats.rot_stage)
		return
	if ObjectLink.map_gen.object_map.has(map_pos):
		var obj_data : Map_object = ObjectLink.map_gen.object_map[map_pos]
		if obj_data.object_type != Map_object.types.ROT:
			return
		if randf() >= obj_data.rot_chance:
			rot_cells_checks[map_pos] = true
			return
		rot_cells_checks[map_pos] = false
		await change_rot(1)

@warning_ignore("unused_parameter")
func move_normal(pos : Vector3, time := 0.5, path : Array[Vector2i] = []):
	var tween := create_tween()
	tween.tween_property(self, "position", pos, time)
	if char_animation.has_animation("Walk"):
		if char_animation.current_animation != "Walk":
			char_animation.play("Walk")
	await tween.finished
	#for cell in path:
		#await get_tree().create_timer(0.5).timeout
		#map_pos = cell
		#check_stepped_cell()

func move_step(pos : Vector3):
	var ap : AnimationPlayer = $AnimationPlayer
	var anim := ap.get_animation("Movement_anim/move_step")
	anim.track_set_key_value(0, 0, position)
	var dir : Vector3 = pos - position
	var step : Vector3 = Vector3(position.x + dir.x / 2.0, position.y, position.z + dir.z / 2.0)
	anim.track_set_key_value(0, 1, step)
	step.y += dir.y
	anim.track_set_key_value(0, 2, step)
	anim.track_set_key_value(0, 3, pos)
	ap.play("Movement_anim/move_step")
	
	await ap.animation_finished
	#position = pos

func move_jump(pos : Vector3):
	var ap : AnimationPlayer = $AnimationPlayer
	var anim := ap.get_animation("Movement_anim/move_jump")
	anim.track_set_key_value(0, 0, position)
	var dir : Vector3 = pos - position
	var step : Vector3 = position + Vector3(dir.x * 0.25, dir.y, dir.z * 0.25)
	anim.track_set_key_value(0, 1, step)
	step = position + Vector3(dir.x * 0.75, dir.y + 0.5, dir.z * 0.75)
	anim.track_set_key_value(0, 2, step)
	anim.track_set_key_value(0, 3, pos)
	if char_animation.has_animation("Jump_up"):
		await play_jump()
	else:
		ap.play("Movement_anim/move_jump")
		await ap.animation_finished
	play_idle()
	#position = pos

func play_jump():
	char_animation.play("Crouch_jump_up")
	await char_animation.animation_finished
	$AnimationPlayer.play("Movement_anim/move_jump")
	char_animation.play("Jump_up")
	await $AnimationPlayer.animation_finished
	char_animation.play("Land_jump_up")
	await char_animation.animation_finished

func play_idle():
	char_animation.play("Idle")

func move_drop(pos : Vector3):
	var ap : AnimationPlayer = $AnimationPlayer
	var anim := ap.get_animation("Movement_anim/move_jump")
	anim.track_set_key_value(0, 0, position)
	var dir : Vector3 = pos - position
	var step : Vector3 = position + Vector3(dir.x * 0.25, 0.5, dir.z * 0.25)
	anim.track_set_key_value(0, 1, step)
	step = position + Vector3(dir.x * 0.75, 0, dir.z * 0.75)
	anim.track_set_key_value(0, 2, step)
	anim.track_set_key_value(0, 3, pos)
	if char_animation.has_animation("Jump_up"):
		await play_jump_down()
	else:
		ap.play("Movement_anim/move_jump")
		await ap.animation_finished
	play_idle()
	#position = pos

func play_jump_down():
	char_animation.play("Crouch_jump_down")
	await char_animation.animation_finished
	$AnimationPlayer.play("Movement_anim/move_jump")
	char_animation.play("Jump_down")
	await $AnimationPlayer.animation_finished
	char_animation.play("Land_jump_down")
	await char_animation.animation_finished

func defend():
	can_attack = false
	has_order = true
	is_defending = true

func turn(new_dir : Map_generator.directions, skip_animation := false, forse_turn := false):
	await get_tree().process_frame
	if new_dir == current_direction:
		if !forse_turn:
			turn_finished()
			return
	else:
		previous_direction = current_direction
		current_direction = new_dir
	
	var q := Quaternion(Vector3.UP, dir_to_angle[new_dir])
	if skip_animation:
		quaternion = q
		turn_finished()
	else:
		var tween := create_tween()
		tween.tween_property(self, "quaternion", q, 0.5)
		tween.tween_callback(turn_finished)

func turn_finished():
	direction_changed.emit()

func heal(value : float):
	await change_rot(-1)
	var heal_val : int = int(stats.max_health * value)
	stats.heal(value)
	%Damage_numbers.text = str(heal_val)
	%Damage_numbers.modulate = Color("39ad00ff")
	display_damage(true, true)
	
	heal_material.set_shader_parameter("Model_y_pos", global_position.y)
	heal_material.set_shader_parameter("line_pos", 2.0)
	heal_material.set_shader_parameter("active", true)
	var tween := create_tween()
	tween.tween_property(heal_material, "shader_parameter/line_pos", -0.1, 0.5)
	await tween.finished
	heal_material.set_shader_parameter("active", false)

func attack(target_cell : Vector2i):
	turn_for_attack(target_cell)
	await self.direction_changed
	var ranged_checK := true
	for neib in neighbors_sides:
		var cell := neib + map_pos
		if target_cell == cell:
			melee_attack()
			await projectile_hit
			ranged_checK = false
			break
	if ranged_checK:
		ranged_attack(target_cell)
		await projectile_hit
	attack_finished.emit()
	if ranged_checK:
		turn_to_target(target_cell, true)

func melee_attack():
	if char_animation.has_animation("Attack_1_windup"):
		char_animation.play("Attack_1_windup")
		await char_animation.animation_finished
		if attack_trail != null:
			attack_trail.turn_on()
		char_animation.play("Attack_1")
		await char_animation.animation_finished
		projectile_hit.emit()
		if attack_trail != null:
			attack_trail.turn_off()
		char_animation.play("Attack_1_back")
		await char_animation.animation_finished
		char_animation.play("Idle")
	else:
		await get_tree().process_frame
		projectile_hit.emit()

func deflect():
	await get_tree().process_frame
	if char_animation.has_animation("Attack_1"):
		char_animation.play("Attack_1")
		await char_animation.animation_finished
	attack_finished.emit()
	if char_animation.has_animation("Attack_1_back"):
			char_animation.play("Attack_1_back")

signal projectile_hit
@warning_ignore("unused_parameter")
func ranged_attack(target_cell : Vector2i):
	await get_tree().process_frame
	projectile_hit.emit()
	pass

func turn_for_attack(target_cell : Vector2i):
	var target : Vector3 = Vector3(target_cell.x * 2.0, 0.0, target_cell.y * 2.0)
	target.y = position.y
	var quat_0 : Quaternion = quaternion
	look_at(target)
	var quat_1 : Quaternion = quaternion
	quaternion = quat_0
	
	var tween := create_tween()
	tween.tween_property(self, "quaternion", quat_1, 0.5)
	tween.tween_callback(direction_changed.emit)

func skill(target_cell : Vector2i, skill_data : Skill_base, skill_is_jump := false,
cells : Array[Vector2i] = []):
	await get_tree().process_frame
	if skill_data.turn_to_animation_tartet:
		turn_for_attack(target_cell)
	else:
		turn_to_target(target_cell)
	await self.direction_changed
	if skill_data.animation_node_UID != "":
		#load_skill_animation(skill_data)
		skill_animation_thread = Thread.new()
		skill_animation_thread.start(load_skill_animation.bind(skill_data))
		await skill_loaded
		var skill_node : Skill_animation_3d = skill_animation_node
		skill_node.hide()
		add_child(skill_node)
		var pos : Vector3
		if ObjectLink.map_gen.map_cells.has(target_cell):
			pos = ObjectLink.map_gen.map_cells[target_cell].position
		else:
			pos = Vector3(target_cell.x * 2.0, 0, target_cell.y * 2.0)
		if !skill_data.skill_handles_animation:
			await skill_windup(skill_data.char_animation_id)
			skill_node.show()
			skill_node.start(pos, cells)
			await skill_node.projectile_send
			animate_skill(skill_node)
			await skill_node.animation_finished
		else:
			skill_node.show()
			skill_node.start(pos, cells)
			await skill_node.animation_finished
	elif !skill_is_jump:
		await skill_windup()
		animate_skill(null)
		await projectile_hit
	
	if skill_is_jump:
		animate_skill_jump(target_cell)
	else:
		attack_finished.emit()
	
	if skill_data.turn_to_animation_tartet:
		turn_to_target(target_cell, true)

signal skill_loaded
var skill_animation_node : Skill_animation_3d = null
var skill_animation_thread : Thread
func load_skill_animation(skill_data : Skill_base):
	var skill_node : Skill_animation_3d = load(skill_data.animation_node_UID).instantiate()
	call_deferred("skill_animation_loaded")
	return skill_node

func skill_animation_loaded():
	#if skill_animation_thread.is_alive():
	skill_animation_node = skill_animation_thread.wait_to_finish()
	skill_loaded.emit()

var current_id : int = 0
func skill_windup(id := 0):
	current_id = id
	if char_animation.has_animation("Spell_1_windup"):
		char_animation.play("Spell_1_windup")
		await char_animation.animation_finished

@warning_ignore("unused_parameter")
func animate_skill(skill_node : Skill_animation_3d):
	await get_tree().process_frame
	if char_animation.has_animation("Spell_1") and skill_node == null:
		char_animation.play("Spell_1")
		await char_animation.animation_finished
		projectile_hit.emit()
		char_animation.play("Spell_1_back")
		await char_animation.animation_finished
		char_animation.play("Idle")
	elif skill_node != null and char_animation.has_animation("Spell_1_back"):
		await skill_node.animation_finished
		char_animation.play("Spell_1_back")
		await char_animation.animation_finished
		char_animation.play("Idle")
	else:
		projectile_hit.emit()
	skill_animated.emit()

func animate_skill_jump(target_cell):
	if char_animation.has_animation("Spell_jump_up"):
		char_animation.play("Spell_jump_up")
		await char_animation.animation_finished
		
		var ap : AnimationPlayer = $AnimationPlayer
		var anim := ap.get_animation("Movement_anim/Spell_jump_up")
		anim.track_set_key_value(0, 0, position)
		anim.track_set_key_value(0, 1, position + Vector3(0, 10, 0))
		ap.play("Movement_anim/Spell_jump_up")
		await ap.animation_finished
		
		char_animation.play("Spell_jump_attack_windup")
		await char_animation.animation_finished
		attack_trail.turn_on()
		char_animation.play("Spell_jump_attack")
		await char_animation.animation_finished
		attack_trail.turn_off()
		
		send_projectile(target_cell)
		
		anim = ap.get_animation("Movement_anim/Spell_jump_back")
		anim.track_set_key_value(0, 0, position)
		anim.track_set_key_value(0, 1, position - Vector3(0, 10, 0))
		ap.play("Movement_anim/Spell_jump_back")
		char_animation.play("Spell_jump_attack_back")
		await char_animation.animation_finished
		char_animation.play("Spell_jump_back")
		await char_animation.animation_finished
		char_animation.play("Spell_jump_back_land")
	else:
		attack_finished.emit()

func send_projectile(target_cell):
	var projectile : Node3D = %Flying_slash.duplicate()
	BattleHandler.map_gen.add_child(projectile)
	projectile.global_position = %Flying_slash.global_position
	projectile.global_rotation = %Flying_slash.global_rotation
	projectile.show()
	var tween := create_tween()
	var pos : Vector3
	if BattleHandler.map_gen.map_cells.has(target_cell):
		pos = BattleHandler.map_gen.map_cells[target_cell].position
	else:
		pos = Vector3(target_cell.x * 2.0, 0, target_cell.y * 2.0)
	tween.tween_property(projectile, "position", pos, 1.0)
	tween.tween_callback(remove_projectile.bind(projectile))

func remove_projectile(projectile : Node3D):
	projectile.queue_free()
	attack_finished.emit()

var dir_to_vector : Dictionary[Map_generator.directions, Vector2i] = {
	Map_generator.directions.N : Vector2i(0, -1),
	Map_generator.directions.S : Vector2i(0, 1),
	Map_generator.directions.E : Vector2i(1, 0),
	Map_generator.directions.W : Vector2i(-1, 0)
}
var dir_arr : Array[Map_generator.directions] = [
	Map_generator.directions.N, Map_generator.directions.E, 
	Map_generator.directions.S, Map_generator.directions.W]

func turn_to_target(target_cell : Vector2i, forse_turn := false):
	var angle : float
	var dir : Vector2 = (target_cell - map_pos)
	dir = dir.normalized()
	angle = dir.angle_to(dir_to_vector[current_direction])
	angle = rad_to_deg(angle)
	if angle > -50 and angle < 50 and !forse_turn:
		await get_tree().process_frame
		turn_finished()
		return
	var id : int = dir_arr.find(current_direction)
	var new_dir : Map_generator.directions = current_direction
	if angle > 50 and angle < 140:
		if id == 0:
			id = 4
		new_dir = dir_arr[id - 1]
	elif angle < -50 and angle > -140:
		if id == 3:
			id = -1
		new_dir = dir_arr[id + 1]
	elif angle > 50 or angle < -50:
		if id >= 2:
			id -= 4
		new_dir = dir_arr[id + 2]
	turn(new_dir, false, forse_turn)

func undo_move(map_cells : Dictionary[Vector2i, Map_cell]):
	position = map_cells[previous_map_pos].position
	can_move = true
	map_pos = previous_map_pos
	can_undo_move = false
	turn(pre_move_dir, true)
	await change_rot(rot_pre_move - stats.rot_stage)
	#await stats.change_rot(rot_pre_move - stats.rot_stage)
	#set_rot(stats.rot_stage)
	stats.health = stats.health_pre_rot

func load_state(save_char_data : Save_char_data):
	can_move = save_char_data.can_move
	can_attack = save_char_data.can_attack
	is_defending = save_char_data.is_defending
	has_order = save_char_data.has_order
	can_undo_move = save_char_data.can_undo_move
	map_pos = save_char_data.map_pos
	previous_map_pos = save_char_data.previous_map_pos
	await set_stats(save_char_data.stats)
	is_enemy = save_char_data.is_enemy
	can_rearrange = save_char_data.can_rearrange
	turn(save_char_data.current_direction, true)

func magic_cost(value : int):
	stats.magic -= value

func move_flyer(data : Planned_move_data):
	var neib_3d : Array[Vector3] = ObjectLink.enemy_manager.neib_3d
	
	var astar_3d := AStar3D.new()
	var vec_to_id : Dictionary[Vector3, int] = {}
	var id_to_vec : Dictionary[int, Vector3] = {}
	var id := 0
	for pos in data.pos_pos:
		astar_3d.add_point(id, pos)
		vec_to_id[pos] = id
		id_to_vec[id] = pos
		id += 1
	for pos in data.pos_pos:
		for neib in neib_3d:
			var test_vec : Vector3 = pos + neib
			if vec_to_id.has(test_vec):
				astar_3d.connect_points(vec_to_id[pos], vec_to_id[test_vec])
	
	var path := astar_3d.get_id_path(vec_to_id[position], vec_to_id[data.target_pos])
	path.remove_at(0)
	
	for i in path:
		var tween := create_tween()
		tween.tween_property(self, "position", id_to_vec[i], 0.25)
		await tween.finished
		#tween.tween_callback(func() -> void:
			#can_undo_move = true
			#move_finished.emit()
			#)
	
	can_undo_move = true
	move_finished.emit()

func change_rot(value : int):
	await stats.change_rot(value)
	await set_rot(stats.rot_stage)






#

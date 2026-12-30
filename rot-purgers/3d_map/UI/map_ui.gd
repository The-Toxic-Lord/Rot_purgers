extends CanvasLayer

class_name Map_UI

@onready var map_generator : Map_generator = get_parent()
@onready var mini_char_stats: Mini_char_stats = %Mini_char_stats
@onready var turn_menu: Turn_menu = %Turn_menu

signal map_spawn_character

var selected_char : Character_node

@onready var menues : Array[Control] = [
	%Turn_menu, %Char_action_menu, %Character_select_menu, %Focused_char_stats, %Spell_select_menu
]

func open_spawn_menu():
	map_generator.freze_selector = true
	%Character_select_menu.show()
	await get_tree().process_frame
	%Character_list.get_child(0).grab_focus()
	%Height_box.hide()

var button_to_char : Dictionary[BaseButton, Character_stats] = {}
var spawn_list : Dictionary[Character_stats, BaseButton]

func populate_spawn_list(map_data : Map_data, loading := false):
	if loading:
		for i in GlobalData.ally_team.size():
			var ch : Character_stats = GlobalData.ally_team[i]
			await make_spawn_button(ch)
		%Character_list.move_child(%Close_spawn, %Character_list.get_children().size() - 1)
		return
	for ch : Character_stats in map_data.player_chars:
		if GlobalData.dead_chars.has(ch.name):
			continue
		var ch_st : Character_stats = ch.duplicate()
		await make_spawn_button(ch_st)
		GlobalData.ally_team.append(ch_st)
	GlobalData.apply_char_mods()
	for ch in GlobalData.ally_team:
		ch.stats_adjust()
	%Character_list.move_child(%Close_spawn, %Character_list.get_children().size() - 1)

func make_spawn_button(ch : Character_stats):
	var bt : Button = load("uid://dk2af1blnp7lq").instantiate().duplicate()
	%Character_list.add_child(bt)
	button_to_char[bt] = ch
	spawn_list[ch] = bt
	bt.text = ch.name
	#ch.stats_adjust()
	bt.pressed.connect(spawn_character.bind(ch))
	bt.focus_entered.connect(show_focus_char_stats.bind(ch))
	bt.mouse_entered.connect(func() -> void:
		bt.grab_focus()
	)

func show_focus_char_stats(ch : Character_stats):
	%Focused_char_stats.update_stats(ch)
	%Focused_char_stats.show()
	%Height_box.hide()

func close_spawn_menu():
	map_generator.freze_selector = false
	map_generator.state = Map_generator.states.SELECT
	$Focused_char_stats.hide()
	%Character_select_menu.hide()
	%Height_box.show()

func spawn_character(ch : Character_stats):
	map_spawn_character.emit(ch)
	button_to_char.erase(spawn_list[ch])
	spawn_list[ch].queue_free()
	spawn_list.erase(ch)
	GlobalData.ally_team.erase(ch)
	%Character_select_menu.hide()

func show_mini_stats(ch : Character_stats):
	%Mini_char_stats.update_stats(ch)
	%Mini_char_stats.show()

func hide_mini_stats():
	%Mini_char_stats.hide()

func open_char_action_menu(ch : Character_node, id : int = 0):
	map_generator.freze_selector = true
	selected_char = ch
	hide_mini_stats()
	%Height_box.hide()
	%Char_action_menu.update_disabled(ch)
	%Char_action_menu.show()
	await get_tree().process_frame
	%Char_action_menu.focus(id)
	show_focus_char_stats(ch.stats)

func _on_char_action_menu_exit() -> void:
	show_mini_stats(selected_char.stats)
	%Char_action_menu.hide()
	%Height_box.show()
	$Focused_char_stats.hide()
	map_generator.freze_selector = false
	map_generator.state_select()
	_on_spell_select_menu_exit()

func _on_char_action_menu_move() -> void:
	_on_spell_select_menu_exit()
	map_generator.spawn_select_zone(selected_char, Map_generator.states.MOVE)
	map_generator.freze_selector = false
	map_generator.state = Map_generator.states.MOVE
	%Char_action_menu.hide()
	%Height_box.show()
	$Focused_char_stats.hide()
	%Spell_select_menu.clear_skills()

func _on_char_action_menu_attack() -> void:
	_on_spell_select_menu_exit()
	map_generator.spawn_select_zone(selected_char, Map_generator.states.ATTACK)
	map_generator.freze_selector = false
	map_generator.state = Map_generator.states.ATTACK
	%Char_action_menu.hide()
	%Height_box.show()
	$Focused_char_stats.hide()

func open_turn_menu():
	map_generator.freze_selector = true
	%Turn_menu.show()
	%Height_box.hide()
	await get_tree().process_frame
	%Turn_menu.focus()

func _on_turn_menu_exit() -> void:
	#if map_generator is not Tutorial:
		#await make_save()
	var main : Main_node = map_generator.get_parent()
	await main.transition_start()
	await main.load_background()
	main.show_menu()
	GlobalData.clear_data()
	map_generator.queue_free()
	await main.transition_end()

func close_all():
	if ObjectLink.save_menu.visible:
		return
	if %Spell_select_menu.visible:
		%Spell_select_menu.hide()
		%Spell_select_menu.clear_skills()
		%Char_action_menu.focus(2)
		%Skill_description.hide()
		return
	if %Rearrange_menu.visible:
		%Rearrange_menu.hide()
		%Rearrange_menu.remove_changes()
		await %Char_action_menu.update_disabled(selected_char)
		%Char_action_menu.focus(5)
		return
	if %Stats_boost_menu.visible:
		%Stats_boost_menu.hide()
		await %Char_action_menu.update_disabled(selected_char)
		%Char_action_menu.focus(6)
		return
	for menu in menues:
		menu.hide()
	map_generator.freze_selector = false
	map_generator.state_select()
	%Height_box.show()
	if map_generator.char_positions.has(map_generator.selected_cell):
		show_mini_stats(map_generator.char_positions[map_generator.selected_cell].stats)
	map_generator.try_mouse_raycast()

func _on_turn_menu_execute() -> void:
	%Turn_menu.hide()
	BattleHandler.execute_orders()
	await BattleHandler.orders_executed
	map_generator.freze_selector = false
	map_generator.state_select()

func _on_turn_menu_end_turn() -> void:
	BattleHandler.end_player_turn()
	%Turn_menu.hide()
	%Height_box.show()
	map_generator.state_select()

func _on_char_action_menu_defend() -> void:
	_on_spell_select_menu_exit()
	selected_char.defend()
	
	show_mini_stats(selected_char.stats)
	%Char_action_menu.hide()
	%Height_box.show()
	$Focused_char_stats.hide()
	map_generator.freze_selector = false
	map_generator.state_select()

func _on_char_action_menu_spell() -> void:
	%Spell_select_menu.load_skills(selected_char)
	%Spell_select_menu.show()
	await get_tree().process_frame
	%Spell_select_menu.focus()

func _on_spell_select_menu_skill_selected(skill : Skill_base) -> void:
	%Spell_select_menu.clear_skills()
	%Spell_select_menu.hide()
	%Char_action_menu.hide()
	%Height_box.show()
	%Focused_char_stats.hide()
	%Skill_description.hide()
	map_generator.freze_selector = false
	match skill.skill_type:
		#Skill_base.skill_types.ATTACK:
			#map_generator.display_skill(skill)
			#map_generator.state = Map_generator.states.SKILL
		Skill_base.skill_types.HEAL:
			map_generator.state_select()
			BattleHandler.add_heal(selected_char, skill)
			selected_char.can_attack = false
			selected_char.has_order = true
		Skill_base.skill_types.TERRAIN:
			map_generator.terrain_skill_selected(skill)
			map_generator.state = Map_generator.states.SKILL_TERRAIN
			%Terrain_mod.show()
		Skill_base.skill_types.PROTECT:
			map_generator.state = Map_generator.states.SKILL_PROTECT
			map_generator.show_defend_zone(skill)
		_:
			map_generator.display_skill(skill)
			map_generator.state = Map_generator.states.SKILL
			#map_generator.state_select()
			#selected_char.can_attack = false
			#selected_char.has_order = true
			#BattleHandler.add_protect(selected_char, skill)

func _on_spell_select_menu_exit() -> void:
	%Spell_select_menu.clear_skills()
	%Spell_select_menu.hide()
	%Skill_description.hide()
	%Char_action_menu.focus()

func back_to_skill_selection():
	map_generator.freze_selector = true
	%Spell_select_menu.load_skills(selected_char)
	%Spell_select_menu.show()
	%Height_box.hide()
	%Char_action_menu.show()
	%Focused_char_stats.show()
	await get_tree().process_frame
	%Spell_select_menu.focus()

func flush_skill_menu():
	%Spell_select_menu.clear_skills()

func make_save() -> Game_save:
	var game_save := Game_save.new()
	await game_save.make_save()
	return game_save

func update_height(value : int):
	%Height_lb.text = str(value)

@onready var dead_zone : Rect2 = Rect2(%Terrain_mod.position, %Terrain_mod.size)
func update_terrain_cells(value : int):
	var cell_select : OptionButton = %Cell_select
	if value > cell_select.item_count:
		var check : bool = false
		if cell_select.item_count == 0:
			check = true
		cell_select.add_item(tr("TERRAIN_MOD_CELL") + str(value))
		if check:
			cell_select.select(0)
			await get_tree().process_frame
			_on_cell_select_item_selected(0)
	elif value < cell_select.item_count:
		cell_select.remove_item(cell_select.item_count - 1)
	%Terrain_cost.text = tr("TERRAIN_MOD_COST") + str(calculate_terrain_cost())

var selected_index : int
func _on_cell_select_item_selected(index: int) -> void:
	map_generator.move_camera_to_cell(index)
	selected_index = index
	var cell : Vector2i = map_generator.terrain_mod_selected_cells[index]
	%current_heilght_lb.text = tr("TERRAIN_MOD_CURRENT") + str(map_generator.terrain_map[cell].height)
	%mod_heilght_lb.text = tr("TERRAIN_MOD_MOD") + str(map_generator.terrain_mod_data[cell].height)

@onready var terrain_mod_buttons : Dictionary[BaseButton, int] = {
	%terr_bt_01 : int(%terr_bt_01.text),
	%terr_bt_02 : int(%terr_bt_02.text),
	%terr_bt_03 : int(%terr_bt_03.text),
	%terr_bt_04 : int(%terr_bt_04.text),
	%terr_bt_05 : int(%terr_bt_05.text),
	%terr_bt_06 : int(%terr_bt_06.text),
}
func _on_terr_bt_pressed(source: BaseButton) -> void:
	var cell : Vector2i = map_generator.terrain_mod_selected_cells[selected_index]
	map_generator.terrain_mod_data[cell].height += terrain_mod_buttons[source]
	%mod_heilght_lb.text = tr("TERRAIN_MOD_MOD") + str(map_generator.terrain_mod_data[cell].height)
	map_generator.move_map_cell_height(selected_index)
	%Terrain_cost.text = tr("TERRAIN_MOD_COST") + str(calculate_terrain_cost())

func _on_terrain_mod_button_pressed() -> void:
	clear_terrain_stuff()
	selected_char.magic_cost(calculate_terrain_cost())
	map_generator.cast_terrain_mod()
	%Terrain_mod.hide()
	%Cell_select.clear()

func _on_terrain_mod_back_pressed() -> void:
	map_generator.reset_map_cells_height()
	%Terrain_mod.hide()
	back_to_skill_selection()
	clear_terrain_stuff()
	map_generator.clear_select_zone()
	map_generator.state = Map_generator.states.MENU

func clear_terrain_stuff():
	var cell_select : OptionButton = %Cell_select
	cell_select.clear()
	selected_index = 0
	%Terrain_cost.text = tr("TERRAIN_MOD_COST") + str(0)

func calculate_terrain_cost() -> int:
	var cost : int = 0
	for terr_cell : Vector2i in map_generator.terrain_mod_data.keys():
		var base_height : int = map_generator.terrain_map[terr_cell].height
		var new_height : int = map_generator.terrain_mod_data[terr_cell].height
		var added_cost : int = abs(base_height - new_height)
		if map_generator.char_positions.has(terr_cell):
			if map_generator.char_positions[terr_cell].name == "Neiro":
				added_cost *= 10
			elif map_generator.char_positions[terr_cell] != selected_char:
				added_cost *= 2
		cost += added_cost
	@warning_ignore("narrowing_conversion")
	cost *= 0.1
	@warning_ignore("narrowing_conversion")
	cost *= GlobalData.map_magic_cost_adjustment
	return cost

func switch_to_height_mod():
	%Cell_select.grab_focus()

func _ready() -> void:
	var pop : PopupMenu = %Cell_select.get_popup()
	pop.max_size = Vector2(9999, 500)
	ObjectLink.focused_char_stats = %Focused_char_stats
	ObjectLink.mini_char_stats = %Mini_char_stats
	ObjectLink.map_ui = self

func _on_char_action_menu_rearange() -> void:
	_on_spell_select_menu_exit()
	%Rearrange_menu.show()
	%Rearrange_menu.load_char(selected_char)
	%Char_action_menu.disable_all()
	%Rearrange_menu.focus()

func _on_rearange_menu_confirm() -> void:
	selected_char.can_rearrange = false
	%Char_action_menu.update_disabled(selected_char)
	%Char_action_menu.focus()

func show_accuracy(targets : Array[Character_stats], skill : Skill_base = null):
	%Accuracy_box.update_data(selected_char.stats, targets, skill)
	%Accuracy_box.show()

func hide_accuracy():
	%Accuracy_box.hide()

func _on_char_action_menu_boost() -> void:
	%Stats_boost_menu.load_char(selected_char)
	%Stats_boost_menu.show()
	%Char_action_menu.disable_all()
	%Stats_boost_menu.focus()

func _on_stats_boost_menu_confirm() -> void:
	await %Char_action_menu.update_disabled(selected_char)
	%Char_action_menu.focus()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		%Terrain_cost.text = tr("TERRAIN_MOD_COST")
		%current_heilght_lb.text = tr("TERRAIN_MOD_CURRENT")
		%mod_heilght_lb.text = tr("TERRAIN_MOD_MOD")

func save_grab_focus():
	var turn_menu: Turn_menu = %Turn_menu
	turn_menu.focus(3)







#

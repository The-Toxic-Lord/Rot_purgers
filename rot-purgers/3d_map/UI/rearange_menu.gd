extends MarginContainer

class_name Rearrange_menu

@onready var labels : Array[Label] = [
	%Health_lb, %Strength_lb2, %Defence_lb3, 
	%Accuracy_lb4, %Speed_lb5, %Jump_lb6, %Move_lb7
]

@onready var sliders : Array[HSlider] = [
	%Health_slider, %Strength_slider2, %Defence_slider3, 
	%Accuracy_slider4, %Speed_slider5, %Jump_height_slider, %"Move_speed _slider"
]

var stats : Array[Character_stats.stats] = [
	Character_stats.stats.max_health,
	Character_stats.stats.strength,
	Character_stats.stats.defence,
	Character_stats.stats.accuracy,
	Character_stats.stats.speed,
	Character_stats.stats.jump_height,
	Character_stats.stats.move_speed
]

signal confirm

var lb_keys : Array[String] = [
	"STAT_HP_PR" ,"STAT_STR_PR", "STAT_DEF_PR", "STAT_ACC_PR",
"STAT_SPD_PR", "STAT_JMP_PR", "STAT_MV_PR"
]

var char_stats : Character_stats
var old_stats : Character_stats
func load_char(char_node : Character_node):
	var char_stats_base : Character_stats = char_node.base_stats
	char_stats = char_node.stats
	old_stats = char_stats.duplicate(true)
	%Readjust_points.text = "Readjust points : " + str(char_stats.readjust_points)
	for i in stats.size():
		var slider : HSlider = sliders[i]
		slider.max_value = char_stats_base.get_stat(stats[i]) * 1.5
		slider.min_value = char_stats_base.get_stat(stats[i]) * 0.5
		match i:
			0, 3, 4:
				slider.step = 5.0
				slider.max_value = snapped(char_stats_base.get_stat(stats[i]) * 1.5, 5)
				slider.min_value = snapped(char_stats_base.get_stat(stats[i]) * 0.5, 5)
			5:
				slider.step = 5.0
				slider.min_value = 10
				slider.max_value = 50
			6:
				slider.min_value = char_stats_base.get_stat(stats[i]) - 3
				slider.max_value = char_stats_base.get_stat(stats[i]) + 3
		slider.value = char_stats.get_stat(stats[i])
		var label : Label = labels[i]
		var ii : int = label.text.find(":")
		label.text = label.text.substr(0, ii + 2)
		label.text += str(char_stats.get_stat(stats[i]))

func _on_slider_drag_ended(value_changed: bool, source: Slider) -> void:
	if !value_changed:
		return
	
	var value : float = source.value
	var id : int = sliders.find(source)
	var stat_value : int = char_stats.get_stat(stats[id])
	var readjust_points : int = char_stats.readjust_points
	
	if readjust_points == 0 and stat_value < int(value):
		source.value = stat_value
		return
	
	var diff : int = int(value) - stat_value
	match id:
		0, 3, 4:
			@warning_ignore("narrowing_conversion")
			diff *= 0.2
		5:
			@warning_ignore("narrowing_conversion")
			diff *= 0.4
		6:
			diff *= 5
	
	readjust_points -= diff
	stat_value = int(value)
	if readjust_points < 0:
		match id:
			0, 3, 4:
				stat_value += readjust_points * 5
			5:
				@warning_ignore("narrowing_conversion")
				stat_value += readjust_points as float * 5 / 2
			6:
				@warning_ignore("narrowing_conversion")
				stat_value += readjust_points as float / 5
			_:
				stat_value += readjust_points
		if id != 6:
			readjust_points = 0
		else:
			while readjust_points < 0:
				readjust_points += 5
		source.value = stat_value
	
	if id == 0:
		var delta : float = char_stats.max_health as float / stat_value
		@warning_ignore("narrowing_conversion")
		char_stats.health = int(char_stats.health as float / delta)
		char_stats.health = snappedi(char_stats.health, 5)
	char_stats.set_stat(stats[id], stat_value)
	char_stats.readjust_points = readjust_points
	
	var label : Label = labels[id]
	label.text = tr(lb_keys[id])
	label.text += str(int(stat_value))
	%Readjust_points.text = tr("READJ_PTS") + str(readjust_points)

func _on_slider_value_changed(value: float, source: Range) -> void:
	var id : int = sliders.find(source)
	var label : Label = labels[id]
	label.text = tr(lb_keys[id])
	label.text += str(int(value))
	
	var readjust_points : int = char_stats.readjust_points
	var stat_value : int = char_stats.get_stat(stats[id])
	var diff : int = int(value) - stat_value
	match id:
		0, 3, 4:
			@warning_ignore("narrowing_conversion")
			diff *= 0.2
		5:
			@warning_ignore("narrowing_conversion")
			diff *= 0.4
		6:
			diff *= 5
	readjust_points -= diff
	%Readjust_points.text = tr("READJ_PTS") + str(readjust_points)

func _on_confirm_bt_pressed() -> void:
	hide()
	confirm.emit()
	ObjectLink.focused_char_stats.update_stats(char_stats)

func remove_changes():
	for id in stats.size():
		char_stats.set_stat(stats[id], old_stats.get_stat(stats[id]))
	char_stats.set_stat(Character_stats.stats.health, old_stats.get_stat(Character_stats.stats.health))

func focus():
	%Health_slider.grab_focus()

func _on_slider_focus_exited(source: Control) -> void:
	_on_slider_drag_ended(true, source)




#

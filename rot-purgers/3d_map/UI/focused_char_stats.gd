extends MarginContainer

class_name Focused_char_stats

@onready var st_to_lb : Dictionary[Character_stats.stats, Control] = {
	Character_stats.stats.strength : %Strength,
	Character_stats.stats.defence : %Defence,
	Character_stats.stats.accuracy : %Accuracy,
	Character_stats.stats.speed : %Speed,
	Character_stats.stats.jump_height : %Jump_height,
	Character_stats.stats.move_speed : %Move_speed
}

func _ready() -> void:
	set_process(false)
	update_labels()

var temp_stats : Character_stats
func update_stats(ch : Character_stats):
	temp_stats = ch
	%Char_name.text = tr(ch.name)
	%Class.text = ch.char_class
	%Age.text = str(ch.age)
	%Move_speed.text = tr("STAT_MV") + " : " + str(ch.move_speed)
	%Jump_height.text = tr("STAT_JMP") + " : " + str(ch.jump_height)
	%Health.text = str(int(ch.health)) + " / " + str(int(ch.max_health))
	%Magic.text = str(int(ch.magic)) + " / " + str(int(ch.max_magic))
	%Strength.text = tr("STAT_STR") + " : " + str(ch.strength)
	%Defence.text = tr("STAT_DEF") + " : " + str(ch.defence)
	%Mag_str.text = tr("STAT_MG_STR") + " : " + str(ch.magic_strength)
	%Accuracy.text = tr("STAT_ACC") + " : " + str(ch.accuracy)
	%Speed.text = tr("STAT_SPD") + " : " + str(ch.speed)
	if ch.sprite != null:
		%Sprite.texture = ch.sprite
	
	if ch.penalties.has(Character_stats.stats.max_health) and ch.penalties[Character_stats.stats.max_health] != 0:
		var line : String = "[color=#508800]-" + str(ch.penalties[Character_stats.stats.max_health]) + "[/color]"
		%Health.text += line
	
	for stat in st_to_lb.keys():
		if !ch.boosts.has(stat):
			continue
		if ch.boosts[stat] != 0:
			st_to_lb[stat].text += "+" + str(ch.boosts[stat])
	
	for stat in st_to_lb.keys():
		if !ch.penalties.has(stat):
			continue
		if ch.penalties[stat] != 0:
			var text : String = "[color=#508800] - " + str(ch.penalties[stat]) + "[/color]"
			st_to_lb[stat].text += text
	
	if ch.magic_strength == 999:
		set_process(true)
	else:
		set_process(false)

@warning_ignore("unused_parameter")
func _process(delta: float) -> void:
	%Mag_str.text = tr("STAT_MG_STR") + " : " + str(randi_range(-999, 999))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		update_labels()
		if temp_stats != null:
			update_stats(temp_stats)

func update_labels():
	%Health_lb.text = tr("STAT_HP") + " :"
	%Magic_lb.text = tr("STAT_MG") + " :"
	%Class_lb.text = tr("STAT_CLASS") + " :"
	%Age_lb.text = tr("STAT_AGE") + " :"



#

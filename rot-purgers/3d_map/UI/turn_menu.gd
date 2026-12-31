extends MarginContainer

class_name Turn_menu

@onready var button_to_signal : Dictionary[BaseButton, Signal] = {
	%Execute : execute, 
	%End_turn : end_turn, 
	%Settings : settings, 
	%Exit : exit
}

signal execute
signal end_turn
signal settings
signal exit

func _ready() -> void:
	if ObjectLink.main.debug:
		%Skip.show()
		%Skip2.show()

func _on_turn_button_pressed(source: BaseButton) -> void:
	button_to_signal[source].emit()

@onready var bt_array : Array[BaseButton] = [
	%Execute, %End_turn, %Settings, %Save, %Exit
]

func focus(id := 0):
	bt_array[id].grab_focus()
	if BattleHandler.order_array.is_empty():
		%Execute.disabled = true
	else:
		%Execute.disabled = false


func _on_save_pressed() -> void:
	ObjectLink.save_menu.show()
	ObjectLink.save_menu.show_new_save()
	ObjectLink.save_menu.focus()


func _on_skip_pressed() -> void:
	BattleHandler.end_battle()


func _on_skip_2_pressed() -> void:
	BattleHandler.game_over()


func _on_settings_pressed() -> void:
	hide()
	ObjectLink.main.main_menu.settings.show()
	ObjectLink.main.main_menu.settings.grab()






#

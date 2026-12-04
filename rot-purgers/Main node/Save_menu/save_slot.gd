extends MarginContainer

class_name Save_slot

var save_name : String

signal delete
signal load
signal overwrite
signal focused

func load_data(save : Game_save):
	save_name = save.save_name
	%Screenshot.texture = save.screenshot
	%Save_name.text = save.save_name
	%load_bt.pressed.connect(load.emit.bind(save.save_name))
	%delete_bt.pressed.connect(delete.emit.bind(save.save_name))
	%Overwrite_bt.pressed.connect(overwrite.emit.bind(save.save_name))
	%Load_bt_big.pressed.connect(load.emit.bind(save.save_name))

func disable_overwrite():
	%Overwrite_bt.disabled = true

func enable_overwrite():
	%Overwrite_bt.disabled = false

func focus():
	%Load_bt_big.grab_focus()

func _on_load_bt_big_focus_entered() -> void:
	focused.emit()

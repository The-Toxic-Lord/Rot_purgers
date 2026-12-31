@tool extends MeshInstance3D

@export_tool_button("test") var bt = get_size


func get_size():
	var mesh = self.mesh
	var aabb := mesh.get_aabb()
	print(aabb)
	#var material : ShaderMaterial = material_override
	#material.set_shader_parameter("origin_position", aabb.position)
	#material.set_shader_parameter("model_size", aabb.size)












#

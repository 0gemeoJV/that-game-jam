extends Camera2D

func _ready() -> void:
	var player := get_tree().get_first_node_in_group("Player") as CharacterBody2D
	if player == null:
		push_error("Não foi encontrado um player no grupo Player.")
		return

	player.follow_camera(self)

extends RigidBody2D

@export var value: int = 1
@export var pop_force_x: float = 90.0
@export var pop_force_y: float = -180.0

func _ready() -> void:
	apply_pop_impulse()
	pass
	
func apply_pop_impulse() -> void:
	var dir_x := randf_range(-1.0, 1.0)
	var impulse := Vector2(dir_x * pop_force_x, pop_force_y)
	apply_central_impulse(impulse)

func _on_pick_up_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("Player"):
		print("Pegou porca")
	pass # Replace with function body.

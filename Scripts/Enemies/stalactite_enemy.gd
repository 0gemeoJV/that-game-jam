extends CharacterBody2D

# Variáveis para cuidar da gravidade
@export_range(0.01, 5.0, 0.01) var FALL_TIME: float = 0.4
@export_range(1.0, 2000.0, 1.0) var HEIGHT: float = 250.0

# Cálculo automático da gravidade com base na altura e tempo
@onready var fall_gravity: float = (2.0 * HEIGHT) / (FALL_TIME * FALL_TIME)

var fall: bool =  false

func _physics_process(delta: float) -> void:
	velocity.x = 0
	if fall == true:
		# Aplica a gravidade no eixo Y
		velocity.y += fall_gravity * delta
	else:
		velocity.y = 0
	move_and_slide()
	

func _on_detect_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("Player") or body.is_in_group("Ball"):
		fall = true
	pass # Replace with function body.

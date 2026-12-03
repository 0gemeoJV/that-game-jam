extends CharacterBody2D
class_name Boxes

const PUSH_SPEED = 300

# Variáveis para cuidar da gravidade
@export_range(0.01, 5.0, 0.01) var FALL_TIME: float = 0.4
@export_range(1.0, 2000.0, 1.0) var HEIGHT: float = 250.0

# Cálculo automático da gravidade com base na altura e tempo
@onready var fall_gravity: float = (2.0 * HEIGHT) / (FALL_TIME * FALL_TIME)

func _physics_process(delta: float) -> void:
	# Aplica a gravidade no eixo Y
	velocity.y += fall_gravity * delta 
	# Executa a lógica de empurrão a cada quadro
	# ESSENCIAL: Aplica os movimentos e calcula as colisões
	move_and_slide()

	# Reseta a velocidade horizontal para a caixa parar quando não estiver sendo empurrada
	velocity.x = 0 

func handle_push(direction: Vector2):
	velocity.x = direction.x * PUSH_SPEED

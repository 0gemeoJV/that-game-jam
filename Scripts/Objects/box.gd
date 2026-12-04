extends CharacterBody2D
class_name Boxes

const PUSH_SPEED = 300
const  box_pieces = preload("res://Scenes/Objects/box_pieces.tscn")

var impulse = 200

@export var pieces: PackedStringArray
# Variáveis para cuidar da gravidade
@export_range(0.01, 5.0, 0.01) var FALL_TIME: float = 0.4
@export_range(1.0, 2000.0, 1.0) var HEIGHT: float = 250.0

# Cálculo automático da gravidade com base na altura e tempo
@onready var fall_gravity: float = (2.0 * HEIGHT) / (FALL_TIME * FALL_TIME)
@onready var anim: AnimationPlayer = $AnimationPlayer

# Nova variável: Altura mínima de queda (em pixels) para a caixa quebrar
@export var min_break_height: float = 150.0

var was_on_floor: bool = true
var highest_y_position: float = 0.0

func _ready() -> void:
	anim.play("box_idle")
	pass

func _physics_process(delta: float) -> void:
	# Aplica a gravidade no eixo Y
	velocity.y += fall_gravity * delta 
	
	# Executa a lógica de empurrão a cada quadro
	# ESSENCIAL: Aplica os movimentos e calcula as colisões
	detecting_fall()
	move_and_slide()

	# Reseta a velocidade horizontal para a caixa parar quando não estiver sendo empurrada
	velocity.x = 0 

func handle_push(direction: Vector2):
	velocity.x = direction.x * PUSH_SPEED

func detecting_fall():
	var on_floor = is_on_floor()
	if on_floor: 
		# Se a caixa acabou de aterrissar neste frame
		if not was_on_floor:
			# Calcula a distância da queda (no Godot, Y cresce para baixo)
			var fall_distance = global_position.y - highest_y_position
			if fall_distance >= min_break_height:
				break_sprite()
				# Aqui você poderá colocar efeitos ou destruir a caixa depois (ex: queue_free())
		# Enquanto estiver no chão, atualiza a referência de altura
		highest_y_position = global_position.y
	else:
		# Enquanto estiver no ar, rastreia o ponto mais alto (menor valor de Y)
		if global_position.y < highest_y_position:
			highest_y_position = global_position.y
	#atualiza a variável was_on_floor para o próximo frame
	was_on_floor = on_floor
	pass
	
func break_sprite():
	for piece in pieces.size():
		var piece_instance = box_pieces.instantiate()
		get_parent().add_child(piece_instance)
		piece_instance.get_node("texture").texture = load(pieces[piece])
		piece_instance.global_position = global_position
		piece_instance.apply_impulse(Vector2(randi_range(-impulse,impulse),randi_range(-impulse,impulse * 2)))
	queue_free()

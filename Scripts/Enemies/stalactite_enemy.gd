extends CharacterBody2D

# Variáveis para cuidar da gravidade
@export_range(0.01, 5.0, 0.01) var FALL_TIME: float = 0.4
@export_range(1.0, 2000.0, 1.0) var HEIGHT: float = 250.0

# Cálculo automático da gravidade com base na altura e tempo
@onready var fall_gravity: float = (2.0 * HEIGHT) / (FALL_TIME * FALL_TIME)

#variável do tipo dictionary para pegar os rayCasts
#Dictionary: Uma estrutura de dados embutida que contém pares chave-valor.
@onready var rays: Dictionary = {
	"up": $LookUp,
	"right": $LookRight,
	"left": $LookLeft,
}

@onready var animation_tree: AnimationTree = $AnimationTree
@onready var state_machine = animation_tree.get("parameters/playback")

var fall: bool =  false

func _physics_process(delta: float) -> void:
	var on_floor := is_on_floor()
	velocity.x = 0
	if fall == true:
		if not on_floor:
			state_machine.travel("fall")
		# Aplica a gravidade no eixo Y
		else:
			velocity.y = 0
			look_direction()
		velocity.y += fall_gravity * delta
	else:
		velocity.y = 0
	move_and_slide()

func _on_detect_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("Player") or body.is_in_group("Ball"):
		fall = true
		
	
	

func look_direction():
	#variável que recebe o nome da direção
	var detected_dir = ""
	
	#percorre o dicionário de raycasts para verificar colisões
	for  dir_name in rays.keys():
		#variavel que recebe o raycast da direção atual
		var ray: RayCast2D = rays[dir_name]
		if ray.is_colliding() :
			#variável que recebe o collider do raycast
			var collider := ray.get_collider()
			if collider != null and collider.is_in_group("Player"):
				detected_dir = dir_name
				break # Pega a primeira direção encontrada e sai do loop
		
	look_animations(detected_dir)

func look_animations(dir: String):
	match dir:
		"up":
			state_machine.travel("look_up")
		"left":
			state_machine.travel("look_left")
		"right":
			state_machine.travel("look_right")
		"":
			state_machine.travel("idle")
			
	pass


func _on_detect_area_body_exited(body: Node2D) -> void:
	if body.is_in_group("Player") or body.is_in_group("Ball"):
		state_machine.travel("idle")
	pass # Replace with function body.

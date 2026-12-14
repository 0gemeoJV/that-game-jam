extends CharacterBody2D


#variáveis para cuidar do dash
enum DashState { NORMAL, ANTICIPATION, DASHING, RECOVERY }
var current_dash_state: DashState = DashState.NORMAL
@export var dash_speed: float = 700.0
@export var recovery_deceleration: float = 1600.0 # Ajuste esse valor para controlar o peso da freada
var dash_direction: float = 1.0
#--------------------------------#
const ACCELERATION = 300.0#Cuida da aceleração do personagem

#var is_walking = true#variável para verificar se o inimigo está andando

# A lista que armazena quem está na área de visão
var targets_in_vision: Array[Node2D] = []


var current_target: Node2D = null

@onready var dash_area: Area2D = $AreaDash
@onready var animation_tree = $AnimationTree
@onready var animated_sprite = $AnimatedSprite2D
@onready var state_machine = animation_tree.get("parameters/playback")

# Variáveis para cuidar da gravidade
@export_range(0.01, 5.0, 0.01) var FALL_TIME: float = 0.4
@export_range(1.0, 2000.0, 1.0) var HEIGHT: float = 250.0

# Cálculo automático da gravidade com base na altura e tempo
@onready var fall_gravity: float = (2.0 * HEIGHT) / (FALL_TIME * FALL_TIME)

#variáveis para lidar com o walking do enemy_dash
@export var walk_speed: float = 150.0  # Velocidade de caminhada normal
var walk_timer: float = 0.0           # Cronômetro para contar os 2 segundos
var walk_direction: float = 1.0       # 1 para direita, -1 para esquerda

#variáveis para controlar e decidir o foco do enemy_dash
var focus_target: Node2D = null

#pega a colisao do enemy_dash
@onready var body_collision: CollisionShape2D = $CollisionShape2D

func _physics_process(delta: float) -> void:
	velocity.y += fall_gravity * delta
	aplicar_movimento(delta)
	move_and_slide()
	pass

func checking() -> Node2D:
	var player_target: Node2D = null
	
	for body in dash_area.get_overlapping_bodies():
		# Ignora corpos que já foram deletados (como a bola que deu queue_free)
		if not is_instance_valid(body):
			continue
			
		# Prioridade máxima para a Bola
		if body.is_in_group("Ball"):
			return body 
		# Guarda o Player caso não haja bola, mas continua procurando caso a bola apareça
		elif body.is_in_group("Player"):
			player_target = body
			
	return player_target

func aplicar_movimento(delta: float) -> void:
	match current_dash_state:
		DashState.NORMAL:
			# Usa a movimentação da função walking
			walking(delta)
			#print('move pra lá e pra cá')
			
		DashState.ANTICIPATION:# Aqui ele fica parado preparando o dash

			velocity.x = move_toward(velocity.x, 0, ACCELERATION * delta)
			if not is_on_floor():
				velocity += get_gravity() * delta
			#move_and_slide()
			
			var target_inside = checking() #variável para checar se há alguém dentro
			if target_inside != null:
				dash_direction = sign(target_inside.global_position.x - global_position.x)
				synchronize_direction(dash_direction)
		DashState.DASHING:
			# Move em alta velocidade na direção travada, ignorando novos inputs ou flips
			velocity.x = dash_direction * dash_speed
			if is_on_wall():
				dash_recover()
				# Interrompe o dash se bater na parede
				#print('Interrompe o dash e toca animação de recuperação')
			if not is_on_floor():
				velocity += get_gravity() * delta
			#move_and_slide()
			
		DashState.RECOVERY:
			velocity.x = move_toward(velocity.x, 0, recovery_deceleration * delta)



func synchronize_direction(direction: float) -> void:
	if direction == 0:
		return

	var look_left := direction < 0
	animated_sprite.flip_h = look_left
	
	#deslocamento
	var displacement_x := absf(body_collision.position.x)
	
	if look_left:
		body_collision.position.x = -displacement_x
	else:
		body_collision.position.x = displacement_x

func walking(delta:float):
# Acumula o tempo delta
	
	walk_timer += delta
			
	# A cada 2 segundos, inverte a direção
	if walk_timer >= 2.0:
		walk_timer = 0.0
		walk_direction *= -1.0
			
	# Aplica a velocidade horizontal
	velocity.x = walk_direction * walk_speed
	
	if walk_direction != 0:
		animated_sprite.flip_h = walk_direction < 0
	state_machine.travel("walking_blue")
			
	# Opcional: Se bater numa parede, inverte imediatamente para não ficar travado
	if is_on_wall():
		if get_wall_normal().x != walk_direction:
			walk_direction *= -1.0
			walk_timer = 0.0
	synchronize_direction(walk_direction)

func _on_area_dash_body_entered(body: Node2D) -> void:
	if current_dash_state == DashState.NORMAL and (body.is_in_group("Player") or body.is_in_group("Ball")):
		dash_anticipation(body)
		#print('animação de aviso de dash')
		#print('E então Dash')
	pass # Replace with function body.

func dash_anticipation(target: Node2D):
	current_dash_state = DashState.ANTICIPATION
#	is_walking = false # Pausa a caminhada normal durante o dash
	dash_direction = sign(target.global_position.x - global_position.x)
	
	if dash_direction != 0:
		animated_sprite.flip_h = dash_direction < 0
	
	state_machine.travel("charging")
	# Toca animação de antecipação 
	#state_machine.travel("dash_anticipation") # Substitua pelo nome real da sua animação
	
	await get_tree().create_timer(1).timeout
	
	if current_dash_state == DashState.ANTICIPATION:
		dash()
		#print('Oi')

func dash():
	if dash_direction != 0:
		animated_sprite.flip_h = dash_direction < 0
	state_machine.travel("dash")
	current_dash_state = DashState.DASHING
	# Toca animação de movimento rápido
	#state_machine.travel("dashing") # Substitua pelo nome real
	
	# Timer de 1 segundo para durar o dash
	await get_tree().create_timer(1).timeout
	
	if current_dash_state ==  DashState.DASHING:
		dash_recover()

func dash_recover():
	current_dash_state = DashState.RECOVERY
	# Toca animação de pós-dash 
	state_machine.travel("braking")
	
	# Timer da recuperação
	await get_tree().create_timer(0.5).timeout
	# Retorna ao estado normal e limpa o estado
	if current_dash_state == DashState.RECOVERY:
		
		# --- NOVO: Checagem se ainda há player ou bola na área de dash ---
		var target_inside: Node2D = checking()
		
		if target_inside != null:
			# Se ainda tem alguém na área, engata direto em um novo dash!
			#print("Alvo ainda na área de dash! Repetindo investida...")
			dash_anticipation(target_inside)
		else:
			current_dash_state = DashState.NORMAL
#			is_walking = true
			escolher_proximo_alvo() # Reavalia se o player ou bola ainda estão na visão

func escolher_proximo_alvo():
	var nova_bola: Node2D = null
	var novo_player: Node2D = null
	#state_machine.travel("walk_red")
	for target in targets_in_vision:
		if target.is_in_group("Ball"):
			nova_bola = target
			#state_machine.travel("walk_yellow")
			break # Bola tem prioridade máxima
		elif target.is_in_group("Player"):
			#play_sound(audiodetected)
			#state_machine.travel("walk_red")
			novo_player = target
			
	if nova_bola != null:
		current_target = nova_bola
		#print("Novo alvo definido (Bola): ", current_target)
	elif novo_player != null:
		current_target = novo_player	
		#print("Novo alvo definido (Player): ", current_target)
	else:
		current_target = null
		#state_machine.travel("idle")
		#print("Nenhum alvo restante na área. Voltando ao estado inicial.")

#função que avisa quando que ele pode dar dano na caixa ou em outro alvo.
func damage() -> bool:
	return current_dash_state == DashState.DASHING

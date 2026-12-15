#class_name Pursuer
extends CharacterBody2D

var SPEED = 250.0
const ACCELERATION = 600.0

var is_chasing: bool = false
var is_exploding = false
var current_target: Node2D = null
var player_ref: Node2D = null
var initial_global_position: Vector2

# A lista que armazena quem está na área de visão
var targets_in_vision: Array[Node2D] = []

@onready var vision_area: Area2D = $VisionArea
@onready var animation_tree: AnimationTree = $AnimationTree
@onready var state_machine = animation_tree.get("parameters/playback")

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D 
@onready var audiodetected: AudioStreamPlayer2D= $Audio/PlayerDetected

func _ready() -> void:
	add_to_group("enemies")
	initial_global_position = global_position

func _physics_process(delta: float) -> void:
	if is_exploding == false:
		damage_enemy_check()
		if GameManager.is_player_dead:
			return
	
		# Limpa da lista objetos que foram destruídos
		targets_in_vision = targets_in_vision.filter(func(t): return is_instance_valid(t))
	
		# VERIFICAÇÃO DE VALIDADE DO ALVO ATUAL:
		if current_target != null:
			if not is_instance_valid(current_target):
				#print("--- A BOLA FOI DESTRUÍDA! ---")
				# Remove o alvo inválido da lista se ainda estiver lá
				targets_in_vision.erase(current_target)
				# Escolhe o próximo da lista que sobrou
				escolher_proximo_alvo()
		aplicar_movimento(delta)

func reset_to_initial_state() -> void:
	global_position = initial_global_position
	velocity = Vector2.ZERO
	is_chasing = false
	is_exploding = false
	current_target = null
	player_ref = null
	targets_in_vision.clear()
	animated_sprite.flip_h = false
	state_machine.travel("idle")

func refresh_targets_after_respawn() -> void:
	for body in vision_area.get_overlapping_bodies():
		_on_vision_area_body_entered(body)

# Criamos esta função virtual no base para o inimigo terrestre usar
func aplicar_movimento(delta: float) -> void:
	# Adiciona gravidade se não estiver no chão	
	if is_exploding == false:
		if not is_on_floor():
			velocity += get_gravity() * delta
		var target_velocity_x = 0.0
	
		if is_chasing and current_target != null:
			var direction = sign(current_target.global_position.x - global_position.x)
			target_velocity_x = direction * SPEED
		
			if direction != 0:
				animated_sprite.flip_h = direction < 0
	#Derrapagem
		velocity.x = move_toward(velocity.x, target_velocity_x, ACCELERATION * delta)
		move_and_slide()

func play_sound(stream_player: AudioStreamPlayer2D) -> void:
	# Aplica uma leve variação aleatória de pitch antes de tocar
	stream_player.pitch_scale = randf_range(0.9, 1.1)
	stream_player.play()

# Função auxiliar para olhar a lista e definir quem perseguir (Prioridade: Bola > Player)
func escolher_proximo_alvo() -> void:
	var nova_bola: Node2D = null
	var novo_player: Node2D = null
	#state_machine.travel("walk_red")
	for target in targets_in_vision:
		if target.is_in_group("Ball"):
			nova_bola = target
			state_machine.travel("walk_yellow")
			break # Bola tem prioridade máxima
		elif target.is_in_group("Player"):
			play_sound(audiodetected)
			state_machine.travel("walk_red")
			novo_player = target
			
	if nova_bola != null:
		
		current_target = nova_bola
		is_chasing = true
		
		
		#print("Novo alvo definido (Bola): ", current_target)
	elif novo_player != null:
		current_target = novo_player
		is_chasing = true
		#print("Novo alvo definido (Player): ", current_target)
	else:
		current_target = null
		is_chasing = false
		state_machine.travel("idle")
		#print("Nenhum alvo restante na área. Voltando ao estado inicial.")

# Conecte o sinal "body_entered" da VisionArea aqui
func _on_vision_area_body_entered(body: Node2D) -> void:
	if GameManager.is_player_dead or is_exploding:
		return

	if (body.is_in_group("Player") or body.has_method("inside_water")) and not body in targets_in_vision:
		targets_in_vision.append(body)
		#print("-> ENTROU NA ÁREA: ", body, " | Lista atual: ", targets_in_vision)
		if body.is_in_group("Player"):
			#state_machine.travel("walk_red")
			player_ref = body
			if current_target == null:
				play_sound(audiodetected)
				state_machine.travel("walk_red")
				current_target = body
				is_chasing = true
				#print("Foco inicial no Player.")
		elif body.has_method("inside_water"):
			state_machine.travel("walk_yellow")
			#print("Bolaaa detectada!! Roubando o foco.")
			current_target = body
			is_chasing = true

# Conecte o sinal "body_exited" da VisionArea aqui
func _on_vision_area_body_exited(body: Node2D) -> void:
	if is_exploding:
		return
	if body in targets_in_vision:
		targets_in_vision.erase(body)
		#print("<- SAIU DA ÁREA: ", body, " | Lista atual: ", targets_in_vision)
		
		# Se o alvo que saiu era exatamente quem o inimigo estava perseguindo...
		if body == current_target:
			#print("O alvo atual saiu da área! Escolhendo quem sobrou...")
			escolher_proximo_alvo()

#função para checar se o inimigo deu dano
func damage_enemy_check():
	for body in $AreaDamage.get_overlapping_bodies():
		if body.is_in_group("enemies") and body.has_method("damage"):
			if body.damage():
				is_exploding = true
				$CollisionShape2D.disabled = true
				state_machine.travel("explosion")
				return

func delete():
	queue_free()
	 
	

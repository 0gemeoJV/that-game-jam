extends CharacterBody2D

const SPEED = 450.0
@export_range(0.01, 5.0, 0.01) var JUMP_PEAK_TIME: float = 0.5
@export_range(0.01, 5.0, 0.01) var JUMP_FALL_TIME: float = 0.4
@export_range(1.0, 2000.0, 1.0) var JUMP_HEIGHT: float = 250.0
@export_range(0.01, 5.0, 0.01) var BOUNCE_PEAK_TIME: float = 1.0
@export_range(0.01, 5.0, 0.01) var BOUNCE_FALL_TIME: float = 0.8
@export_range(1.0, 2000.0, 1.0) var BOUNCE_HEIGHT: float = 510.0
const DEFAULT_JUMP_VELOCITY = -700.0
const WATER_JUMP_VELOCITY = -800.0
const OUT_WATER_JUMP_VELOCITY = -600.0
const BULLET_SCENE = preload("res://prefabs/bullets.tscn")
const DEATH_JUMP_FORCE = -400.0 
const ENVIRONMENT_COLLISION_MASK = 1
const WALL_CONTACT_TOLERANCE = 2.0
const BULLET_WALL_CLEARANCE = 2.0
const INVINCIBILITY_DURATION = 1.0

@onready var animation_tree: AnimationTree = $AnimationTree
@onready var state_machine = animation_tree.get("parameters/playback")
@onready var animation_player: AnimationPlayer = $AnimationPlayer

@onready var remote_transform := $remote as RemoteTransform2D

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D 
@onready var marker: Marker2D = $Marker2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D # Ajuste o caminho caso o nó tenha outro nome
@onready var hurtbox: CollisionShape2D = $hurtbox/HurtCollision

@onready var knockback_vector:= Vector2.ZERO

@onready var audioJump: AudioStreamPlayer2D = $Audio/AudioJump
@onready var audioRecover: AudioStreamPlayer2D = $Audio/RecoverLife
@onready var audioBall: AudioStreamPlayer2D = $Audio/AudioBall
@onready var audioDie: AudioStreamPlayer2D = $Audio/AudioDie
@onready var spawn_marker: Marker2D = $SpawnPlayer

var collision_position_x: float
var marker_position_x: float
var hurtbox_position_x: float
var bullet_forward_extent_right: float
var bullet_forward_extent_left: float
var current_bullet: Node2D = null
var direction: int = 1
var jump_launch_multiplier: float = 1.0
var jump_profile_active: bool = false
var bounce_profile_active: bool = false
#variável para verificar se o player está invencivel
var is_invencible = false
var player_life = 3
var is_dead = false
var is_completing = false
var camera_path: NodePath

# Variáveis para controlar o tempo dos tiros
var shoot_timer: float = 0.0
const SHOOT_DURATION: float = 0.2 # Ajuste conforme a duração da sua animação


signal player_damage(player_life:int)
signal _recharging
signal life_charging(player_life: int)

#variável para verificar se a area detectou alguma caixa
var detected_box: bool = false

func _ready():
	marker_position_x = marker.position.x
	collision_position_x = collision_shape.position.x
	hurtbox_position_x = hurtbox.position.x
	GameManager.set_spawn_position(spawn_marker.global_position)
	_cache_bullet_collision_extents()

func _cache_bullet_collision_extents() -> void:
	var bullet_template := BULLET_SCENE.instantiate() as Node2D
	if bullet_template == null:
		push_error("The bullet scene root must be a Node2D.")
		return

	var bullet_collision_shape := bullet_template.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if bullet_collision_shape == null or bullet_collision_shape.shape == null:
		push_error("The bullet scene must have a CollisionShape2D with a shape.")
		bullet_template.free()
		return

	var bounds := bullet_collision_shape.shape.get_rect()
	var half_width := bounds.size.x * absf(bullet_collision_shape.scale.x) * 0.5
	bullet_forward_extent_right = bullet_collision_shape.position.x + half_width
	bullet_forward_extent_left = -bullet_collision_shape.position.x + half_width
	bullet_template.free()

func _update_marker_for_wall() -> void:
	# Define a posição base local do marcador com base na direção do player
	marker.position.x = marker_position_x * direction

	# Calcula o espaço necessário para a bala (tamanho da bala + folga)
	var bullet_forward_extent: float = bullet_forward_extent_right if direction > 0 else bullet_forward_extent_left
	var required_clearance: float = bullet_forward_extent + BULLET_WALL_CLEARANCE

	# Configura o raio de busca na direção em que o player está olhando
	var ray_length := absf(marker_position_x) + required_clearance + 10.0
	var ray_start := global_position
	var ray_end := ray_start + Vector2(direction * ray_length, 0.0)
	
	var query := PhysicsRayQueryParameters2D.create(ray_start, ray_end, ENVIRONMENT_COLLISION_MASK)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	
	# Se não houver parede no caminho, mantém o marcador na posição normal
	if hit.is_empty():
		return

	var hit_position: Vector2 = hit["position"]
	var shape_bounds := collision_shape.shape.get_rect()
	var player_half_width: float = shape_bounds.size.x * absf(collision_shape.global_scale.x) * 0.5
	var player_front_edge_x: float = collision_shape.global_position.x + direction * player_half_width
	
	# Distância atual entre a frente do player e a parede
	var distance_to_wall: float = direction * (hit_position.x - player_front_edge_x)

	# Se a parede estiver mais próxima do que o espaço que a bala precisa,
	# reposicionamos o marcador para antes da parede, evitando que a bala nasça dentro dela.
	if absf(distance_to_wall) < required_clearance:
		var safe_marker_x: float = hit_position.x - direction * required_clearance
		marker.global_position = Vector2(safe_marker_x, marker.global_position.y)

# Função chamada diretamente PELA ANIMAÇÃO no frame correto do tiro
func spawn_bullet():
	if current_bullet != null and is_instance_valid(current_bullet):
		current_bullet.queue_free()
	var bullet_instance = BULLET_SCENE.instantiate() as Node2D
	bullet_instance.direction = direction
	_update_marker_for_wall()
	bullet_instance.global_position = marker.global_position
	get_parent().add_child(bullet_instance)
	current_bullet = bullet_instance
	emit_signal("_recharging")

func bounce():
	jump_profile_active = false
	bounce_profile_active = true
	velocity.y = _calculate_jump_velocity(BOUNCE_HEIGHT, BOUNCE_PEAK_TIME)
	play_sound(audioBall)

func inside_water(surface_y: float):
	#print("Dentro da água")
	jump_launch_multiplier = absf(WATER_JUMP_VELOCITY / DEFAULT_JUMP_VELOCITY)
	
func play_sound(stream_player: AudioStreamPlayer2D) -> void:
	# Aplica uma leve variação aleatória de pitch antes de tocar
	stream_player.pitch_scale = randf_range(0.9, 1.1)
	stream_player.play()

func out_water():
	jump_launch_multiplier = 1.0

func _calculate_jump_velocity(height: float, peak_time: float) -> float:
	return -2.0 * height / peak_time

func _calculate_jump_gravity(height: float, peak_time: float, fall_time: float) -> float:
	if velocity.y < 0.0:
		return 2.0 * height / (peak_time * peak_time)
	return 2.0 * height / (fall_time * fall_time)

func _update_jump(delta: float) -> void:
	var on_floor := is_on_floor()
	if bounce_profile_active:
		if on_floor and velocity.y >= 0.0:
			bounce_profile_active = false
		else:
			velocity.y += _calculate_jump_gravity(BOUNCE_HEIGHT, BOUNCE_PEAK_TIME, BOUNCE_FALL_TIME) * delta
	elif jump_profile_active:
		if on_floor and velocity.y >= 0.0:
			jump_profile_active = false
		else:
			velocity.y += _calculate_jump_gravity(JUMP_HEIGHT, JUMP_PEAK_TIME, JUMP_FALL_TIME) * delta
	elif not on_floor:
		velocity.y += _calculate_jump_gravity(BOUNCE_HEIGHT, BOUNCE_PEAK_TIME, BOUNCE_FALL_TIME) * delta

	if Input.is_action_just_pressed("ui_accept") and on_floor:
		bounce_profile_active = false
		jump_profile_active = true
		velocity.y = _calculate_jump_velocity(JUMP_HEIGHT, JUMP_PEAK_TIME) * jump_launch_multiplier
		play_sound(audioJump)

	# Soltar o botão durante a subida reduz a altura do pulo.
	if jump_profile_active and Input.is_action_just_released("ui_accept") and velocity.y < 0:
		velocity.y *= 0.5
	
func _physics_process(delta: float) -> void:
	if is_completing:
		return

	if is_dead:
		velocity += get_gravity() * delta
		move_and_slide()
		# Respawns after the death animation has carried the player off-screen.
		if global_position.y > 1000:
			GameManager.respawn_player(self)
		return
	
	_update_jump(delta)
	
	# 3. Movimentação horizontal
	var input_axis := Input.get_axis("ui_left", "ui_right")
	if input_axis != 0:
		direction = int(sign(input_axis))
		velocity.x = input_axis * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
	
	synchronize_direction(direction)
	
	# 4. Controle da AnimationTree
	if state_machine != null:
		var current_node = state_machine.get_current_node()

		# Se estiver em qualquer animação de tiro, decrementamos o temporizador
		if current_node in ["shoot", "run_shoot", "jump_shoot", "fall_shoot"]:
			shoot_timer -= delta
			if shoot_timer <= 0:
				# Quando o tempo do tiro acaba, voltamos para o estado físico correto
				if not is_on_floor():
					if velocity.y < 0:
						state_machine.travel("jump")
					else:
						state_machine.travel("fall")
				elif input_axis != 0:
					state_machine.travel("run")
				else:
					state_machine.travel("idle")
		
		# Verificação de Ar vs Chão
		if not is_on_floor():
			# Se já estiver rodando um tiro no ar, deixamos tocar até o fim
			if current_node == "jump_shoot" or current_node == "fall_shoot":
				pass 
			# Se apertar para atirar no ar: decide entre subida (jump_shoot) e queda (fall_shoot)
			elif Input.is_action_just_pressed("Shoot"):
				shoot_timer = SHOOT_DURATION
				if velocity.y < 0:
					state_machine.travel("jump_shoot")
				else:
					state_machine.travel("fall_shoot")
			# Movimentação normal no ar
			elif velocity.y < 0:
				state_machine.travel("jump")
			else:
				state_machine.travel("fall")
		else:
			# Se estiver no chão, gerencia os tiros de chão e movimentação normal
			if current_node in ["shoot", "run_shoot"]:
				pass 
			elif Input.is_action_just_pressed("Shoot") and input_axis == 0:
				shoot_timer = SHOOT_DURATION
				state_machine.travel("shoot")
			elif Input.is_action_just_pressed("Shoot") and input_axis != 0:
				shoot_timer = SHOOT_DURATION
				state_machine.travel("run_shoot")
			elif input_axis != 0:
				state_machine.travel("run")
			else:
				state_machine.travel("idle")

	if knockback_vector != Vector2.ZERO:
		velocity = knockback_vector
	move_and_slide()
	push_box()
	_update_marker_for_wall()
	

 # Replace with function body.

func _on_hurtbox_body_entered(body: Node2D) -> void:
	#se as variáves forem true apenas da o return e ignora
	if is_completing or is_invencible:
		return

	if body.is_in_group("Spikes"):
		player_life = 0
		emit_signal('player_damage',player_life)
		die()
	if body.is_in_group("enemies"):
		player_life -= 1
		emit_signal('player_damage',player_life)
		if player_life  < 1:
			die()
			print('Morreu')
		else:
			# Descobre a direção com base na posição do inimigo em relação ao player
			var direction_x = sign(global_position.x - body.global_position.x)
			if direction_x == 0:
				direction_x = 1 # Evita que seja zero caso estejam na mesma posição exata
			# Aplica o knockback para o lado oposto ao inimigo (multiplicando a força pela direção)
			take_damage(Vector2(2000 * direction_x, -200))
			#print('Tomei dano')
	if body.is_in_group("Push_boxes"):
		print('boxes')
		detected_box = true

func _set_enemy_intangibility(intangible: bool) -> void:
	# Mantém a layer do player ativa para que as áreas de visão continuem detectando-o.
	if hurtbox:
		hurtbox.set_deferred("disabled", intangible)
	
	# A exceção afeta apenas a colisão física deste player com cada inimigo.
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var enemy_body := enemy as PhysicsBody2D
		if enemy_body == null:
			continue
		if intangible:
			add_collision_exception_with(enemy_body)
		else:
			remove_collision_exception_with(enemy_body)

#função para tomar dano
func take_damage(knockback_force:= Vector2.ZERO, duration:= 0.25):
	if is_invencible:
		return
	
	#tomou dano fica invencível
	is_invencible = true
	
	_set_enemy_intangibility(true) # Fica invencível e passa direto pelos inimigos
	
	if knockback_force != Vector2.ZERO:
		jump_profile_active = false
		bounce_profile_active = false
		knockback_vector = knockback_force
		var knockback_tween := get_tree().create_tween()
		knockback_tween.tween_property(self, "knockback_vector", Vector2.ZERO, duration)

	var red_duration := minf(duration, INVINCIBILITY_DURATION)
	var remaining_time := INVINCIBILITY_DURATION - red_duration
	var blink_count := 5
	var blink_interval := remaining_time / blink_count
	var feedback_tween := get_tree().create_tween()
	feedback_tween.tween_property(animated_sprite, "modulate", Color(1, 0, 0, 1), red_duration)

	for i in range(blink_count):
		feedback_tween.tween_property(animated_sprite, "modulate", Color(5, 5, 5, 1), blink_interval / 2)
		feedback_tween.tween_property(animated_sprite, "modulate", Color.WHITE, blink_interval / 2)

	get_tree().create_timer(INVINCIBILITY_DURATION).timeout.connect(func():
		is_invencible = false
		if not is_dead and not is_completing:
			_set_enemy_intangibility(false)
	)
		
func follow_camera(camera):
	camera_path = camera.get_path()
	remote_transform.remote_path = camera_path


func respawn_at(position: Vector2) -> void:
	_set_enemy_intangibility(false)
	global_position = position
	velocity = Vector2.ZERO
	knockback_vector = Vector2.ZERO
	jump_profile_active = false
	bounce_profile_active = false
	player_life = 3
	is_dead = false
	direction = 1
	animated_sprite.flip_h = false
	animated_sprite.modulate = Color.WHITE
	marker.position.x = marker_position_x
	collision_shape.position.x = collision_position_x
	hurtbox.position.x = hurtbox_position_x
	collision_shape.set_deferred("disabled", false)
	hurtbox.set_deferred("disabled", false)
	remote_transform.remote_path = camera_path
	animation_tree.active = true
	state_machine.travel("idle")
	audioDie.stop()
	life_charging.emit(player_life)
	
# Função principal de morte
func die():
	if is_dead or is_completing:
		return
	is_dead = true
	jump_profile_active = false
	bounce_profile_active = false
	GameManager.on_player_died()
	
	# 1. Desativa a colisão com plataformas e a hurtbox para não tomar mais dano
	collision_shape.set_deferred("disabled", true)
	if hurtbox:
		hurtbox.set_deferred("disabled", true)
	
	# 2. Desconecta a câmera para ela parar de seguir o player (o player some por baixo)
	remote_transform.remote_path = NodePath("")
	
	# 3. Aplica o impulso inicial para cima e zera o eixo X
	velocity.y = DEATH_JUMP_FORCE
	velocity.x = 0
	play_sound(audioDie)
	state_machine.travel("Die")


func _on_life_item_life_charge() -> void:
	if player_life < 3:
		player_life += 1
		emit_signal('life_charging',player_life)
		play_sound(audioRecover)
		
	pass # Replace with function body.

#função para aplicar o empurrão 
func push_box():
	var input_axis := Input.get_axis("ui_left", "ui_right")
	# Se o player não estiver pressionando para andar, ele não empurra a caixa
	if input_axis == 0:
		return

	for objects in get_slide_collision_count():
		var collision = get_slide_collision(objects)
		if collision.get_collider() is Boxes:
			if detected_box:
				state_machine.travel("pushing")
			collision.get_collider().handle_push(-collision.get_normal())

func prepare_for_ending() -> bool:
	if is_dead or is_completing:
		return false
	if not animation_player.has_animation("desligando"):
		push_error("A animação 'desligando' não foi encontrada no AnimationPlayer do jogador.")
		return false

	is_completing = true
	velocity = Vector2.ZERO
	collision_shape.set_deferred("disabled", true)
	hurtbox.set_deferred("disabled", true)
	state_machine.travel("idle")
	return true


func play_shutdown_animation(duration: float) -> void:
	animation_tree.active = false
	var previous_speed_scale := animation_player.speed_scale
	animation_player.speed_scale = animation_player.get_animation("desligando").length / duration
	animation_player.play("desligando")
	await animation_player.animation_finished
	animation_player.speed_scale = previous_speed_scale

func synchronize_direction(dir: float) -> void:
	if dir == 0:
		return

	var look_left := dir < 0
	var sign_mult := -1.0 if look_left else 1.0

	if animated_sprite:
		animated_sprite.flip_h = not look_left

	if collision_shape:
		collision_shape.position.x = absf(collision_shape.position.x) * sign_mult

	if hurtbox:
		hurtbox.position.x = absf(hurtbox.position.x) * sign_mult

	if marker:
		marker.position.x = absf(marker_position_x) * sign_mult


func _on_hurtbox_body_exited(body: Node2D) -> void:
	if body.is_in_group("Push_boxes"):
		print('saiu')
		detected_box = false
	pass # Replace with function body.

extends RigidBody2D

var bullet_speed := 900.0
var direction : int = 1
var in_water : bool = false
var has_exploded := false
var force_float : float = 350.0
#var has_fired := false
# Variável para guardar o limite de altura da água
var water_surface_y: float = 0.0

#variável para controlar a colisão da bola com o player
#para quando a bola estiver desaparecendo ou estourando
var is_timeout = false #se a bola estiver se preparando para sumir irá receber true


#@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var rayDown: RayCast2D = $RayDown
@onready var rayRight: RayCast2D = $RayRight
@onready var rayUp: RayCast2D = $RayUp
@onready var rayLeft: RayCast2D = $RayLeft
@onready var animation_tree: AnimationTree = $AnimationTree
@onready var state_machine: AnimationNodeStateMachinePlayback = animation_tree.get("parameters/playback")


func _ready() -> void:
	is_timeout = false
	# Aplica o impulso inicial assim que a bala nasce
	# O eixo Y começa em 0 para ela ir reto, e a gravidade cuida de fazê-la cair depois
	animation_tree.active = true
	state_machine.travel(&"ball_rolling")
	apply_central_impulse(Vector2(bullet_speed * direction, 0))
	
func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	# Se a bala estiver na água, podemos deixar a lógica da água lidar com o movimento
	if in_water:
		return

	# Verifica se houve alguma colisão neste frame
	if state.get_contact_count() > 0:
		for i in range(state.get_contact_count()):
			var normal = state.get_contact_local_normal(i)
			
			# Se a colisão for contra uma parede vertical (a normal aponta majoritariamente no eixo X)
			if abs(normal.x) > abs(normal.y):
				# Faz a bala quicar para trás na velocidade de 300 na direção contrária ao impacto
				state.linear_velocity = normal * 150.0
				
				# Atualiza a direção interna com base no novo sentido do movimento
				direction = int(sign(normal.x))
				break

func _on_timer_timeout() -> void:
	if has_exploded == false:
		is_timeout = true
		state_machine.start(&"disappearing", true)

# Esta função é chamada quando qualquer corpo entra no detector de cima
func _on_jump_detector_body_entered(body: Node2D) -> void:
	if is_timeout == true:
		return
	# Verifica se o corpo que colidiu é o Player (baseado no nome ou grupo)
	if body.is_in_group("Player"):
		# Chama uma função de impulso no player que vamos criar agora
		#print("PLayer aki :D")
		rayDown.force_raycast_update()
		rayRight.force_raycast_update()
		rayUp.force_raycast_update()
		rayLeft.force_raycast_update()

		var hit_from_top_or_bottom := rayDown.get_collider() == body or rayUp.get_collider() == body
		var hit_from_left_or_right := rayRight.get_collider() == body or rayLeft.get_collider() == body

		if hit_from_top_or_bottom and hit_from_left_or_right:
			var player_offset := body.global_position - global_position
			if absf(player_offset.y) >= absf(player_offset.x):
				state_machine.start(&"ball_horizontal", true)
			else:
				state_machine.start(&"ball_vertical", true)
		elif hit_from_top_or_bottom:
			state_machine.start(&"ball_horizontal", true)
		elif hit_from_left_or_right:
			state_machine.start(&"ball_vertical", true)
		else:
			var player_offset := body.global_position - global_position
			if absf(player_offset.y) >= absf(player_offset.x):
				state_machine.start(&"ball_horizontal", true)
			else:
				state_machine.start(&"ball_vertical", true)

		if body.has_method("bounce"):
			body.bounce() 
	if body.name == "pursuer_water" or body.is_in_group("Spikes"):
		is_timeout = true
		if not has_exploded:
			has_exploded = true
			var current_scene := get_tree().current_scene
			if current_scene.has_method("spawn_explosion"):
				current_scene.call("spawn_explosion", global_position)
			else:
				push_error("The current scene does not provide an explosion pool.")
			state_machine.start(&"explode", true)

func _physics_process(delta: float) -> void:

	if in_water:
		# Exemplo simples: diminui a velocidade horizontal por causa da resistência da água
		linear_velocity.x = move_toward(linear_velocity.x, 0, 400 * delta)
		
		# Se a bala ainda estiver abaixo do topo da água, continua subindo
		if global_position.y > water_surface_y:
			# Empurra a bala para cima (quanto mais negativo, mais rápido ela sobe)
			# Aplicamos uma força contrária à gravidade para ela flutuar
			apply_central_force(Vector2(0, -100.0))
		else:
			# Se chegou no topo ou passou, zera a velocidade vertical e trava na posição da superfície
			# Aproxima a bala da superfície em passos por frame para evitar um reposicionamento brusco.
			var correction := water_surface_y - global_position.y
			var step := 80.0 * delta

			if correction > step:
				global_position.y += step
			else:
				# Ao alcançar a superfície, alinha a posição e interrompe o movimento vertical e a gravidade.
				global_position.y = water_surface_y
				linear_velocity.y = 0.0
				gravity_scale = 0.0 # Desativa a gravidade para ela flutuar estática
				#global_position.y = water_surface_y # Garante que ela fique exatamente na linha do topo

# Agora a água passa a posição do topo para a bola
func inside_water(surface_y: float):
	in_water = true
	#print('dentro dágua')
	water_surface_y = surface_y
	gravity_scale = -0.125
	linear_velocity *= 0.5
	
func out_water():
	in_water = false
	gravity_scale = 1.0
	#print('fora dágua')

# Encontra o portal de destino com o mesmo ID, bloqueia a entrada para evitar
# um retorno imediato e agenda a mudança de posição fora do callback de física.
func teleport(area: Area2D) -> void:
	for portal in get_tree().get_nodes_in_group("portal"):
		if portal != area and portal.portal_id == area.portal_id:
			if not portal.portal_is_locked:
				area.lock_portal()
				call_deferred("_apply_deferred_teleport", portal.global_position)
				return

# Move a bala para a posição recebida quando a chamada adiada é executada,
# evitando alterar sua posição durante o processamento da colisão.
func _apply_deferred_teleport(destination: Vector2) -> void:
	global_position = destination

# Trata áreas detectadas pelo sensor da bala e inicia o teleporte apenas para
# portais válidos que não estejam bloqueados.
func _on_portal_detector_area_entered(area: Area2D) -> void:
	if area.is_in_group('portal') and not area.portal_is_locked:
		teleport(area)
		
func finish_disappear() -> void:
	queue_free()

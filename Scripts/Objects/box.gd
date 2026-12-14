extends CharacterBody2D
class_name Boxes

const PUSH_SPEED := 300.0
const BOX_PIECES := preload("res://Scenes/Objects/box_pieces.tscn")

@export var impulse := 100
@export var piece_textures: Array[Texture2D] = []
@export var impulse_x_spread := 280.0
@export var impulse_y_min := -420.0
@export var impulse_y_max := -120.0
@export var spawn_radius := 14.0

# Variáveis para cuidar da gravidade
@export_range(0.01, 5.0, 0.01) var FALL_TIME: float = 0.4
@export_range(1.0, 2000.0, 1.0) var HEIGHT: float = 250.0

# Cálculo automático da gravidade com base na altura e tempo
@onready var fall_gravity: float = (2.0 * HEIGHT) / (FALL_TIME * FALL_TIME)

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var collision: CollisionShape2D = $Collision

# Altura mínima de queda (em pixels) para a caixa quebrar
@export var min_break_height: float = 150.0

var was_on_floor: bool = false
var highest_y_position: float = 0.0
var is_broken: bool = false

#recebe o corpo do inimigo
var enemy_body: Node2D = null


const screw_scene = preload("res://Scenes/Items/screw.tscn")
@export var min_screws: int = 2
@export var max_screws: int = 5

func _ready() -> void:
	highest_y_position = global_position.y
	was_on_floor = is_on_floor()
	anim.play("box_idle")

func _physics_process(delta: float) -> void:
	if is_broken:
		return

	# Aplica a gravidade no eixo Y
	velocity.y += fall_gravity * delta

	move_and_slide()
	detecting_fall()
	damage_enemy_check()

	# Reseta o empurrão após o movimento do frame
	velocity.x = 0.0

func handle_push(direction: Vector2) -> void:
	velocity.x = direction.x * PUSH_SPEED

func detecting_fall() -> void:
	var on_floor := is_on_floor()

	if on_floor:
		if not was_on_floor:
			# No Godot, Y cresce para baixo: queda real = Y final - Y mais alto (menor Y)
			var fall_distance := global_position.y - highest_y_position
			if fall_distance >= min_break_height:
				break_sprite()
				return

		highest_y_position = global_position.y
	else:
		if global_position.y < highest_y_position:
			highest_y_position = global_position.y

	was_on_floor = on_floor

func break_sprite() -> void:
	if is_broken:
		return
	is_broken = true

	# Esconde e desativa colisão imediatamente antes de destruir
	visible = false
	collision.set_deferred("disabled", true)

	for tex in piece_textures:
		if tex == null:
			continue

		var piece_instance := BOX_PIECES.instantiate() as RigidBody2D
		var tex_node := piece_instance.get_node_or_null("texture") as Sprite2D
		if tex_node:
			tex_node.texture = tex

		piece_instance.global_position = global_position + Vector2(
			randf_range(-spawn_radius, spawn_radius),
			randf_range(-spawn_radius, spawn_radius)
		)

		var launch_x := randf_range(-impulse_x_spread, impulse_x_spread)
		var launch_y := randf_range(impulse_y_min, impulse_y_max)
		piece_instance.apply_impulse(Vector2(launch_x, launch_y))

		get_parent().call_deferred("add_child", piece_instance)
	drop_screw()
	call_deferred("queue_free")

#função para checar se o inimigo deu dano
func damage_enemy_check():
	for body in $Area2D.get_overlapping_bodies():
		if body.is_in_group("enemies") and body.has_method("damage"):
			if body.damage():
				break_sprite()
				return

func drop_screw():
	if screw_scene:
		var count:= randi_range(min_screws, max_screws)
		for i in count:
			var screw_instance = screw_scene.instantiate() as RigidBody2D
			call_deferred("add_sibling", screw_instance)
			screw_instance.global_position = global_position + Vector2(randf_range(-6.0, 6.0), 4.0)
			

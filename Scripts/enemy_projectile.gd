extends CharacterBody2D

## Projectile speed
@export var speed: float = 200.0

## Damage dealt by this projectile
@export var damage: int = 5

## Lifetime in seconds before projectile despawns
@export var lifetime: float = 3.0

## Direction the projectile travels
var direction: Vector2 = Vector2.ZERO

## Whether projectile has been initialized
var initialized: bool = false

@onready var lifetime_timer: Timer = $LifetimeTimer if has_node("LifetimeTimer") else null

func _ready() -> void:
	# Set up lifetime timer if it exists
	if lifetime_timer:
		lifetime_timer.wait_time = lifetime
		lifetime_timer.timeout.connect(_on_lifetime_timeout)
		lifetime_timer.start()
	else:
		# Fallback: use a one-shot timer
		get_tree().create_timer(lifetime).timeout.connect(_on_lifetime_timeout)

func _physics_process(delta: float) -> void:
	if initialized and direction != Vector2.ZERO:
		velocity = direction * speed
		move_and_slide()
		
		# Check for collisions
		for i in get_slide_collision_count():
			var collision = get_slide_collision(i)
			handle_collision(collision.get_collider())

func initialize(dir: Vector2, dmg: int = 5) -> void:
	direction = dir.normalized()
	damage = dmg
	initialized = true
	
	# Rotate sprite to face direction if it exists
	if has_node("Sprite2D") or has_node("AnimatedSprite2D"):
		var sprite = get_node_or_null("Sprite2D") or get_node_or_null("AnimatedSprite2D")
		if sprite:
			sprite.rotation = direction.angle()

func set_direction(dir: Vector2) -> void:
	direction = dir.normalized()
	initialized = true
	
	# Rotate sprite to face direction if it exists
	if has_node("Sprite2D") or has_node("AnimatedSprite2D"):
		var sprite = get_node_or_null("Sprite2D") or get_node_or_null("AnimatedSprite2D")
		if sprite:
			sprite.rotation = direction.angle()

func handle_collision(collider: Node) -> void:
	# Don't collide with enemies or other projectiles
	if collider.is_in_group("enemy") or collider.is_in_group("projectile"):
		return
	
	# Deal damage to player if it's the player
	if collider.has_method("take_damage"):
		collider.take_damage(damage)
	elif collider.has_method("damage"):
		collider.damage(damage)
	
	# Destroy projectile on collision
	destroy()

func _on_lifetime_timeout() -> void:
	destroy()

func destroy() -> void:
	# Play destruction effect if available
	if has_node("DestroyEffect"):
		var effect = $DestroyEffect
		effect.emitting = true
		await get_tree().create_timer(0.5).timeout
	
	queue_free()


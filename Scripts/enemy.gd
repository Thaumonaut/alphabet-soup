extends RigidBody2D

# ============================================
# EXPORTED CONFIGURATION (Set in Inspector)
# ============================================

## Enemy configuration resource (preferred method)
## Create EnemyConfig resources for each enemy type (Slime, Zombie, etc.)
@export var enemy_config: EnemyConfig = null

## Letter pickup scene (assign in Inspector or via config)
@export var letter_pickup_scene: PackedScene = null

## Projectile scene for ranged attacks (assign in Inspector or via config)
@export var projectile_scene: PackedScene = null

# ============================================
# RUNTIME PROPERTIES (Set from config or defaults)
# ============================================

var enemy_name: String = "Enemy"
var move_speed: float = 50.0
var acceleration: float = 500.0
var max_health: int = 100
var health: int = 100
var detection_range: float = 200.0
var close_attack_range: float = 50.0
var ranged_attack_range: float = 150.0
var close_attack_damage: int = 10
var ranged_attack_damage: int = 5
var close_attack_cooldown: float = 1.5
var ranged_attack_cooldown: float = 2.0
var can_ranged_attack: bool = false
var can_close_attack: bool = true
var wander_radius: float = 100.0
var wander_wait_time: float = 2.0
var wander_speed: float = 30.0
var drops_letters: bool = true
var min_letters_dropped: int = 1
var max_letters_dropped: int = 3
var drop_chance: float = 1.0
var possible_letters: Array[String] = []
var drop_spread_radius: float = 30.0

# ============================================
# SIGNALS
# ============================================

## Emitted when the enemy dies
signal died

# ============================================
# INTERNAL VARIABLES
# ============================================

enum EnemyState {
	IDLE,
	WANDERING,
	CHASING,
	ATTACKING_CLOSE,
	ATTACKING_RANGED,
	RETURNING_TO_SPAWN
}

var current_state: EnemyState = EnemyState.IDLE
var player: CharacterBody2D = null
var spawn_position: Vector2
var wander_target: Vector2
var wander_timer: float = 0.0
var close_attack_timer: float = 0.0
var ranged_attack_timer: float = 0.0
var is_attacking: bool = false
var last_movement_direction: Vector2 = Vector2.DOWN
var attack_animation_finished: bool = false

# AnimatedSprite2D reference - can be assigned in Inspector or auto-detected
@export var animated_sprite_path: NodePath = ""
@onready var anim_sprite: AnimatedSprite2D = get_node_or_null(animated_sprite_path) if animated_sprite_path else get_node_or_null("AnimatedSprite2D")

# CollisionShape2D reference to ensure alignment
@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")

# Store base sprite offset/position from scene (before config changes)
var base_sprite_offset: Vector2 = Vector2.ZERO
var base_sprite_position: Vector2 = Vector2.ZERO

# Optional: Reference to attack hitbox/collision area
@onready var attack_area: Area2D = get_node_or_null("AttackArea")

# Optional: Reference to ranged projectile spawn point
@onready var projectile_spawn: Node2D = get_node_or_null("ProjectileSpawn")

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	# Add to enemy group for player attack detection
	add_to_group("enemy")
	
	# Configure RigidBody2D properties for top-down game
	lock_rotation = true  # Prevent rotation
	gravity_scale = 0.0  # Disable gravity (top-down game)
	contact_monitor = true  # Enable collision monitoring
	max_contacts_reported = 10  # Allow multiple collision contacts
	linear_damp = 5.0  # Add damping to smooth movement
	angular_damp = 10.0  # Prevent rotation
	
	spawn_position = global_position
	health = max_health
	
	# Set up animated sprite FIRST - store base values before any config changes
	if anim_sprite:
		anim_sprite.animation_finished.connect(_on_animation_finished)
		
		# CRITICAL: Store the base sprite position/offset from the scene FIRST
		# This is the "correct" position that aligns with the collider in the scene
		base_sprite_offset = anim_sprite.offset
		base_sprite_position = anim_sprite.position
		
		# Ensure collider is at the expected position (should be Vector2.ZERO)
		if collision_shape:
			# Store collider position to ensure alignment
			var collider_pos = collision_shape.position
			# If sprite and collider positions don't match, we need to align them
			# In the base scene, both should be at (0,0), so we ensure sprite matches collider
			if base_sprite_position != collider_pos:
				# Adjust sprite position to match collider
				base_sprite_position = collider_pos
				anim_sprite.position = collider_pos
	
	# NOW apply enemy configuration (which may change sprite_frames)
	if enemy_config:
		apply_config(enemy_config)
	
	# Final sprite setup after config is applied
	if anim_sprite:
		# Apply sprite scale and color from config
		if enemy_config:
			if enemy_config.sprite_scale != Vector2(1.0, 1.0):
				anim_sprite.scale = enemy_config.sprite_scale
			if enemy_config.color_tint != Color.WHITE:
				anim_sprite.modulate = enemy_config.color_tint
		
		# Play idle animation initially
		play_idle_animation()
	
	# Try to find player in scene
	find_player()
	
	# Set initial wander target
	set_new_wander_target()

# ============================================
# CONFIGURATION
# ============================================

func apply_config(config: EnemyConfig) -> void:
	if not config:
		return
	
	enemy_name = config.enemy_name
	move_speed = config.move_speed
	acceleration = config.acceleration
	max_health = config.max_health
	detection_range = config.detection_range
	close_attack_range = config.close_attack_range
	ranged_attack_range = config.ranged_attack_range
	close_attack_damage = config.close_attack_damage
	ranged_attack_damage = config.ranged_attack_damage
	close_attack_cooldown = config.close_attack_cooldown
	ranged_attack_cooldown = config.ranged_attack_cooldown
	can_ranged_attack = config.can_ranged_attack
	can_close_attack = config.can_close_attack
	wander_radius = config.wander_radius
	wander_wait_time = config.wander_wait_time
	wander_speed = config.wander_speed
	drops_letters = config.drops_letters
	min_letters_dropped = config.min_letters_dropped
	max_letters_dropped = config.max_letters_dropped
	drop_chance = config.drop_chance
	possible_letters = config.possible_letters.duplicate()
	drop_spread_radius = config.drop_spread_radius
	
	# Apply pickup and projectile scenes from config if available
	if config.letter_pickup_scene:
		letter_pickup_scene = config.letter_pickup_scene
	if config.projectile_scene:
		projectile_scene = config.projectile_scene
	
	# Apply sprite configuration
	if anim_sprite:
		# If base values haven't been stored yet (config applied before _ready), store them now
		if base_sprite_offset == Vector2.ZERO and base_sprite_position == Vector2.ZERO:
			base_sprite_offset = anim_sprite.offset
			base_sprite_position = anim_sprite.position
		
		if config.sprite_frames:
			anim_sprite.sprite_frames = config.sprite_frames
			# Ensure sprite position matches collider position
			# The collider position is the reference point for alignment
			var target_position = base_sprite_position
			if collision_shape:
				target_position = collision_shape.position
			anim_sprite.position = target_position
			
			# When sprite_frames change, reset offset to ensure alignment
			# Then apply config offset if specified (for fine-tuning per enemy type)
			# This ensures the sprite aligns with the collider regardless of frame size/pivot
			anim_sprite.offset = config.sprite_offset if config.sprite_offset != Vector2.ZERO else Vector2.ZERO
		
		if config.sprite_scale != Vector2(1.0, 1.0):
			anim_sprite.scale = config.sprite_scale
		if config.color_tint != Color.WHITE:
			anim_sprite.modulate = config.color_tint

func set_config(config: EnemyConfig) -> void:
	enemy_config = config
	apply_config(config)

func _apply_config_deferred(config: EnemyConfig) -> void:
	# This is called deferred from spawner to ensure node is in tree
	if enemy_config:
		apply_config(enemy_config)
	else:
		apply_config(config)

# ============================================
# MAIN LOOP
# ============================================

func _physics_process(delta: float) -> void:
	# Update timers
	close_attack_timer = max(0.0, close_attack_timer - delta)
	ranged_attack_timer = max(0.0, ranged_attack_timer - delta)
	
	# Check for player
	if not player:
		find_player()
	
	# Calculate distance to player if player exists
	var distance_to_player: float = INF
	if player:
		distance_to_player = global_position.distance_to(player.global_position)
	
	# State machine
	match current_state:
		EnemyState.IDLE:
			handle_idle(delta, distance_to_player)
		EnemyState.WANDERING:
			handle_wandering(delta, distance_to_player)
		EnemyState.CHASING:
			handle_chasing(delta, distance_to_player)
		EnemyState.ATTACKING_CLOSE:
			handle_attacking_close(delta, distance_to_player)
		EnemyState.ATTACKING_RANGED:
			handle_attacking_ranged(delta, distance_to_player)
		EnemyState.RETURNING_TO_SPAWN:
			handle_returning_to_spawn(delta, distance_to_player)
	
	# RigidBody2D moves automatically based on linear_velocity
	# No need for move_and_slide()
	
	# Handle collisions to prevent getting stuck
	handle_collisions()
	
	# Apply velocity limit to prevent excessive speed
	if linear_velocity.length() > move_speed * 2.0:
		linear_velocity = linear_velocity.normalized() * move_speed * 2.0

# ============================================
# STATE HANDLERS
# ============================================

func handle_idle(delta: float, distance_to_player: float) -> void:
	# Check if player is in detection range
	if player and distance_to_player <= detection_range:
		current_state = EnemyState.CHASING
		return
	
	# After a short wait, start wandering
	wander_timer += delta
	if wander_timer >= wander_wait_time:
		current_state = EnemyState.WANDERING
		set_new_wander_target()
		wander_timer = 0.0
	
	# Slow down
	linear_velocity = linear_velocity.move_toward(Vector2.ZERO, acceleration * delta)
	
	# Play idle animation
	play_idle_animation()

func handle_wandering(delta: float, distance_to_player: float) -> void:
	# Check if player is in detection range
	if player and distance_to_player <= detection_range:
		current_state = EnemyState.CHASING
		return
	
	# Check if we've reached wander target
	var distance_to_wander = global_position.distance_to(wander_target)
	if distance_to_wander < 10.0:
		# Reached target, wait then pick new target
		wander_timer += delta
		if wander_timer >= wander_wait_time:
			set_new_wander_target()
			wander_timer = 0.0
		linear_velocity = linear_velocity.move_toward(Vector2.ZERO, acceleration * delta)
		play_idle_animation()
	else:
		# Move towards wander target
		var direction = (wander_target - global_position).normalized()
		last_movement_direction = direction
		linear_velocity = linear_velocity.move_toward(direction * wander_speed, acceleration * delta)
		play_walk_animation(direction)
	
	# Check if we've wandered too far from spawn
	var distance_from_spawn = global_position.distance_to(spawn_position)
	if distance_from_spawn > wander_radius * 1.5:
		current_state = EnemyState.RETURNING_TO_SPAWN

func handle_chasing(delta: float, distance_to_player: float) -> void:
	if not player:
		current_state = EnemyState.RETURNING_TO_SPAWN
		return
	
	# Check if player is out of detection range
	if distance_to_player > detection_range * 1.2:  # Hysteresis to prevent flickering
		current_state = EnemyState.RETURNING_TO_SPAWN
		return
	
	# Check if in close attack range and can close attack
	if distance_to_player <= close_attack_range and can_close_attack and close_attack_timer <= 0.0:
		current_state = EnemyState.ATTACKING_CLOSE
		return
	
	# Check if in ranged attack range and can ranged attack
	if distance_to_player <= ranged_attack_range and can_ranged_attack and ranged_attack_timer <= 0.0:
		current_state = EnemyState.ATTACKING_RANGED
		return
	
	# Prevent getting stuck on player - maintain minimum distance
	var min_distance = close_attack_range * 0.8  # Stop slightly before attack range
	if distance_to_player < min_distance:
		# Too close, back away slightly
		var direction_away = (global_position - player.global_position).normalized()
		linear_velocity = linear_velocity.move_toward(direction_away * move_speed * 0.5, acceleration * delta)
		last_movement_direction = direction_away
		play_walk_animation(direction_away)
	else:
		# Move towards player
		var direction = (player.global_position - global_position).normalized()
		last_movement_direction = direction
		linear_velocity = linear_velocity.move_toward(direction * move_speed, acceleration * delta)
		
		# Play walk animation
		play_walk_animation(direction)

func handle_attacking_close(delta: float, distance_to_player: float) -> void:
	if not player:
		current_state = EnemyState.RETURNING_TO_SPAWN
		return
	
	# Check if player moved out of attack range - retarget
	if distance_to_player > close_attack_range * 1.2:
		# Player moved away, go back to chasing
		is_attacking = false
		attack_animation_finished = false
		current_state = EnemyState.CHASING
		return
	
	# Check if player moved out of detection range
	if distance_to_player > detection_range * 1.2:
		current_state = EnemyState.RETURNING_TO_SPAWN
		return
	
	# Stop moving during attack
	linear_velocity = linear_velocity.move_toward(Vector2.ZERO, acceleration * delta * 2.0)
	
	# Perform attack if not already attacking
	if not is_attacking:
		perform_close_attack()
	
	# After attack animation finishes, return to chasing
	if attack_animation_finished:
		attack_animation_finished = false
		is_attacking = false
		close_attack_timer = close_attack_cooldown
		
		# Check if player is still in range
		if distance_to_player <= close_attack_range and close_attack_timer <= 0.0:
			# Still in range and cooldown expired, attack again
			current_state = EnemyState.ATTACKING_CLOSE
		else:
			# Move back to chasing
			current_state = EnemyState.CHASING

func handle_attacking_ranged(delta: float, distance_to_player: float) -> void:
	if not player:
		current_state = EnemyState.RETURNING_TO_SPAWN
		return
	
	# Check if player moved out of ranged attack range - retarget
	if distance_to_player > ranged_attack_range * 1.2:
		# Player moved away, go back to chasing
		is_attacking = false
		attack_animation_finished = false
		current_state = EnemyState.CHASING
		return
	
	# Check if player moved out of detection range
	if distance_to_player > detection_range * 1.2:
		current_state = EnemyState.RETURNING_TO_SPAWN
		return
	
	# Stop moving during attack
	linear_velocity = linear_velocity.move_toward(Vector2.ZERO, acceleration * delta * 2.0)
	
	# Perform attack if not already attacking
	if not is_attacking:
		perform_ranged_attack()
	
	# After attack animation finishes, return to chasing
	if attack_animation_finished:
		attack_animation_finished = false
		is_attacking = false
		ranged_attack_timer = ranged_attack_cooldown
		
		# Check if player is still in range
		if distance_to_player <= ranged_attack_range and ranged_attack_timer <= 0.0:
			# Still in range and cooldown expired, attack again
			current_state = EnemyState.ATTACKING_RANGED
		else:
			# Move back to chasing
			current_state = EnemyState.CHASING

func handle_returning_to_spawn(delta: float, distance_to_player: float) -> void:
	# Check if player is back in range
	if player and distance_to_player <= detection_range:
		current_state = EnemyState.CHASING
		return
	
	# Check if we've reached spawn
	var distance_to_spawn = global_position.distance_to(spawn_position)
	if distance_to_spawn < 10.0:
		current_state = EnemyState.IDLE
		wander_timer = 0.0
		linear_velocity = Vector2.ZERO
		return
	
	# Move towards spawn
	var direction = (spawn_position - global_position).normalized()
	last_movement_direction = direction
	linear_velocity = linear_velocity.move_toward(direction * move_speed, acceleration * delta)
	
	# Play walk animation
	play_walk_animation(direction)

# ============================================
# ATTACK FUNCTIONS
# ============================================

func perform_close_attack() -> void:
	is_attacking = true
	attack_animation_finished = false
	
	# Update attack direction based on current player position (retarget)
	var attack_direction = last_movement_direction
	if player:
		attack_direction = (player.global_position - global_position).normalized()
		last_movement_direction = attack_direction
	
	# Play attack animation
	play_attack_animation(attack_direction)
	
	# Deal damage to player if in range (with small delay to match animation)
	await get_tree().create_timer(0.2).timeout  # Wait for attack animation to hit
	
	if player and is_instance_valid(player):
		var distance = global_position.distance_to(player.global_position)
		if distance <= close_attack_range:
			deal_damage_to_player(close_attack_damage)
	
	# Use attack area if available
	if attack_area:
		check_attack_area()

func perform_ranged_attack() -> void:
	if not projectile_scene:
		print("Warning: No projectile scene assigned for ranged attack")
		is_attacking = false
		return
	
	is_attacking = true
	attack_animation_finished = false
	
	# Determine attack direction based on player position
	var attack_direction = last_movement_direction
	if player:
		attack_direction = (player.global_position - global_position).normalized()
	
	# Play ranged attack animation
	play_ranged_attack_animation(attack_direction)
	
	# Spawn projectile
	var spawn_pos = global_position
	if projectile_spawn:
		spawn_pos = projectile_spawn.global_position
	
	var projectile = projectile_scene.instantiate()
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = spawn_pos
	
	# Set projectile direction towards player
	if player:
		var direction = (player.global_position - spawn_pos).normalized()
		if projectile.has_method("set_direction"):
			projectile.set_direction(direction)
		elif projectile.has_method("initialize"):
			projectile.initialize(direction, ranged_attack_damage)

func check_attack_area() -> void:
	if not attack_area:
		return
	
	# Get overlapping bodies in attack area
	var bodies = attack_area.get_overlapping_bodies()
	for body in bodies:
		if body.has_method("take_damage"):
			body.take_damage(close_attack_damage)
		elif body == player:
			deal_damage_to_player(close_attack_damage)

func deal_damage_to_player(damage: int) -> void:
	if player and player.has_method("take_damage"):
		player.take_damage(damage)
	elif player and player.has_method("damage"):
		player.damage(damage)

# ============================================
# UTILITY FUNCTIONS
# ============================================

func find_player() -> void:
	# Try to find player by searching for a node with "player" in its name or groups
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		player = players[0] as CharacterBody2D
		return
	
	# Alternative: search by node name
	var found_player = get_tree().get_first_node_in_group("Player")
	if found_player:
		player = found_player as CharacterBody2D

func set_new_wander_target() -> void:
	# Pick a random point within wander radius
	var angle = randf() * TAU  # TAU = 2 * PI
	var distance = randf() * wander_radius
	wander_target = spawn_position + Vector2(cos(angle), sin(angle)) * distance

# ============================================
# COLLISION HANDLING
# ============================================

func handle_collisions() -> void:
	# Use distance-based collision detection for RigidBody2D
	# Check if too close to player
	if player and is_instance_valid(player):
		var distance_to_player = global_position.distance_to(player.global_position)
		if distance_to_player < 20.0:  # Too close, push away
			var push_direction = (global_position - player.global_position).normalized()
			# Apply a small pushback force
			linear_velocity += push_direction * 50.0
			# Limit linear_velocity
			if linear_velocity.length() > move_speed * 1.5:
				linear_velocity = linear_velocity.normalized() * move_speed * 1.5
	
	# Check for nearby enemies to prevent clustering
	var nearby_enemies = get_tree().get_nodes_in_group("enemy")
	for enemy in nearby_enemies:
		if enemy != self and is_instance_valid(enemy):
			var distance = global_position.distance_to(enemy.global_position)
			if distance < 25.0:  # Too close to another enemy
				var push_direction = (global_position - enemy.global_position).normalized()
				linear_velocity += push_direction * 30.0
				if linear_velocity.length() > move_speed * 1.2:
					linear_velocity = linear_velocity.normalized() * move_speed * 1.2

# ============================================
# ANIMATION FUNCTIONS
# ============================================

func _on_animation_finished() -> void:
	# Check if attack animation finished
	if current_state == EnemyState.ATTACKING_CLOSE or current_state == EnemyState.ATTACKING_RANGED:
		if anim_sprite:
			var current_anim = anim_sprite.animation
			# Check if it's an attack animation (case insensitive)
			var anim_lower = current_anim.to_lower()
			if "attack" in anim_lower or "ranged" in anim_lower:
				attack_animation_finished = true
				is_attacking = false

func has_animation(anim_name: String) -> bool:
	if not anim_sprite or not anim_sprite.sprite_frames:
		return false
	return anim_sprite.sprite_frames.has_animation(anim_name)

func play_idle_animation() -> void:
	if not anim_sprite:
		return
	
	# Try to play idle animation based on last direction
	if abs(last_movement_direction.x) > abs(last_movement_direction.y):
		# Horizontal
		if last_movement_direction.x < 0:
			# Left
			if has_animation("Idle_Left"):
				anim_sprite.play("Idle_Left")
			elif has_animation("Idle_Side"):
				anim_sprite.flip_h = true
				anim_sprite.play("Idle_Side")
			elif has_animation("Idle"):
				anim_sprite.flip_h = true
				anim_sprite.play("Idle")
			else:
				anim_sprite.flip_h = true
		else:
			# Right
			if has_animation("Idle_Right"):
				anim_sprite.play("Idle_Right")
			elif has_animation("Idle_Side"):
				anim_sprite.flip_h = false
				anim_sprite.play("Idle_Side")
			elif has_animation("Idle"):
				anim_sprite.flip_h = false
				anim_sprite.play("Idle")
			else:
				anim_sprite.flip_h = false
	else:
		# Vertical
		if last_movement_direction.y < 0:
			# Up
			if has_animation("Idle_Up"):
				anim_sprite.play("Idle_Up")
			elif has_animation("Idle"):
				anim_sprite.play("Idle")
		else:
			# Down
			if has_animation("Idle_Down"):
				anim_sprite.play("Idle_Down")
			elif has_animation("Idle"):
				anim_sprite.play("Idle")

func play_walk_animation(direction: Vector2) -> void:
	if not anim_sprite:
		return
	
	# Update flip based on horizontal direction
	if abs(direction.x) > abs(direction.y):
		# Horizontal movement
		if direction.x < 0:
			# Left
			if has_animation("Walk_Left"):
				anim_sprite.play("Walk_Left")
			elif has_animation("Walk_Side"):
				anim_sprite.flip_h = true
				anim_sprite.play("Walk_Side")
			elif has_animation("Walk"):
				anim_sprite.flip_h = true
				anim_sprite.play("Walk")
			elif has_animation("Idle_Left"):
				anim_sprite.play("Idle_Left")
			elif has_animation("Idle_Side"):
				anim_sprite.flip_h = true
				anim_sprite.play("Idle_Side")
			elif has_animation("Idle"):
				anim_sprite.flip_h = true
				anim_sprite.play("Idle")
			else:
				anim_sprite.flip_h = true
		else:
			# Right
			if has_animation("Walk_Right"):
				anim_sprite.play("Walk_Right")
			elif has_animation("Walk_Side"):
				anim_sprite.flip_h = false
				anim_sprite.play("Walk_Side")
			elif has_animation("Walk"):
				anim_sprite.flip_h = false
				anim_sprite.play("Walk")
			elif has_animation("Idle_Right"):
				anim_sprite.play("Idle_Right")
			elif has_animation("Idle_Side"):
				anim_sprite.flip_h = false
				anim_sprite.play("Idle_Side")
			elif has_animation("Idle"):
				anim_sprite.flip_h = false
				anim_sprite.play("Idle")
			else:
				anim_sprite.flip_h = false
	else:
		# Vertical movement
		if direction.y < 0:
			# Up
			if has_animation("Walk_Up"):
				anim_sprite.play("Walk_Up")
			elif has_animation("Walk"):
				anim_sprite.play("Walk")
			elif has_animation("Idle_Up"):
				anim_sprite.play("Idle_Up")
			elif has_animation("Idle"):
				anim_sprite.play("Idle")
		else:
			# Down
			if has_animation("Walk_Down"):
				anim_sprite.play("Walk_Down")
			elif has_animation("Walk"):
				anim_sprite.play("Walk")
			elif has_animation("Idle_Down"):
				anim_sprite.play("Idle_Down")
			elif has_animation("Idle"):
				anim_sprite.play("Idle")

func play_attack_animation(direction: Vector2) -> void:
	if not anim_sprite:
		return
	
	# Update flip based on horizontal direction
	if abs(direction.x) > abs(direction.y):
		# Horizontal attack
		if direction.x < 0:
			# Left
			if has_animation("Attack_Left"):
				anim_sprite.play("Attack_Left")
			elif has_animation("Attack_Side"):
				anim_sprite.flip_h = true
				anim_sprite.play("Attack_Side")
			elif has_animation("Attack"):
				anim_sprite.flip_h = true
				anim_sprite.play("Attack")
			else:
				# Fallback to walk animation
				play_walk_animation(direction)
		else:
			# Right
			if has_animation("Attack_Right"):
				anim_sprite.play("Attack_Right")
			elif has_animation("Attack_Side"):
				anim_sprite.flip_h = false
				anim_sprite.play("Attack_Side")
			elif has_animation("Attack"):
				anim_sprite.flip_h = false
				anim_sprite.play("Attack")
			else:
				# Fallback to walk animation
				play_walk_animation(direction)
	else:
		# Vertical attack
		if direction.y < 0:
			# Up
			if has_animation("Attack_Up"):
				anim_sprite.play("Attack_Up")
			elif has_animation("Attack"):
				anim_sprite.play("Attack")
			else:
				play_walk_animation(direction)
		else:
			# Down
			if has_animation("Attack_Down"):
				anim_sprite.play("Attack_Down")
			elif has_animation("Attack"):
				anim_sprite.play("Attack")
			else:
				play_walk_animation(direction)

func play_ranged_attack_animation(direction: Vector2) -> void:
	if not anim_sprite:
		return
	
	# Try ranged attack animations first
	if abs(direction.x) > abs(direction.y):
		# Horizontal
		if direction.x < 0:
			# Left
			if has_animation("Ranged_Attack_Left"):
				anim_sprite.play("Ranged_Attack_Left")
			elif has_animation("Ranged_Attack_Side"):
				anim_sprite.flip_h = true
				anim_sprite.play("Ranged_Attack_Side")
			elif has_animation("Ranged_Attack"):
				anim_sprite.flip_h = true
				anim_sprite.play("Ranged_Attack")
			else:
				# Fallback to regular attack
				play_attack_animation(direction)
		else:
			# Right
			if has_animation("Ranged_Attack_Right"):
				anim_sprite.play("Ranged_Attack_Right")
			elif has_animation("Ranged_Attack_Side"):
				anim_sprite.flip_h = false
				anim_sprite.play("Ranged_Attack_Side")
			elif has_animation("Ranged_Attack"):
				anim_sprite.flip_h = false
				anim_sprite.play("Ranged_Attack")
			else:
				# Fallback to regular attack
				play_attack_animation(direction)
	else:
		# Vertical
		if direction.y < 0:
			# Up
			if has_animation("Ranged_Attack_Up"):
				anim_sprite.play("Ranged_Attack_Up")
			elif has_animation("Ranged_Attack"):
				anim_sprite.play("Ranged_Attack")
			else:
				# Fallback to regular attack
				play_attack_animation(direction)
		else:
			# Down
			if has_animation("Ranged_Attack_Down"):
				anim_sprite.play("Ranged_Attack_Down")
			elif has_animation("Ranged_Attack"):
				anim_sprite.play("Ranged_Attack")
			else:
				# Fallback to regular attack
				play_attack_animation(direction)

# ============================================
# HEALTH AND DAMAGE
# ============================================

func take_damage(amount: int) -> void:
	health -= amount
	health = max(0, health)
	
	# Visual feedback for taking damage
	if anim_sprite:
		# Flash red
		anim_sprite.modulate = Color(1, 0.3, 0.3, 1)
		await get_tree().create_timer(0.1).timeout
		if is_instance_valid(anim_sprite):
			anim_sprite.modulate = Color.WHITE
	
	# Debug output
	print(enemy_name, " took ", amount, " damage. Health: ", health, "/", max_health)
	
	if health <= 0:
		die()

func die() -> void:
	# Emit death signal
	died.emit()
	
	# Drop letters before death animation
	if drops_letters and randf() <= drop_chance:
		drop_letters()
	
	# Stop all movement
	linear_velocity = Vector2.ZERO
	
	# Play death animation if available
	if anim_sprite:
		if has_animation("Death"):
			anim_sprite.play("Death")
			await anim_sprite.animation_finished
		elif has_animation("death"):
			anim_sprite.play("death")
			await anim_sprite.animation_finished
		else:
			# If no death animation, wait a brief moment
			await get_tree().create_timer(0.1).timeout
	
	# Remove enemy from scene
	queue_free()

# ============================================
# LOOT DROPPING
# ============================================

func drop_letters() -> void:
	if not letter_pickup_scene:
		# Try to find the pickup scene in the project
		# Note: You'll need to create a scene file for this
		print("Warning: No letter_pickup_scene assigned. Create a scene with alphabet_letter_pickup.gd script.")
		return
	
	# Determine how many letters to drop
	var letter_count = randi_range(min_letters_dropped, max_letters_dropped)
	
	# Drop each letter (pickup will randomly select from loot table)
	for i in range(letter_count):
		spawn_letter_pickup()

func get_random_drop_letter() -> String:
	# If specific letters are defined, choose from those
	if possible_letters.size() > 0:
		return possible_letters[randi() % possible_letters.size()].to_upper()
	
	# Otherwise, return a random letter A-Z
	return char(randi() % 26 + 65)  # 65 is ASCII for 'A'

func spawn_letter_pickup() -> void:
	if not letter_pickup_scene:
		return
	
	var pickup = letter_pickup_scene.instantiate()
	get_tree().current_scene.add_child(pickup)
	
	# Pass possible_letters loot table (pickup will randomly select from it)
	# If possible_letters is empty, pickup will fall back to random letter
	if pickup.has_method("set_possible_letters"):
		pickup.set_possible_letters(possible_letters)
	
	# Position with random spread
	var angle = randf() * TAU
	var distance = randf() * drop_spread_radius
	var offset = Vector2(cos(angle), sin(angle)) * distance
	pickup.global_position = global_position + offset
	
	# Add slight upward linear_velocity for visual effect
	if pickup.has_method("apply_impulse"):
		var upward_force = Vector2(0, -randf_range(50, 100))
		pickup.apply_impulse(upward_force)

# ============================================
# SPAWNER INTEGRATION
# ============================================

func set_spawn_position(pos: Vector2) -> void:
	spawn_position = pos

## Called by spawner after enemy is added to tree
## This ensures proper alignment of collider and sprite
func _setup_after_spawn(spawn_pos: Vector2) -> void:
	# Wait one frame to ensure node is fully in tree and _ready() has been called
	await get_tree().process_frame
	
	# Set position now that node is in tree
	# This ensures the collider and sprite are properly aligned
	global_position = spawn_pos
	spawn_position = spawn_pos
	
	# Final alignment check: ensure sprite position matches collider position
	if anim_sprite and collision_shape:
		anim_sprite.position = collision_shape.position
		# If no config offset is set, ensure offset is zero for proper alignment
		if not enemy_config or enemy_config.sprite_offset == Vector2.ZERO:
			anim_sprite.offset = Vector2.ZERO

# ============================================
# DEBUG (Optional)
# ============================================

func _draw() -> void:
	# Draw detection range (only in editor or with debug flag)
	if Engine.is_editor_hint():
		draw_circle(Vector2.ZERO, detection_range, Color(1, 0, 0, 0.2))
		draw_circle(Vector2.ZERO, close_attack_range, Color(1, 1, 0, 0.3))
		if can_ranged_attack:
			draw_circle(Vector2.ZERO, ranged_attack_range, Color(0, 1, 0, 0.2))

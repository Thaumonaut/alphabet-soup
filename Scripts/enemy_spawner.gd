extends Node2D

# ============================================
# EXPORTED CONFIGURATION
# ============================================

## Zone name (for debugging/logging)
@export var zone_name: String = "Zone"

## Base enemy scene (the single modular enemy scene)
@export var base_enemy_scene: PackedScene = null

## Enemy configurations to spawn in this zone (add multiple for variety)
## Create EnemyConfig resources for each enemy type (Slime, Zombie, Vampire, etc.)
@export var enemy_configs: Array[EnemyConfig] = []

## Legacy: Enemy scenes array (for backwards compatibility)
## If base_enemy_scene is not set, will use this array instead
@export var enemy_scenes: Array[PackedScene] = []

## Maximum number of enemies that can exist at once in this zone
@export var max_enemies: int = 5

## Minimum time between spawns (in seconds)
@export var spawn_interval_min: float = 3.0

## Maximum time between spawns (in seconds)
@export var spawn_interval_max: float = 8.0

## Spawn radius - enemies will spawn randomly within this radius
@export var spawn_radius: float = 100.0

## Whether spawning is currently active
@export var is_active: bool = true

## Whether to spawn enemies immediately on ready
@export var spawn_on_ready: bool = true

## Initial spawn count (spawn this many enemies immediately)
@export var initial_spawn_count: int = 2

## Whether to respawn enemies when they die
@export var respawn_on_death: bool = true

## Maximum spawn attempts per frame (prevents lag)
@export var max_spawn_attempts_per_frame: int = 1

# ============================================
# INTERNAL VARIABLES
# ============================================

var current_enemy_count: int = 0
var spawn_timer: float = 0.0
var next_spawn_time: float = 0.0
var spawn_points: Array[Vector2] = []
var active_enemies: Array[Node] = []

# Optional: Reference to spawn area (if you want to restrict spawning to a specific area)
@onready var spawn_area: Area2D = get_node_or_null("SpawnArea")

# Optional: Reference to spawn marker nodes (if you want specific spawn points)
@onready var spawn_markers: Array[Node2D] = []

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	# Collect spawn markers if they exist
	collect_spawn_markers()
	
	# Set initial spawn time
	set_next_spawn_time()
	
	# Spawn initial enemies if enabled
	if spawn_on_ready:
		if base_enemy_scene and enemy_configs.size() > 0:
			for i in range(initial_spawn_count):
				spawn_enemy()
		elif enemy_scenes.size() > 0:
			# Legacy mode: use enemy_scenes array
			for i in range(initial_spawn_count):
				spawn_enemy()

# ============================================
# MAIN LOOP
# ============================================

func _process(delta: float) -> void:
	if not is_active:
		return
	
	# Check if we have valid spawn data
	if base_enemy_scene and enemy_configs.size() == 0:
		return
	if not base_enemy_scene and enemy_scenes.size() == 0:
		return
	
	# Update spawn timer
	spawn_timer += delta
	
	# Check if it's time to spawn
	if spawn_timer >= next_spawn_time:
		# Only spawn if we haven't reached max enemies
		if current_enemy_count < max_enemies:
			spawn_enemy()
		
		# Reset timer and set next spawn time
		spawn_timer = 0.0
		set_next_spawn_time()
	
	# Clean up dead enemies from tracking
	cleanup_dead_enemies()

# ============================================
# SPAWNING FUNCTIONS
# ============================================

func spawn_enemy() -> void:
	# Check if we're using the new config-based system
	if base_enemy_scene and enemy_configs.size() > 0:
		spawn_enemy_with_config()
		return
	
	# Legacy: use enemy_scenes array
	if enemy_scenes.size() == 0:
		return
	
	# Choose random enemy scene
	var enemy_scene = enemy_scenes[randi() % enemy_scenes.size()]
	if not enemy_scene:
		return
	
	# Get spawn position
	var spawn_pos = get_spawn_position()
	if spawn_pos == Vector2.ZERO:
		# Couldn't find valid spawn position
		return
	
	# Instantiate enemy
	var enemy = enemy_scene.instantiate()
	enemy.global_position = spawn_pos
	get_tree().current_scene.call_deferred("add_child", enemy)
	
	# Connect to enemy's death signal if available
	if enemy.has_signal("died") or enemy.has_signal("death"):
		if enemy.has_signal("died"):
			enemy.died.connect(_on_enemy_died.bind(enemy))
		elif enemy.has_signal("death"):
			enemy.death.connect(_on_enemy_died.bind(enemy))
	
	# Track enemy
	active_enemies.append(enemy)
	current_enemy_count += 1
	
	# Set enemy's spawn position (for wandering behavior)
	if enemy.has_method("set_spawn_position"):
		enemy.set_spawn_position(spawn_pos)
	elif "spawn_position" in enemy:
		enemy.spawn_position = spawn_pos

func spawn_enemy_with_config() -> void:
	if not base_enemy_scene or enemy_configs.size() == 0:
		return
	
	# Choose random enemy config
	var config = enemy_configs[randi() % enemy_configs.size()]
	if not config:
		return
	
	# Get spawn position
	var spawn_pos = get_spawn_position()
	if spawn_pos == Vector2.ZERO:
		# Couldn't find valid spawn position
		return
	
	# Instantiate base enemy scene
	var enemy = base_enemy_scene.instantiate()
	enemy.global_position = spawn_pos
	
	# Apply enemy configuration before adding to tree
	if enemy.has_method("set_config"):
		enemy.set_config(config)
	elif enemy.has_method("apply_config"):
		enemy.apply_config(config)
	elif "enemy_config" in enemy:
		enemy.enemy_config = config
	
	# Add to scene tree deferred
	get_tree().current_scene.call_deferred("add_child", enemy)
	
	# Connect to enemy's death signal if available
	if enemy.has_signal("died") or enemy.has_signal("death"):
		if enemy.has_signal("died"):
			enemy.died.connect(_on_enemy_died.bind(enemy))
		elif enemy.has_signal("death"):
			enemy.death.connect(_on_enemy_died.bind(enemy))
	
	# Track enemy
	active_enemies.append(enemy)
	current_enemy_count += 1
	
	# Set enemy's spawn position (for wandering behavior)
	if enemy.has_method("set_spawn_position"):
		enemy.set_spawn_position(spawn_pos)
	elif "spawn_position" in enemy:
		enemy.spawn_position = spawn_pos

func get_spawn_position() -> Vector2:
	# Priority 1: Use spawn markers if available
	if spawn_markers.size() > 0:
		var marker = spawn_markers[randi() % spawn_markers.size()]
		return marker.global_position
	
	# Priority 2: Use spawn area if available
	if spawn_area:
		var area_shape = spawn_area.get_node_or_null("CollisionShape2D")
		if area_shape:
			return get_random_position_in_area(area_shape)
	
	# Priority 3: Random position within spawn radius
	return global_position + Vector2(
		randf_range(-spawn_radius, spawn_radius),
		randf_range(-spawn_radius, spawn_radius)
	)

func get_random_position_in_area(shape: CollisionShape2D) -> Vector2:
	var shape_resource = shape.shape
	var base_pos = shape.global_position
	
	if shape_resource is RectangleShape2D:
		var rect = shape_resource as RectangleShape2D
		return base_pos + Vector2(
			randf_range(-rect.size.x / 2, rect.size.x / 2),
			randf_range(-rect.size.y / 2, rect.size.y / 2)
		)
	elif shape_resource is CircleShape2D:
		var circle = shape_resource as CircleShape2D
		var angle = randf() * TAU
		var distance = randf() * circle.radius
		return base_pos + Vector2(cos(angle), sin(angle)) * distance
	
	# Fallback to spawn radius
	return global_position + Vector2(
		randf_range(-spawn_radius, spawn_radius),
		randf_range(-spawn_radius, spawn_radius)
	)

func collect_spawn_markers() -> void:
	spawn_markers.clear()
	
	# Look for child nodes named "SpawnMarker" or in "spawn_marker" group
	for child in get_children():
		if child.name.contains("SpawnMarker") or child.name.contains("spawn_marker"):
			spawn_markers.append(child)
	
	# Also check for nodes in spawn_marker group
	var markers_in_group = get_tree().get_nodes_in_group("spawn_marker")
	for marker in markers_in_group:
		if marker.get_parent() == self:
			if not spawn_markers.has(marker):
				spawn_markers.append(marker)

# ============================================
# TIMER FUNCTIONS
# ============================================

func set_next_spawn_time() -> void:
	next_spawn_time = randf_range(spawn_interval_min, spawn_interval_max)

# ============================================
# ENEMY TRACKING
# ============================================

func cleanup_dead_enemies() -> void:
	# Remove null or invalid enemies from tracking
	var valid_enemies: Array[Node] = []
	for enemy in active_enemies:
		if is_instance_valid(enemy) and is_node_valid(enemy):
			valid_enemies.append(enemy)
		else:
			current_enemy_count = max(0, current_enemy_count - 1)
	
	active_enemies = valid_enemies

func is_node_valid(node: Node) -> bool:
	return node and node.is_inside_tree()

func _on_enemy_died(enemy: Node) -> void:
	# Remove from tracking
	if active_enemies.has(enemy):
		active_enemies.erase(enemy)
		current_enemy_count = max(0, current_enemy_count - 1)
	
	# Respawn if enabled
	if respawn_on_death and is_active:
		# Wait a bit before respawning
		await get_tree().create_timer(randf_range(spawn_interval_min, spawn_interval_max)).timeout
		if current_enemy_count < max_enemies:
			spawn_enemy()

# ============================================
# CONTROL FUNCTIONS
# ============================================

func activate() -> void:
	is_active = true
	set_next_spawn_time()
	spawn_timer = 0.0

func deactivate() -> void:
	is_active = false

func clear_all_enemies() -> void:
	# Remove all tracked enemies
	for enemy in active_enemies:
		if is_instance_valid(enemy):
			enemy.queue_free()
	
	active_enemies.clear()
	current_enemy_count = 0

func get_enemy_count() -> int:
	return current_enemy_count

func set_max_enemies(count: int) -> void:
	max_enemies = count
	# If we're over the new max, don't spawn more until count drops


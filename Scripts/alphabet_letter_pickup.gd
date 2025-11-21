extends Area2D

# ============================================
# CONFIGURATION
# ============================================

## The letter this pickup represents
@export var letter: String = "A"

## Whether to use a random letter instead
@export var random_letter: bool = false

## Pickup range - how close player needs to be
@export var pickup_range: float = 30.0

## Whether item is automatically collected when in range
@export var auto_pickup: bool = true

## Attraction speed when player is nearby (0 = no attraction)
@export var attraction_speed: float = 100.0

## Attraction range - distance at which item is attracted to player
@export var attraction_range: float = 50.0

## Lifetime in seconds before item despawns (-1 = never despawn)
@export var lifetime: float = 30.0

## Whether item bobs up and down
@export var bob_enabled: bool = true

## Bob speed
@export var bob_speed: float = 2.0

## Bob amplitude (how far it moves)
@export var bob_amplitude: float = 10.0

# ============================================
# INTERNAL VARIABLES
# ============================================

var is_collected: bool = false
var player: CharacterBody2D = null
var start_position: Vector2
var bob_offset: float = 0.0
var lifetime_timer: float = 0.0

@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")
@onready var sprite: Sprite2D = get_node_or_null("Sprite2D")
@onready var animated_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	start_position = global_position
	
	# Set random letter if enabled
	if random_letter:
		letter = get_random_letter()
	
	# Ensure letter is uppercase
	letter = letter.to_upper()
	
	# Connect area signals
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	
	# Add to pickup group
	add_to_group("pickup")
	add_to_group("alphabet_letter")
	
	# Set up sprite if available
	update_visual()

func _physics_process(delta: float) -> void:
	if is_collected:
		return
	
	# Update lifetime
	if lifetime > 0:
		lifetime_timer += delta
		if lifetime_timer >= lifetime:
			despawn()
			return
	
	# Find player if not found
	if not player:
		find_player()
	
	# Handle attraction to player
	if player and auto_pickup:
		var distance_to_player = global_position.distance_to(player.global_position)
		
		if distance_to_player <= attraction_range and attraction_speed > 0:
			# Move towards player
			var direction = (player.global_position - global_position).normalized()
			global_position += direction * attraction_speed * delta
		elif distance_to_player <= pickup_range:
			# Close enough to collect
			collect(player)
	
	# Handle bobbing animation
	if bob_enabled:
		bob_offset += bob_speed * delta
		var bob_y = sin(bob_offset) * bob_amplitude
		if sprite:
			sprite.position.y = bob_y
		elif animated_sprite:
			animated_sprite.position.y = bob_y

# ============================================
# COLLECTION
# ============================================

func collect(collector: Node) -> void:
	if is_collected:
		return
	
	is_collected = true
	
	# Add to player inventory
	if collector.has_method("add_letter"):
		collector.add_letter(letter)
	
	# Play collection effect
	play_collection_effect()
	
	# Remove from scene
	queue_free()

func _on_body_entered(body: Node) -> void:
	if body.has_method("add_letter") and auto_pickup:
		collect(body)

func _on_area_entered(area: Area2D) -> void:
	var parent = area.get_parent()
	if parent and parent.has_method("add_letter") and auto_pickup:
		collect(parent)

# ============================================
# UTILITY FUNCTIONS
# ============================================

func get_letter() -> String:
	return letter

func set_letter(new_letter: String) -> void:
	letter = new_letter.to_upper()
	update_visual()

func find_player() -> void:
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		player = players[0] as CharacterBody2D

func get_random_letter() -> String:
	# Returns a random uppercase letter A-Z
	return char(randi() % 26 + 65)  # 65 is ASCII for 'A', 90 is 'Z'

func update_visual() -> void:
	# Update sprite or text to show the letter
	# You can customize this based on your visual setup
	if sprite:
		# If using a sprite, you might want to change texture based on letter
		pass
	elif animated_sprite:
		# If using animated sprite, you might want to play letter-specific animation
		pass

func despawn() -> void:
	# Play despawn effect if available
	queue_free()


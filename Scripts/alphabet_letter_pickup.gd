extends Area2D

# ============================================
# CONFIGURATION
# ============================================

## The letter this pickup represents
@export var letter: String = "A"

## Whether to use a random letter instead
@export var random_letter: bool = false

## Possible letters to choose from (loot table from enemy config)
## If set, will randomly select from this array instead of using letter directly
@export var possible_letters: Array[String] = []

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

## Pickup delay in seconds - time before item can be collected (0 = no delay)
@export var pickup_delay: float = 0.5

# ============================================
# INTERNAL VARIABLES
# ============================================

var is_collected: bool = false
var player: CharacterBody2D = null
var start_position: Vector2
var bob_offset: float = 0.0
var lifetime_timer: float = 0.0
var pickup_delay_timer: float = 0.0

@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")
@onready var label: Label = get_node_or_null("BackgroundSprite/Label")
@onready var background_sprite: Sprite2D = get_node_or_null("BackgroundSprite")

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	start_position = global_position
	
	# If possible_letters is set, randomly select from loot table
	if possible_letters.size() > 0:
		letter = possible_letters[randi() % possible_letters.size()].to_upper()
	# Otherwise, set random letter if enabled
	elif random_letter:
		letter = get_random_letter()
	
	# Ensure letter is uppercase
	letter = letter.to_upper()
	
	# Connect area signals
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	
	# Add to pickup group
	add_to_group("pickup")
	add_to_group("alphabet_letter")
	
	# Set up label if available
	update_visual()

func _physics_process(delta: float) -> void:
	if is_collected:
		return
	
	# Update pickup delay timer
	if pickup_delay > 0:
		pickup_delay_timer += delta
	
	# Update lifetime
	if lifetime > 0:
		lifetime_timer += delta
		if lifetime_timer >= lifetime:
			despawn()
			return
	
	# Find player if not found
	if not player:
		find_player()
	
	# Handle attraction to player (only if pickup delay has passed)
	if player and auto_pickup and pickup_delay_timer >= pickup_delay:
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
		if background_sprite:
			background_sprite.position.y = bob_y

# ============================================
# COLLECTION
# ============================================

func collect(collector: Node) -> void:
	if is_collected:
		return
	
	# Check if pickup delay has passed
	if pickup_delay > 0 and pickup_delay_timer < pickup_delay:
		return
	
	is_collected = true
	
	# Add to player inventory
	if collector.has_method("add_letter"):
		collector.add_letter(letter)
	
	# Play collection effect
	# play_collection_effect()
	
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

func set_possible_letters(letters: Array[String]) -> void:
	possible_letters = letters.duplicate()
	# If possible_letters is set, randomly select from it
	if possible_letters.size() > 0:
		letter = possible_letters[randi() % possible_letters.size()].to_upper()
	else:
		# If no loot table, use random letter
		random_letter = true
		letter = get_random_letter()
	
	# Ensure letter is uppercase
	letter = letter.to_upper()
	
	# Update visual (will be called again in _ready, but this ensures it updates if called early)
	update_visual()

func find_player() -> void:
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		player = players[0] as CharacterBody2D

func get_random_letter() -> String:
	# Returns a random uppercase letter A-Z
	return char(randi() % 26 + 65)  # 65 is ASCII for 'A', 90 is 'Z'

func update_visual() -> void:
	# Update label text to show the letter
	# Try to get label if not already cached (in case called before _ready)
	if not label:
		label = get_node_or_null("BackgroundSprite/Label")
	
	if label:
		label.text = letter

func despawn() -> void:
	# Play despawn effect if available
	queue_free()

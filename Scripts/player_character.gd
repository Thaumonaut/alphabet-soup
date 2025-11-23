extends CharacterBody2D

# ============================================
# MOVEMENT CONFIGURATION
# ============================================

@export var SPEED: float = 100.0
@export var Accel: float = 1200.0

enum direction {LEFT, RIGHT, UP, DOWN}
enum animation_state {IDLE, WALK, ATTACK}

var current_anim_state = animation_state.IDLE
var last_direction = direction.DOWN
var attack_animation_finished = false
var attack_speed_modifier = 0.0

@onready var anim = $AnimatedSprite2D

# ============================================
# HEALTH SYSTEM
# ============================================

## Maximum health
@export var max_health: int = 100

## Current health
var health: int = 100

## Invincibility duration after taking damage (seconds)
@export var invincibility_duration: float = 1.0

var is_invincible: bool = false
var invincibility_timer: float = 0.0

## Signal emitted when health changes
signal health_changed(current_health: int, max_health: int)

## Signal emitted when player dies
signal player_died

# ============================================
# INVENTORY SYSTEM
# ============================================

## Dictionary to store alphabet letters: {"A": 3, "B": 1, ...}
var inventory: Dictionary = {}

## Signal emitted when inventory changes
signal inventory_changed(letter: String, count: int)

## Signal emitted when a letter is added
signal letter_added(letter: String, count: int)

# ============================================
# POINTS SYSTEM
# ============================================

## Player's current score/points
var points: int = 0

## Set of words that have already been used (lowercase)
var used_words: Dictionary = {}  # word -> true

## Signal emitted when points change
signal points_changed(new_points: int)

## Add points to player's score for a word
## Returns the points actually awarded (0 if word was already used)
func add_points_for_word(word: String, amount: int) -> int:
	var word_lower = word.to_lower()
	
	# Check if word was already used
	if used_words.has(word_lower):
		print("Word '%s' already used - no points awarded" % word)
		return 0
	
	# Mark word as used and award points
	used_words[word_lower] = true
	points += amount
	points_changed.emit(points)
	print("Points: ", points, " (+", amount, " for word: ", word, ")")
	return amount

## Add points to player's score (legacy method, doesn't track words)
func add_points(amount: int) -> void:
	points += amount
	points_changed.emit(points)
	print("Points: ", points, " (+", amount, ")")

## Check if a word has already been used
func is_word_used(word: String) -> bool:
	return used_words.has(word.to_lower())

## Get current points
func get_points() -> int:
	return points

## Get list of used words
func get_used_words() -> Array:
	return used_words.keys()

## Get total count of all letters in inventory
func get_total_letter_count() -> int:
	var total = 0
	for count in inventory.values():
		total += count
	return total

## Get count of a specific letter
func get_letter_count(letter: String) -> int:
	return inventory.get(letter.to_upper(), 0)

## Add a letter to inventory
func add_letter(letter: String) -> void:
	var upper_letter = letter.to_upper()
	if upper_letter.length() == 1:
		inventory[upper_letter] = inventory.get(upper_letter, 0) + 1
		var count = inventory[upper_letter]
		inventory_changed.emit(upper_letter, count)
		letter_added.emit(upper_letter, count)
		print("Collected letter: ", upper_letter, " (Total: ", count, ")")

## Remove a letter from inventory (returns true if successful)
func remove_letter(letter: String, amount: int = 1) -> bool:
	var upper_letter = letter.to_upper()
	if inventory.get(upper_letter, 0) >= amount:
		inventory[upper_letter] = inventory[upper_letter] - amount
		if inventory[upper_letter] <= 0:
			inventory.erase(upper_letter)
		inventory_changed.emit(upper_letter, inventory.get(upper_letter, 0))
		return true
	return false

## Check if player has enough of a specific letter
func has_letter(letter: String, amount: int = 1) -> bool:
	return get_letter_count(letter) >= amount

## Get all letters in inventory as a formatted string
func get_inventory_string() -> String:
	if inventory.is_empty():
		return "Inventory: Empty"
	
	var items: Array[String] = []
	for letter in inventory.keys():
		items.append(letter + ": " + str(inventory[letter]))
	
	return "Inventory: " + ", ".join(items)

# ============================================
# PICKUP DETECTION
# ============================================

## Pickup detection range
@export var pickup_range: float = 30.0

## Optional: Reference to pickup detection area
@onready var pickup_area: Area2D = get_node_or_null("PickupArea")

## Attack damage
@export var attack_damage: int = 10

## Attack range
@export var attack_range: float = 50.0

## Attack cooldown in seconds
@export var attack_cooldown: float = 0.5

var attack_timer: float = 0.0
var mouse_capture_cooldown: float = 0.0  # Cooldown after mouse capture to prevent immediate attacks
var mouse_capture_cooldown_duration: float = 0.2  # Duration of cooldown
var mouse_should_be_captured: bool = true  # Whether mouse should be captured (can be toggled with Escape)
var previous_mouse_pressed: bool = false  # Track previous frame's mouse state

## Optional: Reference to ShapeCast2D for attacks
@onready var attack_shape_cast: ShapeCast2D = get_node_or_null("AttackShapeCast")

func _ready() -> void:
	anim.animation_finished.connect(_on_animation_finished)
	
	# Initialize health
	health = max_health
	health_changed.emit(health, max_health)
	
	# Set up pickup area if it exists
	if pickup_area:
		pickup_area.body_entered.connect(_on_pickup_area_entered)
		pickup_area.area_entered.connect(_on_pickup_area_entered)
	
	# Add player to group for enemy detection
	add_to_group("player")
	
	# Capture mouse when game starts (if not in altar menu)
	_capture_mouse_if_needed()

func _physics_process(delta: float) -> void:
	# Update timers
	if is_invincible:
		invincibility_timer -= delta
		if invincibility_timer <= 0.0:
			is_invincible = false
	
	attack_timer = max(0.0, attack_timer - delta)
	
	# Update mouse capture cooldown
	if mouse_capture_cooldown > 0.0:
		mouse_capture_cooldown -= delta
		if mouse_capture_cooldown < 0.0:
			mouse_capture_cooldown = 0.0
	
	# Check for mouse click to recapture (when mouse is not captured)
	if not _is_mouse_captured():
		var tree = get_tree()
		if tree and not tree.paused:
			# Check for mouse button press transition (wasn't pressed, now is)
			var current_mouse_pressed = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			if current_mouse_pressed and not previous_mouse_pressed:
				print("Mouse button just pressed - enabling mouse capture")
				_enable_mouse_capture()
			previous_mouse_pressed = current_mouse_pressed
		else:
			previous_mouse_pressed = false
	else:
		previous_mouse_pressed = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	
	# Ensure mouse is captured when not in altar menu
	_capture_mouse_if_needed()
	
	var move_input = Input.get_vector("Left", "Right", "Up", "Down")
	
	# Handle state transitions
	if current_anim_state == animation_state.ATTACK:
		# Check if attack animation has finished
		if attack_animation_finished:
			attack_animation_finished = false
			# After attack, check if still moving to decide next state
			current_anim_state = animation_state.WALK if move_input else animation_state.IDLE
	elif Input.is_action_just_pressed("Attack") and current_anim_state != animation_state.ATTACK and attack_timer <= 0.0:
		# Only allow attacks if mouse is captured
		if not _is_mouse_captured():
			return
		
		# Check if mouse capture cooldown is active (prevent immediate attacks after capture)
		if mouse_capture_cooldown > 0.0:
			return
		
		# Check if altar UI is open (prevent attacks when menu is open)
		var tree = get_tree()
		if tree and tree.paused:
			return
		
		current_anim_state = animation_state.ATTACK
		attack_animation_finished = false
		attack_timer = attack_cooldown
		attack(last_direction)
	elif current_anim_state != animation_state.ATTACK:
		if move_input:
			current_anim_state = animation_state.WALK
		else:
			current_anim_state = animation_state.IDLE

	# Handle movement and animations based on state
	match current_anim_state:
		animation_state.IDLE:
			play_idle_animation(last_direction)
			velocity = Vector2(move_toward(velocity.x, 0, delta * Accel), move_toward(velocity.y, 0, delta * Accel))
		animation_state.WALK:
			if move_input:
				velocity = Vector2(move_toward(velocity.x, move_input.x * SPEED, delta * Accel), move_toward(velocity.y, move_input.y * SPEED, delta * Accel))
				last_direction = direction.DOWN if move_input.y > 0 else direction.UP if move_input.y < 0 else direction.RIGHT if move_input.x > 0 else direction.LEFT
				play_walk_animation(last_direction)
			else:
				velocity = Vector2(move_toward(velocity.x, 0, delta * Accel), move_toward(velocity.y, 0, delta * Accel))
		animation_state.ATTACK:
			# Allow movement at half speed during attack
			if move_input:
				var attack_speed = SPEED * attack_speed_modifier
				velocity = Vector2(move_toward(velocity.x, move_input.x * attack_speed, delta * Accel), move_toward(velocity.y, move_input.y * attack_speed, delta * Accel))
				last_direction = direction.DOWN if move_input.y > 0 else direction.UP if move_input.y < 0 else direction.RIGHT if move_input.x > 0 else direction.LEFT
			else:
				velocity = Vector2(move_toward(velocity.x, 0, delta * Accel), move_toward(velocity.y, 0, delta * Accel))
		
	move_and_slide()

func _input(event: InputEvent) -> void:
	# Handle Escape key to release mouse (when not paused)
	if event.is_action_pressed("ui_cancel") and not get_tree().paused:
		_release_mouse()
		get_viewport().set_input_as_handled()
		return
	
	# Handle mouse click to recapture (when mouse is not captured and not paused)
	if event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var tree = get_tree()
			if tree and not tree.paused and not _is_mouse_captured():
				print("Mouse click detected in _input - enabling mouse capture")
				_enable_mouse_capture()
				# Don't set input as handled - let the click go through if needed
				return

func _unhandled_input(event: InputEvent) -> void:
	# Also check unhandled input for mouse clicks (in case _input didn't catch it)
	if event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var tree = get_tree()
			if tree and not tree.paused and not _is_mouse_captured():
				print("Mouse click detected in _unhandled_input - enabling mouse capture")
				_enable_mouse_capture()

func _on_animation_finished() -> void:
	# Only mark attack as finished if we're in attack state and it's an attack animation
	if current_anim_state == animation_state.ATTACK:
		var attack_anim_names = ["Attack_Side", "Attack_Up", "Attack_Down"]
		if anim.animation in attack_anim_names:
			attack_animation_finished = true
	
func play_idle_animation(dir: direction) -> void:
	match dir:
		direction.LEFT:
			anim.flip_h = true
			anim.play("Idle_Side")
		direction.RIGHT:
			anim.flip_h = false
			anim.play("Idle_Side")
		direction.UP:
			anim.play("Idle_Up")
		direction.DOWN:
			anim.play("Idle_Down")

func play_walk_animation(dir: direction) -> void:
	match dir:
		direction.LEFT:
			anim.flip_h = true
			anim.play("Walk_Side")
		direction.RIGHT:
			anim.flip_h = false
			anim.play("Walk_Side")
		direction.UP:
			anim.play("Walk_Up")
		direction.DOWN:
			anim.play("Walk_Down")

func attack(dir: direction) -> void:
	# Play attack animation
	match dir:
		direction.LEFT:
			anim.flip_h = true
			anim.play("Attack_Side")
		direction.RIGHT:
			anim.flip_h = false
			anim.play("Attack_Side")
		direction.UP:
			anim.play("Attack_Up")
		direction.DOWN:
			anim.play("Attack_Down")
	
	# Perform attack using ShapeCast2D
	perform_attack(dir)

func perform_attack(dir: direction) -> void:
	# Get attack direction vector
	var attack_dir: Vector2
	match dir:
		direction.LEFT:
			attack_dir = Vector2(-1, 0)
		direction.RIGHT:
			attack_dir = Vector2(1, 0)
		direction.UP:
			attack_dir = Vector2(0, -1)
		direction.DOWN:
			attack_dir = Vector2(0, 1)
	
	# Use ShapeCast2D if available
	if attack_shape_cast:
		# Position and orient the shape cast
		attack_shape_cast.global_position = global_position
		attack_shape_cast.target_position = attack_dir * attack_range
		attack_shape_cast.force_shapecast_update()
		
		# Check for collisions
		if attack_shape_cast.is_colliding():
			var hit_enemies = []
			for i in range(attack_shape_cast.get_collision_count()):
				var collider = attack_shape_cast.get_collider(i)
				if collider and collider != self and collider not in hit_enemies:
					hit_enemies.append(collider)
					# Check if it's an enemy
					if collider.has_method("take_damage"):
						print("Player hit enemy: ", collider.get("enemy_name") if "enemy_name" in collider else "Unknown")
						collider.take_damage(attack_damage)
					elif collider.is_in_group("enemy"):
						if collider.has_method("take_damage"):
							print("Player hit enemy: ", collider.get("enemy_name") if "enemy_name" in collider else "Unknown")
							collider.take_damage(attack_damage)
	else:
		# Fallback: Use PhysicsDirectSpaceState2D query
		var space_state = get_world_2d().direct_space_state
		var query = PhysicsShapeQueryParameters2D.new()
		
		# Create a rectangle shape for the attack
		var rect = RectangleShape2D.new()
		rect.size = Vector2(attack_range, 20) if abs(attack_dir.x) > abs(attack_dir.y) else Vector2(20, attack_range)
		
		query.shape = rect
		
		# Position the query based on direction
		var query_pos = global_position + attack_dir * (attack_range / 2)
		var rotation = 0.0
		if attack_dir.x != 0:
			rotation = 0.0  # Horizontal
		else:
			rotation = PI / 2 if attack_dir.y > 0 else -PI / 2  # Vertical
		
		query.transform = Transform2D(rotation, query_pos)
		query.collision_mask = 0xFFFFFFFF  # Check all layers
		query.exclude = [self]  # Exclude self
		
		var results = space_state.intersect_shape(query)
		var hit_enemies = []
		
		for result in results:
			var collider = result.collider
			if collider and collider != self:
				# Only hit each enemy once
				if collider not in hit_enemies:
					hit_enemies.append(collider)
					if collider.has_method("take_damage"):
						print("Player hit enemy: ", collider.get("enemy_name") if "enemy_name" in collider else "Unknown")
						collider.take_damage(attack_damage)
					elif collider.is_in_group("enemy"):
						if collider.has_method("take_damage"):
							print("Player hit enemy: ", collider.get("enemy_name") if "enemy_name" in collider else "Unknown")
							collider.take_damage(attack_damage)

# ============================================
# HEALTH AND DAMAGE
# ============================================

func take_damage(amount: int) -> void:
	if is_invincible:
		return
	
	health -= amount
	health = max(0, health)
	health_changed.emit(health, max_health)
	
	# Start invincibility period
	is_invincible = true
	invincibility_timer = invincibility_duration
	
	# Visual feedback (you can add flash effect here)
	if anim:
		modulate = Color(1, 0.5, 0.5, 1)  # Red tint
		await get_tree().create_timer(0.1).timeout
		modulate = Color.WHITE
	
	if health <= 0:
		die()

func die() -> void:
	player_died.emit()
	
	# Play death animation if available
	if anim and anim.has_animation("death"):
		anim.play("death")
		await anim.animation_finished
	
	# Handle death (respawn, game over, etc.)
	print("Player died!")
	# You can add respawn logic or game over screen here

func heal(amount: int) -> void:
	health = min(health + amount, max_health)
	health_changed.emit(health, max_health)

func get_health_percentage() -> float:
	if max_health <= 0:
		return 0.0
	return float(health) / float(max_health)

# ============================================
# PICKUP COLLECTION
# ============================================

func _on_pickup_area_entered(body_or_area: Node) -> void:
	if body_or_area.has_method("collect"):
		body_or_area.collect(self)

func collect_item(item: Node) -> void:
	# Called by pickup items when they want to be collected
	if item.has_method("get_letter"):
		var letter = item.get_letter()
		add_letter(letter)
		item.queue_free()

func _is_mouse_captured() -> bool:
	# Check if mouse is captured
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func _capture_mouse_if_needed() -> void:
	# Only capture mouse if game is not paused (altar menu not open) and mouse should be captured
	var tree = get_tree()
	if not tree or tree.paused:
		return
	
	if not mouse_should_be_captured:
		return
	
	var viewport = get_viewport()
	if not viewport:
		return
	
	# Capture mouse if not already captured
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		# Start cooldown to prevent immediate attacks
		mouse_capture_cooldown = mouse_capture_cooldown_duration

func _recapture_mouse_if_needed() -> void:
	# Recapture mouse if it should be captured but isn't
	if mouse_should_be_captured and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		var tree = get_tree()
		if tree and not tree.paused:
			print("Recapturing mouse")
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			# Start cooldown to prevent immediate attacks
			mouse_capture_cooldown = mouse_capture_cooldown_duration

func _release_mouse() -> void:
	# Release mouse capture
	mouse_should_be_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("Mouse released - click to recapture")

func _enable_mouse_capture() -> void:
	# Enable mouse capture (call this when clicking to recapture or when altar closes)
	mouse_should_be_captured = true
	_recapture_mouse_if_needed()

# Manual pickup check (for items that don't use Area2D)
func check_nearby_pickups() -> void:
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	
	# Create a circle shape for pickup detection
	var circle = CircleShape2D.new()
	circle.radius = pickup_range
	query.shape = circle
	query.transform = Transform2D(0, global_position)
	query.collision_mask = 0xFFFFFFFF  # Check all layers
	
	var results = space_state.intersect_shape(query)
	for result in results:
		var collider = result.collider
		if collider and collider.has_method("collect"):
			collider.collect(self)

extends Control

# ============================================
# UI REFERENCES
# ============================================

## Reference to health label/bar
@onready var health_label: Label = get_node_or_null("HealthLabel")
@onready var health_bar: ProgressBar = get_node_or_null("HealthBar")

## Reference to inventory label
@onready var inventory_label: Label = get_node_or_null("InventoryLabel")
@onready var inventory_container: HBoxContainer = get_node_or_null("InventoryContainer")

## Reference to points label
@onready var points_label: Label = get_node_or_null("PointsLabel")

## Reference to player
var player: CharacterBody2D = null

## Whether to show full inventory or just count
@export var show_full_inventory: bool = true

## Maximum letters to display before showing "and X more"
@export var max_displayed_letters: int = 10

## Letter pickup scene for displaying letters (same visual as pickups)
@export var letter_pickup_scene: PackedScene = null

## Dictionary to track letter displays: letter -> Control node
var letter_displays: Dictionary = {}

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	# Load letter pickup scene if not set
	if not letter_pickup_scene:
		letter_pickup_scene = load("res://Scenes/letter_pickup.tscn")
	
	# Find player and connect signals
	find_player()

func _process(_delta: float) -> void:
	# Find player if not found yet
	if not player:
		find_player()

# ============================================
# PLAYER FINDING
# ============================================

func find_player() -> void:
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		var new_player = players[0] as CharacterBody2D
		if new_player and new_player != player:
			# Disconnect from old player if exists
			if player:
				if player.has_signal("health_changed") and player.health_changed.is_connected(_on_health_changed):
					player.health_changed.disconnect(_on_health_changed)
				if player.has_signal("inventory_changed") and player.inventory_changed.is_connected(_on_inventory_changed):
					player.inventory_changed.disconnect(_on_inventory_changed)
				if player.has_signal("points_changed") and player.points_changed.is_connected(_on_points_changed):
					player.points_changed.disconnect(_on_points_changed)
			
			# Set new player
			player = new_player
			
			# Connect signals (only if not already connected)
			if player.has_signal("health_changed"):
				if not player.health_changed.is_connected(_on_health_changed):
					player.health_changed.connect(_on_health_changed)
			if player.has_signal("inventory_changed"):
				if not player.inventory_changed.is_connected(_on_inventory_changed):
					player.inventory_changed.connect(_on_inventory_changed)
			if player.has_signal("points_changed"):
				if not player.points_changed.is_connected(_on_points_changed):
					player.points_changed.connect(_on_points_changed)
			
			# Initial update
			update_health_display()
			update_inventory_display()
			update_points_display()

# ============================================
# HEALTH DISPLAY
# ============================================

func _on_health_changed(current: int, max_health: int) -> void:
	update_health_display(current, max_health)

func update_health_display(current: int = -1, max_health: int = -1) -> void:
	if not player:
		return
	
	if current == -1:
		var health_value = player.get("health")
		current = health_value if health_value != null else 0
	if max_health == -1:
		var max_health_value = player.get("max_health")
		max_health = max_health_value if max_health_value != null else 100
	
	# Update health bar
	if health_bar:
		health_bar.max_value = max_health
		health_bar.value = current
	
	# Update health label
	if health_label:
		health_label.text = "Health: %d / %d" % [current, max_health]

# ============================================
# INVENTORY DISPLAY
# ============================================

func _on_inventory_changed(_letter: String, _count: int) -> void:
	update_inventory_display()

func update_inventory_display() -> void:
	if not player:
		return
	
	# Check if inventory property exists
	if not player.get("inventory") is Dictionary:
		return
	
	var inventory = player.get("inventory") as Dictionary
	
	# Update inventory label (for text summary)
	if inventory_label:
		if show_full_inventory:
			var items: Array[String] = []
			var letter_count = 0
			
			# Sort letters alphabetically
			var sorted_letters = inventory.keys()
			sorted_letters.sort()
			
			for letter in sorted_letters:
				var count = inventory[letter]
				items.append("%s: %d" % [letter, count])
				letter_count += 1
				
				# Limit display
				if letter_count >= max_displayed_letters:
					var remaining = sorted_letters.size() - letter_count
					if remaining > 0:
						items.append("... and %d more" % remaining)
					break
			
			inventory_label.text = "Letters: " + ", ".join(items)
		else:
			# Just show total count
			var total = 0
			for count in inventory.values():
				total += count
			inventory_label.text = "Letters: %d total" % total
	
	# Update letter displays in inventory container
	_update_letter_displays(inventory)

func _update_letter_displays(inventory: Dictionary) -> void:
	if not inventory_container:
		return
	
	# Get current letters in inventory
	var current_letters = inventory.keys()
	
	# Remove displays for letters no longer in inventory
	var letters_to_remove = []
	for letter in letter_displays.keys():
		if letter not in current_letters or inventory.get(letter, 0) <= 0:
			letters_to_remove.append(letter)
	
	for letter in letters_to_remove:
		var display = letter_displays[letter]
		if display and is_instance_valid(display):
			display.queue_free()
		letter_displays.erase(letter)
	
	# Sort letters alphabetically
	var sorted_letters = current_letters.duplicate()
	sorted_letters.sort()
	
	# Create or update displays for each letter
	for letter in sorted_letters:
		var count = inventory.get(letter, 0)
		if count <= 0:
			continue
		
		# Create display if it doesn't exist
		if not letter_displays.has(letter):
			var display = _create_letter_display(letter, count)
			if display:
				inventory_container.add_child(display)
				letter_displays[letter] = display
		else:
			# Update existing display
			_update_letter_count(letter, count)

func _create_letter_display(letter: String, count: int) -> Control:
	if not letter_pickup_scene:
		return _create_simple_letter_display(letter, count)
	
	# Create a container for the letter and count
	var container = HBoxContainer.new()
	container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	container.add_theme_constant_override("separation", 8)
	
	# Instantiate the letter_pickup scene to extract its visual structure
	var pickup_instance = letter_pickup_scene.instantiate()
	if not pickup_instance:
		return _create_simple_letter_display(letter, count)
	
	# Clean up the instance (we only need the visual structure)
	pickup_instance.queue_free()
	
	# Create a Control node to hold the display (UI version of the pickup)
	var display = Control.new()
	display.custom_minimum_size = Vector2(80, 80)  # Larger size to ensure visibility
	display.size = Vector2(80, 80)  # Set explicit size
	display.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	# Load the letter tablet texture (same as letter_pickup scene)
	var texture = load("res://Assets/Letter Tablet.png")
	if not texture:
		return _create_simple_letter_display(letter, count)
	
	# Create TextureRect for background (UI version of BackgroundSprite)
	var texture_rect = TextureRect.new()
	texture_rect.texture = texture
	texture_rect.expand_mode = TextureRect.EXPAND_FIT_WIDTH
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.anchors_preset = Control.PRESET_FULL_RECT
	texture_rect.offset_left = 0
	texture_rect.offset_top = 0
	texture_rect.offset_right = 0
	texture_rect.offset_bottom = 0
	texture_rect.custom_minimum_size = Vector2(80, 80)
	texture_rect.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	display.add_child(texture_rect)
	
	# Create Label for letter (matching letter_pickup scene settings exactly)
	var letter_label = Label.new()
	letter_label.text = letter
	letter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Match the exact anchor setup from letter_pickup scene (PRESET_CENTER = 8)
	letter_label.anchors_preset = Control.PRESET_CENTER
	letter_label.anchor_left = 0.5
	letter_label.anchor_top = 0.5
	letter_label.anchor_right = 0.5
	letter_label.anchor_bottom = 0.5
	# Match the offsets from the scene (scaled for 80x80 size vs original)
	# Original offsets were for a larger sprite, adjust proportionally
	letter_label.offset_left = -40
	letter_label.offset_top = -40
	letter_label.offset_right = 40
	letter_label.offset_bottom = 40
	# Match font settings from letter_pickup scene (LabelSettings)
	letter_label.add_theme_font_size_override("font_size", 24)
	letter_label.add_theme_color_override("font_color", Color(7.70092e-06, 0.86556727, 0.9400609, 1))
	letter_label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	texture_rect.add_child(letter_label)
	
	# Create count label
	var count_label = Label.new()
	count_label.text = "x%d" % count
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_label.add_theme_font_size_override("font_size", 16)
	count_label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	# Add to container
	container.add_child(display)
	container.add_child(count_label)
	
	return container

func _create_simple_letter_display(letter: String, count: int) -> Control:
	# Fallback display if scene loading fails
	var container = HBoxContainer.new()
	container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	var display = Control.new()
	display.custom_minimum_size = Vector2(80, 80)
	display.size = Vector2(80, 80)  # Set explicit size
	display.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	# Create TextureRect with letter tablet texture
	var texture_rect = TextureRect.new()
	var texture = load("res://Assets/Letter Tablet.png")
	if texture:
		texture_rect.texture = texture
	texture_rect.expand_mode = TextureRect.EXPAND_FIT_WIDTH
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.anchors_preset = Control.PRESET_FULL_RECT
	texture_rect.offset_left = 0
	texture_rect.offset_top = 0
	texture_rect.offset_right = 0
	texture_rect.offset_bottom = 0
	texture_rect.custom_minimum_size = Vector2(80, 80)
	texture_rect.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	display.add_child(texture_rect)
	
	# Create Label for letter (matching letter_pickup scene settings exactly)
	var letter_label = Label.new()
	letter_label.text = letter
	letter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Match the exact anchor setup from letter_pickup scene (PRESET_CENTER = 8)
	letter_label.anchors_preset = Control.PRESET_CENTER
	letter_label.anchor_left = 0.5
	letter_label.anchor_top = 0.5
	letter_label.anchor_right = 0.5
	letter_label.anchor_bottom = 0.5
	# Match the offsets from the scene (scaled for 80x80 size vs original)
	# Original offsets were for a larger sprite, adjust proportionally
	letter_label.offset_left = -40
	letter_label.offset_top = -40
	letter_label.offset_right = 40
	letter_label.offset_bottom = 40
	letter_label.add_theme_font_size_override("font_size", 24)
	letter_label.add_theme_color_override("font_color", Color(7.70092e-06, 0.86556727, 0.9400609, 1))
	letter_label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	texture_rect.add_child(letter_label)
	
	# Create count label
	var count_label = Label.new()
	count_label.text = "x%d" % count
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_label.add_theme_font_size_override("font_size", 16)
	count_label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	container.add_child(display)
	container.add_child(count_label)
	
	return container

func _update_letter_count(letter: String, count: int) -> void:
	if not letter_displays.has(letter):
		return
	
	var display = letter_displays[letter]
	if not display or not is_instance_valid(display):
		letter_displays.erase(letter)
		return
	
	# Find and update count label
	if display is HBoxContainer:
		var children = display.get_children()
		if children.size() >= 2:
			var count_label = children[1] as Label
			if count_label:
				count_label.text = "x%d" % count

# ============================================
# POINTS DISPLAY
# ============================================

func _on_points_changed(new_points: int) -> void:
	update_points_display(new_points)

func update_points_display(points_value: int = -1) -> void:
	if not player:
		return
	
	if points_value == -1:
		if player.has_method("get_points"):
			points_value = player.get_points()
		else:
			points_value = 0
	
	# Update points label
	if points_label:
		points_label.text = "Points: %d" % points_value

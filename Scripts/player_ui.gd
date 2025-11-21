extends Control

# ============================================
# UI REFERENCES
# ============================================

## Reference to health label/bar
@onready var health_label: Label = get_node_or_null("HealthLabel")
@onready var health_bar: ProgressBar = get_node_or_null("HealthBar")

## Reference to inventory label
@onready var inventory_label: Label = get_node_or_null("InventoryLabel")
@onready var inventory_container: VBoxContainer = get_node_or_null("InventoryContainer")

## Reference to player
var player: CharacterBody2D = null

## Whether to show full inventory or just count
@export var show_full_inventory: bool = true

## Maximum letters to display before showing "and X more"
@export var max_displayed_letters: int = 10

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	# Find player
	find_player()
	
	# Connect to player signals if found
	if player:
		if player.has_signal("health_changed"):
			player.health_changed.connect(_on_health_changed)
		if player.has_signal("inventory_changed"):
			player.inventory_changed.connect(_on_inventory_changed)
		
		# Update UI immediately
		update_health_display()
		update_inventory_display()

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
		player = players[0] as CharacterBody2D
		if player:
			# Connect signals
			if player.has_signal("health_changed"):
				player.health_changed.connect(_on_health_changed)
			if player.has_signal("inventory_changed"):
				player.inventory_changed.connect(_on_inventory_changed)
			
			# Initial update
			update_health_display()
			update_inventory_display()

# ============================================
# HEALTH DISPLAY
# ============================================

func _on_health_changed(current: int, max_health: int) -> void:
	update_health_display(current, max_health)

func update_health_display(current: int = -1, max_health: int = -1) -> void:
	if not player:
		return
	
	if current == -1:
		current = player.health if player.has("health") else 0
	if max_health == -1:
		max_health = player.max_health if player.has("max_health") else 100
	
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

func _on_inventory_changed(letter: String, count: int) -> void:
	update_inventory_display()

func update_inventory_display() -> void:
	if not player or not player.has("inventory"):
		return
	
	var inventory = player.inventory
	
	# Update inventory label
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
	
	# Update inventory container (if using individual labels)
	if inventory_container:
		# Clear existing children
		for child in inventory_container.get_children():
			child.queue_free()
		
		# Create labels for each letter
		var sorted_letters = inventory.keys()
		sorted_letters.sort()
		
		for letter in sorted_letters:
			var count = inventory[letter]
			var label = Label.new()
			label.text = "%s: %d" % [letter, count]
			inventory_container.add_child(label)


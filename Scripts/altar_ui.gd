extends CanvasLayer

# ============================================
# UI REFERENCES
# ============================================

@onready var panel: Control = get_node_or_null("Panel")
@onready var inventory_scroll_container: ScrollContainer = get_node_or_null("Panel/ScrollContainer")
@onready var inventory_container: HBoxContainer = get_node_or_null("Panel/ScrollContainer/InventoryContainer")
@onready var altar_slots_container: HBoxContainer = get_node_or_null("Panel/AltarSlotsContainer")
@onready var word_display_label: Label = get_node_or_null("Panel/WordDisplayLabel")
@onready var submit_button: Button = get_node_or_null("Panel/SubmitButton")
@onready var clear_button: Button = get_node_or_null("Panel/ClearButton")
@onready var points_label: Label = get_node_or_null("Panel/PointsLabel")
@onready var result_label: Label = get_node_or_null("Panel/ResultsLabel")
@onready var close_button: Button = get_node_or_null("Panel/CloseButton")

# ============================================
# CONFIGURATION
# ============================================

## Maximum letters that can be placed on altar
@export var max_altar_slots: int = 10

## Points per letter in a valid word
@export var points_per_letter: int = 10

## Bonus points for longer words
@export var bonus_points_per_extra_letter: int = 5

# ============================================
# INTERNAL VARIABLES
# ============================================

var player: CharacterBody2D = null
var altar_letters: Array[String] = []  # Letters currently on altar
var inventory_buttons: Dictionary = {}  # Maps letter -> button
var altar_slot_buttons: Array[Control] = []
var player_ui: Control = null  # Reference to player UI to hide/show
var http_request: HTTPRequest = null  # For Dictionary API requests
var word_definition_cache: Dictionary = {}  # Cache word -> definition
var current_word_being_validated: String = ""  # Track current validation

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	# Set process mode for all UI to work when paused
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_set_process_mode_recursive(self, Node.PROCESS_MODE_WHEN_PAUSED)
	
	# Add to group so player can find us
	add_to_group("altar_ui")
	
	# Debug: Print button status
	print("Altar UI _ready() - Checking buttons...")
	print("  submit_button: ", submit_button)
	print("  clear_button: ", clear_button)
	print("  close_button: ", close_button)
	
	# Connect button signals and ensure mouse input works
	if submit_button:
		if not submit_button.pressed.is_connected(_on_submit_pressed):
			submit_button.pressed.connect(_on_submit_pressed)
		submit_button.mouse_filter = Control.MOUSE_FILTER_STOP  # Ensure button receives mouse events
		# Also connect gui_input as fallback for when paused
		if not submit_button.gui_input.is_connected(_on_submit_button_gui_input):
			submit_button.gui_input.connect(_on_submit_button_gui_input)
		print("  Submit button connected, disabled: ", submit_button.disabled, " mouse_filter: ", submit_button.mouse_filter)
	else:
		print("  ERROR: Submit button not found!")
	
	if clear_button:
		if not clear_button.pressed.is_connected(_on_clear_pressed):
			clear_button.pressed.connect(_on_clear_pressed)
		clear_button.mouse_filter = Control.MOUSE_FILTER_STOP  # Ensure button receives mouse events
		# Also connect gui_input as fallback for when paused
		if not clear_button.gui_input.is_connected(_on_clear_button_gui_input):
			clear_button.gui_input.connect(_on_clear_button_gui_input)
		print("  Clear button connected, disabled: ", clear_button.disabled, " mouse_filter: ", clear_button.mouse_filter)
	else:
		print("  ERROR: Clear button not found!")
	
	if close_button:
		# Disconnect any existing connections first
		if close_button.pressed.is_connected(_on_close_pressed):
			close_button.pressed.disconnect(_on_close_pressed)
		# Connect the signal
		close_button.pressed.connect(_on_close_pressed)
		close_button.mouse_filter = Control.MOUSE_FILTER_STOP  # Ensure button receives mouse events
		print("Close button connected, disabled: ", close_button.disabled, " mouse_filter: ", close_button.mouse_filter)
		# Also connect gui_input to catch clicks directly
		if not close_button.gui_input.is_connected(_on_close_button_gui_input):
			close_button.gui_input.connect(_on_close_button_gui_input)
	else:
		print("  ERROR: Close button not found!")
	
	# Hide initially
	visible = false
	
	# Setup HTTP request for Dictionary API
	_setup_http_request()
	
	# Setup inventory scrolling
	_setup_inventory_scrolling()

func _set_process_mode_recursive(node: Node, mode: Node.ProcessMode) -> void:
	node.process_mode = mode
	for child in node.get_children():
		_set_process_mode_recursive(child, mode)


func _setup_http_request() -> void:
	# Create HTTPRequest node for Dictionary API
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_http_request_completed)

func _setup_inventory_scrolling() -> void:
	# Setup ScrollContainer for inventory (it should already exist in the scene)
	if inventory_scroll_container:
		inventory_scroll_container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		# Enable horizontal scrolling
		inventory_scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		inventory_scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		print("Found InventoryScrollContainer in scene")
	
	# Ensure inventory container is properly configured
	if inventory_container:
		inventory_container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		inventory_container.visible = true
		# HBoxContainer should size itself based on children
		# Make sure it expands horizontally
		inventory_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inventory_container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Ensure it's not collapsed
		inventory_container.custom_minimum_size = Vector2(0, 80)  # Minimum height for visibility
		print("Configured InventoryContainer at path: ", inventory_container.get_path())
	else:
		print("ERROR: InventoryContainer not found!")

func _input(event: InputEvent) -> void:
	# Close menu on Escape key
	if visible and event.is_action_pressed("ui_cancel"):
		print("Escape key pressed, closing menu")
		close_menu()
		return
	
	# Handle button clicks directly when paused (since gui_input might not work)
	if visible and event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			# Check if click is over a button
			var mouse_pos = get_viewport().get_mouse_position()
			var clicked_button = _get_button_at_position(mouse_pos)
			if clicked_button:
				print("Mouse button pressed over button: ", clicked_button.name, " at ", mouse_event.position)
				# Handle button click directly since gui_input isn't firing
				if clicked_button == submit_button:
					print("Handling Submit button click in _input()")
					_on_submit_pressed()
					get_viewport().set_input_as_handled()  # Mark as handled so it doesn't propagate
				elif clicked_button == clear_button:
					print("Handling Clear button click in _input()")
					_on_clear_pressed()
					get_viewport().set_input_as_handled()
				elif clicked_button == close_button:
					print("Handling Close button click in _input()")
					close_menu()
					get_viewport().set_input_as_handled()
			else:
				print("Mouse button pressed in altar UI (not over button): ", mouse_event.button_index, " at ", mouse_event.position)

func _get_button_at_position(pos: Vector2) -> Button:
	# Check if position is over any button
	if submit_button and submit_button.visible and not submit_button.disabled:
		var rect = submit_button.get_global_rect()
		if rect.has_point(pos):
			return submit_button
	if clear_button and clear_button.visible and not clear_button.disabled:
		var rect = clear_button.get_global_rect()
		if rect.has_point(pos):
			return clear_button
	if close_button and close_button.visible and not close_button.disabled:
		var rect = close_button.get_global_rect()
		if rect.has_point(pos):
			return close_button
	return null

# ============================================
# MENU MANAGEMENT
# ============================================

func open_menu(player_ref: CharacterBody2D) -> void:
	player = player_ref
	
	if not player:
		return
	
	# Release mouse capture when opening altar menu
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	# Hide player UI inventory while altar menu is open
	_find_and_hide_player_ui()
	
	# Ensure we're visible and on top
	visible = true
	if panel:
		panel.visible = true
		panel.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		# Make sure panel doesn't block button clicks - use PASS so clicks reach buttons
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
	
	# Ensure all children have correct process mode (including scene buttons)
	_set_process_mode_recursive(self, Node.PROCESS_MODE_WHEN_PAUSED)
	
	# Explicitly set process mode and mouse filter for buttons
	if submit_button:
		submit_button.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		submit_button.disabled = false
		submit_button.mouse_filter = Control.MOUSE_FILTER_STOP  # Ensure button receives mouse events
		print("  Submit button process_mode set, disabled: ", submit_button.disabled, " mouse_filter: ", submit_button.mouse_filter)
	if clear_button:
		clear_button.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		clear_button.disabled = false
		clear_button.mouse_filter = Control.MOUSE_FILTER_STOP  # Ensure button receives mouse events
		print("  Clear button process_mode set, disabled: ", clear_button.disabled, " mouse_filter: ", clear_button.mouse_filter)
	if close_button:
		close_button.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		close_button.disabled = false
		close_button.mouse_filter = Control.MOUSE_FILTER_STOP  # Ensure button receives mouse events
		print("  Close button process_mode set, disabled: ", close_button.disabled, " mouse_filter: ", close_button.mouse_filter)
	if inventory_container:
		inventory_container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	if inventory_scroll_container:
		inventory_scroll_container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	if altar_slots_container:
		altar_slots_container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	# Pause game when menu is open
	var tree = get_tree()
	if tree:
		tree.paused = true
	
	# Initialize UI
	_setup_inventory_display()
	_setup_altar_slots()
	_update_word_display()
	_update_points_display()
	_clear_result()

func close_menu() -> void:
	visible = false
	
	# Show player UI again
	_show_player_ui()
	
	# Unpause game if we're still in the tree
	var tree = get_tree()
	if tree:
		tree.paused = false
	
	# Clear altar when closing
	clear_altar()
	
	# Ensure mouse capture is enabled when closing altar
	if player and player.has_method("_enable_mouse_capture"):
		player._enable_mouse_capture()

# ============================================
# UI SETUP
# ============================================

func _setup_inventory_display() -> void:
	if not inventory_container:
		print("ERROR: InventoryContainer not found!")
		return
	
	print("Setting up inventory display in container: ", inventory_container.get_path())
	
	# Clear existing buttons
	for child in inventory_container.get_children():
		child.queue_free()
	inventory_buttons.clear()
	
	# Get player inventory
	if not player or not ("inventory" in player):
		return
	
	var inventory = player.get("inventory") as Dictionary
	if not inventory:
		return
	
	# Create buttons for each letter in inventory
	var sorted_letters = inventory.keys()
	sorted_letters.sort()
	
	for letter in sorted_letters:
		var count = inventory[letter]
		if count > 0:
			_create_inventory_button(letter, count)

func _create_inventory_button(letter: String, count: int) -> void:
	# Create a simple clickable letter display using letter_pickup visual style
	var container = HBoxContainer.new()
	container.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	container.add_theme_constant_override("separation", 8)
	container.visible = true
	
	# Create a Button to hold the letter tablet visual (makes it clickable)
	var display = Button.new()
	display.flat = true  # Remove default button styling
	display.custom_minimum_size = Vector2(80, 80)  # Larger size to ensure visibility
	display.size = Vector2(80, 80)  # Set explicit size
	display.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	display.mouse_filter = Control.MOUSE_FILTER_STOP  # Allow mouse events
	display.disabled = false  # Ensure button is enabled
	
	# Connect click signal
	display.pressed.connect(func(): 
		print("Letter button clicked: ", letter)
		_on_letter_item_clicked_simple(letter)
	)
	
	# Load letter tablet texture (same as letter_pickup scene)
	var texture = load("res://Assets/Letter Tablet.png")
	if texture:
		# Create TextureRect for background (matching letter_pickup scene)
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
		texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Let button handle clicks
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
		# Fill the entire texture rect area (80x80) so text centers properly
		letter_label.offset_left = -40
		letter_label.offset_top = -40
		letter_label.offset_right = 40
		letter_label.offset_bottom = 40
		letter_label.add_theme_font_size_override("font_size", 24)
		letter_label.add_theme_color_override("font_color", Color(7.70092e-06, 0.86556727, 0.9400609, 1))
		letter_label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		letter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Let button handle clicks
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
	
	inventory_container.add_child(container)
	inventory_buttons[letter] = container
	
	# Store references for updates
	display.set_meta("count_label", count_label)
	display.set_meta("letter", letter)

func _setup_altar_slots() -> void:
	if not altar_slots_container:
		print("ERROR: AltarSlotsContainer not found!")
		return
	
	print("Setting up altar slots in container: ", altar_slots_container.get_path())
	
	# Clear existing slots immediately
	for child in altar_slots_container.get_children():
		altar_slots_container.remove_child(child)
		child.queue_free()
	altar_slot_buttons.clear()
	
	# Create slots for altar (as drop targets)
	for i in range(max_altar_slots):
		var slot = _create_altar_slot(i)
		altar_slots_container.add_child(slot)
		altar_slot_buttons.append(slot)
		print("  Created and added slot ", i, " to container")
	
	# Initialize altar letters array
	altar_letters.clear()
	altar_letters.resize(max_altar_slots)
	for i in range(max_altar_slots):
		altar_letters[i] = ""
	
	print("Setup complete: ", altar_slot_buttons.size(), " slots created, container has ", altar_slots_container.get_child_count(), " children")

# ============================================
# ALTAR LETTER MANAGEMENT
# ============================================

func _add_letter_to_altar(letter: String) -> void:
	# Find first empty slot
	var empty_slot = -1
	for i in range(altar_letters.size()):
		if altar_letters[i] == "":
			empty_slot = i
			break
	
	if empty_slot == -1:
		# No empty slots
		_show_result("Altar is full!", Color.YELLOW)
		return
	
	_add_letter_to_altar_at_slot(letter, empty_slot)

func _add_letter_to_altar_at_slot(letter: String, slot_index: int) -> void:
	# Check if player has this letter
	if not player or not player.has_method("has_letter"):
		return
	
	if not player.has_letter(letter, 1):
		_show_result("Not enough letters!", Color.RED)
		return
	
	# Add letter to altar
	print("Adding letter '", letter, "' to slot ", slot_index)
	altar_letters[slot_index] = letter
	print("altar_letters after assignment: ", altar_letters)
	_update_altar_display()
	_update_word_display()
	_update_inventory_buttons()
	_clear_result()

func _remove_letter_from_altar(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= altar_letters.size():
		return
	
	if altar_letters[slot_index] == "":
		return
	
	# Remove letter from altar
	altar_letters[slot_index] = ""
	_update_altar_display()
	_update_word_display()
	_update_inventory_buttons()
	_clear_result()

func clear_altar() -> void:
	for i in range(altar_letters.size()):
		altar_letters[i] = ""
	_update_altar_display()
	_update_word_display()
	_clear_result()

func _update_altar_display() -> void:
	print("Updating altar display, altar_letters: ", altar_letters)
	for i in range(altar_slot_buttons.size()):
		var slot = altar_slot_buttons[i]
		
		# Clear existing letter display immediately
		var existing_letter = slot.get_node_or_null("LetterDisplay")
		if existing_letter:
			slot.remove_child(existing_letter)
			existing_letter.queue_free()
		
		if i < altar_letters.size() and altar_letters[i] != "":
			print("  Creating letter display for slot ", i, " with letter: ", altar_letters[i])
			# Create letter display in slot
			var letter_display = _create_letter_display(altar_letters[i])
			letter_display.name = "LetterDisplay"
			letter_display.anchors_preset = Control.PRESET_FULL_RECT
			letter_display.offset_left = 0
			letter_display.offset_top = 0
			letter_display.offset_right = 0
			letter_display.offset_bottom = 0
			slot.add_child(letter_display)
			print("  Letter display added to slot ", i)

func _create_altar_slot(index: int) -> Control:
	var slot = Control.new()
	slot.name = "AltarSlot_%d" % index
	slot.custom_minimum_size = Vector2(64, 64)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	# Create a main Panel that fills the slot - this is the visible drop zone
	var main_panel = Panel.new()
	main_panel.name = "SlotPanel"
	main_panel.anchors_preset = Control.PRESET_FULL_RECT
	main_panel.offset_left = 0
	main_panel.offset_top = 0
	main_panel.offset_right = 0
	main_panel.offset_bottom = 0
	main_panel.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	main_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Let clicks pass through to slot
	
	# Create a visible style for the panel
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.2, 0.2, 0.3, 0.9)  # Dark blue-gray background
	panel_style.border_color = Color(0.6, 0.6, 0.8, 1.0)  # Light blue-gray border
	panel_style.border_width_left = 3
	panel_style.border_width_right = 3
	panel_style.border_width_top = 3
	panel_style.border_width_bottom = 3
	panel_style.corner_radius_top_left = 4
	panel_style.corner_radius_top_right = 4
	panel_style.corner_radius_bottom_left = 4
	panel_style.corner_radius_bottom_right = 4
	main_panel.add_theme_stylebox_override("panel", panel_style)
	slot.add_child(main_panel)
	
	# Add a subtle inner highlight to make it more visible
	var highlight = ColorRect.new()
	highlight.name = "Highlight"
	highlight.color = Color(0.4, 0.4, 0.5, 0.3)  # Subtle inner glow
	highlight.anchors_preset = Control.PRESET_FULL_RECT
	highlight.offset_left = 2
	highlight.offset_top = 2
	highlight.offset_right = -2
	highlight.offset_bottom = -2
	highlight.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(highlight)
	
	# Store slot index (important for drop detection)
	slot.set_meta("slot_index", index)
	slot.set_meta("is_altar_slot", true)  # Additional marker for easier finding
	
	# Verify metadata was set
	if not slot.has_meta("slot_index"):
		print("ERROR: Failed to set slot_index metadata on slot ", index)
	
	# Connect click to remove
	slot.gui_input.connect(func(event): _on_slot_clicked(event, index))
	
	print("Created altar slot ", index, " at path: ", slot.get_path(), " has_meta(slot_index): ", slot.has_meta("slot_index"))
	
	return slot

func _create_letter_display(letter: String) -> Control:
	var display = Control.new()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	# Add background sprite
	var bg = TextureRect.new()
	bg.texture = load("res://Assets/Letter Tablet.png")
	bg.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bg.anchors_preset = Control.PRESET_FULL_RECT
	bg.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	display.add_child(bg)
	
	# Add letter label as child of background sprite
	var label = Label.new()
	label.text = letter
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Fill the entire background sprite so centering works correctly
	label.anchors_preset = Control.PRESET_FULL_RECT
	label.offset_left = 0
	label.offset_top = 0
	label.offset_right = 0
	label.offset_bottom = 0
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color(0, 0.87, 0.94, 1))
	label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	bg.add_child(label)
	
	return display

func _on_letter_item_clicked_simple(letter: String) -> void:
	# Click to add to first empty slot
	_add_letter_to_altar(letter)

func _on_slot_clicked(event: InputEvent, slot_index: int) -> void:
	if event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		print("  Mouse button: ", mouse_event.button_index, " pressed: ", mouse_event.pressed)
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			# Click to remove letter from slot
			print("  Removing letter from slot ", slot_index)
			_remove_letter_from_altar(slot_index)

func _update_inventory_buttons() -> void:
	if not player or not ("inventory" in player):
		return
	
	var inventory = player.get("inventory") as Dictionary
	if not inventory:
		return
	
	# Count letters on altar
	var altar_letter_counts: Dictionary = {}
	for letter in altar_letters:
		if letter != "":
			altar_letter_counts[letter] = altar_letter_counts.get(letter, 0) + 1
	
	# Update item states
	for letter in inventory_buttons.keys():
		var container = inventory_buttons[letter]
		if not container or not is_instance_valid(container):
			continue
		
		var available = inventory.get(letter, 0)
		var used_on_altar = altar_letter_counts.get(letter, 0)
		var remaining = available - used_on_altar
		
		# Update count label
		if container is HBoxContainer:
			var children = container.get_children()
			if children.size() >= 2:
				var count_label = children[1] as Label
				if count_label:
					count_label.text = "x%d" % remaining
		
		# Update display state (disable if no letters available)
		var display = container.get_child(0) if container.get_child_count() > 0 else null
		if display is Button:
			display.disabled = remaining <= 0
			display.modulate = Color.WHITE if remaining > 0 else Color(0.5, 0.5, 0.5, 0.5)

# ============================================
# WORD DISPLAY
# ============================================

func _update_word_display() -> void:
	if not word_display_label:
		return
	
	var word = _get_current_word()
	if word != "":
		word_display_label.text = "Word: " + word
		word_display_label.modulate = Color.WHITE
		
		# Fetch definition from API if not cached
		if word.length() >= 2:
			_fetch_word_definition(word)
		else:
			word_display_label.text = "Word: " + word
			word_display_label.modulate = Color.WHITE
	else:
		word_display_label.text = "Word: (empty)"
		word_display_label.modulate = Color.WHITE

func _get_current_word() -> String:
	var word = ""
	for letter in altar_letters:
		if letter != "":
			word += letter
	return word.to_lower()

# ============================================
# WORD VALIDATION
# ============================================

func is_valid_word(word: String) -> bool:
	if word.length() < 2:  # Minimum 2 letters
		return false
	
	# Check cache first (if definition exists, word is valid)
	if word_definition_cache.has(word.to_lower()):
		var cached_data = word_definition_cache[word.to_lower()] as Dictionary
		return cached_data.get("valid", false)
	
	# Fallback to local dictionary for immediate validation
	var word_list = _load_word_dictionary()
	return word_list.has(word.to_lower())

func _load_word_dictionary() -> Dictionary:
	# Use WordDictionary class if available
	if ClassDB.class_exists("WordDictionary"):
		var dict_instance = WordDictionary.new()
		return dict_instance.words
	
	# Fallback to hardcoded dictionary
	var words = {
		"cat": true,
		"dog": true,
		"bat": true,
		"rat": true,
		"hat": true,
		"mat": true,
		"sat": true,
		"eat": true,
		"tea": true,
		"sea": true,
		"bee": true,
		"see": true,
		"the": true,
		"and": true,
		"for": true,
		"are": true,
		"but": true,
		"not": true,
		"you": true,
		"all": true,
		"can": true,
		"had": true,
		"her": true,
		"was": true,
		"one": true,
		"our": true,
		"out": true,
		"day": true,
		"get": true,
		"has": true,
		"him": true,
		"his": true,
		"how": true,
		"man": true,
		"new": true,
		"now": true,
		"old": true,
		"two": true,
		"way": true,
		"who": true,
		"boy": true,
		"did": true,
		"its": true,
		"let": true,
		"put": true,
		"say": true,
		"she": true,
		"too": true,
		"use": true,
		"word": true,
		"game": true,
		"play": true,
		"time": true,
		"like": true,
		"love": true,
		"good": true,
		"well": true,
		"make": true,
		"take": true,
		"come": true,
		"give": true,
		"look": true,
		"find": true,
		"work": true,
		"help": true,
		"keep": true,
		"know": true,
		"live": true,
		"move": true,
		"need": true,
		"open": true,
		"read": true,
		"seem": true,
		"show": true,
		"start": true,
		"think": true,
		"turn": true,
		"walk": true,
		"want": true,
		"watch": true,
		"write": true,
		"bring": true,
		"build": true,
		"carry": true,
		"catch": true,
		"check": true,
		"close": true,
		"cover": true,
		"cross": true,
		"dance": true,
		"dream": true,
		"drink": true,
		"drive": true,
		"enjoy": true,
		"enter": true,
		"fight": true,
		"finish": true,
		"follow": true,
		"forget": true,
		"happen": true,
		"listen": true,
		"matter": true,
		"notice": true,
		"number": true,
		"people": true,
		"person": true,
		"please": true,
		"pretty": true,
		"really": true,
		"remember": true,
		"return": true,
		"second": true,
		"should": true,
		"simple": true,
		"speak": true,
		"spell": true,
		"spend": true,
		"stand": true,
		"still": true,
		"story": true,
		"study": true,
		"teach": true,
		"thank": true,
		"their": true,
		"there": true,
		"these": true,
		"thing": true,
		"those": true,
		"three": true,
		"through": true,
		"today": true,
		"together": true,
		"tomorrow": true,
		"understand": true,
		"until": true,
		"usually": true,
		"water": true,
		"where": true,
		"which": true,
		"while": true,
		"world": true,
		"would": true,
		"young": true,
		"your": true,
		"about": true,
		"above": true,
		"across": true,
		"after": true,
		"again": true,
		"against": true,
		"almost": true,
		"along": true,
		"already": true,
		"also": true,
		"although": true,
		"always": true,
		"among": true,
		"around": true,
		"because": true,
		"become": true,
		"before": true,
		"behind": true,
		"below": true,
		"beside": true,
		"between": true,
		"beyond": true,
		"during": true,
		"except": true,
		"inside": true,
		"instead": true,
		"outside": true,
		"toward": true,
		"under": true,
		"within": true,
		"without": true,
	}
	
	return words

# ============================================
# DICTIONARY API INTEGRATION
# ============================================

func _fetch_word_definition(word: String) -> void:
	if not http_request:
		return
	
	var word_lower = word.to_lower()
	
	# Skip if already cached
	if word_definition_cache.has(word_lower):
		_update_word_display_with_definition(word_lower)
		return
	
	# Skip if already fetching this word
	if current_word_being_validated == word_lower:
		return
	
	# Cancel any pending request
	if http_request.get_http_client_status() == HTTPClient.STATUS_REQUESTING:
		http_request.cancel_request()
	
	# Make API request
	current_word_being_validated = word_lower
	var url = WordDictionary.get_api_url(word_lower)
	var error = http_request.request(url)
	
	if error != OK:
		print("Error making Dictionary API request: ", error)
		current_word_being_validated = ""
		# Fallback to local validation
		_update_word_display_with_definition(word_lower)

func _on_http_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var word = current_word_being_validated
	current_word_being_validated = ""
	
	if result != HTTPRequest.RESULT_SUCCESS:
		print("Dictionary API request failed: ", result)
		# Cache as invalid
		word_definition_cache[word] = {"valid": false, "definition": ""}
		_update_word_display_with_definition(word)
		return
	
	if response_code != 200:
		print("Dictionary API returned error code: ", response_code)
		# Cache as invalid
		word_definition_cache[word] = {"valid": false, "definition": ""}
		_update_word_display_with_definition(word)
		return
	
	# Parse response
	var response_body = body.get_string_from_utf8()
	var parsed = WordDictionary.parse_api_response(response_body)
	
	# Cache the result
	word_definition_cache[word] = parsed
	
	# Update display
	_update_word_display_with_definition(word)

func _update_word_display_with_definition(word: String) -> void:
	if not word_display_label:
		return
	
	var word_lower = word.to_lower()
	var current_word = _get_current_word().to_lower()
	
	# Only update if this is still the current word
	if word_lower != current_word:
		return
	
	if word_definition_cache.has(word_lower):
		var cached_data = word_definition_cache[word_lower] as Dictionary
		var is_valid = cached_data.get("valid", false)
		var definition = cached_data.get("definition", "")
		
		if is_valid and not definition.is_empty():
			# Show word with definition
			word_display_label.text = definition
			word_display_label.modulate = Color.GREEN
		else:
			# Invalid word
			word_display_label.text = "Word: " + word
			word_display_label.modulate = Color.WHITE
	else:
		# Still loading or no cache
		word_display_label.text = "Word: " + word
		word_display_label.modulate = Color.WHITE

# ============================================
# SUBMISSION
# ============================================

func _on_submit_pressed() -> void:
	print("Submit button pressed!")
	var word = _get_current_word()
	print("  Current word: ", word)
	
	if word.length() < 2:
		_show_result("Word too short!", Color.YELLOW)
		return
	
	# Check if we have cached definition (API validation)
	var word_lower = word.to_lower()
	if word_definition_cache.has(word_lower):
		var cached_data = word_definition_cache[word_lower] as Dictionary
		if not cached_data.get("valid", false):
			_show_result("Invalid word!", Color.RED)
			return
		
		# Valid word! Award points and consume letters
		var points_awarded = _award_points(word)
		if points_awarded == 0:
			_show_result("Word already used!\nNo points awarded", Color.YELLOW)
			clear_altar()
			_setup_inventory_display()
			_update_points_display()
			return
		
		_consume_letters()
		clear_altar()
		_setup_inventory_display()
		_update_points_display()
		var definition = cached_data.get("definition", "")
		if not definition.is_empty():
			_show_result("Valid word! +%d points\n%s" % [points_awarded, definition], Color.GREEN)
		else:
			_show_result("Valid word! +%d points" % points_awarded, Color.GREEN)
		return
	
	# Fallback to local dictionary validation
	if not is_valid_word(word):
		_show_result("Invalid word!", Color.RED)
		return
	
	# Valid word! Award points and consume letters
	var points_awarded_fallback = _award_points(word)
	if points_awarded_fallback == 0:
		_show_result("Word already used!\nNo points awarded", Color.YELLOW)
		clear_altar()
		_setup_inventory_display()
		_update_points_display()
		return
	
	_consume_letters()
	clear_altar()
	_setup_inventory_display()
	_update_points_display()
	_show_result("Valid word! +%d points" % points_awarded_fallback, Color.GREEN)

func _calculate_points(word: String) -> int:
	var base_points = word.length() * points_per_letter
	var bonus = 0
	if word.length() > 3:
		bonus = (word.length() - 3) * bonus_points_per_extra_letter
	return base_points + bonus

func _award_points(word: String) -> int:
	if not player:
		return 0
	
	var points = _calculate_points(word)
	
	# Use word-tracking method if available, otherwise fallback to regular method
	if player.has_method("add_points_for_word"):
		return player.add_points_for_word(word, points)
	elif player.has_method("add_points"):
		player.add_points(points)
		return points
	
	return 0

func _consume_letters() -> void:
	if not player or not player.has_method("remove_letter"):
		return
	
	# Remove each letter from player inventory
	for letter in altar_letters:
		if letter != "":
			player.remove_letter(letter, 1)

func _on_clear_pressed() -> void:
	print("Clear button pressed!")
	clear_altar()

func _on_close_pressed() -> void:
	print("Close button pressed signal received! Closing menu...")
	close_menu()
	print("Menu closed, visible: ", visible)

func _on_submit_button_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			print("Submit button clicked directly via gui_input!")
			_on_submit_pressed()

func _on_clear_button_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			print("Clear button clicked directly via gui_input!")
			_on_clear_pressed()

func _on_close_button_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			print("Close button clicked directly via gui_input!")
			close_menu()

# ============================================
# UI UPDATES
# ============================================

func _update_points_display() -> void:
	if not points_label or not player:
		return
	
	var points = 0
	if player.has_method("get_points"):
		points = player.get_points()
	
	points_label.text = "Points: %d" % points

func _show_result(message: String, color: Color = Color.WHITE) -> void:
	if result_label:
		result_label.text = message
		result_label.modulate = color
		result_label.visible = true
		
		# Auto-hide after 3 seconds
		if result_label.get_tree():
			await get_tree().create_timer(3.0).timeout
			if is_instance_valid(result_label):
				result_label.visible = false

func _clear_result() -> void:
	if result_label:
		result_label.text = ""
		result_label.visible = false

# ============================================
# PLAYER UI MANAGEMENT
# ============================================

func _find_and_hide_player_ui() -> void:
	# Find the player UI Control node
	if not player_ui:
		var scene = get_tree().current_scene
		if scene:
			# Search for Control node with player_ui script
			player_ui = _find_node_with_script(scene, "res://Scripts/player_ui.gd")
	
	# Hide the entire player UI
	if player_ui:
		player_ui.visible = false

func _show_player_ui() -> void:
	# Show the entire player UI
	if player_ui:
		player_ui.visible = true

func _find_node_with_script(parent: Node, script_path: String) -> Control:
	# Check if this node has the script
	if parent.get_script() and parent.get_script().resource_path == script_path:
		return parent as Control
	
	# Search children
	for child in parent.get_children():
		var result = _find_node_with_script(child, script_path)
		if result:
			return result
	
	return null

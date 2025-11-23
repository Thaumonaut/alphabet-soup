extends Control
class_name DraggableLetterItem

# ============================================
# CONFIGURATION
# ============================================

## The letter this item represents
var letter: String = "A"

## The count of this letter
var count: int = 1

## Letter tablet texture (should be loaded from assets)
@export var letter_tablet_texture: Texture2D = null

# ============================================
# UI REFERENCES
# ============================================

@onready var background_sprite: TextureRect = get_node_or_null("BackgroundSprite")
@onready var letter_label: Label = get_node_or_null("BackgroundSprite/LetterLabel")
@onready var count_label: Label = get_node_or_null("CountLabel")

# ============================================
# DRAG AND DROP
# ============================================

var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO
var original_position: Vector2 = Vector2.ZERO
var altar_ui_reference: Node = null  # Reference to the altar UI for finding slots

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	# Set process mode to work when paused
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	
	# Load letter tablet texture if not set
	if not letter_tablet_texture:
		letter_tablet_texture = load("res://Assets/Letter Tablet.png")
	
	_setup_ui()
	_update_display()

func _setup_ui() -> void:
	# Create UI structure if it doesn't exist
	if not background_sprite:
		background_sprite = TextureRect.new()
		background_sprite.name = "BackgroundSprite"
		background_sprite.texture = letter_tablet_texture
		background_sprite.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		background_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		background_sprite.custom_minimum_size = Vector2(64, 64)
		background_sprite.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		add_child(background_sprite)
		
		# Create letter label as child of background sprite
		letter_label = Label.new()
		letter_label.name = "LetterLabel"
		letter_label.text = letter
		letter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# Fill the entire background sprite so centering works correctly
		letter_label.anchors_preset = Control.PRESET_FULL_RECT
		letter_label.offset_left = 0
		letter_label.offset_top = 0
		letter_label.offset_right = 0
		letter_label.offset_bottom = 0
		letter_label.add_theme_font_size_override("font_size", 24)
		letter_label.add_theme_color_override("font_color", Color(0, 0.87, 0.94, 1))
		letter_label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		background_sprite.add_child(letter_label)
	
	if not count_label:
		count_label = Label.new()
		count_label.name = "CountLabel"
		count_label.text = "x" + str(count)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count_label.anchors_preset = Control.PRESET_FULL_RECT
		count_label.offset_left = -30
		count_label.offset_top = -20
		count_label.add_theme_font_size_override("font_size", 14)
		count_label.add_theme_color_override("font_color", Color.WHITE)
		count_label.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		add_child(count_label)
	
	# Enable mouse input for dragging
	mouse_filter = Control.MOUSE_FILTER_STOP

func _update_display() -> void:
	if letter_label:
		letter_label.text = letter
	if count_label:
		count_label.text = "x" + str(count)
	if background_sprite:
		background_sprite.texture = letter_tablet_texture

# ============================================
# SETTERS
# ============================================

func set_letter(new_letter: String) -> void:
	letter = new_letter.to_upper()
	_update_display()

func set_count(new_count: int) -> void:
	count = new_count
	_update_display()

func set_altar_ui_reference(altar_ui: Node) -> void:
	altar_ui_reference = altar_ui

# ============================================
# DRAG AND DROP
# ============================================

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if mouse_event.pressed:
				_start_drag(mouse_event.position)
			else:
				_end_drag()
	elif event is InputEventMouseMotion and is_dragging:
		_update_drag_position(event.position)

func _start_drag(mouse_pos: Vector2) -> void:
	is_dragging = true
	original_position = global_position
	drag_offset = mouse_pos
	z_index = 100  # Bring to front
	modulate = Color(1.2, 1.2, 1.2, 0.9)  # Slight highlight when dragging

func _update_drag_position(_mouse_pos: Vector2) -> void:
	if is_dragging:
		global_position = get_global_mouse_position() - drag_offset

func _end_drag() -> void:
	if not is_dragging:
		return
	
	is_dragging = false
	z_index = 0
	modulate = Color.WHITE
	
	# Check for drop target at current mouse position
	var drop_target = _get_drop_target_at_mouse()
	
	if drop_target:
		print("Drop target found: ", drop_target.name, " slot_index: ", drop_target.get_meta("slot_index") if drop_target.has_meta("slot_index") else "none")
		_handle_drop(drop_target)
	else:
		print("No drop target found, returning to original position")
		# Return to original position
		global_position = original_position

func _get_drop_target_at_mouse() -> Control:
	# Get mouse position - use viewport coordinates for UI elements
	var viewport_mouse = get_viewport().get_mouse_position()
	var mouse_pos = get_global_mouse_position()
	
	print("Drop check - viewport mouse: ", viewport_mouse, " global mouse: ", mouse_pos)
	
	# Use the altar UI reference if available, otherwise search for it
	var altar_ui = altar_ui_reference
	if not altar_ui:
		print("No altar UI reference, searching...")
		altar_ui = _find_altar_ui()
	
	if not altar_ui:
		print("Altar UI not found in scene tree")
		return null
	
	print("Found altar UI: ", altar_ui.name, " (", altar_ui.get_class(), ") children: ", altar_ui.get_child_count())
	print("Altar UI path: ", altar_ui.get_path())
	
	# Find all altar slots starting from the altar UI
	print("Searching for slots from: ", altar_ui.get_path())
	var slots = _find_altar_slots(altar_ui)
	print("Total found: ", slots.size(), " altar slots")
	
	# Check which slot contains the mouse position
	# For UI elements, we should use viewport/screen coordinates
	for slot in slots:
		if slot is Control:
			# Get the slot's screen position and size
			var slot_screen_pos = slot.get_screen_position()
			var slot_size = slot.size
			var slot_rect = Rect2(slot_screen_pos, slot_size)
			
			# Also try global rect
			var slot_global_rect = slot.get_global_rect()
			
			print("Checking slot: ", slot.name)
			print("  Screen pos: ", slot_screen_pos, " size: ", slot_size)
			print("  Screen rect: ", slot_rect, " has_point(viewport): ", slot_rect.has_point(viewport_mouse))
			print("  Global rect: ", slot_global_rect, " has_point(global): ", slot_global_rect.has_point(mouse_pos))
			
			# Try both coordinate systems
			if slot_rect.has_point(viewport_mouse) or slot_global_rect.has_point(mouse_pos):
				print("✓ Mouse is over slot: ", slot.name)
				return slot
	
	print("No slot found under mouse")
	return null

func _find_altar_ui() -> Node:
	# Search for the altar UI CanvasLayer in the scene tree
	var scene = get_tree().current_scene
	if not scene:
		return null
	
	# Search recursively for a CanvasLayer with the altar_ui script
	return _find_node_recursive(scene, func(node): 
		return node is CanvasLayer and node.has_method("open_menu")
	)

func _find_node_recursive(parent: Node, predicate: Callable) -> Node:
	if predicate.call(parent):
		return parent
	for child in parent.get_children():
		var result = _find_node_recursive(child, predicate)
		if result:
			return result
	return null

func _find_altar_slots(parent: Node) -> Array:
	var slots: Array = []
	if not parent:
		print("  _find_altar_slots: parent is null")
		return slots
	
	print("  Searching in: ", parent.name, " (", parent.get_class(), ") children: ", parent.get_child_count())
	
	for child in parent.get_children():
		# Check if this is an altar slot (has slot_index meta)
		var has_slot_index = child.has_meta("slot_index")
		var has_is_altar_slot = child.has_meta("is_altar_slot")
		
		if has_slot_index or has_is_altar_slot:
			if child is Control:
				slots.append(child)
				var slot_idx = child.get_meta("slot_index") if has_slot_index else "unknown"
				print("  ✓ Found slot: ", child.name, " slot_index: ", slot_idx, " at path: ", child.get_path())
		# Recursively search children
		slots.append_array(_find_altar_slots(child))
	return slots

func _handle_drop(target: Control) -> void:
	# Emit signal for altar UI to handle
	# The altar UI will update the inventory display, so we don't modify the item here
	var target_name: String = "null"
	if target:
		target_name = target.name
	print("Emitting letter_dropped signal for letter: ", letter, " target: ", target_name)
	letter_dropped.emit(letter, target)
	print("Signal emitted, checking connections: ", letter_dropped.get_connections().size())
	
	# Return to original position - the altar UI will update the count via _update_inventory_buttons()
	global_position = original_position

# ============================================
# SIGNALS
# ============================================

signal letter_dropped(letter: String, target: Control)


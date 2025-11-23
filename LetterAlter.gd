extends Area2D

# ============================================
# CONFIGURATION
# ============================================

## Interaction range - how close player needs to be
@export var interaction_range: float = 50.0

## Show interaction prompt when player is nearby
@export var show_prompt: bool = true

## Altar UI scene (assign in Inspector)
@export var altar_ui_scene: PackedScene = null

# ============================================
# INTERNAL VARIABLES
# ============================================

var player: CharacterBody2D = null
var is_player_nearby: bool = false
var altar_ui: CanvasLayer = null
var is_menu_open: bool = false

@onready var prompt_label: Label = get_node_or_null("PromptLabel")
@onready var interaction_area: Area2D = self

# ============================================
# INITIALIZATION
# ============================================

func _ready() -> void:
	# Connect area signals
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)
	
	# Add to altar group
	add_to_group("altar")
	
	# Hide prompt initially
	if prompt_label:
		prompt_label.visible = false
	
	# Create prompt label if it doesn't exist
	if not prompt_label and show_prompt:
		_create_prompt_label()

func _process(_delta: float) -> void:
	# Check for interaction input
	if is_player_nearby and Input.is_action_just_pressed("Interact"):
		interact_with_player()
	
	# Update prompt visibility
	if prompt_label:
		prompt_label.visible = show_prompt and is_player_nearby and not is_menu_open

# ============================================
# INTERACTION DETECTION
# ============================================

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		player = body as CharacterBody2D
		is_player_nearby = true
		_update_prompt_position()

func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		is_player_nearby = false
		player = null
		# Close menu if open
		if is_menu_open:
			close_altar_menu()

func _on_area_entered(area: Area2D) -> void:
	var parent = area.get_parent()
	if parent and parent.is_in_group("player"):
		player = parent as CharacterBody2D
		is_player_nearby = true
		_update_prompt_position()

func _on_area_exited(area: Area2D) -> void:
	var parent = area.get_parent()
	if parent and parent.is_in_group("player"):
		is_player_nearby = false
		player = null
		# Close menu if open
		if is_menu_open:
			close_altar_menu()

# ============================================
# INTERACTION
# ============================================

func interact_with_player() -> void:
	if not player:
		return
	
	if is_menu_open:
		close_altar_menu()
	else:
		open_altar_menu()

func open_altar_menu() -> void:
	if is_menu_open or not player:
		return
	
	is_menu_open = true
	
	# Load and instantiate UI if not already loaded
	if not altar_ui:
		if altar_ui_scene:
			altar_ui = altar_ui_scene.instantiate()
			# Ensure UI is in a CanvasLayer for proper rendering
			var canvas_layer = _get_or_create_canvas_layer()
			canvas_layer.add_child(altar_ui)
		else:
			# Try to find or create default UI
			altar_ui = _create_default_ui()
	
	if altar_ui:
		if altar_ui.has_method("open_menu"):
			altar_ui.open_menu(player)
		else:
			altar_ui.visible = true

func close_altar_menu() -> void:
	if not is_menu_open:
		return
	
	is_menu_open = false
	
	if altar_ui and is_instance_valid(altar_ui):
		if altar_ui.has_method("close_menu"):
			altar_ui.close_menu()
		else:
			altar_ui.visible = false

# ============================================
# UI CREATION
# ============================================

func _create_prompt_label() -> void:
	prompt_label = Label.new()
	prompt_label.name = "PromptLabel"
	prompt_label.text = "Press [Right Click] to Interact"
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(prompt_label)
	prompt_label.position = Vector2(-100, -50)  # Adjust position as needed
	prompt_label.visible = false

func _get_or_create_canvas_layer() -> CanvasLayer:
	# Try to find existing CanvasLayer for UI
	var scene = get_tree().current_scene
	var canvas_layer = scene.get_node_or_null("AltarUILayer")
	
	if not canvas_layer:
		# Create a new CanvasLayer for the altar UI
		canvas_layer = CanvasLayer.new()
		canvas_layer.name = "AltarUILayer"
		scene.add_child(canvas_layer)
	
	return canvas_layer

func _create_default_ui() -> CanvasLayer:
	# Create a basic UI if no scene is provided
	var canvas_layer = CanvasLayer.new()
	canvas_layer.name = "AltarUI"
	
	var ui = Control.new()
	ui.name = "Panel"
	ui.anchors_preset = Control.PRESET_FULL_RECT
	ui.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.visible = false
	canvas_layer.add_child(ui)
	
	var bg = ColorRect.new()
	bg.color = Color(0, 0, 0, 0.7)
	bg.anchors_preset = Control.PRESET_FULL_RECT
	ui.add_child(bg)
	
	var label = Label.new()
	label.text = "Altar Menu\n(Assign altar_ui_scene in Inspector)"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchors_preset = Control.PRESET_CENTER
	ui.add_child(label)
	
	var scene = get_tree().current_scene
	scene.add_child(canvas_layer)
	return canvas_layer

func _update_prompt_position() -> void:
	if prompt_label and player:
		# Position prompt above player or altar
		var offset = Vector2(0, -60)
		prompt_label.global_position = global_position + offset

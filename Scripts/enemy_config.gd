extends Resource
class_name EnemyConfig

# ============================================
# ENEMY TYPE CONFIGURATION RESOURCE
# ============================================
# This resource defines all properties for an enemy type
# Create instances of this in the Inspector or via code
# ============================================

## Enemy type name (Slime, Zombie, Vampire, Skeleton, etc.)
@export var enemy_name: String = "Enemy"

## Movement speed
@export var move_speed: float = 50.0

## Acceleration for smooth movement
@export var acceleration: float = 500.0

## Maximum health
@export var max_health: int = 100

## Detection range - how far the enemy can detect the player
@export var detection_range: float = 200.0

## Close attack range - distance for melee attacks
@export var close_attack_range: float = 50.0

## Ranged attack range - distance for ranged attacks
@export var ranged_attack_range: float = 150.0

## Close attack damage
@export var close_attack_damage: int = 10

## Ranged attack damage
@export var ranged_attack_damage: int = 5

## Close attack cooldown in seconds
@export var close_attack_cooldown: float = 1.5

## Ranged attack cooldown in seconds
@export var ranged_attack_cooldown: float = 2.0

## Whether this enemy can perform ranged attacks
@export var can_ranged_attack: bool = false

## Whether this enemy can perform close attacks
@export var can_close_attack: bool = true

## Wandering radius - how far from spawn point enemy can wander
@export var wander_radius: float = 100.0

## Time to wait at each wander point
@export var wander_wait_time: float = 2.0

## Wander movement speed (usually slower than chase speed)
@export var wander_speed: float = 30.0

## Whether this enemy drops alphabet letters
@export var drops_letters: bool = true

## Number of letters to drop (min)
@export var min_letters_dropped: int = 1

## Number of letters to drop (max)
@export var max_letters_dropped: int = 3

## Drop chance (0.0 to 1.0, 1.0 = always drop)
@export var drop_chance: float = 1.0

## Specific letters this enemy can drop (empty = random)
@export var possible_letters: Array[String] = []

## Drop spread radius - how far letters can scatter
@export var drop_spread_radius: float = 30.0

## SpriteFrames resource for this enemy type's animations
@export var sprite_frames: SpriteFrames = null

## Optional: Custom sprite texture/atlas
@export var sprite_texture: Texture2D = null

## Optional: Scale multiplier for sprite size
@export var sprite_scale: Vector2 = Vector2(1.0, 1.0)

## Optional: Color tint for the enemy
@export var color_tint: Color = Color.WHITE

## Sprite offset to align with collider (adjust if sprite and collider don't align)
## This is applied after sprite_frames are set to ensure proper alignment
@export var sprite_offset: Vector2 = Vector2.ZERO

## Letter pickup scene (can be set per enemy type or globally)
@export var letter_pickup_scene: PackedScene = null

## Projectile scene for ranged attacks (can be set per enemy type or globally)
@export var projectile_scene: PackedScene = null


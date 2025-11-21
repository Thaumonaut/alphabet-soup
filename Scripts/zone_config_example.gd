# ============================================
# ZONE CONFIGURATION EXAMPLE
# ============================================
# This file shows example configurations for different zones
# Copy these settings to your EnemySpawner nodes in the Inspector
#
# HOW TO USE:
# 1. Create a Node2D in your scene and attach the enemy_spawner.gd script
# 2. Configure the spawner using the settings below as a guide
# 3. Create enemy scenes (Slime, Zombie, Skeleton, Vampire) and assign them
# ============================================

# ============================================
# FAIRY FOREST ZONE (Weak Enemies)
# ============================================
# Zone Name: "Fairy Forest"
# Enemy Scenes: [SlimeScene, ZombieScene]
# Max Enemies: 5-8
# Spawn Interval Min: 4.0
# Spawn Interval Max: 10.0
# Spawn Radius: 150.0
# Initial Spawn Count: 2-3
# ============================================

# ============================================
# GRAVEYARD ZONE (Medium Enemies)
# ============================================
# Zone Name: "Graveyard"
# Enemy Scenes: [SkeletonScene, ZombieScene]
# Max Enemies: 4-6
# Spawn Interval Min: 5.0
# Spawn Interval Max: 12.0
# Spawn Radius: 120.0
# Initial Spawn Count: 2
# ============================================

# ============================================
# CRYPT ZONE (Strong Enemies)
# ============================================
# Zone Name: "Crypt"
# Enemy Scenes: [SkeletonScene, VampireScene]
# Max Enemies: 3-5
# Spawn Interval Min: 6.0
# Spawn Interval Max: 15.0
# Spawn Radius: 100.0
# Initial Spawn Count: 1-2
# ============================================

# ============================================
# SETUP INSTRUCTIONS
# ============================================
#
# 1. CREATE ENEMY SCENES:
#    - Create a scene for each enemy type (Slime, Zombie, Skeleton, Vampire)
#    - Each scene should have:
#      * CharacterBody2D (root node)
#      * enemy.gd script attached
#      * AnimatedSprite2D (optional)
#      * CollisionShape2D
#      * AttackArea (Area2D, optional for melee)
#      * ProjectileSpawn (Node2D, optional for ranged)
#
# 2. CONFIGURE EACH ENEMY TYPE:
#    - Slime: can_close_attack=true, can_ranged_attack=false, low health/damage
#    - Zombie: can_close_attack=true, can_ranged_attack=false, medium health/damage
#    - Skeleton: can_ranged_attack=true, assign projectile_scene, medium health
#    - Vampire: can_close_attack=true, can_ranged_attack=true, high health/damage
#
# 3. CREATE SPAWNER NODES:
#    - In your map scene, add Node2D nodes for each zone
#    - Attach enemy_spawner.gd script to each
#    - Position them where you want enemies to spawn
#    - Configure using the settings above
#
# 4. OPTIONAL: ADD SPAWN MARKERS:
#    - Add child Node2D nodes named "SpawnMarker" to define specific spawn points
#    - Or add nodes to "spawn_marker" group
#    - Spawner will use these instead of random positions
#
# 5. OPTIONAL: ADD SPAWN AREA:
#    - Add an Area2D child node named "SpawnArea"
#    - Add a CollisionShape2D to define the spawn region
#    - Enemies will spawn randomly within this area
# ============================================


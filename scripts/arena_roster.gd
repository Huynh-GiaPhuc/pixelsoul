extends RefCounted

# Exclusive to the top-down entrance rooms. Side-view guards keep their
# original act-specific skills in campaign_mobs.gd.
enum Role { LANCER, BULWARK, STALKER, ARCHER, MAULER, BINDER, WISP }
enum Move {
	THRUST, CHARGE, SWEEP, BASH, GUARD, SLAM, DASH, SLASH, FOLLOW_UP,
	ARROW, VOLLEY, POWER, CRUSH, QUAKE, SUMMON, BOLT, RITUAL, BITE,
}

const MONSTERS := {
	Role.LANCER: {"title": "Crimson Lancer", "hp": 100, "speed": 182, "radius": 20, "height": 78,
		"texture": preload("res://asset/enemies/crypt/lancer.png")},
	Role.BULWARK: {"title": "Iron Bulwark", "hp": 240, "speed": 94, "radius": 28, "height": 96,
		"texture": preload("res://asset/enemies/crypt/bulwark.png")},
	Role.STALKER: {"title": "Shadow Stalker", "hp": 75, "speed": 239, "radius": 18, "height": 68,
		"texture": preload("res://asset/enemies/crypt/stalker.png")},
	Role.ARCHER: {"title": "Hollow Archer", "hp": 85, "speed": 148, "radius": 21, "height": 75,
		"texture": preload("res://asset/enemies/crypt/archer.png")},
	Role.MAULER: {"title": "Abyss Mauler", "hp": 190, "speed": 81, "radius": 30, "height": 103,
		"texture": preload("res://asset/enemies/crypt/mauler.png")},
	Role.BINDER: {"title": "Soul Binder", "hp": 110, "speed": 130, "radius": 21, "height": 82,
		"texture": preload("res://asset/enemies/crypt/binder.png")},
	Role.WISP: {"title": "Lost Wisp", "hp": 25, "speed": 198, "radius": 13, "height": 47,
		"texture": preload("res://asset/enemies/crypt/wisp.png")},
}

# Reach is the radius for circles and length for lanes. Width is half the
# lane width. Warnings and hit tests read the same dimensions.
const MOVES := {
	Move.THRUST: {"title": "Đâm giáo", "windup": 0.42, "recovery": 0.66, "damage": 14, "reach": 157, "width": 18},
	Move.CHARGE: {"title": "Xung phong", "windup": 0.62, "recovery": 0.78, "damage": 18, "reach": 265, "width": 24},
	Move.SWEEP: {"title": "Quét giáo", "windup": 0.57, "recovery": 0.84, "damage": 16, "reach": 123},
	Move.BASH: {"title": "Húc khiên", "windup": 0.54, "recovery": 0.95, "damage": 15, "reach": 148, "width": 34},
	Move.GUARD: {"title": "Hộ vệ", "windup": 0.42, "recovery": 0.68, "reach": 49},
	Move.SLAM: {"title": "Dậm đất", "windup": 0.84, "recovery": 1.13, "damage": 21, "reach": 148},
	Move.DASH: {"title": "Lướt bóng", "windup": 0.44, "recovery": 0.28, "damage": 10, "reach": 224, "width": 19},
	Move.SLASH: {"title": "Song trảm I", "windup": 0.34, "damage": 12, "reach": 109, "width": 32},
	Move.FOLLOW_UP: {"title": "Song trảm II", "windup": 0.4, "recovery": 1.28, "damage": 14, "reach": 105},
	Move.ARROW: {"title": "Bắn nhanh", "windup": 0.39, "recovery": 1.15, "damage": 11, "speed": 350},
	Move.VOLLEY: {"title": "Mưa tên", "windup": 0.74, "recovery": 1.52, "damage": 12, "speed": 325},
	Move.POWER: {"title": "Xuyên tâm", "windup": 1.04, "recovery": 1.68, "damage": 24, "speed": 565},
	Move.CRUSH: {"title": "Búa nghiền", "windup": 0.94, "recovery": 1.16, "damage": 35, "reach": 97},
	Move.QUAKE: {"title": "Địa chấn", "windup": 1.12, "recovery": 1.45, "damage": 25, "reach": 207},
	Move.SUMMON: {"title": "Gọi hồn", "windup": 0.9, "recovery": 1.04, "reach": 58},
	Move.BOLT: {"title": "Hồn tiễn", "windup": 0.58, "recovery": 1.23, "damage": 14, "speed": 286},
	Move.RITUAL: {"title": "Hắc lễ", "windup": 1.14, "recovery": 1.46, "damage": 23, "reach": 99},
	Move.BITE: {"title": "Cắn", "windup": 0.39, "recovery": 1.08, "damage": 7, "reach": 106, "width": 16},
}

const WAVES := [
	[[Role.LANCER, Role.BULWARK, Role.ARCHER], [Role.MAULER, Role.STALKER, Role.BINDER]],
	[[Role.STALKER, Role.LANCER, Role.ARCHER], [Role.BULWARK, Role.ARCHER, Role.BINDER]],
	[[Role.MAULER, Role.LANCER, Role.STALKER], [Role.LANCER, Role.MAULER, Role.ARCHER, Role.LANCER]],
	[[Role.STALKER, Role.ARCHER, Role.STALKER], [Role.BINDER, Role.BULWARK, Role.STALKER, Role.ARCHER]],
	[[Role.BINDER, Role.LANCER, Role.ARCHER], [Role.STALKER, Role.MAULER, Role.LANCER],
		[Role.BULWARK, Role.BINDER, Role.MAULER]],
	[[Role.MAULER, Role.ARCHER, Role.MAULER], [Role.STALKER, Role.BINDER, Role.LANCER],
		[Role.LANCER, Role.MAULER, Role.BINDER, Role.STALKER]],
	[[Role.BULWARK, Role.LANCER, Role.ARCHER, Role.STALKER], [Role.MAULER, Role.BINDER, Role.STALKER],
		[Role.MAULER, Role.BULWARK, Role.BINDER, Role.ARCHER]],
]

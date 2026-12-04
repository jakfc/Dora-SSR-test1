-- [ts]: GameConfig.ts
local ____exports = {} -- 1
____exports.GameConfig = { -- 272
	WINDOW_WIDTH = 1920, -- 279
	WINDOW_HEIGHT = 1080, -- 280
	WINDOW_FULLSCREEN = false, -- 282
	SCREEN_WIDTH = 1280, -- 285
	SCREEN_HEIGHT = 720, -- 286
	MAP_WIDTH = 8000, -- 291
	GROUND_Y = 104, -- 297
	WATER = { -- 300
		SHORE_BAND = 26, -- 303
		REFLECT_SQUASH = 0.72, -- 305
		REFLECT_OPACITY = 0.42, -- 306
		COLOR_TOP = 4282150812, -- 308
		COLOR_DEEP = 4278917675, -- 309
		RIPPLE_COUNT = 11, -- 311
		GLINT_COUNT = 34, -- 313
		SWELL = 0.13 -- 315
	}, -- 315
	CAMERA_VIEW_WIDTH = 960, -- 320
	CAMERA_VIEW_HEIGHT = 520, -- 321
	CAMERA_MIN_X = 480, -- 322
	CAMERA_MAX_X = 7520, -- 324
	SAFE_LINE_X = 2350, -- 325
	SPAWN_EAST_X = 7820, -- 326
	SPAWN_WEST_X = 260, -- 327
	WEST_LANDING_DELAY_RATIO = 0.6, -- 329
	OUTER_ZONE_MIN_X = 600, -- 330
	OUTER_ZONE_MAX_X = 7500, -- 331
	INITIAL_SILVER = 8, -- 334
	INITIAL_FOOD = 120, -- 335
	INITIAL_MAX_POPULATION = 8, -- 336
	POPULATION_PER_HALL_LEVEL = 4, -- 337
	RECRUIT_VILLAGER_COST = 1, -- 340
	HOUSE_SLOTS = {{x = 3480, level = 1}, {x = 3650, level = 0}, {x = 3820, level = 0}, {x = 3990, level = 0}}, -- 360
	HOUSE_MAX_LEVEL = 3, -- 366
	HOUSE_CAPACITY_PER_LEVEL = 2, -- 368
	HOUSE_BASE_HP = 400, -- 369
	HOUSE_BUILD_COST = 6, -- 371
	HOUSE_UPGRADE_COST_LV2 = 8, -- 372
	HOUSE_UPGRADE_COST_LV3 = 18, -- 373
	HOUSE_SPAWN_SECONDS = 45, -- 377
	FOOD_PER_PERSON = 25, -- 379
	SILVER_NAME = "两", -- 384
	SILVER_BAG = 2, -- 386
	THROW_SECONDS = 0.45, -- 388
	THROW_RANGE = 150, -- 389
	BRIBE_RANGE = 300, -- 392
	BRIBE_COST = {SCOUT = 2, SAMURAI = 4, BOSS = 12}, -- 393
	BRIBE_RETREAT_SECONDS = 8, -- 395
	BRIBE_BOSS_STUN_SECONDS = 3.5, -- 396
	ANCESTRAL_HALL_BASE_HP = 1000, -- 398
	ANCESTRAL_HALL_UPGRADE_BASE_COST = 9, -- 399
	ANCESTRAL_HALL_MAX_LEVEL = 5, -- 400
	ANCESTRAL_HALL_HP_PER_LEVEL = 300, -- 401
	SPRING_BLESSING_HEAL_RATIO = 0.2, -- 402
	MORALE_ATTACK_PER_LEVEL = 0.12, -- 404
	MORALE_HP_PER_LEVEL = 0.08, -- 405
	ENEMY_HUNT_RANGE = 900, -- 409
	ENEMY_HUNT_SPEED_SCALE = 1.9, -- 411
	CONSTRUCTION_SECONDS = { -- 414
		HALL_UPGRADE = 16, -- 415
		EAST_GATE_UPGRADE = 14, -- 416
		INNER_GATE_UPGRADE = 14, -- 417
		INNER_GATE_REPAIR = 0, -- 418
		TOWER_UNLOCK = 12, -- 419
		TOWER_UPGRADE = 10, -- 420
		HOUSE_UPGRADE = 12, -- 421
		LAND_RECLAIM = 12, -- 422
		GATE_CANNON = 10, -- 423
		OUTER_GATE_UPGRADE = 15 -- 424
	}, -- 424
	BUILD_RATE_IDLE = 0.3, -- 427
	BUILD_RATE_PER_BUILDER = 0.7, -- 428
	BUILD_RATE_MAX = 2.5, -- 429
	BUILD_SITE_RADIUS = 70, -- 430
	BUILD_REQUIRES_BUILDER = true, -- 433
	BUILD_STALL_WITHOUT_BUILDER = true, -- 434
	BUILD_BUILDER_EXEMPT = {"HOUSE_UPGRADE"}, -- 443
	SCAFFOLD = { -- 446
		maxHeight = { -- 448
			HALL_UPGRADE = 150, -- 449
			EAST_GATE_UPGRADE = 200, -- 450
			INNER_GATE_UPGRADE = 190, -- 451
			TOWER_UNLOCK = 132, -- 452
			TOWER_UPGRADE = 132, -- 453
			HOUSE_UPGRADE = 92, -- 454
			LAND_RECLAIM = 40, -- 455
			GATE_CANNON = 274, -- 458
			OUTER_GATE_UPGRADE = 200 -- 460
		}, -- 460
		halfWidth = 32, -- 463
		poleWidth = 4, -- 464
		liftHeight = 20, -- 465
		teardownSeconds = 1.1, -- 469
		woodColor = 4289760090, -- 470
		braceColor = 4287328071, -- 471
		edgeColor = 4284103970, -- 472
		deckColor = 4291403882 -- 473
	}, -- 473
	RECRUIT_SECONDS = 3, -- 477
	RECRUIT_MAX_PENDING = 3, -- 478
	SALT_FETCH = { -- 481
		gatherSeconds = 3, -- 482
		carrySpeedScale = 0.62, -- 484
		panicSpeedScale = 1.35, -- 485
		dropSaltThreatRange = 520, -- 487
		yardOffsetMin = -260, -- 488
		yardOffsetMax = 260, -- 489
		tripSilver = 6, -- 490
		dropSilverIfCaught = 3 -- 491
	}, -- 491
	DUSK_RETURN_SECONDS = 12, -- 494
	CURFEW_ALERT_SECONDS = 10, -- 495
	INNER_GATE_BASE_HP = 600, -- 497
	INNER_GATE_UPGRADE_COST = 7, -- 498
	INNER_GATE_MAX_LEVEL = 3, -- 499
	INNER_GATE_DEFENSE_X = 2420, -- 504
	EAST_OUTER_GATE_BASE_HP = 900, -- 508
	EAST_OUTER_GATE_UPGRADE_BASE_COST = 9, -- 509
	EAST_OUTER_GATE_MAX_LEVEL = 3, -- 510
	EAST_OUTER_GATE_DEFENSE_X = 5250, -- 512
	EAST_GATE_BASE_HP = 800, -- 513
	PIER = { -- 517
		MAX_HP = 520, -- 519
		OFFSET_WEST = 70, -- 522
		OFFSET_EAST = 70, -- 523
		SABOTAGE_DAMAGE = 45, -- 525
		REPAIR_AMOUNT = 60, -- 526
		LANDING_BONUS_COUNT = 2, -- 528
		BROKEN_SIDE_RATIO = 0.35, -- 530
		REVENGE_DELAY_SECONDS = 25, -- 532
		REVENGE_COUNT = 3, -- 534
		HIT_DAMAGE = 45, -- 536
		HIT_BOX_HALF = 96, -- 538
		HIT_REACH = 46, -- 540
		HITS_PER_GUARD = 1, -- 542
		GUARD_PER_HIT = 3, -- 544
		GUARD_ALIVE_CAP = 18, -- 546
		GUARD_WAVE_MAX = 6, -- 548
		BREAK_GUARD_COUNT = 6, -- 550
		GUARD_SPAWN_OFFSET = 90, -- 552
		HIT_HP = 45, -- 554
		REPAIR_HP = 60, -- 555
		REPAIR_SILVER = 2, -- 556
		SQUAD_PER_FULL_PIER = 3 -- 557
	}, -- 557
	EAST_GATE_UPGRADE_BASE_COST = 8, -- 559
	EAST_GATE_MAX_LEVEL = 3, -- 560
	EAST_GATE_DEFENSE_X = 4910, -- 564
	TOWER_SLOTS = {{ -- 578
		id = "INNER_TOWER", -- 579
		x = 2770, -- 579
		defaultType = "CANNON", -- 579
		unlocked = false, -- 579
		unlockCost = 12 -- 579
	}}, -- 579
	TOWER_STATS = {CANNON = { -- 583
		name = "佛郎机炮台", -- 585
		baseHp = 560, -- 590
		range = 560, -- 591
		damage = 78, -- 592
		splashRadius = 130, -- 593
		cooldown = 2.8, -- 594
		upgradeCost = 14, -- 595
		color = 4283061608, -- 596
		garrisonSlots = 1 -- 598
	}}, -- 598
	TOWER_MAX_LEVEL = 2, -- 605
	TOWER_GEOMETRY = { -- 608
		bodyTop = 105, -- 610
		mouthY = 116, -- 612
		garrisonSpacing = 22, -- 614
		labelY = 150, -- 616
		labelYManned = 172, -- 617
		cannonFlightSpeed = 480 -- 619
	}, -- 619
	WALL_WALK = { -- 649
		lift = 177, -- 669
		postCount = 8, -- 671
		slotsPerPost = 1, -- 673
		rangeBonus = 1.15, -- 675
		cityPad = 60, -- 677
		patrolHalfSpan = 96, -- 690
		patrolSpeedScale = 0.5 -- 697
	}, -- 697
	GATE_CANNON = { -- 700
		mouthLocal = 34, -- 712
		topLocal = 56.5, -- 714
		standoffX = 46, -- 716
		cost = 9, -- 718
		maxPerGate = 1 -- 722
	}, -- 722
	GATE_CANNON_SLOTS = {{id = "GATE_CANNON_EAST", gate = "EAST_GATE", type = "CANNON", mountGround = 218}, {id = "GATE_CANNON_OUTER", gate = "EAST_OUTER_GATE", type = "CANNON", mountGround = 222}}, -- 725
	MUZZLE_SMOKE = {frames = {"fx_gun_smoke", "fx_gun_smoke_02", "fx_gun_smoke_03", "fx_gun_smoke_04"}, stepSeconds = 0.07, muzzleX = 28, rise = 26}, -- 730
	QILIN = {TOWER_RANGE = 560, DAMAGE_SCALE = 1.6}, -- 748
	GAME_SPEED = 0.6, -- 761
	ANIM_TIME_SCALE = 1 / 0.6, -- 764
	RECLAIM = { -- 767
		MAX_LEVEL = 3, -- 768
		COST = {PADDY = 6, SALT = 7}, -- 770
		SECONDS = {PADDY = 11, SALT = 13}, -- 772
		PADDY_YIELD_PER_LEVEL = 15, -- 774
		SALT_YIELD_PER_LEVEL = 6, -- 776
		START_LEVEL = {WEST_SALT_FLAT = 1, EAST_SALT_FLAT = 1} -- 786
	}, -- 786
	FOG_ZONES = {{ -- 790
		id = "WEST_WILD", -- 791
		name = "西滩荒野", -- 791
		x = 600, -- 791
		width = 1650, -- 791
		startRevealed = false -- 791
	}, { -- 791
		id = "FORTRESS", -- 793
		name = "永昌堡", -- 793
		x = 2250, -- 793
		width = 3180, -- 793
		startRevealed = true -- 793
	}, { -- 793
		id = "EAST_WILD", -- 795
		name = "东滩荒野", -- 795
		x = 5430, -- 795
		width = 2020, -- 795
		startRevealed = false -- 795
	}, { -- 795
		id = "EAST_SEA", -- 796
		name = "东海", -- 796
		x = 7450, -- 796
		width = 550, -- 796
		startRevealed = false -- 796
	}}, -- 796
	FOG_REVEAL_RADIUS = 120, -- 799
	TOTAL_NIGHTS = 8, -- 802
	DAY_DURATION = 66, -- 803
	DUSK_WARNING_TIME = 10, -- 804
	FOOD_CONSUME_INTERVAL = 5, -- 805
	FOOD_CONSUME_PER_COMBAT_UNIT = 2, -- 806
	SCAVENGE_SALT_SILVER = 4, -- 809
	SCAVENGE_WOOD_REPAIR = 2, -- 810
	SCAVENGE_COUNT_PER_DAY = 4, -- 811
	PLAYER = { -- 814
		name = "王叔杲", -- 815
		title = "筑堡总指挥", -- 816
		startX = 3388, -- 818
		moveSpeed = 320, -- 819
		interactRange = 95, -- 820
		dashDistance = 110, -- 821
		attackRange = 120, -- 822
		attackDamage = 45, -- 823
		knockbackDistance = 65, -- 824
		attackCooldown = 1.2, -- 825
		lightRange = 82, -- 827
		lightDamage = 24, -- 828
		lightKnockback = 22, -- 829
		lightCooldown = 0.42, -- 830
		auraRadius = 250, -- 831
		auraAttackSpeedBonus = 0.3, -- 832
		auraDuration = 5, -- 833
		rallyCooldown = 4, -- 834
		color = 4292441862, -- 835
		maxHp = 200, -- 837
		hurtInvulnSeconds = 0.6, -- 839
		reviveDelaySeconds = 6, -- 841
		reviveHpRatio = 0.4, -- 843
		desperateThreshold = 0.3, -- 845
		desperateAttackScale = 1.5 -- 846
	}, -- 846
	PLAYER_XP = { -- 853
		base = 40, -- 855
		growth = 1.3, -- 856
		maxLevel = 12, -- 858
		choices = 3, -- 860
		xpPerHp = 0.12 -- 866
	}, -- 866
	ROGUE_CARDS = { -- 872
		{ -- 873
			id = "FIST_HEAVY", -- 873
			name = "力贯千斤", -- 873
			desc = "重拳伤害 +25%", -- 873
			stat = "fistDamage", -- 873
			value = 1.25, -- 873
			maxStacks = 3, -- 873
			weight = 10 -- 873
		}, -- 873
		{ -- 874
			id = "FIST_QUICK", -- 874
			name = "连环快拳", -- 874
			desc = "轻拳伤害 +20%", -- 874
			stat = "lightDamage", -- 874
			value = 1.2, -- 874
			maxStacks = 3, -- 874
			weight = 10 -- 874
		}, -- 874
		{ -- 875
			id = "FIST_REACH", -- 875
			name = "梢子鞭长", -- 875
			desc = "出手距离 +18", -- 875
			stat = "attackRange", -- 875
			value = 18, -- 875
			maxStacks = 3, -- 875
			weight = 8 -- 875
		}, -- 875
		{ -- 876
			id = "BODY_IRON", -- 876
			name = "铜皮铁骨", -- 876
			desc = "气血上限 +40", -- 876
			stat = "maxHp", -- 876
			value = 40, -- 876
			maxStacks = 4, -- 876
			weight = 10 -- 876
		}, -- 876
		{ -- 877
			id = "STEP_QILIN", -- 877
			name = "麒麟健步", -- 877
			desc = "移速 +12%", -- 877
			stat = "moveSpeed", -- 877
			value = 1.12, -- 877
			maxStacks = 3, -- 877
			weight = 8 -- 877
		}, -- 877
		{ -- 878
			id = "BREATH_SHORT", -- 878
			name = "换气归元", -- 878
			desc = "拳脚与号令冷却 -15%", -- 878
			stat = "cooldown", -- 878
			value = 0.85, -- 878
			maxStacks = 3, -- 878
			weight = 9 -- 878
		}, -- 878
		{ -- 879
			id = "ARM_SHOCK", -- 879
			name = "震字诀", -- 879
			desc = "击退距离 +20", -- 879
			stat = "knockback", -- 879
			value = 20, -- 879
			maxStacks = 2, -- 879
			weight = 6 -- 879
		}, -- 879
		{ -- 880
			id = "DRUM_WIDE", -- 880
			name = "鼓角相闻", -- 880
			desc = "集结光环半径 +40", -- 880
			stat = "auraRadius", -- 880
			value = 40, -- 880
			maxStacks = 2, -- 880
			weight = 7 -- 880
		}, -- 880
		{ -- 881
			id = "BLOOD_HEAL", -- 881
			name = "饮血止渴", -- 881
			desc = "每杀一敌回 4 气血", -- 881
			stat = "healOnKill", -- 881
			value = 4, -- 881
			maxStacks = 2, -- 881
			weight = 7 -- 881
		}, -- 881
		{ -- 882
			id = "SPOILS_SILVER", -- 882
			name = "缴获赃银", -- 882
			desc = "每杀一敌 +1 白银", -- 882
			stat = "silverOnKill", -- 882
			value = 1, -- 882
			maxStacks = 2, -- 882
			weight = 6 -- 882
		} -- 882
	}, -- 882
	MAP_LANDMARKS = { -- 886
		WEST_COAST = { -- 887
			id = "WEST_COAST", -- 888
			name = "西湾登陆点", -- 889
			subtitle = "倭寇西面登岸处", -- 890
			x = 300, -- 891
			width = 300, -- 892
			height = 80, -- 893
			color = 4280176249, -- 894
			description = "西面海域，倭寇船只由此登岸，向西城墙横推。", -- 895
			interactHint = "西海前哨：倭寇亦从此面上岸，两面受敌。" -- 896
		}, -- 896
		ANCESTRAL_HALL = { -- 898
			id = "ANCESTRAL_HALL", -- 899
			name = "王氏宗祠", -- 900
			subtitle = "江南故宫 · 核心", -- 901
			x = 3240, -- 902
			width = 180, -- 903
			height = 180, -- 904
			color = 4288359468, -- 905
			description = "英桥王氏宗祠，基地核心。耐久归零则堡破人亡。", -- 906
			interactHint = "[E] 投银招募族丁（1 两一人）/ 置办【木锤】(3银) 派工匠 / 升级宗祠" -- 907
		}, -- 907
		WEST_PADDY = { -- 909
			id = "WEST_PADDY", -- 910
			name = "堡内西水田", -- 911
			subtitle = "荒地 · 待开垦", -- 912
			x = 2990, -- 913
			width = 190, -- 914
			height = 44, -- 915
			color = 4285047639, -- 916
			description = "内城水门东侧的堡内荒滩。城墙护着，倭寇上不了手；须由工匠投银开垦成水田，农夫方能耕作产粮。", -- 917
			interactHint = "[E] 投银开垦水田，再置办【锄头】派农夫耕作。", -- 918
			reclaimable = "PADDY" -- 919
		}, -- 919
		SALT_OFFICE = { -- 921
			id = "SALT_OFFICE", -- 922
			name = "永嘉场盐课司", -- 923
			subtitle = "白银命脉", -- 924
			x = 2580, -- 927
			width = 170, -- 928
			height = 130, -- 929
			color = 4292260714, -- 930
			description = "灶户须出城赴盐田装盐，再背回盐课司入库。一趟来回三十余秒，黄昏来不及回城的盐丁会被倭寇所杀。", -- 931
			interactHint = "[E] 置办【盐铲】 (3白银) -> 闲置族丁转为灶户，出城取盐" -- 932
		}, -- 932
		INNER_GATE = { -- 934
			id = "INNER_GATE", -- 935
			name = "内城水门与作坊", -- 936
			subtitle = "第二道防线", -- 937
			x = 2350, -- 938
			width = 130, -- 939
			height = 190, -- 940
			color = 4284114802, -- 941
			description = "工匠作坊与水门铁闸。所有营建与升级工程都在此调度，工匠越多工期越短。铁闸与东门瓮城同构：开着族丁能出城往西拾荒，关着就把西面来敌挡在门外。", -- 942
			interactHint = "[E] 开关水门 / 加固水门 / 修筑内城炮台" -- 943
		}, -- 943
		MAIN_WALL = { -- 945
			id = "MAIN_WALL", -- 946
			name = "主城墙 · 校场", -- 947
			subtitle = "十八号包干分段", -- 948
			x = 4620, -- 949
			width = 180, -- 950
			height = 150, -- 951
			color = 4285628566, -- 952
			description = "依十八号分段包干制筑成的主墙校场，可整备乡兵与王家拳武师。", -- 953
			interactHint = "[E] 置办【长枪】(3银) 乡兵 / 【红绸拳谱】(6银) 拳师 / 【弓】(1银) 弓手" -- 954
		}, -- 954
		EAST_OUTER_GATE = { -- 956
			id = "EAST_OUTER_GATE", -- 957
			name = "东门瓮城 · 外门", -- 958
			subtitle = "大门 · 迎敌面", -- 959
			x = 5320, -- 962
			width = 160, -- 963
			height = 230, -- 964
			color = 4282337884, -- 965
			description = "瓮城大门，东向第一道防线。门外是滩涂，门内是口袋：放贼兵进来再关门歼灭。", -- 966
			interactHint = "[E] 开关外门 / 加固外门 / 在外门顶架佛郎机炮" -- 967
		}, -- 967
		EAST_GATE = { -- 969
			id = "EAST_GATE", -- 970
			name = "环海楼 · 东门内门", -- 971
			subtitle = "内门 · 第二道核心防线", -- 972
			x = 4980, -- 974
			width = 140, -- 975
			height = 220, -- 976
			color = 4283061608, -- 977
			description = "环海楼踞瓮城内门，永昌堡东向最后一道核心防线。外门若破，此处是唯一的墙。入夜前务必关闭城门！", -- 978
			interactHint = "[E] 开关内门 / 加固内门 / 在内门顶架佛郎机炮" -- 979
		}, -- 979
		EAST_PADDY = { -- 981
			id = "EAST_PADDY", -- 982
			name = "堡内东水田", -- 983
			subtitle = "荒地 · 待开垦", -- 984
			x = 4190, -- 985
			width = 190, -- 986
			height = 44, -- 987
			color = 4285047639, -- 988
			description = "民居街东头的堡内荒滩，同样在城墙之内；须投银开垦成水田，农夫方能耕作产粮。", -- 989
			interactHint = "[E] 投银开垦水田，再置办【锄头】派农夫耕作。", -- 990
			reclaimable = "PADDY" -- 991
		}, -- 991
		WEST_SALT_FLAT = { -- 993
			id = "WEST_SALT_FLAT", -- 994
			name = "西滩盐田", -- 995
			subtitle = "盐田 · 灶户取盐处", -- 996
			x = 1200, -- 997
			width = 470, -- 998
			height = 28, -- 999
			color = 4290223992, -- 1000
			description = "西面滩涂，**开局已开垦成盐田**（第十九轮修：文案曾承诺「置办盐铲 → 出城取盐」，但开局是荒地 ⇒ 灶户一分钱也赚不到）。等级越高、每趟出盐越多，可投银升到 Lv.3。", -- 1001
			interactHint = "[E] 置办【盐铲】派灶户晒盐 / 投银升级盐田 / 重布滩头鹿砦", -- 1002
			reclaimable = "SALT" -- 1003
		}, -- 1003
		EAST_SALT_FLAT = { -- 1005
			id = "EAST_SALT_FLAT", -- 1006
			name = "东滩盐田", -- 1007
			subtitle = "盐田 · 灶户取盐处", -- 1008
			x = 6050, -- 1011
			width = 560, -- 1012
			height = 28, -- 1013
			color = 4290223992, -- 1014
			description = "东面滩涂，灶户在此装盐（**开局已开垦**）；散落无主盐包(+4银)与漂流木料(+2修复)。黄昏前须全员撤回城内。", -- 1015
			interactHint = "[E] 置办【盐铲】派灶户晒盐 / 投银升级盐田 / 重布滩头鹿砦", -- 1016
			reclaimable = "SALT" -- 1017
		}, -- 1017
		EAST_COAST = { -- 1019
			id = "EAST_COAST", -- 1020
			name = "东海登陆点", -- 1021
			subtitle = "倭寇东面登岸处", -- 1022
			x = 7700, -- 1023
			width = 300, -- 1024
			height = 80, -- 1025
			color = 4280176249, -- 1026
			description = "倭寇船只夜袭登岸之所，黑夜降临时倭寇由此涌来。", -- 1027
			interactHint = "东海前哨，严防倭寇夜袭。" -- 1028
		}, -- 1028
		WEST_PIER = { -- 1032
			id = "WEST_PIER", -- 1033
			name = "西滩倭寇码头", -- 1034
			subtitle = "贼船靠岸的栈桥", -- 1035
			x = 560, -- 1036
			width = 220, -- 1037
			height = 150, -- 1038
			color = 4283054888, -- 1039
			description = "西面这一段栈桥一直留着没动：贼船靠在这里，鬼子从这里下滩。", -- 1040
			interactHint = "对淮栈桥出拳 [空格] 或麒麟步 [J] 可砍断它；按 [E] 花 2 两修桥。" -- 1041
		}, -- 1041
		EAST_PIER = { -- 1043
			id = "EAST_PIER", -- 1044
			name = "东滩倭寇码头", -- 1045
			subtitle = "贼船靠岸的栈桥", -- 1046
			x = 7440, -- 1047
			width = 220, -- 1048
			height = 150, -- 1049
			color = 4283054888, -- 1050
			description = "东面这一段栈桥一直留着没动：贼船靠在这里，鬼子从这里下滩。", -- 1051
			interactHint = "对淮栈桥出拳 [空格] 或麒麟步 [J] 可砍断它；按 [E] 花 2 两修桥。" -- 1052
		} -- 1052
	}, -- 1052
	COMBAT_FX = { -- 1067
		hitFlashSeconds = 0.18, -- 1071
		hitFlashRgb = {255, 255, 255}, -- 1075
		parryFlashRgb = {144, 205, 243}, -- 1077
		slashArt = "fx_slash", -- 1079
		slashOffsetX = 26, -- 1080
		slashY = 32, -- 1081
		slashLife = 0.2, -- 1082
		slashGrow = 0.35, -- 1083
		fistShockArt = "fx_shockwave", -- 1085
		fistShockLife = 0.26, -- 1086
		fistShockGrow = 0.7 -- 1087
	}, -- 1087
	KUNG_FU_SKILL = {radius = 130, damageRatio = 0.75, everyHits = 3, heal = 15}, -- 1098
	QI_WAVE = { -- 1116
		range = 240, -- 1118
		speed = 300, -- 1120
		damage = 26, -- 1122
		cooldown = 1.7, -- 1124
		pierce = 2, -- 1126
		mouthY = 30, -- 1128
		width = 34, -- 1130
		height = 46, -- 1131
		hitHalf = 16 -- 1133
	}, -- 1133
	TRAP = { -- 1154
		radius = 60, -- 1156
		slowScale = 0.55, -- 1158
		damagePerSecond = 18, -- 1160
		durability = 12, -- 1162
		rearmCost = 4, -- 1164
		SLOTS = {{id = "WEST_SALT_TRAP", x = 1620, homeLandmark = "WEST_SALT_FLAT"}, {id = "EAST_SALT_TRAP", x = 6550, homeLandmark = "EAST_SALT_FLAT"}}, -- 1166
		startDurability = 12, -- 1171
		bodyWidth = 54, -- 1173
		bodyHeight = 30, -- 1174
		color = 4287328071, -- 1175
		borderColor = 4283054888 -- 1176
	}, -- 1176
	ROLES = { -- 1180
		IDLE = { -- 1181
			role = "IDLE", -- 1182
			name = "闲置族丁", -- 1183
			toolName = "无", -- 1184
			toolCost = 0, -- 1185
			color = 4291548640, -- 1186
			maxHp = 80, -- 1187
			moveSpeed = 130, -- 1188
			attackDamage = 5, -- 1189
			attackRange = 40, -- 1190
			attackInterval = 1.5, -- 1191
			produceInterval = 0, -- 1192
			produceAmount = 0, -- 1193
			repairPerSec = 0, -- 1194
			description = "在宗祠附近待命，会自动拾取场上空闲工具转职。" -- 1195
		}, -- 1195
		FARMER = { -- 1197
			role = "FARMER", -- 1198
			name = "水田农夫", -- 1199
			toolName = "锄头", -- 1200
			toolCost = 2, -- 1201
			color = 4282956664, -- 1202
			maxHp = 90, -- 1203
			moveSpeed = 135, -- 1204
			attackDamage = 6, -- 1205
			attackRange = 40, -- 1206
			attackInterval = 1.5, -- 1207
			produceInterval = 5, -- 1208
			produceAmount = 15, -- 1209
			repairPerSec = 0, -- 1210
			description = "白昼于堡内水田耕作，每5秒产出15粮草；入夜躲回宗祠。" -- 1211
		}, -- 1211
		SALT_WORKER = { -- 1213
			role = "SALT_WORKER", -- 1214
			name = "盐场灶户", -- 1215
			toolName = "盐铲", -- 1216
			toolCost = 3, -- 1217
			color = 4293708107, -- 1218
			maxHp = 90, -- 1219
			moveSpeed = 135, -- 1220
			attackDamage = 6, -- 1221
			attackRange = 40, -- 1222
			attackInterval = 1.5, -- 1223
			produceInterval = 3, -- 1224
			produceAmount = 6, -- 1225
			repairPerSec = 0, -- 1226
			description = "白昼出城到城外盐田装盐，再背回盐课司入库(每趟6银)。负重跑得慢，黄昏前赶不回来就会死在城外。" -- 1227
		}, -- 1227
		BUILDER = { -- 1229
			role = "BUILDER", -- 1230
			name = "筑城工匠", -- 1231
			toolName = "木锤", -- 1232
			toolCost = 3, -- 1233
			color = 4293757238, -- 1234
			maxHp = 110, -- 1235
			moveSpeed = 150, -- 1236
			attackDamage = 10, -- 1237
			attackRange = 45, -- 1238
			attackInterval = 1.4, -- 1239
			produceInterval = 0, -- 1240
			produceAmount = 0, -- 1241
			repairPerSec = 15, -- 1242
			description = "全天候巡检受损城门与敌台，每秒修复15点耐久；有在建工程时会先赶去工地，每名在场工匠使工期快 70%。" -- 1243
		}, -- 1243
		MILITIA = { -- 1245
			role = "MILITIA", -- 1246
			name = "永嘉场乡兵", -- 1247
			toolName = "长枪", -- 1248
			toolCost = 3, -- 1250
			color = 4282554849, -- 1251
			maxHp = 220, -- 1252
			moveSpeed = 165, -- 1253
			attackDamage = 28, -- 1254
			attackRange = 65, -- 1255
			attackInterval = 1, -- 1256
			produceInterval = 0, -- 1257
			produceAmount = 0, -- 1258
			repairPerSec = 0, -- 1259
			description = "白昼巡逻校场，夜晚列阵最前线防线持枪迎敌。" -- 1260
		}, -- 1260
		ARCHER = { -- 1262
			role = "ARCHER", -- 1263
			name = "弓手", -- 1264
			toolName = "弓", -- 1265
			toolCost = 1, -- 1267
			color = 4281905836, -- 1268
			maxHp = 70, -- 1269
			moveSpeed = 140, -- 1270
			attackDamage = 14, -- 1271
			attackRange = 180, -- 1273
			attackInterval = 1.4, -- 1274
			produceInterval = 0, -- 1275
			produceAmount = 0, -- 1276
			repairPerSec = 0, -- 1277
			description = "堡内最便宜的兵（1 两一张弓）。入夜登上城墙栈道的垛口远射：站在离地 236 的步道面上，平地贼兵够不着，射程还吃 1.15 倍高地加成；垛口只有 8 个，超编的只能退回地面列阵，那才是怕贴身的处境。白昼下墙回校场操练。" -- 1278
		}, -- 1278
		KUNG_FU = { -- 1280
			role = "KUNG_FU", -- 1281
			name = "王家拳武师", -- 1282
			toolName = "红绸拳谱", -- 1283
			toolCost = 6, -- 1285
			color = 4293213758, -- 1286
			maxHp = 320, -- 1287
			moveSpeed = 185, -- 1288
			attackDamage = 44, -- 1289
			attackRange = 92, -- 1291
			attackInterval = 0.9, -- 1292
			produceInterval = 0, -- 1293
			produceAmount = 0, -- 1294
			repairPerSec = 0, -- 1295
			description = "精锐护堡武师。拳长 92，每 3 记拳触发半径 130 的范围震击并回血 15；够不着时还能隔 240 单位放一道气劲波（26 伤、穿透 2 名），远近两档都拿得起。" -- 1296
		} -- 1296
	}, -- 1296
	ENEMIES = {SCOUT = { -- 1302
		type = "SCOUT", -- 1304
		name = "浪人斥候", -- 1305
		maxHp = 90, -- 1306
		moveSpeed = 120, -- 1307
		attackDamage = 14, -- 1308
		attackRange = 50, -- 1309
		attackInterval = 1.1, -- 1310
		rewardSilver = 1, -- 1311
		width = 28, -- 1312
		height = 52, -- 1313
		color = 4288641770 -- 1314
	}, SAMURAI = { -- 1314
		type = "SAMURAI", -- 1317
		name = "倭刀精锐", -- 1318
		maxHp = 210, -- 1319
		moveSpeed = 95, -- 1320
		attackDamage = 26, -- 1321
		attackRange = 60, -- 1322
		attackInterval = 1.25, -- 1323
		rewardSilver = 2, -- 1324
		width = 34, -- 1325
		height = 62, -- 1326
		color = 4291113008, -- 1327
		chargeSeconds = 0.6, -- 1330
		chargeDamageScale = 2, -- 1331
		warCryRadius = 260, -- 1333
		warCrySpeedScale = 1.35, -- 1334
		warCryCooldown = 9, -- 1335
		parryRatio = 0.22 -- 1337
	}, BOSS = { -- 1337
		type = "BOSS", -- 1340
		name = "倭酋统领", -- 1341
		maxHp = 780, -- 1342
		moveSpeed = 72, -- 1343
		attackDamage = 48, -- 1344
		attackRange = 75, -- 1345
		attackInterval = 1.5, -- 1346
		rewardSilver = 8, -- 1347
		width = 48, -- 1348
		height = 82, -- 1349
		color = 4285803050, -- 1350
		warCryRadius = 340, -- 1352
		warCrySpeedScale = 1.25, -- 1353
		warCryCooldown = 12, -- 1354
		parryRatio = 0.3 -- 1355
	}}, -- 1355
	NIGHT_WAVES = { -- 1360
		{ -- 1361
			night = 1, -- 1362
			title = "第一夜 · 初试堡墙", -- 1363
			historicalNote = "嘉靖三十七年，王叔杲辍试归乡，倡议筑堡自卫，初成东垣。", -- 1364
			victorySpeech = "「堡墙初立，小股倭探已退。然贼势方炽，速整农桑盐课以备大敌！」", -- 1365
			rewardSilver = 4, -- 1366
			groups = {{enemyType = "SCOUT", count = 4, interval = 1.8, delay = 0.5}, {enemyType = "SCOUT", count = 2, interval = 2, delay = 3}} -- 1367
		}, -- 1367
		{ -- 1372
			night = 2, -- 1373
			title = "第二夜 · 滩涂夜袭", -- 1374
			historicalNote = "贼众借潮汐登岸龙湾，直扑环海楼瓮城。", -- 1375
			victorySpeech = "「乡兵用命，东门无恙。盐课既入堡，军资渐丰！」", -- 1376
			rewardSilver = 5, -- 1377
			groups = {{enemyType = "SCOUT", count = 6, interval = 1.5, delay = 0.5}, {enemyType = "SAMURAI", count = 2, interval = 2.5, delay = 5}} -- 1378
		}, -- 1378
		{ -- 1383
			night = 3, -- 1384
			title = "第三夜 · 十八号齐心", -- 1385
			historicalNote = "王氏宗族依“十八号分段包干”之制，轮番登城御敌。", -- 1386
			victorySpeech = "「十八号族人同心协力，倭奴虽众，难越雷池一步！」", -- 1387
			rewardSilver = 6, -- 1388
			groups = {{enemyType = "SCOUT", count = 7, interval = 1.4, delay = 0.5}, {enemyType = "SAMURAI", count = 4, interval = 2, delay = 4}} -- 1389
		}, -- 1389
		{ -- 1394
			night = 4, -- 1395
			title = "第四夜 · 倭酋叩关", -- 1396
			historicalNote = "倭酋率精锐夜攻环海楼，炮石齐发，火光照彻永嘉场。", -- 1397
			victorySpeech = "「斩却倭酋前锋，环海楼巍然屹立！然大股贼寇尚在海上窥伺。」", -- 1398
			rewardSilver = 9, -- 1399
			groups = {{enemyType = "SCOUT", count = 6, interval = 1.3, delay = 0.5}, {enemyType = "SAMURAI", count = 4, interval = 1.8, delay = 3.5}, {enemyType = "BOSS", count = 1, interval = 1, delay = 9}} -- 1400
		}, -- 1400
		{ -- 1406
			night = 5, -- 1407
			title = "第五夜 · 断粮之忧", -- 1408
			historicalNote = "贼围堡外，欲断我粮道，幸赖堡内水田自给不绝。", -- 1409
			victorySpeech = "「堡中有田有盐，久困不乱。贼计既穷，其势必急！」", -- 1410
			rewardSilver = 8, -- 1411
			groups = {{enemyType = "SCOUT", count = 9, interval = 1.2, delay = 0.5}, {enemyType = "SAMURAI", count = 6, interval = 1.7, delay = 3}} -- 1412
		}, -- 1412
		{ -- 1417
			night = 6, -- 1418
			title = "第六夜 · 铁闸怒潮", -- 1419
			historicalNote = "东门激战正酣，内城水门铁闸与十二敌台互为犄角。", -- 1420
			victorySpeech = "「敌台箭雨如蝗，佛郎机炮震海，倭寇丧胆而逃！」", -- 1421
			rewardSilver = 9, -- 1422
			groups = {{enemyType = "SCOUT", count = 10, interval = 1, delay = 0.5}, {enemyType = "SAMURAI", count = 8, interval = 1.5, delay = 2.5}} -- 1423
		}, -- 1423
		{ -- 1428
			night = 7, -- 1429
			title = "第七夜 · 血战金岙志", -- 1430
			historicalNote = "念及王沛梅头殉国、王德金岙捐躯之烈，全堡义师无不奋勇当先。", -- 1431
			victorySpeech = "「先烈忠魂佑我英桥！明夜乃最后一战，务求全胜！」", -- 1432
			rewardSilver = 11, -- 1433
			groups = {{enemyType = "SCOUT", count = 12, interval = 0.9, delay = 0.5}, {enemyType = "SAMURAI", count = 10, interval = 1.4, delay = 2}} -- 1434
		}, -- 1434
		{ -- 1439
			night = 8, -- 1440
			title = "第八夜 · 八挫倭锋", -- 1441
			historicalNote = "永昌堡建成后八次击退倭寇大举进犯，保一方黎民平安，名垂青史。", -- 1442
			victorySpeech = "「八战八捷，倭患终靖！永昌堡铁血之名，从此永镇东南海疆！」", -- 1443
			rewardSilver = 15, -- 1444
			groups = {{enemyType = "SCOUT", count = 12, interval = 0.85, delay = 0.5}, {enemyType = "SAMURAI", count = 10, interval = 1.3, delay = 2}, {enemyType = "BOSS", count = 2, interval = 4.5, delay = 8}} -- 1445
		} -- 1445
	}, -- 1445
	HISTORY_CODEX = {{title = "英桥忠烈 · 王沛与王德", period = "明嘉靖三十七年（1558）", content = "嘉靖年间倭寇屡犯温州龙湾永嘉场。英桥王氏族长王沛于梅头迎敌殉国，乡贤王德于金岙力战捐躯，忠义精神激起全族筑堡抗倭之志。"}, {title = "请筑堡疏 · 散财筑城", period = "嘉靖三十七年夏", content = "王叔果上《请筑堡疏》请建御倭之堡；其弟王叔杲毅然辍试归乡，捐资七千余金，亲自主持筑堡大计。"}, {title = "十八号分段包干制", period = "筑城方略（历时11个月）", content = "永昌堡将城墙与防务划为十八号分段包干，全族分工协作，仅用十一个月便筑成石城，设四城门（东环海楼带瓮城）、四水门、十二敌台。"}, {title = "堡内自给 · 八挫倭锋", period = "嘉靖三十八年以后", content = "堡内迁入永嘉场盐课司与巡检司，辟水田以自给，外联大罗山、东海之险，先后八次击退倭寇大举进犯，保全一方生灵。"}}, -- 1454
	HISTORICAL_QUOTES = { -- 1477
		TITLE_SUBTITLE = "明嘉靖三十七年 · 温州龙湾永嘉场", -- 1478
		DUSK_WARNING = "黄昏钟响！天色将暗，请速按 [K] 召回城外族丁并关闭东门！", -- 1479
		CURFEW_WARNING = "日头将落，仍有族丁滞留城外！天黑前赶不回内城，必遭倭寇毒手——速按 [K] 鸣鼓召回！", -- 1480
		SALT_HAUL_LOST = "盐担失落城外……", -- 1481
		SALT_HAUL_ARRIVED = "盐担入库", -- 1482
		PROJECT_STARTED = "工程已开工，工匠会赶去施工（在工地左近可加快工期）。", -- 1483
		SPRING_BLESSING = "宗祠春祭祈福生效：全体义师恢复 20% 气血！", -- 1484
		LOW_FOOD_WARNING = "堡内粮草告罄！义师饥疲，攻击速度减半！", -- 1485
		VICTORY_EPILOGUE = "嘉靖三十七年始筑，十一个月功成；四门十二敌台，八挫倭锋，永昌之名震于浙东。", -- 1486
		DEFEAT_EPILOGUE = "宗祠倾颓，英桥沦陷……然忠义未泯，来日再聚族人，重筑永昌！" -- 1487
	} -- 1487
} -- 1487
--- 城墙栈道的垛口位（世界 x 列表）。
-- 由城墙的实际跨度推导，绝不手写死一组数：两端与 GameScene 铺墙时用的 cityMinX /
-- cityMaxX 同一套来源（INNER_GATE.x + cityPad / EAST_GATE.x - cityPad），改地标坐标
-- 站位自动跟上，不会飘到墙外。实测跨度 2410..4920，postCount 8 → 间距 358.6，
-- 首尾两位正好踩在两端的收柱上（lm_wall_end_w 跨 2410..2570、lm_wall_end_e 跨 4760..4920）。
-- 首次调用算一次并缓存：每帧要为全体弓手查位，不能重算。
local wallWalkPostCache = nil -- 1499
function ____exports.wallWalkPosts() -- 1501
	if wallWalkPostCache ~= nil then -- 1501
		return wallWalkPostCache -- 1502
	end -- 1502
	local walk = ____exports.GameConfig.WALL_WALK -- 1503
	local lm = ____exports.GameConfig.MAP_LANDMARKS -- 1504
	local minX = lm.INNER_GATE.x + walk.cityPad -- 1505
	local maxX = lm.EAST_GATE.x - walk.cityPad -- 1506
	local n = math.max( -- 1507
		1, -- 1507
		math.floor(walk.postCount) -- 1507
	) -- 1507
	local step = n > 1 and (maxX - minX) / (n - 1) or 0 -- 1508
	local list = {} -- 1509
	do -- 1509
		local i = 0 -- 1510
		while i < n do -- 1510
			list[#list + 1] = math.floor(minX + step * i + 0.5) -- 1510
			i = i + 1 -- 1510
		end -- 1510
	end -- 1510
	wallWalkPostCache = list -- 1511
	return list -- 1512
end -- 1501
--- 难度档位表。**HARD 的两根旋钮直接读顶层常量**（INITIAL_SILVER / DAY_DURATION），
-- NORMAL 用倍数推导 —— 都不抄数字，所以日后调基准值不必记得同步这张表（零漂移）。
-- 放在 GameConfig 对象之外：对象字面量里引用 GameConfig 自身会撞上 const 尚未初始化的
-- 死区（TDZ），这也是 wallWalkPosts() 用函数而不是字段的原因。
local difficultyProfileCache = nil -- 1521
function ____exports.difficultyProfiles() -- 1523
	if difficultyProfileCache ~= nil then -- 1523
		return difficultyProfileCache -- 1524
	end -- 1524
	difficultyProfileCache = { -- 1525
		NORMAL = { -- 1526
			id = "NORMAL", -- 1527
			name = "普通 · 捐资筑堡", -- 1528
			subtitle = "银钱宽裕 · 白昼悠长", -- 1529
			description = "起手银钱是困难档的 2.5 倍，白昼长一半：够你多招几轮族丁、多试几次错。" .. "倭寇的波次与凶狠程度一分不让 —— 八夜连挫倭锋照旧，只是白天更从容。", -- 1530
			initialSilver = math.floor(____exports.GameConfig.INITIAL_SILVER * 2.5 + 0.5), -- 1533
			dayDuration = math.floor(____exports.GameConfig.DAY_DURATION * 1.5 + 0.5) -- 1534
		}, -- 1534
		HARD = { -- 1536
			id = "HARD", -- 1537
			name = "困难 · 八挫倭锋", -- 1538
			subtitle = "史实口径 · 一分不让", -- 1539
			description = "本作现行全部数值：捐资七千余金折成起手八两，白昼六十六秒，八夜连挫倭锋。" .. "招一人、固一门都要算计，这才是王叔杲当年真过的日子。", -- 1540
			initialSilver = ____exports.GameConfig.INITIAL_SILVER, -- 1543
			dayDuration = ____exports.GameConfig.DAY_DURATION -- 1544
		} -- 1544
	} -- 1544
	return difficultyProfileCache -- 1547
end -- 1523
function ____exports.difficultyProfile(id) -- 1550
	return ____exports.difficultyProfiles()[id] -- 1551
end -- 1550
--- 标题面默认停在哪一档：HARD = 本作既有口径，不让老玩家在没留意时滑进普通档
____exports.DEFAULT_DIFFICULTY = "HARD" -- 1555
--- 选择面的展示顺序：先易后难，读法顺（不做「隐藏档位」，两档都摆在明面上）
____exports.DIFFICULTY_ORDER = {"NORMAL", "HARD"} -- 1558
--- 按 id 查卡（rogueOffer 存的是 id 字符串，不是对象，免得快照里塞结构体）
function ____exports.rogueCardById(id) -- 1561
	local cards = ____exports.GameConfig.ROGUE_CARDS -- 1562
	do -- 1562
		local i = 0 -- 1563
		while i < #cards do -- 1563
			if cards[i + 1].id == id then -- 1563
				return cards[i + 1] -- 1564
			end -- 1564
			i = i + 1 -- 1563
		end -- 1563
	end -- 1563
	return nil -- 1566
end -- 1561
return ____exports -- 1561
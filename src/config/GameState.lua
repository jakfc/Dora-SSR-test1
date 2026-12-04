-- [ts]: GameState.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__ArrayMap = ____lualib.__TS__ArrayMap -- 1
local __TS__ObjectKeys = ____lualib.__TS__ObjectKeys -- 1
local __TS__ArraySplice = ____lualib.__TS__ArraySplice -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ObjectDefineProperty = ____lualib.__TS__ObjectDefineProperty -- 1
local __TS__SetDescriptor = ____lualib.__TS__SetDescriptor -- 1
local ____exports = {} -- 1
local ____GameConfig = require("src.config.GameConfig") -- 1
local GameConfig = ____GameConfig.GameConfig -- 2
local difficultyProfile = ____GameConfig.difficultyProfile -- 4
local DEFAULT_DIFFICULTY = ____GameConfig.DEFAULT_DIFFICULTY -- 5
local rogueCardById = ____GameConfig.rogueCardById -- 6
--- 全局单例游戏状态
____exports.GameState = __TS__Class() -- 84
local GameState = ____exports.GameState -- 84
GameState.name = "GameState" -- 84
function GameState.prototype.____constructor(self) -- 213
	self.difficulty = DEFAULT_DIFFICULTY -- 95
	self.silver = GameConfig.INITIAL_SILVER -- 98
	self.food = GameConfig.INITIAL_FOOD -- 99
	self.day = 1 -- 102
	self.phase = "DAY" -- 103
	self.dayDuration = GameConfig.DAY_DURATION -- 105
	self.dayTimer = GameConfig.DAY_DURATION -- 106
	self.duskWarned = false -- 107
	self.playerXp = 0 -- 110
	self.playerLevel = 1 -- 111
	self.rogueStacks = {} -- 113
	self.rogueOffer = {} -- 115
	self.roguePending = 0 -- 117
	self.ancestralHallLevel = 1 -- 120
	self.ancestralHallMaxHp = GameConfig.ANCESTRAL_HALL_BASE_HP -- 121
	self.ancestralHallHp = GameConfig.ANCESTRAL_HALL_BASE_HP -- 122
	self.innerGateLevel = 1 -- 124
	self.innerGateMaxHp = GameConfig.INNER_GATE_BASE_HP -- 125
	self.innerGateHp = GameConfig.INNER_GATE_BASE_HP -- 126
	self.innerGateOpen = true -- 130
	self.eastGateLevel = 1 -- 132
	self.eastGateMaxHp = GameConfig.EAST_GATE_BASE_HP -- 133
	self.eastGateHp = GameConfig.EAST_GATE_BASE_HP -- 134
	self.eastGateOpen = true -- 135
	self.outerGateLevel = 1 -- 139
	self.outerGateMaxHp = GameConfig.EAST_OUTER_GATE_BASE_HP -- 140
	self.outerGateHp = GameConfig.EAST_OUTER_GATE_BASE_HP -- 141
	self.outerGateOpen = true -- 142
	self.pierMaxHp = GameConfig.PIER.MAX_HP -- 147
	self.westPierHp = GameConfig.PIER.MAX_HP -- 148
	self.eastPierHp = GameConfig.PIER.MAX_HP -- 149
	self.pierRevenge = {W = 0, E = 0} -- 170
	self.towers = {} -- 184
	self.projects = {} -- 187
	self.recruits = {} -- 188
	self.villagers = {} -- 191
	self.houses = {} -- 194
	self.landLevels = {} -- 196
	self.explored = {} -- 198
	self.donations = {} -- 200
	self.houseSpawnTimer = 0 -- 202
	self.houseSpawnCursor = 0 -- 204
	self.totalKills = 0 -- 207
	self.wavesCleared = 0 -- 208
	self.toolsCrafted = 0 -- 209
	self.silverEarned = 0 -- 210
	self.isVictory = false -- 211
	self:reset() -- 214
end -- 213
function GameState.prototype.pierHpOf(self, side) -- 151
	return side == "W" and self.westPierHp or self.eastPierHp -- 152
end -- 151
function GameState.prototype.setPierHp(self, side, hp) -- 155
	local clamped = math.max( -- 156
		0, -- 156
		math.min( -- 156
			self.pierMaxHp, -- 156
			math.floor(hp + 0.5) -- 156
		) -- 156
	) -- 156
	if side == "W" then -- 156
		self.westPierHp = clamped -- 157
	else -- 157
		self.eastPierHp = clamped -- 158
	end -- 158
end -- 155
function GameState.prototype.pierAlive(self, side) -- 162
	return self:pierHpOf(side) > 0 -- 163
end -- 162
function GameState.prototype.addPierRevenge(self, side, count) -- 172
	if count <= 0 then -- 172
		return -- 173
	end -- 173
	local ____self_pierRevenge_0, ____side_1 = self.pierRevenge, side -- 173
	____self_pierRevenge_0[____side_1] = ____self_pierRevenge_0[____side_1] + count -- 174
end -- 172
function GameState.prototype.takePierRevenge(self, side) -- 178
	local n = self.pierRevenge[side] -- 179
	self.pierRevenge[side] = 0 -- 180
	return n -- 181
end -- 178
function GameState.prototype.setDifficulty(self, id) -- 222
	self.difficulty = id -- 223
	local profile = difficultyProfile(id) -- 224
	self.silver = profile.initialSilver -- 225
	self.dayDuration = profile.dayDuration -- 226
	self.dayTimer = profile.dayDuration -- 227
end -- 222
function GameState.prototype.rogueStack(self, id) -- 231
	return self.rogueStacks[id] or 0 -- 232
end -- 231
function GameState.prototype.xpToNext(self) -- 236
	local cfg = GameConfig.PLAYER_XP -- 237
	if self.playerLevel >= cfg.maxLevel then -- 237
		return 0 -- 238
	end -- 238
	return math.floor(cfg.base * cfg.growth ^ (self.playerLevel - 1) + 0.5) -- 239
end -- 236
function GameState.prototype.addXp(self, amount) -- 246
	local cfg = GameConfig.PLAYER_XP -- 247
	if amount <= 0 then -- 247
		return 0 -- 248
	end -- 248
	if self.playerLevel >= cfg.maxLevel then -- 248
		return 0 -- 249
	end -- 249
	self.playerXp = self.playerXp + amount -- 250
	local levels = 0 -- 251
	while self.playerLevel < cfg.maxLevel and self.playerXp >= self:xpToNext() do -- 251
		self.playerXp = self.playerXp - self:xpToNext() -- 254
		self.playerLevel = self.playerLevel + 1 -- 255
		levels = levels + 1 -- 256
	end -- 256
	if levels > 0 then -- 256
		self.roguePending = self.roguePending + levels -- 259
		if #self.rogueOffer == 0 then -- 259
			self:rollRogueOffer() -- 260
		end -- 260
	end -- 260
	return levels -- 262
end -- 246
function GameState.prototype.rollRogueOffer(self) -- 269
	local cfg = GameConfig.PLAYER_XP -- 270
	local cards = GameConfig.ROGUE_CARDS -- 271
	local picked = {} -- 272
	do -- 272
		local k = 0 -- 273
		while k < cfg.choices do -- 273
			local eligible = {} -- 274
			local total = 0 -- 275
			do -- 275
				local i = 0 -- 276
				while i < #cards do -- 276
					do -- 276
						local c = cards[i + 1] -- 277
						local dup = false -- 278
						do -- 278
							local j = 0 -- 279
							while j < #picked do -- 279
								if picked[j + 1] == c.id then -- 279
									dup = true -- 280
								end -- 280
								j = j + 1 -- 279
							end -- 279
						end -- 279
						if dup then -- 279
							goto __continue25 -- 282
						end -- 282
						if self:rogueStack(c.id) >= c.maxStacks then -- 282
							goto __continue25 -- 283
						end -- 283
						eligible[#eligible + 1] = c -- 284
						total = total + c.weight -- 285
					end -- 285
					::__continue25:: -- 285
					i = i + 1 -- 276
				end -- 276
			end -- 276
			if #eligible == 0 then -- 276
				break -- 287
			end -- 287
			local roll = total > 0 and math.random() * total or 0 -- 288
			local idx = #eligible - 1 -- 290
			do -- 290
				local i = 0 -- 291
				while i < #eligible do -- 291
					roll = roll - eligible[i + 1].weight -- 292
					if roll <= 0 then -- 292
						idx = i -- 294
						break -- 295
					end -- 295
					i = i + 1 -- 291
				end -- 291
			end -- 291
			picked[#picked + 1] = eligible[idx + 1].id -- 298
			k = k + 1 -- 273
		end -- 273
	end -- 273
	self.rogueOffer = picked -- 300
	return picked -- 301
end -- 269
function GameState.prototype.chooseRogue(self, id) -- 308
	if self.roguePending <= 0 then -- 308
		return false -- 309
	end -- 309
	local inOffer = false -- 310
	do -- 310
		local i = 0 -- 311
		while i < #self.rogueOffer do -- 311
			if self.rogueOffer[i + 1] == id then -- 311
				inOffer = true -- 312
			end -- 312
			i = i + 1 -- 311
		end -- 311
	end -- 311
	if not inOffer then -- 311
		return false -- 314
	end -- 314
	local card = rogueCardById(id) -- 315
	if card == nil then -- 315
		return false -- 316
	end -- 316
	if self:rogueStack(id) >= card.maxStacks then -- 316
		return false -- 317
	end -- 317
	self.rogueStacks[id] = self:rogueStack(id) + 1 -- 318
	self.roguePending = math.max(0, self.roguePending - 1) -- 319
	self.rogueOffer = {} -- 320
	if self.roguePending > 0 then -- 320
		self:rollRogueOffer() -- 321
	end -- 321
	return true -- 322
end -- 308
function GameState.prototype.rogueMul(self, stat) -- 326
	local cards = GameConfig.ROGUE_CARDS -- 327
	local m = 1 -- 328
	do -- 328
		local i = 0 -- 329
		while i < #cards do -- 329
			do -- 329
				local c = cards[i + 1] -- 330
				if c.stat ~= stat then -- 330
					goto __continue46 -- 331
				end -- 331
				local stacks = self:rogueStack(c.id) -- 332
				do -- 332
					local k = 0 -- 333
					while k < stacks do -- 333
						m = m * c.value -- 333
						k = k + 1 -- 333
					end -- 333
				end -- 333
			end -- 333
			::__continue46:: -- 333
			i = i + 1 -- 329
		end -- 329
	end -- 329
	return m -- 335
end -- 326
function GameState.prototype.rogueAdd(self, stat) -- 339
	local cards = GameConfig.ROGUE_CARDS -- 340
	local a = 0 -- 341
	do -- 341
		local i = 0 -- 342
		while i < #cards do -- 342
			do -- 342
				local c = cards[i + 1] -- 343
				if c.stat ~= stat then -- 343
					goto __continue52 -- 344
				end -- 344
				a = a + c.value * self:rogueStack(c.id) -- 345
			end -- 345
			::__continue52:: -- 345
			i = i + 1 -- 342
		end -- 342
	end -- 342
	return a -- 347
end -- 339
function GameState.prototype.reset(self) -- 350
	local profile = difficultyProfile(self.difficulty) -- 354
	self.silver = profile.initialSilver -- 355
	self.food = GameConfig.INITIAL_FOOD -- 356
	self.day = 1 -- 358
	self.phase = "DAY" -- 359
	self.dayDuration = profile.dayDuration -- 360
	self.dayTimer = profile.dayDuration -- 361
	self.duskWarned = false -- 362
	self.playerXp = 0 -- 365
	self.playerLevel = 1 -- 366
	self.rogueStacks = {} -- 367
	self.rogueOffer = {} -- 368
	self.roguePending = 0 -- 369
	self.ancestralHallLevel = 1 -- 371
	self.ancestralHallMaxHp = GameConfig.ANCESTRAL_HALL_BASE_HP -- 372
	self.ancestralHallHp = GameConfig.ANCESTRAL_HALL_BASE_HP -- 373
	self.innerGateLevel = 1 -- 375
	self.innerGateMaxHp = GameConfig.INNER_GATE_BASE_HP -- 376
	self.innerGateHp = GameConfig.INNER_GATE_BASE_HP -- 377
	self.innerGateOpen = true -- 378
	self.eastGateLevel = 1 -- 380
	self.eastGateMaxHp = GameConfig.EAST_GATE_BASE_HP -- 381
	self.eastGateHp = GameConfig.EAST_GATE_BASE_HP -- 382
	self.eastGateOpen = true -- 383
	self.outerGateLevel = 1 -- 385
	self.outerGateMaxHp = GameConfig.EAST_OUTER_GATE_BASE_HP -- 386
	self.outerGateHp = GameConfig.EAST_OUTER_GATE_BASE_HP -- 387
	self.outerGateOpen = true -- 388
	self.pierMaxHp = GameConfig.PIER.MAX_HP -- 390
	self.pierRevenge = {W = 0, E = 0} -- 391
	self.westPierHp = GameConfig.PIER.MAX_HP -- 392
	self.eastPierHp = GameConfig.PIER.MAX_HP -- 393
	local geo = GameConfig.TOWER_GEOMETRY -- 395
	self.towers = __TS__ArrayMap( -- 396
		GameConfig.TOWER_SLOTS, -- 396
		function(____, slot) -- 396
			local stats = GameConfig.TOWER_STATS[slot.defaultType] -- 397
			return { -- 398
				id = slot.id, -- 399
				x = slot.x, -- 400
				type = slot.defaultType, -- 401
				unlocked = slot.unlocked, -- 402
				unlockCost = slot.unlockCost, -- 403
				level = 1, -- 404
				hp = stats.baseHp, -- 405
				maxHp = stats.baseHp, -- 406
				mountY = GameConfig.GROUND_Y, -- 408
				mouthY = geo.mouthY, -- 409
				deckY = geo.bodyTop, -- 410
				deckX = 0 -- 411
			} -- 411
		end -- 396
	) -- 396
	for ____, slot in ipairs(GameConfig.GATE_CANNON_SLOTS) do -- 416
		local stats = GameConfig.TOWER_STATS[slot.type] -- 417
		local ____self_towers_2 = self.towers -- 417
		____self_towers_2[#____self_towers_2 + 1] = { -- 418
			id = slot.id, -- 419
			x = GameConfig.MAP_LANDMARKS[slot.gate].x, -- 420
			type = slot.type, -- 421
			unlocked = false, -- 422
			unlockCost = GameConfig.GATE_CANNON.cost, -- 423
			level = 1, -- 424
			hp = stats.baseHp, -- 425
			maxHp = stats.baseHp, -- 426
			gateMount = slot.gate, -- 427
			mountY = GameConfig.GROUND_Y + slot.mountGround, -- 428
			mouthY = GameConfig.GATE_CANNON.mouthLocal, -- 429
			deckY = 0, -- 431
			deckX = GameConfig.GATE_CANNON.standoffX -- 432
		} -- 432
	end -- 432
	self.projects = {} -- 436
	self.recruits = {} -- 437
	self.villagers = {} -- 438
	self.houses = __TS__ArrayMap( -- 439
		GameConfig.HOUSE_SLOTS, -- 439
		function(____, slot, i) return { -- 439
			index = i, -- 440
			x = slot.x, -- 441
			level = slot.level, -- 442
			hp = GameConfig.HOUSE_BASE_HP, -- 443
			maxHp = GameConfig.HOUSE_BASE_HP -- 444
		} end -- 444
	) -- 444
	self.donations = {} -- 446
	self.houseSpawnTimer = 0 -- 447
	self.houseSpawnCursor = 0 -- 448
	self.landLevels = {} -- 452
	for ____, id in ipairs(__TS__ObjectKeys(GameConfig.MAP_LANDMARKS)) do -- 453
		if GameConfig.MAP_LANDMARKS[id].reclaimable ~= nil then -- 453
			self.landLevels[id] = 0 -- 454
		end -- 454
	end -- 454
	local startLevels = GameConfig.RECLAIM.START_LEVEL -- 456
	for ____, id in ipairs(__TS__ObjectKeys(startLevels)) do -- 457
		do -- 457
			local lv = startLevels[id] -- 458
			if self.landLevels[id] == nil then -- 458
				goto __continue62 -- 460
			end -- 460
			self.landLevels[id] = math.max( -- 461
				0, -- 461
				math.min(GameConfig.RECLAIM.MAX_LEVEL, lv) -- 461
			) -- 461
		end -- 461
		::__continue62:: -- 461
	end -- 461
	self.explored = {} -- 464
	for ____, z in ipairs(GameConfig.FOG_ZONES) do -- 465
		self.explored[z.id] = z.startRevealed == true -- 465
	end -- 465
	self.totalKills = 0 -- 466
	self.wavesCleared = 0 -- 467
	self.toolsCrafted = 0 -- 468
	self.silverEarned = 0 -- 469
	self.isVictory = false -- 470
end -- 350
function GameState.prototype.tickHouses(self, dt) -- 516
	local born = {} -- 517
	if self.freeSlots <= 0 or #self.houses == 0 then -- 517
		self.houseSpawnTimer = 0 -- 519
		return born -- 520
	end -- 520
	self.houseSpawnTimer = self.houseSpawnTimer + dt -- 522
	while self.houseSpawnTimer >= GameConfig.HOUSE_SPAWN_SECONDS and self.freeSlots > 0 do -- 522
		self.houseSpawnTimer = self.houseSpawnTimer - GameConfig.HOUSE_SPAWN_SECONDS -- 524
		local homeIdx = self.houseSpawnCursor % #self.houses -- 528
		do -- 528
			local tries = 0 -- 529
			while tries < #self.houses and self.houses[homeIdx + 1].level <= 0 do -- 529
				homeIdx = (homeIdx + 1) % #self.houses -- 530
				tries = tries + 1 -- 529
			end -- 529
		end -- 529
		local house = self.houses[homeIdx + 1] -- 532
		self.houseSpawnCursor = self.houseSpawnCursor + 1 -- 533
		born[#born + 1] = {x = house.x + 26} -- 534
	end -- 534
	return born -- 536
end -- 516
function GameState.prototype.donationOf(self, key) -- 546
	local v = self.donations[key] -- 547
	return v == nil and 0 or v -- 548
end -- 546
function GameState.prototype.addDonation(self, key, amount) -- 552
	local next = self:donationOf(key) + amount -- 553
	self.donations[key] = next -- 554
	return next -- 555
end -- 552
function GameState.prototype.clearDonation(self, key) -- 559
	self.donations[key] = 0 -- 560
end -- 559
function GameState.prototype.hasProject(self, kind, towerId) -- 578
	if towerId == nil then -- 578
		towerId = "" -- 578
	end -- 578
	for ____, p in ipairs(self.projects) do -- 579
		if p.kind == kind and p.towerId == towerId then -- 579
			return true -- 580
		end -- 580
	end -- 580
	return false -- 582
end -- 578
function GameState.prototype.startProject(self, kind, label, x, seconds, targetLevel, towerId) -- 585
	if towerId == nil then -- 585
		towerId = "" -- 591
	end -- 591
	local project = { -- 593
		kind = kind, -- 594
		towerId = towerId, -- 595
		label = label, -- 596
		x = x, -- 597
		remain = seconds, -- 598
		total = seconds, -- 599
		targetLevel = targetLevel, -- 600
		workers = 0, -- 601
		hammerTimer = 0.6 -- 602
	} -- 602
	local ____self_projects_3 = self.projects -- 602
	____self_projects_3[#____self_projects_3 + 1] = project -- 604
	return project -- 605
end -- 585
function GameState.prototype.tickProjects(self, dt) -- 619
	if #self.projects == 0 then -- 619
		return {} -- 620
	end -- 620
	local stalled = GameConfig.BUILD_STALL_WITHOUT_BUILDER and self.builderCount == 0 -- 623
	local done = {} -- 624
	do -- 624
		local i = #self.projects - 1 -- 625
		while i >= 0 do -- 625
			local p = self.projects[i + 1] -- 626
			local rate = GameConfig.BUILD_RATE_IDLE + p.workers * GameConfig.BUILD_RATE_PER_BUILDER -- 627
			if rate > GameConfig.BUILD_RATE_MAX then -- 627
				rate = GameConfig.BUILD_RATE_MAX -- 628
			end -- 628
			if stalled then -- 628
				rate = 0 -- 629
			end -- 629
			p.remain = p.remain - rate * dt -- 630
			if not stalled then -- 630
				p.hammerTimer = p.hammerTimer + dt -- 632
			end -- 632
			if p.remain <= 0 then -- 632
				p.remain = 0 -- 634
				__TS__ArraySplice(self.projects, i, 1) -- 635
				done[#done + 1] = p -- 636
			end -- 636
			i = i - 1 -- 625
		end -- 625
	end -- 625
	return done -- 639
end -- 619
function GameState.prototype.startRecruit(self) -- 644
	local ____self_recruits_4 = self.recruits -- 644
	____self_recruits_4[#____self_recruits_4 + 1] = {remain = GameConfig.RECRUIT_SECONDS, total = GameConfig.RECRUIT_SECONDS} -- 645
end -- 644
function GameState.prototype.tickRecruits(self, dt) -- 652
	if #self.recruits == 0 then -- 652
		return 0 -- 653
	end -- 653
	local arrived = 0 -- 654
	do -- 654
		local i = #self.recruits - 1 -- 655
		while i >= 0 do -- 655
			local r = self.recruits[i + 1] -- 656
			r.remain = r.remain - dt -- 657
			if r.remain <= 0 then -- 657
				__TS__ArraySplice(self.recruits, i, 1) -- 659
				arrived = arrived + 1 -- 660
			end -- 660
			i = i - 1 -- 655
		end -- 655
	end -- 655
	return arrived -- 663
end -- 652
function GameState.prototype.landLevelOf(self, id) -- 677
	local v = self.landLevels[id] -- 678
	return v == nil and 0 or v -- 679
end -- 677
function GameState.prototype.isLandReady(self, id) -- 683
	return self:landLevelOf(id) > 0 -- 684
end -- 683
function GameState.prototype.landPlots(self, kind) -- 688
	local out = {} -- 689
	for ____, id in ipairs(__TS__ObjectKeys(GameConfig.MAP_LANDMARKS)) do -- 690
		if GameConfig.MAP_LANDMARKS[id].reclaimable == kind then -- 690
			out[#out + 1] = id -- 691
		end -- 691
	end -- 691
	return out -- 693
end -- 688
function GameState.prototype.isExplored(self, zoneId) -- 710
	return self.explored[zoneId] == true -- 711
end -- 710
function GameState.prototype.revealZone(self, zoneId) -- 715
	if self.explored[zoneId] == true then -- 715
		return false -- 716
	end -- 716
	self.explored[zoneId] = true -- 717
	return true -- 718
end -- 715
function GameState.prototype.addSilver(self, amount) -- 730
	if amount <= 0 then -- 730
		return -- 731
	end -- 731
	self.silver = self.silver + amount -- 732
	self.silverEarned = self.silverEarned + amount -- 733
end -- 730
function GameState.prototype.spendSilver(self, amount) -- 736
	if self.silver < amount then -- 736
		return false -- 737
	end -- 737
	self.silver = self.silver - amount -- 738
	return true -- 739
end -- 736
function GameState.prototype.addFood(self, amount) -- 742
	if amount <= 0 then -- 742
		return -- 743
	end -- 743
	self.food = self.food + amount -- 744
end -- 742
function GameState.prototype.consumeFood(self, amount) -- 747
	self.food = math.max(0, self.food - amount) -- 748
end -- 747
function GameState.prototype.getFrontDefenseX(self) -- 752
	local sealed = self.outerGateHp > 0 and not self.outerGateOpen and self.eastGateHp > 0 and not self.eastGateOpen -- 753
	if sealed then -- 753
		return GameConfig.EAST_OUTER_GATE_DEFENSE_X -- 756
	end -- 756
	if self.outerGateHp > 0 and not self.outerGateOpen then -- 756
		return GameConfig.EAST_OUTER_GATE_DEFENSE_X -- 759
	end -- 759
	if self.eastGateHp > 0 and not self.eastGateOpen then -- 759
		return GameConfig.EAST_GATE_DEFENSE_X -- 762
	end -- 762
	return GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + 60 -- 764
end -- 752
function GameState.prototype.getWestDefenseX(self) -- 776
	if self.innerGateHp > 0 and not self.innerGateOpen then -- 776
		return GameConfig.INNER_GATE_DEFENSE_X -- 778
	end -- 778
	return GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x - 60 -- 780
end -- 776
function GameState.prototype.getRoleCount(self, role) -- 783
	local count = 0 -- 784
	for ____, v in ipairs(self.villagers) do -- 785
		if v.role == role then -- 785
			count = count + 1 -- 786
		end -- 786
	end -- 786
	return count -- 788
end -- 783
GameState._instance = nil -- 783
__TS__ObjectDefineProperty( -- 783
	GameState, -- 783
	"instance", -- 783
	{get = function(self) -- 783
		if not ____exports.GameState._instance then -- 783
			____exports.GameState._instance = __TS__New(____exports.GameState) -- 89
		end -- 89
		return ____exports.GameState._instance -- 91
	end} -- 91
) -- 91
__TS__SetDescriptor( -- 91
	GameState.prototype, -- 91
	"maxPopulation", -- 91
	{get = function(self) -- 91
		local byHouse = self.housingCapacity -- 478
		local byFood = self.foodCapacity -- 479
		return byHouse < byFood and byHouse or byFood -- 480
	end}, -- 480
	true -- 480
) -- 480
__TS__SetDescriptor( -- 480
	GameState.prototype, -- 480
	"housingCapacity", -- 480
	{get = function(self) -- 480
		local total = 0 -- 485
		for ____, h in ipairs(self.houses) do -- 486
			total = total + h.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL -- 486
		end -- 486
		return total -- 487
	end}, -- 487
	true -- 487
) -- 487
__TS__SetDescriptor( -- 487
	GameState.prototype, -- 487
	"foodCapacity", -- 487
	{get = function(self) -- 487
		return math.floor(self.food / GameConfig.FOOD_PER_PERSON) -- 492
	end}, -- 492
	true -- 492
) -- 492
__TS__SetDescriptor( -- 492
	GameState.prototype, -- 492
	"moraleBonus", -- 492
	{get = function(self) -- 492
		return (self.ancestralHallLevel - 1) * GameConfig.MORALE_ATTACK_PER_LEVEL -- 497
	end}, -- 497
	true -- 497
) -- 497
__TS__SetDescriptor( -- 497
	GameState.prototype, -- 497
	"moraleHpBonus", -- 497
	{get = function(self) -- 497
		return (self.ancestralHallLevel - 1) * GameConfig.MORALE_HP_PER_LEVEL -- 502
	end}, -- 502
	true -- 502
) -- 502
__TS__SetDescriptor( -- 502
	GameState.prototype, -- 502
	"freeSlots", -- 502
	{get = function(self) -- 502
		return self.maxPopulation - self.populationCount - #self.recruits -- 507
	end}, -- 507
	true -- 507
) -- 507
__TS__SetDescriptor( -- 507
	GameState.prototype, -- 507
	"houseSpawnProgress", -- 507
	{get = function(self) -- 507
		return math.max( -- 541
			0, -- 541
			math.min(1, self.houseSpawnTimer / GameConfig.HOUSE_SPAWN_SECONDS) -- 541
		) -- 541
	end}, -- 541
	true -- 541
) -- 541
__TS__SetDescriptor( -- 541
	GameState.prototype, -- 541
	"stragglerCount", -- 541
	{get = function(self) -- 541
		local westWallX = GameConfig.MAP_LANDMARKS.INNER_GATE.x -- 565
		local eastWallX = GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x -- 568
		local count = 0 -- 569
		for ____, v in ipairs(self.villagers) do -- 570
			if v.hp > 0 and (v.x < westWallX or v.x > eastWallX) then -- 570
				count = count + 1 -- 571
			end -- 571
		end -- 571
		return count -- 573
	end}, -- 573
	true -- 573
) -- 573
__TS__SetDescriptor( -- 573
	GameState.prototype, -- 573
	"builderCount", -- 573
	{get = function(self) -- 573
		return self:getRoleCount("BUILDER") -- 616
	end}, -- 616
	true -- 616
) -- 616
__TS__SetDescriptor( -- 616
	GameState.prototype, -- 616
	"populationCount", -- 616
	{get = function(self) -- 616
		return #self.villagers -- 667
	end}, -- 667
	true -- 667
) -- 667
__TS__SetDescriptor( -- 667
	GameState.prototype, -- 667
	"isLowFood", -- 667
	{get = function(self) -- 667
		return self.food <= 0 -- 671
	end}, -- 671
	true -- 671
) -- 671
__TS__SetDescriptor( -- 671
	GameState.prototype, -- 671
	"paddyLevels", -- 671
	{get = function(self) -- 671
		local total = 0 -- 698
		for ____, id in ipairs(self:landPlots("PADDY")) do -- 699
			total = total + self:landLevelOf(id) -- 699
		end -- 699
		return total -- 700
	end}, -- 700
	true -- 700
) -- 700
__TS__SetDescriptor( -- 700
	GameState.prototype, -- 700
	"saltLevels", -- 700
	{get = function(self) -- 700
		local total = 0 -- 705
		for ____, id in ipairs(self:landPlots("SALT")) do -- 706
			total = total + self:landLevelOf(id) -- 706
		end -- 706
		return total -- 707
	end}, -- 707
	true -- 707
) -- 707
__TS__SetDescriptor( -- 707
	GameState.prototype, -- 707
	"foggedCount", -- 707
	{get = function(self) -- 707
		local n = 0 -- 723
		for ____, z in ipairs(GameConfig.FOG_ZONES) do -- 724
			if self.explored[z.id] ~= true then -- 724
				n = n + 1 -- 725
			end -- 725
		end -- 725
		return n -- 727
	end}, -- 727
	true -- 727
) -- 727
return ____exports -- 727
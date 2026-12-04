-- [ts]: Villager.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__MathSign = ____lualib.__TS__MathSign -- 1
local __TS__SetDescriptor = ____lualib.__TS__SetDescriptor -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Color = ____Dora.Color -- 1
local DrawNode = ____Dora.DrawNode -- 1
local Label = ____Dora.Label -- 1
local Node = ____Dora.Node -- 1
local Vec2 = ____Dora.Vec2 -- 1
local ____GameConfig = require("src.config.GameConfig") -- 2
local GameConfig = ____GameConfig.GameConfig -- 2
local wallWalkPosts = ____GameConfig.wallWalkPosts -- 2
local ____GameState = require("src.config.GameState") -- 3
local GameState = ____GameState.GameState -- 3
local ____Assets = require("src.config.Assets") -- 5
local animAccByMove = ____Assets.animAccByMove -- 5
local animAccByTime = ____Assets.animAccByTime -- 5
local animFrameOf = ____Assets.animFrameOf -- 5
local artAnimCount = ____Assets.artAnimCount -- 5
local artAnimFace = ____Assets.artAnimFace -- 5
local artAnimInto = ____Assets.artAnimInto -- 5
local artHide = ____Assets.artHide -- 5
local artReady = ____Assets.artReady -- 5
local artSprite = ____Assets.artSprite -- 5
local ____Sound = require("src.audio.Sound") -- 6
local soundSfx = ____Sound.soundSfx -- 6
local ____Fx = require("src.ui.Fx") -- 7
local playFx = ____Fx.playFx -- 7
local ____HitFlash = require("src.ui.HitFlash") -- 8
local additiveBlend = ____HitFlash.additiveBlend -- 8
local HitFlashFx = ____HitFlash.HitFlashFx -- 8
--- 箭矢飞行速度（世界单位/秒）。
-- 敌台箭楼与弓手共用一个箭速，所以只写在这里由 DefenseTower 引入，免得两处各存一份。
-- TODO(主控): 要当可调平衡数值的话，请挪进 GameConfig 并删掉这个常量。
____exports.ARROW_FLIGHT_SPEED = 680 -- 57
--- 弓手出手点高度（族丁躯干 0~52 的胸口，与程序化画法同源；站位几何，非平衡数值）
local ARCHER_MOUTH_Y = 34 -- 60
--- 箭影的半长与描边半径（无贴图时的回退画法，与敌台箭影同档）
local ARROW_STREAK_HALF = 8 -- 63
local ARROW_STREAK_RADIUS = 2 -- 64
--- 列阵站位的横向间距（沿用乡兵列阵的那个 16；站位几何，非平衡数值）
local RANK_SPACING = 16 -- 67
--- 箭矢命中的击退（与乡兵近战同档：把贼推开一点，脆皮才拉得开距离）
local ARROW_KNOCKBACK = 12 -- 70
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 85
	local verts = { -- 94
		Vec2(x, y), -- 94
		Vec2(x + w, y), -- 94
		Vec2(x + w, y + h), -- 94
		Vec2(x, y + h) -- 94
	} -- 94
	if borderColor ~= nil then -- 94
		draw:drawPolygon( -- 96
			verts, -- 96
			Color(fillColor), -- 96
			1, -- 96
			Color(borderColor) -- 96
		) -- 96
	else -- 96
		draw:drawPolygon( -- 98
			verts, -- 98
			Color(fillColor) -- 98
		) -- 98
	end -- 98
end -- 85
--- 城墙栈道的垛口占名表：下标 = 垛口号，值 = 占位记录。名额是整面墙的全局资源，
-- 单个弓手自己数不清，所以放模块级。
-- ⚠ 存引用而不是存 id：存 id 的话阵亡后旧 id 会继续占位，而引用能当场验出 dead。
-- 取位时校验老主人还作不作数（空 / 阵亡 / 位不对 / 就是自己）即可自愈，不必谁来回收。
-- ⚠ 遍历长度必须取 wallWalkPosts().length，不能取这张表的 #t：没写过的数组槽读出来
-- 是 nil，拿 #wallPostOwners 当名额会飘。
-- ⚠ 换场景必须调 clearWallPosts()：重整旗鼓后旧族丁既没死也没下墙，不清就是永久占位。
local wallPostOwners = {} -- 121
--- 取第 i 个垛口的占位记录，没有就当场建一条（只建不删，长度永远不超过垛口数）
local function wallPostClaim(i) -- 124
	local rec = wallPostOwners[i + 1] -- 125
	if rec ~= nil then -- 125
		return rec -- 126
	end -- 126
	local made = {holder = nil} -- 127
	wallPostOwners[i + 1] = made -- 128
	return made -- 129
end -- 124
--- 清空全部垛口占位：GameScene 每次搭场景时调一次。
-- 模块级的表认不得新族丁，而旧族丁不会自己下墙 —— 不清就是在「重整旗鼓」之后
-- 一个弓手都上不了墙。探针造隔离实例前也要先调它，否则上一轮的占位会脏读。
function ____exports.clearWallPosts() -- 137
	local posts = wallWalkPosts() -- 138
	do -- 138
		local i = 0 -- 139
		while i < #posts do -- 139
			wallPostClaim(i).holder = nil -- 139
			i = i + 1 -- 139
		end -- 139
	end -- 139
end -- 137
--- 族丁实体与职业 AI 状态机
____exports.Villager = __TS__Class() -- 145
local Villager = ____exports.Villager -- 145
Villager.name = "Villager" -- 145
function Villager.prototype.____constructor(self, startX, role) -- 220
	if role == nil then -- 220
		role = "IDLE" -- 220
	end -- 220
	self.role = "IDLE" -- 155
	self.dead = false -- 159
	self.carrying = false -- 161
	self.garrisonTowerId = nil -- 166
	self.garrisonStandX = 0 -- 168
	self.garrisonLift = 0 -- 170
	self.wallPostIdx = -1 -- 177
	self.wallStandX = 0 -- 179
	self.wallLift = 0 -- 181
	self.wallPatrolTargetX = nil -- 188
	self.arrows = {} -- 190
	self.waves = {} -- 192
	self.waveTimer = 0 -- 194
	self.shockwaveTotal = 0 -- 196
	self.rallyTargetX = nil -- 203
	self.rallyTimer = 0 -- 204
	self.saltTimer = 0 -- 205
	self.produceTimer = 0 -- 207
	self.attackTimer = 0 -- 208
	self.attackCount = 0 -- 209
	self.repairAccum = 0 -- 210
	self.shockwaveTimer = 0 -- 211
	self.animName = "" -- 214
	self.animAcc = 0 -- 215
	self.facing = 1 -- 218
	local ____exports_Villager_0, ____nextId_1 = ____exports.Villager, "nextId" -- 218
	local ____exports_Villager_nextId_2 = ____exports_Villager_0[____nextId_1] -- 218
	____exports_Villager_0[____nextId_1] = ____exports_Villager_nextId_2 + 1 -- 218
	self.id = ____exports_Villager_nextId_2 -- 221
	self.x = startX -- 222
	self.animPrevX = startX -- 223
	self.wanderTargetX = startX -- 224
	local cfg = GameConfig.ROLES[role] -- 225
	self.role = role -- 226
	local hpScale = 1 + GameState.instance.moraleHpBonus -- 228
	self.maxHp = math.floor(cfg.maxHp * hpScale + 0.5) -- 229
	self.hp = self.maxHp -- 230
	self.node = Node() -- 232
	self.node.x = self.x -- 233
	self.node.y = GameConfig.GROUND_Y -- 234
	self.bodyDraw = DrawNode() -- 236
	self.node:addChild(self.bodyDraw) -- 237
	self.artNode = Node() -- 240
	self.node:addChild(self.artNode) -- 241
	self.projDraw = DrawNode() -- 244
	self.node:addChild(self.projDraw) -- 245
	self.waveDraw = DrawNode() -- 248
	self.waveDraw.blendFunc = additiveBlend() -- 249
	self.node:addChild(self.waveDraw) -- 250
	self.flash = __TS__New(HitFlashFx, self.artNode) -- 253
	self.roleLabel = Label("sarasa-mono-sc-regular", 13) -- 255
	self.roleLabel.y = 62 -- 256
	self.node:addChild(self.roleLabel) -- 257
	self:refreshVisual() -- 259
end -- 220
function Villager.prototype.changeRole(self, newRole) -- 262
	self.role = newRole -- 263
	self:leaveWall() -- 265
	local cfg = GameConfig.ROLES[newRole] -- 266
	local ratio = self.maxHp > 0 and self.hp / self.maxHp or 1 -- 267
	self.maxHp = math.floor(cfg.maxHp * (1 + GameState.instance.moraleHpBonus) + 0.5) -- 268
	self.hp = math.max( -- 269
		20, -- 269
		math.floor(self.maxHp * ratio + 0.5) -- 269
	) -- 269
	self.produceTimer = 0 -- 270
	self.attackTimer = 0 -- 271
	self.attackCount = 0 -- 272
	self.carrying = false -- 273
	self.saltTimer = 0 -- 274
	self:refreshVisual() -- 275
end -- 262
function Villager.prototype.orderRally(self, targetX, duration) -- 278
	if duration == nil then -- 278
		duration = 4 -- 278
	end -- 278
	self.rallyTargetX = targetX + (self.id % 5 - 2) * 18 -- 279
	self.rallyTimer = duration -- 280
end -- 278
function Villager.prototype.boardTower(self, towerId, standX, lift) -- 301
	self:leaveWall() -- 303
	self.garrisonTowerId = towerId -- 304
	self.garrisonStandX = standX -- 305
	self.garrisonLift = lift -- 306
	self.x = standX -- 307
	self.animPrevX = standX -- 308
	self.rallyTimer = 0 -- 309
	self.rallyTargetX = nil -- 310
	self:syncNodePos() -- 311
	self:refreshVisual() -- 312
end -- 301
function Villager.prototype.leaveTower(self) -- 316
	if self.garrisonTowerId == nil then -- 316
		return -- 317
	end -- 317
	self.garrisonTowerId = nil -- 318
	self.garrisonLift = 0 -- 319
	self.rallyTimer = 0 -- 320
	self.rallyTargetX = nil -- 321
	self:syncNodePos() -- 322
	self:refreshVisual() -- 323
end -- 316
function Villager.prototype.claimWallPost(self) -- 330
	if self.wallPostIdx >= 0 then -- 330
		return self.wallPostIdx -- 331
	end -- 331
	local posts = wallWalkPosts() -- 332
	do -- 332
		local i = 0 -- 333
		while i < #posts do -- 333
			local rec = wallPostClaim(i) -- 334
			local owner = rec.holder -- 335
			if owner == nil or owner.dead or owner.wallPostIdx ~= i or owner == self then -- 335
				rec.holder = self -- 342
				self.wallPostIdx = i -- 343
				return i -- 344
			end -- 344
			i = i + 1 -- 333
		end -- 333
	end -- 333
	return -1 -- 347
end -- 330
function Villager.prototype.boardWall(self, idx) -- 355
	local posts = wallWalkPosts() -- 356
	local safeIdx = math.max( -- 357
		0, -- 357
		math.min(#posts - 1, idx) -- 357
	) -- 357
	local standX = posts[safeIdx + 1] -- 358
	self:leaveTower() -- 359
	self.wallPostIdx = safeIdx -- 360
	wallPostClaim(safeIdx).holder = self -- 361
	self.wallStandX = standX -- 362
	self.wallLift = GameConfig.WALL_WALK.lift -- 363
	self.wallPatrolTargetX = nil -- 365
	self.x = standX -- 366
	self.animPrevX = standX -- 367
	self.rallyTimer = 0 -- 368
	self.rallyTargetX = nil -- 369
	self:syncNodePos() -- 370
	self:refreshVisual() -- 371
end -- 355
function Villager.prototype.leaveWall(self) -- 375
	if self.wallPostIdx < 0 then -- 375
		return -- 376
	end -- 376
	local idx = self.wallPostIdx -- 377
	local rec = wallPostClaim(idx) -- 378
	if rec.holder == self then -- 378
		rec.holder = nil -- 379
	end -- 379
	self.wallPostIdx = -1 -- 380
	self.wallStandX = 0 -- 381
	self.wallLift = 0 -- 382
	self.wallPatrolTargetX = nil -- 383
	self:syncNodePos() -- 384
	self:refreshVisual() -- 385
end -- 375
function Villager.prototype.wallPatrolLo(self) -- 392
	local posts = wallWalkPosts() -- 393
	return math.max(posts[1], self.wallStandX - GameConfig.WALL_WALK.patrolHalfSpan) -- 394
end -- 392
function Villager.prototype.wallPatrolHi(self) -- 398
	local posts = wallWalkPosts() -- 399
	local last = #posts - 1 -- 400
	return math.min(posts[last + 1], self.wallStandX + GameConfig.WALL_WALK.patrolHalfSpan) -- 401
end -- 398
function Villager.prototype.patrolWall(self, dt) -- 411
	local lo = self:wallPatrolLo() -- 412
	local hi = self:wallPatrolHi() -- 413
	local target = self.wallPatrolTargetX -- 414
	if target == nil then -- 414
		target = self.id % 2 == 0 and hi or lo -- 417
	end -- 417
	if self:moveToward(target, dt, GameConfig.WALL_WALK.patrolSpeedScale) then -- 417
		target = target >= hi and lo or hi -- 421
	end -- 421
	self.wallPatrolTargetX = target -- 423
end -- 411
function Villager.prototype.markTowerShot(self) -- 427
	if self.dead or self.garrisonTowerId == nil then -- 427
		return -- 428
	end -- 428
	self.attackTimer = GameConfig.ROLES[self.role].attackInterval -- 429
end -- 427
function Villager.prototype.healPercent(self, ratio) -- 432
	if self.dead then -- 432
		return -- 433
	end -- 433
	self.hp = math.min( -- 434
		self.maxHp, -- 434
		self.hp + math.floor(self.maxHp * ratio + 0.5) -- 434
	) -- 434
	self:refreshVisual() -- 435
end -- 432
function Villager.prototype.takeDamage(self, amount) -- 438
	if self.dead then -- 438
		return -- 439
	end -- 439
	self.flash:play() -- 449
	self.hp = self.hp - amount -- 450
	if self.hp <= 0 then -- 450
		self.hp = 0 -- 452
		self.dead = true -- 453
		self:leaveWall() -- 455
		soundSfx("enemy_die") -- 456
		self.node:removeFromParent() -- 457
		return -- 458
	end -- 458
	soundSfx("hurt") -- 460
	self:refreshVisual() -- 461
end -- 438
function Villager.prototype.refreshVisual(self) -- 464
	local cfg = GameConfig.ROLES[self.role] -- 465
	self.bodyDraw:clear() -- 466
	local hasArt = artReady("villager_" .. self.role) or artAnimCount( -- 469
		"villager_" .. self.role, -- 471
		"villager_" .. string.lower(self.role) -- 471
	) > 0 -- 471
	if not hasArt then -- 471
		local lit = self.flash.active -- 476
		drawRect( -- 478
			self.bodyDraw, -- 478
			-11, -- 478
			0, -- 478
			22, -- 478
			40, -- 478
			lit and 4294967295 or cfg.color, -- 478
			4279902252 -- 478
		) -- 478
		drawRect( -- 480
			self.bodyDraw, -- 480
			-7, -- 480
			40, -- 480
			14, -- 480
			12, -- 480
			lit and 4294967295 or 4294693773 -- 480
		) -- 480
	end -- 480
	if self.carrying then -- 480
		drawRect( -- 484
			self.bodyDraw, -- 484
			-19, -- 484
			24, -- 484
			13, -- 484
			15, -- 484
			4293060848, -- 484
			4283061608 -- 484
		) -- 484
		drawRect( -- 485
			self.bodyDraw, -- 485
			-19, -- 485
			37, -- 485
			13, -- 485
			3, -- 485
			4292260714 -- 485
		) -- 485
	end -- 485
	if self.shockwaveTimer > 0 then -- 485
		local r = GameConfig.KUNG_FU_SKILL.radius -- 490
		drawRect( -- 491
			self.bodyDraw, -- 491
			-r / 2, -- 491
			4, -- 491
			r, -- 491
			18, -- 491
			2013036929, -- 491
			4293213758 -- 491
		) -- 491
	end -- 491
	if self.hp < self.maxHp then -- 491
		local pct = math.max(0, self.hp / self.maxHp) -- 495
		drawRect( -- 496
			self.bodyDraw, -- 496
			-14, -- 496
			54, -- 496
			28, -- 496
			4, -- 496
			4281153352 -- 496
		) -- 496
		drawRect( -- 497
			self.bodyDraw, -- 497
			-14, -- 497
			54, -- 497
			28 * pct, -- 497
			4, -- 497
			4282956664 -- 497
		) -- 497
	end -- 497
	local onTower = self.garrisonTowerId ~= nil -- 499
	local label = self.carrying and "灶户·负盐" or cfg.name -- 500
	self.roleLabel.text = self.onWall and label .. "·上墙" or (onTower and label .. "·驻塔" or label) -- 502
	self.roleLabel.textWidth = 150 -- 503
	self.roleLabel.color = Color(self.onWall and 4285059985 or (onTower and 4284724205 or (self.carrying and 4294369374 or 4293060848))) -- 504
end -- 464
function Villager.prototype.tickAnim(self, dt) -- 510
	local dx = self.x - self.animPrevX -- 511
	local moving = math.abs(dx) > 0.5 -- 512
	if moving then -- 512
		self.facing = dx > 0 and 1 or -1 -- 513
	end -- 513
	self.animPrevX = self.x -- 514
	local name = "idle" -- 515
	if self.attackTimer > 0 then -- 515
		name = "attack" -- 516
	elseif moving then -- 516
		name = "walk" -- 517
	elseif self.carrying or self.role == "FARMER" or self.role == "SALT_WORKER" or self.role == "BUILDER" then -- 517
		name = "work" -- 524
	end -- 524
	local styleId = "villager_" .. self.role -- 527
	local base = "villager_" .. string.lower(self.role) -- 528
	local prefix = name == "idle" and base or (base .. "_") .. name -- 530
	local frames = artAnimCount(styleId, prefix) -- 531
	if frames == 0 and name ~= "walk" and name ~= "work" then -- 531
		prefix = base .. "_work" -- 534
		frames = artAnimCount(styleId, prefix) -- 535
	end -- 535
	if frames == 0 and name ~= "walk" then -- 535
		prefix = base .. "_walk" -- 539
		frames = artAnimCount(styleId, prefix) -- 540
	end -- 540
	if frames == 0 then -- 540
		prefix = base -- 544
		frames = artAnimCount(styleId, prefix) -- 545
	end -- 545
	if frames == 0 then -- 545
		artHide(self.artNode) -- 548
		return -- 549
	end -- 549
	if self.animName ~= name then -- 549
		self.animName = name -- 553
		self.animAcc = 0 -- 554
	end -- 554
	local animDt = dt * GameConfig.ANIM_TIME_SCALE -- 556
	self.animAcc = name == "walk" and animAccByMove( -- 558
		self.animAcc, -- 560
		frames, -- 560
		math.abs(dx) -- 560
	) or animAccByTime(name, self.animAcc, frames, animDt) -- 560
	local idleOffset = (name == "walk" or name == "attack") and 0 or self.id % math.max(1, frames) -- 563
	artAnimInto( -- 564
		self.artNode, -- 564
		styleId, -- 564
		prefix, -- 564
		animFrameOf(name, self.animAcc, frames) + idleOffset -- 564
	) -- 564
	artAnimFace(self.artNode, styleId, self.facing < 0) -- 566
end -- 510
function Villager.prototype.moveToward(self, targetX, dt, speedScale) -- 569
	if speedScale == nil then -- 569
		speedScale = 1 -- 569
	end -- 569
	local speed = GameConfig.ROLES[self.role].moveSpeed * speedScale -- 570
	local diff = targetX - self.x -- 571
	if math.abs(diff) <= 6 then -- 571
		return true -- 573
	end -- 573
	local step = __TS__MathSign(diff) * math.min( -- 575
		math.abs(diff), -- 575
		speed * dt -- 575
	) -- 575
	self.x = math.max( -- 576
		60, -- 576
		math.min(GameConfig.MAP_WIDTH - 60, self.x + step) -- 576
	) -- 576
	return false -- 577
end -- 569
function Villager.prototype.update(self, dt, ctx) -- 580
	if self.dead then -- 580
		return -- 581
	end -- 581
	self:tickAnim(dt) -- 583
	self.projDraw:clear() -- 586
	self.waveDraw:clear() -- 587
	self:tickArrows(dt) -- 588
	self:tickWaves(dt, ctx) -- 589
	local flashWasLit = self.flash.active -- 591
	self.flash:tick(dt) -- 592
	if flashWasLit and not self.flash.active then -- 592
		self:refreshVisual() -- 593
	end -- 593
	if self.attackTimer > 0 then -- 593
		self.attackTimer = math.max(0, self.attackTimer - dt) -- 595
	end -- 595
	if self.waveTimer > 0 then -- 595
		self.waveTimer = math.max(0, self.waveTimer - dt) -- 596
	end -- 596
	if self.shockwaveTimer > 0 then -- 596
		self.shockwaveTimer = math.max(0, self.shockwaveTimer - dt) -- 598
		if self.shockwaveTimer == 0 then -- 598
			self:refreshVisual() -- 599
		end -- 599
	end -- 599
	if self.garrisonTowerId ~= nil then -- 599
		self.x = self.garrisonStandX -- 604
		self:syncNodePos() -- 605
		return -- 606
	end -- 606
	local pinnedToWall = self.wallPostIdx >= 0 -- 613
	if pinnedToWall then -- 613
		self.rallyTimer = 0 -- 615
		self.rallyTargetX = nil -- 616
	end -- 616
	if self.rallyTimer > 0 and self.rallyTargetX ~= nil then -- 616
		self.rallyTimer = self.rallyTimer - dt -- 621
		local arrived = self:moveToward(self.rallyTargetX, dt) -- 622
		if arrived or self.rallyTimer <= 0 then -- 622
			self.rallyTimer = 0 -- 624
			self.rallyTargetX = nil -- 625
		end -- 625
		self:syncNodePos() -- 627
		return -- 628
	end -- 628
	repeat -- 628
		local ____switch65 = self.role -- 628
		local ____cond65 = ____switch65 == "IDLE" -- 628
		if ____cond65 then -- 628
			self:updateIdle(dt, ctx) -- 633
			break -- 634
		end -- 634
		____cond65 = ____cond65 or ____switch65 == "FARMER" -- 634
		if ____cond65 then -- 634
			self:updateFarmer(dt, ctx) -- 636
			break -- 637
		end -- 637
		____cond65 = ____cond65 or ____switch65 == "SALT_WORKER" -- 637
		if ____cond65 then -- 637
			self:updateSaltWorker(dt, ctx) -- 639
			break -- 640
		end -- 640
		____cond65 = ____cond65 or ____switch65 == "BUILDER" -- 640
		if ____cond65 then -- 640
			self:updateBuilder(dt, ctx) -- 642
			break -- 643
		end -- 643
		____cond65 = ____cond65 or (____switch65 == "MILITIA" or ____switch65 == "KUNG_FU") -- 643
		if ____cond65 then -- 643
			self:updateCombat(dt, ctx) -- 646
			break -- 647
		end -- 647
		____cond65 = ____cond65 or ____switch65 == "ARCHER" -- 647
		if ____cond65 then -- 647
			self:updateArcher(dt, ctx) -- 649
			break -- 650
		end -- 650
		do -- 650
			break -- 653
		end -- 653
	until true -- 653
	if pinnedToWall then -- 653
		local lo = self:wallPatrolLo() -- 661
		local hi = self:wallPatrolHi() -- 662
		self.x = math.max( -- 663
			lo, -- 663
			math.min(hi, self.x) -- 663
		) -- 663
	end -- 663
	self:syncNodePos() -- 665
end -- 580
function Villager.prototype.updateIdle(self, dt, ctx) -- 668
	local nearestTool = nil -- 670
	local bestDist = math.huge -- 671
	for ____, tool in ipairs(ctx.tools) do -- 672
		do -- 672
			if tool.claimed then -- 672
				goto __continue68 -- 673
			end -- 673
			local d = math.abs(tool.x - self.x) -- 674
			if d < bestDist then -- 674
				bestDist = d -- 676
				nearestTool = tool -- 677
			end -- 677
		end -- 677
		::__continue68:: -- 677
	end -- 677
	if nearestTool then -- 677
		local arrived = self:moveToward(nearestTool.x, dt) -- 682
		if arrived and not nearestTool.claimed then -- 682
			nearestTool.claimed = true -- 684
			nearestTool.node:removeFromParent() -- 685
			self:changeRole(nearestTool.role) -- 686
		end -- 686
		return -- 688
	end -- 688
	local hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x -- 692
	if self:moveToward(self.wanderTargetX, dt) then -- 692
		local offset = self.id * 37 % 120 - 60 -- 694
		self.wanderTargetX = hallX + (math.abs(self.x - hallX) > 20 and 0 or offset) -- 695
	end -- 695
end -- 668
function Villager.prototype.updateFarmer(self, dt, ctx) -- 699
	if ctx.phase == "NIGHT" then -- 699
		local shelterX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + (self.id % 5 - 2) * 20 -- 701
		self:moveToward(shelterX, dt, GameConfig.SALT_FETCH.panicSpeedScale) -- 702
		return -- 703
	end -- 703
	local paddyId = self.id % 2 == 0 and "WEST_PADDY" or "EAST_PADDY" -- 707
	local paddy = GameConfig.MAP_LANDMARKS[paddyId] -- 708
	if not GameState.instance:isLandReady(paddyId) then -- 708
		local idleX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + (self.id % 5 - 2) * 20 -- 710
		self:moveToward(idleX, dt) -- 711
		return -- 712
	end -- 712
	local bonus = GameState.instance:landLevelOf(paddyId) * GameConfig.RECLAIM.PADDY_YIELD_PER_LEVEL -- 714
	local workX = paddy.x + (self.id % 5 - 2) * 22 -- 716
	if self:moveToward(workX, dt) then -- 716
		local cfg = GameConfig.ROLES.FARMER -- 718
		self.produceTimer = self.produceTimer + dt -- 719
		if self.produceTimer >= cfg.produceInterval then -- 719
			self.produceTimer = self.produceTimer - cfg.produceInterval -- 721
			GameState.instance:addFood(cfg.produceAmount + bonus) -- 722
			soundSfx("farm_hoe") -- 723
			ctx:onProduceResource("FOOD", cfg.produceAmount + bonus, self.x) -- 724
		end -- 724
	end -- 724
end -- 699
function Villager.prototype.updateSaltWorker(self, dt, ctx) -- 733
	local cfg = GameConfig.ROLES.SALT_WORKER -- 734
	local hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + (self.id % 5 - 2) * 20 -- 735
	local officeX = GameConfig.MAP_LANDMARKS.SALT_OFFICE.x + (self.id % 5 - 2) * 24 -- 736
	local yardId = self.id % 2 == 0 and "WEST_SALT_FLAT" or "EAST_SALT_FLAT" -- 738
	local yardBaseX = GameConfig.MAP_LANDMARKS[yardId].x -- 739
	local yardX = yardBaseX + (self.id % 7 - 3) * 90 -- 740
	local isNight = ctx.phase == "NIGHT" -- 741
	local yardReady = GameState.instance:isLandReady(yardId) -- 742
	if not yardReady and not isNight then -- 742
		self:moveToward(hallX, dt) -- 746
		return -- 747
	end -- 747
	local function deposit() -- 751
		local level = GameState.instance:landLevelOf(yardId) -- 752
		local gain = GameConfig.SALT_FETCH.tripSilver + level * GameConfig.RECLAIM.SALT_YIELD_PER_LEVEL -- 753
		GameState.instance:addSilver(gain) -- 755
		ctx:onProduceResource("SILVER", gain, self.x) -- 756
		self.carrying = false -- 757
		self.saltTimer = 0 -- 758
		self:refreshVisual() -- 759
	end -- 751
	if isNight then -- 751
		if self.carrying then -- 751
			local threat = math.huge -- 765
			for ____, e in ipairs(ctx.enemies) do -- 766
				do -- 766
					if e.dead then -- 766
						goto __continue85 -- 767
					end -- 767
					local d = math.abs(e.x - self.x) -- 768
					if d < threat then -- 768
						threat = d -- 769
					end -- 769
				end -- 769
				::__continue85:: -- 769
			end -- 769
			if threat < GameConfig.SALT_FETCH.dropSaltThreatRange then -- 769
				self.carrying = false -- 772
				self:refreshVisual() -- 773
				ctx:onCargoDropped(self.x) -- 774
			end -- 774
		end -- 774
		local fleeScale = GameConfig.SALT_FETCH.panicSpeedScale * (self.carrying and GameConfig.SALT_FETCH.carrySpeedScale or 1) -- 777
		if self:moveToward(hallX, dt, fleeScale) and self.carrying then -- 777
			deposit() -- 781
		end -- 781
		return -- 783
	end -- 783
	if self.carrying then -- 783
		if self:moveToward(officeX, dt, GameConfig.SALT_FETCH.carrySpeedScale) then -- 783
			deposit() -- 788
		end -- 788
		return -- 790
	end -- 790
	local tripTime = math.abs(yardX - officeX) * 2 / cfg.moveSpeed + GameConfig.SALT_FETCH.gatherSeconds -- 794
	if ctx.dayTimer <= tripTime * 0.75 then -- 794
		self:moveToward(officeX, dt) -- 797
		return -- 798
	end -- 798
	if self:moveToward(yardX, dt) then -- 798
		self.saltTimer = self.saltTimer + dt -- 802
		if self.saltTimer >= GameConfig.SALT_FETCH.gatherSeconds then -- 802
			self.saltTimer = 0 -- 804
			self.carrying = true -- 805
			soundSfx("farm_hoe") -- 806
			self:refreshVisual() -- 807
			ctx:onSaltGathered(self.x) -- 808
		end -- 808
	end -- 808
end -- 733
function Villager.prototype.updateBuilder(self, dt, ctx) -- 813
	local gs = GameState.instance -- 814
	local eastGateX = GameConfig.MAP_LANDMARKS.EAST_GATE.x -- 815
	local waterGateX = GameConfig.MAP_LANDMARKS.INNER_GATE.x -- 816
	local site = nil -- 819
	local siteDist = math.huge -- 820
	for ____, p in ipairs(ctx.projects) do -- 821
		do -- 821
			if ctx.phase == "NIGHT" and (p.x > eastGateX or p.x < waterGateX) then -- 821
				goto __continue97 -- 824
			end -- 824
			local d = math.abs(p.x - self.x) -- 825
			if d < siteDist then -- 825
				siteDist = d -- 827
				site = p -- 828
			end -- 828
		end -- 828
		::__continue97:: -- 828
	end -- 828
	if site ~= nil then -- 828
		self:moveToward(site.x + (self.id % 3 - 1) * 26, dt) -- 832
		return -- 833
	end -- 833
	local eastBreached = gs.eastGateHp <= 0 or ctx.phase == "NIGHT" and gs.eastGateOpen -- 836
	local maxSafeX = eastBreached and GameConfig.MAP_LANDMARKS.INNER_GATE.x or GameConfig.MAP_LANDMARKS.EAST_GATE.x -- 837
	local westBreached = gs.innerGateHp <= 0 or ctx.phase == "NIGHT" and gs.innerGateOpen -- 847
	local minSafeX = westBreached and GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x or GameConfig.MAP_LANDMARKS.INNER_GATE.x -- 848
	local repairTargetX = nil -- 853
	local repairKind = nil -- 854
	local repairTowerIdx = -1 -- 855
	if not eastBreached and gs.eastGateHp < gs.eastGateMaxHp then -- 855
		repairTargetX = GameConfig.MAP_LANDMARKS.EAST_GATE.x - 20 -- 858
		repairKind = "EAST" -- 859
	elseif gs.innerGateHp < gs.innerGateMaxHp then -- 859
		repairTargetX = GameConfig.MAP_LANDMARKS.INNER_GATE.x - 20 -- 861
		repairKind = "INNER" -- 862
	elseif gs.ancestralHallHp < gs.ancestralHallMaxHp then -- 862
		repairTargetX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + 20 -- 864
		repairKind = "HALL" -- 865
	else -- 865
		do -- 865
			local i = 0 -- 867
			while i < #gs.towers do -- 867
				local t = gs.towers[i + 1] -- 868
				if t.unlocked and t.x >= minSafeX and t.x <= maxSafeX and t.hp < t.maxHp then -- 868
					repairTargetX = t.x -- 870
					repairKind = "TOWER" -- 871
					repairTowerIdx = i -- 872
					break -- 873
				end -- 873
				i = i + 1 -- 867
			end -- 867
		end -- 867
	end -- 867
	if repairTargetX ~= nil and repairKind ~= nil then -- 867
		if self:moveToward(repairTargetX, dt) then -- 867
			local rate = GameConfig.ROLES.BUILDER.repairPerSec -- 880
			self.repairAccum = self.repairAccum + rate * dt -- 881
			if self.repairAccum >= 5 then -- 881
				local heal = math.floor(self.repairAccum) -- 883
				self.repairAccum = self.repairAccum - heal -- 884
				if repairKind == "EAST" then -- 884
					gs.eastGateHp = math.min(gs.eastGateMaxHp, gs.eastGateHp + heal) -- 886
				elseif repairKind == "INNER" then -- 886
					gs.innerGateHp = math.min(gs.innerGateMaxHp, gs.innerGateHp + heal) -- 888
				elseif repairKind == "HALL" then -- 888
					gs.ancestralHallHp = math.min(gs.ancestralHallMaxHp, gs.ancestralHallHp + heal) -- 890
				elseif repairKind == "TOWER" and repairTowerIdx >= 0 then -- 890
					local t = gs.towers[repairTowerIdx + 1] -- 892
					t.hp = math.min(t.maxHp, t.hp + heal) -- 893
				end -- 893
				ctx:onRepairBuilding(heal, self.x) -- 895
			end -- 895
		end -- 895
		return -- 898
	end -- 898
	local patrolX = GameConfig.MAP_LANDMARKS.INNER_GATE.x - 40 + (self.id % 3 - 1) * 25 -- 902
	self:moveToward(patrolX, dt) -- 903
end -- 813
function Villager.prototype.updateCombat(self, dt, ctx) -- 906
	local cfg = GameConfig.ROLES[self.role] -- 907
	local gs = GameState.instance -- 908
	local nearestEnemy = nil -- 911
	local bestDist = math.huge -- 912
	for ____, e in ipairs(ctx.enemies) do -- 913
		do -- 913
			if e.dead then -- 913
				goto __continue117 -- 914
			end -- 914
			local d = math.abs(e.x - self.x) -- 915
			if d < bestDist then -- 915
				bestDist = d -- 917
				nearestEnemy = e -- 918
			end -- 918
		end -- 918
		::__continue117:: -- 918
	end -- 918
	local skill = GameConfig.KUNG_FU_SKILL -- 923
	local wave = GameConfig.QI_WAVE -- 924
	local isMaster = self.role == "KUNG_FU" -- 925
	local engageRange = isMaster and math.max(cfg.attackRange, wave.range) or cfg.attackRange -- 926
	local canEngage = nearestEnemy ~= nil and (bestDist <= engageRange or nearestEnemy.x <= GameConfig.SAFE_LINE_X + 60) -- 929
	if canEngage and nearestEnemy then -- 929
		if isMaster and bestDist > cfg.attackRange and bestDist <= wave.range then -- 929
			if self.waveTimer <= 0 then -- 929
				self.waveTimer = wave.cooldown -- 937
				self:fireQiWave( -- 938
					nearestEnemy, -- 938
					math.floor(wave.damage * (1 + gs.moraleBonus) + 0.5) -- 938
				) -- 938
			end -- 938
			self:moveToward(nearestEnemy.x, dt) -- 940
			return -- 941
		end -- 941
		if bestDist > cfg.attackRange then -- 941
			self:moveToward(nearestEnemy.x, dt) -- 944
		elseif self.attackTimer <= 0 then -- 944
			local speedMult = 1 -- 947
			if gs.isLowFood then -- 947
				speedMult = speedMult * 0.5 -- 948
			end -- 948
			if ctx:playerInAura(self.x) then -- 948
				speedMult = speedMult * (1 + GameConfig.PLAYER.auraAttackSpeedBonus) -- 949
			end -- 949
			speedMult = speedMult * (1 + gs.moraleBonus) -- 950
			self.attackTimer = cfg.attackInterval / speedMult -- 952
			self.attackCount = self.attackCount + 1 -- 953
			soundSfx("sword_slash") -- 954
			local dir = nearestEnemy.x >= self.x and 1 or -1 -- 956
			local moraleDmg = 1 + gs.moraleBonus -- 957
			local fx = GameConfig.COMBAT_FX -- 958
			playFx( -- 961
				self.node.parent, -- 962
				isMaster and fx.fistShockArt or fx.slashArt, -- 963
				nearestEnemy.x, -- 964
				GameConfig.GROUND_Y + fx.slashY, -- 965
				isMaster and fx.fistShockLife or fx.slashLife, -- 966
				isMaster and fx.fistShockGrow or fx.slashGrow, -- 967
				0, -- 968
				dir < 0 -- 969
			) -- 969
			nearestEnemy:takeDamage( -- 971
				math.floor(cfg.attackDamage * moraleDmg + 0.5), -- 971
				dir * 12 -- 971
			) -- 971
			if isMaster and self.attackCount % skill.everyHits == 0 then -- 971
				self.shockwaveTimer = 0.25 -- 975
				self.shockwaveTotal = 0.25 -- 976
				for ____, e in ipairs(ctx.enemies) do -- 977
					if not e.dead and e ~= nearestEnemy and math.abs(e.x - self.x) <= skill.radius then -- 977
						e:takeDamage( -- 979
							math.floor(cfg.attackDamage * skill.damageRatio * moraleDmg + 0.5), -- 980
							dir * 24 -- 981
						) -- 981
					end -- 981
				end -- 981
				self.hp = math.min(self.maxHp, self.hp + skill.heal) -- 985
				self:refreshVisual() -- 986
			end -- 986
		end -- 986
		return -- 989
	end -- 989
	local targetX = ctx.phase == "DAY" and GameConfig.MAP_LANDMARKS.MAIN_WALL.x + (self.id % 5 - 2) * 26 or (self.id % 2 == 0 and gs:getWestDefenseX() or gs:getFrontDefenseX()) + (self.id % 5 - 2) * 16 -- 993
	self:moveToward(targetX, dt) -- 998
end -- 906
function Villager.prototype.updateArcher(self, dt, ctx) -- 1011
	local cfg = GameConfig.ROLES.ARCHER -- 1012
	local walk = GameConfig.WALL_WALK -- 1013
	local gs = GameState.instance -- 1014
	if ctx.phase == "NIGHT" then -- 1014
		if not self.onWall then -- 1014
			local idx = self:claimWallPost() -- 1021
			if idx >= 0 then -- 1021
				self:boardWall(idx) -- 1022
			end -- 1022
		end -- 1022
	elseif self.onWall then -- 1022
		self:leaveWall() -- 1025
	end -- 1025
	local range = cfg.attackRange * (self.onWall and walk.rangeBonus or 1) -- 1029
	local nearestEnemy = nil -- 1031
	local bestDist = math.huge -- 1032
	for ____, e in ipairs(ctx.enemies) do -- 1033
		do -- 1033
			if e.dead then -- 1033
				goto __continue137 -- 1034
			end -- 1034
			local d = math.abs(e.x - self.x) -- 1035
			if d < bestDist then -- 1035
				bestDist = d -- 1037
				nearestEnemy = e -- 1038
			end -- 1038
		end -- 1038
		::__continue137:: -- 1038
	end -- 1038
	if nearestEnemy ~= nil and bestDist <= range then -- 1038
		local foe = nearestEnemy -- 1043
		if self.attackTimer <= 0 then -- 1043
			local speedMult = 1 -- 1045
			if gs.isLowFood then -- 1045
				speedMult = speedMult * 0.5 -- 1046
			end -- 1046
			if ctx:playerInAura(self.x) then -- 1046
				speedMult = speedMult * (1 + GameConfig.PLAYER.auraAttackSpeedBonus) -- 1047
			end -- 1047
			speedMult = speedMult * (1 + gs.moraleBonus) -- 1048
			self.attackTimer = cfg.attackInterval / speedMult -- 1050
			self.attackCount = self.attackCount + 1 -- 1051
			self:shootArrow( -- 1052
				foe, -- 1052
				math.floor(cfg.attackDamage * (1 + gs.moraleBonus) + 0.5) -- 1052
			) -- 1052
		end -- 1052
		if not self.onWall and bestDist < GameConfig.ENEMIES[foe.type].attackRange then -- 1052
			local away = foe.x >= self.x and -1 or 1 -- 1056
			self:moveToward(self.x + away * cfg.attackRange, dt) -- 1057
		end -- 1057
		return -- 1059
	end -- 1059
	if self.onWall then -- 1059
		self:patrolWall(dt) -- 1065
		return -- 1066
	end -- 1066
	self:moveToward( -- 1068
		self:archerFormationX(ctx), -- 1068
		dt -- 1068
	) -- 1068
end -- 1011
function Villager.prototype.archerFormationX(self, ctx) -- 1078
	local jitter = (self.id % 5 - 2) * RANK_SPACING -- 1079
	if ctx.phase == "DAY" then -- 1079
		return GameConfig.MAP_LANDMARKS.MAIN_WALL.x + jitter -- 1082
	end -- 1082
	local gs = GameState.instance -- 1084
	local westSide = self.id % 2 == 0 -- 1085
	local frontX = westSide and gs:getWestDefenseX() or gs:getFrontDefenseX() -- 1086
	local rearX = westSide and frontX + GameConfig.ROLES.ARCHER.attackRange or frontX - GameConfig.ROLES.ARCHER.attackRange -- 1087
	return rearX + jitter -- 1090
end -- 1078
function Villager.prototype.fireQiWave(self, target, damage) -- 1097
	local wave = GameConfig.QI_WAVE -- 1098
	if #self.waves >= 6 then -- 1098
		return -- 1100
	end -- 1100
	soundSfx("shockwave") -- 1101
	local dir = target.x >= self.x and 1 or -1 -- 1102
	local projArt = artSprite("fx_qi_wave") -- 1103
	if projArt ~= nil then -- 1103
		projArt.x = dir * 10 -- 1105
		projArt.y = wave.mouthY -- 1106
		if dir < 0 then -- 1106
			projArt.scaleX = -math.abs(projArt.scaleX) -- 1107
		end -- 1107
		self.node:addChild(projArt) -- 1108
	end -- 1108
	local ____self_waves_3 = self.waves -- 1108
	____self_waves_3[#____self_waves_3 + 1] = { -- 1110
		x = self.x + dir * 10, -- 1111
		dir = dir, -- 1112
		elapsed = 0, -- 1113
		life = wave.range / wave.speed + 0.1, -- 1114
		damage = damage, -- 1115
		hitList = {}, -- 1116
		art = projArt -- 1117
	} -- 1117
end -- 1097
function Villager.prototype.tickWaves(self, dt, ctx) -- 1122
	local wave = GameConfig.QI_WAVE -- 1123
	if self.shockwaveTimer > 0 and self.shockwaveTotal > 0 then -- 1123
		local k = 1 - self.shockwaveTimer / self.shockwaveTotal -- 1127
		local r = GameConfig.KUNG_FU_SKILL.radius * (0.55 + 0.45 * k) -- 1128
		self.waveDraw:drawEllipse( -- 1129
			Vec2(0, 16), -- 1130
			r, -- 1131
			13 + 8 * k, -- 1132
			Color( -- 1133
				252, -- 1133
				129, -- 1133
				129, -- 1133
				math.floor(190 * (1 - k) + 0.5) -- 1133
			) -- 1133
		) -- 1133
		self.waveDraw:drawEllipse( -- 1135
			Vec2(0, 16), -- 1136
			r * 0.55, -- 1137
			7 + 5 * k, -- 1138
			Color( -- 1139
				255, -- 1139
				245, -- 1139
				210, -- 1139
				math.floor(220 * (1 - k) + 0.5) -- 1139
			) -- 1139
		) -- 1139
	end -- 1139
	if #self.waves == 0 then -- 1139
		return -- 1143
	end -- 1143
	local remaining = {} -- 1145
	for ____, w in ipairs(self.waves) do -- 1146
		w.elapsed = w.elapsed + dt -- 1147
		w.x = w.x + w.dir * wave.speed * dt -- 1148
		for ____, e in ipairs(ctx.enemies) do -- 1151
			do -- 1151
				if e.dead or #w.hitList >= wave.pierce then -- 1151
					goto __continue157 -- 1152
				end -- 1152
				local already = false -- 1153
				for ____, h in ipairs(w.hitList) do -- 1154
					if h == e then -- 1154
						already = true -- 1156
						break -- 1157
					end -- 1157
				end -- 1157
				if already then -- 1157
					goto __continue157 -- 1160
				end -- 1160
				if math.abs(e.x - w.x) > wave.hitHalf then -- 1160
					goto __continue157 -- 1161
				end -- 1161
				local ____w_hitList_4 = w.hitList -- 1161
				____w_hitList_4[#____w_hitList_4 + 1] = e -- 1162
				local push = e.x >= self.x and 1 or -1 -- 1163
				e:takeDamage(w.damage, push * 20) -- 1164
				playFx( -- 1165
					self.node.parent, -- 1165
					"fx_arrow_hit", -- 1165
					e.x, -- 1165
					GameConfig.GROUND_Y + 28, -- 1165
					0.2, -- 1165
					0.4, -- 1165
					0 -- 1165
				) -- 1165
			end -- 1165
			::__continue157:: -- 1165
		end -- 1165
		local fade = math.max(0, 1 - w.elapsed / w.life) -- 1168
		local localX = w.x - self.node.x -- 1169
		if w.art ~= nil then -- 1169
			w.art.x = localX -- 1171
			w.art.y = wave.mouthY -- 1172
			w.art.opacity = fade -- 1174
		else -- 1174
			local rx = 7 + 4 * (1 - fade) -- 1177
			self.waveDraw:drawEllipse( -- 1178
				Vec2(localX, wave.mouthY), -- 1179
				rx, -- 1180
				wave.height / 2, -- 1181
				Color( -- 1182
					190, -- 1182
					235, -- 1182
					255, -- 1182
					math.floor(200 * fade + 0.5) -- 1182
				) -- 1182
			) -- 1182
			self.waveDraw:drawEllipse( -- 1184
				Vec2(localX, wave.mouthY), -- 1185
				rx * 0.5, -- 1186
				wave.height * 0.3, -- 1187
				Color( -- 1188
					255, -- 1188
					255, -- 1188
					255, -- 1188
					math.floor(230 * fade + 0.5) -- 1188
				) -- 1188
			) -- 1188
		end -- 1188
		local spent = math.abs(w.x - self.x) >= wave.range -- 1193
		if w.elapsed >= w.life or spent or #w.hitList >= wave.pierce then -- 1193
			if w.art ~= nil then -- 1193
				w.art:removeFromParent() -- 1195
			end -- 1195
		else -- 1195
			remaining[#remaining + 1] = w -- 1197
		end -- 1197
	end -- 1197
	self.waves = remaining -- 1200
end -- 1122
function Villager.prototype.shootArrow(self, target, damage) -- 1204
	soundSfx("arrow_shoot") -- 1205
	local dist = math.max( -- 1207
		GameConfig.ENEMIES.SCOUT.width, -- 1207
		math.abs(target.x - self.x) -- 1207
	) -- 1207
	local projArt = artSprite("proj_arrow") -- 1208
	if projArt ~= nil then -- 1208
		projArt.x = 0 -- 1210
		projArt.y = ARCHER_MOUTH_Y -- 1211
		self.node:addChild(projArt) -- 1212
	end -- 1212
	local ____self_arrows_5 = self.arrows -- 1212
	____self_arrows_5[#____self_arrows_5 + 1] = { -- 1214
		target = target, -- 1215
		startX = self.x, -- 1216
		startY = self.node.y + ARCHER_MOUTH_Y, -- 1217
		targetX = target.x, -- 1218
		targetY = GameConfig.GROUND_Y + GameConfig.ENEMIES[target.type].height * 0.5, -- 1219
		elapsed = 0, -- 1220
		duration = dist / ____exports.ARROW_FLIGHT_SPEED, -- 1221
		damage = damage, -- 1222
		art = projArt -- 1223
	} -- 1223
end -- 1204
function Villager.prototype.tickArrows(self, dt) -- 1228
	if #self.arrows == 0 then -- 1228
		return -- 1229
	end -- 1229
	local remaining = {} -- 1231
	for ____, a in ipairs(self.arrows) do -- 1232
		a.elapsed = a.elapsed + dt -- 1233
		local t = math.min(1, a.elapsed / a.duration) -- 1234
		if not a.target.dead then -- 1234
			a.targetX = a.target.x -- 1236
			a.targetY = GameConfig.GROUND_Y + GameConfig.ENEMIES[a.target.type].height * 0.5 -- 1237
		end -- 1237
		local worldX = a.startX + (a.targetX - a.startX) * t -- 1239
		local worldY = a.startY + (a.targetY - a.startY) * t -- 1240
		local localX = worldX - self.node.x -- 1241
		local localY = worldY - self.node.y -- 1242
		if a.art ~= nil then -- 1242
			a.art.x = localX -- 1245
			a.art.y = localY -- 1246
		else -- 1246
			self.projDraw:drawSegment( -- 1248
				Vec2(localX - ARROW_STREAK_HALF, localY), -- 1249
				Vec2(localX + ARROW_STREAK_HALF, localY), -- 1250
				ARROW_STREAK_RADIUS, -- 1251
				Color(4294900927) -- 1252
			) -- 1252
		end -- 1252
		if t >= 1 then -- 1252
			if a.art ~= nil then -- 1252
				a.art:removeFromParent() -- 1258
			end -- 1258
			self:applyArrowHit(a, worldX, worldY) -- 1260
		else -- 1260
			remaining[#remaining + 1] = a -- 1262
		end -- 1262
	end -- 1262
	self.arrows = remaining -- 1265
end -- 1228
function Villager.prototype.applyArrowHit(self, a, hitX, hitY) -- 1268
	soundSfx("arrow_hit") -- 1269
	if a.target.dead then -- 1269
		return -- 1270
	end -- 1270
	local dir = a.target.x >= self.x and 1 or -1 -- 1271
	a.target:takeDamage(a.damage, dir * ARROW_KNOCKBACK) -- 1272
	playFx(self.node.parent, "fx_arrow_hit", hitX, hitY) -- 1273
end -- 1268
function Villager.prototype.syncNodePos(self) -- 1278
	self.node.x = self.x -- 1279
	self.node.y = GameConfig.GROUND_Y + self.garrisonLift + self.wallLift -- 1280
end -- 1278
Villager.nextId = 1 -- 1278
__TS__SetDescriptor( -- 1278
	Villager.prototype, -- 1278
	"garrisoned", -- 1278
	{get = function(self) -- 1278
		return self.garrisonTowerId ~= nil -- 285
	end}, -- 285
	true -- 285
) -- 285
__TS__SetDescriptor( -- 285
	Villager.prototype, -- 285
	"onWall", -- 285
	{get = function(self) -- 285
		return self.wallPostIdx >= 0 -- 294
	end}, -- 294
	true -- 294
) -- 294
return ____exports -- 294
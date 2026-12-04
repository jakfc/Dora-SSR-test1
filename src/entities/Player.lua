-- [ts]: Player.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ObjectKeys = ____lualib.__TS__ObjectKeys -- 1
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
local ____GameState = require("src.config.GameState") -- 3
local GameState = ____GameState.GameState -- 3
local ____Enemy = require("src.entities.Enemy") -- 4
local setPlayerTarget = ____Enemy.setPlayerTarget -- 4
local ____Assets = require("src.config.Assets") -- 6
local animAccByMove = ____Assets.animAccByMove -- 6
local animAccByTime = ____Assets.animAccByTime -- 6
local animFrameOf = ____Assets.animFrameOf -- 6
local artAnimCount = ____Assets.artAnimCount -- 6
local artAnimFace = ____Assets.artAnimFace -- 6
local artAnimInto = ____Assets.artAnimInto -- 6
local artHide = ____Assets.artHide -- 6
local artReady = ____Assets.artReady -- 6
local ____Fx = require("src.ui.Fx") -- 7
local playFx = ____Fx.playFx -- 7
local ____HitFlash = require("src.ui.HitFlash") -- 8
local HitFlashFx = ____HitFlash.HitFlashFx -- 8
local ____Sound = require("src.audio.Sound") -- 9
local soundSfx = ____Sound.soundSfx -- 9
--- 主角贴边余量（世界坐标夹取）：沿用原有的 40 设计像素留白，不另起新数值
local PLAYER_EDGE_MARGIN = 40 -- 12
--- 倒地时把受伤帧纵向压扁的比例（纯视觉：没有专门的躺下帧，先靠压扁读出「躺着」的轮廓）
local PRONE_SQUASH = 0.45 -- 14
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 16
	local verts = { -- 25
		Vec2(x, y), -- 25
		Vec2(x + w, y), -- 25
		Vec2(x + w, y + h), -- 25
		Vec2(x, y + h) -- 25
	} -- 25
	if borderColor ~= nil then -- 25
		draw:drawPolygon( -- 27
			verts, -- 27
			Color(fillColor), -- 27
			1.5, -- 27
			Color(borderColor) -- 27
		) -- 27
	else -- 27
		draw:drawPolygon( -- 29
			verts, -- 29
			Color(fillColor) -- 29
		) -- 29
	end -- 29
end -- 16
--- 主角：筑堡总指挥 · 王叔杲
____exports.Player = __TS__Class() -- 36
local Player = ____exports.Player -- 36
Player.name = "Player" -- 36
function Player.prototype.____constructor(self) -- 77
	self.x = GameConfig.PLAYER.startX -- 43
	self.facing = 1 -- 44
	self.moveTargetX = nil -- 45
	self.hp = GameConfig.PLAYER.maxHp -- 49
	self.lastMaxHp = GameConfig.PLAYER.maxHp -- 54
	self.dead = false -- 56
	self.downs = 0 -- 58
	self.invulnTimer = 0 -- 60
	self.reviveTimer = 0 -- 62
	self.hurtShowTimer = 0 -- 64
	self.attackCooldownTimer = 0 -- 68
	self.lightCooldownTimer = 0 -- 69
	self.rallyCooldownTimer = 0 -- 70
	self.auraTimer = 0 -- 71
	self.slashFxTimer = 0 -- 72
	self.animName = "" -- 73
	self.animAcc = 0 -- 74
	self.animPrevX = GameConfig.PLAYER.startX -- 75
	setPlayerTarget(self) -- 79
	self.node = Node() -- 80
	self.node.x = self.x -- 81
	self.node.y = GameConfig.GROUND_Y -- 82
	self.fxDraw = DrawNode() -- 84
	self.node:addChild(self.fxDraw) -- 85
	self.bodyDraw = DrawNode() -- 87
	self.node:addChild(self.bodyDraw) -- 88
	self.artNode = Node() -- 91
	self.node:addChild(self.artNode) -- 92
	self.flash = __TS__New(HitFlashFx, self.artNode) -- 95
	self.nameLabel = Label("sarasa-mono-sc-regular", 16) -- 97
	self.nameLabel.text = GameConfig.PLAYER.name -- 98
	self.nameLabel.color = Color(4294964164) -- 99
	self.nameLabel.y = 86 -- 100
	self.node:addChild(self.nameLabel) -- 101
	self.lastMaxHp = self.maxHp -- 105
	self.hp = self.maxHp -- 106
	self:redrawBody() -- 107
end -- 77
function Player.prototype.onRogueChanged(self) -- 182
	local newMax = self.maxHp -- 183
	local delta = newMax - self.lastMaxHp -- 184
	self.lastMaxHp = newMax -- 185
	if delta <= 0 or self.dead then -- 185
		return -- 186
	end -- 186
	self.hp = math.max( -- 187
		0, -- 187
		math.min(newMax, self.hp + delta) -- 187
	) -- 187
	self:redrawFx() -- 188
end -- 182
function Player.prototype.takeDamage(self, amount, knockbackX) -- 228
	if knockbackX == nil then -- 228
		knockbackX = 0 -- 228
	end -- 228
	if self.dead or amount <= 0 then -- 228
		return -- 229
	end -- 229
	if self.invulnTimer > 0 then -- 229
		return -- 230
	end -- 230
	self.hp = self.hp - amount -- 231
	self.invulnTimer = GameConfig.PLAYER.hurtInvulnSeconds -- 232
	self.hurtShowTimer = GameConfig.PLAYER.hurtInvulnSeconds -- 234
	self.flash:play() -- 235
	soundSfx("hurt") -- 236
	if knockbackX ~= 0 then -- 236
		self.x = math.max( -- 238
			PLAYER_EDGE_MARGIN, -- 239
			math.min(GameConfig.MAP_WIDTH - PLAYER_EDGE_MARGIN, self.x + knockbackX) -- 240
		) -- 240
		self.node.x = self.x -- 242
	end -- 242
	if self.hp <= 0 then -- 242
		self.hp = 0 -- 245
		self.dead = true -- 246
		self.downs = self.downs + 1 -- 247
		self.reviveTimer = GameConfig.PLAYER.reviveDelaySeconds -- 248
		self.moveTargetX = nil -- 249
		self.auraTimer = 0 -- 251
		self.nameLabel.text = GameConfig.PLAYER.name .. "·倒地" -- 252
		soundSfx("player_down") -- 254
	end -- 254
	self:redrawFx() -- 256
end -- 228
function Player.prototype.heal(self, amount) -- 260
	if self.dead or amount <= 0 then -- 260
		return -- 261
	end -- 261
	self.hp = math.min(self.maxHp, self.hp + amount) -- 262
	self:redrawFx() -- 263
end -- 260
function Player.prototype.revive(self) -- 267
	self.dead = false -- 268
	self.reviveTimer = 0 -- 269
	self.hp = math.max( -- 270
		1, -- 270
		math.floor(self.maxHp * GameConfig.PLAYER.reviveHpRatio + 0.5) -- 270
	) -- 270
	self.x = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x -- 271
	self.node.x = self.x -- 272
	self.moveTargetX = nil -- 273
	self.invulnTimer = GameConfig.PLAYER.hurtInvulnSeconds -- 275
	self.hurtShowTimer = 0 -- 276
	self.nameLabel.text = GameConfig.PLAYER.name -- 277
	soundSfx("upgrade") -- 278
	playFx( -- 279
		self.node.parent, -- 279
		"fx_shockwave", -- 279
		self.x, -- 279
		GameConfig.GROUND_Y + 4, -- 279
		0.3, -- 279
		0.8, -- 279
		0 -- 279
	) -- 279
	self:redrawBody() -- 280
end -- 267
function Player.prototype.redrawBody(self) -- 283
	self.bodyDraw:clear() -- 284
	if artReady("player_idle") or artAnimCount("player_idle", "player") > 0 then -- 284
		return -- 287
	end -- 287
	drawRect( -- 290
		self.bodyDraw, -- 290
		-16, -- 290
		0, -- 290
		32, -- 290
		54, -- 290
		GameConfig.PLAYER.color, -- 290
		4294964164 -- 290
	) -- 290
	drawRect( -- 292
		self.bodyDraw, -- 292
		-10, -- 292
		54, -- 292
		20, -- 292
		16, -- 292
		4294693773 -- 292
	) -- 292
	drawRect( -- 293
		self.bodyDraw, -- 293
		-13, -- 293
		68, -- 293
		26, -- 293
		8, -- 293
		4279902252 -- 293
	) -- 293
	local swordX = self.facing > 0 and 14 or -34 -- 295
	drawRect( -- 296
		self.bodyDraw, -- 296
		swordX, -- 296
		26, -- 296
		20, -- 296
		5, -- 296
		4293060848 -- 296
	) -- 296
end -- 283
function Player.prototype.redrawFx(self) -- 299
	self.fxDraw:clear() -- 300
	self.nameLabel.color = Color(self.desperate and 4294272357 or 4294964164) -- 302
	if self.desperate then -- 302
		drawRect( -- 304
			self.fxDraw, -- 304
			-22, -- 304
			-3, -- 304
			44, -- 304
			62, -- 304
			1441087038 -- 304
		) -- 304
	end -- 304
	if self.auraTimer > 0 then -- 304
		local r = self.auraRadius -- 308
		local segments = 32 -- 309
		do -- 309
			local i = 0 -- 310
			while i < segments do -- 310
				local a1 = i / segments * math.pi * 2 -- 311
				local a2 = (i + 1) / segments * math.pi * 2 -- 312
				self.fxDraw:drawSegment( -- 313
					Vec2( -- 314
						math.cos(a1) * r, -- 314
						24 + math.sin(a1) * 28 -- 314
					), -- 314
					Vec2( -- 315
						math.cos(a2) * r, -- 315
						24 + math.sin(a2) * 28 -- 315
					), -- 315
					1.5, -- 316
					Color(1727442261) -- 317
				) -- 317
				i = i + 1 -- 310
			end -- 310
		end -- 310
	end -- 310
end -- 299
function Player.prototype.tickAnim(self, dt) -- 327
	local moveDx = self.x - self.animPrevX -- 328
	local moving = math.abs(moveDx) > 0.5 -- 329
	self.animPrevX = self.x -- 330
	local name = "idle" -- 331
	if self.dead or self.hurtShowTimer > 0 then -- 331
		name = "hurt" -- 332
	elseif self.slashFxTimer > 0 then -- 332
		name = self.auraTimer > 0 and "qilin" or "attack" -- 333
	elseif moving then -- 333
		name = "walk" -- 334
	end -- 334
	local prefix = "player_" .. name -- 336
	local frames = artAnimCount("player_idle", prefix) -- 337
	if frames == 0 and name ~= "walk" then -- 337
		prefix = "player_attack" -- 339
		frames = artAnimCount("player_idle", prefix) -- 340
	end -- 340
	if frames == 0 then -- 340
		prefix = "player_idle" -- 343
		frames = artAnimCount("player_idle", prefix) -- 344
	end -- 344
	if frames == 0 then -- 344
		artHide(self.artNode) -- 347
		self.artNode.scaleY = self.dead and PRONE_SQUASH or 1 -- 348
		return -- 349
	end -- 349
	if self.animName ~= name then -- 349
		self.animName = name -- 353
		self.animAcc = 0 -- 354
	end -- 354
	local animDt = dt * GameConfig.ANIM_TIME_SCALE -- 356
	self.animAcc = name == "walk" and animAccByMove( -- 358
		self.animAcc, -- 360
		frames, -- 360
		math.abs(moveDx) -- 360
	) or animAccByTime(name, self.animAcc, frames, animDt) -- 360
	artAnimInto( -- 362
		self.artNode, -- 362
		"player_idle", -- 362
		prefix, -- 362
		animFrameOf(name, self.animAcc, frames) -- 362
	) -- 362
	artAnimFace(self.artNode, "player_idle", self.facing < 0) -- 363
	self.artNode.scaleY = self.dead and PRONE_SQUASH or 1 -- 365
end -- 327
function Player.prototype.update(self, dt, moveInput) -- 368
	if self.invulnTimer > 0 then -- 368
		self.invulnTimer = math.max(0, self.invulnTimer - dt) -- 371
	end -- 371
	if self.hurtShowTimer > 0 then -- 371
		self.hurtShowTimer = math.max(0, self.hurtShowTimer - dt) -- 374
	end -- 374
	self:tickAnim(dt) -- 376
	self.flash:tick(dt) -- 377
	if self.attackCooldownTimer > 0 then -- 377
		self.attackCooldownTimer = math.max(0, self.attackCooldownTimer - dt) -- 379
	end -- 379
	if self.lightCooldownTimer > 0 then -- 379
		self.lightCooldownTimer = math.max(0, self.lightCooldownTimer - dt) -- 382
	end -- 382
	if self.rallyCooldownTimer > 0 then -- 382
		self.rallyCooldownTimer = math.max(0, self.rallyCooldownTimer - dt) -- 385
	end -- 385
	if self.auraTimer > 0 then -- 385
		self.auraTimer = math.max(0, self.auraTimer - dt) -- 388
	end -- 388
	if self.slashFxTimer > 0 then -- 388
		self.slashFxTimer = math.max(0, self.slashFxTimer - dt) -- 391
	end -- 391
	if self.dead then -- 391
		self.reviveTimer = self.reviveTimer - dt -- 396
		if self.reviveTimer <= 0 then -- 396
			self:revive() -- 398
		end -- 398
		self:redrawFx() -- 400
		return nil -- 401
	end -- 401
	local dir = moveInput -- 404
	if dir ~= 0 then -- 404
		self.moveTargetX = nil -- 406
	elseif self.moveTargetX ~= nil then -- 406
		local diff = self.moveTargetX - self.x -- 408
		if math.abs(diff) <= 8 then -- 408
			self.moveTargetX = nil -- 410
		else -- 410
			dir = diff > 0 and 1 or -1 -- 412
		end -- 412
	end -- 412
	if dir ~= 0 then -- 412
		local newFacing = dir > 0 and 1 or -1 -- 417
		if newFacing ~= self.facing then -- 417
			self.facing = newFacing -- 419
			self:redrawBody() -- 420
		end -- 420
		self.x = self.x + dir * self.moveSpeed * dt -- 422
		self.x = math.max( -- 423
			PLAYER_EDGE_MARGIN, -- 423
			math.min(GameConfig.MAP_WIDTH - PLAYER_EDGE_MARGIN, self.x) -- 423
		) -- 423
	end -- 423
	self.node.x = self.x -- 426
	self:redrawFx() -- 427
	return self:findNearestLandmark() -- 428
end -- 368
function Player.prototype.findNearestLandmark(self) -- 431
	if self.dead then -- 431
		return nil -- 433
	end -- 433
	local bestId = nil -- 434
	local bestDist = GameConfig.PLAYER.interactRange -- 435
	local landmarks = GameConfig.MAP_LANDMARKS -- 436
	local keys = __TS__ObjectKeys(landmarks) -- 437
	for ____, key in ipairs(keys) do -- 438
		do -- 438
			if key == "WEST_COAST" or key == "EAST_COAST" then -- 438
				goto __continue49 -- 440
			end -- 440
			local lm = landmarks[key] -- 442
			local dist = math.abs(self.x - lm.x) -- 443
			if dist <= bestDist then -- 443
				bestDist = dist -- 445
				bestId = key -- 446
			end -- 446
		end -- 446
		::__continue49:: -- 446
	end -- 446
	return bestId -- 449
end -- 431
function Player.prototype.triggerQilinStep(self, enemies) -- 455
	if self.dead then -- 455
		return {triggered = false, hitCount = 0} -- 456
	end -- 456
	if self.attackCooldownTimer > 0 then -- 456
		return {triggered = false, hitCount = 0} -- 458
	end -- 458
	self.attackCooldownTimer = self.attackCooldown / self.attackScale -- 463
	soundSfx("qilin_punch") -- 464
	soundSfx("shockwave") -- 465
	self.auraTimer = GameConfig.PLAYER.auraDuration -- 466
	self.slashFxTimer = 0.22 -- 467
	self.moveTargetX = nil -- 468
	local oldX = self.x -- 470
	self.x = math.max( -- 471
		PLAYER_EDGE_MARGIN, -- 472
		math.min(GameConfig.MAP_WIDTH - PLAYER_EDGE_MARGIN, self.x + self.facing * GameConfig.PLAYER.dashDistance) -- 473
	) -- 473
	self.node.x = self.x -- 475
	playFx( -- 481
		self.node.parent, -- 482
		"fx_slash", -- 483
		self.x + self.facing * 40, -- 484
		GameConfig.GROUND_Y + 32, -- 485
		0.26, -- 486
		0.35, -- 487
		0, -- 488
		self.facing < 0 -- 489
	) -- 489
	playFx( -- 492
		self.node.parent, -- 492
		"fx_shockwave", -- 492
		self.x, -- 492
		GameConfig.GROUND_Y + 4, -- 492
		0.3, -- 492
		0.8, -- 492
		0 -- 492
	) -- 492
	playFx( -- 494
		self.node.parent, -- 495
		"fx_slash", -- 496
		(oldX + self.x) / 2, -- 497
		GameConfig.GROUND_Y + 30, -- 498
		0.2, -- 499
		0.6, -- 500
		0, -- 501
		self.facing < 0 -- 502
	) -- 502
	local hitCount = 0 -- 505
	local reach = self.attackRange -- 506
	for ____, enemy in ipairs(enemies) do -- 507
		do -- 507
			if enemy.dead then -- 507
				goto __continue56 -- 508
			end -- 508
			local dx = enemy.x - oldX -- 509
			local ____temp_0 -- 510
			if self.facing > 0 then -- 510
				____temp_0 = dx >= -20 and dx <= reach + 50 -- 510
			else -- 510
				____temp_0 = dx <= 20 and dx >= -(reach + 50) -- 510
			end -- 510
			local inFront = ____temp_0 -- 510
			local nearEnd = math.abs(enemy.x - self.x) <= reach -- 511
			if inFront or nearEnd then -- 511
				enemy:takeDamage(self.attackDamage * self.attackScale, self.facing * self.knockbackDistance) -- 513
				hitCount = hitCount + 1 -- 517
			end -- 517
		end -- 517
		::__continue56:: -- 517
	end -- 517
	self:redrawFx() -- 521
	return {triggered = true, hitCount = hitCount} -- 522
end -- 455
function Player.prototype.triggerLightAttack(self, enemies) -- 530
	if self.dead then -- 530
		return {triggered = false, hitCount = 0} -- 531
	end -- 531
	if self.lightCooldownTimer > 0 then -- 531
		return {triggered = false, hitCount = 0} -- 533
	end -- 533
	self.lightCooldownTimer = self.lightCooldown / self.attackScale -- 536
	soundSfx("sword_slash") -- 537
	self.slashFxTimer = math.max(self.slashFxTimer, 0.16) -- 539
	self.moveTargetX = nil -- 540
	playFx( -- 542
		self.node.parent, -- 543
		"fx_slash", -- 544
		self.x + self.facing * 30, -- 545
		GameConfig.GROUND_Y + 30, -- 546
		0.18, -- 547
		0.28, -- 548
		0, -- 549
		self.facing < 0 -- 550
	) -- 550
	local hitCount = 0 -- 553
	local range = GameConfig.PLAYER.lightRange -- 554
	for ____, enemy in ipairs(enemies) do -- 555
		do -- 555
			if enemy.dead then -- 555
				goto __continue63 -- 556
			end -- 556
			local dx = enemy.x - self.x -- 557
			local ____temp_1 -- 559
			if self.facing > 0 then -- 559
				____temp_1 = dx >= -16 and dx <= range -- 559
			else -- 559
				____temp_1 = dx <= 16 and dx >= -range -- 559
			end -- 559
			local inFront = ____temp_1 -- 558
			if inFront then -- 558
				enemy:takeDamage(self.lightDamage * self.attackScale, self.facing * GameConfig.PLAYER.lightKnockback) -- 561
				hitCount = hitCount + 1 -- 565
			end -- 565
		end -- 565
		::__continue63:: -- 565
	end -- 565
	self:redrawFx() -- 568
	return {triggered = true, hitCount = hitCount} -- 569
end -- 530
function Player.prototype.triggerRally(self, villagers) -- 575
	if self.dead then -- 575
		return {triggered = false, recalledCount = 0} -- 576
	end -- 576
	if self.rallyCooldownTimer > 0 then -- 576
		return {triggered = false, recalledCount = 0} -- 578
	end -- 578
	self.rallyCooldownTimer = self.rallyCooldown -- 580
	soundSfx("drum_rally") -- 581
	local recalledCount = 0 -- 582
	for ____, v in ipairs(villagers) do -- 584
		do -- 584
			if v.dead then -- 584
				goto __continue70 -- 585
			end -- 585
			if v.x > GameConfig.MAP_LANDMARKS.EAST_GATE.x then -- 585
				v:orderRally(GameConfig.MAP_LANDMARKS.INNER_GATE.x - 60 + (v.id % 5 - 2) * 22, 8) -- 588
				recalledCount = recalledCount + 1 -- 592
			elseif v.role == "MILITIA" or v.role == "KUNG_FU" then -- 592
				v:orderRally(self.x, 3) -- 594
				recalledCount = recalledCount + 1 -- 595
			end -- 595
		end -- 595
		::__continue70:: -- 595
	end -- 595
	return {triggered = true, recalledCount = recalledCount} -- 598
end -- 575
function Player.prototype.isInAura(self, targetX) -- 605
	return self.auraTimer > 0 and math.abs(targetX - self.x) <= self.auraRadius -- 606
end -- 605
__TS__SetDescriptor( -- 605
	Player.prototype, -- 605
	"attackDamage", -- 605
	{get = function(self) -- 605
		return GameConfig.PLAYER.attackDamage * GameState.instance:rogueMul("fistDamage") -- 119
	end}, -- 119
	true -- 119
) -- 119
__TS__SetDescriptor( -- 119
	Player.prototype, -- 119
	"lightDamage", -- 119
	{get = function(self) -- 119
		return GameConfig.PLAYER.lightDamage * GameState.instance:rogueMul("lightDamage") -- 124
	end}, -- 124
	true -- 124
) -- 124
__TS__SetDescriptor( -- 124
	Player.prototype, -- 124
	"attackRange", -- 124
	{get = function(self) -- 124
		return GameConfig.PLAYER.attackRange + GameState.instance:rogueAdd("attackRange") -- 129
	end}, -- 129
	true -- 129
) -- 129
__TS__SetDescriptor( -- 129
	Player.prototype, -- 129
	"moveSpeed", -- 129
	{get = function(self) -- 129
		return GameConfig.PLAYER.moveSpeed * GameState.instance:rogueMul("moveSpeed") -- 134
	end}, -- 134
	true -- 134
) -- 134
__TS__SetDescriptor( -- 134
	Player.prototype, -- 134
	"knockbackDistance", -- 134
	{get = function(self) -- 134
		return GameConfig.PLAYER.knockbackDistance + GameState.instance:rogueAdd("knockback") -- 139
	end}, -- 139
	true -- 139
) -- 139
__TS__SetDescriptor( -- 139
	Player.prototype, -- 139
	"auraRadius", -- 139
	{get = function(self) -- 139
		return GameConfig.PLAYER.auraRadius + GameState.instance:rogueAdd("auraRadius") -- 144
	end}, -- 144
	true -- 144
) -- 144
__TS__SetDescriptor( -- 144
	Player.prototype, -- 144
	"attackCooldown", -- 144
	{get = function(self) -- 144
		return GameConfig.PLAYER.attackCooldown * GameState.instance:rogueMul("cooldown") -- 149
	end}, -- 149
	true -- 149
) -- 149
__TS__SetDescriptor( -- 149
	Player.prototype, -- 149
	"lightCooldown", -- 149
	{get = function(self) -- 149
		return GameConfig.PLAYER.lightCooldown * GameState.instance:rogueMul("cooldown") -- 154
	end}, -- 154
	true -- 154
) -- 154
__TS__SetDescriptor( -- 154
	Player.prototype, -- 154
	"rallyCooldown", -- 154
	{get = function(self) -- 154
		return GameConfig.PLAYER.rallyCooldown * GameState.instance:rogueMul("cooldown") -- 159
	end}, -- 159
	true -- 159
) -- 159
__TS__SetDescriptor( -- 159
	Player.prototype, -- 159
	"maxHp", -- 159
	{get = function(self) -- 159
		return GameConfig.PLAYER.maxHp + GameState.instance:rogueAdd("maxHp") -- 169
	end}, -- 169
	true -- 169
) -- 169
__TS__SetDescriptor( -- 169
	Player.prototype, -- 169
	"hpRatio", -- 169
	{get = function(self) -- 169
		return self.maxHp > 0 and math.max( -- 195
			0, -- 195
			math.min(1, self.hp / self.maxHp) -- 195
		) or 0 -- 195
	end}, -- 195
	true -- 195
) -- 195
__TS__SetDescriptor( -- 195
	Player.prototype, -- 195
	"desperate", -- 195
	{get = function(self) -- 195
		return not self.dead and self.hp <= self.maxHp * GameConfig.PLAYER.desperateThreshold -- 200
	end}, -- 200
	true -- 200
) -- 200
__TS__SetDescriptor( -- 200
	Player.prototype, -- 200
	"attackScale", -- 200
	{get = function(self) -- 200
		return self.desperate and GameConfig.PLAYER.desperateAttackScale or 1 -- 211
	end}, -- 211
	true -- 211
) -- 211
__TS__SetDescriptor( -- 211
	Player.prototype, -- 211
	"reviveRemain", -- 211
	{get = function(self) -- 211
		return self.dead and math.max(0, self.reviveTimer) or 0 -- 216
	end}, -- 216
	true -- 216
) -- 216
__TS__SetDescriptor( -- 216
	Player.prototype, -- 216
	"invulnRemain", -- 216
	{get = function(self) -- 216
		return self.invulnTimer -- 221
	end}, -- 221
	true -- 221
) -- 221
return ____exports -- 221
-- [ts]: Enemy.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ArraySplice = ____lualib.__TS__ArraySplice -- 1
local __TS__SetDescriptor = ____lualib.__TS__SetDescriptor -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Color = ____Dora.Color -- 1
local DrawNode = ____Dora.DrawNode -- 1
local Label = ____Dora.Label -- 1
local Node = ____Dora.Node -- 1
local Size = ____Dora.Size -- 1
local Vec2 = ____Dora.Vec2 -- 1
local ____GameConfig = require("src.config.GameConfig") -- 2
local GameConfig = ____GameConfig.GameConfig -- 2
local ____GameState = require("src.config.GameState") -- 3
local GameState = ____GameState.GameState -- 3
local ____Assets = require("src.config.Assets") -- 5
local animAccByMove = ____Assets.animAccByMove -- 5
local animAccByTime = ____Assets.animAccByTime -- 5
local animFrameOf = ____Assets.animFrameOf -- 5
local artAnimCount = ____Assets.artAnimCount -- 5
local artAnimInto = ____Assets.artAnimInto -- 5
local artHide = ____Assets.artHide -- 5
local artReady = ____Assets.artReady -- 5
local artStretch = ____Assets.artStretch -- 5
local ____Sound = require("src.audio.Sound") -- 6
local soundSfx = ____Sound.soundSfx -- 6
local ____Fx = require("src.ui.Fx") -- 7
local playFx = ____Fx.playFx -- 7
local ____HitFlash = require("src.ui.HitFlash") -- 8
local HitFlashFx = ____HitFlash.HitFlashFx -- 8
local playerTarget = nil -- 21
--- 主角进场时登记一次，倭寇才知道该砍谁（传 undefined 可解除）
function ____exports.setPlayerTarget(target) -- 24
	playerTarget = target -- 25
end -- 24
--- 怒吼纠集的持续秒数。GameConfig.ENEMIES.* 目前只给了半径/倍率/冷却，
-- 没有持续时间字段，先落成模块常量；主控把它搬进 GameConfig 后改这一行即可。
local WAR_CRY_SECONDS = 4 -- 32
--- 同时挂着的吼声上限：防换场景时旧贼兵把广播表越撑越大
local WAR_CRY_MAX = 8 -- 34
--- 正在吼的贼兵（本人每帧刷新 warCryTimer，别人从这张表里读半径与倍率）
local cryList = {} -- 37
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 39
	local verts = { -- 48
		Vec2(x, y), -- 48
		Vec2(x + w, y), -- 48
		Vec2(x + w, y + h), -- 48
		Vec2(x, y + h) -- 48
	} -- 48
	if borderColor ~= nil then -- 48
		draw:drawPolygon( -- 50
			verts, -- 50
			Color(fillColor), -- 50
			1.5, -- 50
			Color(borderColor) -- 50
		) -- 50
	else -- 50
		draw:drawPolygon( -- 52
			verts, -- 52
			Color(fillColor) -- 52
		) -- 52
	end -- 52
end -- 39
--- 倭寇敌人实体
____exports.Enemy = __TS__Class() -- 59
local Enemy = ____exports.Enemy -- 59
Enemy.name = "Enemy" -- 59
function Enemy.prototype.____constructor(self, ____type, spawnX, side) -- 124
	if spawnX == nil then -- 124
		spawnX = GameConfig.SPAWN_EAST_X -- 124
	end -- 124
	if side == nil then -- 124
		side = "E" -- 124
	end -- 124
	self.faceRight = false -- 65
	self.dead = false -- 83
	self.bribed = false -- 85
	self.escaped = false -- 87
	self.dying = 0 -- 89
	self.bribeStunTimer = 0 -- 90
	self.attackTimer = 0 -- 91
	self.hitFlashTimer = 0 -- 92
	self.animName = "" -- 93
	self.animAcc = 0 -- 94
	self.chargeTimer = 0 -- 99
	self.chargePending = false -- 101
	self.engaged = false -- 103
	self.parryFlash = false -- 105
	self.warCryTimer = 0 -- 107
	self.warCryCdTimer = 0 -- 109
	self.hasteTimer = 0 -- 111
	self.hasteScale = 1 -- 112
	self.slowTimer = 0 -- 118
	self.slowScale = 1 -- 119
	self.terrainDamageSum = 0 -- 121
	self.terrainHitCount = 0 -- 122
	self.type = ____type -- 125
	self.side = side -- 126
	self.dir = side == "E" and -1 or 1 -- 127
	self.x = spawnX -- 128
	self.animPrevX = spawnX -- 129
	local cfg = GameConfig.ENEMIES[____type] -- 130
	self.maxHp = cfg.maxHp -- 131
	self.hp = cfg.maxHp -- 132
	self.node = Node() -- 134
	self.node.x = self.x -- 135
	self.node.y = GameConfig.GROUND_Y -- 136
	self.bodyDraw = DrawNode() -- 138
	self.node:addChild(self.bodyDraw) -- 139
	self.artNode = Node() -- 142
	self.node:addChild(self.artNode) -- 143
	self.flash = __TS__New(HitFlashFx, self.artNode) -- 146
	local barW = cfg.width + 12 -- 149
	local barBg = artStretch("ui_bar_empty", barW, 10) -- 150
	if barBg ~= nil then -- 150
		barBg.anchor = Vec2(0, 0) -- 152
		barBg.x = -barW / 2 -- 153
		barBg.y = cfg.height + 3 -- 154
		self.node:addChild(barBg) -- 155
	end -- 155
	self.barBgArt = barBg -- 157
	local barFill = artStretch("ui_bar_health", cfg.width + 8, 5) -- 161
	if barFill ~= nil then -- 161
		barFill.anchor = Vec2(0, 0) -- 163
		barFill.x = -cfg.width / 2 - 4 -- 164
		barFill.y = cfg.height + 5 -- 165
		self.node:addChild(barFill) -- 166
	end -- 166
	self.barFillArt = barFill -- 168
	self.nameLabel = Label("sarasa-mono-sc-regular", ____type == "BOSS" and 16 or 12) -- 170
	self.nameLabel.text = ____type == "SCOUT" and "倭探" or cfg.name -- 171
	self.nameLabel.color = Color(____type == "BOSS" and 4294881970 or 4293060848) -- 172
	self.nameLabel.y = cfg.height + 16 -- 173
	self.node:addChild(self.nameLabel) -- 174
	self:refreshVisual() -- 176
end -- 124
function Enemy.prototype.refreshVisual(self) -- 179
	local cfg = GameConfig.ENEMIES[self.type] -- 180
	local hw = cfg.width / 2 -- 181
	local fill = self.hitFlashTimer > 0 and (self.parryFlash and 4287679988 or 4294967295) or cfg.color -- 182
	self.bodyDraw:clear() -- 183
	local hasArt = artReady("enemy_" .. self.type) or artAnimCount( -- 185
		"enemy_" .. self.type, -- 185
		"enemy_" .. string.lower(self.type) -- 185
	) > 0 -- 185
	if not hasArt then -- 185
		drawRect( -- 187
			self.bodyDraw, -- 187
			-hw, -- 187
			0, -- 187
			cfg.width, -- 187
			cfg.height, -- 187
			fill, -- 187
			4279902252 -- 187
		) -- 187
		if self.dir == 1 then -- 187
			drawRect( -- 190
				self.bodyDraw, -- 190
				hw, -- 190
				cfg.height * 0.45, -- 190
				16, -- 190
				4, -- 190
				4293060848 -- 190
			) -- 190
		else -- 190
			drawRect( -- 192
				self.bodyDraw, -- 192
				-hw - 16, -- 192
				cfg.height * 0.45, -- 192
				16, -- 192
				4, -- 192
				4293060848 -- 192
			) -- 192
		end -- 192
	end -- 192
	local pct = math.max(0, self.hp / self.maxHp) -- 196
	local baseName = self.type == "SCOUT" and "倭探" or cfg.name -- 198
	if self.bribed then -- 198
		self.nameLabel.text = baseName .. "·收银退兵" -- 200
		self.nameLabel.color = Color(4294369374) -- 201
	else -- 201
		local suffix = "" -- 203
		if self.chargePending then -- 203
			suffix = "·居合·刀满" -- 204
		elseif self.chargeTimer > 0 then -- 204
			suffix = "·居合" -- 205
		end -- 205
		self.nameLabel.text = baseName .. suffix -- 206
		local nameColor = self.type == "BOSS" and 4294881970 or 4293060848 -- 207
		if self.chargeTimer > 0 or self.chargePending then -- 207
			nameColor = 4294964164 -- 208
		end -- 208
		self.nameLabel.color = Color(nameColor) -- 209
	end -- 209
	if self.barBgArt == nil then -- 209
		drawRect( -- 212
			self.bodyDraw, -- 212
			-hw - 4, -- 212
			cfg.height + 5, -- 212
			cfg.width + 8, -- 212
			5, -- 212
			4281153352 -- 212
		) -- 212
	end -- 212
	local fillW = (cfg.width + 8) * pct -- 216
	if self.barFillArt ~= nil and not self.bribed then -- 216
		self.barFillArt.visible = fillW > 0.5 -- 218
		if self.barFillArt.visible then -- 218
			self.barFillArt.size = Size(fillW, 5) -- 219
		end -- 219
	else -- 219
		if self.barFillArt ~= nil then -- 219
			self.barFillArt.visible = false -- 221
		end -- 221
		drawRect( -- 222
			self.bodyDraw, -- 222
			-hw - 4, -- 222
			cfg.height + 5, -- 222
			fillW, -- 222
			5, -- 222
			self.bribed and 4294369374 or 4293213758 -- 222
		) -- 222
	end -- 222
	local chargeSeconds = self:optNum(cfg.chargeSeconds, 0) -- 225
	if chargeSeconds > 0 and (self.chargeTimer > 0 or self.chargePending) then -- 225
		local progress = self.chargePending and 1 or math.max(0, 1 - self.chargeTimer / chargeSeconds) -- 227
		local reach = cfg.attackRange * progress -- 228
		local bladeX = self.dir > 0 and hw or -hw - reach -- 229
		drawRect( -- 230
			self.bodyDraw, -- 230
			bladeX, -- 230
			cfg.height * 0.45, -- 230
			reach, -- 230
			3, -- 230
			self.chargePending and 4294964164 or 3439320226 -- 230
		) -- 230
		drawRect( -- 232
			self.bodyDraw, -- 232
			-hw - 3, -- 232
			-3, -- 232
			cfg.width + 6, -- 232
			6, -- 232
			1155874366 -- 232
		) -- 232
	end -- 232
	if self.hasteTimer > 0 then -- 232
		local streak = cfg.width * 0.9 -- 236
		local backX = self.dir > 0 and -hw - streak or hw -- 237
		drawRect( -- 238
			self.bodyDraw, -- 238
			backX, -- 238
			cfg.height * 0.35, -- 238
			streak, -- 238
			3, -- 238
			2583093342 -- 238
		) -- 238
		drawRect( -- 239
			self.bodyDraw, -- 239
			backX, -- 239
			cfg.height * 0.55, -- 239
			streak * 0.7, -- 239
			3, -- 239
			1727455326 -- 239
		) -- 239
	end -- 239
	if self.slowTimer > 0 then -- 239
		drawRect( -- 245
			self.bodyDraw, -- 245
			-hw - 4, -- 245
			-3, -- 245
			cfg.width + 8, -- 245
			5, -- 245
			1725341230 -- 245
		) -- 245
		drawRect( -- 246
			self.bodyDraw, -- 246
			-hw - 9, -- 246
			2, -- 246
			5, -- 246
			12, -- 246
			4287328071 -- 246
		) -- 246
		drawRect( -- 247
			self.bodyDraw, -- 247
			hw + 4, -- 247
			2, -- 247
			5, -- 247
			12, -- 247
			4287328071 -- 247
		) -- 247
	end -- 247
end -- 179
function Enemy.prototype.optNum(self, value, fallback) -- 252
	return value == nil and fallback or value -- 253
end -- 252
function Enemy.prototype.speedScale(self) -- 263
	local h = self.hasteTimer > 0 and self.hasteScale or 1 -- 264
	local s = self.slowTimer > 0 and self.slowScale or 1 -- 265
	return h * s -- 266
end -- 263
function Enemy.prototype.applySlow(self, scale, seconds) -- 279
	if self.dead or self.escaped then -- 279
		return -- 280
	end -- 280
	if scale >= 1 or seconds <= 0 then -- 280
		return -- 281
	end -- 281
	local s = math.max(0.05, scale) -- 282
	local wasSlowed = self.slowTimer > 0 -- 283
	if not wasSlowed or s < self.slowScale then -- 283
		self.slowScale = s -- 285
		self.slowTimer = seconds -- 286
	elseif seconds > self.slowTimer then -- 286
		self.slowTimer = seconds -- 288
	end -- 288
	if not wasSlowed then -- 288
		self:refreshVisual() -- 290
	end -- 290
end -- 279
function Enemy.prototype.terrainDamage(self, amount) -- 326
	if self.dead or self.escaped then -- 326
		return -- 327
	end -- 327
	if amount <= 0 then -- 327
		return -- 328
	end -- 328
	self.terrainDamageSum = self.terrainDamageSum + amount -- 329
	self.terrainHitCount = self.terrainHitCount + 1 -- 330
	self.hp = self.hp - amount -- 331
	if self.hp <= 0 then -- 331
		self:collapse() -- 333
		return -- 334
	end -- 334
	self:refreshVisual() -- 336
end -- 326
function Enemy.prototype.tryBeginCharge(self) -- 344
	local cfg = GameConfig.ENEMIES[self.type] -- 345
	local chargeSeconds = self:optNum(cfg.chargeSeconds, 0) -- 346
	if chargeSeconds <= 0 or self.engaged or self.chargePending then -- 346
		return false -- 347
	end -- 347
	if self.attackTimer > 0 then -- 347
		return false -- 348
	end -- 348
	self.chargeTimer = chargeSeconds -- 349
	self:refreshVisual() -- 350
	return true -- 351
end -- 344
function Enemy.prototype.strikeDamage(self) -- 355
	local cfg = GameConfig.ENEMIES[self.type] -- 356
	self.engaged = true -- 357
	if not self.chargePending then -- 357
		return cfg.attackDamage -- 358
	end -- 358
	self.chargePending = false -- 359
	return cfg.attackDamage * self:optNum(cfg.chargeDamageScale, 1) -- 360
end -- 355
function Enemy.prototype.tickWarCry(self, dt, cfg) -- 368
	local radius = self:optNum(cfg.warCryRadius, 0) -- 369
	local cooldown = self:optNum(cfg.warCryCooldown, 0) -- 370
	local scale = self:optNum(cfg.warCrySpeedScale, 1) -- 371
	if radius > 0 and cooldown > 0 and self.warCryCdTimer <= 0 then -- 371
		self.warCryCdTimer = cooldown -- 373
		self.warCryTimer = WAR_CRY_SECONDS -- 374
		if #cryList >= WAR_CRY_MAX then -- 374
			__TS__ArraySplice(cryList, 0, 1) -- 375
		end -- 375
		cryList[#cryList + 1] = self -- 376
		self.hasteTimer = WAR_CRY_SECONDS -- 377
		self.hasteScale = scale -- 378
		soundSfx("wave_horn") -- 379
		self:refreshVisual() -- 380
	end -- 380
	if self.warCryCdTimer > 0 then -- 380
		self.warCryCdTimer = math.max(0, self.warCryCdTimer - dt) -- 382
	end -- 382
	if self.warCryTimer > 0 then -- 382
		self.warCryTimer = math.max(0, self.warCryTimer - dt) -- 383
	end -- 383
	if self.hasteTimer > 0 then -- 383
		self.hasteTimer = math.max(0, self.hasteTimer - dt) -- 385
		if self.hasteTimer == 0 then -- 385
			self.hasteScale = 1 -- 387
			self:refreshVisual() -- 388
		end -- 388
	end -- 388
	do -- 388
		local i = #cryList - 1 -- 392
		while i >= 0 do -- 392
			do -- 392
				local c = cryList[i + 1] -- 393
				if c.dead or c.escaped or c.bribed or c.warCryTimer <= 0 or c.node.parent == nil then -- 393
					__TS__ArraySplice(cryList, i, 1) -- 395
					goto __continue51 -- 396
				end -- 396
				if c == self or c.side ~= self.side then -- 396
					goto __continue51 -- 398
				end -- 398
				local cCfg = GameConfig.ENEMIES[c.type] -- 399
				local cRadius = self:optNum(cCfg.warCryRadius, 0) -- 400
				if cRadius <= 0 or math.abs(c.x - self.x) > cRadius then -- 400
					goto __continue51 -- 401
				end -- 401
				local cScale = self:optNum(cCfg.warCrySpeedScale, 1) -- 402
				local wasHasted = self.hasteTimer > 0 -- 403
				self.hasteTimer = math.max(self.hasteTimer, c.warCryTimer) -- 404
				self.hasteScale = math.max(self.hasteScale, cScale) -- 405
				if not wasHasted then -- 405
					self:refreshVisual() -- 406
				end -- 406
			end -- 406
			::__continue51:: -- 406
			i = i - 1 -- 392
		end -- 392
	end -- 392
end -- 368
function Enemy.prototype.swingFx(self, targetX) -- 415
	local parent = self.node.parent -- 416
	if parent == nil then -- 416
		return -- 417
	end -- 417
	local fx = GameConfig.COMBAT_FX -- 418
	local body = GameConfig.ENEMIES[self.type] -- 419
	local dir = targetX >= self.x and 1 or -1 -- 420
	playFx( -- 421
		parent, -- 422
		fx.slashArt, -- 423
		self.x + dir * (body.width / 2 + fx.slashOffsetX), -- 424
		GameConfig.GROUND_Y + fx.slashY, -- 425
		fx.slashLife, -- 426
		fx.slashGrow, -- 427
		0, -- 428
		dir < 0 -- 429
	) -- 429
end -- 415
function Enemy.prototype.takeDamage(self, amount, knockbackX) -- 433
	if knockbackX == nil then -- 433
		knockbackX = 0 -- 433
	end -- 433
	if self.dead then -- 433
		return -- 434
	end -- 434
	local defCfg = GameConfig.ENEMIES[self.type] -- 437
	local parryRatio = self:optNum(defCfg.parryRatio, 0) -- 438
	local parried = parryRatio > 0 and math.random() < parryRatio -- 439
	self.parryFlash = parried -- 440
	self.hp = self.hp - (parried and amount * 0.5 or amount) -- 441
	self.hitFlashTimer = GameConfig.COMBAT_FX.hitFlashSeconds -- 442
	self.flash:play(self.hitFlashTimer, parried) -- 444
	soundSfx(parried and "sword_slash" or "hurt") -- 445
	if knockbackX ~= 0 and not parried then -- 445
		self.x = math.min(GameConfig.MAP_WIDTH - 40, self.x + knockbackX) -- 447
		self.node.x = self.x -- 448
	end -- 448
	if self.hp <= 0 then -- 448
		self:collapse() -- 451
		return -- 452
	end -- 452
	self:refreshVisual() -- 454
end -- 433
function Enemy.prototype.collapse(self) -- 465
	self.hp = 0 -- 466
	self.dead = true -- 467
	self.slowTimer = 0 -- 471
	self.slowScale = 1 -- 472
	local cfg = GameConfig.ENEMIES[self.type] -- 473
	GameState.instance:addSilver(cfg.rewardSilver) -- 474
	local ____GameState_instance_0, ____totalKills_1 = GameState.instance, "totalKills" -- 474
	____GameState_instance_0[____totalKills_1] = ____GameState_instance_0[____totalKills_1] + 1 -- 475
	self.dying = 0.7 -- 476
	soundSfx("enemy_die") -- 477
	self:tickAnim(0) -- 478
end -- 465
function Enemy.prototype.bribe(self) -- 482
	if self.dead or self.bribed then -- 482
		return -- 483
	end -- 483
	self.bribed = true -- 484
	if self.type == "BOSS" then -- 484
		self.bribeStunTimer = GameConfig.BRIBE_BOSS_STUN_SECONDS -- 486
	else -- 486
		self.bribeStunTimer = 0 -- 488
	end -- 488
	self:refreshVisual() -- 490
end -- 482
function Enemy.prototype.tickAnim(self, dt) -- 494
	local styleId = "enemy_" .. self.type -- 495
	local base = "enemy_" .. string.lower(self.type) -- 496
	local moveDx = self.x - self.animPrevX -- 499
	local moving = math.abs(moveDx) > 0.5 -- 500
	if math.abs(moveDx) > 0.2 then -- 500
		self.faceRight = moveDx > 0 -- 501
	end -- 501
	self.animPrevX = self.x -- 502
	local name = "idle" -- 503
	if self.dead then -- 503
		name = "fall" -- 505
	elseif self.attackTimer > 0 then -- 505
		name = "attack" -- 507
	elseif moving then -- 507
		name = "walk" -- 509
	end -- 509
	local prefix = name == "idle" and base or (base .. "_") .. name -- 513
	local frames = artAnimCount(styleId, prefix) -- 514
	if frames == 0 and name ~= "walk" then -- 514
		prefix = base .. "_walk" -- 516
		frames = artAnimCount(styleId, prefix) -- 517
	end -- 517
	if frames == 0 then -- 517
		prefix = base -- 520
		frames = artAnimCount(styleId, prefix) -- 521
	end -- 521
	if frames == 0 then -- 521
		artHide(self.artNode) -- 524
		return -- 525
	end -- 525
	if self.animName ~= name then -- 525
		self.animName = name -- 529
		self.animAcc = 0 -- 530
	end -- 530
	local animDt = dt * GameConfig.ANIM_TIME_SCALE -- 532
	self.animAcc = name == "walk" and animAccByMove( -- 534
		self.animAcc, -- 536
		frames, -- 536
		math.abs(moveDx) -- 536
	) or animAccByTime(name, self.animAcc, frames, animDt) -- 536
	local useRightArt = self.faceRight and artAnimCount(styleId, prefix .. "_r") > 0 -- 539
	if useRightArt then -- 539
		prefix = prefix .. "_r" -- 540
	end -- 540
	artAnimInto( -- 541
		self.artNode, -- 541
		styleId, -- 541
		prefix, -- 541
		animFrameOf(name, self.animAcc, frames) -- 541
	) -- 541
	self.artNode.scaleX = useRightArt and 1 or (self.faceRight and -1 or 1) -- 543
end -- 494
function Enemy.prototype.update(self, dt, villagers) -- 546
	if self.dead then -- 546
		if self.dying > 0 then -- 546
			self.dying = math.max(0, self.dying - dt) -- 550
			self:tickAnim(dt) -- 551
			if self.dying == 0 then -- 551
				self.node:removeFromParent() -- 552
			end -- 552
		end -- 552
		return -- 554
	end -- 554
	if self.escaped then -- 554
		return -- 556
	end -- 556
	self:tickAnim(dt) -- 558
	if self.bribed then -- 558
		local cfg0 = GameConfig.ENEMIES[self.type] -- 562
		if self.type == "BOSS" then -- 562
			self.bribeStunTimer = math.max(0, self.bribeStunTimer - dt) -- 564
			if self.bribeStunTimer > 0 then -- 564
				return -- 565
			end -- 565
			self.bribed = false -- 566
			self:refreshVisual() -- 567
		else -- 567
			self.x = self.x + -self.dir * cfg0.moveSpeed * 1.3 * dt -- 570
			self.node.x = self.x -- 571
			if self.x >= GameConfig.MAP_WIDTH - 130 or self.x <= 130 then -- 571
				self.escaped = true -- 573
				self.node:removeFromParent() -- 574
			end -- 574
			return -- 576
		end -- 576
	end -- 576
	if self.attackTimer > 0 then -- 576
		self.attackTimer = math.max(0, self.attackTimer - dt) -- 580
	end -- 580
	self.flash:tick(dt) -- 581
	if self.hitFlashTimer > 0 then -- 581
		self.hitFlashTimer = math.max(0, self.hitFlashTimer - dt) -- 583
		if self.hitFlashTimer == 0 then -- 583
			self.parryFlash = false -- 585
			self:refreshVisual() -- 586
		end -- 586
	end -- 586
	if self.slowTimer > 0 then -- 586
		self.slowTimer = math.max(0, self.slowTimer - dt) -- 592
		if self.slowTimer == 0 then -- 592
			self.slowScale = 1 -- 594
			self:refreshVisual() -- 595
		end -- 595
	end -- 595
	local cfg = GameConfig.ENEMIES[self.type] -- 599
	local gs = GameState.instance -- 600
	self:tickWarCry(dt, cfg) -- 603
	if self.chargeTimer > 0 then -- 603
		self.chargeTimer = math.max(0, self.chargeTimer - dt) -- 607
		if self.chargeTimer == 0 then -- 607
			self.chargePending = true -- 609
			soundSfx("sword_slash") -- 610
		end -- 610
		self:refreshVisual() -- 612
		return -- 613
	end -- 613
	if playerTarget ~= nil and not playerTarget.dead then -- 613
		if math.abs(playerTarget.x - self.x) <= cfg.attackRange then -- 613
			if self:tryBeginCharge() then -- 613
				return -- 622
			end -- 622
			if self.attackTimer <= 0 then -- 622
				self.attackTimer = cfg.attackInterval -- 625
				local dmg = self:strikeDamage() -- 626
				local push = playerTarget.x >= self.x and 1 or -1 -- 628
				self:swingFx(playerTarget.x) -- 629
				playerTarget:takeDamage(dmg, push * GameConfig.PLAYER.knockbackDistance) -- 630
			end -- 630
			return -- 632
		end -- 632
	end -- 632
	local targetVillager = nil -- 637
	local bestDist = cfg.attackRange -- 638
	for ____, v in ipairs(villagers) do -- 639
		do -- 639
			if v.dead then -- 639
				goto __continue98 -- 640
			end -- 640
			if v.onWall then -- 640
				goto __continue98 -- 644
			end -- 644
			if v.garrisoned then -- 644
				goto __continue98 -- 650
			end -- 650
			local d = math.abs(v.x - self.x) -- 651
			if d <= bestDist then -- 651
				bestDist = d -- 653
				targetVillager = v -- 654
			end -- 654
		end -- 654
		::__continue98:: -- 654
	end -- 654
	if targetVillager then -- 654
		if self:tryBeginCharge() then -- 654
			return -- 659
		end -- 659
		if self.attackTimer <= 0 then -- 659
			self.attackTimer = cfg.attackInterval -- 661
			self:swingFx(targetVillager.x) -- 662
			targetVillager:takeDamage(self:strikeDamage()) -- 663
		end -- 663
		return -- 665
	end -- 665
	if gs.phase == "NIGHT" then -- 665
		local wallX = self.side == "E" and GameConfig.MAP_LANDMARKS.EAST_GATE.x or GameConfig.MAP_LANDMARKS.INNER_GATE.x -- 670
		local straggler = nil -- 674
		local huntDist = GameConfig.ENEMY_HUNT_RANGE -- 675
		for ____, v in ipairs(villagers) do -- 676
			do -- 676
				if v.dead then -- 676
					goto __continue108 -- 677
				end -- 677
				if v.onWall then -- 677
					goto __continue108 -- 679
				end -- 679
				if v.garrisoned then -- 679
					goto __continue108 -- 681
				end -- 681
				local ____temp_2 -- 683
				if self.side == "E" then -- 683
					____temp_2 = v.x > wallX -- 683
				else -- 683
					____temp_2 = v.x < wallX -- 683
				end -- 683
				local outside = ____temp_2 -- 683
				if not outside then -- 683
					goto __continue108 -- 684
				end -- 684
				local d = math.abs(v.x - self.x) -- 685
				if d <= huntDist then -- 685
					huntDist = d -- 687
					straggler = v -- 688
				end -- 688
			end -- 688
			::__continue108:: -- 688
		end -- 688
		if straggler ~= nil then -- 688
			if huntDist <= cfg.attackRange then -- 688
				if self:tryBeginCharge() then -- 688
					return -- 693
				end -- 693
				if self.attackTimer <= 0 then -- 693
					self.attackTimer = cfg.attackInterval -- 695
					self:swingFx(straggler.x) -- 696
					straggler:takeDamage(self:strikeDamage()) -- 697
				end -- 697
			else -- 697
				local dir = straggler.x > self.x and 1 or -1 -- 700
				self.engaged = false -- 702
				self.chargePending = false -- 703
				self.x = self.x + dir * cfg.moveSpeed * GameConfig.ENEMY_HUNT_SPEED_SCALE * self:speedScale() * dt -- 704
				self.node.x = self.x -- 705
			end -- 705
			return -- 707
		end -- 707
	end -- 707
	self.engaged = false -- 713
	self.chargePending = false -- 714
	local eastGateX = GameConfig.MAP_LANDMARKS.EAST_GATE.x -- 717
	if self.side == "E" and not gs.eastGateOpen and gs.eastGateHp > 0 and self.x >= eastGateX then -- 717
		if self.x - eastGateX <= cfg.attackRange + 24 then -- 717
			if self.attackTimer <= 0 then -- 717
				self.attackTimer = cfg.attackInterval -- 721
				self:swingFx(eastGateX) -- 722
				gs.eastGateHp = math.max(0, gs.eastGateHp - cfg.attackDamage) -- 723
			end -- 723
			return -- 725
		end -- 725
	end -- 725
	local innerGateX = GameConfig.MAP_LANDMARKS.INNER_GATE.x -- 733
	if self.side == "W" and not gs.innerGateOpen and gs.innerGateHp > 0 and self.x <= innerGateX then -- 733
		if innerGateX - self.x <= cfg.attackRange + 24 then -- 733
			if self.attackTimer <= 0 then -- 733
				self.attackTimer = cfg.attackInterval -- 737
				self:swingFx(innerGateX) -- 738
				gs.innerGateHp = math.max(0, gs.innerGateHp - cfg.attackDamage) -- 739
			end -- 739
			return -- 741
		end -- 741
	end -- 741
	local hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x -- 750
	if math.abs(self.x - hallX) <= cfg.attackRange + 36 then -- 750
		if self.attackTimer <= 0 then -- 750
			self.attackTimer = cfg.attackInterval -- 753
			self:swingFx(hallX) -- 754
			gs.ancestralHallHp = math.max(0, gs.ancestralHallHp - cfg.attackDamage) -- 755
		end -- 755
		return -- 757
	end -- 757
	self.x = self.side == "E" and math.max( -- 761
		hallX, -- 763
		self.x - cfg.moveSpeed * self:speedScale() * dt -- 763
	) or math.min( -- 763
		hallX, -- 764
		self.x + cfg.moveSpeed * self:speedScale() * dt -- 764
	) -- 764
	self.node.x = self.x -- 765
end -- 546
__TS__SetDescriptor( -- 546
	Enemy.prototype, -- 546
	"slowed", -- 546
	{get = function(self) -- 546
		return self.slowTimer > 0 -- 295
	end}, -- 295
	true -- 295
) -- 295
__TS__SetDescriptor( -- 295
	Enemy.prototype, -- 295
	"slowRemain", -- 295
	{get = function(self) -- 295
		return self.slowTimer -- 300
	end}, -- 300
	true -- 300
) -- 300
__TS__SetDescriptor( -- 300
	Enemy.prototype, -- 300
	"terrainDamageTaken", -- 300
	{get = function(self) -- 300
		return self.terrainDamageSum -- 305
	end}, -- 305
	true -- 305
) -- 305
__TS__SetDescriptor( -- 305
	Enemy.prototype, -- 305
	"terrainHits", -- 305
	{get = function(self) -- 305
		return self.terrainHitCount -- 310
	end}, -- 310
	true -- 310
) -- 310
return ____exports -- 310
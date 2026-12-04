-- [ts]: DefenseTower.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__ArraySplice = ____lualib.__TS__ArraySplice -- 1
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
local ____Assets = require("src.config.Assets") -- 6
local artHide = ____Assets.artHide -- 6
local artInto = ____Assets.artInto -- 6
local artSprite = ____Assets.artSprite -- 6
local ____Fx = require("src.ui.Fx") -- 7
local playFx = ____Fx.playFx -- 7
local ____Sound = require("src.audio.Sound") -- 8
local soundSfx = ____Sound.soundSfx -- 8
--- 塔身几何一律从 GameConfig.TOWER_GEOMETRY 取（旧版写死在这里，地面塔与门顶炮
-- 共用同一套常量却无处对账，TODO(主控) 已在第七轮关掉）。
-- 局部坐标均相对塔自身原点：地面塔的原点在地平线，门顶炮的原点在炮架底。
local GEO = GameConfig.TOWER_GEOMETRY -- 30
local TOWER_BODY_TOP = GEO.bodyTop -- 31
local GARRISON_SPACING = GEO.garrisonSpacing -- 32
local LABEL_Y = GEO.labelY -- 33
local LABEL_Y_MANNED = GEO.labelYManned -- 34
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 45
	local verts = { -- 54
		Vec2(x, y), -- 54
		Vec2(x + w, y), -- 54
		Vec2(x + w, y + h), -- 54
		Vec2(x, y + h) -- 54
	} -- 54
	if borderColor ~= nil then -- 54
		draw:drawPolygon( -- 56
			verts, -- 56
			Color(fillColor), -- 56
			1.5, -- 56
			Color(borderColor) -- 56
		) -- 56
	else -- 56
		draw:drawPolygon( -- 58
			verts, -- 58
			Color(fillColor) -- 58
		) -- 58
	end -- 58
end -- 45
--- 敌台佛郎机炮台。箭楼那一档已于第十二轮按用户令删除：三座开局白送的 ARROW
-- 敌台从 TOWER_SLOTS 撤走，射箭职能整体搬到城墙栈道的垛口（GameConfig.WALL_WALK）。
____exports.DefenseTower = __TS__Class() -- 66
local DefenseTower = ____exports.DefenseTower -- 66
DefenseTower.name = "DefenseTower" -- 66
function DefenseTower.prototype.____constructor(self, state) -- 90
	self.nearby = false -- 69
	self.cooldownTimer = 0 -- 81
	self.projectiles = {} -- 82
	self.smokes = {} -- 83
	self.garrisonList = {} -- 88
	self.state = state -- 91
	self.node = Node() -- 93
	self.node.x = state.x -- 94
	self.node.y = state.mountY -- 96
	self.bodyDraw = DrawNode() -- 98
	self.node:addChild(self.bodyDraw) -- 99
	self.artNode = Node() -- 102
	self.node:addChild(self.artNode) -- 103
	self.mountHolder = Node() -- 106
	self.node:addChild(self.mountHolder) -- 107
	self.bodyHolder = Node() -- 108
	self.node:addChild(self.bodyHolder) -- 109
	self.overlayDraw = DrawNode() -- 111
	self.node:addChild(self.overlayDraw) -- 112
	self.projDraw = DrawNode() -- 114
	self.node:addChild(self.projDraw) -- 115
	self.titleLabel = Label("sarasa-mono-sc-regular", 13) -- 117
	self.titleLabel.y = 148 -- 118
	self.node:addChild(self.titleLabel) -- 119
	self:refreshVisual() -- 121
end -- 90
function DefenseTower.prototype.setNearby(self, v) -- 124
	if self.nearby == v then -- 124
		return -- 125
	end -- 125
	self.nearby = v -- 126
	self:refreshVisual() -- 127
end -- 124
function DefenseTower.prototype.hasGarrison(self) -- 143
	return #self.garrisonList > 0 -- 144
end -- 143
function DefenseTower.prototype.isFull(self) -- 148
	return #self.garrisonList >= self.garrisonCapacity -- 149
end -- 148
function DefenseTower.prototype.canBoard(self) -- 153
	return self.state.unlocked and self.state.hp > 0 and not self:isFull() -- 154
end -- 153
function DefenseTower.prototype.hasVillager(self, villager) -- 158
	return self:garrisonIndexOf(villager) >= 0 -- 159
end -- 158
function DefenseTower.prototype.garrisonVillagers(self) -- 163
	local list = {} -- 164
	for ____, v in ipairs(self.garrisonList) do -- 165
		list[#list + 1] = v -- 165
	end -- 165
	return list -- 166
end -- 163
function DefenseTower.prototype.assign(self, villager) -- 174
	if villager.dead or not self:canBoard() then -- 174
		return false -- 175
	end -- 175
	if villager.garrisonTowerId == self.state.id then -- 175
		return false -- 176
	end -- 176
	if villager.garrisonTowerId ~= nil then -- 176
		villager:leaveTower() -- 177
	end -- 177
	local slot = #self.garrisonList -- 178
	local ____self_garrisonList_0 = self.garrisonList -- 178
	____self_garrisonList_0[#____self_garrisonList_0 + 1] = villager -- 179
	villager:boardTower( -- 180
		self.state.id, -- 181
		self.state.x + self:garrisonOffsetX(slot) + self.state.deckX, -- 182
		self.state.mountY - GameConfig.GROUND_Y + self.state.deckY -- 186
	) -- 186
	self:refreshVisual() -- 188
	return true -- 189
end -- 174
function DefenseTower.prototype.release(self, villager) -- 193
	local idx = self:garrisonIndexOf(villager) -- 194
	if idx < 0 then -- 194
		return false -- 195
	end -- 195
	__TS__ArraySplice(self.garrisonList, idx, 1) -- 196
	villager:leaveTower() -- 197
	self:refreshVisual() -- 198
	return true -- 199
end -- 193
function DefenseTower.prototype.releaseAll(self) -- 203
	for ____, v in ipairs(self.garrisonList) do -- 204
		v:leaveTower() -- 204
	end -- 204
	self.garrisonList = {} -- 205
	self:refreshVisual() -- 206
end -- 203
function DefenseTower.prototype.garrisonIndexOf(self, villager) -- 209
	do -- 209
		local i = 0 -- 210
		while i < #self.garrisonList do -- 210
			if self.garrisonList[i + 1] == villager then -- 210
				return i -- 211
			end -- 211
			i = i + 1 -- 210
		end -- 210
	end -- 210
	return -1 -- 213
end -- 209
function DefenseTower.prototype.garrisonOffsetX(self, slot) -- 217
	return (slot - (self.garrisonCapacity - 1) / 2) * GARRISON_SPACING -- 218
end -- 217
function DefenseTower.prototype.pruneGarrison(self) -- 222
	local kept = {} -- 223
	for ____, v in ipairs(self.garrisonList) do -- 224
		do -- 224
			if v.dead or v.garrisonTowerId ~= self.state.id then -- 224
				goto __continue30 -- 225
			end -- 225
			kept[#kept + 1] = v -- 226
		end -- 226
		::__continue30:: -- 226
	end -- 226
	if #kept ~= #self.garrisonList then -- 226
		self.garrisonList = kept -- 229
		self:refreshVisual() -- 230
	end -- 230
end -- 222
function DefenseTower.prototype.refreshVisual(self) -- 234
	self.bodyDraw:clear() -- 235
	self.overlayDraw:clear() -- 236
	local stats = GameConfig.TOWER_STATS[self.state.type] -- 237
	if self.state.gateMount ~= nil then -- 237
		self:refreshGateCannon() -- 240
		return -- 241
	end -- 241
	if not self.state.unlocked then -- 241
		artHide(self.artNode) -- 244
		self.artNode.y = 0 -- 245
		drawRect( -- 247
			self.bodyDraw, -- 247
			-30, -- 247
			0, -- 247
			60, -- 247
			10, -- 247
			4285231744, -- 247
			4279902252 -- 247
		) -- 247
		drawRect( -- 248
			self.bodyDraw, -- 248
			-24, -- 248
			10, -- 248
			48, -- 248
			14, -- 248
			4283785584, -- 248
			4279902252 -- 248
		) -- 248
		for ____, sx in ipairs({-20, -8, 6, 18}) do -- 249
			drawRect( -- 250
				self.bodyDraw, -- 250
				sx, -- 250
				24, -- 250
				4, -- 250
				22, -- 250
				4287328071, -- 250
				4282069030 -- 250
			) -- 250
		end -- 250
		drawRect( -- 252
			self.bodyDraw, -- 252
			-22, -- 252
			44, -- 252
			44, -- 252
			5, -- 252
			4287328071, -- 252
			4282069030 -- 252
		) -- 252
		self.titleLabel.text = "炮台空位(未修)" -- 253
		self.titleLabel.color = Color(4288720576) -- 254
		self.titleLabel.y = 62 -- 255
		self.titleLabel.visible = self.nearby -- 257
		return -- 258
	end -- 258
	local baseArt = "tower_cannon" -- 266
	local isOnWall = self.state.id == "INNER_TOWER" -- 268
	local artId = self.state.hp <= 0 and baseArt .. "_broken" or (self.state.level >= 2 and baseArt .. "_lv2" or (isOnWall and baseArt .. "_onwall" or baseArt)) -- 269
	self.artNode.y = self.state.hp > 0 and self.state.level < 2 and isOnWall and 205 or 0 -- 277
	local towerArt = artInto(self.artNode, artId) -- 278
	local manned = #self.garrisonList > 0 -- 279
	local pct = math.max(0, self.state.hp / self.state.maxHp) -- 280
	if towerArt == nil then -- 280
		drawRect( -- 282
			self.bodyDraw, -- 282
			-28, -- 282
			0, -- 282
			56, -- 282
			105, -- 282
			4283061608, -- 282
			4288720576 -- 282
		) -- 282
		drawRect( -- 283
			self.bodyDraw, -- 283
			-32, -- 283
			105, -- 283
			64, -- 283
			24, -- 283
			stats.color, -- 283
			4293060848 -- 283
		) -- 283
		drawRect( -- 285
			self.bodyDraw, -- 285
			12, -- 285
			112, -- 285
			26, -- 285
			8, -- 285
			4279902252 -- 285
		) -- 285
		if not manned then -- 285
			drawRect( -- 287
				self.overlayDraw, -- 287
				-32, -- 287
				0, -- 287
				64, -- 287
				TOWER_BODY_TOP + 24, -- 287
				2568100388 -- 287
			) -- 287
		else -- 287
			drawRect( -- 289
				self.overlayDraw, -- 289
				-9, -- 289
				TOWER_BODY_TOP - 34, -- 289
				18, -- 289
				30, -- 289
				4293213758, -- 289
				4294369374 -- 289
			) -- 289
		end -- 289
		drawRect( -- 291
			self.bodyDraw, -- 291
			-26, -- 291
			TOWER_BODY_TOP + 29, -- 291
			52, -- 291
			5, -- 291
			4281153352 -- 291
		) -- 291
		drawRect( -- 292
			self.bodyDraw, -- 292
			-26, -- 292
			TOWER_BODY_TOP + 29, -- 292
			52 * pct, -- 292
			5, -- 292
			4284724205 -- 292
		) -- 292
		self.titleLabel.y = manned and LABEL_Y_MANNED or LABEL_Y -- 293
	else -- 293
		towerArt.color = Color(manned and 4294967295 or 4289115848) -- 296
		local topY = self.state.level < 2 and isOnWall and 285 or (self.state.level >= 2 and 255 or 280) -- 297
		drawRect( -- 303
			self.bodyDraw, -- 303
			-26, -- 303
			topY + 6, -- 303
			52, -- 303
			5, -- 303
			4281153352 -- 303
		) -- 303
		drawRect( -- 304
			self.bodyDraw, -- 304
			-26, -- 304
			topY + 6, -- 304
			52 * pct, -- 304
			5, -- 304
			4284724205 -- 304
		) -- 304
		self.titleLabel.y = topY + (manned and 28 or 22) -- 305
	end -- 305
	self.titleLabel.text = manned and (((((stats.name .. " Lv.") .. tostring(self.state.level)) .. " · 驻兵 ") .. tostring(#self.garrisonList)) .. "/") .. tostring(self.garrisonCapacity) or ((stats.name .. " Lv.") .. tostring(self.state.level)) .. " · 无人驻守" -- 308
	self.titleLabel.color = Color(manned and 4294900927 or 4288720576) -- 311
end -- 234
function DefenseTower.prototype.refreshGateCannon(self) -- 319
	local gc = GameConfig.GATE_CANNON -- 320
	local stats = GameConfig.TOWER_STATS[self.state.type] -- 321
	artHide(self.artNode) -- 323
	self.artNode.y = 0 -- 324
	if not self.state.unlocked then -- 324
		artHide(self.mountHolder) -- 326
		artHide(self.bodyHolder) -- 327
		drawRect( -- 329
			self.bodyDraw, -- 329
			-30, -- 329
			0, -- 329
			60, -- 329
			6, -- 329
			4285231744, -- 329
			4279902252 -- 329
		) -- 329
		for ____, sx in ipairs({-26, 21}) do -- 330
			drawRect( -- 331
				self.bodyDraw, -- 331
				sx, -- 331
				6, -- 331
				5, -- 331
				26, -- 331
				4287328071, -- 331
				4282069030 -- 331
			) -- 331
		end -- 331
		self.titleLabel.text = "门顶炮位(未架)" -- 333
		self.titleLabel.color = Color(4288720576) -- 334
		self.titleLabel.y = gc.topLocal + 12 -- 335
		self.titleLabel.visible = self.nearby -- 336
		return -- 337
	end -- 337
	self.mountHolder.y = 0 -- 339
	local mountArt = artInto(self.mountHolder, "gate_cannon_mount") -- 340
	if mountArt == nil then -- 340
		drawRect( -- 342
			self.bodyDraw, -- 342
			-35, -- 342
			0, -- 342
			70, -- 342
			35, -- 342
			4283061608, -- 342
			4279902252 -- 342
		) -- 342
	end -- 342
	self.bodyHolder.y = self.state.mouthY -- 345
	local bodyArt = artInto(self.bodyHolder, "gate_cannon_body") -- 346
	if bodyArt == nil then -- 346
		drawRect( -- 348
			self.bodyDraw, -- 348
			-40, -- 348
			self.state.mouthY - 22, -- 348
			80, -- 348
			45, -- 348
			stats.color, -- 348
			4279902252 -- 348
		) -- 348
	end -- 348
	local manned = #self.garrisonList > 0 -- 351
	local tint = Color(manned and 4294967295 or 4288655556) -- 352
	if mountArt ~= nil then -- 352
		mountArt.color = tint -- 353
	end -- 353
	if bodyArt ~= nil then -- 353
		bodyArt.color = tint -- 354
	end -- 354
	if mountArt == nil and bodyArt == nil and not manned then -- 354
		drawRect( -- 356
			self.overlayDraw, -- 356
			-42, -- 356
			0, -- 356
			84, -- 356
			gc.topLocal, -- 356
			2568100388 -- 356
		) -- 356
	end -- 356
	local pct = math.max(0, self.state.hp / self.state.maxHp) -- 358
	drawRect( -- 359
		self.bodyDraw, -- 359
		-26, -- 359
		gc.topLocal + 8, -- 359
		52, -- 359
		5, -- 359
		4281153352 -- 359
	) -- 359
	drawRect( -- 360
		self.bodyDraw, -- 360
		-26, -- 360
		gc.topLocal + 8, -- 360
		52 * pct, -- 360
		5, -- 360
		4284724205 -- 360
	) -- 360
	self.titleLabel.text = manned and (((("门顶" .. stats.name) .. " · 炮手 ") .. tostring(#self.garrisonList)) .. "/") .. tostring(self.garrisonCapacity) or ("门顶" .. stats.name) .. " · 无炮手" -- 361
	self.titleLabel.color = Color(manned and 4294900927 or 4288720576) -- 364
	self.titleLabel.y = gc.topLocal + 20 -- 365
	self.titleLabel.visible = self.nearby -- 367
end -- 319
function DefenseTower.prototype.spawnMuzzleSmoke(self, targetX) -- 371
	local smoke = GameConfig.MUZZLE_SMOKE -- 372
	if #smoke.frames == 0 then -- 372
		return -- 373
	end -- 373
	local holder = Node() -- 374
	holder.x = (targetX >= self.state.x and 1 or -1) * smoke.muzzleX -- 375
	holder.y = self.state.mouthY -- 376
	self.node:addChild(holder) -- 377
	local ____self_smokes_1 = self.smokes -- 377
	____self_smokes_1[#____self_smokes_1 + 1] = { -- 378
		holder = holder, -- 379
		sprite = artInto(holder, smoke.frames[1]), -- 380
		frame = 0, -- 381
		elapsed = 0, -- 382
		baseY = self.state.mouthY -- 383
	} -- 383
end -- 371
function DefenseTower.prototype.tickSmoke(self, dt) -- 387
	if #self.smokes == 0 then -- 387
		return -- 388
	end -- 388
	local smoke = GameConfig.MUZZLE_SMOKE -- 389
	local last = #smoke.frames - 1 -- 390
	local kept = {} -- 391
	for ____, s in ipairs(self.smokes) do -- 392
		do -- 392
			s.elapsed = s.elapsed + dt -- 393
			local frame = math.floor(s.elapsed / smoke.stepSeconds) -- 394
			if frame >= #smoke.frames then -- 394
				s.holder:removeFromParent(true) -- 396
				goto __continue56 -- 397
			end -- 397
			if frame ~= s.frame then -- 397
				s.frame = frame -- 400
				s.sprite = artInto(s.holder, smoke.frames[frame + 1]) -- 401
			end -- 401
			local u = last > 0 and frame / last or 1 -- 403
			s.holder.y = s.baseY + smoke.rise * u -- 404
			if s.sprite ~= nil then -- 404
				s.sprite.opacity = 1 - u * 0.75 -- 406
			end -- 406
			kept[#kept + 1] = s -- 408
		end -- 408
		::__continue56:: -- 408
	end -- 408
	self.smokes = kept -- 410
end -- 387
function DefenseTower.prototype.update(self, dt, enemies) -- 413
	self.projDraw:clear() -- 415
	self:tickSmoke(dt) -- 417
	local remaining = {} -- 418
	local landY = GameConfig.GROUND_Y + 28 - self.state.mountY -- 421
	for ____, p in ipairs(self.projectiles) do -- 422
		p.elapsed = p.elapsed + dt -- 423
		local t = math.min(1, p.elapsed / p.duration) -- 424
		p.x = p.startX + (p.targetX - p.startX) * t -- 425
		local arc = math.sin(t * math.pi) * 55 -- 427
		p.y = p.startY * (1 - t) + landY * t + arc -- 428
		local localX = p.x - self.state.x -- 430
		if p.art ~= nil then -- 430
			p.art.x = localX -- 432
			p.art.y = p.y -- 433
		else -- 433
			self.projDraw:drawDot( -- 436
				Vec2(localX, p.y), -- 436
				6, -- 436
				Color(4294356309) -- 436
			) -- 436
		end -- 436
		if t >= 1 then -- 436
			if p.art ~= nil then -- 436
				p.art:removeFromParent() -- 441
			end -- 441
			self:applyImpact(p, enemies) -- 443
		else -- 443
			remaining[#remaining + 1] = p -- 445
		end -- 445
	end -- 445
	self.projectiles = remaining -- 448
	self:pruneGarrison() -- 451
	if not self.state.unlocked or self.state.hp <= 0 then -- 451
		if #self.garrisonList > 0 then -- 451
			self:releaseAll() -- 455
		end -- 455
		return -- 456
	end -- 456
	if self.cooldownTimer > 0 then -- 456
		self.cooldownTimer = math.max(0, self.cooldownTimer - dt) -- 460
		return -- 461
	end -- 461
	if #self.garrisonList == 0 then -- 461
		return -- 465
	end -- 465
	local stats = GameConfig.TOWER_STATS[self.state.type] -- 467
	local volley = {} -- 469
	do -- 469
		local shot = 0 -- 470
		while shot < #self.garrisonList do -- 470
			local target = nil -- 471
			local bestDist = stats.range -- 472
			for ____, e in ipairs(enemies) do -- 473
				do -- 473
					if e.dead or self:alreadyInVolley(volley, e) then -- 473
						goto __continue75 -- 474
					end -- 474
					local d = math.abs(e.x - self.state.x) -- 475
					if d <= bestDist then -- 475
						bestDist = d -- 477
						target = e -- 478
					end -- 478
				end -- 478
				::__continue75:: -- 478
			end -- 478
			if target == nil then -- 478
				break -- 481
			end -- 481
			volley[#volley + 1] = target -- 482
			shot = shot + 1 -- 470
		end -- 470
	end -- 470
	if #volley == 0 then -- 470
		return -- 485
	end -- 485
	self.cooldownTimer = stats.cooldown -- 487
	for ____, v in ipairs(self.garrisonList) do -- 488
		v:markTowerShot() -- 488
	end -- 488
	for ____, e in ipairs(volley) do -- 489
		self:shoot(e, 1) -- 489
	end -- 489
end -- 413
function DefenseTower.prototype.alreadyInVolley(self, volley, e) -- 492
	for ____, picked in ipairs(volley) do -- 493
		if picked == e then -- 493
			return true -- 494
		end -- 494
	end -- 494
	return false -- 496
end -- 492
function DefenseTower.prototype.forceFire(self, enemies, preferX) -- 504
	if not self.state.unlocked or self.state.hp <= 0 then -- 504
		return false -- 505
	end -- 505
	if #self.garrisonList == 0 then -- 505
		return false -- 507
	end -- 507
	local stats = GameConfig.TOWER_STATS[self.state.type] -- 508
	local target = nil -- 509
	local best = stats.range + 1 -- 510
	for ____, e in ipairs(enemies) do -- 511
		do -- 511
			if e.dead then -- 511
				goto __continue92 -- 512
			end -- 512
			if math.abs(e.x - self.state.x) > stats.range then -- 512
				goto __continue92 -- 513
			end -- 513
			local d = math.abs(e.x - preferX) -- 514
			if d <= best then -- 514
				best = d -- 516
				target = e -- 517
			end -- 517
		end -- 517
		::__continue92:: -- 517
	end -- 517
	if target == nil then -- 517
		return false -- 520
	end -- 520
	self.cooldownTimer = stats.cooldown * 0.5 -- 522
	for ____, v in ipairs(self.garrisonList) do -- 523
		v:markTowerShot() -- 523
	end -- 523
	self:shoot(target, GameConfig.QILIN.DAMAGE_SCALE) -- 524
	return true -- 525
end -- 504
function DefenseTower.prototype.shoot(self, target, scale) -- 529
	local stats = GameConfig.TOWER_STATS[self.state.type] -- 530
	local mouth = self.state.mouthY -- 531
	soundSfx("cannon_fire") -- 532
	self:spawnMuzzleSmoke(target.x) -- 534
	local dmg = math.floor(stats.damage * (1 + 0.25 * (self.state.level - 1)) * (1 + GameState.instance.moraleBonus) * scale + 0.5) -- 536
	local speed = GEO.cannonFlightSpeed -- 542
	local dist = math.max( -- 543
		40, -- 543
		math.abs(target.x - self.state.x) -- 543
	) -- 543
	local projArt = artSprite("proj_cannonball") -- 544
	if projArt ~= nil then -- 544
		projArt.x = 0 -- 546
		projArt.y = mouth -- 547
		self.node:addChild(projArt) -- 548
	end -- 548
	local ____self_projectiles_2 = self.projectiles -- 548
	____self_projectiles_2[#____self_projectiles_2 + 1] = { -- 550
		x = self.state.x, -- 551
		y = mouth, -- 552
		startX = self.state.x, -- 553
		startY = mouth, -- 554
		targetX = target.x, -- 555
		speed = speed, -- 556
		elapsed = 0, -- 557
		duration = dist / speed, -- 558
		damage = dmg, -- 559
		splashRadius = GameConfig.TOWER_STATS.CANNON.splashRadius, -- 560
		art = projArt -- 561
	} -- 561
end -- 529
function DefenseTower.prototype.applyImpact(self, p, enemies) -- 565
	soundSfx("cannon_hit") -- 567
	playFx( -- 568
		self.node.parent, -- 569
		"fx_cannon_hit", -- 570
		p.targetX, -- 571
		GameConfig.GROUND_Y + 38, -- 572
		0.3, -- 573
		0.35, -- 574
		0 -- 575
	) -- 575
	if p.splashRadius > 0 then -- 575
		for ____, e in ipairs(enemies) do -- 578
			if not e.dead and math.abs(e.x - p.targetX) <= p.splashRadius then -- 578
				e:takeDamage(p.damage, 18) -- 580
			end -- 580
		end -- 580
		return -- 583
	end -- 583
	local hit = nil -- 586
	local bestDist = 45 -- 587
	for ____, e in ipairs(enemies) do -- 588
		do -- 588
			if e.dead then -- 588
				goto __continue107 -- 589
			end -- 589
			local d = math.abs(e.x - p.targetX) -- 590
			if d < bestDist then -- 590
				bestDist = d -- 592
				hit = e -- 593
			end -- 593
		end -- 593
		::__continue107:: -- 593
	end -- 593
	if hit then -- 593
		hit:takeDamage(p.damage, 6) -- 597
	end -- 597
end -- 565
__TS__SetDescriptor( -- 565
	DefenseTower.prototype, -- 565
	"garrisonCapacity", -- 565
	{get = function(self) -- 565
		return GameConfig.TOWER_STATS[self.state.type].garrisonSlots -- 134
	end}, -- 134
	true -- 134
) -- 134
__TS__SetDescriptor( -- 134
	DefenseTower.prototype, -- 134
	"garrisonCount", -- 134
	{get = function(self) -- 134
		return #self.garrisonList -- 139
	end}, -- 139
	true -- 139
) -- 139
return ____exports -- 139
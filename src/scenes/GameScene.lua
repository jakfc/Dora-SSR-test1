-- [ts]: GameScene.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__ArraySetLength = ____lualib.__TS__ArraySetLength -- 1
local __TS__ArrayFilter = ____lualib.__TS__ArrayFilter -- 1
local __TS__ObjectKeys = ____lualib.__TS__ObjectKeys -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ArrayIndexOf = ____lualib.__TS__ArrayIndexOf -- 1
local __TS__ArraySplice = ____lualib.__TS__ArraySplice -- 1
local __TS__StringReplace = ____lualib.__TS__StringReplace -- 1
local __TS__Number = ____lualib.__TS__Number -- 1
local __TS__NumberToFixed = ____lualib.__TS__NumberToFixed -- 1
local __TS__ArrayFind = ____lualib.__TS__ArrayFind -- 1
local __TS__ArrayMap = ____lualib.__TS__ArrayMap -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Color = ____Dora.Color -- 1
local DrawNode = ____Dora.DrawNode -- 1
local Keyboard = ____Dora.Keyboard -- 1
local Label = ____Dora.Label -- 1
local Node = ____Dora.Node -- 1
local Size = ____Dora.Size -- 1
local Vec2 = ____Dora.Vec2 -- 1
local ____SceneManager = require("src.scenes.SceneManager") -- 2
local SceneManager = ____SceneManager.SceneManager -- 2
local ____GameConfig = require("src.config.GameConfig") -- 3
local GameConfig = ____GameConfig.GameConfig -- 3
local rogueCardById = ____GameConfig.rogueCardById -- 3
local ____Screen = require("src.config.Screen") -- 4
local Screen = ____Screen.Screen -- 4
local ____Assets = require("src.config.Assets") -- 5
local artAt = ____Assets.artAt -- 5
local artCover = ____Assets.artCover -- 5
local artCoverSize = ____Assets.artCoverSize -- 5
local artInto = ____Assets.artInto -- 5
local artReady = ____Assets.artReady -- 5
local artSize = ____Assets.artSize -- 5
local artStretch = ____Assets.artStretch -- 5
local ____GameState = require("src.config.GameState") -- 6
local GameState = ____GameState.GameState -- 6
local ____DefenseTower = require("src.entities.DefenseTower") -- 7
local DefenseTower = ____DefenseTower.DefenseTower -- 7
local ____Enemy = require("src.entities.Enemy") -- 8
local Enemy = ____Enemy.Enemy -- 8
local ____Player = require("src.entities.Player") -- 9
local Player = ____Player.Player -- 9
local ____Trap = require("src.entities.Trap") -- 10
local Trap = ____Trap.Trap -- 10
local clearTraps = ____Trap.clearTraps -- 10
local ____Villager = require("src.entities.Villager") -- 11
local clearWallPosts = ____Villager.clearWallPosts -- 11
local Villager = ____Villager.Villager -- 11
local ____HudLayer = require("src.ui.HudLayer") -- 12
local HudLayer = ____HudLayer.HudLayer -- 12
local ____Fx = require("src.ui.Fx") -- 13
local playFx = ____Fx.playFx -- 13
local pulseNode = ____Fx.pulseNode -- 13
local tickFx = ____Fx.tickFx -- 13
local ____Sound = require("src.audio.Sound") -- 14
local soundBgm = ____Sound.soundBgm -- 14
local soundSfx = ____Sound.soundSfx -- 14
--- 工具掉落物对应的美术 id（缺素材时回退到方块）
local TOOL_ART = { -- 71
	FARMER = "tool_hoe", -- 72
	SALT_WORKER = "tool_shovel", -- 73
	BUILDER = "tool_hammer", -- 74
	MILITIA = "tool_spear", -- 75
	KUNG_FU = "tool_manual", -- 76
	ARCHER = "tool_bow" -- 77
} -- 77
--- 场上还活着的倭寇大将（给 HUD 显示血条用）。
local function findBoss(list) -- 81
	for ____, e in ipairs(list) do -- 82
		if not e.dead and e.type == "BOSS" then -- 82
			return e -- 83
		end -- 83
	end -- 83
	return nil -- 85
end -- 81
--- 已结算过击杀之功的贼兵台账 —— 防双重计数的唯一凭据。
-- 主循环每帧都会扫到同一具尸体（倒地动画那 0.7s 里它一直在 enemies 里），
-- 没有这张台账就是「一具尸体给四十次经验」。
local settledKills = {} -- 108
local function settledBefore(enemy) -- 110
	do -- 110
		local i = 0 -- 111
		while i < #settledKills do -- 111
			if settledKills[i + 1] == enemy then -- 111
				return true -- 112
			end -- 112
			i = i + 1 -- 111
		end -- 111
	end -- 111
	return false -- 114
end -- 110
--- 清击杀台账：新场景开场、以及场上一个贼兵都不剩时调用（免得跨局认旧账）
function ____exports.clearKillLedger() -- 118
	__TS__ArraySetLength(settledKills, 0) -- 118
end -- 118
--- 台账里记着几具已入账的尸体（只给探针看，游戏逻辑不读）
function ____exports.killLedgerSize() -- 123
	return #settledKills -- 124
end -- 123
--- 击杀经验口径：敌手 maxHp × PLAYER_XP.xpPerHp，不写死三个数。
-- ⚠ 取整方向必须与 GameConfig.PLAYER_XP 注释里的「现行」对齐：斥候 90→11、精锐 210→25、
--   统领 780→94 —— 那是**四舍五入**（90 × 0.12 = 10.8 → 11）；用 floor 会得 10/25/93，
--   与契约的书面数字差一格。tools/_probe_rogue.lua 的 A0 段有漂移哨兵盯着这三个数。
function ____exports.killXpOf(maxHp) -- 133
	return math.floor(maxHp * GameConfig.PLAYER_XP.xpPerHp + 0.5) -- 134
end -- 133
--- 一名贼兵死亡的确证结算 —— 全项目唯一给经验的地方。
-- 
-- 三条口径都写在 GameConfig.PLAYER_XP 的注释里，这里只是执行，不另立一套：
--   1) 逃走的（escaped）不是战功，一律 0 经验；
--   2) 谁杀的不管 —— Enemy 不追踪伤害来源，主角拳脚 / 族丁 / 炮台 / 弓手同样入账，
--      硬做「最后一击归属」会牵动所有战斗结算，而守城本该算集体功劳；
--   3) 同一具尸体只认一次（台账兜住主循环每帧重扫）。
-- healOnKill / silverOnKill 这两个旋钮也只在这里结算，Player.ts 不做。
-- 
-- 只做「数值账」：特效、飘字与三选一弹面归调用方（主循环）。这样探针不必开场景就能
-- 正面裁决 A 段（单点结算），而不是拿节点树间接推断。
function ____exports.settleEnemyDeath(enemy, player) -- 150
	local empty = {xp = 0, levels = 0, heal = 0, silver = 0} -- 151
	if enemy.escaped or not enemy.dead then -- 151
		return empty -- 152
	end -- 152
	if settledBefore(enemy) then -- 152
		return empty -- 153
	end -- 153
	settledKills[#settledKills + 1] = enemy -- 154
	local gs = GameState.instance -- 156
	local atCap = gs.playerLevel >= GameConfig.PLAYER_XP.maxLevel -- 159
	local xp = ____exports.killXpOf(enemy.maxHp) -- 160
	local levels = gs:addXp(xp) -- 161
	local heal = gs:rogueAdd("healOnKill") -- 163
	if heal > 0 then -- 163
		player:heal(heal) -- 164
	end -- 164
	local silver = gs:rogueAdd("silverOnKill") -- 165
	if silver > 0 then -- 165
		gs:addSilver(silver) -- 166
	end -- 166
	return {xp = atCap and 0 or xp, levels = levels, heal = heal, silver = silver} -- 168
end -- 150
--- 运行时探针出口（tools/_probe_rogue.lua 用）。
-- 
-- 为什么要有这一层：GameScene 的 waitingRogueModal / hud / player / enemies 全是闭包局部量，
-- 模块外面读不到；而「弹窗有没有真的闸住模拟」「保险有没有真的把面关掉」是致命级验收，
-- 不能靠肉眼，也不能只拿 dayTimer 的变化间接推断。
-- ⚠ 只做镜像与受控引用：游戏逻辑一律读闭包局部量，别让这个对象变成第二份真相。
____exports.RogueProbe = { -- 179
	live = false, -- 181
	rogueGate = false, -- 183
	victoryGate = false, -- 184
	hud = nil, -- 185
	player = nil, -- 186
	enemies = nil, -- 187
	openRogue = nil, -- 189
	closeRogue = nil -- 190
} -- 190
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 193
	local verts = { -- 202
		Vec2(x, y), -- 202
		Vec2(x + w, y), -- 202
		Vec2(x + w, y + h), -- 202
		Vec2(x, y + h) -- 202
	} -- 202
	if borderColor ~= nil then -- 202
		draw:drawPolygon( -- 204
			verts, -- 204
			Color(fillColor), -- 204
			1.5, -- 204
			Color(borderColor) -- 204
		) -- 204
	else -- 204
		draw:drawPolygon( -- 206
			verts, -- 206
			Color(fillColor) -- 206
		) -- 206
	end -- 206
end -- 193
--- 核心横版战场场景
function ____exports.GameScene() -- 213
	local cameraX, houseInRange, houseUpgradeCost, paintPierWreck, hud -- 213
	local scene = Node() -- 214
	local gs = GameState.instance -- 215
	local skyDraw = DrawNode() -- 218
	scene:addChild(skyDraw) -- 219
	local skyArts = { -- 223
		{ -- 224
			id = "sky_day", -- 224
			sprite = artCover("sky_day", Screen.width, Screen.height) -- 224
		}, -- 224
		{ -- 225
			id = "sky_dusk", -- 225
			sprite = artCover("sky_dusk", Screen.width, Screen.height) -- 225
		}, -- 225
		{ -- 226
			id = "sky_night", -- 226
			sprite = artCover("sky_night", Screen.width, Screen.height) -- 226
		} -- 226
	} -- 226
	for ____, item in ipairs(skyArts) do -- 228
		do -- 228
			if item.sprite == nil then -- 228
				goto __continue22 -- 229
			end -- 229
			item.sprite.visible = false -- 230
			scene:addChild(item.sprite) -- 231
		end -- 231
		::__continue22:: -- 231
	end -- 231
	local farLayer = Node() -- 235
	local midLayer = Node() -- 236
	local worldLayer = Node() -- 237
	scene:addChild(farLayer) -- 238
	scene:addChild(midLayer) -- 239
	scene:addChild(worldLayer) -- 240
	local LM = GameConfig.MAP_LANDMARKS -- 246
	local westSeaEnd = LM.WEST_COAST.x -- 247
	local eastSeaStart = LM.EAST_COAST.x -- 248
	local cityMinX = LM.INNER_GATE.x + 60 -- 249
	local cityMaxX = LM.EAST_GATE.x - 60 -- 250
	local farDraw = DrawNode() -- 253
	drawRect( -- 254
		farDraw, -- 254
		0, -- 254
		GameConfig.GROUND_Y, -- 254
		GameConfig.MAP_WIDTH, -- 254
		120, -- 254
		858601288 -- 254
	) -- 254
	for ____, jx in ipairs({430, 1060, 6800, 7280}) do -- 255
		farDraw:drawPolygon( -- 256
			{ -- 257
				Vec2(jx - 26, GameConfig.GROUND_Y + 150), -- 258
				Vec2(jx + 26, GameConfig.GROUND_Y + 150), -- 259
				Vec2(jx + 14, GameConfig.GROUND_Y + 176), -- 260
				Vec2(jx - 14, GameConfig.GROUND_Y + 176) -- 261
			}, -- 261
			Color(2569813584) -- 263
		) -- 263
		farDraw:drawPolygon( -- 265
			{ -- 266
				Vec2(jx, GameConfig.GROUND_Y + 150), -- 267
				Vec2(jx, GameConfig.GROUND_Y + 212), -- 268
				Vec2(jx + 22, GameConfig.GROUND_Y + 150) -- 269
			}, -- 269
			Color(2569813584) -- 271
		) -- 271
	end -- 271
	farLayer:addChild(farDraw) -- 274
	if artAt(farLayer, "horizon", 0, GameConfig.GROUND_Y) ~= nil then -- 274
		farDraw:clear() -- 278
		do -- 278
			local i = 1 -- 279
			while i * 1280 < GameConfig.MAP_WIDTH + 1280 do -- 279
				local flip = i % 2 == 1 -- 280
				local tile = artAt(farLayer, "horizon", i * 1280 + (flip and 1280 or 0), GameConfig.GROUND_Y) -- 281
				if tile ~= nil and flip then -- 281
					tile.scaleX = -1 -- 282
				end -- 282
				i = i + 1 -- 279
			end -- 279
		end -- 279
	end -- 279
	local peakSize = artSize("daluo_mountain") -- 297
	if peakSize ~= nil then -- 297
		local peakCenterX = (LM.INNER_GATE.x + LM.EAST_GATE.x) / 2 -- 299
		local peakNode = artAt(farLayer, "daluo_mountain", peakCenterX - peakSize.width / 2, GameConfig.GROUND_Y) -- 300
		if peakNode ~= nil then -- 300
			peakNode.tag = "bg_daluo_peak" -- 302
		end -- 302
	end -- 302
	local midDraw = DrawNode() -- 306
	do -- 306
		local x = cityMinX -- 307
		while x < cityMaxX do -- 307
			drawRect( -- 308
				midDraw, -- 308
				x, -- 308
				GameConfig.GROUND_Y, -- 308
				110, -- 308
				75, -- 308
				2285587033 -- 308
			) -- 308
			drawRect( -- 309
				midDraw, -- 309
				x - 8, -- 309
				GameConfig.GROUND_Y + 75, -- 309
				126, -- 309
				22, -- 309
				2284664648 -- 309
			) -- 309
			x = x + 240 -- 307
		end -- 307
	end -- 307
	midLayer:addChild(midDraw) -- 311
	if artAt(midLayer, "mid_houses", 0, GameConfig.GROUND_Y) ~= nil then -- 311
		do -- 311
			local i = 1 -- 315
			while i * 1280 < GameConfig.MAP_WIDTH do -- 315
				artAt(midLayer, "mid_houses", i * 1280, GameConfig.GROUND_Y) -- 316
				i = i + 1 -- 315
			end -- 315
		end -- 315
		midDraw:clear() -- 318
	end -- 318
	local SHORE_H = GameConfig.WATER.SHORE_BAND -- 327
	local WATER_TOP = GameConfig.GROUND_Y -- 328
	local WATER_LINE = WATER_TOP - SHORE_H -- 329
	local WATER_BOTTOM = -240 -- 330
	local WATER_H = WATER_LINE - WATER_BOTTOM -- 331
	local WATER_SPAN = WATER_LINE - math.max(0, WATER_BOTTOM) -- 332
	local SHORE_Y = WATER_LINE -- 333
	local groundDraw = DrawNode() -- 334
	drawRect( -- 337
		groundDraw, -- 337
		0, -- 337
		SHORE_Y, -- 337
		GameConfig.MAP_WIDTH, -- 337
		SHORE_H, -- 337
		4282069030 -- 337
	) -- 337
	drawRect( -- 340
		groundDraw, -- 340
		0, -- 340
		SHORE_Y, -- 340
		westSeaEnd, -- 340
		SHORE_H, -- 340
		4280176249 -- 340
	) -- 340
	drawRect( -- 341
		groundDraw, -- 341
		eastSeaStart, -- 341
		SHORE_Y, -- 341
		GameConfig.MAP_WIDTH - eastSeaStart, -- 341
		SHORE_H, -- 341
		4280176249 -- 341
	) -- 341
	drawRect( -- 342
		groundDraw, -- 342
		westSeaEnd, -- 342
		GameConfig.GROUND_Y - 14, -- 342
		cityMinX - westSeaEnd, -- 342
		14, -- 342
		4290223992 -- 342
	) -- 342
	drawRect( -- 343
		groundDraw, -- 343
		cityMaxX, -- 343
		GameConfig.GROUND_Y - 14, -- 343
		eastSeaStart - cityMaxX, -- 343
		14, -- 343
		4290223992 -- 343
	) -- 343
	drawRect( -- 344
		groundDraw, -- 344
		cityMinX, -- 344
		GameConfig.GROUND_Y - 14, -- 344
		cityMaxX - cityMinX, -- 344
		14, -- 344
		4285628566 -- 344
	) -- 344
	worldLayer:addChild(groundDraw) -- 345
	local playerMarkDraw = DrawNode() -- 350
	worldLayer:addChild(playerMarkDraw) -- 351
	local groundArtNode = Node() -- 355
	worldLayer:addChild(groundArtNode) -- 356
	local GROUND_TILE = 640 -- 357
	local GROUND_TILE_ART_H = 160 -- 358
	local function groundRand(n) -- 360
		local v = math.sin(n * 127.1 + 311.7) * 43758.5453 -- 361
		return v - math.floor(v) -- 362
	end -- 360
	if artReady("ground_beach") then -- 360
		local tileIndex = 0 -- 365
		do -- 365
			local x = 0 -- 368
			while x < GameConfig.MAP_WIDTH do -- 368
				local mid = x + GROUND_TILE / 2 -- 369
				local inCity = mid >= cityMinX and mid <= cityMaxX -- 370
				local want = inCity and "ground_city" or "ground_beach" -- 371
				local variants = inCity and ({"ground_city_b"}) or ({"ground_beach_b", "ground_beach_c"}) -- 372
				local pick = variants[math.floor(groundRand(tileIndex * 3.7) * #variants) + 1] -- 373
				local id = pick ~= nil and artReady(pick) and pick or (artReady(want) and want or "ground_beach") -- 374
				artAt(groundArtNode, id, x, GameConfig.GROUND_Y - GROUND_TILE_ART_H) -- 379
				tileIndex = tileIndex + 1 -- 380
				x = x + GROUND_TILE -- 368
			end -- 368
		end -- 368
		groundDraw:clear() -- 382
		local seaDraw = DrawNode() -- 384
		drawRect( -- 385
			seaDraw, -- 385
			0, -- 385
			SHORE_Y, -- 385
			westSeaEnd, -- 385
			SHORE_H, -- 385
			4280176249 -- 385
		) -- 385
		drawRect( -- 386
			seaDraw, -- 386
			eastSeaStart, -- 386
			SHORE_Y, -- 386
			GameConfig.MAP_WIDTH - eastSeaStart, -- 386
			SHORE_H, -- 386
			4280176249 -- 386
		) -- 386
		worldLayer:addChild(seaDraw) -- 387
		local decalIds = __TS__ArrayFilter( -- 391
			{ -- 391
				"ground_decal_01", -- 392
				"ground_decal_02", -- 393
				"ground_decal_03", -- 394
				"ground_decal_04", -- 395
				"ground_decal_05", -- 396
				"ground_decal_06" -- 397
			}, -- 397
			function(____, id) return artReady(id) end -- 398
		) -- 398
		if #decalIds > 0 then -- 398
			local decalNode = Node() -- 400
			worldLayer:addChild(decalNode) -- 401
			do -- 401
				local i = 0 -- 402
				while i < math.floor(GameConfig.MAP_WIDTH / 110) do -- 402
					do -- 402
						local dx = 40 + groundRand(i * 1.7) * (GameConfig.MAP_WIDTH - 80) -- 403
						if dx < westSeaEnd or dx > eastSeaStart then -- 403
							goto __continue45 -- 404
						end -- 404
						local dy = GameConfig.GROUND_Y - 3 - groundRand(i * 2.9) * 18 -- 407
						local pick = decalIds[math.floor(groundRand(i * 3.3) * #decalIds) + 1] -- 408
						local ____temp_0 -- 409
						if pick ~= nil then -- 409
							____temp_0 = artAt(decalNode, pick, dx, dy) -- 409
						else -- 409
							____temp_0 = nil -- 409
						end -- 409
						local node = ____temp_0 -- 409
						if node == nil then -- 409
							goto __continue45 -- 410
						end -- 410
						local flip = groundRand(i * 4.1) < 0.5 and -1 or 1 -- 412
						node.scaleX = flip * (0.7 + groundRand(i * 6.7) * 0.7) -- 413
						node.opacity = 0.45 + groundRand(i * 8.3) * 0.55 -- 414
					end -- 414
					::__continue45:: -- 414
					i = i + 1 -- 402
				end -- 402
			end -- 402
		end -- 402
	end -- 402
	local waterDraw = DrawNode() -- 421
	worldLayer:addChild(waterDraw) -- 422
	local rippleDraw = DrawNode() -- 423
	worldLayer:addChild(rippleDraw) -- 424
	local glintDraw = DrawNode() -- 426
	worldLayer:addChild(glintDraw) -- 427
	local mirrorNodes = {} -- 429
	local waterClock = 0 -- 430
	--- 水位渐变：贴地平线处亮（远水反天光），越靠画面底部越深
	local function paintWater(left, width) -- 433
		waterDraw:clear() -- 434
		local deep = GameConfig.WATER.COLOR_DEEP -- 435
		local top = GameConfig.WATER.COLOR_TOP -- 436
		local steps = 12 -- 437
		do -- 437
			local i = 0 -- 438
			while i < steps do -- 438
				local t = i / (steps - 1) -- 440
				local swell = 1 + math.sin(waterClock * 0.9 - t * 3.4) * GameConfig.WATER.SWELL -- 442
				local r = math.floor((((top & 4294967295) >> 16 & 255) * (1 - t) + ((deep & 4294967295) >> 16 & 255) * t) * swell + 0.5) -- 443
				local g = math.floor((((top & 4294967295) >> 8 & 255) * (1 - t) + ((deep & 4294967295) >> 8 & 255) * t) * swell + 0.5) -- 444
				local b = math.floor(((top & 255) * (1 - t) + (deep & 255) * t) * swell + 0.5) -- 445
				local col = 4278190080 | math.min(255, r) << 16 | math.min(255, g) << 8 | math.min(255, b) -- 446
				local hStep = WATER_H / steps + 1 -- 451
				drawRect( -- 453
					waterDraw, -- 453
					left, -- 453
					WATER_LINE - WATER_H * (i + 1) / steps, -- 453
					width, -- 453
					hStep, -- 453
					col -- 453
				) -- 453
				i = i + 1 -- 438
			end -- 438
		end -- 438
	end -- 433
	--- 波纹：几道横贯水面的亮线，跟着镜头只画可视区，缓慢漂移
	local function tickWater(dt) -- 458
		waterClock = waterClock + dt -- 459
		local left = cameraX - Screen.width / 2 - 60 -- 460
		local width = Screen.width + 120 -- 461
		paintWater(left, width) -- 462
		rippleDraw:clear() -- 463
		local n = GameConfig.WATER.RIPPLE_COUNT -- 464
		do -- 464
			local i = 0 -- 465
			while i < n do -- 465
				local seed = groundRand(i * 3.3 + 1.1) -- 466
				local y = WATER_LINE - 5 - seed * (WATER_SPAN - 14) -- 467
				local len = width * (0.14 + groundRand(i * 7.7) * 0.42) -- 468
				local speed = 5 + groundRand(i * 2.1) * 8 -- 469
				local drift = (waterClock * speed + seed * 1000) % (width + 320) - 160 -- 470
				local alpha = 40 + math.floor(groundRand(i * 5.5) * 52) -- 471
				drawRect( -- 472
					rippleDraw, -- 472
					left + drift, -- 472
					y, -- 472
					len, -- 472
					2, -- 472
					alpha << 24 | 14675967 -- 472
				) -- 472
				drawRect( -- 474
					rippleDraw, -- 474
					left + drift + 6, -- 474
					y + 2, -- 474
					len * 0.7, -- 474
					1, -- 474
					(alpha & 4294967295) >> 1 << 24 | 10469608 -- 474
				) -- 474
				i = i + 1 -- 465
			end -- 465
		end -- 465
		local shoreA = 48 + math.floor((math.sin(waterClock * 1.2) * 0.5 + 0.5) * 38) -- 477
		drawRect( -- 478
			rippleDraw, -- 478
			left, -- 478
			WATER_LINE - 2, -- 478
			width, -- 478
			2, -- 478
			shoreA << 24 | 16777215 -- 478
		) -- 478
		drawRect( -- 479
			rippleDraw, -- 479
			left, -- 479
			WATER_LINE - 4, -- 479
			width, -- 479
			1, -- 479
			math.floor(shoreA * 0.6) << 24 | 13625599 -- 479
		) -- 479
		glintDraw:clear() -- 481
		local gn = GameConfig.WATER.GLINT_COUNT -- 482
		do -- 482
			local i = 0 -- 483
			while i < gn do -- 483
				do -- 483
					local ph = groundRand(i * 13.7) -- 484
					local cycle = 1.6 + ph * 2.8 -- 485
					local t = ((waterClock / cycle + ph) % 1 + 1) % 1 -- 486
					if t > 0.36 then -- 486
						goto __continue55 -- 487
					end -- 487
					local fade = math.sin(t / 0.36 * math.pi) -- 488
					local gx = left + 40 + groundRand(i * 2.3) * (width - 80) + math.sin(waterClock * 0.6 + i) * 9 -- 489
					local gy = WATER_LINE - 8 - groundRand(i * 4.9) * (WATER_SPAN - 18) -- 491
					local gw = 4 + math.floor(groundRand(i * 6.1) * 9) -- 492
					local ga = math.floor(48 + fade * 130) -- 493
					drawRect( -- 494
						glintDraw, -- 494
						gx, -- 494
						gy, -- 494
						gw, -- 494
						3, -- 494
						ga << 24 | 15923455 -- 494
					) -- 494
				end -- 494
				::__continue55:: -- 494
				i = i + 1 -- 483
			end -- 483
		end -- 483
		do -- 483
			local i = 0 -- 497
			while i < #mirrorNodes do -- 497
				do -- 497
					local m = mirrorNodes[i + 1] -- 498
					if m == nil then -- 498
						goto __continue58 -- 499
					end -- 499
					m.scaleX = 1 + math.sin(waterClock * 0.7 + i * 1.7) * 0.03 -- 500
				end -- 500
				::__continue58:: -- 500
				i = i + 1 -- 497
			end -- 497
		end -- 497
	end -- 458
	--- 倒影挂点：挂在源挂点底下，绕水面线上下翻一格。
	-- 因为是子节点，源挂点一动倒影自动跟着跑，不需要每帧同步坐标。
	local function reflectOf(parent) -- 508
		local found = parent:getChildByTag("refl") -- 509
		if found ~= nil then -- 509
			return found -- 510
		end -- 510
		local n = Node() -- 511
		n.tag = "refl" -- 512
		mirrorNodes[#mirrorNodes + 1] = n -- 513
		n.y = -SHORE_H -- 516
		n.scaleY = -GameConfig.WATER.REFLECT_SQUASH -- 517
		n.opacity = GameConfig.WATER.REFLECT_OPACITY -- 518
		parent:addChild(n) -- 519
		return n -- 520
	end -- 508
	local cityWallNode = Node() -- 524
	worldLayer:addChild(cityWallNode) -- 525
	artAt(cityWallNode, "lm_wall_end_w", cityMinX, GameConfig.GROUND_Y) -- 526
	artAt(cityWallNode, "lm_wall_end_e", cityMaxX, GameConfig.GROUND_Y) -- 527
	local wallStart = cityMinX + 140 -- 528
	local wallEnd = cityMaxX - 140 -- 529
	local wallSegW = 640 -- 530
	do -- 530
		local wx = wallStart -- 531
		while wx < wallEnd do -- 531
			local clampedX = wx + wallSegW > wallEnd and math.max(wallStart, wallEnd - wallSegW) or wx -- 532
			artAt(cityWallNode, "lm_wall_segment", clampedX, GameConfig.GROUND_Y) -- 533
			if wx + wallSegW >= wallEnd then -- 533
				break -- 534
			end -- 534
			wx = wx + wallSegW -- 531
		end -- 531
	end -- 531
	artAt(cityWallNode, "lm_barbican_wall", LM.EAST_GATE.x, GameConfig.GROUND_Y) -- 537
	local landmarkDraw = DrawNode() -- 541
	worldLayer:addChild(landmarkDraw) -- 542
	local landmarkIds = __TS__ObjectKeys(GameConfig.MAP_LANDMARKS) -- 543
	--- 地标 → 当前等级/状态对应的模型 id
	local function landmarkArtId(id) -- 546
		if id == "ANCESTRAL_HALL" then -- 546
			local lv = gs.ancestralHallLevel -- 548
			return lv <= 1 and "lm_ANCESTRAL_HALL" or "lm_ANCESTRAL_HALL_lv" .. tostring(lv) -- 549
		end -- 549
		if id == "INNER_GATE" then -- 549
			if gs.innerGateHp <= 0 then -- 549
				return "lm_INNER_GATE_broken" -- 552
			end -- 552
			local lv = gs.innerGateLevel -- 553
			return lv <= 1 and "lm_INNER_GATE" or "lm_INNER_GATE_lv" .. tostring(lv) -- 554
		end -- 554
		if id == "EAST_GATE" then -- 554
			if gs.eastGateHp <= 0 then -- 554
				return "lm_EAST_GATE_broken" -- 557
			end -- 557
			local lv = gs.eastGateLevel -- 560
			return lv <= 1 and "lm_EAST_GATE" or "lm_EAST_GATE_lv" .. tostring(lv) -- 561
		end -- 561
		if id == "EAST_OUTER_GATE" then -- 561
			if gs.outerGateHp <= 0 then -- 561
				return "lm_EAST_OUTER_GATE_broken" -- 564
			end -- 564
			local lv = gs.outerGateLevel -- 566
			return lv <= 1 and "lm_EAST_OUTER_GATE" or "lm_EAST_OUTER_GATE_lv" .. tostring(lv) -- 567
		end -- 567
		if id == "WEST_PIER" or id == "EAST_PIER" then -- 567
			local side = id == "WEST_PIER" and "W" or "E" -- 570
			if not gs:pierAlive(side) then -- 570
				return ("lm_pier_" .. side) .. "_broken" -- 571
			end -- 571
			local hp = gs:pierHpOf(side) -- 573
			if hp * 2 <= gs.pierMaxHp then -- 573
				return ("lm_pier_" .. side) .. "_damaged" -- 574
			end -- 574
			return "lm_pier_" .. side -- 575
		end -- 575
		if id == "WEST_COAST" or id == "EAST_COAST" then -- 575
			return "lm_coast" -- 577
		end -- 577
		local lmCfg = GameConfig.MAP_LANDMARKS[id] -- 578
		if lmCfg.reclaimable == "PADDY" then -- 578
			return "lm_paddy_lv" .. tostring(gs:landLevelOf(id)) -- 579
		end -- 579
		if lmCfg.reclaimable == "SALT" then -- 579
			return "lm_saltflat_lv" .. tostring(gs:landLevelOf(id)) -- 580
		end -- 580
		return "lm_" .. id -- 581
	end -- 546
	local landmarkArtNodes = {} -- 584
	local landmarkArtRow = {} -- 585
	for ____, id in ipairs(landmarkIds) do -- 586
		local lm = GameConfig.MAP_LANDMARKS[id] -- 587
		if id ~= "EAST_GATE" and id ~= "INNER_GATE" and id ~= "ANCESTRAL_HALL" then -- 587
			local holder = Node() -- 590
			holder.x = lm.x -- 591
			holder.y = GameConfig.GROUND_Y -- 592
			worldLayer:addChild(holder) -- 593
			landmarkArtNodes[id] = holder -- 594
			landmarkArtRow[#landmarkArtRow + 1] = id -- 595
		end -- 595
		local lbl = Label("sarasa-mono-sc-regular", 15) -- 597
		lbl.text = ((lm.name .. "\n(") .. lm.subtitle) .. ")" -- 598
		lbl.x = lm.x -- 599
		lbl.y = GameConfig.GROUND_Y + lm.height + 26 -- 600
		lbl.color = Color(4294900927) -- 601
		worldLayer:addChild(lbl) -- 602
	end -- 602
	--- 按当前等级/状态重刷静态地标模型（缺图时回退色块）
	local function refreshLandmarkArt() -- 606
		landmarkDraw:clear() -- 607
		for ____, id in ipairs(landmarkArtRow) do -- 608
			do -- 608
				local holder = landmarkArtNodes[id] -- 609
				if holder == nil then -- 609
					goto __continue83 -- 610
				end -- 610
				local lm = GameConfig.MAP_LANDMARKS[id] -- 611
				if artInto( -- 611
					holder, -- 612
					landmarkArtId(id), -- 612
					reflectOf(holder) -- 612
				) == nil then -- 612
					drawRect( -- 613
						landmarkDraw, -- 614
						lm.x - lm.width / 2, -- 615
						GameConfig.GROUND_Y, -- 616
						lm.width, -- 617
						lm.height, -- 618
						lm.color, -- 619
						4279902252 -- 620
					) -- 620
				end -- 620
			end -- 620
			::__continue83:: -- 620
		end -- 620
	end -- 606
	refreshLandmarkArt() -- 625
	local houseDraw = DrawNode() -- 629
	worldLayer:addChild(houseDraw) -- 630
	local houseArtNodes = {} -- 631
	do -- 631
		local i = 0 -- 632
		while i < #gs.houses do -- 632
			local n = Node() -- 633
			worldLayer:addChild(n) -- 634
			houseArtNodes[#houseArtNodes + 1] = n -- 635
			i = i + 1 -- 632
		end -- 632
	end -- 632
	--- 按等级重画民居；有美术就换贴图，缺美术时用色块（空地只画地基）
	local houseLabels = {} -- 639
	local function refreshHouses() -- 640
		houseDraw:clear() -- 641
		do -- 641
			local i = 0 -- 642
			while i < #gs.houses do -- 642
				do -- 642
					local h = gs.houses[i + 1] -- 643
					local node = houseArtNodes[i + 1] -- 644
					if node == nil then -- 644
						goto __continue91 -- 645
					end -- 645
					node.x = h.x -- 646
					node.y = GameConfig.GROUND_Y -- 647
					local artId = h.level <= 0 and "lm_house_plot" or "lm_house_lv" .. tostring(h.level) -- 648
					if artInto( -- 648
						node, -- 649
						artId, -- 649
						reflectOf(node) -- 649
					) ~= nil then -- 649
						goto __continue91 -- 649
					end -- 649
					if h.level <= 0 then -- 649
						drawRect( -- 652
							houseDraw, -- 652
							h.x - 40, -- 652
							GameConfig.GROUND_Y - 3, -- 652
							80, -- 652
							6, -- 652
							4282075737, -- 652
							4293060848 -- 652
						) -- 652
						goto __continue91 -- 653
					end -- 653
					local w = 64 + h.level * 16 -- 655
					local hh = 42 + h.level * 12 -- 656
					local wall = 4291548640 -- 657
					local roof = h.level >= 3 and 4286264350 or (h.level >= 2 and 4288430625 or 4283061608) -- 658
					drawRect( -- 659
						houseDraw, -- 659
						h.x - w / 2, -- 659
						GameConfig.GROUND_Y, -- 659
						w, -- 659
						hh, -- 659
						wall, -- 659
						4281153352 -- 659
					) -- 659
					drawRect( -- 660
						houseDraw, -- 660
						h.x - w / 2 - 7, -- 660
						GameConfig.GROUND_Y + hh, -- 660
						w + 14, -- 660
						13, -- 660
						roof, -- 660
						4279902252 -- 660
					) -- 660
					drawRect( -- 661
						houseDraw, -- 661
						h.x - 10, -- 661
						GameConfig.GROUND_Y, -- 661
						20, -- 661
						hh * 0.5, -- 661
						4285809168 -- 661
					) -- 661
					local lbl = houseLabels[i + 1] -- 663
					if lbl ~= nil then -- 663
						lbl.text = h.level <= 0 and "民居遗址\n(投银起造)" or ((("民居 Lv." .. tostring(h.level)) .. "\n(可住 ") .. tostring(h.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL)) .. " 人)" -- 665
					end -- 665
				end -- 665
				::__continue91:: -- 665
				i = i + 1 -- 642
			end -- 642
		end -- 642
	end -- 640
	do -- 640
		local i = 0 -- 674
		while i < #gs.houses do -- 674
			local h = gs.houses[i + 1] -- 675
			local lbl = Label("sarasa-mono-sc-regular", 13) -- 676
			lbl.text = h.level <= 0 and "民居遗址\n(投银起造)" or ((("民居 Lv." .. tostring(h.level)) .. "\n(可住 ") .. tostring(h.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL)) .. " 人)" -- 677
			lbl.x = h.x -- 683
			lbl.y = GameConfig.GROUND_Y + 100 -- 684
			lbl.color = Color(4294900927) -- 685
			worldLayer:addChild(lbl) -- 686
			houseLabels[#houseLabels + 1] = lbl -- 687
			i = i + 1 -- 674
		end -- 674
	end -- 674
	refreshHouses() -- 689
	local gatesDraw = DrawNode() -- 692
	worldLayer:addChild(gatesDraw) -- 693
	local gateArtNode = Node() -- 696
	local innerGateArtNode = Node() -- 697
	local shrineArtNode = Node() -- 698
	local PORTCULLIS_TRAVEL = 74 -- 705
	--- smoothstep 缓动曲线：起落有重量感，插值位置与落位公式共用
	local function liftEase(t) -- 708
		return t * t * (3 - 2 * t) -- 708
	end -- 708
	local function makeGateLift(x) -- 710
		local node = Node() -- 711
		node.x = x -- 712
		node.y = GameConfig.GROUND_Y -- 715
		return { -- 716
			node = node, -- 716
			draw = DrawNode(), -- 716
			x = x, -- 716
			target = 0, -- 716
			lift = 0, -- 716
			prev = 0, -- 716
			built = false -- 716
		} -- 716
	end -- 710
	local innerLift = makeGateLift(GameConfig.MAP_LANDMARKS.EAST_GATE.x) -- 719
	local outerLift = makeGateLift(GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x) -- 720
	local waterLift = makeGateLift(GameConfig.MAP_LANDMARKS.INNER_GATE.x) -- 724
	--- 一道门的铁闸缓动。提到顶 / 落到底各响一次尘烟，落地那下更实。
	local function tickLift(g, rawDt) -- 729
		local dt = math.min(rawDt, 0.05) -- 730
		local speed = 1.7 -- 731
		local before = g.lift -- 732
		if g.lift < g.target then -- 732
			g.lift = math.min(g.target, g.lift + speed * dt) -- 733
		elseif g.lift > g.target then -- 733
			g.lift = math.max(g.target, g.lift - speed * dt) -- 734
		end -- 734
		if g.lift == before then -- 734
			return -- 735
		end -- 735
		g.node.x = g.x -- 736
		g.node.y = GameConfig.GROUND_Y + liftEase(g.lift) * PORTCULLIS_TRAVEL -- 737
		if g.lift == 0 and g.prev > 0 then -- 737
			playFx( -- 739
				worldLayer, -- 739
				"fx_arrow_hit", -- 739
				g.x, -- 739
				GameConfig.GROUND_Y + 10, -- 739
				0.34, -- 739
				0.6, -- 739
				14 -- 739
			) -- 739
		elseif g.lift == 1 and g.prev < 1 then -- 739
			playFx( -- 741
				worldLayer, -- 741
				"fx_arrow_hit", -- 741
				g.x, -- 741
				GameConfig.GROUND_Y + PORTCULLIS_TRAVEL + 10, -- 741
				0.26, -- 741
				0.4, -- 741
				12 -- 741
			) -- 741
		end -- 741
		g.prev = g.lift -- 743
	end -- 729
	--- 给一道门装闸门：位置交给每帧的滑轨插值，这里只管素材与开关目标。
	-- 破损时直接把栅身摘掉 —— 门都毁了还挂一副完好的铁闸，比不换图更割裂。
	local function equipPortcullis(g, alive, open) -- 750
		g.node.x = g.x -- 751
		g.target = alive and open and 1 or 0 -- 752
		g.draw:clear() -- 753
		if not alive then -- 753
			g.lift = 1 -- 755
			g.prev = 1 -- 756
			g.node.visible = false -- 757
			return -- 758
		end -- 758
		g.node.y = GameConfig.GROUND_Y + liftEase(g.lift) * PORTCULLIS_TRAVEL -- 760
		g.node.visible = true -- 761
		if artInto(g.node, "gate_portcullis") == nil and not g.built then -- 761
			do -- 761
				local i = -2 -- 764
				while i <= 2 do -- 764
					drawRect( -- 765
						g.draw, -- 765
						i * 12 - 3, -- 765
						0, -- 765
						6, -- 765
						PORTCULLIS_TRAVEL, -- 765
						4281153352, -- 765
						4285628566 -- 765
					) -- 765
					i = i + 1 -- 764
				end -- 764
			end -- 764
			drawRect( -- 767
				g.draw, -- 767
				-34, -- 767
				PORTCULLIS_TRAVEL - 4, -- 767
				68, -- 767
				8, -- 767
				4283061608, -- 767
				4279902252 -- 767
			) -- 767
			g.node:addChild(g.draw) -- 768
			g.built = true -- 769
		end -- 769
	end -- 750
	local function tickGate(rawDt) -- 773
		tickLift(innerLift, rawDt) -- 774
		tickLift(outerLift, rawDt) -- 775
		tickLift(waterLift, rawDt) -- 776
	end -- 773
	worldLayer:addChild(innerGateArtNode) -- 778
	worldLayer:addChild(gateArtNode) -- 779
	worldLayer:addChild(innerLift.node) -- 780
	worldLayer:addChild(outerLift.node) -- 781
	worldLayer:addChild(waterLift.node) -- 782
	worldLayer:addChild(shrineArtNode) -- 783
	local torchDraw = DrawNode() -- 786
	worldLayer:addChild(torchDraw) -- 787
	local torchArtNode = Node() -- 790
	local pierDebrisNode = Node() -- 792
	worldLayer:addChild(pierDebrisNode) -- 793
	worldLayer:addChild(torchArtNode) -- 794
	worldLayer.anchor = Vec2(0, 0) -- 801
	worldLayer.size = Size(GameConfig.MAP_WIDTH, Screen.height) -- 802
	worldLayer.touchEnabled = true -- 803
	local tools = {} -- 806
	local scavenges = {} -- 807
	local villagers = {} -- 808
	clearWallPosts() -- 811
	____exports.clearKillLedger() -- 813
	local enemies = {} -- 814
	local towers = {} -- 815
	local floatingTexts = {} -- 816
	local nextToolId = 1 -- 817
	local fogLayer = Node() -- 822
	fogLayer.anchor = Vec2(0, 0) -- 823
	worldLayer:addChild(fogLayer) -- 824
	local fogDraw = DrawNode() -- 825
	fogLayer:addChild(fogDraw) -- 826
	local FOG_TOP = GameConfig.GROUND_Y + 420 -- 827
	local fogArtNodes = {} -- 828
	for ____, z in ipairs(GameConfig.FOG_ZONES) do -- 829
		local fNode = Node() -- 830
		fNode.anchor = Vec2(0, 0) -- 831
		fogLayer:addChild(fNode) -- 832
		fogArtNodes[z.id] = fNode -- 833
		do -- 833
			local fx = z.x -- 834
			while fx < z.x + z.width do -- 834
				local tileW = math.min(400, z.x + z.width - fx) -- 835
				local sp = artStretch("fog_cloud", tileW, FOG_TOP) -- 836
				if sp ~= nil then -- 836
					sp.x = fx -- 838
					sp.y = 0 -- 839
					sp.opacity = 0.72 -- 840
					fNode:addChild(sp) -- 841
				end -- 841
				fx = fx + 400 -- 834
			end -- 834
		end -- 834
	end -- 834
	local fogLabels = {} -- 845
	for ____, z in ipairs(GameConfig.FOG_ZONES) do -- 846
		local lbl = Label("sarasa-mono-sc-regular", 22) -- 847
		lbl.text = z.name .. "\n未 探 明" -- 848
		lbl.x = z.x + z.width / 2 -- 849
		lbl.y = GameConfig.GROUND_Y + 150 -- 850
		lbl.color = Color(4285628566) -- 851
		fogLayer:addChild(lbl) -- 852
		fogLabels[z.id] = lbl -- 853
	end -- 853
	local function refreshFogVisuals() -- 855
		fogDraw:clear() -- 856
		for ____, z in ipairs(GameConfig.FOG_ZONES) do -- 857
			do -- 857
				local explored = gs:isExplored(z.id) -- 858
				local fn = fogArtNodes[z.id] -- 859
				if fn ~= nil then -- 859
					fn.visible = not explored -- 860
				end -- 860
				local lbl = fogLabels[z.id] -- 861
				if lbl ~= nil then -- 861
					lbl.visible = not explored -- 862
				end -- 862
				if explored then -- 862
					goto __continue120 -- 863
				end -- 863
				drawRect( -- 864
					fogDraw, -- 864
					z.x, -- 864
					0, -- 864
					z.width, -- 864
					FOG_TOP, -- 864
					3708490272 -- 864
				) -- 864
			end -- 864
			::__continue120:: -- 864
		end -- 864
	end -- 855
	for ____, z in ipairs(GameConfig.FOG_ZONES) do -- 868
		if z.x <= GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x then -- 868
			gs:revealZone(z.id) -- 869
		end -- 869
	end -- 869
	refreshFogVisuals() -- 871
	--- 主角行至未探明地界边线即揭开迷雾（其余族丁走进去不算，雾里也看得见他们）
	local function revealFogAround(xs) -- 874
		local changed = false -- 875
		local reach = GameConfig.FOG_REVEAL_RADIUS -- 876
		for ____, z in ipairs(GameConfig.FOG_ZONES) do -- 877
			do -- 877
				if gs:isExplored(z.id) then -- 877
					goto __continue129 -- 878
				end -- 878
				for ____, x in ipairs(xs) do -- 879
					if x >= z.x - reach and x <= z.x + z.width + reach then -- 879
						gs:revealZone(z.id) -- 881
						hud:showToast("探明新地界：" .. z.name, 2.2) -- 882
						changed = true -- 883
						break -- 884
					end -- 884
				end -- 884
			end -- 884
			::__continue129:: -- 884
		end -- 884
		if changed then -- 884
			refreshFogVisuals() -- 888
		end -- 888
	end -- 874
	for ____, ts in ipairs(gs.towers) do -- 891
		local tower = __TS__New(DefenseTower, ts) -- 892
		towers[#towers + 1] = tower -- 893
		worldLayer:addChild(tower.node) -- 894
	end -- 894
	local traps = {} -- 904
	clearTraps() -- 905
	for ____, slot in ipairs(GameConfig.TRAP.SLOTS) do -- 906
		local trap = __TS__New(Trap, slot) -- 907
		traps[#traps + 1] = trap -- 908
		worldLayer:addChild(trap.node) -- 909
	end -- 909
	local player = __TS__New(Player) -- 912
	worldLayer:addChild(player.node) -- 913
	worldLayer:onTapEnded(function(touch) -- 915
		local topGuard = Screen:uiToWorld(70) -- 917
		local bottomGuard = Screen:uiToWorld(80) -- 918
		if touch.location.y >= bottomGuard and touch.location.y <= Screen.height - topGuard then -- 918
			player.moveTargetX = math.max( -- 920
				40, -- 920
				math.min(GameConfig.MAP_WIDTH - 40, touch.location.x) -- 920
			) -- 920
		end -- 920
	end) -- 915
	local nightMaskDraw = DrawNode() -- 925
	scene:addChild(nightMaskDraw) -- 926
	local nightMaskArt = artStretch("night_mask", Screen.width, Screen.height) -- 929
	if nightMaskArt ~= nil then -- 929
		nightMaskArt.visible = false -- 931
		scene:addChild(nightMaskArt) -- 932
	end -- 932
	local function spawnVillager(x, role) -- 936
		if role == nil then -- 936
			role = "IDLE" -- 936
		end -- 936
		local v = __TS__New(Villager, x, role) -- 937
		villagers[#villagers + 1] = v -- 938
		worldLayer:addChild(v.node) -- 939
		playFx( -- 940
			worldLayer, -- 940
			"fx_recruit", -- 940
			x, -- 940
			GameConfig.GROUND_Y + 60, -- 940
			0.5, -- 940
			0.3, -- 940
			16 -- 940
		) -- 940
	end -- 936
	spawnVillager(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x - 120, "IDLE") -- 951
	spawnVillager(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x - 60, "IDLE") -- 952
	local function addFloatingText(text, x, y, color) -- 954
		if color == nil then -- 954
			color = 4294369374 -- 954
		end -- 954
		local lbl = Label("sarasa-mono-sc-regular", 15) -- 955
		lbl.text = text -- 956
		lbl.x = x -- 957
		lbl.y = y -- 958
		lbl.color = Color(color) -- 959
		worldLayer:addChild(lbl) -- 960
		floatingTexts[#floatingTexts + 1] = {label = lbl, timer = 1.2} -- 961
	end -- 954
	local function spawnTool(x, role) -- 964
		local cfg = GameConfig.ROLES[role] -- 965
		local tNode = Node() -- 966
		tNode.x = x -- 967
		tNode.y = GameConfig.GROUND_Y -- 968
		local artId = TOOL_ART[role] -- 970
		if artId == nil or artAt(tNode, artId, 0, 0) == nil then -- 970
			local d = DrawNode() -- 972
			drawRect( -- 973
				d, -- 973
				-10, -- 973
				4, -- 973
				20, -- 973
				18, -- 973
				cfg.color, -- 973
				4294967295 -- 973
			) -- 973
			tNode:addChild(d) -- 974
		end -- 974
		local l = Label("sarasa-mono-sc-regular", 12) -- 977
		l.text = cfg.toolName -- 978
		l.y = 32 -- 979
		l.color = Color(4294967295) -- 980
		tNode:addChild(l) -- 981
		worldLayer:addChild(tNode) -- 983
		local ____nextToolId_1 = nextToolId -- 983
		nextToolId = ____nextToolId_1 + 1 -- 984
		tools[#tools + 1] = { -- 984
			id = ____nextToolId_1, -- 984
			x = x, -- 984
			role = role, -- 984
			claimed = false, -- 984
			node = tNode -- 984
		} -- 984
		gs.toolsCrafted = gs.toolsCrafted + 1 -- 985
		playFx( -- 986
			worldLayer, -- 986
			"fx_recruit", -- 986
			x, -- 986
			GameConfig.GROUND_Y + 60, -- 986
			0.45, -- 986
			0.25, -- 986
			14 -- 986
		) -- 986
	end -- 964
	local function spawnScavenge(x, kind) -- 989
		local sNode = Node() -- 990
		sNode.x = x -- 991
		sNode.y = GameConfig.GROUND_Y -- 992
		local scavengeArtId = kind == "SALT" and "salvage_salt_bag" or "salvage_driftwood" -- 994
		if artAt(sNode, scavengeArtId, 0, 0) == nil then -- 994
			local d = DrawNode() -- 996
			drawRect( -- 997
				d, -- 997
				-12, -- 997
				2, -- 997
				24, -- 997
				20, -- 997
				kind == "SALT" and 4293060848 or 4288439876, -- 997
				4279902252 -- 997
			) -- 997
			sNode:addChild(d) -- 998
		end -- 998
		local l = Label("sarasa-mono-sc-regular", 12) -- 1001
		l.text = kind == "SALT" and "无主盐包" or "漂流木料" -- 1002
		l.y = 32 -- 1003
		l.color = Color(4294900927) -- 1004
		sNode:addChild(l) -- 1005
		worldLayer:addChild(sNode) -- 1007
		scavenges[#scavenges + 1] = {x = x, kind = kind, collected = false, node = sNode} -- 1008
	end -- 989
	local function spawnDailyScavenges() -- 1011
		for ____, s in ipairs(scavenges) do -- 1013
			if not s.collected then -- 1013
				s.node:removeFromParent() -- 1014
			end -- 1014
		end -- 1014
		__TS__ArraySetLength(scavenges, 0) -- 1014
		local count = GameConfig.SCAVENGE_COUNT_PER_DAY -- 1019
		local spanMin = GameConfig.OUTER_ZONE_MIN_X + 150 -- 1020
		local spanMax = GameConfig.OUTER_ZONE_MAX_X - 150 -- 1021
		do -- 1021
			local i = 0 -- 1022
			while i < count do -- 1022
				local base = spanMin + (spanMax - spanMin) * i / math.max(1, count - 1) -- 1023
				local x = base + (gs.day * 29 + i * 41) % 60 -- 1024
				spawnScavenge(x, i % 2 == 0 and "SALT" or "WOOD") -- 1025
				i = i + 1 -- 1022
			end -- 1022
		end -- 1022
	end -- 1011
	spawnDailyScavenges() -- 1028
	local spawnQueue = {} -- 1030
	local nightElapsed = 0 -- 1031
	local foodConsumeTimer = 0 -- 1032
	local waitingVictoryModal = false -- 1033
	local waitingRogueModal = false -- 1037
	--- 弹窗闸的统一收口：凡是「玩家能推动世界」的入口都先问这一句
	local function modalBlocking() -- 1040
		return waitingVictoryModal or waitingRogueModal -- 1040
	end -- 1040
	--- 把两道闸的真值镜像到 RogueProbe（只给探针看，游戏逻辑不读它）
	local function syncRogueProbeGate() -- 1043
		____exports.RogueProbe.rogueGate = waitingRogueModal -- 1044
		____exports.RogueProbe.victoryGate = waitingVictoryModal -- 1045
	end -- 1043
	local curfewWarnedDay = 0 -- 1048
	local DEBUG_PROBE = false -- 1050
	local DEBUG_SEED = false -- 1052
	local probeTimer = 1 -- 1053
	local probeSeeded = false -- 1054
	cameraX = GameConfig.CAMERA_MIN_X -- 1055
	local function refreshEnvironmentVisuals() -- 1057
		skyDraw:clear() -- 1058
		nightMaskDraw:clear() -- 1059
		torchDraw:clear() -- 1060
		gatesDraw:clear() -- 1061
		torchArtNode:removeAllChildren() -- 1063
		pierDebrisNode:removeAllChildren() -- 1065
		if not gs:pierAlive("W") then -- 1065
			paintPierWreck("W") -- 1066
		end -- 1066
		if not gs:pierAlive("E") then -- 1066
			paintPierWreck("E") -- 1067
		end -- 1067
		local isDusk = gs.phase == "DAY" and gs.dayTimer <= GameConfig.DUSK_WARNING_TIME -- 1072
		local skyColor = gs.phase == "NIGHT" and 4279244841 or (isDusk and 4286209086 or 4283068325) -- 1073
		drawRect( -- 1075
			skyDraw, -- 1075
			0, -- 1075
			0, -- 1075
			Screen.width, -- 1075
			Screen.height, -- 1075
			skyColor -- 1075
		) -- 1075
		for ____, item in ipairs(skyArts) do -- 1078
			do -- 1078
				if item.sprite == nil then -- 1078
					goto __continue160 -- 1079
				end -- 1079
				local cover = artCoverSize(item.id, Screen.width, Screen.height) -- 1080
				item.sprite.size = cover -- 1081
				item.sprite.x = (Screen.width - cover.width) / 2 -- 1082
				local ____item_sprite_4 = item.sprite -- 1083
				local ____temp_3 -- 1084
				if item.id == "sky_night" then -- 1084
					____temp_3 = gs.phase == "NIGHT" -- 1085
				else -- 1085
					local ____temp_2 -- 1086
					if item.id == "sky_dusk" then -- 1086
						____temp_2 = isDusk -- 1086
					else -- 1086
						____temp_2 = gs.phase == "DAY" and not isDusk -- 1086
					end -- 1086
					____temp_3 = ____temp_2 -- 1086
				end -- 1086
				____item_sprite_4.visible = ____temp_3 -- 1083
			end -- 1083
			::__continue160:: -- 1083
		end -- 1083
		if nightMaskArt ~= nil then -- 1083
			nightMaskArt.visible = gs.phase == "NIGHT" -- 1089
		end -- 1089
		if gs.phase == "NIGHT" then -- 1089
			drawRect( -- 1093
				nightMaskDraw, -- 1093
				0, -- 1093
				0, -- 1093
				Screen.width, -- 1093
				Screen.height, -- 1093
				1141576742 -- 1093
			) -- 1093
			local torchXs = { -- 1095
				GameConfig.MAP_LANDMARKS.WEST_SALT_FLAT.x, -- 1096
				GameConfig.MAP_LANDMARKS.WEST_PADDY.x, -- 1097
				GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, -- 1098
				GameConfig.MAP_LANDMARKS.SALT_OFFICE.x, -- 1099
				GameConfig.MAP_LANDMARKS.INNER_GATE.x, -- 1100
				GameConfig.MAP_LANDMARKS.MAIN_WALL.x, -- 1101
				GameConfig.MAP_LANDMARKS.EAST_GATE.x, -- 1102
				GameConfig.MAP_LANDMARKS.EAST_PADDY.x, -- 1103
				GameConfig.MAP_LANDMARKS.EAST_SALT_FLAT.x -- 1104
			} -- 1104
			for ____, tx in ipairs(torchXs) do -- 1106
				if artAt(torchArtNode, "fx_torch_glow", tx, GameConfig.GROUND_Y + 95) == nil then -- 1106
					torchDraw:drawDot( -- 1108
						Vec2(tx, GameConfig.GROUND_Y + 95), -- 1108
						14, -- 1108
						Color(2297867605) -- 1108
					) -- 1108
					torchDraw:drawDot( -- 1109
						Vec2(tx, GameConfig.GROUND_Y + 95), -- 1109
						6, -- 1109
						Color(4294900927) -- 1109
					) -- 1109
				end -- 1109
			end -- 1109
		end -- 1109
		local hallLm = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL -- 1115
		shrineArtNode.x = hallLm.x -- 1116
		shrineArtNode.y = GameConfig.GROUND_Y -- 1117
		local hallArtId = landmarkArtId("ANCESTRAL_HALL") -- 1118
		if artInto( -- 1118
			shrineArtNode, -- 1119
			hallArtId, -- 1119
			reflectOf(shrineArtNode) -- 1119
		) == nil then -- 1119
			drawRect( -- 1120
				gatesDraw, -- 1121
				hallLm.x - hallLm.width / 2, -- 1122
				GameConfig.GROUND_Y, -- 1123
				hallLm.width, -- 1124
				hallLm.height, -- 1125
				hallLm.color, -- 1126
				4293060848 -- 1127
			) -- 1127
		end -- 1127
		local innerLm = GameConfig.MAP_LANDMARKS.INNER_GATE -- 1132
		innerGateArtNode.x = innerLm.x -- 1133
		innerGateArtNode.y = GameConfig.GROUND_Y -- 1134
		if gs.innerGateHp > 0 then -- 1134
			if artInto( -- 1134
				innerGateArtNode, -- 1136
				landmarkArtId("INNER_GATE"), -- 1136
				reflectOf(innerGateArtNode) -- 1136
			) == nil then -- 1136
				drawRect( -- 1137
					gatesDraw, -- 1138
					innerLm.x - innerLm.width / 2, -- 1139
					GameConfig.GROUND_Y, -- 1140
					innerLm.width, -- 1141
					innerLm.height, -- 1142
					innerLm.color, -- 1143
					4293060848 -- 1144
				) -- 1144
			end -- 1144
		elseif artInto( -- 1144
			innerGateArtNode, -- 1147
			"lm_INNER_GATE_broken", -- 1147
			reflectOf(innerGateArtNode) -- 1147
		) == nil then -- 1147
			drawRect( -- 1148
				gatesDraw, -- 1149
				innerLm.x - innerLm.width / 2, -- 1150
				GameConfig.GROUND_Y, -- 1151
				innerLm.width, -- 1152
				32, -- 1153
				4281153352 -- 1154
			) -- 1154
		end -- 1154
		local eastLm = GameConfig.MAP_LANDMARKS.EAST_GATE -- 1159
		gateArtNode.x = eastLm.x -- 1160
		gateArtNode.y = GameConfig.GROUND_Y -- 1161
		if gs.eastGateHp <= 0 then -- 1161
			if artInto( -- 1161
				gateArtNode, -- 1163
				"lm_EAST_GATE_broken", -- 1163
				reflectOf(gateArtNode) -- 1163
			) == nil then -- 1163
				drawRect( -- 1164
					gatesDraw, -- 1165
					eastLm.x - eastLm.width / 2, -- 1166
					GameConfig.GROUND_Y, -- 1167
					eastLm.width, -- 1168
					36, -- 1169
					4281153352 -- 1170
				) -- 1170
			end -- 1170
		elseif artInto( -- 1170
			gateArtNode, -- 1173
			landmarkArtId("EAST_GATE"), -- 1173
			reflectOf(gateArtNode) -- 1173
		) == nil then -- 1173
			drawRect( -- 1174
				gatesDraw, -- 1175
				eastLm.x - eastLm.width / 2, -- 1176
				GameConfig.GROUND_Y, -- 1177
				eastLm.width, -- 1178
				eastLm.height, -- 1179
				eastLm.color, -- 1180
				4294356309 -- 1181
			) -- 1181
		end -- 1181
		equipPortcullis(innerLift, gs.eastGateHp > 0, gs.eastGateOpen) -- 1186
		equipPortcullis(outerLift, gs.outerGateHp > 0, gs.outerGateOpen) -- 1187
		equipPortcullis(waterLift, gs.innerGateHp > 0, gs.innerGateOpen) -- 1188
	end -- 1057
	local projectLayer = Node() -- 1192
	projectLayer.anchor = Vec2(0, 0) -- 1193
	projectLayer.size = Size(GameConfig.MAP_WIDTH, Screen.height) -- 1194
	worldLayer:addChild(projectLayer) -- 1195
	local projectViews = {} -- 1196
	--- 画一帧脚手架：两根立杆 + 一层层往上码的横担 + 隔层换向的斜撑 + 顶部作业台，
	-- 脚边还有一堆随工期见底的木料。h 就是「现在搭到多高」，由工期百分比决定。
	local function drawScaffold(d, h, materials) -- 1202
		local cfg = GameConfig.SCAFFOLD -- 1203
		local halfW = cfg.halfWidth -- 1204
		d:clear() -- 1205
		if h <= 1 then -- 1205
			return -- 1206
		end -- 1206
		drawRect( -- 1208
			d, -- 1208
			-halfW, -- 1208
			0, -- 1208
			cfg.poleWidth, -- 1208
			h, -- 1208
			cfg.woodColor, -- 1208
			cfg.edgeColor -- 1208
		) -- 1208
		drawRect( -- 1209
			d, -- 1209
			halfW - cfg.poleWidth, -- 1209
			0, -- 1209
			cfg.poleWidth, -- 1209
			h, -- 1209
			cfg.woodColor, -- 1209
			cfg.edgeColor -- 1209
		) -- 1209
		local lifts = math.floor(h / cfg.liftHeight) -- 1211
		do -- 1211
			local i = 1 -- 1212
			while i <= lifts do -- 1212
				local y = i * cfg.liftHeight -- 1213
				drawRect( -- 1214
					d, -- 1214
					-halfW - 4, -- 1214
					y, -- 1214
					halfW * 2 + 8, -- 1214
					3, -- 1214
					cfg.woodColor, -- 1214
					cfg.edgeColor -- 1214
				) -- 1214
				local y0 = y - cfg.liftHeight -- 1215
				if i % 2 == 1 then -- 1215
					d:drawSegment( -- 1217
						Vec2(-halfW + 2, y0 + 2), -- 1217
						Vec2(halfW - 2, y - 2), -- 1217
						1.2, -- 1217
						Color(cfg.braceColor) -- 1217
					) -- 1217
				else -- 1217
					d:drawSegment( -- 1219
						Vec2(halfW - 2, y0 + 2), -- 1219
						Vec2(-halfW + 2, y - 2), -- 1219
						1.2, -- 1219
						Color(cfg.braceColor) -- 1219
					) -- 1219
				end -- 1219
				i = i + 1 -- 1212
			end -- 1212
		end -- 1212
		drawRect( -- 1223
			d, -- 1223
			-halfW - 6, -- 1223
			h, -- 1223
			halfW * 2 + 12, -- 1223
			5, -- 1223
			cfg.deckColor, -- 1223
			cfg.edgeColor -- 1223
		) -- 1223
		if materials > 0.02 then -- 1223
			drawRect( -- 1226
				d, -- 1226
				-halfW - 30, -- 1226
				0, -- 1226
				20, -- 1226
				12 * materials, -- 1226
				cfg.braceColor, -- 1226
				cfg.edgeColor -- 1226
			) -- 1226
		end -- 1226
	end -- 1202
	--- 工地可视化：脚手架随工期长高 + 进度条 + 抡锤动画 + 竣工拆架
	local function syncProjectViews(dt) -- 1231
		local cfg = GameConfig.SCAFFOLD -- 1232
		do -- 1232
			local i = #projectViews - 1 -- 1235
			while i >= 0 do -- 1235
				do -- 1235
					local view = projectViews[i + 1] -- 1236
					if view.teardown < 0 and __TS__ArrayIndexOf(gs.projects, view.p) < 0 then -- 1236
						view.teardown = 0 -- 1238
						view.bar.visible = false -- 1239
						view.label.visible = false -- 1240
						if view.hammer ~= nil then -- 1240
							view.hammer.visible = false -- 1241
						end -- 1241
						playFx( -- 1242
							worldLayer, -- 1242
							"fx_dust", -- 1242
							view.p.x, -- 1242
							GameConfig.GROUND_Y + view.maxHeight, -- 1242
							0.4, -- 1242
							0.5, -- 1242
							10 -- 1242
						) -- 1242
					end -- 1242
					if view.teardown < 0 then -- 1242
						goto __continue184 -- 1244
					end -- 1244
					view.teardown = view.teardown + dt -- 1245
					local k = math.max(0, 1 - view.teardown / cfg.teardownSeconds) -- 1246
					local h = view.maxHeight * k -- 1247
					drawScaffold(view.scaffold, h, 0) -- 1248
					view.scaffoldBox.size = Size(cfg.halfWidth * 2, h) -- 1249
					if math.random() < dt * 6 then -- 1249
						playFx( -- 1252
							worldLayer, -- 1253
							"fx_dust", -- 1254
							view.p.x + (math.random() * 44 - 22), -- 1255
							GameConfig.GROUND_Y + h, -- 1256
							0.3, -- 1257
							0.4, -- 1258
							6 -- 1259
						) -- 1259
					end -- 1259
					if view.teardown >= cfg.teardownSeconds then -- 1259
						view.node:removeFromParent() -- 1263
						__TS__ArraySplice(projectViews, i, 1) -- 1264
					end -- 1264
				end -- 1264
				::__continue184:: -- 1264
				i = i - 1 -- 1235
			end -- 1235
		end -- 1235
		for ____, p in ipairs(gs.projects) do -- 1268
			local view = nil -- 1269
			for ____, v in ipairs(projectViews) do -- 1270
				if v.p == p then -- 1270
					view = v -- 1271
				end -- 1271
			end -- 1271
			if view == nil then -- 1271
				local node = Node() -- 1274
				node.x = p.x -- 1275
				node.y = GameConfig.GROUND_Y + p.targetLevel * 2 -- 1276
				local scaffoldBox = Node() -- 1278
				scaffoldBox.anchor = Vec2(0, 0) -- 1279
				scaffoldBox.tag = "scaffold" -- 1280
				local scaffold = DrawNode() -- 1281
				scaffoldBox:addChild(scaffold) -- 1282
				node:addChild(scaffoldBox) -- 1283
				local bar = DrawNode() -- 1284
				node:addChild(bar) -- 1285
				local label = Label("sarasa-mono-sc-regular", 12) -- 1286
				label.y = 28 -- 1287
				label.color = Color(4288341684) -- 1288
				node:addChild(label) -- 1289
				local hammer = artAt(node, "icon_tool_hammer", 56, 8) -- 1290
				if hammer ~= nil then -- 1290
					hammer.anchor = Vec2(0.5, 0.5) -- 1292
					hammer.size = Size(30, 30) -- 1293
				end -- 1293
				worldLayer:addChild(node) -- 1295
				view = { -- 1296
					p = p, -- 1297
					node = node, -- 1298
					bar = bar, -- 1299
					label = label, -- 1300
					hammer = hammer, -- 1301
					scaffold = scaffold, -- 1302
					scaffoldBox = scaffoldBox, -- 1303
					teardown = -1, -- 1304
					maxHeight = cfg.maxHeight[p.kind] -- 1305
				} -- 1305
				projectViews[#projectViews + 1] = view -- 1307
			end -- 1307
			local pct = math.max( -- 1310
				0, -- 1310
				math.min( -- 1310
					1, -- 1310
					1 - p.remain / math.max(0.001, p.total) -- 1310
				) -- 1310
			) -- 1310
			local h = 6 + (view.maxHeight - 6) * pct -- 1312
			drawScaffold(view.scaffold, h, 1 - pct) -- 1313
			view.scaffoldBox.size = Size(cfg.halfWidth * 2, h) -- 1314
			view.bar:clear() -- 1316
			drawRect( -- 1317
				view.bar, -- 1317
				-46, -- 1317
				-10, -- 1317
				92, -- 1317
				10, -- 1317
				3424264236, -- 1317
				4283061608 -- 1317
			) -- 1317
			drawRect( -- 1318
				view.bar, -- 1318
				-45, -- 1318
				-9, -- 1318
				90 * pct, -- 1318
				8, -- 1318
				4282956664 -- 1318
			) -- 1318
			local stalled = p.workers == 0 and gs.builderCount == 0 -- 1319
			view.label.text = (((p.label .. " ") .. tostring(math.floor(pct * 100))) .. "%") .. (p.workers > 0 and " · 匠" .. tostring(p.workers) or (stalled and " · 无匠停工" or " · 无匠")) -- 1320
			if view.hammer ~= nil then -- 1320
				view.hammer.y = h + 12 -- 1326
				if p.workers > 0 then -- 1326
					local swing = math.abs(math.sin(p.hammerTimer * (6 + p.workers * 2))) -- 1328
					view.hammer.angle = 40 - swing * 80 -- 1329
				end -- 1329
			end -- 1329
			if p.workers > 0 and math.random() < dt * 3 then -- 1329
				playFx( -- 1333
					worldLayer, -- 1333
					"fx_arrow_hit", -- 1333
					p.x + 30, -- 1333
					GameConfig.GROUND_Y + h, -- 1333
					0.26, -- 1333
					0.35, -- 1333
					8 -- 1333
				) -- 1333
				soundSfx("build_hammer") -- 1334
			end -- 1334
		end -- 1334
	end -- 1231
	--- 工程竣工结算（等级 / 耐久 / 贴图 / 特效）
	local function completeProject(p) -- 1340
		soundSfx("upgrade") -- 1341
		if p.kind == "HALL_UPGRADE" then -- 1341
			local oldHpBonus = gs.moraleHpBonus -- 1343
			gs.ancestralHallLevel = gs.ancestralHallLevel + 1 -- 1344
			gs.ancestralHallMaxHp = gs.ancestralHallMaxHp + GameConfig.ANCESTRAL_HALL_HP_PER_LEVEL -- 1345
			gs.ancestralHallHp = math.min(gs.ancestralHallMaxHp, gs.ancestralHallHp + GameConfig.ANCESTRAL_HALL_HP_PER_LEVEL) -- 1346
			local hpGain = gs.moraleHpBonus - oldHpBonus -- 1351
			if hpGain > 0 then -- 1351
				for ____, v in ipairs(villagers) do -- 1353
					do -- 1353
						if v.dead then -- 1353
							goto __continue203 -- 1354
						end -- 1354
						local gain = math.floor(GameConfig.ROLES[v.role].maxHp * hpGain + 0.5) -- 1355
						v.maxHp = v.maxHp + gain -- 1356
						v.hp = math.min(v.maxHp, v.hp + gain) -- 1357
					end -- 1357
					::__continue203:: -- 1357
				end -- 1357
				for ____, t in ipairs(gs.towers) do -- 1360
					do -- 1360
						if not t.unlocked then -- 1360
							goto __continue206 -- 1361
						end -- 1361
						local gain = math.floor(GameConfig.TOWER_STATS[t.type].baseHp * hpGain + 0.5) -- 1362
						t.maxHp = t.maxHp + gain -- 1363
						t.hp = math.min(t.maxHp, t.hp + gain) -- 1364
					end -- 1364
					::__continue206:: -- 1364
				end -- 1364
			end -- 1364
			refreshEnvironmentVisuals() -- 1367
			playFx( -- 1368
				worldLayer, -- 1369
				"fx_levelup", -- 1370
				GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, -- 1371
				GameConfig.GROUND_Y + 90, -- 1372
				0.7, -- 1373
				0.35, -- 1374
				26 -- 1375
			) -- 1375
			hud:showToast( -- 1377
				((((("王氏宗祠竣工，升至 Lv." .. tostring(gs.ancestralHallLevel)) .. "！族人士气 +") .. tostring(math.floor(gs.moraleBonus * 100 + 0.5))) .. "%（攻速/伤害），气血 +") .. tostring(math.floor(gs.moraleHpBonus * 100 + 0.5))) .. "%。", -- 1377
				2.8 -- 1381
			) -- 1381
			return -- 1383
		end -- 1383
		if p.kind == "EAST_GATE_UPGRADE" then -- 1383
			gs.eastGateLevel = gs.eastGateLevel + 1 -- 1387
			gs.eastGateMaxHp = gs.eastGateMaxHp + 350 -- 1388
			gs.eastGateHp = gs.eastGateMaxHp -- 1389
			refreshEnvironmentVisuals() -- 1390
			playFx( -- 1391
				worldLayer, -- 1392
				"fx_levelup", -- 1393
				GameConfig.MAP_LANDMARKS.EAST_GATE.x, -- 1394
				GameConfig.GROUND_Y + 120, -- 1395
				0.7, -- 1396
				0.35, -- 1397
				26 -- 1398
			) -- 1398
			hud:showToast( -- 1400
				("东门瓮城加固竣工，升至 Lv." .. tostring(gs.eastGateLevel)) .. "！", -- 1400
				2.4 -- 1400
			) -- 1400
			return -- 1401
		end -- 1401
		if p.kind == "OUTER_GATE_UPGRADE" then -- 1401
			gs.outerGateLevel = gs.outerGateLevel + 1 -- 1405
			gs.outerGateMaxHp = gs.outerGateMaxHp + 380 -- 1406
			gs.outerGateHp = gs.outerGateMaxHp -- 1407
			refreshEnvironmentVisuals() -- 1408
			playFx( -- 1409
				worldLayer, -- 1410
				"fx_levelup", -- 1411
				GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x, -- 1412
				GameConfig.GROUND_Y + 120, -- 1413
				0.7, -- 1414
				0.35, -- 1415
				26 -- 1416
			) -- 1416
			hud:showToast( -- 1418
				("外门加固竣工，升至 Lv." .. tostring(gs.outerGateLevel)) .. "！", -- 1418
				2.4 -- 1418
			) -- 1418
			return -- 1419
		end -- 1419
		if p.kind == "HOUSE_UPGRADE" then -- 1419
			local idx = __TS__Number(__TS__StringReplace(p.towerId, "HOUSE:", "")) -- 1423
			local house = gs.houses[idx + 1] -- 1424
			if house ~= nil then -- 1424
				house.level = math.min(GameConfig.HOUSE_MAX_LEVEL, house.level + 1) -- 1426
				house.maxHp = GameConfig.HOUSE_BASE_HP + (house.level - 1) * 120 -- 1427
				house.hp = house.maxHp -- 1428
				refreshHouses() -- 1429
				playFx( -- 1430
					worldLayer, -- 1430
					"fx_levelup", -- 1430
					house.x, -- 1430
					GameConfig.GROUND_Y + 70, -- 1430
					0.6, -- 1430
					0.3, -- 1430
					22 -- 1430
				) -- 1430
				hud:showToast( -- 1431
					((("民居" .. (house.level == 1 and "落成" or "升至 Lv." .. tostring(house.level))) .. "，可住 ") .. tostring(gs.housingCapacity)) .. " 人。", -- 1431
					2.4 -- 1433
				) -- 1433
			end -- 1433
			return -- 1436
		end -- 1436
		if p.kind == "INNER_GATE_UPGRADE" then -- 1436
			gs.innerGateLevel = gs.innerGateLevel + 1 -- 1440
			gs.innerGateMaxHp = gs.innerGateMaxHp + 320 -- 1441
			gs.innerGateHp = gs.innerGateMaxHp -- 1442
			refreshEnvironmentVisuals() -- 1443
			playFx( -- 1444
				worldLayer, -- 1445
				"fx_levelup", -- 1446
				GameConfig.MAP_LANDMARKS.INNER_GATE.x, -- 1447
				GameConfig.GROUND_Y + 120, -- 1448
				0.7, -- 1449
				0.35, -- 1450
				26 -- 1451
			) -- 1451
			hud:showToast( -- 1453
				("内城水门加固竣工，升至 Lv." .. tostring(gs.innerGateLevel)) .. "！", -- 1453
				2.4 -- 1453
			) -- 1453
			return -- 1454
		end -- 1454
		if p.kind == "LAND_RECLAIM" then -- 1454
			local id = p.towerId -- 1458
			local lm = GameConfig.MAP_LANDMARKS[id] -- 1459
			local level = gs:landLevelOf(id) + 1 -- 1460
			gs.landLevels[id] = level -- 1461
			refreshLandmarkArt() -- 1462
			refreshEnvironmentVisuals() -- 1463
			playFx( -- 1464
				worldLayer, -- 1464
				"fx_levelup", -- 1464
				lm.x, -- 1464
				GameConfig.GROUND_Y + 60, -- 1464
				0.6, -- 1464
				0.3, -- 1464
				22 -- 1464
			) -- 1464
			local kind = lm.reclaimable -- 1465
			local extra = kind == "PADDY" and ("每季多收 " .. tostring(GameConfig.RECLAIM.PADDY_YIELD_PER_LEVEL)) .. " 石粮" or ("每趟多出 " .. tostring(GameConfig.RECLAIM.SALT_YIELD_PER_LEVEL)) .. " 两盐银" -- 1466
			hud:showToast( -- 1470
				((((lm.name .. "开垦至 Lv.") .. tostring(level)) .. "，") .. extra) .. "。", -- 1470
				2.8 -- 1470
			) -- 1470
			return -- 1471
		end -- 1471
		local tower = nil -- 1474
		for ____, t in ipairs(towers) do -- 1475
			if t.state.id == p.towerId then -- 1475
				tower = t -- 1476
			end -- 1476
		end -- 1476
		if tower == nil then -- 1476
			return -- 1478
		end -- 1478
		if p.kind == "TOWER_UNLOCK" or p.kind == "GATE_CANNON" then -- 1478
			tower.state.unlocked = true -- 1480
			local boosted = math.floor(GameConfig.TOWER_STATS[tower.state.type].baseHp * (1 + gs.moraleHpBonus) + 0.5) -- 1482
			if boosted > tower.state.maxHp then -- 1482
				tower.state.maxHp = boosted -- 1486
				tower.state.hp = boosted -- 1487
			end -- 1487
		else -- 1487
			local ____tower_state_5, ____level_6 = tower.state, "level" -- 1487
			____tower_state_5[____level_6] = ____tower_state_5[____level_6] + 1 -- 1490
			local ____tower_state_7, ____maxHp_8 = tower.state, "maxHp" -- 1490
			____tower_state_7[____maxHp_8] = ____tower_state_7[____maxHp_8] + 120 -- 1491
			tower.state.hp = tower.state.maxHp -- 1492
		end -- 1492
		tower:refreshVisual() -- 1494
		playFx( -- 1496
			worldLayer, -- 1496
			"fx_dust", -- 1496
			tower.state.x, -- 1496
			tower.state.mountY + 16, -- 1496
			0.45, -- 1496
			0.65, -- 1496
			14 -- 1496
		) -- 1496
		playFx( -- 1497
			worldLayer, -- 1497
			"fx_levelup", -- 1497
			tower.state.x, -- 1497
			tower.state.mountY + 90, -- 1497
			0.7, -- 1497
			0.35, -- 1497
			24 -- 1497
		) -- 1497
		hud:showToast(p.label .. "竣工！", 2.2) -- 1498
	end -- 1340
	--- 场上有没有活着的筑城工匠（读实体数组，点击当帧就准，不等每帧同步的快照）
	local function hasBuilderOnSite() -- 1502
		for ____, v in ipairs(villagers) do -- 1503
			if not v.dead and v.role == "BUILDER" then -- 1503
				return true -- 1504
			end -- 1504
		end -- 1504
		return false -- 1506
	end -- 1502
	--- 这项工程是否必须「场上有活着的筑城工匠」才开工（第十九轮加）。
	-- 民居扩建在 BUILD_BUILDER_EXEMPT 名单里：自家木瓦的小事不该和筑城大工程共用同一道闸，
	-- 否则开局一个工匠都没有，玩家连一间房都扩不了 —— 人口卡死、经济连锁停摆，
	-- 这就是用户报「房子不能升级」的根因。
	-- ⚠ 只豁免工匠闸：投银、捐银池、工期长短、无工匠停摆（BUILD_STALL_WITHOUT_BUILDER）一律照旧。
	-- ⚠ 取值必须是 indexOf(kind) >= 0 这种数组读法（Dora 的 Lua 后端不支持对 record 做 pairs 迭代）。
	local function requiresBuilder(kind) -- 1517
		return GameConfig.BUILD_REQUIRES_BUILDER and __TS__ArrayIndexOf(GameConfig.BUILD_BUILDER_EXEMPT, kind) < 0 -- 1518
	end -- 1517
	--- 没工匠时给的那句话：说清去哪、花多少、怎么让人拿起锤子
	local function noBuilderToast() -- 1521
		return ((("场上没有筑城工匠，工程不开工：到王氏宗祠按 [E] 置办木锤（" .. tostring(GameConfig.ROLES.BUILDER.toolCost)) .. " ") .. GameConfig.SILVER_NAME) .. "），让闲散族丁捡锤转匠。" -- 1522
	end -- 1521
	--- 发起一项营建工程：白银当场扣除，效果等工期走完才生效
	local function beginProject(kind, label, x, seconds, targetLevel, towerId) -- 1525
		if towerId == nil then -- 1525
			towerId = "" -- 1531
		end -- 1531
		if gs:hasProject(kind, towerId) then -- 1531
			hud:showToast(("「" .. label) .. "」已在施工中，等候工匠完工。", 2) -- 1534
			return false -- 1535
		end -- 1535
		if requiresBuilder(kind) and not hasBuilderOnSite() then -- 1535
			hud:showToast( -- 1541
				noBuilderToast(), -- 1541
				3 -- 1541
			) -- 1541
			return false -- 1542
		end -- 1542
		gs:startProject( -- 1544
			kind, -- 1544
			label, -- 1544
			x, -- 1544
			seconds, -- 1544
			targetLevel, -- 1544
			towerId -- 1544
		) -- 1544
		hud:showToast(GameConfig.HISTORICAL_QUOTES.PROJECT_STARTED, 2.4) -- 1545
		return true -- 1546
	end -- 1525
	local function startNightPhase() -- 1549
		if gs.phase == "NIGHT" then -- 1549
			return -- 1550
		end -- 1550
		gs.phase = "NIGHT" -- 1551
		gs.duskWarned = false -- 1552
		soundBgm("night") -- 1554
		soundSfx("wave_horn") -- 1555
		soundSfx("gate_open") -- 1556
		local innerShut = gs.eastGateOpen and gs.eastGateHp > 0 -- 1559
		local outerShut = gs.outerGateOpen and gs.outerGateHp > 0 -- 1560
		local waterShut = gs.innerGateOpen and gs.innerGateHp > 0 -- 1561
		if innerShut or outerShut or waterShut then -- 1561
			if innerShut then -- 1561
				gs.eastGateOpen = false -- 1563
			end -- 1563
			if outerShut then -- 1563
				gs.outerGateOpen = false -- 1564
			end -- 1564
			if waterShut then -- 1564
				gs.innerGateOpen = false -- 1565
			end -- 1565
			refreshEnvironmentVisuals() -- 1566
			local shutNames = {} -- 1568
			if outerShut then -- 1568
				shutNames[#shutNames + 1] = "外门" -- 1569
			end -- 1569
			if innerShut then -- 1569
				shutNames[#shutNames + 1] = "内门" -- 1570
			end -- 1570
			if waterShut then -- 1570
				shutNames[#shutNames + 1] = "水门" -- 1571
			end -- 1571
			hud:showToast( -- 1572
				("暮鼓一响，" .. table.concat(shutNames, "、")) .. "一起落闸。若还要出城拾荒，到门前按 [E] 再开门。", -- 1572
				2.6 -- 1574
			) -- 1574
		end -- 1574
		local wallSlots = GameConfig.WALL_WALK.postCount * GameConfig.WALL_WALK.slotsPerPost -- 1580
		local archerCount = 0 -- 1581
		for ____, v in ipairs(villagers) do -- 1582
			if not v.dead and v.role == "ARCHER" then -- 1582
				archerCount = archerCount + 1 -- 1583
			end -- 1583
		end -- 1583
		if archerCount > wallSlots then -- 1583
			hud:showToast( -- 1586
				((("城墙栈道 " .. tostring(wallSlots)) .. " 个垛口已满编，超出 ") .. tostring(archerCount - wallSlots)) .. " 名弓手只能在地面列阵。", -- 1586
				2.8 -- 1588
			) -- 1588
		end -- 1588
		nightElapsed = 0 -- 1591
		foodConsumeTimer = 0 -- 1592
		for ____, v in ipairs(villagers) do -- 1595
			v:healPercent(GameConfig.SPRING_BLESSING_HEAL_RATIO) -- 1596
		end -- 1596
		hud:showToast(GameConfig.HISTORICAL_QUOTES.SPRING_BLESSING, 3.2) -- 1598
		local wave = GameConfig.NIGHT_WAVES[gs.day] -- 1601
		spawnQueue = {} -- 1602
		local hallX = GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x -- 1605
		local eastTravel = GameConfig.SPAWN_EAST_X - hallX -- 1606
		local westTravel = hallX - GameConfig.SPAWN_WEST_X -- 1607
		do -- 1607
			local gi = 0 -- 1608
			while gi < #wave.groups do -- 1608
				local g = wave.groups[gi + 1] -- 1609
				local side = g.side ~= nil and g.side or (gi % 2 == 0 and "W" or "E") -- 1611
				local stat = GameConfig.ENEMIES[g.enemyType] -- 1612
				local gapSeconds = (eastTravel - westTravel) / math.max(1, stat.moveSpeed) * GameConfig.WEST_LANDING_DELAY_RATIO -- 1613
				local sideDelay = side == "W" and math.max(0, gapSeconds) or 0 -- 1616
				do -- 1616
					local i = 0 -- 1617
					while i < g.count do -- 1617
						spawnQueue[#spawnQueue + 1] = {enemyType = g.enemyType, triggerTime = g.delay + sideDelay + i * g.interval, side = side} -- 1618
						i = i + 1 -- 1617
					end -- 1617
				end -- 1617
				gi = gi + 1 -- 1608
			end -- 1608
		end -- 1608
		for ____, side in ipairs({"W", "E"}) do -- 1629
			local sideName = side == "W" and "西" or "东" -- 1630
			local alive = gs:pierAlive(side) -- 1631
			local revenge = gs:takePierRevenge(side) -- 1632
			if alive then -- 1632
				local bonus = GameConfig.PIER.LANDING_BONUS_COUNT -- 1635
				local ____type = gs.day >= 4 and "SAMURAI" or "SCOUT" -- 1636
				do -- 1636
					local i = 0 -- 1637
					while i < bonus do -- 1637
						spawnQueue[#spawnQueue + 1] = {enemyType = ____type, triggerTime = 1.2 + i * 0.5, side = side} -- 1638
						i = i + 1 -- 1637
					end -- 1637
				end -- 1637
			else -- 1637
				local pile = __TS__ArrayFilter( -- 1642
					spawnQueue, -- 1642
					function(____, q) return q.side == side end -- 1642
				) -- 1642
				local keep = math.max( -- 1643
					0, -- 1643
					math.floor(#pile * GameConfig.PIER.BROKEN_SIDE_RATIO + 0.5) -- 1643
				) -- 1643
				local drop = #pile - keep -- 1644
				if drop > 0 then -- 1644
					spawnQueue = __TS__ArrayFilter( -- 1646
						spawnQueue, -- 1646
						function(____, q) -- 1646
							if q.side ~= side or drop <= 0 then -- 1646
								return true -- 1647
							end -- 1647
							drop = drop - 1 -- 1648
							return false -- 1649
						end -- 1646
					) -- 1646
					hud:showToast( -- 1651
						((("码头没了：" .. sideName) .. "岸只摸上来 ") .. tostring(keep)) .. " 个散兵。", -- 1651
						2.4 -- 1651
					) -- 1651
				end -- 1651
			end -- 1651
			if revenge > 0 then -- 1651
				local ____type = gs.day >= 4 and "SAMURAI" or "SCOUT" -- 1656
				do -- 1656
					local i = 0 -- 1657
					while i < revenge do -- 1657
						spawnQueue[#spawnQueue + 1] = {enemyType = ____type, triggerTime = 0.8 + i * 0.7, side = side} -- 1658
						i = i + 1 -- 1657
					end -- 1657
				end -- 1657
				hud:showToast( -- 1660
					((sideName .. "岸火把连成一条线：砸码头的账，今夜连本带利 ") .. tostring(revenge)) .. " 个人回来！", -- 1660
					3.2 -- 1662
				) -- 1662
			end -- 1662
		end -- 1662
		refreshEnvironmentVisuals() -- 1666
	end -- 1549
	--- 银袋抛物线：投银时飞向升级点（专用美术缺失时退回程序化小方块，不影响可读性）
	local silverThrows = {} -- 1672
	local function spawnSilverThrow(x0, x1) -- 1680
		soundSfx("coin_silver") -- 1681
		local n = Node() -- 1682
		if artAt(n, "fx_silver_pouch", 0, 0) == nil then -- 1682
			local d = DrawNode() -- 1684
			drawRect( -- 1685
				d, -- 1685
				-8, -- 1685
				-8, -- 1685
				16, -- 1685
				16, -- 1685
				4294369374, -- 1685
				4285809168 -- 1685
			) -- 1685
			n:addChild(d) -- 1686
		end -- 1686
		n.x = x0 -- 1688
		n.y = GameConfig.GROUND_Y + 46 -- 1689
		worldLayer:addChild(n) -- 1690
		silverThrows[#silverThrows + 1] = { -- 1691
			node = n, -- 1692
			t = 0, -- 1693
			x0 = x0, -- 1694
			y0 = GameConfig.GROUND_Y + 46, -- 1695
			x1 = x1, -- 1696
			y1 = GameConfig.GROUND_Y + 34 -- 1697
		} -- 1697
	end -- 1680
	--- 「钱袋子飘银」：银钱离袋时，从钱袋位置往上飘一枚银钱并逐渐化去。
	-- 配合 `-N 两` 飘字，让「我确实花了这笔银」看得见。
	local silverRises = {} -- 1705
	local function spawnSilverRise(x, amount) -- 1706
		local n = Node() -- 1707
		if artAt(n, "fx_silver_rise", 0, 0) == nil then -- 1707
			local d = DrawNode() -- 1709
			drawRect( -- 1710
				d, -- 1710
				-5, -- 1710
				-9, -- 1710
				10, -- 1710
				18, -- 1710
				4294369374, -- 1710
				4285809168 -- 1710
			) -- 1710
			n:addChild(d) -- 1711
		end -- 1711
		n.x = x -- 1713
		n.y = GameConfig.GROUND_Y + 38 -- 1714
		worldLayer:addChild(n) -- 1715
		silverRises[#silverRises + 1] = {node = n, t = 0} -- 1716
		addFloatingText( -- 1717
			(("-" .. tostring(amount)) .. " ") .. GameConfig.SILVER_NAME, -- 1717
			x, -- 1717
			GameConfig.GROUND_Y + 104, -- 1717
			4294369374 -- 1717
		) -- 1717
	end -- 1706
	--- 投银点账目：key → 显示名与所需总额（供 HUD 显示“还差多少”）
	local donationBook = {} -- 1721
	local function rememberDonation(key, label, cost) -- 1722
		for ____, d in ipairs(donationBook) do -- 1723
			if d.key == key then -- 1723
				d.label = label -- 1725
				d.cost = cost -- 1726
				return -- 1727
			end -- 1727
		end -- 1727
		donationBook[#donationBook + 1] = {key = key, label = label, cost = cost} -- 1730
	end -- 1722
	--- 当前所有没捐满的池子，形如「招募族丁 40/80」；全都空了就返回空串
	local function donationSummary() -- 1734
		local parts = {} -- 1735
		for ____, d in ipairs(donationBook) do -- 1736
			local have = gs:donationOf(d.key) -- 1737
			if have > 0 then -- 1737
				parts[#parts + 1] = (((d.label .. " ") .. tostring(have)) .. "/") .. tostring(d.cost) -- 1738
			end -- 1738
		end -- 1738
		return table.concat(parts, "  ") -- 1740
	end -- 1734
	--- 投一袋银两到升级点：捐满 cost 才动工，多投的留在池里下次接着攒。
	-- 所有升级/建造/置办/招募都走这里——“银两升级都得人跑过去扔”。
	local function pulseArtAtX(x, intensity, dur) -- 1747
		if intensity == nil then -- 1747
			intensity = 0.07 -- 1747
		end -- 1747
		if dur == nil then -- 1747
			dur = 0.3 -- 1747
		end -- 1747
		if math.abs(x - GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x) < 40 then -- 1747
			pulseNode(shrineArtNode, intensity, dur) -- 1749
			return -- 1750
		end -- 1750
		if math.abs(x - GameConfig.MAP_LANDMARKS.INNER_GATE.x) < 40 then -- 1750
			pulseNode(innerGateArtNode, intensity, dur) -- 1753
			return -- 1754
		end -- 1754
		if math.abs(x - GameConfig.MAP_LANDMARKS.EAST_GATE.x) < 40 then -- 1754
			pulseNode(gateArtNode, intensity, dur) -- 1757
			return -- 1758
		end -- 1758
		for ____, id in ipairs(landmarkArtRow) do -- 1760
			if math.abs(x - GameConfig.MAP_LANDMARKS[id].x) < 40 then -- 1760
				pulseNode(landmarkArtNodes[id], intensity, dur) -- 1762
				return -- 1763
			end -- 1763
		end -- 1763
		do -- 1763
			local i = 0 -- 1766
			while i < #gs.houses do -- 1766
				if math.abs(x - gs.houses[i + 1].x) < 30 then -- 1766
					pulseNode(houseArtNodes[i + 1], intensity, dur) -- 1768
					return -- 1769
				end -- 1769
				i = i + 1 -- 1766
			end -- 1766
		end -- 1766
	end -- 1747
	local function throwSilver(purpose, targetX, cost, label, onFull) -- 1774
		rememberDonation(purpose, label, cost) -- 1781
		local remain = math.max( -- 1784
			1, -- 1784
			cost - gs:donationOf(purpose) -- 1784
		) -- 1784
		local bag = math.min(GameConfig.SILVER_BAG, remain) -- 1785
		if gs.silver < bag then -- 1785
			hud:showToast( -- 1787
				((((((("白银不足，还差 " .. tostring(remain)) .. " ") .. GameConfig.SILVER_NAME) .. "（现有 ") .. tostring(gs.silver)) .. " ") .. GameConfig.SILVER_NAME) .. "）。", -- 1787
				2 -- 1789
			) -- 1789
			return -- 1791
		end -- 1791
		gs:spendSilver(bag) -- 1793
		spawnSilverRise(player.x + player.facing * 10, bag) -- 1794
		spawnSilverThrow(player.x + player.facing * 18, targetX) -- 1795
		pulseArtAtX(targetX, 0.06, 0.28) -- 1796
		playFx( -- 1797
			worldLayer, -- 1797
			"fx_arrow_hit", -- 1797
			targetX, -- 1797
			GameConfig.GROUND_Y + 46, -- 1797
			0.25, -- 1797
			0.3, -- 1797
			10 -- 1797
		) -- 1797
		local total = gs:addDonation(purpose, bag) -- 1798
		if total >= cost then -- 1798
			gs:clearDonation(purpose) -- 1800
			pulseArtAtX(targetX, 0.1, 0.38) -- 1801
			onFull() -- 1802
			return -- 1803
		end -- 1803
		hud:showToast( -- 1805
			((((((("【" .. label) .. "】已投 ") .. tostring(total)) .. "/") .. tostring(cost)) .. " ") .. GameConfig.SILVER_NAME) .. "，继续投银。", -- 1805
			1.6 -- 1807
		) -- 1807
	end -- 1774
	--- 营建类投银：先确认场上有活着的筑城工匠，再谈钱。
	-- 没工匠就拦在扣银之前 —— 一袋都不扣、捐银池也不动，免得玩家白扔了钱才发现没人施工。
	-- 所有会起 beginProject 的入口（塔 / 门 / 祠 / 民居 / 开垦）都走这个，不用裸的 throwSilver。
	-- ⚠ 第一个形参 kind 是必填的：这道闸现在按「是哪项工程」放行与否，
	-- 少传就不知道该不该拦。全部调用点（开垦 / 塔升级 / 塔营建 / 门顶炮 / 民居 / 宗祠 /
	-- 水门 / 内城炮台营建 / 内城炮台升级 / 东门 / 外门）都已补齐 kind。
	-- ⚠ 豁免判定必须在扣银之前：这里只看闸，一分钱都不动，过了闸才交给 throwSilver。
	local function throwSilverBuild(kind, purpose, targetX, cost, label, onFull) -- 1820
		if requiresBuilder(kind) and not hasBuilderOnSite() then -- 1820
			hud:showToast( -- 1829
				noBuilderToast(), -- 1829
				3 -- 1829
			) -- 1829
			return -- 1830
		end -- 1830
		throwSilver( -- 1832
			purpose, -- 1832
			targetX, -- 1832
			cost, -- 1832
			label, -- 1832
			onFull -- 1832
		) -- 1832
	end -- 1820
	--- 站到哪个民居旁交给 HUD 的民居焦点数据（第二十轮：接上断掉的那根线）。
	-- ⚠ HUD 侧（buildHouseButtons 的起造 / 扩建 / 施工中 / 已到顶四态）与工侧（completeProject
	--   会 refreshHouses + 播 fx_levelup + 念「落成」）早就完备，唯独 hud.update 的第九形参
	--   一直没传 ⇒ 面板永不出现，玩家只看到 3 秒 toast，于是「房子明明能升、却谁都升不了」。
	--   上一轮建 HUD 的那一路自己就在注释里点了这一行是禁区，所以它没敢接。
	-- 与 towerFocusAt 同一套纯数据通路：HUD 不反向依赖实体类，只读这份快照。
	local function houseFocusAt() -- 1843
		local idx = houseInRange() -- 1844
		if idx < 0 then -- 1844
			return nil -- 1845
		end -- 1845
		local house = gs.houses[idx + 1] -- 1846
		return { -- 1847
			index = house.index, -- 1848
			level = house.level, -- 1849
			maxLevel = GameConfig.HOUSE_MAX_LEVEL, -- 1850
			cost = houseUpgradeCost(house.level), -- 1853
			underProject = gs:hasProject( -- 1854
				"HOUSE_UPGRADE", -- 1854
				"HOUSE:" .. tostring(house.index) -- 1854
			) -- 1854
		} -- 1854
	end -- 1843
	--- 站在哪间民居的投银点旁（-1 = 不在任何民居旁）
	houseInRange = function() -- 1859
		local best = -1 -- 1860
		local bestDist = GameConfig.PLAYER.interactRange -- 1861
		do -- 1861
			local i = 0 -- 1862
			while i < #gs.houses do -- 1862
				local d = math.abs(gs.houses[i + 1].x - player.x) -- 1863
				if d <= bestDist then -- 1863
					bestDist = d -- 1865
					best = i -- 1866
				end -- 1866
				i = i + 1 -- 1862
			end -- 1862
		end -- 1862
		return best -- 1869
	end -- 1859
	--- 民居下一级要投多少银：空地起造最便宜，越往上越贵
	houseUpgradeCost = function(level) -- 1873
		if level <= 0 then -- 1873
			return GameConfig.HOUSE_BUILD_COST -- 1874
		end -- 1874
		if level >= 2 then -- 1874
			return GameConfig.HOUSE_UPGRADE_COST_LV3 -- 1875
		end -- 1875
		return GameConfig.HOUSE_UPGRADE_COST_LV2 -- 1876
	end -- 1873
	--- 每侧被砸了几锤（用来算什么时候放人抢滩）
	local pierHits = {W = 0, E = 0} -- 1888
	--- 砸栈桥当场招来的抢滩小队：不等天黑，岸边贼船立刻放人往岸上冲。
	-- 敲得越很，来得越多——拆断那一刻还有 BREAK_GUARD_COUNT 个一起上。
	local function pierGuardWave(side, count) -- 1894
		local pierX = GameConfig.MAP_LANDMARKS[side == "W" and "WEST_PIER" or "EAST_PIER"].x -- 1895
		local off = GameConfig.PIER.GUARD_SPAWN_OFFSET -- 1897
		local shoreX = side == "W" and math.min(GameConfig.MAP_WIDTH - 120, pierX + off) or math.max(120, pierX - off) -- 1898
		local alive = #__TS__ArrayFilter( -- 1903
			enemies, -- 1903
			function(____, e) return not e.dead and not e.escaped end -- 1903
		) -- 1903
		local room = math.max(0, GameConfig.PIER.GUARD_ALIVE_CAP - alive) -- 1904
		local n = math.min(count, room) -- 1905
		do -- 1905
			local i = 0 -- 1906
			while i < n do -- 1906
				local ____type = i % 3 == 2 and "SAMURAI" or "SCOUT" -- 1908
				local stagger = 26 + i * 34 -- 1910
				local enemy = __TS__New(Enemy, ____type, side == "W" and shoreX + stagger or shoreX - stagger, side) -- 1911
				enemies[#enemies + 1] = enemy -- 1912
				worldLayer:addChild(enemy.node) -- 1913
				i = i + 1 -- 1906
			end -- 1906
		end -- 1906
		playFx( -- 1915
			worldLayer, -- 1915
			"fx_shockwave", -- 1915
			shoreX, -- 1915
			GameConfig.GROUND_Y + 26, -- 1915
			0.6, -- 1915
			0.6, -- 1915
			0 -- 1915
		) -- 1915
		playFx( -- 1916
			worldLayer, -- 1916
			"fx_dust", -- 1916
			shoreX, -- 1916
			GameConfig.GROUND_Y + 24, -- 1916
			0.42, -- 1916
			0.55, -- 1916
			16 -- 1916
		) -- 1916
		playFx( -- 1917
			worldLayer, -- 1917
			"fx_torch_glow", -- 1917
			shoreX, -- 1917
			GameConfig.GROUND_Y + 60, -- 1917
			0.9, -- 1917
			0.35, -- 1917
			12 -- 1917
		) -- 1917
		addFloatingText( -- 1918
			"贼船在放人上岸！×" .. tostring(n), -- 1918
			shoreX, -- 1918
			GameConfig.GROUND_Y + 140, -- 1918
			4294738305 -- 1918
		) -- 1918
		soundSfx("drum_rally") -- 1919
	end -- 1894
	--- 拆断栈桥后的现场：浪里散板 + 余烟，桥永远看着是断的。
	paintPierWreck = function(side) -- 1925
		local pierX = GameConfig.MAP_LANDMARKS[side == "W" and "WEST_PIER" or "EAST_PIER"].x -- 1926
		do -- 1926
			local i = 0 -- 1927
			while i < 6 do -- 1927
				local dx = (i % 2 == 0 and -1 or 1) * (18 + i * 21) -- 1928
				artAt(pierDebrisNode, "salvage_driftwood", pierX + dx, GameConfig.GROUND_Y + 6 + i % 3 * 7) -- 1930
				i = i + 1 -- 1927
			end -- 1927
		end -- 1927
	end -- 1925
	local function damagePier(side, pierX, amount) -- 1934
		if not gs:pierAlive(side) then -- 1934
			return -- 1935
		end -- 1935
		local before = gs:pierHpOf(side) -- 1936
		local after = math.max(0, before - amount) -- 1937
		gs:setPierHp(side, after) -- 1938
		gs:addPierRevenge(side, 1) -- 1939
		playFx( -- 1940
			worldLayer, -- 1940
			"fx_arrow_hit", -- 1940
			pierX, -- 1940
			GameConfig.GROUND_Y + 46, -- 1940
			0.25, -- 1940
			0.3, -- 1940
			8 -- 1940
		) -- 1940
		pulseArtAtX(pierX, 0.06, 0.22) -- 1941
		soundSfx("build_hammer") -- 1942
		local sideName = side == "W" and "西" or "东" -- 1943
		local maxHp = gs.pierMaxHp -- 1945
		if before * 2 > maxHp and after * 2 <= maxHp then -- 1945
			refreshEnvironmentVisuals() -- 1946
		end -- 1946
		pierHits[side] = pierHits[side] + 1 -- 1947
		pierGuardWave(side, GameConfig.PIER.GUARD_PER_HIT) -- 1948
		if after <= 0 then -- 1948
			gs:addPierRevenge(side, GameConfig.PIER.REVENGE_COUNT) -- 1950
			refreshEnvironmentVisuals() -- 1951
			paintPierWreck(side) -- 1952
			pierGuardWave(side, GameConfig.PIER.BREAK_GUARD_COUNT) -- 1953
			hud:showToast(((("【" .. sideName) .. "滩倭寇码头】栈桥断成两截！") .. sideName) .. "岸的贼船当场放人抢滩，这一夜的账也用不着等到天黑。", 3) -- 1954
		else -- 1954
			hud:showToast( -- 1959
				((("栈桥 " .. tostring(after)) .. "/") .. tostring(gs.pierMaxHp)) .. "，岸上已经有人在放船了。", -- 1959
				1.4 -- 1959
			) -- 1959
		end -- 1959
	end -- 1934
	--- 攻击扫过的区间 [x0, x1] 碰到哪座码头，就把它当作受击目标。
	-- 判定把码头身位放宽 HIT_BOX_HALF，所以站在岸边原地出拳也够得着；
	-- 麒麟步则是从起手点到落点一路扫过去，能隔着半座桥打到。
	local function attackPiers(x0, x1, amount) -- 1968
		local lo = math.min(x0, x1) -- 1969
		local hi = math.max(x0, x1) -- 1970
		local hit = false -- 1971
		local piers = {{id = "WEST_PIER", side = "W"}, {id = "EAST_PIER", side = "E"}} -- 1972
		for ____, p in ipairs(piers) do -- 1976
			do -- 1976
				local pierX = GameConfig.MAP_LANDMARKS[p.id].x -- 1977
				if not gs:pierAlive(p.side) then -- 1977
					goto __continue312 -- 1978
				end -- 1978
				local half = GameConfig.PIER.HIT_BOX_HALF -- 1979
				if hi < pierX - half or lo > pierX + half then -- 1979
					goto __continue312 -- 1980
				end -- 1980
				damagePier(p.side, pierX, amount) -- 1981
				hit = true -- 1982
			end -- 1982
			::__continue312:: -- 1982
		end -- 1982
		return hit -- 1984
	end -- 1968
	local function lightAttack() -- 1987
		if modalBlocking() then -- 1987
			return -- 1988
		end -- 1988
		local res = player:triggerLightAttack(enemies) -- 1989
		if not res.triggered then -- 1989
			return -- 1990
		end -- 1990
		local reach = GameConfig.PLAYER.lightRange + GameConfig.PIER.HIT_REACH -- 1994
		attackPiers(player.x - GameConfig.PIER.HIT_BOX_HALF, player.x + player.facing * reach, GameConfig.PIER.HIT_DAMAGE) -- 1995
		if res.hitCount > 0 then -- 1995
			addFloatingText( -- 1998
				res.hitCount > 1 and "连击 ×" .. tostring(res.hitCount) or "中！", -- 1999
				player.x + player.facing * 40, -- 2000
				GameConfig.GROUND_Y + 78, -- 2001
				4294693773 -- 2002
			) -- 2002
		end -- 2002
	end -- 1987
	--- 麒麟步号令：主角一冲，冲锋扫过的整段都算攻击范围，而且这条防线上的敌台
	-- 会立刻替他出箭。主角自己不加伤害——「弟兄们看见卫所官冲阵，替你放箭」。
	local function qilinAttack(fromX) -- 2011
		local reach = player.attackRange + GameConfig.PIER.HIT_REACH -- 2015
		attackPiers( -- 2016
			math.min(fromX, player.x) - GameConfig.PIER.HIT_BOX_HALF, -- 2017
			math.max(fromX, player.x) + player.facing * reach, -- 2018
			player.attackDamage -- 2019
		) -- 2019
		local fired = 0 -- 2022
		for ____, t in ipairs(towers) do -- 2023
			do -- 2023
				if not t.state.unlocked or t.state.hp <= 0 then -- 2023
					goto __continue321 -- 2024
				end -- 2024
				if math.abs(t.state.x - fromX) > GameConfig.QILIN.TOWER_RANGE then -- 2024
					goto __continue321 -- 2025
				end -- 2025
				if t:forceFire(enemies, player.x) then -- 2025
					fired = fired + 1 -- 2026
				end -- 2026
			end -- 2026
			::__continue321:: -- 2026
		end -- 2026
		if fired > 0 then -- 2026
			addFloatingText( -- 2029
				"敌台发矢 ×" .. tostring(fired), -- 2029
				player.x, -- 2029
				GameConfig.GROUND_Y + 128, -- 2029
				4287679988 -- 2029
			) -- 2029
			playFx( -- 2030
				worldLayer, -- 2030
				"fx_levelup", -- 2030
				player.x, -- 2030
				GameConfig.GROUND_Y + 110, -- 2030
				0.5, -- 2030
				0.3, -- 2030
				12 -- 2030
			) -- 2030
		end -- 2030
	end -- 2011
	--- [F] 撒银退敌：给最近的倭寇一笔银子，让他掉头离场（头目只买得到一瞬喘息）
	local function bribeNearestEnemy() -- 2035
		if modalBlocking() then -- 2035
			return -- 2036
		end -- 2036
		local target = nil -- 2037
		local bestDist = GameConfig.BRIBE_RANGE -- 2038
		for ____, e in ipairs(enemies) do -- 2039
			do -- 2039
				if e.dead or e.escaped or e.bribed then -- 2039
					goto __continue329 -- 2040
				end -- 2040
				local d = math.abs(e.x - player.x) -- 2041
				if d <= bestDist then -- 2041
					bestDist = d -- 2043
					target = e -- 2044
				end -- 2044
			end -- 2044
			::__continue329:: -- 2044
		end -- 2044
		if target == nil then -- 2044
			hud:showToast("身侧百步没有可以买通的倭寇。", 1.8) -- 2048
			return -- 2049
		end -- 2049
		local cost = GameConfig.BRIBE_COST[target.type] -- 2051
		if gs.silver < cost then -- 2051
			hud:showToast( -- 2053
				((("买命需 " .. tostring(cost)) .. " ") .. GameConfig.SILVER_NAME) .. "，库中不足！", -- 2053
				1.8 -- 2053
			) -- 2053
			return -- 2054
		end -- 2054
		gs:spendSilver(cost) -- 2056
		spawnSilverRise(player.x + player.facing * 10, cost) -- 2057
		spawnSilverThrow(player.x + player.facing * 18, target.x) -- 2058
		target:bribe() -- 2059
		if target.type == "BOSS" then -- 2059
			hud:showToast( -- 2061
				((("塞了 " .. tostring(cost)) .. " ") .. GameConfig.SILVER_NAME) .. "给倭酋，只撂得他踉跄一阵！", -- 2061
				2.4 -- 2061
			) -- 2061
		else -- 2061
			hud:showToast( -- 2063
				((("付 " .. tostring(cost)) .. " ") .. GameConfig.SILVER_NAME) .. "买命，倭寇收银退兵。", -- 2063
				2 -- 2063
			) -- 2063
		end -- 2063
	end -- 2035
	--- 开垦荒地：水田 / 盐田从 0 级「荒地」逐级开荒，工期遂级增长
	local function startReclaim(id, x) -- 2068
		local lm = GameConfig.MAP_LANDMARKS[id] -- 2069
		local kind = lm.reclaimable -- 2070
		if kind ~= "PADDY" and kind ~= "SALT" then -- 2070
			return -- 2071
		end -- 2071
		local level = gs:landLevelOf(id) -- 2072
		if level >= GameConfig.RECLAIM.MAX_LEVEL then -- 2072
			hud:showToast( -- 2074
				((lm.name .. "已是上等熟田（Lv.") .. tostring(level)) .. "），再无可垦之地。", -- 2074
				2.2 -- 2074
			) -- 2074
			return -- 2075
		end -- 2075
		if gs:hasProject("LAND_RECLAIM", id) then -- 2075
			hud:showToast("这片荒地正在开垦中。", 2) -- 2078
			return -- 2079
		end -- 2079
		local cost = GameConfig.RECLAIM.COST[kind] * (level + 1) -- 2081
		local seconds = GameConfig.RECLAIM.SECONDS[kind] * (1 + 0.25 * level) -- 2082
		local label = (lm.name .. " 开垦 Lv.") .. tostring(level + 1) -- 2083
		throwSilverBuild( -- 2084
			"LAND_RECLAIM", -- 2084
			"RECLAIM:" .. id, -- 2084
			x, -- 2084
			cost, -- 2084
			label, -- 2084
			function() return beginProject( -- 2084
				"LAND_RECLAIM", -- 2085
				label, -- 2085
				x, -- 2085
				seconds, -- 2085
				level + 1, -- 2085
				id -- 2085
			) end -- 2085
		) -- 2085
	end -- 2068
	--- 站在哪座敌台旁边（塔不在 MAP_LANDMARKS 里，findNearestLandmark 量不到它）。
	-- 只认 PLAYER.interactRange 内最近的一座；HUD 与 [E] 都调这个函数，
	-- 面板与行为才不会各说一套。
	local function towerFocusAt(x) -- 2094
		local best = nil -- 2095
		local bestDist = GameConfig.PLAYER.interactRange -- 2096
		for ____, t in ipairs(towers) do -- 2097
			do -- 2097
				if t.state.gateMount ~= nil then -- 2097
					goto __continue343 -- 2100
				end -- 2100
				local d = math.abs(x - t.state.x) -- 2101
				if d <= bestDist then -- 2101
					bestDist = d -- 2103
					best = t -- 2104
				end -- 2104
			end -- 2104
			::__continue343:: -- 2104
		end -- 2104
		if best == nil then -- 2104
			return nil -- 2107
		end -- 2107
		local st = best.state -- 2108
		local stats = GameConfig.TOWER_STATS[st.type] -- 2109
		return { -- 2110
			id = st.id, -- 2111
			name = stats.name, -- 2112
			unlocked = st.unlocked, -- 2113
			level = st.level, -- 2114
			maxLevel = GameConfig.TOWER_MAX_LEVEL, -- 2115
			garrison = best.garrisonCount, -- 2116
			capacity = best.garrisonCapacity, -- 2117
			hp = st.hp, -- 2118
			maxHp = st.maxHp, -- 2119
			unlockCost = st.unlockCost, -- 2120
			upgradeCost = stats.upgradeCost, -- 2121
			type = st.type, -- 2122
			damage = stats.damage, -- 2123
			range = stats.range, -- 2124
			splash = stats.splashRadius -- 2125
		} -- 2125
	end -- 2094
	--- 敌台交互：optionIndex 0 = 修筑 / 派族丁登塔，1 = 升级
	local function handleTowerInteract(towerId, optionIndex) -- 2130
		local tower = nil -- 2131
		for ____, t in ipairs(towers) do -- 2132
			if t.state.id == towerId then -- 2132
				tower = t -- 2133
			end -- 2133
		end -- 2133
		if tower == nil then -- 2133
			return -- 2135
		end -- 2135
		local st = tower.state -- 2136
		local stats = GameConfig.TOWER_STATS[st.type] -- 2137
		if optionIndex == 1 then -- 2137
			if not st.unlocked then -- 2137
				hud:showToast(stats.name .. "还没修筑，先按 [E] 投银把台基垒起来。", 2.2) -- 2141
				return -- 2142
			end -- 2142
			if st.level >= GameConfig.TOWER_MAX_LEVEL then -- 2142
				hud:showToast( -- 2145
					((stats.name .. "已是 Lv.") .. tostring(st.level)) .. "，敌台美术只到两级，再升就没有图了。", -- 2145
					2.4 -- 2145
				) -- 2145
				return -- 2146
			end -- 2146
			if gs:hasProject("TOWER_UPGRADE", towerId) then -- 2146
				hud:showToast(stats.name .. "正在升级中。", 2) -- 2149
				return -- 2150
			end -- 2150
			throwSilverBuild( -- 2152
				"TOWER_UPGRADE", -- 2152
				"TOWER:" .. towerId, -- 2152
				st.x, -- 2152
				stats.upgradeCost, -- 2152
				stats.name .. "升级", -- 2152
				function() return beginProject( -- 2152
					"TOWER_UPGRADE", -- 2154
					(stats.name .. " Lv.") .. tostring(st.level + 1), -- 2154
					st.x, -- 2156
					GameConfig.CONSTRUCTION_SECONDS.TOWER_UPGRADE, -- 2157
					st.level + 1, -- 2158
					towerId -- 2159
				) end -- 2159
			) -- 2159
			return -- 2162
		end -- 2162
		if not st.unlocked then -- 2162
			if gs:hasProject("TOWER_UNLOCK", towerId) then -- 2162
				hud:showToast(stats.name .. "正在施工中。", 2) -- 2167
				return -- 2168
			end -- 2168
			throwSilverBuild( -- 2170
				"TOWER_UNLOCK", -- 2170
				"TOWER:" .. towerId, -- 2170
				st.x, -- 2170
				st.unlockCost, -- 2170
				stats.name .. "营建", -- 2170
				function() return beginProject( -- 2170
					"TOWER_UNLOCK", -- 2172
					stats.name, -- 2173
					st.x, -- 2174
					GameConfig.CONSTRUCTION_SECONDS.TOWER_UNLOCK, -- 2175
					1, -- 2176
					towerId -- 2177
				) end -- 2177
			) -- 2177
			return -- 2180
		end -- 2180
		if st.hp <= 0 then -- 2180
			hud:showToast(stats.name .. "已被打塌，塔顶站不住人；升级宗祠的士气能把气血带回来。", 2.6) -- 2185
			return -- 2186
		end -- 2186
		if tower:isFull() then -- 2186
			hud:showToast( -- 2189
				((((stats.name .. "驻兵已满 ") .. tostring(tower.garrisonCount)) .. "/") .. tostring(tower.garrisonCapacity)) .. "。", -- 2189
				2 -- 2189
			) -- 2189
			return -- 2190
		end -- 2190
		local pick = nil -- 2192
		local pickDist = 1000000000 -- 2193
		for ____, v in ipairs(villagers) do -- 2194
			do -- 2194
				if v.dead then -- 2194
					goto __continue363 -- 2195
				end -- 2195
				if v.role == "FARMER" or v.role == "SALT_WORKER" or v.role == "BUILDER" then -- 2195
					goto __continue363 -- 2197
				end -- 2197
				if v.garrisonTowerId == towerId then -- 2197
					goto __continue363 -- 2198
				end -- 2198
				local d = math.abs(v.x - st.x) -- 2199
				if d < pickDist then -- 2199
					pickDist = d -- 2201
					pick = v -- 2202
				end -- 2202
			end -- 2202
			::__continue363:: -- 2202
		end -- 2202
		if pick == nil then -- 2202
			hud:showToast("附近没有能上塔的壮丁（闲丁/乡兵/弓手/拳师），先去宗祠募丁。", 2.4) -- 2206
			return -- 2207
		end -- 2207
		if not tower:assign(pick) then -- 2207
			hud:showToast("这名族丁上不去塔（塔已塌或名额已满）。", 2) -- 2210
			return -- 2211
		end -- 2211
		local who = pick.role == "MILITIA" and "乡兵" or (pick.role == "ARCHER" and "弓手" or (pick.role == "KUNG_FU" and "拳师" or "闲散族丁")) -- 2213
		addFloatingText(who .. "登塔", st.x, GameConfig.GROUND_Y + 150) -- 2221
		hud:showToast( -- 2222
			((((((who .. "上了") .. stats.name) .. "：驻兵 ") .. tostring(tower.garrisonCount)) .. "/") .. tostring(tower.garrisonCapacity)) .. "，有人才能开火。", -- 2222
			2.2 -- 2224
		) -- 2224
	end -- 2130
	--- 那道门上的炮位（GATE_CANNON_SLOTS 里配的那两门）
	local function gateCannonOf(gate) -- 2229
		for ____, t in ipairs(towers) do -- 2230
			if t.state.gateMount == gate then -- 2230
				return t -- 2231
			end -- 2231
		end -- 2231
		return nil -- 2233
	end -- 2229
	--- 门顶炮的一件事三种状态：未架 → 投银起工；已架无人 → 派炮手；已满员 → 报状态。
	-- 内外两道门共用这一段，所以两门炮说同一种话。门顶炮故意不进 towerFocusAt，
	-- 只能从门的交互面板或 [E] 分流进来 —— 这才与 interactHint 里那句「在门顶架佛郎机炮」对齐。
	local function handleGateCannon(gate, gateName) -- 2241
		local cannon = gateCannonOf(gate) -- 2242
		if cannon == nil then -- 2242
			hud:showToast(gateName .. "没有炮位挂点（GATE_CANNON_SLOTS 里少配了一道门）。", 2.4) -- 2244
			return -- 2245
		end -- 2245
		local st = cannon.state -- 2247
		if not st.unlocked then -- 2247
			if gs:hasProject("GATE_CANNON", st.id) then -- 2247
				hud:showToast(gateName .. "的炮正在吊装中，等工匠把脚手架拆了就能开火。", 2.2) -- 2250
				return -- 2251
			end -- 2251
			throwSilverBuild( -- 2253
				"GATE_CANNON", -- 2254
				"GATE_CANNON:" .. st.id, -- 2255
				st.x, -- 2256
				GameConfig.GATE_CANNON.cost, -- 2257
				gateName .. "顶架炮", -- 2258
				function() return beginProject( -- 2259
					"GATE_CANNON", -- 2261
					gateName .. "佛郎机炮", -- 2262
					st.x, -- 2263
					GameConfig.CONSTRUCTION_SECONDS.GATE_CANNON, -- 2264
					1, -- 2265
					st.id -- 2266
				) end -- 2266
			) -- 2266
			return -- 2269
		end -- 2269
		if st.hp <= 0 then -- 2269
			hud:showToast(gateName .. "的门顶炮已被打塌，炮架站不住人；升级宗祠的士气能把气血带回来。", 2.8) -- 2272
			return -- 2273
		end -- 2273
		if cannon:isFull() then -- 2273
			hud:showToast( -- 2276
				((((gateName .. "门顶炮已有炮手 ") .. tostring(cannon.garrisonCount)) .. "/") .. tostring(cannon.garrisonCapacity)) .. "，一门炮只吃一名。", -- 2276
				2 -- 2278
			) -- 2278
			return -- 2280
		end -- 2280
		local pick = nil -- 2283
		local pickDist = 1000000000 -- 2284
		for ____, v in ipairs(villagers) do -- 2285
			do -- 2285
				if v.dead then -- 2285
					goto __continue382 -- 2286
				end -- 2286
				if v.role == "FARMER" or v.role == "SALT_WORKER" or v.role == "BUILDER" then -- 2286
					goto __continue382 -- 2287
				end -- 2287
				if v.garrisonTowerId == st.id then -- 2287
					goto __continue382 -- 2288
				end -- 2288
				local d = math.abs(v.x - st.x) -- 2289
				if d < pickDist then -- 2289
					pickDist = d -- 2291
					pick = v -- 2292
				end -- 2292
			end -- 2292
			::__continue382:: -- 2292
		end -- 2292
		if pick == nil then -- 2292
			hud:showToast("附近没有能上炮的壮丁（闲丁/乡兵/弓手/拳师），先去宗祠募丁。", 2.4) -- 2296
			return -- 2297
		end -- 2297
		if not cannon:assign(pick) then -- 2297
			hud:showToast("这名族丁上不去炮位（炮已塌或名额已满）。", 2) -- 2300
			return -- 2301
		end -- 2301
		addFloatingText("炮手登门", st.x, st.mountY + GameConfig.GATE_CANNON.topLocal + 20) -- 2303
		hud:showToast( -- 2304
			((((gateName .. "门顶炮就位：炮手 ") .. tostring(cannon.garrisonCount)) .. "/") .. tostring(cannon.garrisonCapacity)) .. "，有人才能开火。", -- 2304
			2.2 -- 2306
		) -- 2306
	end -- 2241
	local function handleInteract(optionIndex) -- 2310
		if optionIndex == nil then -- 2310
			optionIndex = 0 -- 2310
		end -- 2310
		if modalBlocking() then -- 2310
			return -- 2311
		end -- 2311
		local houseIdx = houseInRange() -- 2314
		if houseIdx >= 0 then -- 2314
			local house = gs.houses[houseIdx + 1] -- 2316
			if house.level >= GameConfig.HOUSE_MAX_LEVEL then -- 2316
				hud:showToast( -- 2318
					("民居已达最高等级，可住 " .. tostring(house.level * GameConfig.HOUSE_CAPACITY_PER_LEVEL)) .. " 人。", -- 2318
					2 -- 2318
				) -- 2318
				return -- 2319
			end -- 2319
			local key = "HOUSE:" .. tostring(house.index) -- 2321
			if gs:hasProject("HOUSE_UPGRADE", key) then -- 2321
				hud:showToast("这间民居正在施工中。", 2) -- 2323
				return -- 2324
			end -- 2324
			local cost = houseUpgradeCost(house.level) -- 2326
			local targetLevel = house.level + 1 -- 2327
			throwSilverBuild( -- 2329
				"HOUSE_UPGRADE", -- 2329
				key, -- 2329
				house.x, -- 2329
				cost, -- 2329
				house.level <= 0 and "起造民居" or "扩建民居", -- 2329
				function() return beginProject( -- 2329
					"HOUSE_UPGRADE", -- 2331
					"民居 Lv." .. tostring(targetLevel), -- 2332
					house.x, -- 2333
					GameConfig.CONSTRUCTION_SECONDS.HOUSE_UPGRADE, -- 2334
					targetLevel, -- 2335
					key -- 2336
				) end -- 2336
			) -- 2336
			return -- 2339
		end -- 2339
		local towerFocus = towerFocusAt(player.x) -- 2343
		if towerFocus ~= nil then -- 2343
			handleTowerInteract(towerFocus.id, optionIndex) -- 2345
			return -- 2346
		end -- 2346
		local landmark = player:findNearestLandmark() -- 2349
		if not landmark then -- 2349
			hud:showToast("请靠近宗祠、民居、水田、盐田、盐课司、内城水门、主城墙、东门或滩头后再交互", 2) -- 2351
			return -- 2352
		end -- 2352
		if landmark == "WEST_PIER" or landmark == "EAST_PIER" then -- 2352
			local side = landmark == "WEST_PIER" and "W" or "E" -- 2360
			local sideName = side == "W" and "西" or "东" -- 2361
			local pierX = GameConfig.MAP_LANDMARKS[landmark].x -- 2362
			if not gs:pierAlive(side) then -- 2362
				local cost = GameConfig.PIER.REPAIR_SILVER -- 2364
				if not gs:spendSilver(cost) then -- 2364
					hud:showToast( -- 2366
						((("修栈桥要 " .. tostring(cost)) .. " ") .. GameConfig.SILVER_NAME) .. "，库里不够。", -- 2366
						1.8 -- 2366
					) -- 2366
					return -- 2367
				end -- 2367
				gs:setPierHp( -- 2369
					side, -- 2369
					gs:pierHpOf(side) + GameConfig.PIER.REPAIR_AMOUNT -- 2369
				) -- 2369
				refreshEnvironmentVisuals() -- 2370
				playFx( -- 2371
					worldLayer, -- 2371
					"fx_levelup", -- 2371
					pierX, -- 2371
					GameConfig.GROUND_Y + 40, -- 2371
					0.6, -- 2371
					0.3, -- 2371
					20 -- 2371
				) -- 2371
				hud:showToast(sideName .. "岸栈桥复工：贼船又能靠岸（那一侧也会多运一船人上来）。", 2.6) -- 2372
			else -- 2372
				hud:showToast( -- 2377
					((("栈桥 " .. tostring(gs:pierHpOf(side))) .. "/") .. tostring(gs.pierMaxHp)) .. "。要拆它就对着桥出拳 [空格] 或麒麟步 [J]，别按 [E]。", -- 2377
					2 -- 2379
				) -- 2379
			end -- 2379
			return -- 2382
		end -- 2382
		if landmark == "ANCESTRAL_HALL" then -- 2382
			if optionIndex == 2 then -- 2382
				if gs.ancestralHallLevel >= GameConfig.ANCESTRAL_HALL_MAX_LEVEL then -- 2382
					hud:showToast("王氏宗祠已达最高等级！", 2) -- 2390
					return -- 2391
				end -- 2391
				local cost = GameConfig.ANCESTRAL_HALL_UPGRADE_BASE_COST * gs.ancestralHallLevel -- 2393
				if gs:hasProject("HALL_UPGRADE") then -- 2393
					hud:showToast("宗祠正在施工中，等候工匠完工。", 2) -- 2395
					return -- 2396
				end -- 2396
				local hallSeconds = GameConfig.CONSTRUCTION_SECONDS.HALL_UPGRADE * (1 + 0.2 * (gs.ancestralHallLevel - 1)) -- 2399
				throwSilverBuild( -- 2401
					"HALL_UPGRADE", -- 2401
					"HALL:UPGRADE", -- 2401
					GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, -- 2401
					cost, -- 2401
					"宗祠营建", -- 2401
					function() return beginProject( -- 2401
						"HALL_UPGRADE", -- 2403
						"宗祠 Lv." .. tostring(gs.ancestralHallLevel + 1), -- 2404
						GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, -- 2405
						hallSeconds, -- 2406
						gs.ancestralHallLevel + 1 -- 2407
					) end -- 2407
				) -- 2407
				return -- 2410
			end -- 2410
			if optionIndex == 1 then -- 2410
				local cost = GameConfig.ROLES.BUILDER.toolCost -- 2416
				throwSilver( -- 2417
					"TOOL:BUILDER", -- 2417
					GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, -- 2417
					cost, -- 2417
					"置办木锤", -- 2417
					function() -- 2417
						spawnTool(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, "BUILDER") -- 2418
						addFloatingText("置办【木锤】", GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, GameConfig.GROUND_Y + 80) -- 2419
					end -- 2417
				) -- 2417
				return -- 2421
			end -- 2421
			if gs.freeSlots <= 0 then -- 2421
				hud:showToast( -- 2425
					((("住不下了（住房 " .. tostring(gs.housingCapacity)) .. " / 口粮可养 ") .. tostring(gs.foodCapacity)) .. "），请投银起造民居或多种粮。", -- 2425
					2.6 -- 2427
				) -- 2427
				return -- 2429
			end -- 2429
			if #gs.recruits >= GameConfig.RECRUIT_MAX_PENDING then -- 2429
				hud:showToast("已有族人正在赶来报到的路上，稍候。", 2) -- 2432
				return -- 2433
			end -- 2433
			throwSilver( -- 2435
				"HALL:RECRUIT", -- 2436
				GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, -- 2437
				GameConfig.RECRUIT_VILLAGER_COST, -- 2438
				"招募族丁", -- 2439
				function() -- 2440
					gs:startRecruit() -- 2441
					hud:showToast( -- 2442
						("已递帖招揽族人，" .. __TS__NumberToFixed(GameConfig.RECRUIT_SECONDS, 0)) .. " 秒后到宗祠报到。", -- 2442
						2 -- 2444
					) -- 2444
				end -- 2440
			) -- 2440
		elseif landmark == "WEST_PADDY" or landmark == "EAST_PADDY" then -- 2440
			local lmX = GameConfig.MAP_LANDMARKS[landmark].x -- 2449
			if optionIndex == 1 then -- 2449
				startReclaim(landmark, lmX) -- 2451
				return -- 2452
			end -- 2452
			local cost = GameConfig.ROLES.FARMER.toolCost -- 2454
			throwSilver( -- 2455
				"TOOL:FARMER", -- 2455
				lmX, -- 2455
				cost, -- 2455
				"置办锄头", -- 2455
				function() -- 2455
					spawnTool(lmX, "FARMER") -- 2456
					addFloatingText("置办【锄头】", lmX, GameConfig.GROUND_Y + 80) -- 2457
				end -- 2455
			) -- 2455
		elseif landmark == "SALT_OFFICE" then -- 2455
			local officeX = GameConfig.MAP_LANDMARKS.SALT_OFFICE.x -- 2460
			local cost = GameConfig.ROLES.SALT_WORKER.toolCost -- 2461
			throwSilver( -- 2462
				"TOOL:SALT_WORKER", -- 2462
				officeX, -- 2462
				cost, -- 2462
				"置办盐铲", -- 2462
				function() -- 2462
					spawnTool(officeX, "SALT_WORKER") -- 2463
					addFloatingText("置办【盐铲】", officeX, GameConfig.GROUND_Y + 80) -- 2464
				end -- 2462
			) -- 2462
		elseif landmark == "INNER_GATE" then -- 2462
			if optionIndex == 0 then -- 2462
				if gs.innerGateHp <= 0 then -- 2462
					hud:showToast("内城水门已毁，需由筑城工匠修复后方可开关！", 2) -- 2473
					return -- 2474
				end -- 2474
				gs.innerGateOpen = not gs.innerGateOpen -- 2476
				soundSfx("gate_open") -- 2477
				pulseNode(innerGateArtNode, 0.06, 0.32) -- 2478
				playFx( -- 2479
					worldLayer, -- 2479
					"fx_arrow_hit", -- 2479
					GameConfig.MAP_LANDMARKS.INNER_GATE.x, -- 2479
					GameConfig.GROUND_Y + 42, -- 2479
					0.35, -- 2479
					0.55, -- 2479
					16 -- 2479
				) -- 2479
				hud:showToast(gs.innerGateOpen and "水门已开启，族丁可出城往西。西面贼兵也会直穿门洞。" or "水门已关闭，西墙挡贼：来敌得先砸开铁闸才能进口。", 2) -- 2480
				refreshEnvironmentVisuals() -- 2486
				return -- 2487
			end -- 2487
			if optionIndex == 1 then -- 2487
				if gs.innerGateLevel >= GameConfig.INNER_GATE_MAX_LEVEL then -- 2487
					hud:showToast("内城水门已达最高坚固等级！", 2) -- 2491
					return -- 2492
				end -- 2492
				if gs:hasProject("INNER_GATE_UPGRADE") then -- 2492
					hud:showToast("内城水门正在加固中。", 2) -- 2495
					return -- 2496
				end -- 2496
				throwSilverBuild( -- 2498
					"INNER_GATE_UPGRADE", -- 2499
					"GATE:INNER", -- 2500
					GameConfig.MAP_LANDMARKS.INNER_GATE.x, -- 2501
					GameConfig.INNER_GATE_UPGRADE_COST, -- 2502
					"内城水门加固", -- 2503
					function() return beginProject( -- 2504
						"INNER_GATE_UPGRADE", -- 2506
						"内城水门 Lv." .. tostring(gs.innerGateLevel + 1), -- 2507
						GameConfig.MAP_LANDMARKS.INNER_GATE.x, -- 2508
						GameConfig.CONSTRUCTION_SECONDS.INNER_GATE_UPGRADE, -- 2509
						gs.innerGateLevel + 1 -- 2510
					) end -- 2510
				) -- 2510
				return -- 2513
			end -- 2513
			if optionIndex == 2 then -- 2513
				local innerTower = __TS__ArrayFind( -- 2516
					towers, -- 2516
					function(____, t) return t.state.id == "INNER_TOWER" end -- 2516
				) -- 2516
				if not innerTower then -- 2516
					return -- 2517
				end -- 2517
				if not innerTower.state.unlocked then -- 2517
					local cost = innerTower.state.unlockCost -- 2521
					if gs:hasProject("TOWER_UNLOCK", "INNER_TOWER") then -- 2521
						hud:showToast("内城炮台正在施工中。", 2) -- 2523
						return -- 2524
					end -- 2524
					throwSilverBuild( -- 2526
						"TOWER_UNLOCK", -- 2526
						"TOWER:INNER_TOWER", -- 2526
						innerTower.state.x, -- 2526
						cost, -- 2526
						"内城炮台营建", -- 2526
						function() return beginProject( -- 2526
							"TOWER_UNLOCK", -- 2528
							"内城佛郎机炮台", -- 2529
							innerTower.state.x, -- 2530
							GameConfig.CONSTRUCTION_SECONDS.TOWER_UNLOCK, -- 2531
							1, -- 2532
							"INNER_TOWER" -- 2533
						) end -- 2533
					) -- 2533
				else -- 2533
					local cost = GameConfig.TOWER_STATS.CANNON.upgradeCost -- 2537
					if gs:hasProject("TOWER_UPGRADE", "INNER_TOWER") then -- 2537
						hud:showToast("炮台正在升级中。", 2) -- 2539
						return -- 2540
					end -- 2540
					throwSilverBuild( -- 2542
						"TOWER_UPGRADE", -- 2542
						"TOWER:INNER_TOWER", -- 2542
						innerTower.state.x, -- 2542
						cost, -- 2542
						"内城炮台升级", -- 2542
						function() return beginProject( -- 2542
							"TOWER_UPGRADE", -- 2544
							"内城炮台 Lv." .. tostring(innerTower.state.level + 1), -- 2545
							innerTower.state.x, -- 2546
							GameConfig.CONSTRUCTION_SECONDS.TOWER_UPGRADE, -- 2547
							innerTower.state.level + 1, -- 2548
							"INNER_TOWER" -- 2549
						) end -- 2549
					) -- 2549
				end -- 2549
				return -- 2553
			end -- 2553
		elseif landmark == "MAIN_WALL" then -- 2553
			local role = optionIndex == 2 and "ARCHER" or (optionIndex == 1 and "KUNG_FU" or "MILITIA") -- 2561
			local cfg = GameConfig.ROLES[role] -- 2562
			throwSilver( -- 2563
				"TOOL:" .. role, -- 2563
				GameConfig.MAP_LANDMARKS.MAIN_WALL.x, -- 2563
				cfg.toolCost, -- 2563
				"置办" .. cfg.toolName, -- 2563
				function() -- 2563
					spawnTool(GameConfig.MAP_LANDMARKS.MAIN_WALL.x, role) -- 2564
					addFloatingText(("置办【" .. cfg.toolName) .. "】", GameConfig.MAP_LANDMARKS.MAIN_WALL.x, GameConfig.GROUND_Y + 80) -- 2565
				end -- 2563
			) -- 2563
		elseif landmark == "EAST_GATE" then -- 2563
			if optionIndex == 2 then -- 2563
				handleGateCannon("EAST_GATE", "内门") -- 2574
				return -- 2575
			end -- 2575
			if optionIndex == 1 then -- 2575
				if gs.eastGateLevel >= GameConfig.EAST_GATE_MAX_LEVEL then -- 2575
					hud:showToast("东门瓮城已达最高坚固等级！", 2) -- 2579
					return -- 2580
				end -- 2580
				local cost = GameConfig.EAST_GATE_UPGRADE_BASE_COST * gs.eastGateLevel -- 2582
				if gs:hasProject("EAST_GATE_UPGRADE") then -- 2582
					hud:showToast("东门瓮城正在加固中。", 2) -- 2584
					return -- 2585
				end -- 2585
				local gateSeconds = GameConfig.CONSTRUCTION_SECONDS.EAST_GATE_UPGRADE * (1 + 0.15 * (gs.eastGateLevel - 1)) -- 2587
				throwSilverBuild( -- 2589
					"EAST_GATE_UPGRADE", -- 2589
					"GATE:EAST", -- 2589
					GameConfig.MAP_LANDMARKS.EAST_GATE.x, -- 2589
					cost, -- 2589
					"东门加固", -- 2589
					function() return beginProject( -- 2589
						"EAST_GATE_UPGRADE", -- 2591
						"东门 Lv." .. tostring(gs.eastGateLevel + 1), -- 2592
						GameConfig.MAP_LANDMARKS.EAST_GATE.x, -- 2593
						gateSeconds, -- 2594
						gs.eastGateLevel + 1 -- 2595
					) end -- 2595
				) -- 2595
				return -- 2598
			end -- 2598
			if gs.eastGateHp <= 0 then -- 2598
				hud:showToast("东门已毁，需由筑城工匠修复后方可开关！", 2) -- 2602
				return -- 2603
			end -- 2603
			gs.eastGateOpen = not gs.eastGateOpen -- 2605
			soundSfx("gate_open") -- 2606
			pulseNode(gateArtNode, 0.06, 0.32) -- 2607
			playFx( -- 2608
				worldLayer, -- 2608
				"fx_arrow_hit", -- 2608
				GameConfig.MAP_LANDMARKS.EAST_GATE.x, -- 2608
				GameConfig.GROUND_Y + 42, -- 2608
				0.35, -- 2608
				0.55, -- 2608
				16 -- 2608
			) -- 2608
			hud:showToast(gs.eastGateOpen and "东门已开启，族丁可出城拾荒。" or "东门已关闭，瓮城严阵以待！", 2) -- 2609
			refreshEnvironmentVisuals() -- 2610
		elseif landmark == "EAST_OUTER_GATE" then -- 2610
			if optionIndex == 2 then -- 2610
				handleGateCannon("EAST_OUTER_GATE", "外门") -- 2615
				return -- 2616
			end -- 2616
			if optionIndex == 1 then -- 2616
				if gs.outerGateLevel >= GameConfig.EAST_OUTER_GATE_MAX_LEVEL then -- 2616
					hud:showToast("外门已达最高坚固等级！", 2) -- 2620
					return -- 2621
				end -- 2621
				local cost = GameConfig.EAST_OUTER_GATE_UPGRADE_BASE_COST * gs.outerGateLevel -- 2623
				if gs:hasProject("OUTER_GATE_UPGRADE") then -- 2623
					hud:showToast("外门正在加固中。", 2) -- 2625
					return -- 2626
				end -- 2626
				local outerSeconds = GameConfig.CONSTRUCTION_SECONDS.OUTER_GATE_UPGRADE * (1 + 0.15 * (gs.outerGateLevel - 1)) -- 2628
				throwSilverBuild( -- 2630
					"OUTER_GATE_UPGRADE", -- 2630
					"GATE:OUTER", -- 2630
					GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x, -- 2630
					cost, -- 2630
					"外门加固", -- 2630
					function() return beginProject( -- 2630
						"OUTER_GATE_UPGRADE", -- 2632
						"外门 Lv." .. tostring(gs.outerGateLevel + 1), -- 2633
						GameConfig.MAP_LANDMARKS.EAST_OUTER_GATE.x, -- 2634
						outerSeconds, -- 2635
						gs.outerGateLevel + 1 -- 2636
					) end -- 2636
				) -- 2636
				return -- 2639
			end -- 2639
			if gs.outerGateHp <= 0 then -- 2639
				hud:showToast("外门已毁，需由筑城工匠修复后方可开关！", 2) -- 2643
				return -- 2644
			end -- 2644
			gs.outerGateOpen = not gs.outerGateOpen -- 2646
			soundSfx("gate_open") -- 2647
			refreshEnvironmentVisuals() -- 2648
			hud:showToast(gs.outerGateOpen and "外门已开启，瓮城放行。贼兵也会直接冲到内门跟前。" or "外门已关闭，贼兵得先砸开大门才能进口袋。", 2.4) -- 2650
		elseif landmark == "WEST_SALT_FLAT" or landmark == "EAST_SALT_FLAT" then -- 2650
			local lmX = GameConfig.MAP_LANDMARKS[landmark].x -- 2661
			if optionIndex == 1 then -- 2661
				startReclaim(landmark, lmX) -- 2663
				return -- 2664
			end -- 2664
			if optionIndex == 2 then -- 2664
				local trap = __TS__ArrayFind( -- 2669
					traps, -- 2669
					function(____, t) return t.homeLandmark == landmark end -- 2669
				) -- 2669
				if trap == nil then -- 2669
					hud:showToast("这一滩的鹿砦不在册（TRAP.SLOTS 少配了一处）。", 2.4) -- 2671
					return -- 2672
				end -- 2672
				local before = trap.snapshot -- 2674
				local rearmCost = GameConfig.TRAP.rearmCost -- 2675
				throwSilver( -- 2676
					"TRAP:" .. before.id, -- 2676
					before.x, -- 2676
					rearmCost, -- 2676
					"重布鹿砦", -- 2676
					function() -- 2676
						trap:rearm() -- 2677
						addFloatingText("滩头鹿砦已重布", before.x, GameConfig.GROUND_Y + 46) -- 2678
						soundSfx("upgrade") -- 2679
						hud:showToast( -- 2682
							before.broken and ((("鹿砦已重布：先前磨穿的 " .. tostring(before.wear)) .. "/") .. tostring(before.durability)) .. " 点补齐，尖木重新插满滩头。" or ((((((("鹿砦提前补强：原先已磨 " .. tostring(before.wear)) .. "/") .. tostring(before.durability)) .. " 点（本还能再磨 ") .. tostring(before.durability - before.wear)) .. " 人），现回满 ") .. tostring(before.durability)) .. " 点。", -- 2683
							3 -- 2686
						) -- 2686
					end -- 2676
				) -- 2676
				return -- 2689
			end -- 2689
			if optionIndex == 0 then -- 2689
				local toolCost = GameConfig.ROLES.SALT_WORKER.toolCost -- 2693
				throwSilver( -- 2694
					"TOOL:SALT_WORKER", -- 2694
					lmX, -- 2694
					toolCost, -- 2694
					"置办盐铲", -- 2694
					function() -- 2694
						spawnTool(lmX, "SALT_WORKER") -- 2695
						addFloatingText("置办【盐铲】", lmX, GameConfig.GROUND_Y + 80) -- 2696
					end -- 2694
				) -- 2694
				return -- 2698
			end -- 2698
			local saltCount = 0 -- 2701
			for ____, v in ipairs(villagers) do -- 2702
				if not v.dead and v.role == "SALT_WORKER" then -- 2702
					saltCount = saltCount + 1 -- 2703
				end -- 2703
			end -- 2703
			hud:showToast( -- 2705
				((("灶户 " .. tostring(saltCount)) .. " 名往来盐田背盐（每趟 ") .. tostring(GameConfig.SALT_FETCH.tripSilver)) .. " 银，田越熟出盐越多），天黑前务必召回！", -- 2705
				3 -- 2707
			) -- 2707
		elseif landmark == "EAST_COAST" or landmark == "WEST_COAST" then -- 2707
			hud:showToast("滩头：倭寇由此东西两面登岸，天亮后便会涌入城外。", 2.6) -- 2710
		end -- 2710
	end -- 2310
	local function rogueChooseImpl() -- 2717
	end -- 2717
	hud = __TS__New( -- 2719
		HudLayer, -- 2719
		{ -- 2719
			onSkipDay = function() -- 2720
				if not modalBlocking() and gs.phase == "DAY" then -- 2720
					startNightPhase() -- 2722
				end -- 2722
			end, -- 2720
			onInteract = function(____, optionIndex) return handleInteract(optionIndex) end, -- 2725
			onTowerInteract = function(____, towerId, optionIndex) return handleTowerInteract(towerId, optionIndex) end, -- 2726
			onLightAttack = function() return lightAttack() end, -- 2727
			onQilinStep = function() -- 2728
				if modalBlocking() then -- 2728
					return -- 2729
				end -- 2729
				local fromX = player.x -- 2730
				local res = player:triggerQilinStep(enemies) -- 2731
				if res.triggered then -- 2731
					addFloatingText("王家拳·麒麟步！", player.x, GameConfig.GROUND_Y + 108, 4294356309) -- 2733
					qilinAttack(fromX) -- 2734
				end -- 2734
			end, -- 2728
			onRally = function() -- 2737
				if modalBlocking() then -- 2737
					return -- 2738
				end -- 2738
				local res = player:triggerRally(villagers) -- 2739
				if res.triggered then -- 2739
					hud:showToast( -- 2741
						("鸣鼓集结！已召回/集结 " .. tostring(res.recalledCount)) .. " 名族丁。", -- 2741
						2 -- 2741
					) -- 2741
				end -- 2741
			end, -- 2737
			onBribe = function() return bribeNearestEnemy() end, -- 2744
			onVictoryModalConfirm = function() -- 2745
				waitingVictoryModal = false -- 2746
				syncRogueProbeGate() -- 2747
				gs.day = gs.day + 1 -- 2748
				gs.phase = "DAY" -- 2749
				gs.dayTimer = gs.dayDuration -- 2751
				gs.duskWarned = false -- 2752
				spawnDailyScavenges() -- 2753
				refreshEnvironmentVisuals() -- 2754
				soundBgm("day") -- 2755
			end, -- 2745
			onRogueChoose = function(____, id) return rogueChooseImpl(id) end -- 2758
		} -- 2758
	) -- 2758
	scene:addChild(hud.node) -- 2760
	local function closeRogueModal() -- 2763
		waitingRogueModal = false -- 2764
		hud:hideRogueModal() -- 2765
		syncRogueProbeGate() -- 2766
	end -- 2763
	--- 把欠下的升级选择摊成三选一。
	-- ⚠ 软锁防线（致命级）：弹面前先判候选是否为空。十张卡全叠满时 rollRogueOffer()
	--   返回空表，那时弹面就是一块点不动的死板 —— 直接把欠账清掉、念一句，不立面。
	local function openRogueModal() -- 2774
		if gs.roguePending <= 0 then -- 2774
			return -- 2775
		end -- 2775
		if #gs.rogueOffer == 0 then -- 2775
			gs:rollRogueOffer() -- 2776
		end -- 2776
		if #gs.rogueOffer == 0 then -- 2776
			gs.roguePending = 0 -- 2778
			closeRogueModal() -- 2779
			hud:showToast("强化已尽，此级无增益。", 2.6) -- 2780
			return -- 2781
		end -- 2781
		waitingRogueModal = true -- 2783
		hud:showRogueModal(gs.rogueOffer, gs.roguePending) -- 2784
		syncRogueProbeGate() -- 2785
	end -- 2774
	rogueChooseImpl = function(id) -- 2788
		if not waitingRogueModal then -- 2788
			return -- 2790
		end -- 2790
		if gs:chooseRogue(id) then -- 2790
			player:onRogueChanged() -- 2793
			local card = rogueCardById(id) -- 2794
			if card ~= nil then -- 2794
				hud:showToast( -- 2796
					(((("得强化「" .. card.name) .. "」×") .. tostring(gs:rogueStack(id))) .. " —— ") .. card.desc, -- 2796
					2.8 -- 2796
				) -- 2796
			end -- 2796
		end -- 2796
		if gs.roguePending > 0 and #gs.rogueOffer > 0 then -- 2796
			hud:showRogueModal(gs.rogueOffer, gs.roguePending) -- 2801
		else -- 2801
			if gs.roguePending > 0 then -- 2801
				gs.roguePending = 0 -- 2804
			end -- 2804
			closeRogueModal() -- 2805
		end -- 2805
	end -- 2788
	____exports.RogueProbe.live = true -- 2810
	____exports.RogueProbe.hud = hud -- 2811
	____exports.RogueProbe.player = player -- 2812
	____exports.RogueProbe.enemies = enemies -- 2813
	____exports.RogueProbe.openRogue = function() return openRogueModal() end -- 2814
	____exports.RogueProbe.closeRogue = function() return closeRogueModal() end -- 2815
	syncRogueProbeGate() -- 2816
	refreshEnvironmentVisuals() -- 2817
	soundBgm("day") -- 2818
	SceneManager:setRelayout(function() -- 2821
		worldLayer.anchor = Vec2(0, 0) -- 2822
		worldLayer.size = Size(GameConfig.MAP_WIDTH, Screen.height) -- 2823
		hud:relayout() -- 2824
		refreshEnvironmentVisuals() -- 2825
	end) -- 2821
	scene:schedule(function(dt) -- 2829
		local clampedDt = math.min(dt, 0.05) * GameConfig.GAME_SPEED -- 2832
		tickFx(clampedDt) -- 2833
		tickWater(clampedDt) -- 2834
		tickGate(dt) -- 2836
		if waitingVictoryModal then -- 2836
			local boss = findBoss(enemies) -- 2839
			hud:update( -- 2840
				clampedDt, -- 2841
				player:findNearestLandmark(), -- 2842
				#enemies, -- 2843
				boss ~= nil and boss.hp or 0, -- 2844
				boss ~= nil and boss.maxHp or 0, -- 2845
				boss ~= nil and GameConfig.ENEMIES.BOSS.name or "" -- 2846
			) -- 2846
			return false -- 2848
		end -- 2848
		if waitingRogueModal and #gs.rogueOffer == 0 then -- 2848
			gs.roguePending = 0 -- 2854
			closeRogueModal() -- 2855
			hud:showToast("强化已尽，此级无增益。", 2.4) -- 2856
		end -- 2856
		if waitingRogueModal then -- 2856
			local boss = findBoss(enemies) -- 2862
			hud:update( -- 2863
				clampedDt, -- 2864
				player:findNearestLandmark(), -- 2865
				#enemies, -- 2866
				boss ~= nil and boss.hp or 0, -- 2867
				boss ~= nil and boss.maxHp or 0, -- 2868
				boss ~= nil and GameConfig.ENEMIES.BOSS.name or "" -- 2869
			) -- 2869
			return false -- 2871
		end -- 2871
		local moveInput = 0 -- 2875
		if Keyboard:isKeyPressed("A") or Keyboard:isKeyPressed("Left") then -- 2875
			moveInput = moveInput - 1 -- 2876
		end -- 2876
		if Keyboard:isKeyPressed("D") or Keyboard:isKeyPressed("Right") then -- 2876
			moveInput = moveInput + 1 -- 2877
		end -- 2877
		if Keyboard:isKeyDown("E") then -- 2877
			handleInteract(0) -- 2879
		end -- 2879
		if Keyboard:isKeyPressed("Space") or Keyboard:isKeyPressed("L") then -- 2879
			lightAttack() -- 2881
		end -- 2881
		if Keyboard:isKeyDown("J") then -- 2881
			local fromX = player.x -- 2883
			local res = player:triggerQilinStep(enemies) -- 2884
			if res.triggered then -- 2884
				addFloatingText("王家拳·麒麟步！", player.x, GameConfig.GROUND_Y + 108, 4294356309) -- 2886
				qilinAttack(fromX) -- 2887
			end -- 2887
		end -- 2887
		if Keyboard:isKeyDown("K") then -- 2887
			local res = player:triggerRally(villagers) -- 2891
			if res.triggered then -- 2891
				hud:showToast( -- 2893
					("鸣鼓集结！已召回/集结 " .. tostring(res.recalledCount)) .. " 名族丁。", -- 2893
					2 -- 2893
				) -- 2893
			end -- 2893
		end -- 2893
		if Keyboard:isKeyDown("F") then -- 2893
			bribeNearestEnemy() -- 2896
		end -- 2896
		local nearestLandmark = player:update(clampedDt, moveInput) -- 2898
		playerMarkDraw:clear() -- 2900
		for ____, t in ipairs(towers) do -- 2902
			t:setNearby(math.abs(t.state.x - player.x) < 300) -- 2902
		end -- 2902
		revealFogAround({player.x}) -- 2905
		local halfView = Screen.width / 2 -- 2908
		local targetCamX = math.max( -- 2909
			halfView, -- 2910
			math.min(GameConfig.MAP_WIDTH - halfView, player.x) -- 2911
		) -- 2911
		cameraX = cameraX + (targetCamX - cameraX) * math.min(1, clampedDt * 8) -- 2913
		local scroll = GameConfig.SCREEN_WIDTH / 2 - cameraX -- 2914
		local offset = Screen.offsetX + scroll -- 2915
		worldLayer.x = offset -- 2916
		midLayer.x = Screen.offsetX + scroll * 0.55 -- 2917
		farLayer.x = Screen.offsetX + scroll * 0.25 -- 2918
		if gs.phase == "DAY" then -- 2918
			gs.dayTimer = gs.dayTimer - clampedDt -- 2922
			if not gs.duskWarned and gs.dayTimer <= GameConfig.DUSK_WARNING_TIME then -- 2922
				gs.duskWarned = true -- 2924
				hud:showToast(GameConfig.HISTORICAL_QUOTES.DUSK_WARNING, 4) -- 2925
			end -- 2925
			if gs.dayTimer <= 0 then -- 2925
				startNightPhase() -- 2928
			end -- 2928
		else -- 2928
			nightElapsed = nightElapsed + clampedDt -- 2931
			local remainingQueue = {} -- 2932
			for ____, item in ipairs(spawnQueue) do -- 2933
				if nightElapsed >= item.triggerTime then -- 2933
					local enemy = __TS__New(Enemy, item.enemyType, item.side == "E" and GameConfig.SPAWN_EAST_X or GameConfig.SPAWN_WEST_X, item.side) -- 2935
					enemies[#enemies + 1] = enemy -- 2940
					worldLayer:addChild(enemy.node) -- 2941
				else -- 2941
					remainingQueue[#remainingQueue + 1] = item -- 2943
				end -- 2943
			end -- 2943
			spawnQueue = remainingQueue -- 2946
			foodConsumeTimer = foodConsumeTimer + clampedDt -- 2949
			if foodConsumeTimer >= GameConfig.FOOD_CONSUME_INTERVAL then -- 2949
				foodConsumeTimer = foodConsumeTimer - GameConfig.FOOD_CONSUME_INTERVAL -- 2951
				local combatCount = gs:getRoleCount("MILITIA") + gs:getRoleCount("KUNG_FU") -- 2952
				if combatCount > 0 then -- 2952
					local wasLow = gs.isLowFood -- 2955
					gs:consumeFood(combatCount * GameConfig.FOOD_CONSUME_PER_COMBAT_UNIT) -- 2956
					if not wasLow and gs.isLowFood then -- 2956
						hud:showToast(GameConfig.HISTORICAL_QUOTES.LOW_FOOD_WARNING, 3.5) -- 2958
					end -- 2958
				end -- 2958
			end -- 2958
		end -- 2958
		for ____, item in ipairs(scavenges) do -- 2965
			do -- 2965
				if item.collected then -- 2965
					goto __continue517 -- 2966
				end -- 2966
				local pickerX = nil -- 2967
				if math.abs(player.x - item.x) <= 42 then -- 2967
					pickerX = player.x -- 2969
				else -- 2969
					for ____, v in ipairs(villagers) do -- 2971
						if not v.dead and math.abs(v.x - item.x) <= 36 then -- 2971
							pickerX = v.x -- 2973
							break -- 2974
						end -- 2974
					end -- 2974
				end -- 2974
				if pickerX ~= nil then -- 2974
					item.collected = true -- 2979
					item.node:removeFromParent() -- 2980
					if item.kind == "SALT" then -- 2980
						gs:addSilver(GameConfig.SCAVENGE_SALT_SILVER) -- 2982
						addFloatingText( -- 2983
							("+" .. tostring(GameConfig.SCAVENGE_SALT_SILVER)) .. " 白银", -- 2983
							item.x, -- 2983
							GameConfig.GROUND_Y + 60 -- 2983
						) -- 2983
					else -- 2983
						if gs.eastGateHp < gs.eastGateMaxHp then -- 2983
							gs.eastGateHp = math.min(gs.eastGateMaxHp, gs.eastGateHp + GameConfig.SCAVENGE_WOOD_REPAIR) -- 2986
						else -- 2986
							gs.ancestralHallHp = math.min(gs.ancestralHallMaxHp, gs.ancestralHallHp + GameConfig.SCAVENGE_WOOD_REPAIR) -- 2988
						end -- 2988
						addFloatingText( -- 2990
							("+" .. tostring(GameConfig.SCAVENGE_WOOD_REPAIR)) .. " 修复", -- 2990
							item.x, -- 2990
							GameConfig.GROUND_Y + 60, -- 2990
							4285059985 -- 2990
						) -- 2990
					end -- 2990
				end -- 2990
			end -- 2990
			::__continue517:: -- 2990
		end -- 2990
		for ____, p in ipairs(gs.projects) do -- 2996
			p.workers = 0 -- 2996
		end -- 2996
		for ____, v in ipairs(villagers) do -- 2997
			do -- 2997
				if v.dead or v.role ~= "BUILDER" then -- 2997
					goto __continue532 -- 2998
				end -- 2998
				local best = nil -- 2999
				local bestDist = GameConfig.BUILD_SITE_RADIUS -- 3000
				for ____, p in ipairs(gs.projects) do -- 3001
					local d = math.abs(p.x - v.x) -- 3002
					if d <= bestDist then -- 3002
						bestDist = d -- 3004
						best = p -- 3005
					end -- 3005
				end -- 3005
				if best ~= nil then -- 3005
					best.workers = best.workers + 1 -- 3008
				end -- 3008
			end -- 3008
			::__continue532:: -- 3008
		end -- 3008
		local finishedProjects = gs:tickProjects(clampedDt) -- 3010
		for ____, p in ipairs(finishedProjects) do -- 3011
			completeProject(p) -- 3011
		end -- 3011
		syncProjectViews(clampedDt) -- 3012
		for ____, v in ipairs(villagers) do -- 3015
			v:update( -- 3016
				clampedDt, -- 3016
				{ -- 3016
					phase = gs.phase, -- 3017
					dayTimer = gs.dayTimer, -- 3018
					enemies = enemies, -- 3019
					tools = tools, -- 3020
					projects = gs.projects, -- 3021
					playerInAura = function(____, vx) return player:isInAura(vx) end, -- 3022
					onProduceResource = function(____, kind, amount, vx) -- 3023
						addFloatingText( -- 3024
							kind == "FOOD" and ("+" .. tostring(amount)) .. " 粮" or ("+" .. tostring(amount)) .. " 银", -- 3025
							vx, -- 3026
							GameConfig.GROUND_Y + 72, -- 3027
							kind == "FOOD" and 4285059985 or 4294369374 -- 3028
						) -- 3028
						if kind == "SILVER" and amount >= GameConfig.SALT_FETCH.tripSilver then -- 3028
							addFloatingText(GameConfig.HISTORICAL_QUOTES.SALT_HAUL_ARRIVED, vx, GameConfig.GROUND_Y + 96, 4293060848) -- 3031
						end -- 3031
					end, -- 3023
					onRepairBuilding = function(____, amount, vx) -- 3039
						addFloatingText( -- 3040
							("+" .. tostring(amount)) .. " 修筑", -- 3040
							vx, -- 3040
							GameConfig.GROUND_Y + 72, -- 3040
							4284724205 -- 3040
						) -- 3040
					end, -- 3039
					onSaltGathered = function(____, vx) -- 3042
						addFloatingText("装满盐担", vx, GameConfig.GROUND_Y + 72, 4293060848) -- 3043
						playFx( -- 3044
							worldLayer, -- 3044
							"fx_recruit", -- 3044
							vx, -- 3044
							GameConfig.GROUND_Y + 46, -- 3044
							0.3, -- 3044
							0.3, -- 3044
							6 -- 3044
						) -- 3044
					end, -- 3042
					onCargoDropped = function(____, vx) -- 3046
						spawnScavenge(vx, "SALT") -- 3047
						addFloatingText("弃担逃命！", vx, GameConfig.GROUND_Y + 72, 4294738305) -- 3048
					end -- 3046
				} -- 3046
			) -- 3046
		end -- 3046
		local arrivedRecruits = gs:tickRecruits(clampedDt) -- 3054
		do -- 3054
			local i = 0 -- 3055
			while i < arrivedRecruits do -- 3055
				soundSfx("recruit") -- 3056
				spawnVillager(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x + 30, "IDLE") -- 3057
				addFloatingText("+1 族丁", GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, GameConfig.GROUND_Y + 120, 4288341684) -- 3058
				i = i + 1 -- 3055
			end -- 3055
		end -- 3055
		local bornFromHouses = gs:tickHouses(clampedDt) -- 3067
		for ____, born in ipairs(bornFromHouses) do -- 3068
			soundSfx("recruit") -- 3069
			spawnVillager(born.x, "IDLE") -- 3070
			addFloatingText("+1 族丁", born.x, GameConfig.GROUND_Y + 110, 4288341684) -- 3071
		end -- 3071
		do -- 3071
			local i = #villagers - 1 -- 3075
			while i >= 0 do -- 3075
				do -- 3075
					local v = villagers[i + 1] -- 3076
					if not v.dead then -- 3076
						goto __continue554 -- 3077
					end -- 3077
					if v.carrying then -- 3077
						spawnScavenge(v.x, "SALT") -- 3079
						addFloatingText(GameConfig.HISTORICAL_QUOTES.SALT_HAUL_LOST, v.x, GameConfig.GROUND_Y + 80, 4294738305) -- 3080
					end -- 3080
					__TS__ArraySplice(villagers, i, 1) -- 3087
				end -- 3087
				::__continue554:: -- 3087
				i = i - 1 -- 3075
			end -- 3075
		end -- 3075
		gs.villagers = __TS__ArrayMap( -- 3089
			villagers, -- 3089
			function(____, v) return { -- 3089
				id = v.id, -- 3090
				role = v.role, -- 3091
				hp = v.hp, -- 3092
				maxHp = v.maxHp, -- 3093
				x = v.x -- 3094
			} end -- 3094
		) -- 3094
		for ____, t in ipairs(towers) do -- 3097
			t:update(clampedDt, enemies) -- 3098
		end -- 3098
		for ____, trap in ipairs(traps) do -- 3106
			trap:tick(clampedDt, enemies) -- 3107
		end -- 3107
		for ____, e in ipairs(enemies) do -- 3110
			e:update(clampedDt, villagers) -- 3111
		end -- 3111
		for ____, e in ipairs(enemies) do -- 3117
			local reward = ____exports.settleEnemyDeath(e, player) -- 3118
			if reward.xp > 0 then -- 3118
				addFloatingText( -- 3120
					("+" .. tostring(reward.xp)) .. " 功", -- 3120
					e.x, -- 3120
					GameConfig.GROUND_Y + 92, -- 3120
					4288341684 -- 3120
				) -- 3120
			end -- 3120
			if reward.heal > 0 then -- 3120
				addFloatingText( -- 3123
					("+" .. tostring(reward.heal)) .. " 气血", -- 3123
					player.x, -- 3123
					GameConfig.GROUND_Y + 122, -- 3123
					4285059985 -- 3123
				) -- 3123
			end -- 3123
			if reward.silver > 0 then -- 3123
				addFloatingText( -- 3126
					(("+" .. tostring(reward.silver)) .. " ") .. GameConfig.SILVER_NAME, -- 3126
					player.x, -- 3126
					GameConfig.GROUND_Y + 106, -- 3126
					4294369374 -- 3126
				) -- 3126
			end -- 3126
			if reward.levels > 0 then -- 3126
				playFx( -- 3130
					worldLayer, -- 3130
					"fx_levelup", -- 3130
					player.x, -- 3130
					GameConfig.GROUND_Y + 110, -- 3130
					0.5, -- 3130
					0.3, -- 3130
					12 -- 3130
				) -- 3130
				hud:showToast( -- 3131
					((((GameConfig.PLAYER.name .. " 境界提升 · Lv.") .. tostring(gs.playerLevel)) .. "（+") .. tostring(reward.levels)) .. " 级，择一强化）", -- 3131
					2.6 -- 3133
				) -- 3133
				openRogueModal() -- 3135
			end -- 3135
		end -- 3135
		if #enemies == 0 then -- 3135
			____exports.clearKillLedger() -- 3139
		end -- 3139
		do -- 3139
			local i = #enemies - 1 -- 3141
			while i >= 0 do -- 3141
				if enemies[i + 1].escaped or enemies[i + 1].dead and enemies[i + 1].dying == 0 then -- 3141
					__TS__ArraySplice(enemies, i, 1) -- 3142
				end -- 3142
				i = i - 1 -- 3141
			end -- 3141
		end -- 3141
		do -- 3141
			local i = #silverThrows - 1 -- 3146
			while i >= 0 do -- 3146
				do -- 3146
					local bag = silverThrows[i + 1] -- 3147
					bag.t = bag.t + clampedDt / GameConfig.THROW_SECONDS -- 3148
					if bag.t >= 1 then -- 3148
						playFx( -- 3150
							worldLayer, -- 3150
							"fx_levelup", -- 3150
							bag.x1, -- 3150
							GameConfig.GROUND_Y + 38, -- 3150
							0.26, -- 3150
							0.2, -- 3150
							6 -- 3150
						) -- 3150
						bag.node:removeFromParent() -- 3151
						__TS__ArraySplice(silverThrows, i, 1) -- 3152
						goto __continue575 -- 3153
					end -- 3153
					bag.node.x = bag.x0 + (bag.x1 - bag.x0) * bag.t -- 3155
					bag.node.y = bag.y0 + (bag.y1 - bag.y0) * bag.t + math.sin(bag.t * math.pi) * 44 -- 3156
				end -- 3156
				::__continue575:: -- 3156
				i = i - 1 -- 3146
			end -- 3146
		end -- 3146
		do -- 3146
			local i = #silverRises - 1 -- 3161
			while i >= 0 do -- 3161
				local rise = silverRises[i + 1] -- 3162
				rise.t = rise.t + clampedDt / 0.7 -- 3163
				local k = math.min(1, rise.t) -- 3164
				local ease = 1 - (1 - k) * (1 - k) -- 3165
				rise.node.y = GameConfig.GROUND_Y + 38 + ease * 58 -- 3166
				rise.node.opacity = 1 - ease -- 3167
				rise.node.scaleX = 1 + ease * 0.35 -- 3168
				if k >= 1 then -- 3168
					rise.node:removeFromParent() -- 3170
					__TS__ArraySplice(silverRises, i, 1) -- 3171
				end -- 3171
				i = i - 1 -- 3161
			end -- 3161
		end -- 3161
		do -- 3161
			local i = #floatingTexts - 1 -- 3176
			while i >= 0 do -- 3176
				local ft = floatingTexts[i + 1] -- 3177
				ft.timer = ft.timer - clampedDt -- 3178
				local ____ft_label_9, ____y_10 = ft.label, "y" -- 3178
				____ft_label_9[____y_10] = ____ft_label_9[____y_10] + 28 * clampedDt -- 3179
				if ft.timer <= 0 then -- 3179
					ft.label:removeFromParent() -- 3181
					__TS__ArraySplice(floatingTexts, i, 1) -- 3182
				end -- 3182
				i = i - 1 -- 3176
			end -- 3176
		end -- 3176
		if gs.ancestralHallHp <= 0 then -- 3176
			gs.isVictory = false -- 3188
			SceneManager:start("GAMEOVER") -- 3189
			return true -- 3190
		end -- 3190
		if gs.phase == "NIGHT" and #spawnQueue == 0 and #enemies == 0 then -- 3190
			local wave = GameConfig.NIGHT_WAVES[gs.day] -- 3194
			gs.wavesCleared = gs.wavesCleared + 1 -- 3195
			soundSfx("drum_rally") -- 3196
			gs:addSilver(wave.rewardSilver) -- 3197
			if gs.day >= GameConfig.TOTAL_NIGHTS then -- 3197
				gs.isVictory = true -- 3200
				SceneManager:start("GAMEOVER") -- 3201
				return true -- 3202
			end -- 3202
			waitingVictoryModal = true -- 3205
			syncRogueProbeGate() -- 3206
			hud:showVictoryModal(wave) -- 3207
		end -- 3207
		local stragglers = 0 -- 3211
		local safeLineX = gs.phase == "NIGHT" and GameConfig.MAP_LANDMARKS.INNER_GATE.x or GameConfig.MAP_LANDMARKS.EAST_GATE.x -- 3212
		for ____, v in ipairs(villagers) do -- 3216
			if not v.dead and v.x > safeLineX then -- 3216
				stragglers = stragglers + 1 -- 3217
			end -- 3217
		end -- 3217
		if gs.phase == "DAY" and gs.dayTimer <= GameConfig.DUSK_RETURN_SECONDS and stragglers > 0 and curfewWarnedDay ~= gs.day then -- 3217
			curfewWarnedDay = gs.day -- 3225
			hud:showToast(GameConfig.HISTORICAL_QUOTES.CURFEW_WARNING, 3.4) -- 3226
		end -- 3226
		if DEBUG_SEED and not probeSeeded then -- 3226
			probeSeeded = true -- 3230
			gs.silver = 5000 -- 3231
			gs.food = 5000 -- 3232
			spawnVillager(4300, "SALT_WORKER") -- 3234
			spawnVillager(4520, "SALT_WORKER") -- 3235
			for ____, v in ipairs(villagers) do -- 3236
				if v.role == "SALT_WORKER" then -- 3236
					v.carrying = true -- 3238
					v:refreshVisual() -- 3239
				end -- 3239
			end -- 3239
			spawnVillager(GameConfig.MAP_LANDMARKS.INNER_GATE.x, "BUILDER") -- 3242
			gs.dayTimer = 8 -- 3243
		end -- 3243
		probeTimer = probeTimer - clampedDt -- 3245
		if DEBUG_PROBE and probeTimer <= 0 then -- 3245
			probeTimer = 1 -- 3247
			local sw = __TS__ArrayMap( -- 3248
				__TS__ArrayFilter( -- 3248
					villagers, -- 3248
					function(____, v) return v.role == "SALT_WORKER" end -- 3249
				), -- 3249
				function(____, v) return tostring(math.floor(v.x + 0.5)) .. (v.carrying and "c" or "") end -- 3250
			) -- 3250
			local bd = #__TS__ArrayFilter( -- 3251
				villagers, -- 3251
				function(____, v) return v.role == "BUILDER" end -- 3251
			) -- 3251
			print((((((((((((((((((((((((((((((((((("PROBE d=" .. tostring(gs.day)) .. " ph=") .. gs.phase) .. " t=") .. __TS__NumberToFixed(gs.dayTimer, 1)) .. " pop=") .. tostring(gs.populationCount)) .. " sw=[") .. table.concat(sw, ",")) .. "] builders=") .. tostring(bd)) .. " proj=") .. tostring(#gs.projects)) .. " rec=") .. tostring(#gs.recruits)) .. " straggle=") .. tostring(stragglers)) .. " enemy=") .. tostring(#enemies)) .. " salv=") .. tostring(#scavenges)) .. " hall=") .. tostring(gs.ancestralHallLevel)) .. " mor=") .. tostring(math.floor(gs.moraleBonus * 100 + 0.5))) .. "/") .. tostring(math.floor(gs.moraleHpBonus * 100 + 0.5))) .. " hpop=") .. tostring(gs.housingCapacity)) .. "/") .. tostring(gs.foodCapacity)) .. " houseLv=[") .. table.concat( -- 3252
				__TS__ArrayMap( -- 3257
					gs.houses, -- 3257
					function(____, h) return h.level end -- 3258
				), -- 3258
				"," -- 3259
			)) .. "] don=") .. donationSummary()) -- 3259
		end -- 3259
		local nightBoss = findBoss(enemies) -- 3263
		hud:update( -- 3264
			clampedDt, -- 3265
			nearestLandmark, -- 3266
			#enemies, -- 3267
			nightBoss ~= nil and nightBoss.hp or 0, -- 3268
			nightBoss ~= nil and nightBoss.maxHp or 0, -- 3269
			nightBoss ~= nil and GameConfig.ENEMIES.BOSS.name or "", -- 3270
			{ -- 3271
				projects = __TS__ArrayMap( -- 3272
					gs.projects, -- 3272
					function(____, p) return { -- 3272
						label = p.label, -- 3273
						pct = 1 - p.remain / math.max(0.001, p.total), -- 3274
						workers = p.workers -- 3275
					} end -- 3275
				), -- 3275
				recruitRemain = #gs.recruits > 0 and gs.recruits[1].remain or 0, -- 3277
				stragglers = stragglers, -- 3278
				housing = gs.housingCapacity, -- 3279
				emptyLots = #__TS__ArrayFilter( -- 3280
					gs.houses, -- 3280
					function(____, h) return h.level <= 0 end -- 3280
				), -- 3280
				houseSpawn = gs.freeSlots > 0 and gs.houseSpawnProgress or 0, -- 3281
				donation = donationSummary() -- 3282
			}, -- 3282
			towerFocusAt(player.x), -- 3284
			houseFocusAt() -- 3285
		) -- 3285
		return false -- 3287
	end) -- 2829
	return scene -- 3290
end -- 213
return ____exports -- 213
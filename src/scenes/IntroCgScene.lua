-- [ts]: IntroCgScene.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__StringCharCodeAt = ____lualib.__TS__StringCharCodeAt -- 1
local __TS__StringSubstring = ____lualib.__TS__StringSubstring -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Color = ____Dora.Color -- 1
local DrawNode = ____Dora.DrawNode -- 1
local Label = ____Dora.Label -- 1
local Node = ____Dora.Node -- 1
local Size = ____Dora.Size -- 1
local Vec2 = ____Dora.Vec2 -- 1
local ____SceneManager = require("src.scenes.SceneManager") -- 2
local SceneManager = ____SceneManager.SceneManager -- 2
local ____Screen = require("src.config.Screen") -- 3
local Screen = ____Screen.Screen -- 3
local ____Assets = require("src.config.Assets") -- 4
local artSize = ____Assets.artSize -- 4
local artStretch = ____Assets.artStretch -- 4
local ____HudLayer = require("src.ui.HudLayer") -- 5
local createButton = ____HudLayer.createButton -- 5
local ____Sound = require("src.audio.Sound") -- 6
local soundBgm = ____Sound.soundBgm -- 6
local soundSfx = ____Sound.soundSfx -- 6
local CG_BEATS = {{ -- 25
	artId = "cg_01", -- 27
	seal = "壹", -- 28
	era = "明嘉靖三十七年（1558）春", -- 29
	title = "东海焚烟 · 先烈捐躯", -- 30
	caption = "嘉靖三十七年，倭寇屡犯温州永嘉场，沿海烽烟四起。\n族长王沛殉国梅头，乡贤王德血战金岙捐躯，英桥悲愤满城。", -- 31
	duration = 6.8, -- 32
	bgm = "night", -- 33
	sfxAt = {{t = 0.25, id = "wave_horn"}, {t = 2.3, id = "sword_slash"}}, -- 34
	scale0 = 1, -- 38
	scale1 = 1.07, -- 39
	dx0 = 20, -- 40
	dx1 = -20, -- 41
	dy0 = -6, -- 42
	dy1 = 6 -- 43
}, { -- 43
	artId = "cg_02", -- 46
	seal = "贰", -- 47
	era = "明嘉靖三十七年夏", -- 48
	title = "辍试归乡 · 散财七千金", -- 49
	caption = "王叔果上《请筑堡疏》请建御倭石城；\n弟王叔杲毅然辍试归乡，散尽家财七千余金，亲自主持筑堡大计。", -- 50
	duration = 6.8, -- 51
	bgm = "title", -- 52
	sfxAt = {{t = 0.35, id = "drum_rally"}}, -- 53
	scale0 = 1.02, -- 56
	scale1 = 1.09, -- 57
	dx0 = -12, -- 58
	dx1 = 12, -- 59
	dy0 = -10, -- 60
	dy1 = 10 -- 61
}, { -- 61
	artId = "cg_03", -- 64
	seal = "叁", -- 65
	era = "嘉靖三十七年夏 — 三十八年春", -- 66
	title = "十八号包干 · 十一月成城", -- 67
	caption = "全族立「十八号分段包干制」，寒暑不辍、众志成城；\n仅用十一个月依大罗山筑起石堡，设四城门、四水门、十二敌台。", -- 68
	duration = 6.8, -- 69
	bgm = "day", -- 70
	sfxAt = {{t = 0.4, id = "build_hammer"}, {t = 2, id = "build_hammer"}, {t = 3.6, id = "build_hammer"}, {t = 5, id = "upgrade"}}, -- 71
	scale0 = 1.05, -- 77
	scale1 = 1.05, -- 78
	dx0 = -32, -- 79
	dx1 = 32, -- 80
	dy0 = 0, -- 81
	dy1 = 0 -- 82
}, { -- 82
	artId = "cg_04", -- 85
	seal = "肆", -- 86
	era = "嘉靖三十八年（1559）· 战幕将启", -- 87
	title = "环海楼立 · 铁血永昌", -- 88
	caption = "内迁盐课司、辟田自给，东踞环海楼瓮城扼守东海要冲。\n今夜倭潮再临——请君执掌永昌堡，亲手续写「八挫倭锋」！", -- 89
	duration = 6.8, -- 90
	bgm = "night", -- 91
	sfxAt = {{t = 0.5, id = "cannon_fire"}, {t = 2.9, id = "wave_horn"}}, -- 92
	scale0 = 1, -- 96
	scale1 = 1.08, -- 97
	dx0 = 0, -- 98
	dx1 = 0, -- 99
	dy0 = 14, -- 100
	dy1 = -14 -- 101
}} -- 101
local nextAfterCg = "GAME" -- 105
local playedOnce = false -- 106
function ____exports.setIntroCgNext(nextScene) -- 108
	nextAfterCg = nextScene -- 109
end -- 108
function ____exports.hasPlayedIntroCg() -- 112
	return playedOnce -- 113
end -- 112
function ____exports.markIntroCgPlayed() -- 116
	playedOnce = true -- 117
end -- 116
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 120
	local verts = { -- 129
		Vec2(x, y), -- 129
		Vec2(x + w, y), -- 129
		Vec2(x + w, y + h), -- 129
		Vec2(x, y + h) -- 129
	} -- 129
	if borderColor ~= nil then -- 129
		draw:drawPolygon( -- 131
			verts, -- 131
			Color(fillColor), -- 131
			1.5, -- 131
			Color(borderColor) -- 131
		) -- 131
	else -- 131
		draw:drawPolygon( -- 133
			verts, -- 133
			Color(fillColor) -- 133
		) -- 133
	end -- 133
end -- 120
--- Precompute byte end offsets for every UTF-8 codepoint so TSTL substring slices cleanly.
local function utf8Boundaries(s) -- 138
	local ends = {} -- 139
	local i = 0 -- 140
	while i < #s do -- 140
		local b = __TS__StringCharCodeAt(s, i) -- 142
		local step = 1 -- 143
		if b >= 240 then -- 143
			step = 4 -- 144
		elseif b >= 224 then -- 144
			step = 3 -- 145
		elseif b >= 192 then -- 145
			step = 2 -- 146
		end -- 146
		i = i + step -- 147
		if i > #s then -- 147
			i = #s -- 148
		end -- 148
		ends[#ends + 1] = i -- 149
	end -- 149
	return ends -- 151
end -- 138
local function clamp01(v) -- 154
	return v < 0 and 0 or (v > 1 and 1 or v) -- 155
end -- 154
--- Real-history 4-act Ming Dynasty Yongchang Fortress Opening CG (~27s total).
function ____exports.IntroCgScene() -- 161
	local scene = Node() -- 162
	Screen:attachUi(scene) -- 163
	local W = Screen.uiWidth -- 165
	local H = Screen.uiHeight -- 166
	local boxX = Screen.uiBoxX -- 167
	local boxW = Screen.uiBoxW -- 168
	local boxY = Screen.uiBoxY -- 169
	local boxH = Screen.uiBoxH -- 170
	local centerX = Screen.uiBoxCenterX -- 171
	local topBarH = math.max(66, boxY + 66) -- 173
	local botBarH = math.max(154, boxY + 154) -- 174
	local baseBg = DrawNode() -- 177
	drawRect( -- 178
		baseBg, -- 178
		0, -- 178
		0, -- 178
		W, -- 178
		H, -- 178
		4278520080 -- 178
	) -- 178
	scene:addChild(baseBg) -- 179
	local imgLayer = Node() -- 182
	imgLayer.x = W / 2 -- 183
	imgLayer.y = H / 2 -- 184
	scene:addChild(imgLayer) -- 185
	local bars = DrawNode() -- 188
	drawRect( -- 189
		bars, -- 189
		0, -- 189
		H - topBarH, -- 189
		W, -- 189
		topBarH, -- 189
		3993439510 -- 189
	) -- 189
	drawRect( -- 190
		bars, -- 190
		0, -- 190
		H - topBarH, -- 190
		W, -- 190
		2, -- 190
		2296424779 -- 190
	) -- 190
	drawRect( -- 191
		bars, -- 191
		0, -- 191
		0, -- 191
		W, -- 191
		botBarH, -- 191
		4060548374 -- 191
	) -- 191
	drawRect( -- 192
		bars, -- 192
		0, -- 192
		botBarH - 2, -- 192
		W, -- 192
		2, -- 192
		2581637451 -- 192
	) -- 192
	scene:addChild(bars) -- 193
	local topPadX = boxX + 44 -- 196
	local sealY = H - topBarH + 14 -- 197
	local sealBox = DrawNode() -- 198
	drawRect( -- 199
		sealBox, -- 199
		topPadX, -- 199
		sealY, -- 199
		38, -- 199
		38, -- 199
		4291377972, -- 199
		4294423198 -- 199
	) -- 199
	scene:addChild(sealBox) -- 200
	local sealLbl = Label("sarasa-mono-sc-regular", 21) -- 202
	sealLbl.anchor = Vec2(0.5, 0.5) -- 203
	sealLbl.x = topPadX + 19 -- 204
	sealLbl.y = sealY + 19 -- 205
	sealLbl.color = Color(4294964966) -- 206
	scene:addChild(sealLbl) -- 207
	local eraLbl = Label("sarasa-mono-sc-regular", 13) -- 209
	eraLbl.anchor = Vec2(0, 0.5) -- 210
	eraLbl.x = topPadX + 52 -- 211
	eraLbl.y = sealY + 29 -- 212
	eraLbl.color = Color(4292913483) -- 213
	scene:addChild(eraLbl) -- 214
	local beatTitleLbl = Label("sarasa-mono-sc-regular", 20) -- 216
	beatTitleLbl.anchor = Vec2(0, 0.5) -- 217
	beatTitleLbl.x = topPadX + 52 -- 218
	beatTitleLbl.y = sealY + 9 -- 219
	beatTitleLbl.color = Color(4294964966) -- 220
	scene:addChild(beatTitleLbl) -- 221
	local dotsDraw = DrawNode() -- 224
	scene:addChild(dotsDraw) -- 225
	local captionLbl = Label("sarasa-mono-sc-regular", 21) -- 228
	captionLbl.anchor = Vec2(0.5, 1) -- 229
	captionLbl.x = centerX -- 230
	captionLbl.y = botBarH - 24 -- 231
	captionLbl.textWidth = math.min(980, boxW - 100) -- 232
	captionLbl.color = Color(4294307810) -- 233
	scene:addChild(captionLbl) -- 234
	local hintLbl = Label("sarasa-mono-sc-regular", 13) -- 236
	hintLbl.anchor = Vec2(0, 0.5) -- 237
	hintLbl.x = boxX + 36 -- 238
	hintLbl.y = math.max(22, boxY + 22) -- 239
	hintLbl.text = "点击画面 / [空格] 下一幕" -- 240
	hintLbl.color = Color(4288590020) -- 241
	scene:addChild(hintLbl) -- 242
	local tapArea = Node() -- 245
	tapArea.size = Size(W, H) -- 246
	tapArea.anchor = Vec2(0, 0) -- 247
	tapArea.touchEnabled = true -- 248
	scene:addChild(tapArea) -- 249
	local finished = false -- 251
	local function finishCg() -- 252
		if finished then -- 252
			return -- 253
		end -- 253
		finished = true -- 254
		playedOnce = true -- 255
		local dest = nextAfterCg -- 256
		nextAfterCg = "GAME" -- 257
		SceneManager:start(dest) -- 258
	end -- 252
	local skipBtn = createButton( -- 261
		"跳过序章 [ESC]", -- 261
		168, -- 261
		38, -- 261
		4281153352, -- 261
		finishCg, -- 261
		15 -- 261
	) -- 261
	skipBtn.x = boxX + boxW - 204 -- 262
	skipBtn.y = math.max(12, boxY + 12) -- 263
	scene:addChild(skipBtn) -- 264
	local curtain = DrawNode() -- 267
	drawRect( -- 268
		curtain, -- 268
		0, -- 268
		0, -- 268
		W, -- 268
		H, -- 268
		4278190080 -- 268
	) -- 268
	scene:addChild(curtain) -- 269
	local beatIdx = -1 -- 271
	local beatTime = 0 -- 272
	local currentEnds = {} -- 273
	local currentCaption = "" -- 274
	local sfxFired = {} -- 275
	local activeSprite = nil -- 276
	local coverW = W -- 277
	local coverH = H -- 278
	local function drawDots(active) -- 280
		dotsDraw:clear() -- 281
		local rX = boxX + boxW - 120 -- 282
		local rY = H - topBarH + 33 -- 283
		do -- 283
			local i = 0 -- 284
			while i < #CG_BEATS do -- 284
				local dx = rX + i * 22 -- 285
				local on = i == active -- 286
				drawRect( -- 287
					dotsDraw, -- 287
					dx, -- 287
					rY - 4, -- 287
					on and 14 or 8, -- 287
					8, -- 287
					on and 4292913483 or 4283061608 -- 287
				) -- 287
				i = i + 1 -- 284
			end -- 284
		end -- 284
	end -- 280
	local function enterBeat(idx) -- 291
		if idx >= #CG_BEATS then -- 291
			finishCg() -- 293
			return -- 294
		end -- 294
		beatIdx = idx -- 296
		beatTime = 0 -- 297
		local b = CG_BEATS[idx + 1] -- 298
		sfxFired = {} -- 299
		do -- 299
			local i = 0 -- 300
			while i < #b.sfxAt do -- 300
				sfxFired[#sfxFired + 1] = false -- 300
				i = i + 1 -- 300
			end -- 300
		end -- 300
		sealLbl.text = b.seal -- 302
		eraLbl.text = b.era -- 303
		beatTitleLbl.text = b.title -- 304
		currentCaption = b.caption -- 305
		currentEnds = utf8Boundaries(currentCaption) -- 306
		captionLbl.text = "" -- 307
		drawDots(idx) -- 308
		imgLayer:removeAllChildren() -- 310
		local baseSize = artSize(b.artId) -- 311
		local bw = baseSize ~= nil and baseSize.width > 0 and baseSize.width or 1280 -- 312
		local bh = baseSize ~= nil and baseSize.height > 0 and baseSize.height or 720 -- 313
		local midH = math.max(240, H - topBarH - botBarH + 40) -- 314
		local sc = math.max(W / bw, midH / bh) -- 315
		coverW = bw * sc -- 316
		coverH = bh * sc -- 317
		activeSprite = artStretch(b.artId, coverW, coverH) -- 318
		if activeSprite ~= nil then -- 318
			activeSprite.anchor = Vec2(0.5, 0.5) -- 320
			activeSprite.x = 0 -- 321
			activeSprite.y = (botBarH - topBarH) / 2 -- 322
			imgLayer:addChild(activeSprite) -- 323
		end -- 323
		soundBgm(b.bgm) -- 325
	end -- 291
	local function advanceAction() -- 328
		if beatIdx < 0 or finished then -- 328
			return -- 329
		end -- 329
		local b = CG_BEATS[beatIdx + 1] -- 330
		local typeSpeed = 16 -- 332
		local revealEnd = #currentEnds / typeSpeed -- 333
		if beatTime < revealEnd - 0.15 then -- 333
			beatTime = revealEnd -- 335
			captionLbl.text = currentCaption -- 336
		else -- 336
			enterBeat(beatIdx + 1) -- 338
		end -- 338
	end -- 328
	tapArea:onTapEnded(function() -- 342
		soundSfx("ui_click") -- 343
		advanceAction() -- 344
	end) -- 342
	scene:onKeyDown(function(key) -- 347
		if key == "Escape" then -- 347
			finishCg() -- 349
		elseif key == "Space" or key == "Return" or key == "Right" then -- 349
			soundSfx("ui_click") -- 351
			advanceAction() -- 352
		end -- 352
	end) -- 347
	enterBeat(0) -- 356
	scene:schedule(function(dt) -- 358
		if finished or beatIdx < 0 then -- 358
			return false -- 359
		end -- 359
		local step = dt > 0.1 and 0.1 or dt -- 360
		beatTime = beatTime + step -- 361
		local b = CG_BEATS[beatIdx + 1] -- 362
		local p = clamp01(beatTime / b.duration) -- 363
		if activeSprite ~= nil then -- 363
			local s = b.scale0 + (b.scale1 - b.scale0) * p -- 367
			activeSprite.scaleX = s -- 368
			activeSprite.scaleY = s -- 369
			activeSprite.x = b.dx0 + (b.dx1 - b.dx0) * p -- 370
			activeSprite.y = (botBarH - topBarH) / 2 + b.dy0 + (b.dy1 - b.dy0) * p -- 371
		end -- 371
		do -- 371
			local i = 0 -- 375
			while i < #b.sfxAt do -- 375
				if not sfxFired[i + 1] and beatTime >= b.sfxAt[i + 1].t then -- 375
					sfxFired[i + 1] = true -- 377
					soundSfx(b.sfxAt[i + 1].id) -- 378
				end -- 378
				i = i + 1 -- 375
			end -- 375
		end -- 375
		local nChars = math.min( -- 383
			#currentEnds, -- 383
			math.floor(beatTime * 16) -- 383
		) -- 383
		captionLbl.text = nChars <= 0 and "" or __TS__StringSubstring(currentCaption, 0, currentEnds[nChars]) -- 384
		local fadeIn = clamp01(1 - beatTime / 0.65) -- 387
		local fadeOut = clamp01((beatTime - (b.duration - 0.55)) / 0.55) -- 388
		curtain.opacity = math.max(fadeIn, fadeOut) -- 389
		if beatTime >= b.duration then -- 389
			enterBeat(beatIdx + 1) -- 392
		end -- 392
		return false -- 394
	end) -- 358
	return scene -- 397
end -- 161
return ____exports -- 161
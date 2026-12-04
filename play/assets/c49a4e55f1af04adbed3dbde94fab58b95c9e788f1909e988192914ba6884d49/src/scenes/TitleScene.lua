-- [ts]: TitleScene.ts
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
local ____GameConfig = require("src.config.GameConfig") -- 3
local DEFAULT_DIFFICULTY = ____GameConfig.DEFAULT_DIFFICULTY -- 4
local DIFFICULTY_ORDER = ____GameConfig.DIFFICULTY_ORDER -- 5
local GameConfig = ____GameConfig.GameConfig -- 7
local difficultyProfile = ____GameConfig.difficultyProfile -- 8
local ____GameState = require("src.config.GameState") -- 10
local GameState = ____GameState.GameState -- 10
local ____Screen = require("src.config.Screen") -- 11
local Screen = ____Screen.Screen -- 11
local ____Assets = require("src.config.Assets") -- 12
local artAt = ____Assets.artAt -- 12
local artStretch = ____Assets.artStretch -- 12
local ____HudLayer = require("src.ui.HudLayer") -- 13
local createButton = ____HudLayer.createButton -- 13
local ____Sound = require("src.audio.Sound") -- 14
local soundBgm = ____Sound.soundBgm -- 14
local soundSfx = ____Sound.soundSfx -- 14
local ____IntroCgScene = require("src.scenes.IntroCgScene") -- 15
local hasPlayedIntroCg = ____IntroCgScene.hasPlayedIntroCg -- 15
local markIntroCgPlayed = ____IntroCgScene.markIntroCgPlayed -- 15
local setIntroCgNext = ____IntroCgScene.setIntroCgNext -- 15
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 17
	local verts = { -- 26
		Vec2(x, y), -- 26
		Vec2(x + w, y), -- 26
		Vec2(x + w, y + h), -- 26
		Vec2(x, y + h) -- 26
	} -- 26
	if borderColor ~= nil then -- 26
		draw:drawPolygon( -- 28
			verts, -- 28
			Color(fillColor), -- 28
			1.5, -- 28
			Color(borderColor) -- 28
		) -- 28
	else -- 28
		draw:drawPolygon( -- 30
			verts, -- 30
			Color(fillColor) -- 30
		) -- 30
	end -- 30
end -- 17
--- 此刻选中的档（默认 = DEFAULT_DIFFICULTY，也就是 HARD）
local diffSelected = DEFAULT_DIFFICULTY -- 67
--- 最近一次布局的两张卡矩形，顺序与 DIFFICULTY_ORDER 一致
local diffCards = {} -- 69
--- 最近一次布局的摘要行矩形
local diffSummary = { -- 71
	x = 0, -- 71
	y = 0, -- 71
	w = 0, -- 71
	h = 0, -- 71
	text = "" -- 71
} -- 71
--- 最近一次布局的卡面刷新回调（换选中档时重画底板 / 描边 / 前缀 / 摘要行）
local diffPaint = nil -- 73
--- 「本局口径」摘要文案。数字一律取自 difficultyProfile()，UI 里绝不写死，
-- 所以日后调 INITIAL_SILVER / DAY_DURATION 或添第三档，这行自动跟上。
-- 尾巴那句「倭寇波次与敌军压力两档共用」是主控写进配置注释的既定口径：
-- 普通档只放宽两根旋钮，**不软化敌军**，UI 不许暗示普通档更软。
function ____exports.titleDifficultySummaryText(id) -- 81
	local profile = difficultyProfile(id) -- 82
	return ((("本局：起手银 " .. tostring(profile.initialSilver)) .. " 两 · 白昼 ") .. tostring(profile.dayDuration)) .. " 秒 · 倭寇波次与敌军压力两档共用" -- 83
end -- 81
--- 探针出口：当前选中的难度档（直接给语义值，不让探针去读颜色猜）
function ____exports.titleProbeSelected() -- 87
	return diffSelected -- 88
end -- 87
--- 探针出口：两张卡的矩形，顺序与 DIFFICULTY_ORDER 一致
function ____exports.titleProbeCards() -- 92
	return diffCards -- 93
end -- 92
--- 探针出口：摘要行的矩形与当前文案
function ____exports.titleProbeSummary() -- 97
	return { -- 98
		x = diffSummary.x, -- 99
		y = diffSummary.y, -- 100
		w = diffSummary.w, -- 101
		h = diffSummary.h, -- 102
		text = ____exports.titleDifficultySummaryText(diffSelected) -- 103
	} -- 103
end -- 97
--- 在 DIFFICULTY_ORDER 上环形挪一格（键盘 ← / → 用）
local function shiftDifficulty(delta) -- 108
	local order = DIFFICULTY_ORDER -- 109
	local n = #order -- 110
	if n == 0 then -- 110
		return diffSelected -- 111
	end -- 111
	local idx = 0 -- 112
	do -- 112
		local i = 0 -- 113
		while i < n do -- 113
			if order[i + 1] == diffSelected then -- 113
				idx = i -- 114
			end -- 114
			i = i + 1 -- 113
		end -- 113
	end -- 113
	return order[((idx + delta) % n + n) % n + 1] -- 116
end -- 108
--- 选档：只改标题面状态（卡面底色 / 描边 / 前缀 + 摘要行），**不碰 GameState**。
-- 真正落局在点「开始筑堡抗倭」那一刻，所以来回换档不会写脏银钱与白昼。
-- 鼠标点卡、键盘 ← / →、运行时探针走的都是这一条路径（不复制逻辑，免得两边漂移）。
function ____exports.titlePickDifficulty(id) -- 124
	diffSelected = id -- 125
	if diffPaint ~= nil then -- 125
		diffPaint(id) -- 126
	end -- 126
end -- 124
--- 「开始筑堡抗倭」的前半段：setDifficulty → reset（顺序按主控契约；
-- reset 也从当前难度派生，两边幂等）。SceneManager.start('GAME') 留给调用方，
-- 探针可以只跑这一段来验「难度真落到局内」而不必把 TITLE 拆掉。
function ____exports.titleBeginRun() -- 134
	GameState.instance:setDifficulty(diffSelected) -- 135
	GameState.instance:reset() -- 136
end -- 134
--- 主菜单场景：水墨背景、标题、难度选择区、《永昌堡史料图鉴》弹窗、开始按钮
function ____exports.TitleScene() -- 142
	local scene = Node() -- 143
	soundBgm("title") -- 145
	Screen:attachUi(scene) -- 147
	local W = Screen.uiWidth -- 149
	local H = Screen.uiHeight -- 150
	local OY = Screen.uiOffsetY -- 151
	local bg = DrawNode() -- 154
	drawRect( -- 155
		bg, -- 155
		0, -- 155
		0, -- 155
		W, -- 155
		H, -- 155
		4279639593 -- 155
	) -- 155
	local ox = Screen.uiOffsetX -- 157
	bg:drawPolygon( -- 158
		{ -- 159
			Vec2(0, 140), -- 160
			Vec2(ox + 280, 420), -- 161
			Vec2(ox + 560, 220), -- 162
			Vec2(ox + 880, 380), -- 163
			Vec2(ox + 1280, 180), -- 164
			Vec2(W, 140) -- 165
		}, -- 165
		Color(4280430141) -- 167
	) -- 167
	drawRect( -- 170
		bg, -- 170
		0, -- 170
		0, -- 170
		W, -- 170
		140, -- 170
		4281153352, -- 170
		4283061608 -- 170
	) -- 170
	do -- 170
		local x = 40 -- 171
		while x < W do -- 171
			drawRect( -- 172
				bg, -- 172
				x, -- 172
				140, -- 172
				48, -- 172
				28, -- 172
				4281153352, -- 172
				4283061608 -- 172
			) -- 172
			x = x + 90 -- 171
		end -- 171
	end -- 171
	scene:addChild(bg) -- 174
	local cover = artStretch("title_bg", W, H) -- 178
	local backdrop = cover ~= nil and cover or artStretch("sky_night", W, H) -- 179
	if backdrop ~= nil then -- 179
		backdrop.anchor = Vec2(0, 0) -- 181
		backdrop.x = 0 -- 182
		backdrop.y = 0 -- 183
		backdrop.size = Size(W, H) -- 184
		scene:addChild(backdrop) -- 185
		bg:clear() -- 186
	end -- 186
	if cover == nil then -- 186
		do -- 186
			local i = 0 -- 189
			while i < math.ceil(W / 1280) do -- 189
				artAt(scene, "horizon", i * 1280, 140) -- 190
				i = i + 1 -- 189
			end -- 189
		end -- 189
		do -- 189
			local i = 0 -- 192
			while i < math.ceil(W / 640) + 1 do -- 192
				artAt(scene, "ground_city", i * 640, 0) -- 193
				i = i + 1 -- 192
			end -- 192
		end -- 192
	end -- 192
	local title = Label("sarasa-mono-sc-regular", 54) -- 200
	title.text = "永昌堡：铁血筑城" -- 201
	title.x = W / 2 -- 202
	title.y = OY + 596 -- 203
	title.color = Color(4294369374) -- 204
	scene:addChild(title) -- 205
	local subtitle = Label("sarasa-mono-sc-regular", 20) -- 207
	subtitle.text = GameConfig.HISTORICAL_QUOTES.TITLE_SUBTITLE -- 208
	subtitle.x = W / 2 -- 209
	subtitle.y = OY + 542 -- 210
	subtitle.color = Color(4291548640) -- 211
	scene:addChild(subtitle) -- 212
	local intro = Label("sarasa-mono-sc-regular", 16) -- 214
	intro.text = "王叔杲辍试归乡，捐资七千余金，行“十八号分段包干”之制，筑城十一月，八挫倭锋。" -- 215
	intro.x = W / 2 -- 216
	intro.y = OY + 502 -- 217
	intro.color = Color(4288720576) -- 218
	scene:addChild(intro) -- 219
	local CARD_MAX_W = 360 -- 226
	local CARD_MIN_W = 150 -- 227
	local CARD_GAP = 24 -- 228
	local CARD_SIDE_PAD = 40 -- 229
	local CARD_H = 96 -- 230
	local CARD_Y = OY + 372 -- 231
	local SUMMARY_Y = OY + 346 -- 232
	local HEAD_Y = OY + 480 -- 233
	local START_Y = OY + 266 -- 234
	local CODEX_Y = OY + 200 -- 235
	local centerX = Screen.uiBoxX + Screen.uiBoxW / 2 -- 239
	local innerW = math.max(CARD_MIN_W * 2 + CARD_GAP, Screen.uiBoxW - CARD_SIDE_PAD * 2) -- 240
	local spanW = math.min(innerW, CARD_MAX_W * 2 + CARD_GAP) -- 241
	local cardW = math.max(CARD_MIN_W, (spanW - CARD_GAP) / 2) -- 242
	local groupW = cardW * 2 + CARD_GAP -- 243
	local groupX = Screen.uiBoxX + (Screen.uiBoxW - groupW) / 2 -- 244
	local diffHead = Label("sarasa-mono-sc-regular", 14) -- 246
	diffHead.text = "选择本局难度（鼠标点卡，或按 ← / → 换档）" -- 247
	diffHead.anchor = Vec2(0.5, 0.5) -- 248
	diffHead.x = centerX -- 249
	diffHead.y = HEAD_Y -- 250
	diffHead.color = Color(4288720576) -- 251
	scene:addChild(diffHead) -- 252
	local cards = {} -- 254
	local paints = {} -- 255
	do -- 255
		local i = 0 -- 256
		while i < #DIFFICULTY_ORDER do -- 256
			local id = DIFFICULTY_ORDER[i + 1] -- 257
			local profile = difficultyProfile(id) -- 258
			local cardX = groupX + i * (cardW + CARD_GAP) -- 259
			cards[#cards + 1] = { -- 260
				id = id, -- 260
				x = cardX, -- 260
				y = CARD_Y, -- 260
				w = cardW, -- 260
				h = CARD_H -- 260
			} -- 260
			local card = Node() -- 264
			card.size = Size(cardW, CARD_H) -- 265
			card.anchor = Vec2(0, 0) -- 266
			card.x = cardX -- 267
			card.y = CARD_Y -- 268
			card.tag = "diffCard:" .. id -- 269
			card.touchEnabled = true -- 270
			local plate = DrawNode() -- 272
			card:addChild(plate) -- 273
			local nameLbl = Label("sarasa-mono-sc-regular", 19) -- 275
			nameLbl.anchor = Vec2(0.5, 0.5) -- 276
			nameLbl.x = cardW / 2 -- 277
			nameLbl.y = CARD_H - 28 -- 278
			nameLbl.tag = "diffName:" .. id -- 279
			card:addChild(nameLbl) -- 280
			local subLbl = Label("sarasa-mono-sc-regular", 13) -- 282
			subLbl.anchor = Vec2(0.5, 0.5) -- 283
			subLbl.x = cardW / 2 -- 284
			subLbl.y = CARD_H - 52 -- 285
			card:addChild(subLbl) -- 286
			local knobLbl = Label("sarasa-mono-sc-regular", 13) -- 288
			knobLbl.anchor = Vec2(0.5, 0.5) -- 289
			knobLbl.x = cardW / 2 -- 290
			knobLbl.y = 22 -- 291
			knobLbl.text = ((("起手银 " .. tostring(profile.initialSilver)) .. " 两 · 白昼 ") .. tostring(profile.dayDuration)) .. " 秒" -- 292
			card:addChild(knobLbl) -- 293
			local function paint(sel) -- 297
				local on = sel == id -- 298
				plate:clear() -- 299
				drawRect( -- 300
					plate, -- 300
					0, -- 300
					0, -- 300
					cardW, -- 300
					CARD_H, -- 300
					on and 4282003220 or 4279639593, -- 300
					on and 4294356309 or 4283061608 -- 300
				) -- 300
				nameLbl.text = on and "▸ " .. profile.name or profile.name -- 301
				nameLbl.color = Color(on and 4294369374 or 4291548640) -- 302
				subLbl.text = profile.subtitle -- 303
				subLbl.color = Color(on and 4294693773 or 4285628566) -- 304
				knobLbl.color = Color(on and 4293060848 or 4288720576) -- 305
			end -- 297
			paints[#paints + 1] = paint -- 307
			card:onTapEnded(function() -- 309
				soundSfx("ui_click") -- 310
				____exports.titlePickDifficulty(id) -- 311
			end) -- 309
			scene:addChild(card) -- 313
			i = i + 1 -- 256
		end -- 256
	end -- 256
	local summaryLbl = Label("sarasa-mono-sc-regular", 15) -- 317
	summaryLbl.anchor = Vec2(0.5, 0.5) -- 318
	summaryLbl.x = centerX -- 319
	summaryLbl.y = SUMMARY_Y -- 320
	summaryLbl.tag = "diffSummary" -- 321
	scene:addChild(summaryLbl) -- 322
	diffCards = cards -- 325
	diffPaint = function(sel) -- 326
		do -- 326
			local i = 0 -- 327
			while i < #paints do -- 327
				paints[i + 1](sel) -- 328
				i = i + 1 -- 327
			end -- 327
		end -- 327
		summaryLbl.text = ____exports.titleDifficultySummaryText(sel) -- 330
		summaryLbl.color = Color(4294369374) -- 331
	end -- 326
	diffPaint(diffSelected) -- 333
	diffSummary = { -- 334
		x = summaryLbl.x, -- 335
		y = summaryLbl.y, -- 336
		w = summaryLbl.size.width, -- 337
		h = summaryLbl.size.height, -- 338
		text = ____exports.titleDifficultySummaryText(diffSelected) -- 339
	} -- 339
	local codexModal = Node() -- 343
	codexModal.visible = false -- 344
	codexModal.x = ox -- 345
	codexModal.y = OY -- 346
	local dim = DrawNode() -- 347
	drawRect( -- 348
		dim, -- 348
		0, -- 348
		0, -- 348
		W, -- 348
		H, -- 348
		3137339392 -- 348
	) -- 348
	codexModal:addChild(dim) -- 349
	local panel = DrawNode() -- 351
	drawRect( -- 352
		panel, -- 352
		200, -- 352
		100, -- 352
		880, -- 352
		520, -- 352
		4279902252, -- 352
		4294356309 -- 352
	) -- 352
	local panelArt = artStretch("ui_modal", 880, 520) -- 353
	if panelArt ~= nil then -- 353
		panelArt.anchor = Vec2(0, 0) -- 355
		panelArt.x = 200 -- 356
		panelArt.y = 100 -- 357
		panelArt.size = Size(880, 520) -- 358
		codexModal:addChild(panelArt) -- 359
		panel:clear() -- 360
	end -- 360
	codexModal:addChild(panel) -- 362
	local codexTitle = Label("sarasa-mono-sc-regular", 26) -- 364
	codexTitle.text = "《永昌堡史料图鉴》" -- 365
	codexTitle.x = 640 -- 366
	codexTitle.y = 582 -- 367
	codexTitle.color = Color(4294369374) -- 368
	codexModal:addChild(codexTitle) -- 369
	local yPos = 520 -- 371
	for ____, entry in ipairs(GameConfig.HISTORY_CODEX) do -- 372
		local head = Label("sarasa-mono-sc-regular", 17) -- 373
		head.anchor = Vec2(0, 0.5) -- 374
		head.x = 240 -- 375
		head.y = yPos -- 376
		head.color = Color(4294693773) -- 377
		head.text = ((("【" .. entry.title) .. "】 (") .. entry.period) .. ")" -- 378
		codexModal:addChild(head) -- 379
		local body = Label("sarasa-mono-sc-regular", 15) -- 381
		body.anchor = Vec2(0, 1) -- 382
		body.x = 240 -- 383
		body.y = yPos - 16 -- 384
		body.textWidth = 800 -- 385
		body.color = Color(4293060848) -- 386
		body.text = entry.content -- 387
		codexModal:addChild(body) -- 388
		yPos = yPos - 96 -- 390
	end -- 390
	local closeBtn = createButton( -- 393
		"关闭图鉴", -- 393
		160, -- 393
		44, -- 393
		4288359468, -- 393
		function() -- 393
			codexModal.visible = false -- 394
		end, -- 393
		16 -- 395
	) -- 395
	closeBtn.x = 560 -- 396
	closeBtn.y = 122 -- 397
	codexModal:addChild(closeBtn) -- 398
	local function launchStartRun() -- 400
		____exports.titleBeginRun() -- 401
		if not hasPlayedIntroCg() then -- 401
			markIntroCgPlayed() -- 403
			setIntroCgNext("GAME") -- 404
			SceneManager:start("INTRO_CG") -- 405
		else -- 405
			SceneManager:start("GAME") -- 407
		end -- 407
	end -- 400
	local startBtn = createButton( -- 412
		"开始筑堡抗倭", -- 412
		240, -- 412
		54, -- 412
		4290795041, -- 412
		launchStartRun, -- 412
		20 -- 412
	) -- 412
	startBtn.x = centerX - 120 -- 413
	startBtn.y = START_Y -- 414
	scene:addChild(startBtn) -- 415
	local SUB_GAP = 14 -- 417
	local CODEX_BTN_W = 178 -- 418
	local CG_BTN_W = 152 -- 419
	local subRowX = centerX - (CODEX_BTN_W + SUB_GAP + CG_BTN_W) / 2 -- 420
	local codexBtn = createButton( -- 422
		"永昌堡史料图鉴", -- 422
		CODEX_BTN_W, -- 422
		48, -- 422
		4281035952, -- 422
		function() -- 422
			codexModal.visible = true -- 423
		end, -- 422
		17 -- 424
	) -- 424
	codexBtn.x = subRowX -- 425
	codexBtn.y = CODEX_Y -- 426
	scene:addChild(codexBtn) -- 427
	local cgBtn = createButton( -- 429
		"历史开场 CG", -- 429
		CG_BTN_W, -- 429
		48, -- 429
		4288430625, -- 429
		function() -- 429
			setIntroCgNext("TITLE") -- 430
			SceneManager:start("INTRO_CG") -- 431
		end, -- 429
		17 -- 432
	) -- 432
	cgBtn.x = subRowX + CODEX_BTN_W + SUB_GAP -- 433
	cgBtn.y = CODEX_Y -- 434
	scene:addChild(cgBtn) -- 435
	scene:onKeyDown(function(key) -- 440
		if key == "Left" then -- 440
			____exports.titlePickDifficulty(shiftDifficulty(-1)) -- 442
		elseif key == "Right" then -- 442
			____exports.titlePickDifficulty(shiftDifficulty(1)) -- 444
		elseif key == "Return" then -- 444
			launchStartRun() -- 446
		end -- 446
	end) -- 440
	scene:addChild(codexModal) -- 450
	return scene -- 451
end -- 142
return ____exports -- 142
-- [ts]: HudLayer.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__ArraySlice = ____lualib.__TS__ArraySlice -- 1
local __TS__NumberToFixed = ____lualib.__TS__NumberToFixed -- 1
local __TS__ArrayFind = ____lualib.__TS__ArrayFind -- 1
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
local difficultyProfile = ____GameConfig.difficultyProfile -- 2
local rogueCardById = ____GameConfig.rogueCardById -- 2
local ____GameState = require("src.config.GameState") -- 3
local GameState = ____GameState.GameState -- 3
local ____Screen = require("src.config.Screen") -- 4
local Screen = ____Screen.Screen -- 4
local ____Assets = require("src.config.Assets") -- 5
local artAt = ____Assets.artAt -- 5
local artHide = ____Assets.artHide -- 5
local artInto = ____Assets.artInto -- 5
local artSprite = ____Assets.artSprite -- 5
local artStretch = ____Assets.artStretch -- 5
local ____Sound = require("src.audio.Sound") -- 6
local soundIsMuted = ____Sound.soundIsMuted -- 6
local soundSfx = ____Sound.soundSfx -- 6
local soundToggleMuted = ____Sound.soundToggleMuted -- 6
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 8
	local verts = { -- 17
		Vec2(x, y), -- 17
		Vec2(x + w, y), -- 17
		Vec2(x + w, y + h), -- 17
		Vec2(x, y + h) -- 17
	} -- 17
	if borderColor ~= nil then -- 17
		draw:drawPolygon( -- 19
			verts, -- 19
			Color(fillColor), -- 19
			1.5, -- 19
			Color(borderColor) -- 19
		) -- 19
	else -- 19
		draw:drawPolygon( -- 21
			verts, -- 21
			Color(fillColor) -- 21
		) -- 21
	end -- 21
end -- 8
function ____exports.createButton(text, w, h, bgColor, onClick, fontSize, iconId, disabled) -- 25
	if fontSize == nil then -- 25
		fontSize = 15 -- 31
	end -- 31
	if disabled == nil then -- 31
		disabled = false -- 33
	end -- 33
	local btn = Node() -- 35
	btn.size = Size(w, h) -- 36
	btn.anchor = Vec2(0, 0) -- 43
	btn.touchEnabled = true -- 44
	local function fitLayer(art) -- 49
		if art == nil then -- 49
			return nil -- 50
		end -- 50
		art.anchor = Vec2(0, 0) -- 51
		art.size = Size(w, h) -- 52
		art.visible = false -- 53
		btn:addChild(art) -- 54
		return art -- 55
	end -- 49
	local layNormal = fitLayer(artStretch("ui_btn_normal", w, h)) -- 57
	local layHover = fitLayer(artStretch("ui_btn_hover", w, h)) -- 58
	local layPressed = fitLayer(artStretch("ui_btn_pressed", w, h)) -- 59
	local layDisabled = fitLayer(artStretch("ui_btn_disabled", w, h)) -- 60
	if layNormal == nil and layHover == nil and layPressed == nil and layDisabled == nil then -- 60
		local bg = DrawNode() -- 62
		drawRect( -- 63
			bg, -- 63
			0, -- 63
			0, -- 63
			w, -- 63
			h, -- 63
			bgColor, -- 63
			4293060848 -- 63
		) -- 63
		btn:addChild(bg) -- 64
	end -- 64
	--- 切态：想要的态缺图就退到普通态；四条全缺（纯程序化）时什么都不做。
	local function setState(want) -- 68
		local ____temp_2 -- 70
		if want == "disabled" then -- 70
			____temp_2 = layDisabled ~= nil and layDisabled or layNormal -- 70
		else -- 70
			local ____temp_1 -- 71
			if want == "pressed" then -- 71
				____temp_1 = layPressed ~= nil and layPressed or layNormal -- 71
			else -- 71
				local ____temp_0 -- 72
				if want == "hover" then -- 72
					____temp_0 = layHover ~= nil and layHover or layNormal -- 72
				else -- 72
					____temp_0 = layNormal -- 73
				end -- 73
				____temp_1 = ____temp_0 -- 72
			end -- 72
			____temp_2 = ____temp_1 -- 71
		end -- 71
		local pick = ____temp_2 -- 69
		if layDisabled ~= nil then -- 69
			layDisabled.visible = pick == layDisabled -- 74
		end -- 74
		if layPressed ~= nil then -- 74
			layPressed.visible = pick == layPressed -- 75
		end -- 75
		if layHover ~= nil then -- 75
			layHover.visible = pick == layHover -- 76
		end -- 76
		if layNormal ~= nil then -- 76
			layNormal.visible = pick == layNormal -- 77
		end -- 77
	end -- 68
	local lbl = Label("sarasa-mono-sc-regular", fontSize) -- 80
	lbl.text = text -- 81
	lbl.color = Color(4294900927) -- 82
	lbl.x = w / 2 -- 83
	lbl.y = h / 2 -- 84
	btn:addChild(lbl) -- 85
	if iconId ~= nil then -- 85
		local icon = artSprite(iconId) -- 89
		if icon ~= nil then -- 89
			icon.anchor = Vec2(0, 0.5) -- 91
			icon.x = 10 -- 92
			icon.y = h / 2 -- 93
			btn:addChild(icon) -- 94
			lbl.x = w / 2 + 13 -- 95
		end -- 95
	end -- 95
	local hoverTimer = 0 -- 103
	btn:onMouseMove(function() -- 104
		soundSfx("ui_hover") -- 105
		if disabled then -- 105
			return -- 106
		end -- 106
		setState("hover") -- 107
		hoverTimer = 0.3 -- 108
	end) -- 104
	btn:onTapBegan(function() -- 110
		if not disabled then -- 110
			setState("pressed") -- 111
		end -- 111
	end) -- 110
	btn:onTapEnded(function() -- 113
		soundSfx("ui_click") -- 114
		if not disabled then -- 114
			setState("hover") -- 116
		end -- 116
		onClick() -- 117
	end) -- 113
	btn:schedule(function(dt) -- 119
		if hoverTimer > 0 then -- 119
			hoverTimer = hoverTimer - dt -- 121
			if hoverTimer <= 0 and not disabled then -- 121
				setState("normal") -- 122
			end -- 122
		end -- 122
		return false -- 124
	end) -- 119
	if disabled then -- 119
		btn.opacity = 0.6 -- 128
		setState("disabled") -- 129
	else -- 129
		setState("normal") -- 131
	end -- 131
	return btn -- 133
end -- 25
--- 肉鸽卡面尺寸（设计单位，与屏幕宽度无关；三张并排的总宽在 layout() 里按安全框缩放）
local CARD_W = 196 -- 187
local CARD_H = 186 -- 188
local CARD_GAP = 14 -- 189
--- 一张可点的强化卡：卡名 / 一层效应 / 已叠 X 上限 Y。
-- 底板优先用按钮四态的普通态（e04，已在 ART 登记），缺图退到程序化方块 ——
-- 与 createButton 同一套「贴图兜底 + DrawNode 退化」的写法。
-- 文字一律由 showRogueModal 按 ROGUE_CARDS 填，这里不写死任何卡名与数值。
local function createRogueCard(onChoose) -- 206
	local card = Node() -- 207
	card.size = Size(CARD_W, CARD_H) -- 208
	card.anchor = Vec2(0, 0) -- 210
	card.touchEnabled = true -- 211
	card.opacity = 0.96 -- 212
	local art = artStretch("ui_btn_normal", CARD_W, CARD_H) -- 214
	if art ~= nil then -- 214
		art.anchor = Vec2(0, 0) -- 216
		art.size = Size(CARD_W, CARD_H) -- 217
		card:addChild(art) -- 218
	else -- 218
		local bg = DrawNode() -- 220
		drawRect( -- 221
			bg, -- 221
			0, -- 221
			0, -- 221
			CARD_W, -- 221
			CARD_H, -- 221
			4279902252, -- 221
			4288341684 -- 221
		) -- 221
		card:addChild(bg) -- 222
	end -- 222
	local name = Label("sarasa-mono-sc-regular", 20) -- 225
	name.color = Color(4294369374) -- 226
	name.anchor = Vec2(0.5, 0.5) -- 227
	name.x = CARD_W / 2 -- 228
	name.y = CARD_H - 34 -- 229
	card:addChild(name) -- 230
	local desc = Label("sarasa-mono-sc-regular", 15) -- 232
	desc.color = Color(4293060848) -- 233
	desc.anchor = Vec2(0.5, 0.5) -- 234
	desc.x = CARD_W / 2 -- 235
	desc.y = CARD_H / 2 - 4 -- 236
	desc.textWidth = CARD_W - 26 -- 237
	card:addChild(desc) -- 238
	local stack = Label("sarasa-mono-sc-regular", 13) -- 240
	stack.color = Color(4288341684) -- 241
	stack.anchor = Vec2(0.5, 0.5) -- 242
	stack.x = CARD_W / 2 -- 243
	stack.y = 26 -- 244
	card:addChild(stack) -- 245
	local parts = { -- 247
		node = card, -- 247
		name = name, -- 247
		desc = desc, -- 247
		stack = stack, -- 247
		id = "" -- 247
	} -- 247
	card:onMouseMove(function() -- 251
		soundSfx("ui_hover") -- 252
		card.opacity = 1 -- 253
	end) -- 251
	card:onTapBegan(function() -- 255
		card.opacity = 0.86 -- 256
	end) -- 255
	card:onTapEnded(function() -- 258
		soundSfx("ui_click") -- 259
		card.opacity = 0.96 -- 260
		if parts.id ~= "" then -- 260
			onChoose(parts.id) -- 262
		end -- 262
	end) -- 258
	return parts -- 264
end -- 206
local TOP_BAR_HEIGHT = 64 -- 267
local BOTTOM_BAR_HEIGHT = 0 -- 270
--- 战斗 HUD 层：顶栏资源面板、底部操作条、地标快捷按钮、战报弹窗。
-- 所有元素位置由 `layout()` 依赖当前可视区域（Screen）计算，窗口尺寸变化时重新排布。
____exports.HudLayer = __TS__Class() -- 276
local HudLayer = ____exports.HudLayer -- 276
HudLayer.name = "HudLayer" -- 276
function HudLayer.prototype.____constructor(self, callbacks) -- 359
	self.rogueOfferIds = {} -- 304
	self.xpBarW = 0 -- 315
	self.xpBarH = 0 -- 316
	self.hintBaseX = 20 -- 336
	self.hintIconX = 48 -- 337
	self.hintTextBaseW = 430 -- 338
	self.bossWidth = 600 -- 343
	self.alertPulse = 0 -- 349
	self.toastTimer = 0 -- 351
	self.currentLandmark = nil -- 352
	self.currentTower = nil -- 354
	self.currentExtraSig = "" -- 356
	self.skillButtons = {} -- 647
	self.callbacks = callbacks -- 360
	self.node = Node() -- 361
	self.topBg = DrawNode() -- 364
	self.node:addChild(self.topBg) -- 365
	self.leftPanel = DrawNode() -- 368
	self.node:addChild(self.leftPanel) -- 369
	self.topBarArt = artStretch("ui_top_bar", Screen.uiWidth, TOP_BAR_HEIGHT) -- 371
	if self.topBarArt ~= nil then -- 371
		self.topBarArt.anchor = Vec2(0, 0) -- 373
		self.topBarArt.size = Size(Screen.uiWidth, TOP_BAR_HEIGHT) -- 374
		self.node:addChild(self.topBarArt) -- 375
	end -- 375
	self.topLabel = Label("sarasa-mono-sc-regular", 16) -- 378
	self.topLabel.anchor = Vec2(0, 0.5) -- 379
	self.topLabel.color = Color(4294900927) -- 380
	self.node:addChild(self.topLabel) -- 381
	self.dayIcon = artAt(self.node, "icon_day", 0, 0) -- 384
	self.nightIcon = artAt(self.node, "icon_night", 0, 0) -- 385
	self.silverIcon = artAt(self.node, "icon_silver", 0, 0) -- 386
	self.grainIcon = artAt(self.node, "icon_grain", 0, 0) -- 387
	self.popIcon = artAt(self.node, "icon_population", 0, 0) -- 388
	if self.dayIcon ~= nil then -- 388
		self.dayIcon.anchor = Vec2(0, 0.5) -- 389
	end -- 389
	if self.nightIcon ~= nil then -- 389
		self.nightIcon.anchor = Vec2(0, 0.5) -- 390
	end -- 390
	if self.silverIcon ~= nil then -- 390
		self.silverIcon.anchor = Vec2(0, 0.5) -- 391
	end -- 391
	if self.grainIcon ~= nil then -- 391
		self.grainIcon.anchor = Vec2(0, 0.5) -- 392
	end -- 392
	if self.popIcon ~= nil then -- 392
		self.popIcon.anchor = Vec2(0, 0.5) -- 393
	end -- 393
	self.silverLabel = Label("sarasa-mono-sc-regular", 15) -- 395
	self.silverLabel.anchor = Vec2(0, 0.5) -- 396
	self.silverLabel.color = Color(4294369374) -- 397
	self.node:addChild(self.silverLabel) -- 398
	self.workLabel = Label("sarasa-mono-sc-regular", 14) -- 401
	self.workLabel.anchor = Vec2(0, 0.5) -- 402
	self.workLabel.color = Color(4288341684) -- 403
	self.workLabel.visible = false -- 404
	self.node:addChild(self.workLabel) -- 405
	self.alertLabel = Label("sarasa-mono-sc-regular", 16) -- 408
	self.alertLabel.color = Color(4294738305) -- 409
	self.alertLabel.textWidth = Screen.uiWidth - 80 -- 410
	self.alertLabel.visible = false -- 411
	self.node:addChild(self.alertLabel) -- 412
	self.foodLabel = Label("sarasa-mono-sc-regular", 15) -- 414
	self.foodLabel.anchor = Vec2(0, 0.5) -- 415
	self.foodLabel.color = Color(4294900927) -- 416
	self.node:addChild(self.foodLabel) -- 417
	self.popLabel = Label("sarasa-mono-sc-regular", 15) -- 419
	self.popLabel.anchor = Vec2(0, 0.5) -- 420
	self.popLabel.color = Color(4291548640) -- 421
	self.node:addChild(self.popLabel) -- 422
	self.statusLabel = Label("sarasa-mono-sc-regular", 14) -- 424
	self.statusLabel.anchor = Vec2(0, 0.5) -- 425
	self.statusLabel.color = Color(4291548640) -- 426
	self.node:addChild(self.statusLabel) -- 427
	self.skipDayBtn = ____exports.createButton( -- 429
		"提前入夜", -- 429
		112, -- 429
		36, -- 429
		4281035952, -- 429
		function() -- 429
			self.callbacks:onSkipDay() -- 430
		end, -- 429
		14 -- 431
	) -- 431
	self.node:addChild(self.skipDayBtn) -- 432
	self.toastLabel = Label("sarasa-mono-sc-regular", 20) -- 435
	self.toastLabel.color = Color(4294369374) -- 436
	self.toastLabel.visible = false -- 437
	self.node:addChild(self.toastLabel) -- 438
	self.bottomBg = DrawNode() -- 441
	self.node:addChild(self.bottomBg) -- 442
	local ____temp_3 -- 445
	if BOTTOM_BAR_HEIGHT > 0 then -- 445
		____temp_3 = artStretch("ui_bottom_bar", Screen.uiWidth, BOTTOM_BAR_HEIGHT) -- 445
	else -- 445
		____temp_3 = nil -- 445
	end -- 445
	self.bottomBarArt = ____temp_3 -- 444
	if self.bottomBarArt ~= nil then -- 444
		self.bottomBarArt.anchor = Vec2(0, 0) -- 447
		self.bottomBarArt.size = Size(Screen.uiWidth, BOTTOM_BAR_HEIGHT) -- 448
		self.node:addChild(self.bottomBarArt) -- 449
	end -- 449
	self.hintLabel = Label("sarasa-mono-sc-regular", 15) -- 452
	self.hintLabel.anchor = Vec2(0, 0.5) -- 453
	self.hintLabel.color = Color(4294900927) -- 454
	self.node:addChild(self.hintLabel) -- 455
	self.controlsLabel = Label("sarasa-mono-sc-regular", 13) -- 457
	self.controlsLabel.anchor = Vec2(0, 0.5) -- 458
	self.controlsLabel.color = Color(4288720576) -- 459
	self.controlsLabel.text = "操作：[A/D]或方向键/点击地面移动   [E] 十八号包干交互   [J] 王家拳·麒麟步   [K] 鸣鼓集结" -- 460
	self.node:addChild(self.controlsLabel) -- 461
	self.hintIconNode = Node() -- 464
	self.hintIconNode.visible = false -- 465
	self.node:addChild(self.hintIconNode) -- 466
	self.bossBar = Node() -- 469
	self.bossBar.visible = false -- 470
	self.node:addChild(self.bossBar) -- 471
	self.bossFill = DrawNode() -- 473
	self.bossBar:addChild(self.bossFill) -- 474
	self.bossBgArt = artStretch("ui_boss_bar", 600, 24) -- 476
	if self.bossBgArt ~= nil then -- 476
		self.bossBgArt.anchor = Vec2(0, 0) -- 478
		self.bossBgArt.x = -300 -- 479
		self.bossBgArt.y = 0 -- 480
		self.bossBar:addChild(self.bossBgArt) -- 481
	end -- 481
	self.bossLabel = Label("sarasa-mono-sc-regular", 15) -- 484
	self.bossLabel.anchor = Vec2(0.5, 0.5) -- 485
	self.bossLabel.color = Color(4294900927) -- 486
	self.bossLabel.y = 12 -- 487
	self.bossBar:addChild(self.bossLabel) -- 488
	local btnE = ____exports.createButton( -- 491
		"[E] 交互", -- 491
		92, -- 491
		38, -- 491
		4281304410, -- 491
		function() return self.callbacks:onInteract(0) end, -- 491
		14 -- 491
	) -- 491
	self.node:addChild(btnE) -- 492
	local btnP = ____exports.createButton( -- 495
		"[空格] 出拳", -- 495
		100, -- 495
		38, -- 495
		4285628566, -- 495
		function() return self.callbacks:onLightAttack() end, -- 495
		14 -- 495
	) -- 495
	self.node:addChild(btnP) -- 496
	local btnJ = ____exports.createButton( -- 498
		"[J] 麒麟步", -- 498
		98, -- 498
		38, -- 498
		4290795041, -- 498
		function() return self.callbacks:onQilinStep() end, -- 498
		14 -- 498
	) -- 498
	self.node:addChild(btnJ) -- 499
	local btnK = ____exports.createButton( -- 501
		"[K] 集结", -- 501
		92, -- 501
		38, -- 501
		4288359468, -- 501
		function() return self.callbacks:onRally() end, -- 501
		14 -- 501
	) -- 501
	self.node:addChild(btnK) -- 502
	local btnF = ____exports.createButton( -- 505
		"[F] 撒银", -- 505
		92, -- 505
		38, -- 505
		4290214175, -- 505
		function() return self.callbacks:onBribe() end, -- 505
		14 -- 505
	) -- 505
	self.node:addChild(btnF) -- 506
	local muteLabel = Label("sarasa-mono-sc-regular", 15) -- 509
	muteLabel.color = Color(4294900927) -- 510
	muteLabel.x = 22 -- 511
	muteLabel.y = 19 -- 512
	muteLabel.text = soundIsMuted() and "音×" or "音♪" -- 513
	local btnM = Node() -- 514
	btnM.size = Size(44, 38) -- 515
	btnM.anchor = Vec2(0, 0) -- 517
	btnM.touchEnabled = true -- 518
	local muteBg = artStretch("ui_btn_normal", 44, 38) -- 519
	if muteBg ~= nil then -- 519
		muteBg.anchor = Vec2(0, 0) -- 521
		muteBg.size = Size(44, 38) -- 522
		btnM:addChild(muteBg) -- 523
	else -- 523
		local bg = DrawNode() -- 525
		drawRect( -- 526
			bg, -- 526
			0, -- 526
			0, -- 526
			44, -- 526
			38, -- 526
			4283061608, -- 526
			4293060848 -- 526
		) -- 526
		btnM:addChild(bg) -- 527
	end -- 527
	btnM:addChild(muteLabel) -- 529
	btnM:onMouseMove(function() return soundSfx("ui_hover") end) -- 530
	btnM:onTapEnded(function() -- 531
		local muted = soundToggleMuted() -- 532
		muteLabel.text = muted and "音×" or "音♪" -- 533
	end) -- 531
	self.node:addChild(btnM) -- 535
	self.skillButtons = { -- 538
		btnM, -- 538
		btnE, -- 538
		btnP, -- 538
		btnJ, -- 538
		btnK, -- 538
		btnF -- 538
	} -- 538
	self.extraActionNode = Node() -- 541
	self.node:addChild(self.extraActionNode) -- 542
	self.victoryModal = Node() -- 545
	self.victoryModal.visible = false -- 546
	self.modalDim = DrawNode() -- 547
	self.victoryModal:addChild(self.modalDim) -- 548
	self.victoryBox = DrawNode() -- 550
	self.victoryModal:addChild(self.victoryBox) -- 551
	self.modalArt = artStretch("ui_modal", 600, 340) -- 553
	if self.modalArt ~= nil then -- 553
		self.modalArt.anchor = Vec2(0, 0) -- 555
		self.modalArt.size = Size(600, 340) -- 556
		self.victoryModal:addChild(self.modalArt) -- 557
	end -- 557
	self.victoryTitleLabel = Label("sarasa-mono-sc-regular", 26) -- 560
	self.victoryTitleLabel.color = Color(4294369374) -- 561
	self.victoryModal:addChild(self.victoryTitleLabel) -- 562
	self.victoryBodyLabel = Label("sarasa-mono-sc-regular", 18) -- 564
	self.victoryBodyLabel.color = Color(4293060848) -- 565
	self.victoryModal:addChild(self.victoryBodyLabel) -- 566
	self.confirmBtn = ____exports.createButton( -- 572
		"整备堡务 · 迎接翌晨", -- 572
		220, -- 572
		48, -- 572
		4281304410, -- 572
		function() -- 572
			self.victoryModal.visible = false -- 573
			self.callbacks:onVictoryModalConfirm() -- 574
		end, -- 572
		17, -- 575
		"icon_op_rest" -- 575
	) -- 575
	self.victoryModal:addChild(self.confirmBtn) -- 576
	self.node:addChild(self.victoryModal) -- 578
	self.levelLabel = Label("sarasa-mono-sc-regular", 16) -- 581
	self.levelLabel.anchor = Vec2(0, 0.5) -- 582
	self.levelLabel.color = Color(4294369374) -- 583
	self.levelLabel.text = "Lv.1" -- 584
	self.node:addChild(self.levelLabel) -- 585
	self.xpLabel = Label("sarasa-mono-sc-regular", 14) -- 587
	self.xpLabel.anchor = Vec2(0, 0.5) -- 588
	self.xpLabel.color = Color(4288341684) -- 589
	self.node:addChild(self.xpLabel) -- 590
	self.difficultyLabel = Label("sarasa-mono-sc-regular", 14) -- 592
	self.difficultyLabel.anchor = Vec2(0, 0.5) -- 593
	self.difficultyLabel.color = Color(4291548640) -- 594
	self.node:addChild(self.difficultyLabel) -- 595
	self.xpBarNode = Node() -- 600
	self.xpBarNode.anchor = Vec2(0, 0.5) -- 601
	self.xpBarBg = DrawNode() -- 602
	self.xpBarNode:addChild(self.xpBarBg) -- 603
	self.xpBarFill = DrawNode() -- 604
	self.xpBarNode:addChild(self.xpBarFill) -- 605
	self.node:addChild(self.xpBarNode) -- 606
	self.rogueModal = Node() -- 609
	self.rogueModal.visible = false -- 610
	self.rogueDim = DrawNode() -- 611
	self.rogueModal:addChild(self.rogueDim) -- 612
	self.rogueBox = DrawNode() -- 613
	self.rogueModal:addChild(self.rogueBox) -- 614
	self.rogueModalArt = artStretch("ui_modal", 600, 340) -- 615
	if self.rogueModalArt ~= nil then -- 615
		self.rogueModalArt.anchor = Vec2(0, 0) -- 617
		self.rogueModalArt.size = Size(600, 340) -- 618
		self.rogueModal:addChild(self.rogueModalArt) -- 619
	end -- 619
	self.rogueTitleLabel = Label("sarasa-mono-sc-regular", 24) -- 621
	self.rogueTitleLabel.color = Color(4294369374) -- 622
	self.rogueTitleLabel.anchor = Vec2(0.5, 0.5) -- 623
	self.rogueTitleLabel.text = "境界提升" -- 624
	self.rogueModal:addChild(self.rogueTitleLabel) -- 625
	self.rogueHintLabel = Label("sarasa-mono-sc-regular", 15) -- 626
	self.rogueHintLabel.color = Color(4291548640) -- 627
	self.rogueHintLabel.anchor = Vec2(0.5, 0.5) -- 628
	self.rogueModal:addChild(self.rogueHintLabel) -- 629
	self.rogueCardsNode = Node() -- 632
	self.rogueCards = {} -- 633
	do -- 633
		local i = 0 -- 634
		while i < GameConfig.PLAYER_XP.choices do -- 634
			local parts = createRogueCard(function(id) return self.callbacks:onRogueChoose(id) end) -- 635
			self.rogueCardsNode:addChild(parts.node) -- 636
			local ____self_rogueCards_4 = self.rogueCards -- 636
			____self_rogueCards_4[#____self_rogueCards_4 + 1] = parts -- 637
			i = i + 1 -- 634
		end -- 634
	end -- 634
	self.rogueModal:addChild(self.rogueCardsNode) -- 639
	self.node:addChild(self.rogueModal) -- 640
	self:layout() -- 644
end -- 359
function HudLayer.prototype.relayout(self) -- 650
	self:layout() -- 651
end -- 650
function HudLayer.prototype.layout(self) -- 654
	Screen:attachUi(self.node) -- 656
	local w = Screen.uiWidth -- 658
	local h = Screen.uiHeight -- 659
	local bx = Screen.uiBoxX -- 666
	local bw = Screen.uiBoxW -- 667
	local by = Screen.uiBoxY -- 668
	local bh = Screen.uiBoxH -- 669
	local right = Screen.uiBoxRight -- 673
	local left = bx + 20 -- 674
	local cx = bx + bw / 2 -- 675
	local topY = by + bh -- 676
	self.topBg:clear() -- 679
	if self.topBarArt == nil then -- 679
		drawRect( -- 681
			self.topBg, -- 681
			0, -- 681
			topY - TOP_BAR_HEIGHT, -- 681
			w, -- 681
			TOP_BAR_HEIGHT, -- 681
			3424264236 -- 681
		) -- 681
		drawRect( -- 682
			self.topBg, -- 682
			0, -- 682
			topY - 2, -- 682
			w, -- 682
			2, -- 682
			4283061608 -- 682
		) -- 682
	else -- 682
		self.topBarArt.x = 0 -- 684
		self.topBarArt.y = topY - TOP_BAR_HEIGHT -- 685
		self.topBarArt.size = Size(w, TOP_BAR_HEIGHT) -- 686
	end -- 686
	local rowY = topY - 22 -- 689
	self.topLabel.x = left -- 690
	self.topLabel.y = rowY -- 691
	self.statusLabel.x = left -- 692
	self.statusLabel.y = topY - 46 -- 693
	local function setIcon(ic, x, y) -- 696
		if ic == nil then -- 696
			return -- 697
		end -- 697
		ic.x = x -- 698
		ic.y = y -- 699
	end -- 696
	if self.dayIcon ~= nil then -- 696
		self.dayIcon.x = left -- 702
		self.dayIcon.y = rowY -- 703
	end -- 703
	if self.nightIcon ~= nil then -- 703
		self.nightIcon.x = left -- 706
		self.nightIcon.y = rowY -- 707
	end -- 707
	if self.dayIcon ~= nil then -- 707
		self.topLabel.x = bx + 50 -- 709
	end -- 709
	setIcon(self.silverIcon, right - 470, rowY) -- 711
	self.silverLabel.x = self.silverIcon == nil and right - 470 or right - 444 -- 712
	self.silverLabel.y = rowY -- 713
	setIcon(self.grainIcon, right - 330, rowY) -- 715
	self.foodLabel.x = self.grainIcon == nil and right - 330 or right - 304 -- 716
	self.foodLabel.y = rowY -- 717
	setIcon(self.popIcon, right - 200, rowY) -- 719
	self.popLabel.x = self.popIcon == nil and right - 200 or right - 174 -- 720
	self.popLabel.y = rowY -- 721
	self.skipDayBtn.x = right - 130 -- 723
	self.skipDayBtn.y = topY - 50 -- 726
	self.toastLabel.x = cx -- 728
	self.toastLabel.y = topY - 102 -- 729
	self.workLabel.x = left -- 731
	self.workLabel.y = topY - TOP_BAR_HEIGHT - 74 -- 732
	self.leftPanel:clear() -- 734
	local panelTop = topY - TOP_BAR_HEIGHT - 54 -- 735
	local panelBottom = topY - TOP_BAR_HEIGHT - 166 -- 736
	local panelW = math.min(460, bw - 16) -- 740
	local textW = panelW - 30 -- 741
	self.workLabel.textWidth = textW -- 742
	self.hintTextBaseW = textW -- 745
	self.hintLabel.textWidth = self.hintIconNode.visible and math.max(120, textW - 28) or textW -- 746
	self.controlsLabel.textWidth = textW -- 747
	drawRect( -- 748
		self.leftPanel, -- 748
		bx + 8, -- 748
		panelBottom, -- 748
		panelW, -- 748
		panelTop - panelBottom, -- 748
		2399999520 -- 748
	) -- 748
	drawRect( -- 749
		self.leftPanel, -- 749
		bx + 8, -- 749
		panelBottom, -- 749
		3, -- 749
		panelTop - panelBottom, -- 749
		4283061608 -- 749
	) -- 749
	self.alertLabel.x = cx -- 750
	self.alertLabel.y = topY - 132 -- 751
	self.alertLabel.textWidth = bw - 80 -- 752
	self.bottomBg:clear() -- 755
	if self.bottomBarArt == nil then -- 755
		drawRect( -- 757
			self.bottomBg, -- 757
			0, -- 757
			by, -- 757
			w, -- 757
			BOTTOM_BAR_HEIGHT, -- 757
			3424264236 -- 757
		) -- 757
		drawRect( -- 758
			self.bottomBg, -- 758
			0, -- 758
			by + BOTTOM_BAR_HEIGHT - 2, -- 758
			w, -- 758
			2, -- 758
			4283061608 -- 758
		) -- 758
	else -- 758
		self.bottomBarArt.x = 0 -- 760
		self.bottomBarArt.y = by -- 761
		self.bottomBarArt.size = Size(w, BOTTOM_BAR_HEIGHT) -- 762
	end -- 762
	self.hintLabel.x = left -- 765
	self.hintLabel.y = topY - TOP_BAR_HEIGHT - 112 -- 766
	self.hintIconNode.x = bx + 16 -- 767
	self.hintIconNode.y = topY - TOP_BAR_HEIGHT - 112 -- 768
	self.hintBaseX = left -- 769
	self.hintIconX = bx + 48 -- 770
	if self.hintIconNode.visible then -- 770
		self.hintLabel.x = bx + 48 -- 771
	end -- 771
	self.controlsLabel.x = left -- 773
	self.controlsLabel.y = topY - TOP_BAR_HEIGHT - 148 -- 774
	self.bossWidth = math.min(600, bw - 240) -- 777
	self.bossBar.x = cx -- 778
	self.bossBar.y = topY - TOP_BAR_HEIGHT - 30 -- 779
	if self.bossBgArt ~= nil then -- 779
		self.bossBgArt.size = Size(self.bossWidth, 24) -- 781
		self.bossBgArt.x = -self.bossWidth / 2 -- 782
	end -- 782
	local skillGap = 8 -- 786
	local skillY = topY - TOP_BAR_HEIGHT - 12 - 38 -- 787
	do -- 787
		local i = 0 -- 788
		while i < #self.skillButtons do -- 788
			local skillBtn = self.skillButtons[i + 1] -- 789
			local btnW = skillBtn.size.width > 0 and skillBtn.size.width or 92 -- 790
			skillBtn.x = right - 20 - btnW -- 791
			skillBtn.y = skillY -- 792
			skillY = skillY - (38 + skillGap) -- 793
			skillBtn.scaleX = 0.86 -- 795
			skillBtn.scaleY = 0.86 -- 796
			skillBtn.opacity = 0.88 -- 797
			i = i + 1 -- 788
		end -- 788
	end -- 788
	self.extraActionNode.x = left -- 800
	self.extraActionNode.y = topY - TOP_BAR_HEIGHT - 46 -- 801
	local boxW = math.min(700, bw - 60) -- 804
	local boxH = math.min(380, bh - 100) -- 805
	local boxX = bx + (bw - boxW) / 2 -- 806
	local boxY = by + (bh - boxH) / 2 -- 807
	self.modalDim:clear() -- 809
	drawRect( -- 810
		self.modalDim, -- 810
		0, -- 810
		0, -- 810
		w, -- 810
		h, -- 810
		2852126720 -- 810
	) -- 810
	self.victoryBox:clear() -- 812
	if self.modalArt == nil then -- 812
		drawRect( -- 814
			self.victoryBox, -- 814
			boxX, -- 814
			boxY, -- 814
			boxW, -- 814
			boxH, -- 814
			4279902252, -- 814
			4294356309 -- 814
		) -- 814
	else -- 814
		self.modalArt.x = boxX -- 816
		self.modalArt.y = boxY -- 817
		self.modalArt.size = Size(boxW, boxH) -- 818
	end -- 818
	self.victoryTitleLabel.x = cx -- 821
	self.victoryTitleLabel.y = boxY + boxH - 60 -- 822
	self.victoryBodyLabel.x = cx -- 823
	self.victoryBodyLabel.y = boxY + boxH / 2 - 5 -- 824
	self.victoryBodyLabel.textWidth = boxW - 100 -- 825
	self.confirmBtn.x = cx - 110 -- 826
	self.confirmBtn.y = boxY + 30 -- 827
	local xpZoneW = 250 -- 831
	local lvW = 46 -- 832
	local xpNumW = 62 -- 833
	local zoneR = right - 470 - 14 -- 834
	local zoneL = zoneR - xpZoneW -- 835
	self.levelLabel.x = zoneL -- 836
	self.levelLabel.y = rowY -- 837
	self.xpLabel.x = zoneR - xpNumW -- 838
	self.xpLabel.y = rowY -- 839
	self.xpBarH = 12 -- 840
	self.xpBarW = xpZoneW - lvW - xpNumW -- 841
	self.xpBarNode.size = Size(self.xpBarW, self.xpBarH) -- 842
	self.xpBarNode.x = zoneL + lvW -- 843
	self.xpBarNode.y = rowY -- 844
	self.xpBarBg:clear() -- 845
	drawRect( -- 846
		self.xpBarBg, -- 846
		0, -- 846
		0, -- 846
		self.xpBarW, -- 846
		self.xpBarH, -- 846
		2399999520, -- 846
		4283061608 -- 846
	) -- 846
	self.difficultyLabel.x = right - 300 -- 848
	self.difficultyLabel.y = topY - 46 -- 849
	self.rogueDim:clear() -- 852
	drawRect( -- 853
		self.rogueDim, -- 853
		0, -- 853
		0, -- 853
		w, -- 853
		h, -- 853
		2852126720 -- 853
	) -- 853
	self.rogueBox:clear() -- 854
	if self.rogueModalArt == nil then -- 854
		drawRect( -- 856
			self.rogueBox, -- 856
			boxX, -- 856
			boxY, -- 856
			boxW, -- 856
			boxH, -- 856
			4279902252, -- 856
			4288341684 -- 856
		) -- 856
	else -- 856
		self.rogueModalArt.x = boxX -- 858
		self.rogueModalArt.y = boxY -- 859
		self.rogueModalArt.size = Size(boxW, boxH) -- 860
	end -- 860
	self.rogueTitleLabel.x = cx -- 862
	self.rogueTitleLabel.y = boxY + boxH - 46 -- 863
	self.rogueHintLabel.x = cx -- 864
	self.rogueHintLabel.y = boxY + boxH - 80 -- 865
	self.rogueHintLabel.textWidth = boxW - 80 -- 866
	local cardCount = #self.rogueCards -- 869
	local cardRowW = cardCount * CARD_W + (cardCount - 1) * CARD_GAP -- 870
	local cardFit = cardRowW > 0 and math.min(1, (boxW - 48) / cardRowW) or 1 -- 871
	self.rogueCardsNode.scaleX = cardFit -- 872
	self.rogueCardsNode.scaleY = cardFit -- 873
	self.rogueCardsNode.x = cx - cardRowW * cardFit / 2 -- 874
	self.rogueCardsNode.y = boxY + 44 -- 875
	do -- 875
		local i = 0 -- 876
		while i < cardCount do -- 876
			self.rogueCards[i + 1].node.x = i * (CARD_W + CARD_GAP) -- 877
			self.rogueCards[i + 1].node.y = 0 -- 878
			i = i + 1 -- 876
		end -- 876
	end -- 876
end -- 654
function HudLayer.prototype.showToast(self, msg, duration) -- 881
	if duration == nil then -- 881
		duration = 3 -- 881
	end -- 881
	self.toastLabel.text = msg -- 882
	self.toastLabel.visible = true -- 883
	self.toastTimer = duration -- 884
end -- 881
function HudLayer.prototype.showVictoryModal(self, wave) -- 887
	self.victoryTitleLabel.text = wave.title .. " · 捷报" -- 888
	self.victoryBodyLabel.text = ((wave.historicalNote .. "\n\n") .. wave.victorySpeech .. "\n\n") .. ("【战果赏银】 +" .. tostring(wave.rewardSilver)) .. " 白银" -- 889
	self.victoryModal.visible = true -- 893
end -- 887
function HudLayer.prototype.showRogueModal(self, offer, pending) -- 901
	local gs = GameState.instance -- 902
	self.rogueOfferIds = {} -- 903
	self.rogueTitleLabel.text = "境界提升 · 择一而修" -- 904
	self.rogueHintLabel.text = pending > 1 and ("连升数级，还欠 " .. tostring(pending - 1)) .. " 次择选 —— 选定即入册，不可反悔" or "选定即入册，不可反悔" -- 905
	do -- 905
		local i = 0 -- 909
		while i < #self.rogueCards do -- 909
			do -- 909
				local parts = self.rogueCards[i + 1] -- 910
				local id = i < #offer and offer[i + 1] or nil -- 911
				local ____temp_5 -- 912
				if id == nil then -- 912
					____temp_5 = nil -- 912
				else -- 912
					____temp_5 = rogueCardById(id) -- 912
				end -- 912
				local card = ____temp_5 -- 912
				if card == nil then -- 912
					parts.id = "" -- 914
					parts.node.visible = false -- 915
					goto __continue84 -- 916
				end -- 916
				parts.id = card.id -- 918
				parts.node.visible = true -- 919
				parts.name.text = card.name -- 920
				parts.desc.text = card.desc -- 921
				parts.stack.text = (("已叠 " .. tostring(gs:rogueStack(card.id))) .. " / 上限 ") .. tostring(card.maxStacks) -- 922
				local ____self_rogueOfferIds_6 = self.rogueOfferIds -- 922
				____self_rogueOfferIds_6[#____self_rogueOfferIds_6 + 1] = card.id -- 923
			end -- 923
			::__continue84:: -- 923
			i = i + 1 -- 909
		end -- 909
	end -- 909
	self.rogueModal.visible = true -- 925
end -- 901
function HudLayer.prototype.hideRogueModal(self) -- 929
	self.rogueModal.visible = false -- 930
	self.rogueOfferIds = {} -- 931
	do -- 931
		local i = 0 -- 932
		while i < #self.rogueCards do -- 932
			self.rogueCards[i + 1].id = "" -- 933
			self.rogueCards[i + 1].node.visible = true -- 935
			i = i + 1 -- 932
		end -- 932
	end -- 932
end -- 929
function HudLayer.prototype.rogueModalVisible(self) -- 940
	return self.rogueModal.visible -- 941
end -- 940
function HudLayer.prototype.rogueOfferOnStage(self) -- 945
	return __TS__ArraySlice(self.rogueOfferIds, 0) -- 946
end -- 945
function HudLayer.prototype.update(self, dt, nearestLandmark, enemyCount, bossHp, bossMaxHp, bossName, info, towerFocus, houseFocus) -- 949
	if bossHp == nil then -- 949
		bossHp = 0 -- 953
	end -- 953
	if bossMaxHp == nil then -- 953
		bossMaxHp = 0 -- 954
	end -- 954
	if bossName == nil then -- 954
		bossName = "" -- 955
	end -- 955
	if self.toastTimer > 0 then -- 955
		self.toastTimer = math.max(0, self.toastTimer - dt) -- 961
		if self.toastTimer == 0 then -- 961
			self.toastLabel.visible = false -- 963
		end -- 963
	end -- 963
	local gs = GameState.instance -- 967
	local phaseText = gs.phase == "DAY" and ("白昼经营 (" .. tostring(math.ceil(gs.dayTimer))) .. "s)" or ("黑夜抗倭 (余贼 " .. tostring(enemyCount)) .. ")" -- 968
	self.topLabel.text = (((("第 " .. tostring(gs.day)) .. "/") .. tostring(GameConfig.TOTAL_NIGHTS)) .. " 夜 · ") .. phaseText -- 973
	self.topLabel.color = Color(4294900927) -- 974
	if self.dayIcon ~= nil then -- 974
		self.dayIcon.visible = gs.phase == "DAY" -- 976
	end -- 976
	if self.nightIcon ~= nil then -- 976
		self.nightIcon.visible = gs.phase == "NIGHT" -- 977
	end -- 977
	self.silverLabel.text = (tostring(gs.silver) .. " ") .. GameConfig.SILVER_NAME -- 979
	self.foodLabel.text = tostring(gs.food) .. (gs.isLowFood and " 断粮!" or "") -- 980
	self.foodLabel.color = Color(gs.isLowFood and 4294738305 or 4294900927) -- 981
	self.popLabel.text = (tostring(gs.populationCount) .. "/") .. tostring(gs.maxPopulation) -- 982
	local xpNeed = gs:xpToNext() -- 985
	self.levelLabel.text = "Lv." .. tostring(gs.playerLevel) -- 986
	local xpRatio = xpNeed > 0 and math.max( -- 988
		0, -- 988
		math.min(1, gs.playerXp / xpNeed) -- 988
	) or 1 -- 988
	self.xpLabel.text = xpNeed > 0 and (tostring(gs.playerXp) .. "/") .. tostring(xpNeed) or "圆满" -- 989
	self.difficultyLabel.text = difficultyProfile(gs.difficulty).name -- 990
	self.xpBarFill:clear() -- 991
	if xpRatio > 0 then -- 991
		drawRect( -- 993
			self.xpBarFill, -- 994
			1.5, -- 995
			2.5, -- 996
			math.max(0, self.xpBarW - 3) * xpRatio, -- 997
			math.max(0, self.xpBarH - 5), -- 998
			4285059985 -- 999
		) -- 999
	end -- 999
	self.statusLabel.text = (((((("宗祠: " .. tostring(gs.ancestralHallHp)) .. "/") .. tostring(gs.ancestralHallMaxHp)) .. "   ") .. ((((("东门瓮城(" .. (gs.eastGateOpen and "开" or "闭")) .. "): ") .. tostring(gs.eastGateHp)) .. "/") .. tostring(gs.eastGateMaxHp)) .. "   ") .. ((((("内城水门(" .. (gs.innerGateOpen and "开" or "闭")) .. "): ") .. tostring(gs.innerGateHp)) .. "/") .. tostring(gs.innerGateMaxHp)) .. "   ") .. (((((("农:" .. tostring(gs:getRoleCount("FARMER"))) .. " 灶:") .. tostring(gs:getRoleCount("SALT_WORKER"))) .. " 工:") .. tostring(gs:getRoleCount("BUILDER"))) .. " 兵:") .. tostring(gs:getRoleCount("MILITIA") + gs:getRoleCount("KUNG_FU")) -- 1003
	local rogueUp = self.rogueModal.visible -- 1013
	self.skipDayBtn.visible = gs.phase == "DAY" and not self.victoryModal.visible and not rogueUp -- 1014
	do -- 1014
		local i = 0 -- 1015
		while i < #self.skillButtons do -- 1015
			self.skillButtons[i + 1].visible = not rogueUp -- 1016
			i = i + 1 -- 1015
		end -- 1015
	end -- 1015
	self.extraActionNode.visible = not rogueUp -- 1018
	if info ~= nil then -- 1018
		local parts = {} -- 1022
		for ____, p in ipairs(info.projects) do -- 1023
			local pct = math.max( -- 1024
				0, -- 1024
				math.min( -- 1024
					100, -- 1024
					math.floor(p.pct * 100) -- 1024
				) -- 1024
			) -- 1024
			parts[#parts + 1] = (((("施工 " .. p.label) .. " ") .. tostring(pct)) .. "%") .. (p.workers > 0 and (" (匠" .. tostring(p.workers)) .. ")" or (gs.builderCount == 0 and " (无匠停工)" or " (无匠)")) -- 1025
		end -- 1025
		if info.recruitRemain > 0 then -- 1025
			parts[#parts + 1] = ("募丁中 " .. __TS__NumberToFixed(info.recruitRemain, 1)) .. "s" -- 1035
		end -- 1035
		if #info.donation > 0 then -- 1035
			parts[#parts + 1] = "捐银 " .. info.donation -- 1036
		end -- 1036
		if info.emptyLots > 0 then -- 1036
			parts[#parts + 1] = ((("民居空地 " .. tostring(info.emptyLots)) .. " 处待投银起造（住房 ") .. tostring(info.housing)) .. "）" -- 1038
		elseif info.houseSpawn > 0 then -- 1038
			parts[#parts + 1] = ("民居添丁 " .. tostring(math.floor(info.houseSpawn * 100))) .. "%" -- 1040
		end -- 1040
		if #parts > 0 then -- 1040
			self.workLabel.text = table.concat(parts, "   ·   ") -- 1043
			self.workLabel.visible = true -- 1044
		else -- 1044
			self.workLabel.visible = false -- 1046
		end -- 1046
	else -- 1046
		self.workLabel.visible = false -- 1049
	end -- 1049
	self.alertPulse = self.alertPulse + dt * 5 -- 1053
	local dangerWindow = gs.phase == "NIGHT" or gs.dayTimer <= GameConfig.DUSK_RETURN_SECONDS -- 1054
	if info ~= nil and info.stragglers > 0 and dangerWindow then -- 1054
		self.alertLabel.visible = math.sin(self.alertPulse) > -0.35 -- 1056
		self.alertLabel.text = gs.phase == "NIGHT" and ("⚔ 城外还有 " .. tostring(info.stragglers)) .. " 名族人正遭倭寇追杀！" or ("⚠ 黄昏将至，城外还有 " .. tostring(info.stragglers)) .. " 名族人未归（[K] 鸣鼓召回）" -- 1057
	else -- 1057
		self.alertLabel.visible = false -- 1062
	end -- 1062
	local ____temp_7 -- 1065
	if towerFocus == nil then -- 1065
		____temp_7 = nil -- 1065
	else -- 1065
		____temp_7 = towerFocus.id -- 1065
	end -- 1065
	local towerId = ____temp_7 -- 1065
	local sig = self:extraSignature(gs, towerFocus, houseFocus) -- 1070
	if nearestLandmark ~= self.currentLandmark or towerId ~= self.currentTower or sig ~= self.currentExtraSig then -- 1070
		self.currentLandmark = nearestLandmark -- 1076
		self.currentTower = towerId -- 1077
		self.currentExtraSig = sig -- 1078
		self:rebuildExtraButtons(nearestLandmark, towerFocus, houseFocus) -- 1079
	end -- 1079
	if houseFocus ~= nil then -- 1079
		local cap = GameConfig.HOUSE_CAPACITY_PER_LEVEL -- 1085
		self.hintLabel.text = houseFocus.underProject and ((((("【民居 Lv." .. tostring(houseFocus.level)) .. "】正在施工中，扩到 Lv.") .. tostring(math.min(houseFocus.level + 1, houseFocus.maxLevel))) .. " 后可多住 ") .. tostring(cap)) .. " 人。" or (houseFocus.level >= houseFocus.maxLevel and ((("【民居 Lv." .. tostring(houseFocus.level)) .. "】已达最高等级，可住 ") .. tostring(houseFocus.level * cap)) .. " 人。" or ((((((((("【民居 " .. (houseFocus.level <= 0 and "空地" or "Lv." .. tostring(houseFocus.level))) .. "】投银") .. (houseFocus.level <= 0 and "起造" or "扩建")) .. "民居（") .. tostring(houseFocus.cost)) .. " ") .. GameConfig.SILVER_NAME) .. "）可多住 ") .. tostring(cap)) .. " 人：自家木瓦的小事不用工匠点头，工期照旧要等。") -- 1086
	elseif towerFocus ~= nil then -- 1086
		local punch = towerFocus.splash > 0 and (tostring(towerFocus.damage) .. " 伤 / 溅射 ±") .. tostring(towerFocus.splash) or (tostring(towerFocus.damage) .. " 伤 / 射程 ") .. tostring(towerFocus.range) -- 1098
		self.hintLabel.text = towerFocus.unlocked and ((((((("【" .. towerFocus.name) .. "】") .. punch) .. " · 驻兵 ") .. tostring(towerFocus.garrison)) .. "/") .. tostring(towerFocus.capacity)) .. "：没人不开火" or (((((("【" .. towerFocus.name) .. "】") .. punch) .. " · 投银修筑 ") .. tostring(towerFocus.unlockCost)) .. " ") .. GameConfig.SILVER_NAME -- 1102
	elseif nearestLandmark then -- 1102
		local lm = GameConfig.MAP_LANDMARKS[nearestLandmark] -- 1106
		self.hintLabel.text = (("【" .. lm.name) .. "】") .. lm.interactHint -- 1107
	else -- 1107
		self.hintLabel.text = "沿永昌堡巡视防务：前往宗祠募丁、水田/盐课司造具、东门控制闸门。" -- 1109
	end -- 1109
	local ____temp_8 -- 1125
	if houseFocus ~= nil then -- 1125
		____temp_8 = nil -- 1126
	else -- 1126
		____temp_8 = (nearestLandmark == "WEST_PADDY" or nearestLandmark == "EAST_PADDY") and "icon_tool_hoe" or (nearestLandmark == "SALT_OFFICE" and "icon_tool_shovel" or ((nearestLandmark == "WEST_SALT_FLAT" or nearestLandmark == "EAST_SALT_FLAT") and "icon_role_salt" or (nearestLandmark == "ANCESTRAL_HALL" and "icon_role_builder" or (nearestLandmark == "MAIN_WALL" and "icon_role_kungfu" or nil)))) -- 1127
	end -- 1127
	local hintIconId = ____temp_8 -- 1124
	if hintIconId == nil then -- 1124
		artHide(self.hintIconNode) -- 1139
	else -- 1139
		artInto(self.hintIconNode, hintIconId) -- 1141
	end -- 1141
	self.hintLabel.x = self.hintIconNode.visible and self.hintIconX or self.hintBaseX -- 1144
	self.hintLabel.textWidth = self.hintIconNode.visible and math.max(120, self.hintTextBaseW - 28) or self.hintTextBaseW -- 1145
	local bossAlive = bossMaxHp > 0 and bossHp > 0 -- 1150
	self.bossBar.visible = bossAlive -- 1151
	if bossAlive then -- 1151
		local ratio = math.max( -- 1153
			0, -- 1153
			math.min(1, bossHp / bossMaxHp) -- 1153
		) -- 1153
		self.bossFill:clear() -- 1154
		drawRect( -- 1155
			self.bossFill, -- 1156
			-self.bossWidth / 2 + 3, -- 1157
			3, -- 1158
			(self.bossWidth - 6) * ratio, -- 1159
			18, -- 1160
			4293213758, -- 1161
			4286264350 -- 1162
		) -- 1162
		self.bossLabel.text = (((bossName .. "  ") .. tostring(math.ceil(bossHp))) .. "/") .. tostring(bossMaxHp) -- 1164
	end -- 1164
end -- 949
function HudLayer.prototype.extraSignature(self, gs, towerFocus, houseFocus) -- 1173
	local sig = towerFocus == nil and "-" or (((towerFocus.id .. ":") .. tostring(towerFocus.unlocked)) .. ":") .. tostring(towerFocus.level) -- 1178
	for ____, t in ipairs(gs.towers) do -- 1182
		if t.gateMount ~= nil then -- 1182
			sig = sig .. (("|" .. t.gateMount) .. ":") .. tostring(t.unlocked and 1 or 0) -- 1184
		end -- 1184
	end -- 1184
	sig = sig .. (("|G" .. tostring(gs.eastGateLevel)) .. "/") .. tostring(gs.outerGateLevel) -- 1187
	sig = sig .. (houseFocus == nil and "|H-" or (((((("|H" .. tostring(houseFocus.index)) .. ":") .. tostring(houseFocus.level)) .. ":") .. tostring(houseFocus.underProject and 1 or 0)) .. ":") .. tostring(houseFocus.cost)) -- 1190
	return sig -- 1194
end -- 1173
function HudLayer.prototype.rebuildExtraButtons(self, landmark, tower, house) -- 1197
	self.extraActionNode:removeAllChildren() -- 1202
	if house ~= nil then -- 1202
		self:buildHouseButtons(house) -- 1206
		return -- 1207
	end -- 1207
	if tower ~= nil then -- 1207
		self:buildTowerButtons(tower) -- 1212
		return -- 1213
	end -- 1213
	if not landmark then -- 1213
		return -- 1215
	end -- 1215
	local gs = GameState.instance -- 1216
	if landmark == "ANCESTRAL_HALL" then -- 1216
		local b1 = ____exports.createButton( -- 1221
			("招募族丁 (" .. tostring(GameConfig.RECRUIT_VILLAGER_COST)) .. "两)", -- 1221
			155, -- 1223
			34, -- 1224
			4281035952, -- 1225
			function() return self.callbacks:onInteract(0) end, -- 1226
			13, -- 1227
			"icon_role_villager" -- 1228
		) -- 1228
		local b2 = ____exports.createButton( -- 1232
			("置办木锤 (" .. tostring(GameConfig.ROLES.BUILDER.toolCost)) .. "两)", -- 1232
			155, -- 1234
			34, -- 1235
			4292700960, -- 1236
			function() return self.callbacks:onInteract(1) end, -- 1237
			13, -- 1238
			"icon_tool_hammer" -- 1239
		) -- 1239
		b2.x = 165 -- 1241
		local b3 = ____exports.createButton( -- 1242
			((("升级宗祠 Lv." .. tostring(gs.ancestralHallLevel)) .. "→") .. tostring(math.min(gs.ancestralHallLevel + 1, GameConfig.ANCESTRAL_HALL_MAX_LEVEL))) .. " (士气↑)", -- 1242
			165, -- 1247
			34, -- 1248
			4286601941, -- 1249
			function() return self.callbacks:onInteract(2) end, -- 1250
			13, -- 1251
			"icon_shrine" -- 1252
		) -- 1252
		b3.x = 330 -- 1254
		self.extraActionNode:addChild(b1) -- 1255
		self.extraActionNode:addChild(b2) -- 1256
		self.extraActionNode:addChild(b3) -- 1257
	elseif landmark == "INNER_GATE" then -- 1257
		local innerTower = __TS__ArrayFind( -- 1259
			gs.towers, -- 1259
			function(____, t) return t.id == "INNER_TOWER" end -- 1259
		) -- 1259
		local towerUnlocked = innerTower ~= nil and innerTower.unlocked -- 1260
		local ____opt_9 = __TS__ArrayFind( -- 1260
			GameConfig.TOWER_SLOTS, -- 1261
			function(____, s) return s.id == "INNER_TOWER" end -- 1261
		) -- 1261
		local innerTowerCost = ____opt_9 and ____opt_9.unlockCost or 0 -- 1261
		local b1 = ____exports.createButton( -- 1265
			gs.innerGateOpen and "关闭水门" or "开启水门", -- 1267
			115, -- 1268
			34, -- 1269
			4281304410, -- 1270
			function() return self.callbacks:onInteract(0) end, -- 1271
			13, -- 1272
			"icon_op_move" -- 1273
		) -- 1273
		local b2 = ____exports.createButton( -- 1275
			(("加固水门 Lv." .. tostring(gs.innerGateLevel)) .. "→") .. tostring(math.min(gs.innerGateLevel + 1, GameConfig.INNER_GATE_MAX_LEVEL)), -- 1275
			170, -- 1277
			34, -- 1278
			4286601941, -- 1279
			function() return self.callbacks:onInteract(1) end, -- 1280
			13, -- 1281
			"icon_water_gate" -- 1282
		) -- 1282
		b2.x = 125 -- 1284
		local b3 = ____exports.createButton( -- 1286
			towerUnlocked and "内城炮台 Lv." .. tostring(innerTower ~= nil and innerTower.level or 1) or ("解锁内城炮台 (" .. tostring(innerTowerCost)) .. "两)", -- 1287
			160, -- 1290
			34, -- 1291
			4283061608, -- 1292
			function() return self.callbacks:onInteract(2) end, -- 1293
			13, -- 1294
			"icon_tower" -- 1295
		) -- 1295
		b3.x = 305 -- 1297
		self.extraActionNode:addChild(b1) -- 1298
		self.extraActionNode:addChild(b2) -- 1299
		self.extraActionNode:addChild(b3) -- 1300
	elseif landmark == "WEST_PADDY" or landmark == "EAST_PADDY" or landmark == "WEST_SALT_FLAT" or landmark == "EAST_SALT_FLAT" then -- 1300
		local isPaddy = landmark == "WEST_PADDY" or landmark == "EAST_PADDY" -- 1302
		local kind = isPaddy and "PADDY" or "SALT" -- 1303
		local level = gs:landLevelOf(landmark) -- 1304
		local toolText = isPaddy and "置办锄头" or "置办盐铲" -- 1305
		local toolIcon = isPaddy and "icon_tool_hoe" or "icon_tool_shovel" -- 1306
		local toolCost = isPaddy and GameConfig.ROLES.FARMER.toolCost or GameConfig.ROLES.SALT_WORKER.toolCost -- 1307
		local b1 = ____exports.createButton( -- 1308
			((toolText .. " (") .. tostring(toolCost)) .. "两)", -- 1308
			150, -- 1310
			34, -- 1311
			4292700960, -- 1312
			function() return self.callbacks:onInteract(0) end, -- 1313
			13, -- 1314
			toolIcon -- 1315
		) -- 1315
		local maxed = level >= GameConfig.RECLAIM.MAX_LEVEL -- 1317
		local nextCost = GameConfig.RECLAIM.COST[kind] * (level + 1) -- 1318
		local b2 = ____exports.createButton( -- 1319
			maxed and ("熟田 Lv." .. tostring(level)) .. "（已满）" or ((((("开垦 Lv." .. tostring(level)) .. "→") .. tostring(level + 1)) .. " (") .. tostring(nextCost)) .. "两)", -- 1320
			190, -- 1321
			34, -- 1322
			maxed and 4283061608 or 4281304410, -- 1323
			function() return self.callbacks:onInteract(1) end, -- 1324
			13, -- 1325
			"icon_op_build", -- 1326
			maxed -- 1327
		) -- 1327
		b2.x = 150 -- 1329
		self.extraActionNode:addChild(b1) -- 1330
		self.extraActionNode:addChild(b2) -- 1331
	elseif landmark == "SALT_OFFICE" then -- 1331
		local cost = GameConfig.ROLES.SALT_WORKER.toolCost -- 1333
		local b1 = ____exports.createButton( -- 1334
			("置办盐铲 (" .. tostring(cost)) .. "两)", -- 1334
			150, -- 1336
			34, -- 1337
			4292700960, -- 1338
			function() return self.callbacks:onInteract(0) end, -- 1339
			13, -- 1340
			"icon_tool_shovel" -- 1341
		) -- 1341
		self.extraActionNode:addChild(b1) -- 1343
	elseif landmark == "MAIN_WALL" then -- 1343
		local b1 = ____exports.createButton( -- 1347
			("置办长枪 (" .. tostring(GameConfig.ROLES.MILITIA.toolCost)) .. "两)", -- 1347
			155, -- 1349
			34, -- 1350
			4281434830, -- 1351
			function() return self.callbacks:onInteract(0) end, -- 1352
			13, -- 1353
			"icon_tool_spear" -- 1354
		) -- 1354
		local b2 = ____exports.createButton( -- 1356
			("置办拳谱 (" .. tostring(GameConfig.ROLES.KUNG_FU.toolCost)) .. "两)", -- 1356
			165, -- 1358
			34, -- 1359
			4293213758, -- 1360
			function() return self.callbacks:onInteract(1) end, -- 1361
			13, -- 1362
			"icon_tool_manual" -- 1363
		) -- 1363
		b2.x = 165 -- 1365
		local b3 = ____exports.createButton( -- 1369
			("置办弓 (" .. tostring(GameConfig.ROLES.ARCHER.toolCost)) .. "两)", -- 1369
			150, -- 1371
			34, -- 1372
			4281905836, -- 1373
			function() return self.callbacks:onInteract(2) end, -- 1374
			13, -- 1375
			"icon_role_archer" -- 1376
		) -- 1376
		b3.x = 330 -- 1378
		self.extraActionNode:addChild(b1) -- 1379
		self.extraActionNode:addChild(b2) -- 1380
		self.extraActionNode:addChild(b3) -- 1381
	elseif landmark == "EAST_GATE" then -- 1381
		local b1 = ____exports.createButton( -- 1383
			"开关东门", -- 1383
			115, -- 1383
			34, -- 1383
			4281304410, -- 1383
			function() return self.callbacks:onInteract(0) end, -- 1383
			13, -- 1383
			"icon_op_move" -- 1383
		) -- 1383
		local b2 = ____exports.createButton( -- 1384
			"加固东门/敌台", -- 1384
			145, -- 1384
			34, -- 1384
			4286601941, -- 1384
			function() return self.callbacks:onInteract(1) end, -- 1384
			13, -- 1384
			"icon_east_gate" -- 1384
		) -- 1384
		b2.x = 125 -- 1385
		local b3 = self:gateCannonButton(gs, "EAST_GATE", 270) -- 1387
		self.extraActionNode:addChild(b1) -- 1388
		self.extraActionNode:addChild(b2) -- 1389
		self.extraActionNode:addChild(b3) -- 1390
	elseif landmark == "EAST_OUTER_GATE" then -- 1390
		local b1 = ____exports.createButton( -- 1394
			"开关外门", -- 1394
			115, -- 1394
			34, -- 1394
			4281304410, -- 1394
			function() return self.callbacks:onInteract(0) end, -- 1394
			13, -- 1394
			"icon_op_move" -- 1394
		) -- 1394
		local b2 = ____exports.createButton( -- 1395
			(("加固外门 Lv." .. tostring(gs.outerGateLevel)) .. "→") .. tostring(math.min(gs.outerGateLevel + 1, GameConfig.EAST_OUTER_GATE_MAX_LEVEL)), -- 1395
			165, -- 1400
			34, -- 1401
			4286601941, -- 1402
			function() return self.callbacks:onInteract(1) end, -- 1403
			13, -- 1404
			"icon_east_gate" -- 1405
		) -- 1405
		b2.x = 125 -- 1407
		local b3 = self:gateCannonButton(gs, "EAST_OUTER_GATE", 290) -- 1408
		self.extraActionNode:addChild(b1) -- 1409
		self.extraActionNode:addChild(b2) -- 1410
		self.extraActionNode:addChild(b3) -- 1411
	elseif landmark == "WEST_COAST" or landmark == "EAST_COAST" then -- 1411
		local b1 = ____exports.createButton( -- 1413
			"东西登岸滩头", -- 1413
			140, -- 1413
			34, -- 1413
			4283061608, -- 1413
			function() return self.callbacks:onInteract(0) end, -- 1413
			13, -- 1413
			"icon_op_move" -- 1413
		) -- 1413
		self.extraActionNode:addChild(b1) -- 1414
	end -- 1414
end -- 1197
function HudLayer.prototype.gateCannonButton(self, gs, gate, x) -- 1426
	local cannon = __TS__ArrayFind( -- 1427
		gs.towers, -- 1427
		function(____, t) return t.gateMount == gate end -- 1427
	) -- 1427
	if cannon == nil or not cannon.unlocked then -- 1427
		local btn = ____exports.createButton( -- 1429
			(("架门顶炮 (" .. tostring(GameConfig.GATE_CANNON.cost)) .. GameConfig.SILVER_NAME) .. ")", -- 1429
			150, -- 1431
			34, -- 1432
			4292700960, -- 1433
			function() return self.callbacks:onInteract(2) end, -- 1434
			13, -- 1435
			"icon_tower" -- 1436
		) -- 1436
		btn.x = x -- 1438
		return btn -- 1439
	end -- 1439
	if cannon.hp <= 0 then -- 1439
		local btn = ____exports.createButton( -- 1442
			"门顶炮已塌", -- 1442
			150, -- 1442
			34, -- 1442
			4283061608, -- 1442
			function() return self.callbacks:onInteract(2) end, -- 1442
			13, -- 1442
			"icon_tower" -- 1442
		) -- 1442
		btn.x = x -- 1443
		return btn -- 1444
	end -- 1444
	local btn = ____exports.createButton( -- 1446
		"派炮手上炮", -- 1447
		150, -- 1448
		34, -- 1449
		4281035952, -- 1450
		function() return self.callbacks:onInteract(2) end, -- 1451
		13, -- 1452
		"icon_role_militia" -- 1453
	) -- 1453
	btn.x = x -- 1455
	return btn -- 1456
end -- 1426
function HudLayer.prototype.buildHouseButtons(self, house) -- 1464
	local silver = GameConfig.SILVER_NAME -- 1465
	if house.level >= house.maxLevel then -- 1465
		local btn = ____exports.createButton( -- 1467
			("民居 Lv." .. tostring(house.level)) .. "（已到顶）", -- 1467
			230, -- 1469
			34, -- 1470
			4283061608, -- 1471
			function() return self.callbacks:onInteract(0) end, -- 1472
			13, -- 1473
			"icon_op_build", -- 1474
			true -- 1475
		) -- 1475
		self.extraActionNode:addChild(btn) -- 1477
		return -- 1478
	end -- 1478
	if house.underProject then -- 1478
		local btn = ____exports.createButton( -- 1481
			("民居 Lv." .. tostring(math.min(house.level + 1, house.maxLevel))) .. " 施工中", -- 1481
			230, -- 1483
			34, -- 1484
			4283061608, -- 1485
			function() return self.callbacks:onInteract(0) end, -- 1486
			13, -- 1487
			"icon_op_build", -- 1488
			true -- 1489
		) -- 1489
		self.extraActionNode:addChild(btn) -- 1491
		return -- 1492
	end -- 1492
	local btn = ____exports.createButton( -- 1494
		house.level <= 0 and (("投银起造民居 (" .. tostring(house.cost)) .. silver) .. ")" or (((((("投银扩建民居 Lv." .. tostring(house.level)) .. "→") .. tostring(house.level + 1)) .. " (") .. tostring(house.cost)) .. silver) .. ")", -- 1495
		230, -- 1498
		34, -- 1499
		4281304410, -- 1500
		function() return self.callbacks:onInteract(0) end, -- 1501
		13, -- 1502
		"icon_op_build" -- 1503
	) -- 1503
	self.extraActionNode:addChild(btn) -- 1505
end -- 1464
function HudLayer.prototype.buildTowerButtons(self, tower) -- 1512
	if not tower.unlocked then -- 1512
		local b1 = ____exports.createButton( -- 1514
			(((("修筑" .. tower.name) .. " (") .. tostring(tower.unlockCost)) .. GameConfig.SILVER_NAME) .. ")", -- 1514
			200, -- 1516
			34, -- 1517
			4292700960, -- 1518
			function() return self.callbacks:onTowerInteract(tower.id, 0) end, -- 1519
			13, -- 1520
			"icon_tower" -- 1521
		) -- 1521
		self.extraActionNode:addChild(b1) -- 1523
		return -- 1524
	end -- 1524
	local b1 = ____exports.createButton( -- 1527
		(("派族丁登塔 " .. tostring(tower.garrison)) .. "/") .. tostring(tower.capacity), -- 1527
		175, -- 1529
		34, -- 1530
		4281035952, -- 1531
		function() return self.callbacks:onTowerInteract(tower.id, 0) end, -- 1532
		13, -- 1533
		"icon_role_militia" -- 1534
	) -- 1534
	local maxed = tower.level >= tower.maxLevel -- 1536
	local b2 = ____exports.createButton( -- 1537
		maxed and ((tower.name .. " Lv.") .. tostring(tower.level)) .. "（已满）" or (((((("升级 Lv." .. tostring(tower.level)) .. "→") .. tostring(tower.level + 1)) .. " (") .. tostring(tower.upgradeCost)) .. GameConfig.SILVER_NAME) .. ")", -- 1538
		maxed and 175 or 205, -- 1541
		34, -- 1542
		maxed and 4283061608 or 4286601941, -- 1543
		function() return self.callbacks:onTowerInteract(tower.id, 1) end, -- 1544
		13, -- 1545
		"icon_op_build", -- 1546
		maxed -- 1547
	) -- 1547
	b2.x = 175 -- 1549
	self.extraActionNode:addChild(b1) -- 1550
	self.extraActionNode:addChild(b2) -- 1551
end -- 1512
return ____exports -- 1512
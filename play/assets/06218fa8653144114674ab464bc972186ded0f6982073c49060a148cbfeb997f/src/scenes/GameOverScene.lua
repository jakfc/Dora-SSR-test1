-- [ts]: GameOverScene.ts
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
local GameConfig = ____GameConfig.GameConfig -- 3
local ____GameState = require("src.config.GameState") -- 4
local GameState = ____GameState.GameState -- 4
local ____Screen = require("src.config.Screen") -- 5
local Screen = ____Screen.Screen -- 5
local ____Assets = require("src.config.Assets") -- 6
local artStretch = ____Assets.artStretch -- 6
local ____HudLayer = require("src.ui.HudLayer") -- 7
local createButton = ____HudLayer.createButton -- 7
local ____Sound = require("src.audio.Sound") -- 8
local soundBgm = ____Sound.soundBgm -- 8
local function drawRect(draw, x, y, w, h, fillColor, borderColor) -- 10
	local verts = { -- 19
		Vec2(x, y), -- 19
		Vec2(x + w, y), -- 19
		Vec2(x + w, y + h), -- 19
		Vec2(x, y + h) -- 19
	} -- 19
	if borderColor ~= nil then -- 19
		draw:drawPolygon( -- 21
			verts, -- 21
			Color(fillColor), -- 21
			1.5, -- 21
			Color(borderColor) -- 21
		) -- 21
	else -- 21
		draw:drawPolygon( -- 23
			verts, -- 23
			Color(fillColor) -- 23
		) -- 23
	end -- 23
end -- 10
--- 胜负结算界面
function ____exports.GameOverScene(isVictory) -- 30
	local scene = Node() -- 31
	local gs = GameState.instance -- 32
	soundBgm(isVictory and "victory" or "defeat") -- 33
	Screen:attachUi(scene) -- 35
	local W = Screen.uiWidth -- 37
	local H = Screen.uiHeight -- 38
	local ox = Screen.uiOffsetX -- 39
	local oy = Screen.uiOffsetY -- 40
	local bg = DrawNode() -- 42
	local overBg = artStretch(isVictory and "over_victory" or "over_defeat", W, H) -- 44
	if overBg ~= nil then -- 44
		overBg.anchor = Vec2(0, 0) -- 46
		overBg.x = 0 -- 47
		overBg.y = 0 -- 48
		overBg.size = Size(W, H) -- 49
		scene:addChild(overBg) -- 50
		drawRect( -- 52
			bg, -- 52
			0, -- 52
			0, -- 52
			W, -- 52
			H, -- 52
			2316309532 -- 52
		) -- 52
	else -- 52
		drawRect( -- 54
			bg, -- 54
			0, -- 54
			0, -- 54
			W, -- 54
			H, -- 54
			isVictory and 4279970360 or 4280423961 -- 54
		) -- 54
		drawRect( -- 55
			bg, -- 56
			ox + 220, -- 57
			oy + 110, -- 58
			840, -- 59
			500, -- 60
			3709476908, -- 61
			isVictory and 4294369374 or 4293213758 -- 62
		) -- 62
	end -- 62
	scene:addChild(bg) -- 65
	local title = Label("sarasa-mono-sc-regular", 44) -- 67
	title.text = isVictory and "八挫倭锋 · 永昌大捷" or "宗祠倾颓 · 守堡未成" -- 68
	title.x = W / 2 -- 69
	title.y = oy + 540 -- 70
	title.color = Color(isVictory and 4294369374 or 4294738305) -- 71
	scene:addChild(title) -- 72
	local epilogue = Label("sarasa-mono-sc-regular", 18) -- 74
	epilogue.text = isVictory and GameConfig.HISTORICAL_QUOTES.VICTORY_EPILOGUE or GameConfig.HISTORICAL_QUOTES.DEFEAT_EPILOGUE -- 75
	epilogue.x = W / 2 -- 78
	epilogue.y = oy + 468 -- 79
	epilogue.textWidth = 740 -- 80
	epilogue.color = Color(4293060848) -- 81
	scene:addChild(epilogue) -- 82
	local stats = Label("sarasa-mono-sc-regular", 20) -- 84
	stats.x = W / 2 -- 85
	stats.y = oy + 345 -- 86
	stats.textWidth = 680 -- 87
	stats.color = Color(4294693773) -- 88
	stats.text = (((((((("守卫天数：第 " .. tostring(gs.day)) .. " / ") .. tostring(GameConfig.TOTAL_NIGHTS)) .. " 夜（击退 ") .. tostring(gs.wavesCleared)) .. " 波）\n") .. ("斩杀倭寇：" .. tostring(gs.totalKills)) .. " 名\n") .. ((("累计筹措白银：" .. tostring(gs.silverEarned)) .. " 两   |   置办工具：") .. tostring(gs.toolsCrafted)) .. " 件\n") .. ("幸存族丁：" .. tostring(gs.populationCount)) .. " 人" -- 89
	scene:addChild(stats) -- 94
	local retryBtn = createButton( -- 96
		"重整旗鼓 · 再战", -- 96
		210, -- 96
		50, -- 96
		4290795041, -- 96
		function() -- 96
			GameState.instance:reset() -- 97
			SceneManager:start("GAME") -- 98
		end, -- 96
		18 -- 99
	) -- 99
	retryBtn.x = ox + 400 -- 100
	retryBtn.y = oy + 165 -- 101
	scene:addChild(retryBtn) -- 102
	local homeBtn = createButton( -- 104
		"返回主菜单", -- 104
		210, -- 104
		50, -- 104
		4281035952, -- 104
		function() -- 104
			GameState.instance:reset() -- 105
			SceneManager:start("TITLE") -- 106
		end, -- 104
		18 -- 107
	) -- 107
	homeBtn.x = ox + 670 -- 108
	homeBtn.y = oy + 165 -- 109
	scene:addChild(homeBtn) -- 110
	return scene -- 112
end -- 30
return ____exports -- 30
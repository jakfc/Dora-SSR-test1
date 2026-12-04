-- [ts]: init.ts
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 2
local Director = ____Dora.Director -- 2
local ____Boot = require("src.config.Boot") -- 3
local applyWindowSettings = ____Boot.applyWindowSettings -- 3
local ____GameState = require("src.config.GameState") -- 4
local GameState = ____GameState.GameState -- 4
local ____SceneManager = require("src.scenes.SceneManager") -- 5
local SceneManager = ____SceneManager.SceneManager -- 5
local ____Sound = require("src.audio.Sound") -- 6
local soundPreload = ____Sound.soundPreload -- 6
local soundTick = ____Sound.soundTick -- 6
local ____TitleScene = require("src.scenes.TitleScene") -- 7
local TitleScene = ____TitleScene.TitleScene -- 7
local ____IntroCgScene = require("src.scenes.IntroCgScene") -- 8
local IntroCgScene = ____IntroCgScene.IntroCgScene -- 8
local ____GameScene = require("src.scenes.GameScene") -- 9
local GameScene = ____GameScene.GameScene -- 9
local ____GameOverScene = require("src.scenes.GameOverScene") -- 10
local GameOverScene = ____GameOverScene.GameOverScene -- 10
SceneManager:register("TITLE", TitleScene) -- 12
SceneManager:register("INTRO_CG", IntroCgScene) -- 13
SceneManager:register("GAME", GameScene) -- 14
SceneManager:register( -- 15
	"GAMEOVER", -- 15
	function() return GameOverScene(GameState.instance.isVictory) end -- 15
) -- 15
GameState.instance:reset() -- 17
applyWindowSettings() -- 19
soundPreload() -- 20
SceneManager:start("TITLE") -- 21
Director.entry:onUpdate(function(dt) -- 25
	SceneManager:tick() -- 26
	soundTick(dt) -- 27
	return false -- 28
end) -- 25
return ____exports -- 25
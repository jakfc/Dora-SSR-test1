-- [ts]: SceneManager.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Director = ____Dora.Director -- 1
local Node = ____Dora.Node -- 1
local ____Screen = require("src.config.Screen") -- 2
local Screen = ____Screen.Screen -- 2
--- 场景管理器：负责在 TitleScene / GameScene / GameOverScene 之间切换
____exports.SceneManager = __TS__Class() -- 7
local SceneManager = ____exports.SceneManager -- 7
SceneManager.name = "SceneManager" -- 7
function SceneManager.prototype.____constructor(self) -- 7
end -- 7
function SceneManager.register(self, name, factory) -- 17
	____exports.SceneManager.factories[name] = factory -- 18
end -- 17
function SceneManager.start(self, name) -- 21
	local factory = ____exports.SceneManager.factories[name] -- 22
	if factory ~= nil then -- 22
		____exports.SceneManager.currentName = name -- 24
		____exports.SceneManager.relayout = nil -- 26
		Screen:sync(____exports.SceneManager.root) -- 29
		____exports.SceneManager:switchTo(factory()) -- 30
	end -- 30
end -- 21
function SceneManager.switchTo(self, nextScene) -- 34
	if not ____exports.SceneManager.root then -- 34
		____exports.SceneManager.root = Node() -- 36
		Director.entry:addChild(____exports.SceneManager.root) -- 37
	end -- 37
	if ____exports.SceneManager.currentScene then -- 37
		____exports.SceneManager.currentScene:removeFromParent() -- 40
		____exports.SceneManager.currentScene = nil -- 41
	end -- 41
	____exports.SceneManager.currentScene = nextScene -- 43
	____exports.SceneManager.root:addChild(nextScene) -- 44
	____exports.SceneManager:applyScreen() -- 45
end -- 34
function SceneManager.setRelayout(self, handler) -- 54
	____exports.SceneManager.relayout = handler -- 55
end -- 54
function SceneManager.applyScreen(self) -- 62
	Screen:sync(____exports.SceneManager.root) -- 63
end -- 62
function SceneManager.tick(self) -- 67
	____exports.SceneManager:applyScreen() -- 68
	if not Screen.resized then -- 68
		return -- 69
	end -- 69
	if ____exports.SceneManager.relayout ~= nil then -- 69
		____exports.SceneManager.relayout() -- 71
		return -- 72
	end -- 72
	if ____exports.SceneManager.currentName ~= nil then -- 72
		____exports.SceneManager:start(____exports.SceneManager.currentName) -- 76
	end -- 76
end -- 67
SceneManager.root = nil -- 67
SceneManager.currentScene = nil -- 67
SceneManager.currentName = nil -- 67
SceneManager.relayout = nil -- 67
SceneManager.factories = {} -- 67
return ____exports -- 67
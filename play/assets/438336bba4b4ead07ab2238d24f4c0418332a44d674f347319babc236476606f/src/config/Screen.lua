-- [ts]: Screen.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__ObjectDefineProperty = ____lualib.__TS__ObjectDefineProperty -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Director = ____Dora.Director -- 1
local View = ____Dora.View -- 1
local tolua = ____Dora.tolua -- 1
local ____GameConfig = require("src.config.GameConfig") -- 2
local GameConfig = ____GameConfig.GameConfig -- 2
--- 屏幕自适应 + 镜头缩放。
-- 
-- 设计分辨率固定为 GameConfig.SCREEN_WIDTH x SCREEN_HEIGHT（1280 x 720）。
-- 
-- 两套坐标空间：
--   1) 世界空间（地面 / 地标 / 人物 / 敌人）——按「镜头」缩放，
--      zoom = fit * WORLD_ZOOM，其中 fit = min(窗口像素宽/1280, 窗口像素高/720)。
--      所以 WORLD_ZOOM 就是「镜头拉近倍数」：调大它 → 视角收窄、画面放大、
--      人物与建筑看起来更大更清楚（"视角太广"就是它太小）。
--   2) UI 空间（HUD / 标题 / 结算）——由 attachUi 抵消镜头放大，
--      单位恒等于设计单位，窗口再宽也不会把界面拉变形。
-- 
-- 用法：
--   - 每帧调用 Screen.sync()（SceneManager.tick 里已挂）；
--   - 世界布局读 Screen.width / height / offsetX / offsetY；
--   - UI 布局读 Screen.uiWidth / uiHeight 以及 **内容安全框
--     Screen.uiBoxX / uiBoxY / uiBoxW / uiBoxH**（居中、按 1280x720 比例、随分辨率自动缩放），
--     并在自己节点上调用 Screen.attachUi(node)。
____exports.Screen = __TS__Class() -- 24
local Screen = ____exports.Screen -- 24
Screen.name = "Screen" -- 24
function Screen.prototype.____constructor(self) -- 24
end -- 24
function Screen.uiToWorld(self, uiUnits) -- 72
	return uiUnits * ____exports.Screen.uiZoom / ____exports.Screen.camZoom -- 73
end -- 72
function Screen.worldToUi(self, worldUnits) -- 77
	return worldUnits * ____exports.Screen.camZoom / ____exports.Screen.uiZoom -- 78
end -- 77
function Screen.attachUi(self, node) -- 149
	local s = ____exports.Screen.camZoom > 0 and ____exports.Screen.uiZoom / ____exports.Screen.camZoom or 1 -- 151
	node.scaleX = s -- 152
	node.scaleY = s -- 153
end -- 149
function Screen.sync(self, root) -- 160
	local pixelW = View.size.width -- 161
	local pixelH = View.size.height -- 162
	if pixelW <= 0 or pixelH <= 0 then -- 162
		return -- 163
	end -- 163
	local fit = math.min(pixelW / GameConfig.SCREEN_WIDTH, pixelH / GameConfig.SCREEN_HEIGHT) -- 166
	local safeFit = fit > 0 and fit or 1 -- 167
	____exports.Screen.uiZoom = safeFit -- 169
	local targetH = math.max(240, GameConfig.CAMERA_VIEW_HEIGHT / ____exports.Screen.WORLD_ZOOM) -- 175
	local zoomH = pixelH / targetH -- 176
	local zoomW = pixelW / math.max(480, GameConfig.CAMERA_VIEW_WIDTH * 0.9) -- 177
	____exports.Screen.camZoom = math.min(zoomH, zoomW) -- 178
	local camera = tolua.cast(Director.currentCamera, "Camera2D") -- 180
	if camera ~= nil then -- 180
		camera.zoom = ____exports.Screen.camZoom -- 182
	end -- 182
	if root ~= nil then -- 182
		root.x = -____exports.Screen.width / 2 -- 186
		root.y = -____exports.Screen.height / 2 -- 187
	end -- 187
	____exports.Screen.resized = ____exports.Screen.lastPixelW ~= 0 and (pixelW ~= ____exports.Screen.lastPixelW or pixelH ~= ____exports.Screen.lastPixelH) -- 191
	____exports.Screen.lastPixelW = pixelW -- 193
	____exports.Screen.lastPixelH = pixelH -- 194
end -- 160
Screen.WORLD_ZOOM = 1.25 -- 160
Screen.camZoom = 1 -- 160
Screen.uiZoom = 1 -- 160
Screen.lastPixelW = 0 -- 160
Screen.lastPixelH = 0 -- 160
__TS__ObjectDefineProperty( -- 160
	Screen, -- 160
	"zoom", -- 160
	{get = function(self) -- 160
		return ____exports.Screen.camZoom -- 40
	end} -- 40
) -- 40
__TS__ObjectDefineProperty( -- 40
	Screen, -- 40
	"width", -- 40
	{get = function(self) -- 40
		return View.size.width / ____exports.Screen.camZoom -- 45
	end} -- 45
) -- 45
__TS__ObjectDefineProperty( -- 45
	Screen, -- 45
	"height", -- 45
	{get = function(self) -- 45
		return View.size.height / ____exports.Screen.camZoom -- 50
	end} -- 50
) -- 50
__TS__ObjectDefineProperty( -- 50
	Screen, -- 50
	"offsetX", -- 50
	{get = function(self) -- 50
		return (____exports.Screen.width - GameConfig.SCREEN_WIDTH) / 2 -- 55
	end} -- 55
) -- 55
__TS__ObjectDefineProperty( -- 55
	Screen, -- 55
	"offsetY", -- 55
	{get = function(self) -- 55
		return (____exports.Screen.height - GameConfig.SCREEN_HEIGHT) / 2 -- 60
	end} -- 60
) -- 60
__TS__ObjectDefineProperty( -- 60
	Screen, -- 60
	"right", -- 60
	{get = function(self) -- 60
		return ____exports.Screen.width -- 65
	end} -- 65
) -- 65
__TS__ObjectDefineProperty( -- 65
	Screen, -- 65
	"uiWidth", -- 65
	{get = function(self) -- 65
		return View.size.width / ____exports.Screen.uiZoom -- 83
	end} -- 83
) -- 83
__TS__ObjectDefineProperty( -- 83
	Screen, -- 83
	"uiHeight", -- 83
	{get = function(self) -- 83
		return View.size.height / ____exports.Screen.uiZoom -- 88
	end} -- 88
) -- 88
__TS__ObjectDefineProperty( -- 88
	Screen, -- 88
	"uiOffsetX", -- 88
	{get = function(self) -- 88
		return (____exports.Screen.uiWidth - GameConfig.SCREEN_WIDTH) / 2 -- 93
	end} -- 93
) -- 93
__TS__ObjectDefineProperty( -- 93
	Screen, -- 93
	"uiOffsetY", -- 93
	{get = function(self) -- 93
		return (____exports.Screen.uiHeight - GameConfig.SCREEN_HEIGHT) / 2 -- 98
	end} -- 98
) -- 98
__TS__ObjectDefineProperty( -- 98
	Screen, -- 98
	"uiBoxX", -- 98
	{get = function(self) -- 98
		return math.max(0, ____exports.Screen.uiOffsetX) -- 117
	end} -- 117
) -- 117
__TS__ObjectDefineProperty( -- 117
	Screen, -- 117
	"uiBoxY", -- 117
	{get = function(self) -- 117
		return math.max(0, ____exports.Screen.uiOffsetY) -- 122
	end} -- 122
) -- 122
__TS__ObjectDefineProperty( -- 122
	Screen, -- 122
	"uiBoxW", -- 122
	{get = function(self) -- 122
		return math.min(____exports.Screen.uiWidth, GameConfig.SCREEN_WIDTH) -- 127
	end} -- 127
) -- 127
__TS__ObjectDefineProperty( -- 127
	Screen, -- 127
	"uiBoxH", -- 127
	{get = function(self) -- 127
		return math.min(____exports.Screen.uiHeight, GameConfig.SCREEN_HEIGHT) -- 132
	end} -- 132
) -- 132
__TS__ObjectDefineProperty( -- 132
	Screen, -- 132
	"uiBoxRight", -- 132
	{get = function(self) -- 132
		return ____exports.Screen.uiBoxX + ____exports.Screen.uiBoxW -- 137
	end} -- 137
) -- 137
__TS__ObjectDefineProperty( -- 137
	Screen, -- 137
	"uiBoxCenterX", -- 137
	{get = function(self) -- 137
		return ____exports.Screen.uiBoxX + ____exports.Screen.uiBoxW / 2 -- 142
	end} -- 142
) -- 142
Screen.resized = false -- 142
return ____exports -- 142
-- [ts]: Boot.ts
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local App = ____Dora.App -- 1
local Size = ____Dora.Size -- 1
local ____GameConfig = require("src.config.GameConfig") -- 2
local GameConfig = ____GameConfig.GameConfig -- 2
--- 启动时把窗口设成配置好的尺寸（默认 1920x1080 窗口化）。
-- 
-- 为什么要写死尺寸：UI 空间 = 窗口尺寸 / 等比缩放，窗口不符 16:9 时
-- UI 空间会比设计框（1280x720）更宽或更高，四角 UI 就会看起来"偏移"。
-- 1920x1080 下 UI 空间正好等于设计框，零留白，UI 天然居中。
-- 
-- 只在启动时调一次；玩家之后手动拖窗口/最大化仍然由 `Screen.sync()` 自适应。
-- 
-- ⚠️ 实测（1.10.2.9 引擎）：运行时的 `App.winSize = Size(w, h)` **不生效**
-- （设 1600x900 后读回来还是 1920x1080）。真正管用的开关是引擎配置库：
-- `C:\Users\jakfc\AppData\Roaming\IppClub\DoraSSR\dora.db` 的 Config 表
-- `winWidth / winHeight / winX / winY / fullScreen`，**下次启动生效**。
-- 用 `python tools/set_window.py 1920 1080` 一条命令改（同时居中摆窗）。
-- 这里保留调用是为了将来引擎修好这个 API 时自动生效。
function ____exports.applyWindowSettings() -- 20
	local w = GameConfig.WINDOW_WIDTH -- 21
	local h = GameConfig.WINDOW_HEIGHT -- 22
	if w <= 0 or h <= 0 then -- 22
		return -- 23
	end -- 23
	App.fullScreen = GameConfig.WINDOW_FULLSCREEN == true -- 25
	if App.fullScreen then -- 25
		return -- 26
	end -- 26
	local cur = App.winSize -- 27
	if cur == nil or cur.width ~= w or cur.height ~= h then -- 27
		App.winSize = Size(w, h) -- 31
	end -- 31
end -- 20
return ____exports -- 20
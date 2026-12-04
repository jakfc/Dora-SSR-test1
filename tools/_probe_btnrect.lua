-- 验证按钮锚点修复：量出 GAME / TITLE / GAMEOVER 里每个**可点击节点**的真实屏幕矩形。
--
-- 关键：引擎语义（已用隔离实验证实）是
--   带 size 的节点，其子节点原点 = 矩形左下角 = position - anchor*size
-- 所以遍历必须逐级扣掉 anchor*size，否则量出来的落位本身就错半格。
-- dump_scene.lua / 旧探针都漏了这一步，这里补全：
--   child_anchor_world = parent_origin + child.position * parent_acc
--   child_origin       = child_anchor_world - child.anchor*child.size * child_acc

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path
local GS = require('src.config.GameState')
local SM = require('src.scenes.SceneManager')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')

local SceneManager = SM.SceneManager
local gs = GS.GameState.instance

SceneManager:register('TITLE', TitleScene.TitleScene)
SceneManager:register('GAME', GameScene.GameScene)
SceneManager:register('GAMEOVER', function()
	return GameOverScene.GameOverScene(gs.isVictory)
end)

gs:reset()
SceneManager:start('GAME')

Director.entry:onUpdate(function()
	SceneManager:tick()
	return false
end)

local searchPaths = Content.searchPaths
local projectRoot = nil
if searchPaths ~= nil then
	projectRoot = searchPaths[1]
end
if projectRoot == nil then
	projectRoot = Content.writablePath
end

local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'btnrect.txt')

local lines = {}
local vw, vh = 0, 0
local camZoom = 1

local function dumpTouch(sceneName)
	local hits = {}
	-- walk(n, pOriginX, pOriginY, pAcc)：
	--   (pOriginX,pOriginY) = 父节点矩形左下角的世界坐标 = n 的局部原点
	--   pAcc                 = 父节点的累计缩放（含父自身 scale）
	local function walk(n, pOriginX, pOriginY, pAcc)
		-- n 的锚点世界坐标
		local axw = pOriginX + (n.x or 0) * pAcc
		local ayw = pOriginY + (n.y or 0) * pAcc
		local nsx = n.scaleX or 1
		-- n 自身的累计缩放：子节点偏移要乘这个，不是 pAcc
		local acc = pAcc * nsx
		local okAn, an = pcall(function() return n.anchor end)
		local okSz, sz = pcall(function() return n.size end)
		local sw = okSz and sz.width or 0
		local sh = okSz and sz.height or 0
		local anx = okAn and an.x or 0
		local any = okAn and an.y or 0
		-- 本节点矩形左下角（世界）= 锚点 - anchor*size*自身累计缩放
		local lx = axw - anx * sw * acc
		local ly = ayw - any * sh * acc

		local okTe, te = pcall(function() return n.touchEnabled end)
		if okTe and te then
			local txt = ''
			local ch = n.children
			if ch then
				for i = 1, #ch do
					local okT, t = pcall(function() return ch[i].text end)
					if okT and type(t) == 'string' and #t > 0 then
						txt = t:sub(1, 16)
						break
					end
				end
			end
			hits[#hits + 1] = string.format(
				'%-14s rect x %7.1f..%-7.1f  y %7.1f..%-7.1f  w %6.1f h %6.1f | %s',
				sceneName,
				lx * camZoom + vw / 2, (lx + sw * acc) * camZoom + vw / 2,
				ly * camZoom + vh / 2, (ly + sh * acc) * camZoom + vh / 2,
				sw * acc * camZoom, sh * acc * camZoom, txt)
		end

		local ch = n.children
		if ch then
			for i = 1, #ch do walk(ch[i], lx, ly, acc) end
		end
	end
	walk(Director.entry, 0, 0, 1)
	for i = 1, #hits do lines[#lines + 1] = hits[i] end
	lines[#lines + 1] = string.format('--- %s: %d touch nodes', sceneName, #hits)
end

local clock = 0
local stage = 0
local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt
	local cam = Director.currentCamera
	camZoom = cam.zoom
	vw, vh = View.size.width, View.size.height

	if stage == 0 and clock > 1.5 then
		lines[#lines + 1] = string.format('VIEW %.0fx%.0f camZoom %.4f', vw, vh, camZoom)
		dumpTouch('GAME')
		SceneManager:start('TITLE')
		stage = 1
		clock = 0
		return false
	end
	if stage == 1 and clock > 0.8 then
		dumpTouch('TITLE')
		SceneManager:start('GAMEOVER')
		stage = 2
		clock = 0
		return false
	end
	if stage == 2 and clock > 0.8 then
		dumpTouch('OVER')
		Content:save(marker, table.concat(lines, '\n'))
		print('BTNRECT_WRITTEN ' .. #lines)
		return true
	end
	return false
end)

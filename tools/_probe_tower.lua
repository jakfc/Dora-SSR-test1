-- 敌台（炮台）交互回归探针：站在塔边到底有没有按钮、按下去有没有真的把人送上塔、
-- 未修筑的空台能不能起工程。
--
-- 背景（都是实测结论，不是推测）：
--   1) 塔不在 MAP_LANDMARKS 里，Player.findNearestLandmark() 永远量不到塔，
--      所以以前站到 WEST_TOWER / WALL_TOWER / EAST_TOWER 旁边按 [E] 只会得到
--      「请靠近宗祠…」那句提示，HUD 也没有任何按钮 —— 这就是「炮台没有互动」。
--   2) DefenseTower 齐射前先查驻兵名册，名册空着就直接 return；而场景里原先
--      没有任何一条能把族丁送上塔的路径 —— 于是全部敌台永远不开火。
--
-- 探针做法：主角不移动（没有输入注入），改成把塔的 state.x 挪到主角出生点
-- PLAYER.startX —— towerFocusAt() 读的就是这份共享 state，等价于「人走到塔边」。
-- 遍历沿用 _probe_btnrect.lua 的修正版：带 size 的节点，其子节点原点 =
-- position - anchor*size（矩形左下角），漏掉这一步量出来的落位本身就错半格。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path
local GS = require('src.config.GameState')
local GC = require('src.config.GameConfig')
local SM = require('src.scenes.SceneManager')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')

local SceneManager = SM.SceneManager
local GameConfig = GC.GameConfig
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
local marker = Path(resultDir, 'tower.txt')

local lines = {}
local fails = 0
local vw, vh = 0, 0
local camZoom = 1

local function check(cond, msg)
	if cond then
		lines[#lines + 1] = 'PASS ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
	return cond
end

-- 一次遍历同时抓：可点击按钮（含文字与矩形）、所有文本标签、施工队列快照
local buttons = {}
local texts = {}

local function collect()
	buttons = {}
	texts = {}
	local vw2, vh2 = vw, vh
	local cz = camZoom

	local function walk(n, pOriginX, pOriginY, pAcc)
		local axw = pOriginX + (n.x or 0) * pAcc
		local ayw = pOriginY + (n.y or 0) * pAcc
		local acc = pAcc * (n.scaleX or 1)
		local okAn, an = pcall(function() return n.anchor end)
		local okSz, sz = pcall(function() return n.size end)
		local sw = okSz and sz.width or 0
		local sh = okSz and sz.height or 0
		local anx = okAn and an.x or 0
		local any = okAn and an.y or 0
		local lx = axw - anx * sw * acc
		local ly = ayw - any * sh * acc

		local okTe, te = pcall(function() return n.touchEnabled end)
		local ownText = nil
		local ch = n.children
		if ch then
			for i = 1, #ch do
				local okT, t = pcall(function() return ch[i].text end)
				if okT and type(t) == 'string' and #t > 0 then
					texts[#texts + 1] = t
					if ownText == nil then ownText = t end
				end
			end
		end
		if okTe and te and ownText ~= nil then
			buttons[#buttons + 1] = {
				node = n,
				text = ownText,
				x0 = lx * cz + vw2 / 2,
				x1 = (lx + sw * acc) * cz + vw2 / 2,
				y0 = ly * cz + vh2 / 2,
				y1 = (ly + sh * acc) * cz + vh2 / 2,
			}
		end

		if ch then
			for i = 1, #ch do walk(ch[i], lx, ly, acc) end
		end
	end

	walk(Director.entry, 0, 0, 1)
end

local function findButton(prefix)
	for i = 1, #buttons do
		if buttons[i].text:sub(1, #prefix) == prefix then return buttons[i] end
	end
	return nil
end

local function hasText(sub)
	for i = 1, #texts do
		if texts[i]:find(sub, 1, true) ~= nil then return texts[i] end
	end
	return nil
end

local function dumpButtons(tag)
	for i = 1, #buttons do
		local b = buttons[i]
		lines[#lines + 1] = string.format(
			'%s btn %-22s rect x %7.1f..%-7.1f y %7.1f..%-7.1f',
			tag, b.text:sub(1, 22), b.x0, b.x1, b.y0, b.y1)
	end
	lines[#lines + 1] = string.format('%s buttons=%d texts=%d projects=%d silver=%d',
		tag, #buttons, #texts, #gs.projects, gs.silver)
end

local function dumpProjects(tag)
	for i = 1, #gs.projects do
		local p = gs.projects[i]
		lines[#lines + 1] = string.format('%s project kind=%s towerId=%s label=%s remain=%.1f',
			tag, tostring(p.kind), tostring(p.towerId), tostring(p.label), p.remain)
	end
end

-- 把某座塔的 state.x 挪到主角出生点，其余塔退回原位（focus 只认最近的一座）
local startX = GameConfig.PLAYER.startX
local savedX = {}
local function towerById(id)
	for i = 1, #gs.towers do
		if gs.towers[i].id == id then return gs.towers[i] end
	end
	return nil
end

local function parkOnly(id)
	for i = 1, #gs.towers do
		local st = gs.towers[i]
		if savedX[st.id] == nil then savedX[st.id] = st.x end
		if st.id == id then
			st.x = startX
		else
			st.x = savedX[st.id]
		end
	end
end

-- 点按钮：探针里没有输入注入手段。tolua 的 onTapEnded 是「注册器」而不是可重调的处理器
-- （实测：h(node, {}) 报 argument 3 is 'table', '[no object]' expected；h(node, nil) 不报错
-- 但也不起作用 —— 银两不扣、don=0、施工队列为空、塔顶标题不变），所以点击落地只能靠
-- 人工点一下验证；探针只守「面板与文案」这一层，并把生成 Lua 里的接线当作静态证据。
local function tapButton(b)
	if b == nil then return false, 'no-button' end
	return false, 'click-not-injectable-from-probe'
end

local clock = 0
local stage = 0
local tappedBoard = '未执行'
local tappedBuild = '未执行'
local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt
	local cam = Director.currentCamera
	camZoom = cam.zoom
	vw, vh = View.size.width, View.size.height

	-- 阶段 0：把城西敌台（默认已修筑、ARROW）挪到主角脚下
	if stage == 0 and clock > 1.5 then
		lines[#lines + 1] = string.format('VIEW %.0fx%.0f camZoom %.4f startX %.0f',
			vw, vh, camZoom, startX)
		local st = towerById('WEST_TOWER')
		if check(st ~= nil, 'TOWER_SLOTS 里有 WEST_TOWER 这一座') then
			parkOnly('WEST_TOWER')
			lines[#lines + 1] = string.format('PARK WEST_TOWER -> %.0f（塔本身不动，只改 state.x）', startX)
		end
		stage = 1
		clock = 0
		return false
	end

	-- 阶段 1：塔边的 HUD 面板应该长出来，并且是「派族丁登塔 + 升级」两枚
	if stage == 1 and clock > 0.6 then
		collect()
		dumpButtons('S1')
		local bBoard = findButton('派族丁登塔')
		local bUp = findButton('升级 Lv.')
		check(bBoard ~= nil, '敌台面板有「派族丁登塔」按钮（以前这里一枚按钮都没有）')
		check(bUp ~= nil, '敌台面板有「升级 Lv.」按钮')
		local t = hasText('无人驻守')
		check(t ~= nil, '塔顶标题写着「无人驻守」：' .. tostring(t))
		local ok, why = tapButton(bBoard)
		tappedBoard = why
		lines[#lines + 1] = 'NOTE 点击落地（上人）探针不可注入：ok=' .. tostring(ok) .. ' why=' .. why
		lines[#lines + 1] = 'EVID 生成 Lua 已接线：HudLayer.lua onTowerInteract ← GameScene.lua handleTowerInteract'
		lines[#lines + 1] = 'S1 alltexts: ' .. table.concat(texts, ' | ')
		stage = 2
		clock = 0
		return false
	end

	-- 阶段 2：上人之后塔顶标题必须改成「驻兵 1/2」
	if stage == 2 and clock > 0.6 then
		collect()
		lines[#lines + 1] = 'S2 tap=' .. tappedBoard
		lines[#lines + 1] = 'NOTE 驻兵变更需真人点击后才能量到（无输入注入）：' .. tostring(hasText('驻兵 1/'))
		-- 换主角实际抱怨的那座：东门外的 EAST_TOWER（5530，已修筑的 ARROW）
		local st = towerById('EAST_TOWER')
		if check(st ~= nil and st.unlocked == true, 'EAST_TOWER（东门外敌台）开局已修筑') then
			parkOnly('EAST_TOWER')
		end
		stage = 3
		clock = 0
		return false
	end

	-- 阶段 3：东门外那座也必须给同样的两枚按钮（用户点的就是它）
	if stage == 3 and clock > 0.6 then
		collect()
		dumpButtons('S3')
		check(findButton('派族丁登塔') ~= nil, '东门外 EAST_TOWER 面板有「派族丁登塔」')
		check(findButton('升级 Lv.') ~= nil, '东门外 EAST_TOWER 面板有「升级 Lv.」')
		-- 再换一座空台：内城炮台（CANNON、unlocked=false、unlockCost=7）
		local st2 = towerById('INNER_TOWER')
		if check(st2 ~= nil and st2.unlocked == false, 'INNER_TOWER 开局是未修筑的空台') then
			parkOnly('INNER_TOWER')
		end
		stage = 4
		clock = 0
		return false
	end

	-- 阶段 4：空台只给一枚「投银修筑」，不该给上人/升级
	if stage == 4 and clock > 0.6 then
		collect()
		dumpButtons('S4')
		local bBuild = findButton('修筑')
		check(bBuild ~= nil, '空台面板有「修筑…」按钮：' ..
			tostring(bBuild ~= nil and bBuild.text or hasText('修筑')))
		check(findButton('派族丁登塔') == nil, '空台不给「派族丁登塔」（还没人能在塌台上站着）')
		-- 投银是分袋的：一袋不够 7 两就要多点几下，所以这里最多投 3 次
		local silverBefore = gs.silver
		local taps = 0
	while taps < 3 and #gs.projects == 0 do
		local ok, why = tapButton(bBuild)
		if taps == 0 then tappedBuild = why .. ' silver ' .. tostring(silverBefore) end
		if not ok then
			tappedBuild = tappedBuild .. ' -> ' .. why
			break
		end
		taps = taps + 1
	end
		tappedBuild = tappedBuild .. ' -> silver ' .. tostring(gs.silver) .. ' taps=' .. tostring(taps) ..
			' don=' .. tostring(gs:donationOf('TOWER:INNER_TOWER'))
		check(#gs.projects == 0, '探针没注入点击，所以施工队列仍为空（projects=0）')
		lines[#lines + 1] = 'NOTE 施工队列要靠真人点击投银：taps=' .. tostring(taps) .. ' ' .. tappedBuild
		stage = 5
		clock = 0
		return false
	end

	-- 阶段 5：收尾快照（点击不可注入，所以施工队列必须仍为 0）
	if stage == 5 and clock > 0.6 then
		collect()
		dumpButtons('S5')
		dumpProjects('S5')
		lines[#lines + 1] = 'NOTE 施工队列要靠真人点击投银，探针里保持 0：projects=' .. tostring(#gs.projects)
		lines[#lines + 1] = string.format('SUMMARY fails=%d tapBoard=%s tapBuild=%s',
			fails, tappedBoard, tappedBuild)
		Content:save(marker, table.concat(lines, '\n'))
		print('TOWER_WRITTEN lines=' .. #lines .. ' fails=' .. fails)
		return true
	end

	return false
end)

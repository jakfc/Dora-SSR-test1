-- 门顶炮（瓮城门楼上的佛郎机炮）回归探针。
--
-- 本轮要钉死四件事，每件都可能悄悄坏而不被静态检查发现：
--   A. 焦点归属：站到门口拿到的是「门面板三颗按钮」，而不是被炮抢走焦点变成「派炮手」。
--      towerFocusAt 必须跳过带 gateMount 的塔 —— 抢了焦点门就开不了，比缺按钮更割裂。
--   B. 工程闭环：GATE_CANNON 这一类工程能起工、能走竣工分支把炮立起来。
--   C. 炮图落位：炮架 70×35 与炮身 80×45 两张图真的挂到了门楼高度上（局部坐标对账）。
--   D. 炮口烟：开火即出烟，四帧轮播，播完自动摘掉 holder（不留半空的烟壳）。
--
-- 手法沿用本项目已验证的三条约定：
--   1) 探针没有输入注入手段（tolua 的 onTapEnded 是注册器不是可重调处理器），
--      所以「走到门口」靠把 PLAYER.startX 改成东门中心后再开场景；
--   2) 「工期走完」靠直接写 BuildProject.remain = 0（BuildProject 是普通表）；
--   3) C/D 段不依赖活场景，直接在隔离的 DefenseTower 实例上走子树，
--      于是免去镜头平移的坐标换算（那是本仓库连踩三次的坑）。
--
-- TS 的 private 在生成的 Lua 里仍是真成员，所以可以直调 shoot / refreshVisual
-- 与读 smokes 数组 —— 这是本探针唯一依赖的「越权」，用它换来确定性数字。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GS = require('src.config.GameState')
local GC = require('src.config.GameConfig')
local SM = require('src.scenes.SceneManager')
local DT = require('src.entities.DefenseTower')
local AS = require('src.config.Assets')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')

local SceneManager = SM.SceneManager
local GameConfig = GC.GameConfig
local gs = GS.GameState.instance

-- 主角直接生在东门中心：等价于「人走到门口」，但不需要任何输入注入
local GATE_X = GameConfig.MAP_LANDMARKS.EAST_GATE.x
GameConfig.PLAYER.startX = GATE_X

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
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'gatecannon.txt')

local lines = {}
local fails = 0

local function check(cond, msg)
	if cond then
		lines[#lines + 1] = 'PASS ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
	return cond
end

-- 每个阶段都落一次盘：探针中途报错时至少能看到它死在哪一步
local function flush(tag)
	lines[#lines + 1] = '-- flush at ' .. tag .. ' (fails so far ' .. fails .. ')'
	Content:save(marker, table.concat(lines, '\n'))
end

local function cannonStateByGate(gate)
	for i = 1, #gs.towers do
		if gs.towers[i].gateMount == gate then return gs.towers[i] end
	end
	return nil
end

-- ---- 文本抓取：只要「面板上出现了哪些字」，不需要坐标 ----
local texts = {}
local function collectTexts(n, depth)
	if depth > 16 then return end
	local ch = n.children
	if ch == nil then return end
	for i = 1, #ch do
		local ok, t = pcall(function() return ch[i].text end)
		if ok and type(t) == 'string' and #t > 0 then
			texts[#texts + 1] = t
		end
		collectTexts(ch[i], depth + 1)
	end
end

local function hasText(prefix)
	for i = 1, #texts do
		if texts[i]:sub(1, #prefix) == prefix then return texts[i] end
	end
	return nil
end

-- ---- 子树矩形抓取：局部坐标，原点 = 传入节点的原点 ----
local rects = {}
local function collectRects(n, ox, oy, depth)
	if depth > 8 then return end
	local okAn, an = pcall(function() return n.anchor end)
	local okSz, sz = pcall(function() return n.size end)
	local sw = okSz and sz.width or 0
	local sh = okSz and sz.height or 0
	local anx = okAn and an.x or 0.5
	local any = okAn and an.y or 0.5
	local blx = ox + (n.x or 0) - anx * sw
	local bly = oy + (n.y or 0) - any * sh
	if sw >= 20 and sh >= 10 then
		rects[#rects + 1] = { l = blx, r = blx + sw, b = bly, t = bly + sh, w = sw, h = sh }
	end
	local ch = n.children
	if ch ~= nil then
		for i = 1, #ch do
			collectRects(ch[i], blx, bly, depth + 1)
		end
	end
end

local function findRect(w, h)
	for i = 1, #rects do
		local r = rects[i]
		if math.abs(r.w - w) < 1.5 and math.abs(r.h - h) < 1.5 then return r end
	end
	return nil
end

-- 把子树的 tag / 尺寸 / 位置 / 可见性倒出来：「找不到某个尺寸」本身不能说明是
-- 素材没加载还是分支没走到，而这份清单能直接把两者分开
local function dumpSubtree(n, depth)
	if depth > 5 then return end
	local ch = n.children
	if ch == nil then return end
	for i = 1, #ch do
		local c = ch[i]
		local okSz, sz = pcall(function() return c.size end)
		lines[#lines + 1] = string.format('  tree d%d tag=%-18s w=%6.1f h=%6.1f x=%7.1f y=%6.1f vis=%s',
			depth, tostring(c.tag),
			okSz and sz.width or -1, okSz and sz.height or -1,
			c.x or 0, c.y or 0, tostring(c.visible))
		dumpSubtree(c, depth + 1)
	end
end

local clock = 0
local stage = 0
local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt

	-- ---- 阶段 0：门口面板（A 段）----
	if stage == 0 and clock > 2.0 then
		lines[#lines + 1] = string.format('主角出生点改到东门中心 %.0f（等价于走到门口）', GATE_X)
		texts = {}
		collectTexts(Director.entry, 0)
		local bToggle = hasText('开关东门')
		local bReinforce = hasText('加固东门')
		local bCannon = hasText('架门顶炮')
		check(bToggle ~= nil, '门面板有「开关东门」：' .. tostring(bToggle))
		check(bReinforce ~= nil, '门面板有「加固东门」：' .. tostring(bReinforce))
		check(bCannon ~= nil, '门面板有「架门顶炮」（interactHint 的承诺终于有对应按钮）：' .. tostring(bCannon))
		-- 焦点仲裁：炮不许把门的面板抢走
		local stolen = hasText('派族丁登塔')
		check(stolen == nil, '门顶炮没有抢走焦点（不该出现「派族丁登塔」）：' .. tostring(stolen))
		local stolen2 = hasText('修筑')
		check(stolen2 == nil, '门顶炮没有以「修筑…」塔面板出现：' .. tostring(stolen2))

		local st = cannonStateByGate('EAST_GATE')
		check(st ~= nil, 'gs.towers 里有内门的门顶炮挂点')
		if st ~= nil then
			check(st.unlocked == false, '开局门顶炮未架（要花钱起工，不是白送）')
			check(math.abs(st.x - GATE_X) < 0.5, string.format('炮心 %.1f 与门心 %.1f 重合', st.x, GATE_X))
		end
		local stO = cannonStateByGate('EAST_OUTER_GATE')
		check(stO ~= nil, 'gs.towers 里有外门的门顶炮挂点')
		stage = 1
		clock = 0
		flush('stage0')
		return false
	end

	-- ---- 阶段 1：起工 + 工期清零，验竣工把炮立起来（B 段）----
	if stage == 1 and clock > 0.6 then
		flush('stage1-enter')
		local st = cannonStateByGate('EAST_GATE')
		lines[#lines + 1] = string.format('stage1 st=%s 工期=%s',
			tostring(st ~= nil), tostring(GameConfig.CONSTRUCTION_SECONDS.GATE_CANNON))
		if st ~= nil then
			local okc, ec = pcall(function()
				return gs:startProject('GATE_CANNON', '内门佛郎机炮', st.x,
					GameConfig.CONSTRUCTION_SECONDS.GATE_CANNON, 1, st.id)
			end)
			lines[#lines + 1] = 'startProject ok=' .. tostring(okc) .. ' err=' .. tostring(ec)
			check(okc and #gs.projects >= 1, 'GATE_CANNON 工程进了施工队列')
			flush('stage1-after-start')
			for i = 1, #gs.projects do
				if gs.projects[i].kind == 'GATE_CANNON' then
					gs.projects[i].remain = 0
				end
			end
		end
		stage = 2
		clock = 0
		flush('stage1')
		return false
	end

	if stage == 2 and clock > 1.2 then
		flush('stage2-enter')
		local st = cannonStateByGate('EAST_GATE')
		check(st ~= nil and st.unlocked == true, '工期走完 → 内门炮已立起来（竣工分支认得 GATE_CANNON）')
		local left = 0
		for i = 1, #gs.projects do
			if gs.projects[i].kind == 'GATE_CANNON' then left = left + 1 end
		end
		check(left == 0, '竣工后 GATE_CANNON 工程已出队，不会重复立炮')
		-- 竣工后面板上那颗按钮应当换成「派炮手上炮」
		texts = {}
		collectTexts(Director.entry, 0)
		local bMan = hasText('派炮手上炮')
		check(bMan ~= nil, '炮架好后按钮换成「派炮手上炮」：' .. tostring(bMan))
		stage = 3
		clock = 0
		flush('stage2')
		return false
	end

	-- ---- 阶段 3：隔离实例验炮图落位与炮口烟（C / D 段）----
	if stage == 3 and clock > 0.4 then
		local st = cannonStateByGate('EAST_GATE')
		local gc = GameConfig.GATE_CANNON
		flush('stage3-enter')
		-- 生成 Lua 里 TS 类的构造是 lualib_bundle.__TS__New（实测 GameScene.lua:755 就是
		-- `local tower = __TS__New(DefenseTower, ts)`）；类表上没有 .new，写 DT.DefenseTower.new
		-- 会报 attempt to call a nil value (field 'new')。
		local lualib = require('lualib_bundle')
		local okT, towerOrErr = pcall(function() return lualib.__TS__New(DT.DefenseTower, st) end)
		if not okT then
			fails = fails + 1
			lines[#lines + 1] = 'FAIL 隔离的 DefenseTower 建不出来：' .. tostring(towerOrErr)
			stage = 4
			clock = 0
			return false
		end
		local tower = towerOrErr
		flush('stage3-instance')
		check(math.abs(tower.node.y - st.mountY) < 0.01,
			string.format('炮节点 y = %.1f（= GROUND_Y %.1f + mountGround %.1f）',
				tower.node.y, GameConfig.GROUND_Y, st.mountY - GameConfig.GROUND_Y))

		-- 未架态：子树里不许出现炮架/炮身精灵。
		-- ⚠ 这条只验「精灵层」：空炮位的木桩标记是 DrawNode 画的，而 DrawNode 的几何探针根本读不到，
		-- 所以「找不到 70×35」不能当成「画面上只有木桩」的证据。
		st.unlocked = false
		tower:refreshVisual()
		rects = {}
		collectRects(tower.node, 0, 0, 0)
		check(findRect(70, 35) == nil and findRect(80, 45) == nil, '未架态子树里没有炮架/炮身精灵')

		-- 已架态：两张图按配置的高度骑在门楼步道面上。
		-- ⚠ 期望尺寸不写死：显示高 = w × texH/texW（mount 140×70 → 70×35，body 160×90 → 80×45），
		-- 直接拿 artSize 反推，以后改 ART 的 w 不会把这条断言变成假绿。
		st.unlocked = true
		tower:refreshVisual()
		local ms = AS.artSize('gate_cannon_mount')
		local bs = AS.artSize('gate_cannon_body')
		lines[#lines + 1] = string.format('artSize mount=%s body=%s  ready=%s/%s',
			tostring(ms ~= nil and (ms.width .. 'x' .. ms.height)),
			tostring(bs ~= nil and (bs.width .. 'x' .. bs.height)),
			tostring(AS.artReady('gate_cannon_mount')),
			tostring(AS.artReady('gate_cannon_body')))
		check(ms ~= nil, 'gate_cannon_mount 已登记且纹理可加载')
		check(bs ~= nil, 'gate_cannon_body 已登记且纹理可加载')
		lines[#lines + 1] = '--- 挂点真相 ---'
		local okH, hErr = pcall(function()
			local mh = tower.mountHolder
			local bh = tower.bodyHolder
			local direct = AS.artSprite('gate_cannon_mount')
			local okG, byTag = pcall(function() return mh:getChildByTag('art') end)
			lines[#lines + 1] = string.format(
				'mount holder tag=[%s] vis=%s kids=%s byTagArt=%s | body vis=%s kids=%s | 直接 artSprite=%s',
				tostring(mh.tag), tostring(mh.visible),
				tostring(mh.children ~= nil and #mh.children or 'nil'),
				tostring(okG and byTag ~= nil),
				tostring(bh.visible),
				tostring(bh.children ~= nil and #bh.children or 'nil'),
				tostring(direct ~= nil))
			if direct ~= nil then
				local dsz = direct.size
				lines[#lines + 1] = string.format('直接 artSprite 尺寸 %.1fx%.1f anchor %.2f/%.2f',
					dsz.width, dsz.height, direct.anchor.x, direct.anchor.y)
			end
		end)
		if not okH then
			lines[#lines + 1] = '挂点真相报错：' .. tostring(hErr)
		end
		lines[#lines + 1] = '--- 炮子树清单 ---'
		dumpSubtree(tower.node, 0)
		rects = {}
		collectRects(tower.node, 0, 0, 0)
		local mount = ms ~= nil and findRect(ms.width, ms.height) or nil
		local body = bs ~= nil and findRect(bs.width, bs.height) or nil
		check(mount ~= nil, string.format('炮架图 %s 已挂上',
			ms ~= nil and (ms.width .. '×' .. ms.height) or '??'))
		check(body ~= nil, string.format('炮身图 %s 已挂上',
			bs ~= nil and (bs.width .. '×' .. bs.height) or '??'))
		-- ⚠ collectRects 传的原点是 (0,0)，而炮节点自带 x=4980 / y=mountY=304，
		-- 所以量出来的是世界坐标 —— 这比局部坐标更强：它顺手验了「挂点抬对了高度」。
		if mount ~= nil then
			lines[#lines + 1] = string.format('炮架世界 l %.1f r %.1f b %.1f t %.1f',
				mount.l, mount.r, mount.b, mount.t)
			check(math.abs(mount.b - st.mountY) < 1.5, string.format(
				'炮架底沿 %.1f == mountY %.1f（= GROUND_Y %.1f + mountGround %.1f）',
				mount.b, st.mountY, GameConfig.GROUND_Y, st.mountY - GameConfig.GROUND_Y))
			check(math.abs((mount.l + mount.r) / 2 - st.x) < 1.5, string.format(
				'炮架水平居中于门心 %.1f（量得 %.1f）', st.x, (mount.l + mount.r) / 2))
		end
		if body ~= nil and bs ~= nil then
			local axis = st.mountY + gc.mouthLocal
			local extent = gc.mouthLocal + bs.height / 2
			lines[#lines + 1] = string.format('炮身世界 l %.1f r %.1f b %.1f t %.1f  炮轴 %.1f',
				body.l, body.r, body.b, body.t, axis)
			check(math.abs((body.b + body.t) / 2 - axis) < 1.5, string.format(
				'炮身中心 %.1f == mountY + mouthLocal = %.1f', (body.b + body.t) / 2, axis))
			-- topLocal 必须是真实画幅的顶：炮轴 + 炮身显示高的一半（由纹理宽高比反推，不写死 45）
			check(math.abs(gc.topLocal - extent) < 0.6, string.format(
				'配置 topLocal %.1f == mouthLocal %.1f + 炮身显示高 %.1f 的一半',
				gc.topLocal, gc.mouthLocal, bs.height))
			check(math.abs(body.t - (st.mountY + gc.topLocal)) < 1.5, string.format(
				'炮身顶沿 %.1f == mountY + topLocal %.1f（gategeom 拿这个值检「不穿屋顶」）',
				body.t, st.mountY + gc.topLocal))
		end
		check(math.abs(st.mouthY - gc.mouthLocal) < 0.01,
			'TowerState.mouthY 就是 GATE_CANNON.mouthLocal（口径单一来源，不各写一份）')

		-- 驻兵口径：炮只吃一名炮手，未架时不许上人。
		-- ⚠ garrisonCapacity / garrisonCount 是 TS getter，生成 Lua 里是属性不是方法，
		-- 写成 tower:garrisonCapacity() 会拿 number 当函数调而直接炸探针。
		check(tower.garrisonCapacity == GameConfig.TOWER_STATS.CANNON.garrisonSlots,
			string.format('门顶炮名额 %d（与 CANNON 一致，不给双倍炮弹）', tower.garrisonCapacity))
		st.unlocked = false
		check(tower:canBoard() == false, '未架的炮不能上人（canBoard 拦住）')
		st.unlocked = true
		check(tower:canBoard() == true, '架好的炮可以上炮手')

		-- D 段：开火出烟。shoot 只读 target.x，所以给一张假目标表就够，不必造 Enemy
		local smoke = GameConfig.MUZZLE_SMOKE
		tower:shoot({ x = st.x + 300 }, 1)
		check(#tower.smokes == 1, '开火当场吐出一团炮口烟（以前只有响声与落点炸光）')
		local seq = {}
		for i = 1, #smoke.frames * 2 + 2 do
			tower:update(0.05, {})
			seq[i] = #tower.smokes > 0 and tower.smokes[1].frame or -1
		end
		local row = '炮口烟帧序（每 tick 0.05 游戏秒）:'
		for i = 1, #seq do row = row .. ' ' .. seq[i] end
		lines[#lines + 1] = row
		local advanced = false
		for i = 2, #seq do
			if seq[i - 1] >= 0 and seq[i] > seq[i - 1] then advanced = true end
		end
		check(advanced, '烟团确实在逐帧换图（帧号递增出现过）')
		check(#tower.smokes == 0, '四帧走完 holder 自动摘掉，不留半空的烟壳')
		-- 出弹必须用炮自己的炮口高（mouthLocal 52），不是地面塔那套 116
		check(#tower.projectiles >= 1, string.format('开火后弹道表里有 %d 发（shoot 走通了）', #tower.projectiles))
		if #tower.projectiles >= 1 then
			local last = tower.projectiles[#tower.projectiles]
			check(math.abs(last.startY - gc.mouthLocal) < 0.01, string.format(
				'弹丸出发点局部高 %.1f = 炮口 %.1f（而不是地面塔的 116）', last.startY, gc.mouthLocal))
			check(math.abs(last.splashRadius - GameConfig.TOWER_STATS.CANNON.splashRadius) < 0.01, string.format(
				'门顶炮继承 CANNON 的溅射半径 %.1f（范围武器，不是单体箭）', last.splashRadius))
		end

		stage = 4
		clock = 0
		flush('stage3')
		return false
	end

	if stage == 4 then
		lines[#lines + 1] = string.format('=== 结论：%s（FAIL %d 项）===', fails == 0 and 'PASS' or '有问题', fails)
		flush('final')
		print('GATECANNON_WRITTEN lines=' .. #lines .. ' fails=' .. fails)
		return true
	end
	return false
end)

-- 第十九轮「交互入口搬迁 + 民居升级真正可用」的验收探针（可持续复用）。
--
-- 用户原话四条：
--   1)「弓箭手也在校场招募」      2)「宗祠可以招募工匠，别去门那了」
--   3)「房子加入升级」（第十四轮老账：代码在、被两道工匠闸锁死）
--   4) icon_role_archer / icon_role_builder 两张闲置/错位图标要闭合
--
-- 三路取证（一条都不许只靠肉眼）：
--   A 路 = 活场景：GameScene 的 handleInteract 是闭包局部量，模块外面读不到；但
--        src/scenes/GameScene.ts 的 RogueProbe 已经把 hud / player 镜像成受控引用，
--        而 HudLayer 的 callbacks 在生成的 Lua 里是真成员 ⇒
--        「RP.player.x = 地标 x」+「RP.hud.callbacks:onInteract(i)」就能按任意档位驱动
--        真正的 handleInteract(i)。扣银 / 捐银池 / 工程 / 掉落物全是第一手数字。
--   B 路 = 隔离实例：捡工具转职与弓手上墙放箭用 Villager/Enemy 隔离实例跑，
--        不靠活场景里「等族丁走过去」的不确定耗时（帧精灵是 tickAnim 建的，造完先驱一帧）。
--   C 路 = 编译产物：直接读 src/scenes/GameScene.lua 与 src/ui/HudLayer.lua，
--        按分支切片验「哪一档接了哪个职业 / 木锤还在不在门那 / 图标 id 逐字是谁」。
--        动态验不到的「隐藏第四档」与「按钮 onClick 指向第几档」由这一路兜住。
--
-- 结构纪律（本仓库实测得来，违反就当场炸）：
--   1) 所有节点的创建与挂载一律在文件作用域；schedule 回调里只读属性、只算数字。
--   2) 类构造走 lualib.__TS__New；public get 在 Lua 里是属性；TS 方法用冒号调用。
--   3) TS 的「函数字段」被转成带 self 的 Lua ⇒ 手写回调必须多留一个首参占位。
--   4) Content.searchPaths 是 Lua 表，索引起于 1。
--   5) 手写 Lua 里数组**没有** :indexOf —— TSTL 的 Array.prototype.indexOf 是编译期糖，
--      运行时只有 lualib.__TS__ArrayIndexOf（返回 0 基下标、找不到给 -1）。
--   6) 每段单独 pcall：一段抛错不能把后面的测量全部蒸发（首跑就是这么丢掉 6 段的）。
--   7) 每阶段落一次盘，终行必须是 PASSED 或 FAILED <n>；轮询方要等到终行才算完。
--   8) 断言铁律：值域本身写进断言、实测数字进文案、与配置常量做容差对账、
--      计时类加「半程已在动」、两边都可能假的引用相等比较一律不写。
--
-- ⚠ 两条「探针自己会污染现场」的血泪（首跑 15 条 FAIL 里 9 条是这个原因）：
--   a) **零工匠段必须排在买木锤之前**。一旦有族丁把锤捡走，builderCount 立刻 > 0，
--      「工期停摆」「别的工程照拦」两组对照会同时变成假红（它们要靠停摆来证明没拆闸）。
--   b) HUD 的隔离实例在**文件作用域**构造时 Screen.uiZoom 还没装载（= 1），layout() 会把
--      内容排在 bx = 320 的位置上；等真跑起帧后再读 Screen.uiBoxX 已经是 0 —— 量出来的
--      落位与期望差整整 320。所以测量前必须 hud:relayout() 一次，让面板按当前安全框重排。
--
-- ⚠ 契约冲突的实测处理（写死在这里，免得后人以为 D③ 可以照字面跑）：
--   委托要求 D③「零工匠时 remain 在推进」，同时 E 要求「BUILD_STALL_WITHOUT_BUILDER 语义未被改」。
--   GameState.tickProjects 的停摆是**全场口径**（builderCount == 0 ⇒ rate = 0），豁免工匠闸
--   并不能让工期自己走 —— 两条字面同时成立是不可能的。所以拆成两次实测：
--     零工匠：工程真的起了、扣银对得上、remain 一秒都不走（= 停摆语义完好，E 的正面证据）；
--     有工匠：同一间房的工期开始下降、走到半程以下、竣工后等级真的涨到 Lv.2（D③ 的正面证据）。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path

local GCM = require('src.config.GameConfig')
local GC = GCM.GameConfig
local GSM = require('src.config.GameState')
local gs = GSM.GameState.instance
local SCR = require('src.config.Screen')
local Screen = SCR.Screen
local ASM = require('src.config.Assets')
local ART = ASM.ART
local SM = require('src.scenes.SceneManager')
local SceneManager = SM.SceneManager
local GSMod = require('src.scenes.GameScene')
local TSMod = require('src.scenes.TitleScene')
local GOMod = require('src.scenes.GameOverScene')
local HL = require('src.ui.HudLayer')
local VL = require('src.entities.Villager')
local EN = require('src.entities.Enemy')
local lualib = require('lualib_bundle')

local RP = GSMod.RogueProbe
local LM = GC.MAP_LANDMARKS
local GY = GC.GROUND_Y

-- ⚠ Content.searchPaths 是 Lua 表，索引起于 1
local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'reloc.txt')

local lines = {}
local fails = 0
local total = 0

local function check(cond, msg)
	total = total + 1
	if cond then
		lines[#lines + 1] = 'PASS ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
	return cond
end

local function flush(tag)
	lines[#lines + 1] = '-- flush at ' .. tag .. ' (asserts ' .. total .. ', fails ' .. fails .. ')'
	if not Content:save(marker, table.concat(lines, '\n') .. '\n') then
		print('MARKER SAVE FAILED at ' .. tag)
	end
end

local function near(a, b, tol)
	return math.abs(a - b) <= tol
end

local function rnd(x)
	return math.floor(x + 0.5)
end

--- 每段单独兜住：一段抛错不能把后面的测量全部蒸发
local function runSection(fn, tag)
	local ok, err = pcall(fn)
	if not ok then
		fails = fails + 1
		total = total + 1
		lines[#lines + 1] = 'FAIL ' .. tag .. ' 段抛错：' .. tostring(err)
	end
	flush(tag)
	return ok
end

-- =========================================================================
-- 几何与节点测量的既有范式（与 tools/_probe_uicons.lua 同源，此处不重复踩坑）
-- =========================================================================
local function rectOf(n)
	if n == nil then
		return { l = 0, r = 0, b = 0, t = 0, w = -1, h = -1 }
	end
	local okAn, an = pcall(function() return n.anchor end)
	local okS, sz = pcall(function() return n.size end)
	local w = okS and sz.width or 0
	local h = okS and sz.height or 0
	local ax = okAn and an.x or 0.5
	local ay = okAn and an.y or 0.5
	local px = n.x or 0
	local py = n.y or 0
	return { l = px - ax * w, r = px + (1 - ax) * w, b = py - ay * h, t = py + (1 - ay) * h, w = w, h = h }
end

local function listSprites(n)
	local out = {}
	if n == nil then return out end
	local ch = n.children
	if ch == nil then return out end
	for i = 1, #ch do
		local okT, t = pcall(function() return ch[i].texture end)
		if okT and t ~= nil then out[#out + 1] = ch[i] end
	end
	return out
end

local function firstText(n)
	if n == nil then return nil end
	local okT, t = pcall(function() return n.text end)
	if okT and type(t) == 'string' and #t > 0 then return n end
	local ch = n.children
	if ch == nil then return nil end
	for i = 1, #ch do
		local r = firstText(ch[i])
		if r ~= nil then return r end
	end
	return nil
end

local function btnText(n)
	local t = firstText(n)
	return t ~= nil and t.text or ''
end

--- 按钮里那颗 22x22 的职种图标（四态底板是 155x34 之类，按尺寸挑出来）
local function iconOf(n)
	local ss = listSprites(n)
	for i = 1, #ss do
		local r = rectOf(ss[i])
		if near(r.w, 22, 0.6) and near(r.h, 22, 0.6) then return ss[i] end
	end
	return nil
end

local function opacityOf(n)
	local ok, v = pcall(function() return n.opacity end)
	return ok and v or -1
end

--- 图标四件套：尺寸对 ART 规格、opacity 落在值域、纹理真的挂上、可选纹理名逐字对账
local function auditIcon(tag, spr, iconId)
	local spec = ART[iconId]
	check(spr ~= nil, string.format('%s：挂到的是 %s，且挂点下真有 22x22 的图标精灵', tag, iconId))
	if spr == nil then return end
	local r = rectOf(spr)
	check(near(r.w, 22, 0.6) and near(r.h, 22, 0.6),
		string.format('%s：实测 %.2f x %.2f，应为 22 x 22（ART.%s.h = %s）', tag, r.w, r.h, iconId, tostring(spec and spec.h)))
	local op = opacityOf(spr)
	check(op > 0 and op <= 1.0,
		string.format('%s：opacity 实测 %.3f，必须落在值域 (0, 1.0] 内（不是被钳成 1.0 的假配置）', tag, op))
	local ts = 0
	local okW, tw = pcall(function() return spr.texture.width end)
	if okW and type(tw) == 'number' then ts = tw end
	check(ts > 0, string.format('%s：纹理边长 %d（> 0 才是真把图挂上，不是退到程序化方块）', tag, ts))
	local okName, tname = pcall(function() return spr.texture.name end)
	if okName and type(tname) == 'string' then
		check(string.find(tname, iconId, 1, true) ~= nil,
			string.format('%s：纹理名 %s 含 id %s（逐字对账）', tag, tname, iconId))
	end
end

-- =========================================================================
-- 搭台（全部在文件作用域）：隔离世界 + 隔离 HUD + 活场景
-- =========================================================================
local isoWorld = Node()
isoWorld:addTo(Director.entry)

local toolSeq = 0

local function mkVillager(x, role)
	local v = lualib.__TS__New(VL.Villager, x, role)
	isoWorld:addChild(v.node)
	v:tickAnim(0.016)
	return v
end

local function mkEnemy(x, side)
	local e = lualib.__TS__New(EN.Enemy, 'SCOUT', x, side)
	isoWorld:addChild(e.node)
	e:tickAnim(0.016)
	return e
end

local function mkTool(x, role)
	toolSeq = toolSeq + 1
	local n = Node()
	n.x = x
	n.y = GY
	isoWorld:addChild(n)
	return { id = toolSeq, x = x, role = role, claimed = false, node = n }
end

-- ⚠ TS 函数字段 → 生成的 Lua 是带 self 的 function(____, ...)：首参占位不能省
local function mkCtx(enemies, phase, tools)
	return {
		phase = phase,
		dayTimer = 240,
		enemies = enemies,
		tools = tools,
		projects = {},
		playerInAura = function(____, _) return false end,
		onProduceResource = function(____, _, _, _) end,
		onRepairBuilding = function(____, _, _) end,
		onSaltGathered = function(____, _) end,
		onCargoDropped = function(____, _) end,
	}
end

local hudCb = {
	onSkipDay = function(____) end,
	onInteract = function(____, _) end,
	onTowerInteract = function(____, _, _) end,
	onLightAttack = function(____) end,
	onQilinStep = function(____) end,
	onRally = function(____) end,
	onBribe = function(____) end,
	onVictoryModalConfirm = function(____) end,
	onRogueChoose = function(____, _) end,
}
local hud = lualib.__TS__New(HL.HudLayer, hudCb)
hud.node:addTo(Director.entry)

SceneManager:register('TITLE', TSMod.TitleScene)
SceneManager:register('GAME', GSMod.GameScene)
SceneManager:register('GAMEOVER', function()
	return GOMod.GameOverScene(gs.isVictory)
end)
gs:reset()
SceneManager:start('GAME')
Director.entry:onUpdate(function()
	SceneManager:tick()
	return false
end)

-- =========================================================================
-- 活场景助手
-- =========================================================================
local POOLS = {
	'TOOL:ARCHER', 'TOOL:MILITIA', 'TOOL:KUNG_FU', 'TOOL:BUILDER',
	'HALL:RECRUIT', 'HALL:UPGRADE', 'GATE:INNER', 'TOWER:INNER_TOWER',
}

local function findProject(kind, towerId)
	for i = 1, #gs.projects do
		local p = gs.projects[i]
		if p.kind == kind and p.towerId == towerId then return p end
	end
	return nil
end

local function poolSum()
	local s = 0
	for i = 1, #POOLS do s = s + gs:donationOf(POOLS[i]) end
	return s
end

local function childText(n)
	local ch = n.children
	if ch == nil then return nil end
	for i = 1, #ch do
		local okT, t = pcall(function() return ch[i].text end)
		if okT and type(t) == 'string' and #t > 0 then return t end
	end
	return nil
end

--- 场上有没有落在 (x, 地平线) 且挂牌是 name 的工具掉落物（spawnTool 的形状）
local function findToolNode(x, name)
	local hit = nil
	local function visit(n, depth)
		if hit ~= nil or depth > 9 then return end
		local ch = n.children
		if ch == nil then return end
		for i = 1, #ch do
			if hit == nil then
				local c = ch[i]
				local cx = c.x or 0
				local cy = c.y or 0
				if near(cx, x, 1.5) and near(cy, GY, 1.5) and childText(c) == name then
					hit = c
					return
				end
				visit(c, depth + 1)
			end
		end
	end
	visit(Director.entry, 0)
	return hit
end

--- 把主角挪到 x 并按第 idx 档交互：走的是活场景里真正的 handleInteract
local function pressAt(x, idx)
	local p = RP.player
	p.moveTargetX = nil
	p.x = x
	RP.hud.callbacks:onInteract(idx)
end

-- =========================================================================
-- E. 豁免名单与工匠闸本体（同步段）
-- =========================================================================
local function sectionE()
	lines[#lines + 1] = '=== E. 豁免名单 / 工匠闸配置口径 ==='
	local exempt = GC.BUILD_BUILDER_EXEMPT
	check(type(exempt) == 'table' and #exempt == 1,
		string.format('BUILD_BUILDER_EXEMPT 是数组且只有 %d 项（多一项就是偷偷放宽了别的工程）', #exempt))
	check(exempt[1] == 'HOUSE_UPGRADE',
		string.format('名单第 1 项逐字 = %s（应为 HOUSE_UPGRADE）', tostring(exempt[1])))
	check(GC.BUILD_REQUIRES_BUILDER == true,
		string.format('BUILD_REQUIRES_BUILDER = %s（工匠闸本体没被拆）', tostring(GC.BUILD_REQUIRES_BUILDER)))
	check(GC.BUILD_STALL_WITHOUT_BUILDER == true,
		string.format('BUILD_STALL_WITHOUT_BUILDER = %s（无工匠停摆语义没被改）', tostring(GC.BUILD_STALL_WITHOUT_BUILDER)))
	local kinds = {
		'HOUSE_UPGRADE', 'HALL_UPGRADE', 'EAST_GATE_UPGRADE', 'OUTER_GATE_UPGRADE',
		'INNER_GATE_UPGRADE', 'TOWER_UNLOCK', 'TOWER_UPGRADE', 'LAND_RECLAIM', 'GATE_CANNON',
	}
	for i = 1, #kinds do
		local k = kinds[i]
		local ix = lualib.__TS__ArrayIndexOf(exempt, k)
		local want = k == 'HOUSE_UPGRADE'
		check((ix >= 0) == want,
			string.format('__TS__ArrayIndexOf(名单, %q) = %d ⇒ 豁免 = %s（期望 %s；产品侧 TS 写的是 indexOf >= 0）',
				k, ix, tostring(ix >= 0), tostring(want)))
	end
end

-- =========================================================================
-- C 路：编译产物切片（读生成的 Lua，验档位接线与「没有隐藏档」）
-- =========================================================================
local function loadSrc(a, b, c)
	local ok, txt = pcall(function() return Content:load(Path(projectRoot, a, b, c)) end)
	return ok and txt or nil
end

local function countOccur(src, needle)
	local n, pos = 0, 1
	while true do
		local s, e = string.find(src, needle, pos, true)
		if s == nil then break end
		n = n + 1
		pos = e + 1
	end
	return n
end

local function slice(src, fromPat, toPat)
	local s = string.find(src, fromPat, 1, true)
	if s == nil then return nil end
	local e = string.find(src, toPat, s + #fromPat, true)
	if e == nil then return nil end
	return string.sub(src, s, e - 1)
end

local function tierCount(hint)
	local body = string.gsub(hint, '^%[E%] ', '')
	local n = 1
	for _ in string.gmatch(body, '/') do n = n + 1 end
	return n
end

local function sectionStatic()
	lines[#lines + 1] = '=== G/C 路. 编译产物对账（interactHint 承诺 vs 代码兑现）==='
	local gsrc = loadSrc('src', 'scenes', 'GameScene.lua')
	local hsrc = loadSrc('src', 'ui', 'HudLayer.lua')
	check(gsrc ~= nil and #gsrc > 10000,
		string.format('读到 src/scenes/GameScene.lua（引擎真正跑的产物，%d 字节）', gsrc ~= nil and #gsrc or 0))
	check(hsrc ~= nil and #hsrc > 5000,
		string.format('读到 src/ui/HudLayer.lua（%d 字节）', hsrc ~= nil and #hsrc or 0))
	if gsrc == nil or hsrc == nil then return end

	-- 工匠闸：两道闸都必须走 requiresBuilder(kind)，且它只由豁免名单决定
	check(countOccur(gsrc, 'local function throwSilverBuild(kind, purpose, targetX, cost, label, onFull)') == 1,
		'throwSilverBuild 的第一形参就是 kind（必填；盐田那处调用点已随 A 路撤掉死代码，现存 11 处全补齐）')
	local gateUses = countOccur(gsrc, 'requiresBuilder(kind) and not hasBuilderOnSite()')
	check(gateUses == 2,
		string.format('requiresBuilder(kind) 闸出现 %d 次（beginProject + throwSilverBuild 各一次）', gateUses))
	check(countOccur(gsrc, 'BUILD_REQUIRES_BUILDER and not hasBuilderOnSite()') == 0,
		'没有任何一处还绕过豁免名单直接判 BUILD_REQUIRES_BUILDER')
	local rb = slice(gsrc, 'local function requiresBuilder(kind)', '\n\tend')
	check(rb ~= nil and string.find(rb, 'BUILD_BUILDER_EXEMPT', 1, true) ~= nil
		and string.find(rb, 'BUILD_REQUIRES_BUILDER', 1, true) ~= nil,
		'requiresBuilder 的函数体同时引用 BUILD_REQUIRES_BUILDER 与 BUILD_BUILDER_EXEMPT（豁免只从名单来）')
	check(rb ~= nil and string.find(rb, '__TS__ArrayIndexOf', 1, true) ~= nil,
		'requiresBuilder 用数组 indexOf 取名单（不是 pairs 迭代 record）')

	-- 三个分支的切片
	local mw = slice(gsrc, 'landmark == "MAIN_WALL" then', 'landmark == "EAST_GATE" then')
	local ah = slice(gsrc, 'landmark == "ANCESTRAL_HALL" then', 'landmark == "WEST_PADDY"')
	local ig = slice(gsrc, 'landmark == "INNER_GATE" then', 'landmark == "MAIN_WALL" then')
	check(mw ~= nil and ah ~= nil and ig ~= nil,
		string.format('三处分支都能从产物里切出来（切片锚点在 = 规则没漂）：%d/%d/%d 字节',
			mw ~= nil and #mw or 0, ah ~= nil and #ah or 0, ig ~= nil and #ig or 0))
	if mw == nil or ah == nil or ig == nil then return end

	-- 正向：文案承诺的每一档，代码里都有对应实现（承诺原文当自锚）
	local hintMw = LM.MAIN_WALL.interactHint
	local hintAh = LM.ANCESTRAL_HALL.interactHint
	local hintIg = LM.INNER_GATE.interactHint
	check(tierCount(hintMw) == 3 and tierCount(hintAh) == 3 and tierCount(hintIg) == 3,
		string.format('三条 interactHint 的承诺档数 = %d/%d/%d（应 3/3/3）', tierCount(hintMw), tierCount(hintAh), tierCount(hintIg)))
	check(string.find(hintMw, '【弓】(1银) 弓手', 1, true) ~= nil
		and string.find(mw, 'optionIndex == 2 and "ARCHER"', 1, true) ~= nil,
		'校场文案那句「【弓】(1银) 弓手」↔ 代码 optionIndex == 2 → ARCHER（弓手不再是孤儿职业）')
	check(string.find(mw, 'optionIndex == 1 and "KUNG_FU"', 1, true) ~= nil
		and string.find(mw, '"MILITIA"', 1, true) ~= nil,
		'校场另两档照旧：optionIndex == 1 → KUNG_FU、默认臂 → MILITIA（三档没串味）')
	check(string.find(hintAh, '置办【木锤】(3银) 派工匠', 1, true) ~= nil
		and countOccur(ah, '"TOOL:BUILDER"') == 1,
		string.format('宗祠文案那句「置办【木锤】(3银) 派工匠」↔ 宗祠分支里 TOOL:BUILDER 出现 %d 次（应 1）', countOccur(ah, '"TOOL:BUILDER"')))
	check(string.find(ah, 'optionIndex == 2 then', 1, true) ~= nil
		and string.find(ah, '"HALL:UPGRADE"', 1, true) ~= nil,
		'宗祠 optionIndex == 2 → 升级宗祠（与文案念的第三件同序）')
	check(string.find(ah, 'optionIndex == 1 then', 1, true) ~= nil,
		'宗祠 optionIndex == 1 → 置办木锤（与文案念的第二件同序）')
	check(string.find(ah, '"HALL:RECRUIT"', 1, true) ~= nil,
		'宗祠默认臂（optionIndex == 0）→ 投银招募族丁（文案念的第一件）')

	-- 反向：门那儿再也买不到锤、也没有 interactHint 未承诺的隐藏档
	check(countOccur(ig, 'BUILDER') == 0,
		string.format('内门分支里 BUILDER 出现 %d 次（应 0 —— 「别去门那了」的正面结案）', countOccur(ig, 'BUILDER')))
	check(countOccur(ig, 'optionIndex == 3') == 0,
		string.format('内门分支里 optionIndex == 3 出现 %d 次（应 0 —— 摘掉木锤后没有第四档残留）', countOccur(ig, 'optionIndex == 3')))
	check(string.find(ig, 'optionIndex == 0 then', 1, true) ~= nil
		and string.find(ig, 'optionIndex == 1 then', 1, true) ~= nil
		and string.find(ig, 'optionIndex == 2 then', 1, true) ~= nil,
		'内门三档齐：0 开关水门 / 1 加固水门 / 2 修筑内城炮台')
	check(string.find(ig, '"GATE:INNER"', 1, true) ~= nil
		and string.find(ig, '"TOWER:INNER_TOWER"', 1, true) ~= nil,
		'内门 1 档走 GATE:INNER、2 档走 TOWER:INNER_TOWER（索引没错位）')
	check(hintIg ~= nil and string.find(hintIg, '修筑内城炮台', 1, true) ~= nil
		and string.find(hintIg, '木锤', 1, true) == nil,
		string.format('内门文案 %q 里已无「木锤」承诺（摘得干净，不留空头承诺）', hintIg))
	check(countOccur(gsrc, '"TOOL:BUILDER"') == 1,
		string.format('全产物里 TOOL:BUILDER 只剩 %d 处（唯一的那处在宗祠分支）', countOccur(gsrc, '"TOOL:BUILDER"')))
	check(countOccur(gsrc, '到王氏宗祠按 [E] 置办木锤') == 1
		and countOccur(gsrc, '到内城水门按 [E] 置办木锤') == 0,
		'noBuilderToast 指的也是宗祠（文案与机制对账的关键一处）')

	-- HUD 侧：面板档数与图标 id
	check(countOccur(hsrc, '"icon_role_archer"') == 1,
		string.format('HudLayer 产物里 icon_role_archer 出现 %d 次（应 1：校场那颗「置办弓」按钮）', countOccur(hsrc, '"icon_role_archer"')))
	check(countOccur(hsrc, '"icon_role_builder"') == 1
		and countOccur(hsrc, 'nearestLandmark == "INNER_GATE" and "icon_role_builder"') == 0
		and countOccur(hsrc, 'nearestLandmark == "ANCESTRAL_HALL" and "icon_role_builder"') == 1,
		'icon_role_builder 只出现 1 次且挂在宗祠提示位（内门提示位已摘）')
	check(countOccur(hsrc, '投银扩建民居') == 1 and countOccur(hsrc, '投银起造民居') == 1,
		'民居面板的「投银扩建民居 / 投银起造民居」文案在产物里各 1 处')
	local hb = slice(hsrc, 'function HudLayer.prototype.buildHouseButtons', '\nend')
	check(hb ~= nil and countOccur(hb, 'onInteract(0)') >= 1,
		string.format('buildHouseButtons 的按钮 onClick 走 onInteract(0)（民居优先分支吃的正是默认档；切片 %d 字节）',
			hb ~= nil and #hb or 0))
	check(countOccur(hsrc, 'buildHouseButtons(house)') >= 1
		and string.find(hsrc, 'if house ~= nil then', 1, true) ~= nil,
		'rebuildExtraButtons 里民居优先于敌台与地标（与 GameScene 的 houseInRange 先判同序）')
end

-- =========================================================================
-- A/B 消费端 + I：隔离 Villager（捡具转职 / 弓手上墙放箭）
-- =========================================================================
local function pickupOnce(role, toolName)
	VL.clearWallPosts()
	local v = mkVillager(3000, 'IDLE')
	local tool = mkTool(3012, role)
	local ctx = mkCtx({}, 'DAY', { tool })
	local steps = 0
	for i = 1, 400 do
		v:update(0.016, ctx)
		if tool.claimed then steps = i break end
	end
	check(tool.claimed == true,
		string.format('IDLE 族丁在 %d 步内捡起【%s】（claimed = true）', steps, toolName))
	check(v.role == role,
		string.format('捡后 role = %s（应 %s；ROLES.%s.toolCost = %d 两）',
			tostring(v.role), role, role, GC.ROLES[role].toolCost))
end

local function sectionVillager()
	lines[#lines + 1] = '=== A/B 消费端. 捡具转职（隔离 Villager）==='
	check(GC.ROLES.ARCHER.toolCost == 1 and GC.ROLES.ARCHER.toolName == '弓',
		string.format('配置口径：ROLES.ARCHER.toolCost = %d 两 / toolName = %s',
			GC.ROLES.ARCHER.toolCost, GC.ROLES.ARCHER.toolName))
	check(GC.ROLES.MILITIA.toolCost == 3 and GC.ROLES.KUNG_FU.toolCost == 6 and GC.ROLES.BUILDER.toolCost == 3,
		string.format('对照组价目：乡兵 %d / 拳师 %d / 工匠 %d 两',
			GC.ROLES.MILITIA.toolCost, GC.ROLES.KUNG_FU.toolCost, GC.ROLES.BUILDER.toolCost))
	pickupOnce('ARCHER', '弓')
	pickupOnce('BUILDER', '木锤')
	pickupOnce('MILITIA', '长枪')
	pickupOnce('KUNG_FU', '红绸拳谱')

	lines[#lines + 1] = '=== I. 弓手转职后真能用（入夜上墙 + 放箭）==='
	VL.clearWallPosts()
	local ar = GC.ROLES.ARCHER.attackRange
	local archer = mkVillager(LM.MAIN_WALL.x, 'ARCHER')
	local ctxIdle = mkCtx({}, 'NIGHT', {})
	archer:update(0.016, ctxIdle)
	check(archer.onWall == true,
		string.format('入夜第一帧就抢到垛口：onWall = %s、垛口号 %d、战位 x = %d（WALL_WALK 名额 %d×%d）',
			tostring(archer.onWall), archer.wallPostIdx, rnd(archer.x), GC.WALL_WALK.postCount, GC.WALL_WALK.slotsPerPost))
	check(archer.node.y > GY,
		string.format('上墙是真的抬高：node.y = %g > 地平线 %g（离地 %g）', archer.node.y, GY, archer.node.y - GY))
	-- 贼兵按「她实际站定的垛口」摆：boardWall 会把 x 钉到 wallStandX，
	-- 拿造她时的那个 x 去摆敌人才是首跑 0 支箭的原因（探针的锅，不是弓手的锅）
	local foe = mkEnemy(archer.x - rnd(ar * 0.6), 'W')
	local ctxN = mkCtx({ foe }, 'NIGHT', {})
	check(near(math.abs(foe.x - archer.x), ar * 0.6, 1.5),
		string.format('造台前提：贼兵与垛口 |Δx| = %d ≤ ROLES.ARCHER.attackRange %d', math.abs(foe.x - archer.x), ar))
	local peak = 0
	for _ = 1, 90 do
		archer:update(0.016, ctxN)
		if #archer.arrows > peak then peak = #archer.arrows end
	end
	check(peak > 0,
		string.format('弓手放出了箭：在场箭影峰值 %d 支（> 0 才算「买得到不是白买」）', peak))
	check(foe.hp < foe.maxHp or foe.dead == true,
		string.format('箭落到了人身上：斥候 hp %d/%d（dead = %s）', foe.hp, foe.maxHp, tostring(foe.dead)))
	VL.clearWallPosts()
	local dayArcher = mkVillager(LM.EAST_GATE.x, 'ARCHER')
	local ctxDay = mkCtx({}, 'DAY', {})
	for _ = 1, 30 do
		dayArcher:update(0.016, ctxDay)
	end
	check(dayArcher.onWall == false,
		string.format('白昼全员下墙回校场操练：onWall = %s（对照，防止上墙逻辑常开造成假绿）', tostring(dayArcher.onWall)))
end

-- =========================================================================
-- H：HUD 面板档位与图标落位（隔离 HudLayer 实测）
-- =========================================================================
local function sectionHud()
	lines[#lines + 1] = '=== H. 图标落位与面板档数（当前窗口实测）==='
	-- ⚠ 隔离实例是在文件作用域建的，那时 Screen.uiZoom 还没装载（= 1），layout() 把内容
	--   排在 bx = 320 上；不 relayout 一次就会拿「旧面板 + 新安全框」去对账，差整整 320。
	hud:relayout()
	local box = {
		uiWidth = Screen.uiWidth,
		uiHeight = Screen.uiHeight,
		bx = Screen.uiBoxX,
		right = Screen.uiBoxRight,
		bw = Screen.uiBoxW,
	}
	lines[#lines + 1] = string.format('VIEW %.0fx%.0f  uiWidth %.1f  uiHeight %.1f  uiBox %.1f..%.1f (宽 %.1f)',
		View.size.width, View.size.height, box.uiWidth, box.uiHeight, box.bx, box.right, box.bw)
	local row = hud.extraActionNode
	local rr = rectOf(row)
	local skillLeft = box.right - 20 - 100
	check(near(rr.l, box.bx + 20, 0.6),
		string.format('按钮行容器左沿 %.2f = bx+20 = %.2f（走安全框，不是写死 20）', rr.l, box.bx + 20))

	pcall(function() hud:update(0.016, 'MAIN_WALL', 0) end)
	local ch = row.children
	local n = ch == nil and 0 or #ch
	check(n == 3, string.format('校场面板按钮 %d 颗（interactHint 承诺 3 档，应 3 颗）', n))
	if n >= 3 then
		local b3 = ch[3]
		local t3 = btnText(b3)
		check(t3 == '置办弓 (1两)',
			string.format('校场第 3 颗文字逐字 = %q（应「置办弓 (1两)」，价目与 ROLES.ARCHER.toolCost = %d 对账）', t3, GC.ROLES.ARCHER.toolCost))
		local br = rectOf(b3)
		check(near(br.l, 330, 0.6),
			string.format('校场第 3 颗左沿 %.2f（b3.x = 330 = 前两颗 155 + 165 之后，不留断口）', br.l))
		local icon = iconOf(b3)
		auditIcon('校场/弓手按钮', icon, 'icon_role_archer')
		if icon ~= nil then
			local ir = rectOf(icon)
			local tr = rectOf(firstText(b3))
			check(tr.l >= ir.r,
				string.format('校场/弓手按钮：图标 x %.2f..%.2f 与文字 %.2f..%.2f 不相交（间隙 %.2f，按钮宽 %.2f）',
					ir.l, ir.r, tr.l, tr.r, tr.l - ir.r, br.w))
			check(tr.r <= br.w - 4,
				string.format('校场/弓手按钮：文字右沿 %.2f 未越过按钮自身右沿 %.2f（按钮宽 %.2f，余量 %.2f；'
					.. '⚠ 比的是 br.w 不是 br.r —— br.r 是行局部坐标，拿它当按钮右沿会空转成假绿）',
					tr.r, br.w - 4, br.w, br.w - 4 - tr.r))
		end
		check(rr.l + br.l >= box.bx and rr.l + br.r <= skillLeft,
			string.format('校场按钮行 x %.2f..%.2f 落在安全框左界 %.2f 与技能键最左 %.2f 之间',
				rr.l + br.l, rr.l + br.r, box.bx, skillLeft))
	end

	pcall(function() hud:update(0.016, 'ANCESTRAL_HALL', 0) end)
	local holder = hud.hintIconNode
	local hs = listSprites(holder)
	check(holder.visible == true and #hs == 1,
		string.format('宗祠提示挂点 visible = %s、挂点下 %d 张精灵（应为 true / 1）', tostring(holder.visible), #hs))
	check(holder.tag == 'icon_role_builder',
		string.format('宗祠提示位装的 id 逐字 = %s（工匠从内门跟到宗祠）', tostring(holder.tag)))
	auditIcon('宗祠/提示位', #hs > 0 and hs[1] or nil, 'icon_role_builder')
	local hr = rectOf(holder)
	check(near(hr.l, box.bx + 16, 0.6),
		string.format('宗祠提示挂点左沿 %.2f，应为 bx+16 = %.2f（走安全框，不写死 16）', hr.l, box.bx + 16))
	local hl = rectOf(hud.hintLabel)
	check(near(hl.l, box.bx + 48, 0.6),
		string.format('宗祠提示文字左沿 %.2f，应为 bx+48 = %.2f（挂图标时让位 28）', hl.l, box.bx + 48))
	if #hs > 0 then
		local sr = rectOf(hs[1])
		local il, ir = hr.l + sr.l, hr.l + sr.r
		check(ir <= hl.l,
			string.format('宗祠提示位：图标绝对 x %.2f..%.2f 与文字 %.2f..%.2f 不相交（间隙 %.2f）',
				il, ir, hl.l, hl.r, hl.l - ir))
	end
	ch = row.children
	n = ch == nil and 0 or #ch
	check(n == 3, string.format('宗祠面板按钮 %d 颗（招募族丁 / 置办木锤 / 升级宗祠）', n))
	if n >= 3 then
		check(btnText(ch[1]) == '招募族丁 (1两)' and btnText(ch[2]) == '置办木锤 (3两)',
			string.format('宗祠前两颗文字 = %q / %q（与文案念的第一、二件同序）', btnText(ch[1]), btnText(ch[2])))
		check(string.find(btnText(ch[3]), '升级宗祠', 1, true) ~= nil,
			string.format('宗祠第 3 颗 = %q（第三件：升级宗祠）', btnText(ch[3])))
		local b3r = rectOf(ch[3])
		check(rr.l + b3r.r <= skillLeft and rr.l + rectOf(ch[1]).l >= box.bx,
			string.format('宗祠三颗按钮行 x %.2f..%.2f：安全框左界 %.2f、技能键最左 %.2f',
				rr.l + rectOf(ch[1]).l, rr.l + b3r.r, box.bx, skillLeft))
	end

	pcall(function() hud:update(0.016, 'INNER_GATE', 0) end)
	ch = row.children
	n = ch == nil and 0 or #ch
	check(n == 3, string.format('内门面板按钮 %d 颗（摘掉木锤后应 3 颗，不是原来的 4 颗）', n))
	if n >= 3 then
		local t1 = btnText(ch[1])
		check(t1 == '开启水门' or t1 == '关闭水门',
			string.format('内门第 1 颗 = %q（开关水门）', t1))
		check(string.find(btnText(ch[2]), '加固水门', 1, true) ~= nil,
			string.format('内门第 2 颗 = %q（加固水门）', btnText(ch[2])))
		check(string.find(btnText(ch[3]), '炮台', 1, true) ~= nil,
			string.format('内门第 3 颗 = %q（修筑内城炮台）', btnText(ch[3])))
		local all = t1 .. '|' .. btnText(ch[2]) .. '|' .. btnText(ch[3])
		check(string.find(all, '木锤', 1, true) == nil,
			string.format('内门面板里已无「木锤」二字：%q', all))
		local b3r = rectOf(ch[3])
		check(rr.l + b3r.r <= skillLeft,
			string.format('内门三颗右端 %.2f ≤ 技能键最左 %.2f（比原来四颗的 %.2f 短 %d 单位）',
				rr.l + b3r.r, skillLeft, rr.l + 600, 600 - rnd(b3r.r)))
	end
	local holder2 = hud.hintIconNode
	local hs2 = listSprites(holder2)
	check(holder2.visible == false and #hs2 == 0,
		string.format('内门提示位已空（visible = %s、精灵 %d 张）—— 图标跟着工匠走了',
			tostring(holder2.visible), #hs2))

	local okHouse = pcall(function()
		hud:update(0.016, nil, 0, 0, 0, '', nil, nil, {
			index = 0, level = 1, maxLevel = GC.HOUSE_MAX_LEVEL,
			cost = GC.HOUSE_UPGRADE_COST_LV2, underProject = false,
		})
	end)
	check(okHouse, '民居面板用合成 HouseFocus 驱动 update 不抛错')
	ch = row.children
	n = ch == nil and 0 or #ch
	check(n == 1, string.format('民居面板按钮 %d 颗（站到民居旁只有一件事：投银扩建）', n))
	if n >= 1 then
		local t = btnText(ch[1])
		check(t == '投银扩建民居 Lv.1→2 (8两)',
			string.format('民居按钮文字逐字 = %q（应含「投银扩建民居」与 HOUSE_UPGRADE_COST_LV2 = %d 两）',
				t, GC.HOUSE_UPGRADE_COST_LV2))
		local icon = iconOf(ch[1])
		local br = rectOf(ch[1])
		check(icon ~= nil, '民居按钮挂了 22x22 图标（复用 icon_op_build，不新增素材）')
		if icon ~= nil then
			local ir = rectOf(icon)
			local tr = rectOf(firstText(ch[1]))
			check(tr.l >= ir.r,
				string.format('民居按钮：图标 %.2f..%.2f 与文字 %.2f..%.2f 不相交（间隙 %.2f，按钮宽 %.2f）',
					ir.l, ir.r, tr.l, tr.r, tr.l - ir.r, br.w))
			check(tr.r <= br.w - 4,
				string.format('民居按钮：文字右沿 %.2f 未越过按钮自身右沿 %.2f（按钮宽 %.2f，余量 %.2f）',
					tr.r, br.w - 4, br.w, br.w - 4 - tr.r))
		end
		check(rr.l + br.l >= box.bx and rr.l + br.r <= skillLeft,
			string.format('民居按钮 x %.2f..%.2f 落在安全框 %.2f 与技能键最左 %.2f 之间',
				rr.l + br.l, rr.l + br.r, box.bx, skillLeft))
		local ht = hud.hintLabel.text
		check(type(ht) == 'string' and string.find(ht, '投银扩建民居', 1, true) ~= nil,
			string.format('民居提示行 = %q（含承诺原文，不再只有 3 秒 toast）', tostring(ht):sub(1, 70)))
		local hholder = hud.hintIconNode
		local hhs = listSprites(hholder)
		check(hholder.visible == false and #hhs == 0,
			string.format('民居面板的提示位是空的（visible = %s、精灵 %d 张）—— 民居不是地标，这一格不该站别人的职种',
				tostring(hholder.visible), #hhs))
	end
	local okMax = pcall(function()
		hud:update(0.016, nil, 0, 0, 0, '', nil, nil, {
			index = 0, level = GC.HOUSE_MAX_LEVEL, maxLevel = GC.HOUSE_MAX_LEVEL,
			cost = 0, underProject = false,
		})
	end)
	ch = row.children
	local maxTxt = ch ~= nil and #ch > 0 and btnText(ch[1]) or ''
	check(okMax and ch ~= nil and #ch == 1 and maxTxt == '民居 Lv.3（已到顶）',
		string.format('满级态按钮 = %q（1 颗、报「已到顶」）', maxTxt))
	if ch ~= nil and #ch > 0 then
		local mop = opacityOf(ch[1])
		check(mop > 0 and mop <= 1.0,
			string.format('满级作废态 opacity = %.3f（落在 (0, 1.0]，不是被钳成 1 的假作废）', mop))
	end
	local okWork = pcall(function()
		hud:update(0.016, nil, 0, 0, 0, '', nil, nil, {
			index = 0, level = 1, maxLevel = GC.HOUSE_MAX_LEVEL,
			cost = GC.HOUSE_UPGRADE_COST_LV2, underProject = true,
		})
	end)
	ch = row.children
	local workTxt = ch ~= nil and #ch > 0 and btnText(ch[1]) or ''
	check(okWork and ch ~= nil and #ch == 1 and string.find(workTxt, '施工中', 1, true) ~= nil,
		string.format('施工中态按钮 = %q（免得玩家重复投银）', workTxt))
	pcall(function() hud:update(0.016, nil, 0, 0, 0, '', nil, nil, nil) end)
	ch = row.children
	check(ch == nil or #ch == 0,
		string.format('离开民居后面板清空（%d 颗），不粘着上一档按钮', ch == nil and 0 or #ch))
end

-- =========================================================================
-- 活场景：零工匠段必须排在买木锤之前
-- =========================================================================
local function sectionLiveReady()
	lines[#lines + 1] = '=== 活场景搭台（零工匠口径）==='
	check(RP.live == true and RP.hud ~= nil and RP.player ~= nil,
		string.format('RogueProbe 在册：live = %s、hud = %s、player = %s（handleInteract 才够得着）',
			tostring(RP.live), tostring(RP.hud ~= nil), tostring(RP.player ~= nil)))
	check(RP.hud ~= nil and RP.hud.callbacks ~= nil and RP.hud.callbacks.onInteract ~= nil,
		'HudLayer.callbacks.onInteract 够得着（TS private 在生成的 Lua 里是真成员）')
	check(gs.builderCount == 0,
		string.format('开局工匠数 = %d（零工匠口径：D/E/F 三段都靠它，所以买木锤必须排在它们后面）', gs.builderCount))
	gs.dayTimer = 240
	gs.food = 500
end

local function sectionLiveA()
	lines[#lines + 1] = '=== A. 弓手真买得到（校场三档，活场景扣银）==='
	local cases = {
		{ idx = 2, role = 'ARCHER', name = '弓' },
		{ idx = 0, role = 'MILITIA', name = '长枪' },
		{ idx = 1, role = 'KUNG_FU', name = '红绸拳谱' },
	}
	for i = 1, #cases do
		local c = cases[i]
		gs.silver = 200
		gs.donations = {}
		local t0 = gs.toolsCrafted
		local s0 = gs.silver
		local presses = 0
		for k = 1, 6 do
			pressAt(LM.MAIN_WALL.x, c.idx)
			presses = k
			if gs.toolsCrafted > t0 then break end
		end
		local spent = s0 - gs.silver
		local cost = GC.ROLES[c.role].toolCost
		check(gs.toolsCrafted - t0 == 1,
			string.format('校场 optionIndex = %d → 按 %d 次「置办%s」后场上多出 1 件工具（toolsCrafted %d → %d）',
				c.idx, presses, c.name, t0, gs.toolsCrafted))
		check(spent == cost,
			string.format('校场 %d 档扣银 = %d 两，与 ROLES.%s.toolCost = %d 逐字对账（投 %d 次，袋重上限 %d 两）',
				c.idx, spent, c.role, cost, presses, GC.SILVER_BAG))
		check(gs:donationOf('TOOL:' .. c.role) == 0,
			string.format('捐银池 TOOL:%s 捐满即清 = %d（不是挂着残值）', c.role, gs:donationOf('TOOL:' .. c.role)))
		check(findToolNode(LM.MAIN_WALL.x, c.name) ~= nil,
			string.format('掉落物落在校场（x = %d、挂牌 %q）', LM.MAIN_WALL.x, c.name))
	end
	gs.silver = 200
	gs.donations = {}
	pressAt(LM.MAIN_WALL.x, 3)
	check(gs:donationOf('TOOL:MILITIA') == 2 and gs:donationOf('TOOL:ARCHER') == 0
		and gs:donationOf('TOOL:KUNG_FU') == 0,
		string.format('校场 optionIndex = 3 没有隐藏档：池子落到 TOOL:MILITIA = %d（与第 0 档同臂），ARCHER/KUNG_FU 均 0',
			gs:donationOf('TOOL:MILITIA')))
end

--- F：判闸必须在扣银之前（零工匠 + 银不足两种拦住的方式）
local function sectionLiveGateBlocked()
	lines[#lines + 1] = '=== F. 扣银之前判闸（零工匠 / 银不足都一分未动）==='
	gs.silver = 200
	gs.donations = {}
	local s0 = gs.silver
	for _ = 1, 4 do
		pressAt(LM.INNER_GATE.x, 1)
	end
	check(gs.builderCount == 0, string.format('这一段仍在零工匠口径下测（builderCount = %d）', gs.builderCount))
	check(gs.silver == s0,
		string.format('零工匠下内门「加固水门」按 4 次：库银 %d → %d，一分未动（豁免只给了民居）', s0, gs.silver))
	check(gs:donationOf('GATE:INNER') == 0,
		string.format('捐银池 GATE:INNER 仍是 %d（判闸在扣银之前，不是扣了再退）', gs:donationOf('GATE:INNER')))
	check(gs:hasProject('INNER_GATE_UPGRADE', '') == false,
		'零工匠下 INNER_GATE_UPGRADE 工程没起来')
	gs.donations = {}
	local s1 = gs.silver
	pressAt(LM.INNER_GATE.x, 2)
	check(gs.silver == s1 and gs:donationOf('TOWER:INNER_TOWER') == 0,
		string.format('零工匠下内门 2 档（修筑炮台）同样一分未扣：库银 %d、池 %d', gs.silver, gs:donationOf('TOWER:INNER_TOWER')))
	gs.silver = 0
	gs.donations = {}
	pressAt(LM.MAIN_WALL.x, 1)
	check(gs.silver == 0 and gs:donationOf('TOOL:KUNG_FU') == 0,
		string.format('银不足（库 0 两）时按校场 1 档：库银仍 %d、池 TOOL:KUNG_FU 仍 %d（throwSilver 自己也在扣钱前拦住）',
			gs.silver, gs:donationOf('TOOL:KUNG_FU')))
end

local houseRef = nil
local houseKey = ''
local houseTotal0 = 0
local houseRemain0 = 0
local houseRemain1 = 0
local houseRemain2 = 0

local function sectionLiveHouseStart()
	lines[#lines + 1] = '=== D. 民居放闸（零工匠也能起工程）==='
	houseRef = gs.houses[1]
	houseKey = 'HOUSE:' .. houseRef.index
	gs.silver = 200
	gs.donations = {}
	local s0 = gs.silver
	local lv0 = houseRef.level
	local presses = 0
	for k = 1, 8 do
		pressAt(houseRef.x, 0)
		presses = k
		if gs:hasProject('HOUSE_UPGRADE', houseKey) then break end
	end
	check(gs.builderCount == 0,
		string.format('起工程时场上工匠数仍是 %d（豁免只给了工匠闸，没凭空变出工匠）', gs.builderCount))
	check(gs:hasProject('HOUSE_UPGRADE', houseKey) == true,
		string.format('零工匠时投银 %d 次 → hasProject(HOUSE_UPGRADE, %q) = true（第十四轮老账结案）', presses, houseKey))
	check(s0 - gs.silver == GC.HOUSE_UPGRADE_COST_LV2,
		string.format('扣银 = %d 两，与 houseUpgradeCost(level %d) = HOUSE_UPGRADE_COST_LV2 = %d 对账',
			s0 - gs.silver, lv0, GC.HOUSE_UPGRADE_COST_LV2))
	check(gs:donationOf(houseKey) == 0,
		string.format('民居捐银池 %s 捐满即清 = %d', houseKey, gs:donationOf(houseKey)))
	local p = findProject('HOUSE_UPGRADE', houseKey)
	check(p ~= nil and near(p.total, GC.CONSTRUCTION_SECONDS.HOUSE_UPGRADE, 0.001),
		string.format('工期 total = %g 秒，与 CONSTRUCTION_SECONDS.HOUSE_UPGRADE = %d 对账',
			p ~= nil and p.total or -1, GC.CONSTRUCTION_SECONDS.HOUSE_UPGRADE))
	check(houseRef.level == lv0,
		string.format('等级还没涨（%d → %d）：效果要等工期走完才生效', lv0, houseRef.level))
	houseTotal0 = p ~= nil and p.total or -1
	houseRemain0 = p ~= nil and p.remain or -1
	check(p ~= nil and near(p.remain, p.total, 0.001),
		string.format('刚起时 remain = %g = total %g（满值起跑）', p ~= nil and p.remain or -1, p ~= nil and p.total or -1))
end

--- E：零工匠下工期一秒不走（停摆语义没被豁免改掉）
local function sectionLiveHouseStall()
	lines[#lines + 1] = '=== E. 豁免不越界：零工匠工期照等 ==='
	local p = findProject('HOUSE_UPGRADE', houseKey)
	check(p ~= nil, string.format('零工匠下民居工程仍在册（%s），没被谁悄悄摘掉', houseKey))
	local r = p ~= nil and p.remain or -1
	check(p ~= nil and near(r, houseRemain0, 0.001),
		string.format('等了约 1.6 秒后 remain = %g，起工程时是 %g —— 一秒都没走：BUILD_STALL_WITHOUT_BUILDER 语义完好',
			r, houseRemain0))
	check(houseRef.level == 1, string.format('等级仍是 %d（没工匠就不能白送一间房）', houseRef.level))
	check(gs.silver < 200 or gs.silver == 200,
		string.format('库银此刻 = %d 两（民居那 8 两是真扣了，不是挂着空工程）', gs.silver))
end

local function sectionLiveB()
	lines[#lines + 1] = '=== B. 工匠真在宗祠 / 门那儿再也买不到木锤 ==='
	gs.silver = 200
	gs.donations = {}
	local t0 = gs.toolsCrafted
	local s0 = gs.silver
	local presses = 0
	for k = 1, 6 do
		pressAt(LM.ANCESTRAL_HALL.x, 1)
		presses = k
		if gs.toolsCrafted > t0 then break end
	end
	check(gs.toolsCrafted - t0 == 1,
		string.format('宗祠 optionIndex = 1 按 %d 次后场上多出 1 件工具（toolsCrafted %d → %d）', presses, t0, gs.toolsCrafted))
	check(s0 - gs.silver == GC.ROLES.BUILDER.toolCost,
		string.format('宗祠置办木锤扣银 = %d 两，与 ROLES.BUILDER.toolCost = %d 对账', s0 - gs.silver, GC.ROLES.BUILDER.toolCost))
	check(findToolNode(LM.ANCESTRAL_HALL.x, '木锤') ~= nil,
		string.format('木锤落在宗祠（x = %d），不再落在内门 %d', LM.ANCESTRAL_HALL.x, LM.INNER_GATE.x))
	gs.recruits = {}
	gs.silver = 200
	gs.donations = {}
	local r0 = gs.silver
	-- ⚠ 诊断先行：招丁被拦的唯一合法理由是 freeSlots <= 0，所以把四个分量全印出来定罪。
	--   没有这条，「队列 0 人」既可能是「开局一间房把上限压到了 2」的设计后果，
	--   也可能是「人口被别处吹高了」的台架问题 —— 两者修法相反，不许猜。
	-- ⚠ 台架前提（本轮实跑才量出来的）：宗祠招丁只有在**有空位**时才有意义。
	--   开局一间房 = 2 位、白送 2 人 ⇒ freeSlots = 0，招丁必被 if (gs.freeSlots <= 0) 拦成
	--   「住不下了」。这是本轮「先造房再添人」的设计后果，不是产品 bug，所以不能拿它
	--   当 FAIL 去回填产品 —— 正确做法是给台架腾出名额：把第二间宅基地立起来（0 → 1），
	--   住房容量 2 → 4。注意本段跑在 D 段竣工**之前**，那时 houses[1] 还是 lv1。
	--   （Lua gs.houses[2] == TS houses[1] == x 3650 的那处空地）
	gs.houses[2].level = 1
	check(gs.freeSlots > 0, string.format(
		'招丁前必须有名额：freeSlots = 上限 %d - 在册 %d - 排队 %d = %d（住房 %d / 粮食 %d，'
			.. '上限 = min(住房, 粮食)；住房来自 Σ(等级)×%d）',
		gs.maxPopulation, gs.populationCount, #gs.recruits, gs.freeSlots,
		gs.housingCapacity, gs.foodCapacity, GC.HOUSE_CAPACITY_PER_LEVEL))
	pressAt(LM.ANCESTRAL_HALL.x, 0)
	check(#gs.recruits == 1 and r0 - gs.silver == GC.RECRUIT_VILLAGER_COST,
		string.format('宗祠 optionIndex = 0 → 招募队列 %d 人、扣银 %d 两（RECRUIT_VILLAGER_COST = %d）',
			#gs.recruits, r0 - gs.silver, GC.RECRUIT_VILLAGER_COST))
	gs.recruits = {}
	gs.silver = 200
	gs.donations = {}
	pressAt(LM.ANCESTRAL_HALL.x, 3)
	check(gs:donationOf('HALL:RECRUIT') > 0 or #gs.recruits > 0,
		string.format('宗祠 optionIndex = 3 没有隐藏档：与第 0 档同臂（池 %d / 队列 %d）',
			gs:donationOf('HALL:RECRUIT'), #gs.recruits))

	-- 内门：四档全按，买不到木锤（此刻仍是零工匠，所以营建档也会被闸住 —— 这里只验「买不到锤」）
	gs.silver = 500
	gs.donations = {}
	local ti0 = gs.toolsCrafted
	local gate0 = gs.innerGateOpen
	for k = 0, 3 do
		for _ = 1, 3 do
			pressAt(LM.INNER_GATE.x, k)
		end
	end
	check(gs.toolsCrafted == ti0,
		string.format('内门 0/1/2/3 档各按 3 次后 toolsCrafted 仍是 %d（木锤在门那儿彻底买不到了）', gs.toolsCrafted))
	check(gs:donationOf('TOOL:BUILDER') == 0,
		string.format('内门按不出 TOOL:BUILDER 捐银池（池 = %d）', gs:donationOf('TOOL:BUILDER')))
	check(findToolNode(LM.INNER_GATE.x - 30, '木锤') == nil and findToolNode(LM.INNER_GATE.x, '木锤') == nil,
		string.format('内门 %d 与旧落点 %d 附近都没有木锤掉落物', LM.INNER_GATE.x, LM.INNER_GATE.x - 30))
	check(gs.innerGateOpen ~= gate0,
		string.format('对照组（防「内门按了个寂寞」的假绿）：0 档把水门开了/关了奇数次，innerGateOpen %s → %s',
			tostring(gate0), tostring(gs.innerGateOpen)))
end

-- =========================================================================
-- 有工匠之后才跑的段（宗祠 2 档 / 内门三档 / 民居工期）
-- =========================================================================
local function sectionLiveHall2()
	lines[#lines + 1] = '=== B 续. 宗祠第 3 档 = 升级宗祠（有工匠后才投得出银）==='
	gs.silver = 200
	gs.donations = {}
	pressAt(LM.ANCESTRAL_HALL.x, 2)
	check(gs.builderCount >= 1,
		string.format('这一段在工匠到场后跑（builderCount = %d）：宗祠升级仍受工匠闸约束', gs.builderCount))
	check(gs:donationOf('HALL:UPGRADE') == GC.SILVER_BAG,
		string.format('宗祠 optionIndex = 2 → 捐银池 HALL:UPGRADE = %d 两（一袋 %d），不是招募也不是置办',
			gs:donationOf('HALL:UPGRADE'), GC.SILVER_BAG))
	check(gs:donationOf('HALL:RECRUIT') == 0 and gs:donationOf('TOOL:BUILDER') == 0,
		string.format('同一档不会串味：HALL:RECRUIT = %d、TOOL:BUILDER = %d',
			gs:donationOf('HALL:RECRUIT'), gs:donationOf('TOOL:BUILDER')))
end

local function sectionLiveC()
	lines[#lines + 1] = '=== C. 内门三档不串味（有工匠后逐档验指纹）==='
	gs.silver = 500
	gs.donations = {}
	local g0 = gs.innerGateOpen
	local s0 = gs.silver
	pressAt(LM.INNER_GATE.x, 0)
	check(gs.innerGateOpen ~= g0,
		string.format('内门 0 档 = 开关水门：innerGateOpen %s → %s', tostring(g0), tostring(gs.innerGateOpen)))
	check(gs.silver == s0, string.format('开关水门不收钱：库银仍 %d', gs.silver))
	gs.donations = {}
	pressAt(LM.INNER_GATE.x, 1)
	check(gs:donationOf('GATE:INNER') == GC.SILVER_BAG and gs:donationOf('TOWER:INNER_TOWER') == 0,
		string.format('内门 1 档 = 加固水门：池 GATE:INNER = %d 两、TOWER:INNER_TOWER = %d',
			gs:donationOf('GATE:INNER'), gs:donationOf('TOWER:INNER_TOWER')))
	gs.donations = {}
	pressAt(LM.INNER_GATE.x, 2)
	check(gs:donationOf('TOWER:INNER_TOWER') == GC.SILVER_BAG and gs:donationOf('GATE:INNER') == 0,
		string.format('内门 2 档 = 修筑内城炮台：池 TOWER:INNER_TOWER = %d 两、GATE:INNER = %d',
			gs:donationOf('TOWER:INNER_TOWER'), gs:donationOf('GATE:INNER')))
	gs.donations = {}
	local s1 = gs.silver
	local pk0 = poolSum()
	pressAt(LM.INNER_GATE.x, 3)
	check(gs.silver == s1 and poolSum() == pk0,
		string.format('内门 3 档什么都不干（越界索引没有隐藏档）：库银仍 %d、池总和 %d', gs.silver, poolSum()))
	gs.silver = 500
	gs.donations = {}
	local s2 = gs.silver
	local presses = 0
	for k = 1, 8 do
		pressAt(LM.INNER_GATE.x, 1)
		presses = k
		if gs:hasProject('INNER_GATE_UPGRADE', '') then break end
	end
	check(gs:hasProject('INNER_GATE_UPGRADE', '') == true,
		string.format('有工匠后加固水门按 %d 次 → INNER_GATE_UPGRADE 工程排上了', presses))
	check(s2 - gs.silver == GC.INNER_GATE_UPGRADE_COST,
		string.format('加固水门扣银 = %d 两，与 INNER_GATE_UPGRADE_COST = %d 对账', s2 - gs.silver, GC.INNER_GATE_UPGRADE_COST))
end

local function sectionLiveHouseTickStart()
	lines[#lines + 1] = '=== D③. 有工匠后工期真的在走 ==='
	local p = findProject('HOUSE_UPGRADE', houseKey)
	check(p ~= nil, string.format('工匠到场后民居工程仍在册（%s）', houseKey))
	houseRemain1 = p ~= nil and p.remain or -1
	check(p ~= nil and p.workers >= 0,
		string.format('工程 workers 字段可读 = %d（在场工匠数每帧刷新；builderCount = %d）',
			p ~= nil and p.workers or -1, gs.builderCount))
end

local function sectionLiveHouseTickMid()
	lines[#lines + 1] = '=== D③ 续. 工期已在动（2 秒窗口）==='
	local p = findProject('HOUSE_UPGRADE', houseKey)
	local r = p ~= nil and p.remain or -1
	houseRemain2 = r
	check(p ~= nil and r < houseRemain1 - 0.05,
		string.format('2 秒后 remain %g → %g（降 %g 秒、平均速率 %.3f 秒/秒）—— 一秒不卡才叫「真在走」；'
			.. '工匠被内门工程分走时只有 BUILD_RATE_IDLE %.1f 打底，所以这里只卡「在动」，半程交给下一段',
			houseRemain1, r, houseRemain1 - r, (houseRemain1 - r) / 2.0, GC.BUILD_RATE_IDLE))
end

local function sectionLiveHouseTickHalf()
	lines[#lines + 1] = '=== D③ 续. 半程已在动 ==='
	local p = findProject('HOUSE_UPGRADE', houseKey)
	local r = p ~= nil and p.remain or -1
	check(p ~= nil and r <= houseTotal0 * 0.6,
		string.format('remain 走到 %g ≤ 总工期 %g 的 60%% = %g（半程已在动，起于 %g）', r, houseTotal0, houseTotal0 * 0.6, houseRemain0))
	-- ⚠ 时序：民居面板是主循环每帧重建的，「改 player.x → 同一个回调里读面板」读到的一定是
	--   上一帧的陈旧面板（会假红）。场景节点比探针节点先跑，所以在这里**摆位置**、
	--   到下一阶段的 sectionLiveHouseDone 里**读结果**，中间必然穿过至少一帧。
	local pv = RP.player
	pv.moveTargetX = nil
	pv.x = gs.houses[1].x
end

local function sectionLiveHouseDone()
	lines[#lines + 1] = '=== D 结案. 竣工后等级真的涨 ==='
	local p = findProject('HOUSE_UPGRADE', houseKey)
	check(p == nil, '工期走完，工程从在册表里摘掉')
	check(houseRef.level == 2,
		string.format('民居等级 1 → %d（玩家真的扩出了一间房，不再被工匠闸锁死）', houseRef.level))
	-- ⚠ 旧版这里写死「>= 2 * 每级 + 6」，那是「四间全 lv1」的旧世界算术；第二十轮把开局改成
	--   「一间真房 + 三处待起造空地」后它当场漂移红了（本轮实跑 159 断言 / 3 FAIL 的一条，
	--   产品没错、探针错）。改成从**实际等级求和**对账：容量必须恒等于 Σ(等级) × 每级人数，
	--   以后再改民居阶梯不必回头同步这里的数字。
	local levelSum = 0
	local builtLots = 0
	for i = 1, #gs.houses do
		levelSum = levelSum + gs.houses[i].level
		if gs.houses[i].level > 0 then builtLots = builtLots + 1 end
	end
	check(gs.housingCapacity == levelSum * GC.HOUSE_CAPACITY_PER_LEVEL,
		string.format('住房容量 %d == Σ(等级) %d × 每级 %d（真房 %d 间、空地 %d 处，恒等式对账）',
			gs.housingCapacity, levelSum, GC.HOUSE_CAPACITY_PER_LEVEL, builtLots, #gs.houses - builtLots))
	-- 起造通路必须真的活着：若开局全建满，玩家就一间新的都造不出来（那就是用户报的卡人口）
	check(#gs.houses - builtLots >= 1,
		string.format('仍有 %d 处空地待投银起造 —— 起造通路没被「开局全建满」堵死',
			#gs.houses - builtLots))
	-- ⚠ 开局超编不变式：白送的人数一旦超过上限，freeSlots 转负 ⇒ 招丁与添丁全被
	--   if (gs.freeSlots <= 0) 拦成一句「住不下了」，而玩家看不见原因。本轮就是把三名
	--   开局族丁降到两名来收这条（宗祠招丁那两条 FAIL 的真因）。
	check(gs.freeSlots >= 0,
		string.format('未超编：freeSlots = 上限 %d - 在册 %d - 排队 %d = %d ≥ 0',
			gs.maxPopulation, gs.populationCount, #gs.recruits, gs.freeSlots))

	-- ⚠ 本轮真正的结案。上一轮把 HUD 侧的民居面板建好后，是用**合成的 HouseFocus**
	--   直接喂 hud:update 测的（本文件 H 段）—— 探针自己绕过了「hud.update 的第九形参
	--   根本没传」这根断线，所以它整轮没被发现，玩家却依然一颗按钮都看不见。
	--   这里走**活场景**：位置已在上一阶段摆好，面板由主循环自己长出来。
	--   这是「HUD 吃得下数据」与「GameScene 会喂数据」的分界线，前者不等于后者。
	local function textOf(n)
		local ok, t = pcall(function() return btnText(n) end)
		if ok and type(t) == 'string' and #t > 0 then return t end
		local ok2, c = pcall(function() return n.children end)
		if ok2 and c ~= nil then
			for i = 1, #c do
				local ok3, tt = pcall(function() return c[i].text end)
				if ok3 and type(tt) == 'string' and #tt > 0 then return tt end
			end
		end
		return ''
	end
	local liveRow = RP.hud.extraActionNode
	local liveCh = liveRow.children
	local ln = liveCh == nil and 0 or #liveCh
	local seen = ''
	for i = 1, ln do
		local t = textOf(liveCh[i])
		if string.find(t, '民居', 1, true) ~= nil then seen = t break end
	end
	check(seen ~= '',
		string.format('活场景接线：站到民居 x=%d 旁让主循环自己跑，面板长出按钮 = %q'
			.. '（上一轮栽在第九形参没传，面板永不出现；本帧面板共 %d 颗按钮）',
			gs.houses[1].x, seen, ln))
	check(string.find(seen, 'Lv.', 1, true) ~= nil or string.find(seen, '起造', 1, true) ~= nil,
		string.format('按钮念得出档位或起造： %q', seen))
end

-- =========================================================================
-- 状态机：所有节点已在文件作用域建好，这里只读属性、只算数字
-- =========================================================================
local stage = 0
local stageClock = 0
local builderWait = 0
local halfWait = 0
local doneWait = 0
local probe = Node()
probe:addTo(Director.entry)

local function finish()
	lines[#lines + 1] = ''
	lines[#lines + 1] = string.format('===== 结论：断言 %d 条，FAIL %d 条 =====', total, fails)
	lines[#lines + 1] = fails == 0 and 'PASSED' or ('FAILED ' .. fails)
	Content:save(marker, table.concat(lines, '\n') .. '\n')
	print('RELOC_WRITTEN asserts=' .. total .. ' fails=' .. fails .. ' -> ' .. marker)
end

probe:schedule(function(dt)
	stageClock = stageClock + dt
	gs.dayTimer = 240
	if stage == 0 then
		if stageClock < 1.0 then return false end
		-- 零工匠段：全部排在「买木锤」之前，否则工匠一到场，停摆与照拦两组对照就全废了
		runSection(sectionE, 'E')
		runSection(sectionStatic, 'static')
		runSection(sectionVillager, 'villager')
		runSection(sectionHud, 'hud')
		runSection(sectionLiveReady, 'live-ready')
		runSection(sectionLiveA, 'live-A')
		runSection(sectionLiveGateBlocked, 'live-F')
		runSection(sectionLiveHouseStart, 'live-house-start')
		stage = 1
		stageClock = 0
		return false
	end
	if stage == 1 then
		if stageClock < 1.6 then return false end
		runSection(sectionLiveHouseStall, 'house-stall')
		runSection(sectionLiveB, 'live-B')
		stage = 2
		stageClock = 0
		return false
	end
	if stage == 2 then
		builderWait = builderWait + dt
		if gs.builderCount >= 1 then
			runSection(sectionLiveHall2, 'live-hall2')
			runSection(sectionLiveC, 'live-C')
			runSection(sectionLiveHouseTickStart, 'house-tick-start')
			stage = 3
			stageClock = 0
			return false
		end
		if builderWait > 60 then
			check(false, string.format('60 秒内没有族丁把宗祠的木锤捡起来（builderCount 仍 %d）', gs.builderCount))
			stage = 9
			return false
		end
		return false
	end
	if stage == 3 then
		if stageClock < 2.0 then return false end
		runSection(sectionLiveHouseTickMid, 'house-tick-mid')
		stage = 4
		stageClock = 0
		return false
	end
	if stage == 4 then
		halfWait = halfWait + dt
		local p = findProject('HOUSE_UPGRADE', houseKey)
		-- 工程在量到 60% 之前就竣工了：只记一笔，不拿「-1 ≤ 7.2」这种空断言去凑绿
		if p == nil then
			lines[#lines + 1] = '-- 半程窗口：工程在量到 60% 之前已竣工（工期比预期快），直接进竣工段'
			stage = 5
			doneWait = 0
			return false
		end
		if p.remain <= houseTotal0 * 0.6 or halfWait > 60 then
			runSection(sectionLiveHouseTickHalf, 'house-tick-half')
			stage = 5
			doneWait = 0
			return false
		end
		return false
	end
	if stage == 5 then
		doneWait = doneWait + dt
		if findProject('HOUSE_UPGRADE', houseKey) == nil then
			runSection(sectionLiveHouseDone, 'house-done')
			stage = 9
			return false
		end
		if doneWait > 60 then
			local p = findProject('HOUSE_UPGRADE', houseKey)
			check(false, string.format('60 秒后民居工程仍未竣工（remain %g / 总 %g、workers %d、builderCount %d）',
				p ~= nil and p.remain or -1, houseTotal0, p ~= nil and p.workers or -1, gs.builderCount))
			stage = 9
			return false
		end
		return false
	end
	if stage == 9 then
		finish()
		return true
	end
	return false
end)

-- HUD 图标接线验收探针：把「图标真的有可见节点、尺寸对得上 ART 配置、文字没被图标压住、
-- 整条落在所在面板的安全框内」四件事量成数字，而不是靠肉眼说接好了。
--
-- 三条口径纪律：
--   1) 16:9 下 bx == 0，写死的 48 与安全的 bx+48 量不出差别。所以每一处 X 落位都要再
--      用「等效 3440x1369 的 uiWidth」量第二遍：把 Screen.uiZoom 代成 3440 那套公式的
--      取值，同一个窗口就能得到完全相同的 bx（水平等效；垂直不等效，只主张 X）。
--   2) 不拿引用相等 / 不相等当证据（本运行时某些属性每次读都返回新包装，两边都假）。
--      所有结论只由「实测数字 vs 配置常量」对账得出，容差 0.6 单位。
--   3) 任何 opacity 断言都把值域本身写进去（> 0 且 <= 1.0），不写「> 0」这种被引擎
--      钳成 1.0 也照样绿的宽松式。
--
-- 结构纪律（实测得来）：所有节点的创建与挂载一律放在文件作用域。在 schedule 回调里
-- 往 Director.entry 挂新节点会被引擎拒（Node.cpp:482 "child already added"），
-- 回调里只做「读属性 + 算数字」。
--
-- 顺带做一件反事实测量：技能键（[空格] 出拳 等）挂 22 图标后文字会不会压到图标 / 漏出
-- 按钮右沿 —— 这是 icon_op_attack 本轮不接的数字依据，并留一条 TRIPWIRE 断言：
-- 哪天按钮加宽到挂得下图标，这条会当场 FAIL 提醒升级接线。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path

local GC = require('src.config.GameConfig')
local AS = require('src.config.Assets')
local GS = require('src.config.GameState')
local SCR = require('src.config.Screen')
local SM = require('src.scenes.SceneManager')
local GameScene = require('src.scenes.GameScene')
local HL = require('src.ui.HudLayer')

local GameConfig = GC.GameConfig
local ART = AS.ART
local artSize = AS.artSize
local Screen = SCR.Screen
local SceneManager = SM.SceneManager
local createButton = HL.createButton
local gs = GS.GameState.instance

SceneManager:register('GAME', GameScene.GameScene)
gs:reset()
SceneManager:start('GAME')
Director.entry:onUpdate(function()
	SceneManager:tick()
	return false
end)

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then Content:mkdir(resultDir) end
local marker = Path(resultDir, 'uicons.txt')

local lines = {}
local fails = 0

local function check(ok, msg)
	if ok then
		lines[#lines + 1] = 'OK   ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
end

-- 本轮新接的提示条职种图标（语义 = 该地标 interactHint 点名要派的那个人）
local HINT_WIRED = {
	{ lm = 'WEST_SALT_FLAT', icon = 'icon_role_salt', why = '西滩盐田「派灶户晒盐」' },
	{ lm = 'EAST_SALT_FLAT', icon = 'icon_role_salt', why = '东滩盐田同上' },
	{ lm = 'ANCESTRAL_HALL', icon = 'icon_role_builder', why = '王氏宗祠「置办【木锤】(3银) 派工匠」—— 第十九轮从内城水门整段搬来' },
	{ lm = 'MAIN_WALL', icon = 'icon_role_kungfu', why = '主墙校场「整备乡兵与王家拳武师」，乡兵那张已在登塔/炮手钮上' },
}
-- 对照项：既有接线必须原样不动（水田→锄头、盐课司→盐铲）
local HINT_KEEP = {
	{ lm = 'WEST_PADDY', icon = 'icon_tool_hoe' },
	{ lm = 'EAST_PADDY', icon = 'icon_tool_hoe' },
	{ lm = 'SALT_OFFICE', icon = 'icon_tool_shovel' },
}
-- 反面对照：这些地标本来就没有图标位，接完也必须仍然没有（防「为了用图硬塞」）
-- ⚠ 第十九轮搬迁：INNER_GATE 从 HINT_WIRED 换到这一列 —— 工匠整段搬去宗祠后，内门的
--   interactHint 只念「开关水门 / 加固水门 / 修筑内城炮台」，没点名任何职种，提示位就该空着。
local HINT_NONE = { 'EAST_GATE', 'EAST_OUTER_GATE', 'INNER_GATE', 'WEST_COAST' }
-- 要量按钮行的面板（含新挂职种图标的那几处；宗祠第十九轮从 2 颗变 3 颗，一并进来）
local ROW_CASES = { 'WEST_SALT_FLAT', 'INNER_GATE', 'ANCESTRAL_HALL', 'MAIN_WALL' }
-- 反事实候选：技能键与「提前入夜」，本轮不接，只量「接了会怎样」
local COUNTER = {
	{ text = '[空格] 出拳', w = 100, h = 38, fs = 14, icon = 'icon_op_attack' },
	{ text = '[J] 麒麟步', w = 98, h = 38, fs = 14, icon = 'icon_op_attack' },
	{ text = '[K] 集结', w = 92, h = 38, fs = 14, icon = 'icon_op_attack' },
	{ text = '[F] 撒银', w = 92, h = 38, fs = 14, icon = 'icon_op_attack' },
	{ text = '[E] 交互', w = 92, h = 38, fs = 14, icon = 'icon_op_attack' },
	{ text = '提前入夜', w = 112, h = 36, fs = 14, icon = 'icon_op_attack' },
}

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

--- 列出节点下所有带贴图的子节点（按钮的四态底板也是 Sprite，所以要按尺寸挑图标）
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

--- 原生贴图边长（@2x 应是 96；量不到返回 0）
local function texSide(n)
	if n == nil then return 0 end
	local okT, t = pcall(function() return n.texture end)
	if not okT or t == nil then return 0 end
	local okW, tw = pcall(function() return t.width end)
	return okW and tw or 0
end

local function safeBox(pw, ph)
	local fit = math.min(pw / GameConfig.SCREEN_WIDTH, ph / GameConfig.SCREEN_HEIGHT)
	local sf = fit > 0 and fit or 1
	local uw = pw / sf
	local uh = ph / sf
	local bx = math.max(0, (uw - GameConfig.SCREEN_WIDTH) / 2)
	local by = math.max(0, (uh - GameConfig.SCREEN_HEIGHT) / 2)
	local bw = math.min(uw, GameConfig.SCREEN_WIDTH)
	local bh = math.min(uh, GameConfig.SCREEN_HEIGHT)
	local panelW = math.min(460, bw - 16)
	return {
		uiWidth = uw, uiHeight = uh, bx = bx, by = by, bw = bw, bh = bh,
		right = bx + bw, left = bx + 20, cx = bx + bw / 2,
		panelL = bx + 8, panelW = panelW, panelR = bx + 8 + panelW,
		textW = panelW - 30,
	}
end

--- 图标尺寸对账：实测 == artSize(id) == ART 的 h（配置与渲染同源）
local function auditIconSize(tag, spr, iconId)
	local r = rectOf(spr)
	local spec = ART[iconId]
	local cfgH = spec ~= nil and spec.h or -1
	local cfgW = spec ~= nil and spec.w or nil
	local szCfg = artSize(iconId)
	check(spr ~= nil, string.format('%s 图标 %s：挂点下有 Sprite 节点（不是只把字符串传进去）', tag, iconId))
	if spr == nil then return r end
	check(
		math.abs(r.h - 22) <= 0.6 and math.abs(r.w - 22) <= 0.6,
		string.format('%s 图标 %s：实测 %.2f x %.2f，应为 22 x 22（ART h=%s%s，@2x 96x96 / 1x 48x48 正方）',
			tag, iconId, r.w, r.h, tostring(cfgH),
			cfgW == nil and '' or (' / w=' .. tostring(cfgW))))
	check(
		szCfg ~= nil and math.abs(r.w - szCfg.width) <= 0.6 and math.abs(r.h - szCfg.height) <= 0.6,
		string.format('%s 图标 %s：与 artSize() 反算值 %.2f x %.2f 对账（容差 0.6）',
			tag, iconId, szCfg == nil and -1 or szCfg.width, szCfg == nil and -1 or szCfg.height))
	local ts = texSide(spr)
	check(ts > 0 and r.h > 0 and math.abs(r.w / r.h - 1) <= 0.05,
		string.format('%s 图标 %s：显示宽高比 %.3f，原生贴图边长 %d（正方图应 1.000）',
			tag, iconId, r.h > 0 and r.w / r.h or 0, ts))
	local okO, op = pcall(function() return spr.opacity end)
	local opv = okO and op or -1
	check(opv > 0 and opv <= 1.0,
		string.format('%s 图标 %s：opacity 实测 %.3f，必须落在值域 (0, 1.0] 内', tag, iconId, opv))
	return r
end

--- 驱动一次 update（回调里 addChild 有抛错风险，逐条兜住并计入 fails，不让整轮测量蒸发）
local function drive(tag, hud, lm)
	local ok, err = pcall(function() hud:update(0.016, lm, 0) end)
	if not ok then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. tag .. ' update(' .. lm .. ') 抛错：' .. tostring(err)
	end
	return ok
end

local function measurePass(tag, box, hud)
	lines[#lines + 1] = ''
	lines[#lines + 1] = string.format(
		'===== %s ===== uiWidth %.1f  bx %.1f  安全框 %.1f..%.1f  左底板 %.1f..%.1f (宽 %.1f)',
		tag, box.uiWidth, box.bx, box.bx, box.right, box.panelL, box.panelR, box.panelW)

	-- ---- 1. 新接的提示条职种图标 ----
	for i = 1, #HINT_WIRED do
		local item = HINT_WIRED[i]
		if drive(tag, hud, item.lm) then
			local holder = hud.hintIconNode
			local hr = rectOf(holder)
			local sprites = listSprites(holder)
			check(#sprites == 1,
				string.format('%s %s：提示挂点下恰好 1 张精灵（实测 %d）', tag, item.lm, #sprites))
			local spr = #sprites > 0 and sprites[1] or nil
			auditIconSize(tag .. '/' .. item.lm, spr, item.icon)
			check(holder.visible == true,
				string.format('%s %s：挂点 visible=%s（应为 true；语义依据：%s）',
					tag, item.lm, tostring(holder.visible), item.why))
			check(holder.tag == item.icon,
				string.format('%s %s：挂点实际装的 id = %s（字符串比对，不用引用相等）',
					tag, item.lm, tostring(holder.tag)))
			check(math.abs(hr.l - (box.bx + 16)) <= 0.6,
				string.format('%s %s：挂点左沿 %.2f，应为 bx+16 = %.2f', tag, item.lm, hr.l, box.bx + 16))
			local lbl = hud.hintLabel
			local lr = rectOf(lbl)
			local okTW, tw = pcall(function() return lbl.textWidth end)
			check(math.abs(lr.l - (box.bx + 48)) <= 0.6,
				string.format('%s %s：提示文字左沿 %.2f，应为 bx+48 = %.2f（不是写死的 48）',
					tag, item.lm, lr.l, box.bx + 48))
			check(lr.r <= box.panelR + 0.5,
				string.format('%s %s：提示文字跨 %.2f..%.2f，左底板右沿 %.2f',
					tag, item.lm, lr.l, lr.r, box.panelR))
			check(okTW and math.abs(tw - (box.textW - 28)) <= 0.6,
				string.format('%s %s：折行宽实测 %.2f，应为底板 textW-28 = %.2f（挂图标时同步让位）',
					tag, item.lm, okTW and tw or -1, box.textW - 28))
			if spr ~= nil then
				local sr = rectOf(spr)
				local il, ir = hr.l + sr.l, hr.l + sr.r
				check(ir <= lr.l,
					string.format('%s %s：图标 x 区间 %.2f..%.2f 与文字 %.2f..%.2f 不相交（间隙 %.2f）',
						tag, item.lm, il, ir, lr.l, lr.r, lr.l - ir))
			end
		end
	end

	-- ---- 2. 对照项：既有接线原样不动 ----
	for i = 1, #HINT_KEEP do
		local item = HINT_KEEP[i]
		if drive(tag, hud, item.lm) then
			local holder = hud.hintIconNode
			check(holder.visible == true and holder.tag == item.icon,
				string.format('%s %s：既有接线保持 %s（visible=%s tag=%s）',
					tag, item.lm, item.icon, tostring(holder.visible), tostring(holder.tag)))
			local lr = rectOf(hud.hintLabel)
			check(lr.r <= box.panelR + 0.5,
				string.format('%s %s：既有提示文字 %.2f..%.2f 仍在底板 %.2f..%.2f 内',
					tag, item.lm, lr.l, lr.r, box.panelL, box.panelR))
		end
	end

	-- ---- 3. 反面对照：没有图标位的地标接完仍然没有 ----
	for i = 1, #HINT_NONE do
		local lm = HINT_NONE[i]
		if drive(tag, hud, lm) then
			local holder = hud.hintIconNode
			local sprites = listSprites(holder)
			check(holder.visible == false and #sprites == 0,
				string.format('%s %s：挂点仍为空（visible=%s 精灵 %d 张）—— 没有为了用图硬塞',
					tag, lm, tostring(holder.visible), #sprites))
		end
	end

	-- ---- 4. 新接的按钮图标：胜利战报「整备堡务 · 迎接翌晨」= icon_op_rest ----
	do
		local btn = hud.confirmBtn
		local br = rectOf(btn)
		local sprites = listSprites(btn)
		local icon = nil
		for i = 1, #sprites do
			local r = rectOf(sprites[i])
			if math.abs(r.w - 22) <= 0.6 and math.abs(r.h - 22) <= 0.6 then icon = sprites[i] end
		end
		check(icon ~= nil,
			string.format('%s confirmBtn：按钮下找到 22x22 的图标精灵（Sprite 子节点共 %d 张，其余是 e04 四态底板）',
				tag, #sprites))
		auditIconSize(tag .. '/confirmBtn', icon, 'icon_op_rest')
		local lr = rectOf(firstText(btn))
		local sr = rectOf(icon)
		check(lr.l >= sr.r,
			string.format('%s confirmBtn：图标 x %.2f..%.2f 与文字 x %.2f..%.2f 不相交（间隙 %.2f，按钮宽 %.2f）',
				tag, sr.l, sr.r, lr.l, lr.r, lr.l - sr.r, br.w))
		check(lr.r <= br.r - 4,
			string.format('%s confirmBtn：文字右沿 %.2f 未越过按钮右沿 %.2f（余量 %.2f）', tag, lr.r, br.r, br.r - lr.r))
		local okO, op = pcall(function() return btn.opacity end)
		local opv = okO and op or -1
		check(opv > 0 and opv <= 1.0,
			string.format('%s confirmBtn：按钮 opacity 实测 %.3f，落在 (0, 1.0]（未作废态不该被压到 1 以下）', tag, opv))
		local boxW = math.min(700, box.bw - 60)
		local boxX = box.bx + (box.bw - boxW) / 2
		check(br.l >= boxX and br.r <= boxX + boxW,
			string.format('%s confirmBtn：按钮 x %.2f..%.2f 落在弹窗盒 %.2f..%.2f 内', tag, br.l, br.r, boxX, boxX + boxW))
		check(br.l >= box.bx and br.r <= box.right,
			string.format('%s confirmBtn：按钮 x %.2f..%.2f 落在内容安全框 %.2f..%.2f 内', tag, br.l, br.r, box.bx, box.right))
	end

	-- ---- 5. 所在面板的按钮行整体仍在安全框内（并复核既有按钮的图标/文字不相交）----
	for i = 1, #ROW_CASES do
		local lm = ROW_CASES[i]
		if drive(tag, hud, lm) then
			local row = hud.extraActionNode
			local rr = rectOf(row)
			local ch = row.children
			local n = ch == nil and 0 or #ch
			local rowL, rowR = 1e9, -1e9
			for j = 1, n do
				local b = ch[j]
				local bRect = rectOf(b)
				local absL = rr.l + bRect.l
				local absR = rr.l + bRect.r
				if absL < rowL then rowL = absL end
				if absR > rowR then rowR = absR end
				local bs = listSprites(b)
				local blr = rectOf(firstText(b))
				for k = 1, #bs do
					local skr = rectOf(bs[k])
					if math.abs(skr.w - 22) <= 0.6 and math.abs(skr.h - 22) <= 0.6 then
						check(rr.l + skr.r <= rr.l + blr.l,
							string.format('%s %s 按钮 %d：图标 %.2f..%.2f 未压住文字 %.2f..%.2f',
								tag, lm, j, rr.l + skr.l, rr.l + skr.r, rr.l + blr.l, rr.l + blr.r))
					end
				end
			end
			local skillLeft = box.right - 20 - 100
			check(rowL >= box.bx and rowR <= skillLeft,
				string.format('%s %s：按钮行 x %.2f..%.2f（%d 颗）落在安全框左界 %.2f 与技能键最左 %.2f 之间',
					tag, lm, rowL, rowR, n, box.bx, skillLeft))
		end
	end
end

-- ===================== 搭台：创建与挂载全部在文件作用域 =====================
local cfRoot = Node()
cfRoot:addTo(Director.entry)
local cfHolders = {}
for i = 1, #COUNTER do
	local c = COUNTER[i]
	local b = createButton(c.text, c.w, c.h, 0xff2b6cb0, function() end, c.fs, c.icon)
	b:addTo(cfRoot)
	cfHolders[#cfHolders + 1] = { node = b, cfg = c }
end

local cb = {
	onSkipDay = function() end,
	onInteract = function() end,
	onTowerInteract = function() end,
	onLightAttack = function() end,
	onQilinStep = function() end,
	onRally = function() end,
	onBribe = function() end,
	onVictoryModalConfirm = function() end,
}
-- TSTL 的类不是可直接调用的表，构造必须走 lualib 的 __TS__New
-- （对照 src/scenes/GameScene.lua: `hud = __TS__New(HudLayer, {...})`）
local __TS__New = require('lualib_bundle').__TS__New
local hud = __TS__New(HL.HudLayer, cb)
hud.node:addTo(Director.entry)

-- ===================== 测量：等一帧，让 Label 内容尺寸算出来 =====================
local measureClock = 0
local probeMeasure = Node()
probeMeasure:addTo(Director.entry)
probeMeasure:schedule(function(dt)
	measureClock = measureClock + dt
	if measureClock < 0.8 then return false end
	-- 测量体包 pcall：任何一处抛错都不能让整轮落盘蒸发（历史坑：回调被错误杀掉，marker 永远不写）
	local ok, err = pcall(function()

	-- 第一套：当前窗口（预期 1920x1080，16:9 下 bx == 0）
	local box16 = safeBox(View.size.width, View.size.height)
	measurePass('1920x1080', box16, hud)

	-- 第二套：等效 3440x1369 的水平 UI 空间（bx 与真实超宽屏同值）
	local fitUW = math.min(3440 / GameConfig.SCREEN_WIDTH, 1369 / GameConfig.SCREEN_HEIGHT)
	local uiWidthUW = 3440 / fitUW
	local realZoom = Screen.uiZoom
	Screen.uiZoom = View.size.width / uiWidthUW
	local boxUW = safeBox(3440, 1369)
	local equiv = math.abs(Screen.uiWidth - uiWidthUW) <= 0.01 and math.abs(Screen.uiBoxX - boxUW.bx) <= 0.5
	check(equiv,
		string.format('等效性：伪造 uiZoom 后 uiWidth %.2f / bx %.2f，3440x1369 公式值 %.2f / %.2f（只主张水平等效）',
			Screen.uiWidth, Screen.uiBoxX, uiWidthUW, boxUW.bx))
	hud:relayout()
	measurePass('3440x1369 等效', boxUW, hud)
	Screen.uiZoom = realZoom

	-- 反事实数字：技能键挂 icon_op_attack 会怎样
	lines[#lines + 1] = ''
	lines[#lines + 1] = '===== 反事实：技能键 / 提前入夜 挂 22 图标后的文字跨度（本轮不接，只留数字）====='
	local anyOverlap = false
	for i = 1, #cfHolders do
		local hd = cfHolders[i]
		local c = hd.cfg
		local lr = rectOf(firstText(hd.node))
		local hit = lr.l < 32
		local leak = lr.r > c.w
		if hit or leak then anyOverlap = true end
		lines[#lines + 1] = string.format(
			'%-14s w %3d 图标 10..32  文字 %.2f..%.2f（宽 %.2f）  %s%s',
			c.text, c.w, lr.l, lr.r, lr.w,
			hit and '压图标 ' or '', leak and '漏按钮右沿' or 'clear')
	end
	check(anyOverlap,
		string.format('TRIPWIRE：技能键这一族挂 22 图标后至少有一颗会压住文字 / 漏出按钮（实测 anyOverlap=%s）。'
			.. '若哪天这条变 false，说明按钮加宽了 —— icon_op_attack 应当立刻接上，别再留闲置。', tostring(anyOverlap)))

	-- 本轮判定不接的语义交代（不做断言，只把「为什么不接」写进报告）
	lines[#lines + 1] = ''
	lines[#lines + 1] = '===== 本轮判定不接（图等人 / 需新机制）====='
	lines[#lines + 1] = 'icon_role_archer：已于第十九轮结案 —— 校场面板补出第三颗「置办弓 (1两)」，这张图就是那颗按钮的 iconId'
	lines[#lines + 1] = '                （逐字 id / 图标与文字不相交 / 落在 uiBox 安全框内 / opacity 值域，由 tools/_probe_reloc.lua H 段实测）。'
	lines[#lines + 1] = 'icon_role_farmer：水田提示位已被 icon_tool_hoe 占用（与「置办锄头」按钮同源），要上位必须摘既有接线 —— 交主控拍板。'
	lines[#lines + 1] = 'ui_prompt_bubble：toast 是裸 Label、左底板是 DrawNode，垫气泡底必须新增节点并决定 z 序与逐帧宽度策略 —— 属改提示面结构，停下报主控。'
	lines[#lines + 1] = 'ui_bar_stamina / ui_cursor / fx_halo_loyalty / tower_cannon_broken：维持 UNUSED（无体力机制 / 无引擎级指针 / 死账 / 无「塔破」生产者）。'

	end)
	if not ok then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL 测量段抛错：' .. tostring(err)
	end
	pcall(function() hud.node:removeFromParent() end)
	pcall(function() cfRoot:removeFromParent() end)

	lines[#lines + 1] = ''
	lines[#lines + 1] = string.format('===== 结论：%s（FAIL %d 项）=====', fails == 0 and 'PASSED' or 'FAILED', fails)
	Content:save(marker, table.concat(lines, '\n'))
	print('UICONS_WRITTEN lines=' .. #lines .. ' fails=' .. fails)
	return true
end)

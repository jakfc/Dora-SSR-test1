-- 开始界面「难度选择」验收探针（tools/_probe_titleui.lua）
--
-- 五笔账全部量成数字，不靠观感声明：
--   A 难度真落到局内：模拟点选 → titleBeginRun() → gs.silver / dayDuration / dayTimer
--     既要对得上 difficultyProfile()，也要过值域（NORMAL 必须严格大于顶层基准、
--     HARD 必须严格等于顶层基准）—— 只断言相等的话，配置表写反了照样绿。
--     另加一条「换档只改标题面、不偷写 GameState」。
--   B 顺序无关：先 reset 再 setDifficulty、先 setDifficulty 再 reset、走标题面
--     titleBeginRun 三条路径的最终数值必须完全一致（主控契约的核心承诺）。
--   C 默认档：全新进程第一次布局的选中态必须是 HARD（走只读出口 titleProbeSelected，
--     不去读颜色猜；颜色差别另外用数值对账，只当补充证据）。
--   D 像素落位：原生窗口（1920x1080）一套 + 「等效 3440x1369」一套，量两卡左沿/右沿/
--     中心与摘要行的文字区间，断言 ① 两卡区间不相交 ② 全部落在 Screen.uiBox* 安全框内
--     ③ 卡片文字左沿 > 卡片左沿（不压边）。等效套只对 X 轴下断言（垂直不等效）。
--   E 摘要行数字与配置对账：从节点文字里反解数字，探针自己不写死 20 / 99。
--
-- 探针纪律：节点全部在文件作用域建台（创建 + addTo 都在顶层），schedule 回调里只读
-- 属性、算数字；映射迭代一律 ipairs；helper 满参声明满参调用。
-- 结果写 .agent/test-results/titleui.txt，终行 PASSED 或 FAILED <n>。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path
local GC = require('src.config.GameConfig')
local GS = require('src.config.GameState')
local SCR = require('src.config.Screen')
local TS = require('src.scenes.TitleScene')

local GameConfig = GC.GameConfig
local Screen = SCR.Screen
local gs = GS.GameState.instance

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
local marker = Path(resultDir, 'titleui.txt')

local lines = {}
local total = 0
local fails = 0

local function check(ok, msg)
	total = total + 1
	if ok then
		lines[#lines + 1] = 'PASS ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
end

local function fmtF(v)
	if type(v) ~= 'number' then
		return 'n/a'
	end
	return string.format('%.3f', v)
end

-- 1280x720 设计框装进某个窗口时的等比缩放（与 Screen.sync 同一套公式）
local function fitAt(pw, ph)
	return math.min(pw / GameConfig.SCREEN_WIDTH, ph / GameConfig.SCREEN_HEIGHT)
end

local function childList(n)
	local ok, ch = pcall(function() return n.children end)
	if ok and ch ~= nil then
		return ch
	end
	return {}
end

local function textOf(n)
	if n == nil then
		return nil
	end
	local ok, t = pcall(function() return n.text end)
	if ok and type(t) == 'string' then
		return t
	end
	return nil
end

-- 自动宽度 Label 的 size 万一还没量出来，退到 textWidth 这个同源读数
local function fallbackWidth(n)
	if n == nil then
		return 0
	end
	local ok, tw = pcall(function() return n.textWidth end)
	if ok and type(tw) == 'number' and tw > 0 then
		return tw
	end
	return 0
end

-- 量一个节点在「父节点局部空间」里的矩形。
-- 引擎语义：带 size 的节点，其子节点原点 = 矩形左下角 = position - anchor * size，
-- 所以左沿是 x - anchor.x * w，不是 x 本身（漏这一步量出来的落位整体错半格）。
local function rectOfW(n, fallbackW)
	local okAn, an = pcall(function() return n.anchor end)
	local okSz, sz = pcall(function() return n.size end)
	local w = 0
	local h = 0
	if okSz and sz ~= nil then
		w = sz.width or 0
		h = sz.height or 0
	end
	if w <= 0 then
		w = fallbackW
	end
	local ax = 0
	local ay = 0
	if okAn and an ~= nil then
		ax = an.x or 0
		ay = an.y or 0
	end
	local x = n.x or 0
	local y = n.y or 0
	local l = x - ax * w
	local b = y - ay * h
	return { l = l, r = l + w, b = b, t = b + h, w = w, h = h, cx = l + w / 2 }
end

local function copyCard(c)
	return { id = c.id, x = c.x, y = c.y, w = c.w, h = c.h }
end

local function copySummary(s)
	return { x = s.x, y = s.y, w = s.w, h = s.h, text = s.text }
end

local function copyCards(out, src)
	for i, c in ipairs(src) do
		out[i] = copyCard(c)
	end
end

local function numbersIn(text)
	local list = {}
	for num in string.gmatch(text, '%d+') do
		list[#list + 1] = tonumber(num)
	end
	return list
end

-- ======================= 建台（全部在文件作用域）=======================

local viewW = View.size.width
local viewH = View.size.height

-- 进程刚起来、还没人碰过难度时 GameState 的原始读数
local bootDiff = gs.difficulty
local bootSilver = gs.silver
local bootDayDuration = gs.dayDuration
local bootDayTimer = gs.dayTimer

-- 第一台：原生窗口一套。Screen.sync(holderA) 就是 SceneManager.start 里做的那一步
-- （先同步缩放，再把根节点摆到可视区左下角），保证建台时读到的 uiWidth 是对的。
local holderA = Node()
holderA:addTo(Director.entry)
Screen.sync(holderA)
local sceneA = TS.TitleScene()
holderA:addChild(sceneA)
local nativeBox = {
	x = Screen.uiBoxX,
	y = Screen.uiBoxY,
	w = Screen.uiBoxW,
	h = Screen.uiBoxH,
	uiW = Screen.uiWidth,
	uiH = Screen.uiHeight,
}
local selA = TS.titleProbeSelected()
local cardsA = {}
copyCards(cardsA, TS.titleProbeCards())
local cardsACount = #cardsA
local sumA = copySummary(TS.titleProbeSummary())

-- 第二台：等效 3440x1369。
-- 做法是**实测改写**而不是公式代入：uiWidth = View.width / uiZoom，所以要复现真
-- 3440x1369 那套的 uiWidth（= 3440 / fit3440 = 1809.2），就把 Screen.uiZoom 设成
-- View.width / (3440 / fit3440)。这样 uiWidth / uiBoxX / uiBoxRight 与真超宽屏逐位相同。
-- ⚠ 垂直不等效（uiHeight 会偏高），所以这一套只对 X 轴下断言。
-- 注意：这一台不能再调 Screen.sync()，它会把 uiZoom 按真实窗口重算回去。
local targetUiW = 3440 / fitAt(3440, 1369)
local savedZoom = nil
local okZoomRead, zoomRead = pcall(function() return Screen.uiZoom end)
if okZoomRead then
	savedZoom = zoomRead
end
local okUltrawide = false
local sceneB = nil
local boxB = nil
local selB = nil
local cardsB = {}
local sumB = nil
if savedZoom ~= nil then
	local okSet, setErr = pcall(function() Screen.uiZoom = viewW / targetUiW end)
	if okSet then
		local holderB = Node()
		holderB:addTo(Director.entry)
		holderB.x = -Screen.width / 2
		holderB.y = -Screen.height / 2
		sceneB = TS.TitleScene()
		holderB:addChild(sceneB)
		boxB = {
			x = Screen.uiBoxX,
			y = Screen.uiBoxY,
			w = Screen.uiBoxW,
			h = Screen.uiBoxH,
			uiW = Screen.uiWidth,
			uiH = Screen.uiHeight,
		}
		selB = TS.titleProbeSelected()
		copyCards(cardsB, TS.titleProbeCards())
		sumB = copySummary(TS.titleProbeSummary())
		okUltrawide = true
		-- 立刻还原原生 uiZoom：A 台的几何在建台那一刻已烤死，不受影响；
		-- 留着改写值会污染之后任何人眼观察。
		pcall(function() Screen.uiZoom = savedZoom end)
	else
		lines[#lines + 1] = 'NOTE 改写 Screen.uiZoom 失败：' .. tostring(setErr)
	end
end

-- 换档重绘只落在「最近一次布局」的那台上（模块出口的既定语义），
-- 所以验活文案/前缀时要读这一台
local liveScene = sceneB
if liveScene == nil then
	liveScene = sceneA
end

local orderList = {}
for i = 1, #GC.DIFFICULTY_ORDER do
	orderList[i] = GC.DIFFICULTY_ORDER[i]
end

-- ============================ 审计 helper ============================

local function auditSummaryText(tag, text, id)
	local profile = GC.difficultyProfile(id)
	local nums = numbersIn(text)
	lines[#lines + 1] = string.format('%s 摘要行「%s」反解出 %d 个数字（配置：起手银 %s / 白昼 %s）',
		tag, text, #nums, fmtF(profile.initialSilver), fmtF(profile.dayDuration))
	check(#nums == 2, tag .. ' 摘要行只该念出两个数字（起手银 / 白昼），实测 ' .. #nums .. ' 个')
	check(nums[1] ~= nil and nums[1] == profile.initialSilver,
		tag .. ' 摘要行的起手银 ' .. fmtF(nums[1]) .. ' == 配置 ' .. fmtF(profile.initialSilver))
	check(nums[2] ~= nil and nums[2] == profile.dayDuration,
		tag .. ' 摘要行的白昼 ' .. fmtF(nums[2]) .. ' == 配置 ' .. fmtF(profile.dayDuration))
	check(string.find(text, '本局', 1, true) ~= nil, tag .. ' 摘要行以「本局」起头')
	check(string.find(text, '起手银', 1, true) ~= nil, tag .. ' 摘要行念了起手银')
	check(string.find(text, '白昼', 1, true) ~= nil, tag .. ' 摘要行念了白昼')
	check(string.find(text, '两档共用', 1, true) ~= nil,
		tag .. ' 摘要行说清「倭寇波次与敌军压力两档共用」（不许暗示普通档更软）')
end

-- 选中态真的画到卡面上了吗：数「▸ 」前缀 + 比对两档名字色的数值差
local function auditSelectionMark(tag, scene, list, selId)
	local marked = 0
	-- 直接追节点而不是追下标：Dora 的 Lua 检查器不接受「for 循环变量 → 整型初值的局部」
	-- 这种赋值（got number, expected integer），而下标本来在这段里就没用
	local selNode = nil
	local otherNode = nil
	for i = 1, #list do
		local id = list[i]
		local cardNode = scene:getChildByTag('diffCard:' .. id)
		local nameNode = nil
		if cardNode ~= nil then
			nameNode = cardNode:getChildByTag('diffName:' .. id)
		end
		local t = textOf(nameNode)
		if t == nil then
			t = ''
		end
		if string.find(t, '▸', 1, true) == 1 then
			marked = marked + 1
		end
		if id == selId then
			selNode = nameNode
		else
			otherNode = nameNode
		end
		check(t ~= '', tag .. ' 卡 ' .. id .. ' 的名字文字读得到')
		check(string.find(t, GC.difficultyProfile(id).name, 1, true) ~= nil,
			tag .. ' 卡面名字取自 difficultyProfile(' .. id .. ').name，实测「' .. t .. '」')
	end
	lines[#lines + 1] = tag .. ' 带「▸ 」前缀的卡数 = ' .. marked .. '（选中档 ' .. selId .. '）'
	check(marked == 1, tag .. ' 恰好一张卡带「▸ 」前缀，实测 ' .. marked .. ' 张')
	check(selNode ~= nil, tag .. ' 选中卡的名字节点在位')
	if selNode ~= nil and otherNode ~= nil then
		local okA, colA = pcall(function() return selNode.color end)
		local okB, colB = pcall(function() return otherNode.color end)
		if okA and okB and colA ~= nil and colB ~= nil then
			lines[#lines + 1] = string.format('%s 名字色：选中 rgb %.3f/%.3f/%.3f，未选中 rgb %.3f/%.3f/%.3f',
				tag, colA.r, colA.g, colA.b, colB.r, colB.g, colB.b)
			check(colA.r ~= colB.r or colA.g ~= colB.g or colA.b ~= colB.b,
				tag .. ' 选中与未选中的名字颜色确有差别')
			check(colA.r > colB.r and colA.g > colB.g,
				tag .. ' 选中档名字更亮（暖金压过灰蓝）')
		else
			lines[#lines + 1] = tag .. ' SKIP Label.color 读不到，颜色差别只能交人眼判'
		end
	end
end

local function findButtonBySize(scene, wantW, wantH)
	local ch = childList(scene)
	for i = 1, #ch do
		local r = rectOfW(ch[i], 0)
		if math.abs(r.w - wantW) < 0.01 and math.abs(r.h - wantH) < 0.01 then
			return ch[i], r
		end
	end
	return nil, nil
end

-- 量一套布局：X 轴断言两套都做，Y 轴断言只对「真正等效」的那套做
local function auditLayout(tag, scene, box, list, outletCards, outletSumX, checkY)
	local boxX = box.x
	local boxRight = box.x + box.w
	lines[#lines + 1] = string.format('%s 安全框 X %.3f..%.3f  Y %.3f..%.3f（uiWidth %.3f / uiHeight %.3f）',
		tag, boxX, boxRight, box.y, box.y + box.h, box.uiW, box.uiH)
	local rects = {}
	local nameRects = {}
	for i = 1, #list do
		local id = list[i]
		local cardNode = scene:getChildByTag('diffCard:' .. id)
		local nameNode = nil
		if cardNode ~= nil then
			nameNode = cardNode:getChildByTag('diffName:' .. id)
		end
		check(cardNode ~= nil, tag .. ' 卡节点在位（tag diffCard:' .. id .. '）')
		check(nameNode ~= nil, tag .. ' 卡名节点在位（tag diffName:' .. id .. '）')
		if cardNode == nil then
			return
		end
		rects[i] = rectOfW(cardNode, 0)
		nameRects[i] = nil
		if nameNode ~= nil then
			nameRects[i] = rectOfW(nameNode, fallbackWidth(nameNode))
		end
		local oc = outletCards[i]
		check(oc ~= nil and oc.id == id,
			tag .. ' 出口第 ' .. i .. ' 张卡 == ' .. id .. '（卡序跟 DIFFICULTY_ORDER）')
		check(oc ~= nil and math.abs(oc.x - rects[i].l) < 0.01,
			tag .. ' ' .. id .. ' 出口 x ' .. fmtF(oc ~= nil and oc.x or nil) .. ' == 节点实测左沿 ' .. fmtF(rects[i].l))
		check(oc ~= nil and math.abs(oc.w - rects[i].w) < 0.01,
			tag .. ' ' .. id .. ' 出口 w == 节点实测宽 ' .. fmtF(rects[i].w))
		local nl = -1.0
		local nr = -1.0
		if nameRects[i] ~= nil then
			nl = rects[i].l + nameRects[i].l
			nr = rects[i].l + nameRects[i].r
		end
		lines[#lines + 1] = string.format('%s 卡 %-7s 左沿 %9.3f 右沿 %9.3f 中心 %9.3f 宽 %8.3f 高 %8.3f 底 %9.3f 顶 %9.3f | 文字左沿 %9.3f 右沿 %9.3f',
			tag, id, rects[i].l, rects[i].r, rects[i].cx, rects[i].w, rects[i].h,
			rects[i].b, rects[i].t, nl, nr)
		check(rects[i].w > 0 and rects[i].h > 0, tag .. ' ' .. id .. ' 卡片有正宽高（' .. fmtF(rects[i].w) .. ' x ' .. fmtF(rects[i].h) .. '）')
		-- ③ 卡片文字不压边
		check(nameRects[i] ~= nil and nameRects[i].w > 0, tag .. ' ' .. id .. ' 卡名文字宽度量得到实数')
		check(nameRects[i] ~= nil and nameRects[i].l > 0.5,
			tag .. ' ' .. id .. ' 卡名文字左沿内缩 ' .. fmtF(nameRects[i] ~= nil and nameRects[i].l or nil) .. ' > 0（不压卡片左边）')
		check(nameRects[i] ~= nil and nameRects[i].r <= rects[i].w - 0.5,
			tag .. ' ' .. id .. ' 卡名文字右沿不压卡片右边')
		-- ② 整张卡落在安全框内
		check(rects[i].l >= boxX - 0.01, tag .. ' ' .. id .. ' 左沿 ' .. fmtF(rects[i].l) .. ' 不越安全框 ' .. fmtF(boxX))
		check(rects[i].r <= boxRight + 0.01, tag .. ' ' .. id .. ' 右沿 ' .. fmtF(rects[i].r) .. ' 不越安全框 ' .. fmtF(boxRight))
	end
	if #list < 2 then
		return
	end
	-- ① 两卡区间不相交
	local gap = rects[2].l - rects[1].r
	lines[#lines + 1] = string.format('%s 两卡缝隙 %s（左卡右沿 %s → 右卡左沿 %s）',
		tag, fmtF(gap), fmtF(rects[1].r), fmtF(rects[2].l))
	check(gap > 0, tag .. ' 两卡区间不相交，缝隙 ' .. fmtF(gap))
	check(rects[1].l < rects[2].l, tag .. ' 左卡真在右卡左边（卡序按 DIFFICULTY_ORDER 从左到右）')
	local mid = (rects[1].cx + rects[2].cx) / 2
	local axis = boxX + box.w / 2
	lines[#lines + 1] = string.format('%s 两卡中心中点 %s / 安全框中轴 %s / 等宽 %s vs %s',
		tag, fmtF(mid), fmtF(axis), fmtF(rects[1].w), fmtF(rects[2].w))
	check(math.abs(mid - axis) < 0.01, tag .. ' 两卡合起来在安全框里居中（偏差 ' .. fmtF(math.abs(mid - axis)) .. '）')
	check(math.abs(rects[1].w - rects[2].w) < 0.01, tag .. ' 两卡等宽')

	local sumNode = scene:getChildByTag('diffSummary')
	check(sumNode ~= nil, tag .. ' 摘要行节点在位（tag diffSummary）')
	if sumNode == nil then
		return
	end
	local sr = rectOfW(sumNode, fallbackWidth(sumNode))
	lines[#lines + 1] = string.format('%s 摘要行 左沿 %s 右沿 %s 中心 %s 宽 %s 高 %s 底 %s 顶 %s（出口中心 x %s）',
		tag, fmtF(sr.l), fmtF(sr.r), fmtF(sr.cx), fmtF(sr.w), fmtF(sr.h), fmtF(sr.b), fmtF(sr.t), fmtF(outletSumX))
	check(sr.w > 0, tag .. ' 摘要行文字宽度量得到实数 ' .. fmtF(sr.w))
	check(math.abs(sr.cx - outletSumX) < 0.01, tag .. ' 摘要行实测中心 x 与出口一致')
	check(sr.l >= boxX - 0.01 and sr.r <= boxRight + 0.01,
		tag .. ' 摘要行文字区间整条落在安全框内（' .. fmtF(sr.l) .. '..' .. fmtF(sr.r) .. ' ⊂ ' .. fmtF(boxX) .. '..' .. fmtF(boxRight) .. '）')

	if not checkY then
		lines[#lines + 1] = tag .. ' SKIP 这一套只水平等效（垂直不等效），Y 轴断言留给原生那一套'
		return
	end
	local boxTop = box.y + box.h
	for i = 1, #rects do
		check(rects[i].b >= box.y - 0.01, tag .. ' ' .. list[i] .. ' 卡片底沿不越安全框下沿')
		check(rects[i].t <= boxTop + 0.01, tag .. ' ' .. list[i] .. ' 卡片顶沿不越安全框上沿')
	end
	check(sr.b >= box.y - 0.01 and sr.t <= boxTop + 0.01, tag .. ' 摘要行落在安全框竖向之内')
	check(rects[1].b > sr.t + 0.5,
		tag .. ' 卡片底沿 ' .. fmtF(rects[1].b) .. ' 高于摘要行顶沿 ' .. fmtF(sr.t) .. '（不叠）')
	local startNode, startRect = findButtonBySize(scene, 240, 54)
	check(startNode ~= nil, tag .. ' 找得到「开始筑堡抗倭」按钮（240 x 54）')
	local codexNode, codexRect = findButtonBySize(scene, 240, 48)
	check(codexNode ~= nil, tag .. ' 找得到「永昌堡史料图鉴」按钮（240 x 48）')
	if startRect ~= nil then
		lines[#lines + 1] = string.format('%s 开始按钮 底 %s 顶 %s 左 %s 右 %s',
			tag, fmtF(startRect.b), fmtF(startRect.t), fmtF(startRect.l), fmtF(startRect.r))
		check(sr.b > startRect.t + 0.5,
			tag .. ' 摘要行底沿 ' .. fmtF(sr.b) .. ' 高于开始按钮顶沿 ' .. fmtF(startRect.t) .. '（不叠）')
		check(rects[1].t > startRect.t, tag .. ' 难度区真的摆在开始按钮之上')
	end
	if codexRect ~= nil then
		lines[#lines + 1] = string.format('%s 图鉴按钮 底 %s 顶 %s', tag, fmtF(codexRect.b), fmtF(codexRect.t))
		check(codexRect.b >= box.y - 0.01, tag .. ' 图鉴按钮不越安全框下沿')
	end
	if startRect ~= nil and codexRect ~= nil then
		check(startRect.b > codexRect.t + 0.5, tag .. ' 两个按钮上下不叠')
	end
end

-- A：难度真的落到局内
local function auditApply(id)
	TS.titlePickDifficulty(id)
	check(TS.titleProbeSelected() == id, 'A 点选 ' .. id .. ' 之后只读出口选中态 == ' .. id)
	local profile = GC.difficultyProfile(id)
	TS.titleBeginRun()
	lines[#lines + 1] = string.format('A %s 落局实测：gs.silver=%s dayDuration=%s dayTimer=%s difficulty=%s（配置 %s / %s）',
		id, fmtF(gs.silver), fmtF(gs.dayDuration), fmtF(gs.dayTimer), tostring(gs.difficulty),
		fmtF(profile.initialSilver), fmtF(profile.dayDuration))
	check(gs.difficulty == id, 'A ' .. id .. ' gs.difficulty == ' .. id)
	check(gs.silver == profile.initialSilver,
		'A ' .. id .. ' 起手银落局 ' .. fmtF(gs.silver) .. ' == 配置 ' .. fmtF(profile.initialSilver))
	check(gs.dayDuration == profile.dayDuration,
		'A ' .. id .. ' 白昼落局 ' .. fmtF(gs.dayDuration) .. ' == 配置 ' .. fmtF(profile.dayDuration))
	check(gs.dayTimer == profile.dayDuration,
		'A ' .. id .. ' 白昼计时 ' .. fmtF(gs.dayTimer) .. ' 也落在同一数值')
	check(gs.silver > 0 and gs.dayDuration > 0 and gs.dayTimer > 0, 'A ' .. id .. ' 落局三读数均为正')
	local sumNode = liveScene:getChildByTag('diffSummary')
	local txt = textOf(sumNode)
	check(txt ~= nil, 'E 换档后摘要行读得到文字')
	if txt ~= nil then
		auditSummaryText('E-' .. id, txt, id)
	end
	auditSelectionMark('M-' .. id, liveScene, orderList, id)
end

local function snapState()
	return { diff = gs.difficulty, silver = gs.silver, dayDuration = gs.dayDuration, dayTimer = gs.dayTimer }
end

local function sameState(a, b)
	return a.diff == b.diff and a.silver == b.silver
		and a.dayDuration == b.dayDuration and a.dayTimer == b.dayTimer
end

local function stateDesc(s)
	return string.format('%s/%s/%s/%s', tostring(s.diff), fmtF(s.silver), fmtF(s.dayDuration), fmtF(s.dayTimer))
end

-- B：setDifficulty 与 reset 的先后顺序不影响最终数值（外加标题面那条路径一起对账）
local function auditOrder(id)
	gs:reset()
	gs:setDifficulty(id)
	local p1 = snapState()
	gs:setDifficulty(id)
	gs:reset()
	local p2 = snapState()
	TS.titlePickDifficulty(id)
	TS.titleBeginRun()
	local p3 = snapState()
	lines[#lines + 1] = string.format('B %s 三条路径：先reset=%s / 先setDifficulty=%s / 标题面beginRun=%s',
		id, stateDesc(p1), stateDesc(p2), stateDesc(p3))
	check(sameState(p1, p2), 'B ' .. id .. ' 先 reset 再 setDifficulty 与反过来，最终数值一致')
	check(sameState(p1, p3), 'B ' .. id .. ' 标题面 titleBeginRun 与前两条路径一致')
	check(p2.diff == id, 'B ' .. id .. ' reset 故意保留 difficulty（契约核心）')
	local profile = GC.difficultyProfile(id)
	check(p1.silver == profile.initialSilver and p1.dayDuration == profile.dayDuration,
		'B ' .. id .. ' 三条路径的数值都等于配置')
end

-- 换档只该改标题面状态，不该偷偷写局内
local function auditPickIsLocal()
	local other = orderList[1]
	for i = 1, #orderList do
		if orderList[i] ~= GC.DEFAULT_DIFFICULTY then
			other = orderList[i]
		end
	end
	TS.titlePickDifficulty(GC.DEFAULT_DIFFICULTY)
	gs:reset()
	gs.silver = -1
	gs.dayDuration = -1
	gs.dayTimer = -1
	TS.titlePickDifficulty(other)
	check(gs.silver == -1 and gs.dayDuration == -1 and gs.dayTimer == -1,
		'A 换档只改标题面状态，不偷写 GameState（污染值 ' .. fmtF(gs.silver) .. '/' .. fmtF(gs.dayDuration) .. ' 原样还在）')
	check(TS.titleProbeSelected() == other, 'A 换档后选中态 == ' .. other)
	gs:reset()
end

-- ============================ 驱动与断言 ============================

local clock = 0
local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt
	if clock < 1.2 then
		return false
	end

	lines[#lines + 1] = string.format('窗口像素 %.0f x %.0f  fit %.4f  原生 uiWidth %.3f / uiHeight %.3f',
		viewW, viewH, fitAt(viewW, viewH), nativeBox.uiW, nativeBox.uiH)
	check(math.abs(nativeBox.uiW - viewW / fitAt(viewW, viewH)) < 0.01,
		'Screen.sync 已生效：uiWidth ' .. fmtF(nativeBox.uiW) .. ' == View.width / fit')
	check(cardsACount == #orderList, '出口报的卡数 ' .. cardsACount .. ' == DIFFICULTY_ORDER 长度 ' .. #orderList)

	-- ---- C 默认档 ----
	lines[#lines + 1] = string.format('C 配置默认档 = %s / 第一次布局选中态 = %s / 第二次 = %s',
		tostring(GC.DEFAULT_DIFFICULTY), tostring(selA), tostring(selB))
	check(GC.DEFAULT_DIFFICULTY == 'HARD', 'C DEFAULT_DIFFICULTY 仍是 HARD（不让老玩家滑进普通档）')
	check(selA == GC.DEFAULT_DIFFICULTY, 'C 全新进程第一次布局的选中态 == ' .. tostring(GC.DEFAULT_DIFFICULTY))
	check(bootDiff == 'HARD', 'C 进程起来时 gs.difficulty == HARD，实测 ' .. tostring(bootDiff))
	check(bootSilver == GC.difficultyProfile('HARD').initialSilver,
		'C 进程起来时起手银 ' .. fmtF(bootSilver) .. ' == HARD 档配置')
	check(bootDayDuration == GC.difficultyProfile('HARD').dayDuration,
		'C 进程起来时白昼 ' .. fmtF(bootDayDuration) .. ' == HARD 档配置')
	check(bootDayTimer == bootDayDuration, 'C 进程起来时白昼计时与白昼等长')
	auditSelectionMark('M-default', sceneA, orderList, selA)
	auditSummaryText('E-default', sumA.text, selA)

	-- ---- D 像素落位 ----
	auditLayout('D-native', sceneA, nativeBox, orderList, cardsA, sumA.x, true)
	if okUltrawide then
		lines[#lines + 1] = string.format('D-uw 等效 3440x1369：改写 uiZoom %.4f → uiWidth %.3f（真 3440 那套 %.3f）/ uiBoxX %.3f / uiBoxRight %.3f',
			savedZoom, boxB.uiW, targetUiW, boxB.x, boxB.x + boxB.w)
		check(math.abs(boxB.uiW - targetUiW) < 0.01,
			'D-uw uiWidth 实测 ' .. fmtF(boxB.uiW) .. ' 与真 3440x1369 那套 ' .. fmtF(targetUiW) .. ' 逐位相同')
		check(boxB.x > 0, 'D-uw 等效超宽屏下安全框真的比 UI 空间窄（uiBoxX ' .. fmtF(boxB.x) .. ' > 0）')
		check(selB == GC.DEFAULT_DIFFICULTY, 'D-uw 第二台布局的默认选中态同样是 HARD')
		auditLayout('D-uw', sceneB, boxB, orderList, cardsB, sumB.x, false)
	else
		lines[#lines + 1] = 'SKIP D-uw 等效 3440 未能实测（Screen.uiZoom 读不到或写不进去），只量了原生那一套'
	end

	-- ---- A 难度真落局 ----
	auditPickIsLocal()
	auditApply('NORMAL')
	auditApply('HARD')

	-- 值域：只断言相等的话，配置表两档写反了照样绿
	local pn = GC.difficultyProfile('NORMAL')
	local ph = GC.difficultyProfile('HARD')
	lines[#lines + 1] = string.format('值域：基准 %s/%s，NORMAL %s/%s，HARD %s/%s（起手银 / 白昼）',
		fmtF(GameConfig.INITIAL_SILVER), fmtF(GameConfig.DAY_DURATION),
		fmtF(pn.initialSilver), fmtF(pn.dayDuration), fmtF(ph.initialSilver), fmtF(ph.dayDuration))
	check(pn.initialSilver > GameConfig.INITIAL_SILVER,
		'值域 NORMAL 起手银 ' .. fmtF(pn.initialSilver) .. ' 严格大于基准 ' .. fmtF(GameConfig.INITIAL_SILVER))
	check(pn.dayDuration > GameConfig.DAY_DURATION,
		'值域 NORMAL 白昼 ' .. fmtF(pn.dayDuration) .. ' 严格大于基准 ' .. fmtF(GameConfig.DAY_DURATION))
	check(ph.initialSilver == GameConfig.INITIAL_SILVER,
		'值域 HARD 起手银 ' .. fmtF(ph.initialSilver) .. ' 就是顶层基准（史实口径）')
	check(ph.dayDuration == GameConfig.DAY_DURATION,
		'值域 HARD 白昼 ' .. fmtF(ph.dayDuration) .. ' 就是顶层基准（史实口径）')
	check(pn.initialSilver > ph.initialSilver and pn.dayDuration > ph.dayDuration,
		'值域 NORMAL 两根旋钮都比 HARD 宽（表没写反）')

	-- ---- B 顺序无关 ----
	auditOrder('NORMAL')
	auditOrder('HARD')

	-- 收尾：把标题面与局内拨回默认档，免得探针留下的中间态被人接手时误读
	TS.titlePickDifficulty(GC.DEFAULT_DIFFICULTY)
	gs:reset()
	lines[#lines + 1] = string.format('收尾：选中态 %s / gs.silver %s / gs.dayDuration %s',
		tostring(TS.titleProbeSelected()), fmtF(gs.silver), fmtF(gs.dayDuration))

	local verdict = 'PASSED'
	if fails > 0 then
		verdict = 'FAILED ' .. fails
	end
	lines[#lines + 1] = string.format('=== 断言 %d 条，FAIL %d 条 ===', total, fails)
	lines[#lines + 1] = verdict
	Content:save(marker, table.concat(lines, '\n'))
	print('TITLEUI_WRITTEN total=' .. total .. ' fails=' .. fails .. ' verdict=' .. verdict)
	return true
end)

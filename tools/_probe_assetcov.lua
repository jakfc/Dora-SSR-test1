-- 美术覆盖率探针：把「磁盘上的图」→「ART 注册」→「代码接线」三层对账一次量清。
--
-- 为什么必须跑（三层各有各的盲区）：
--   1) `_probe_artgap.lua` 只遍历 ART **已登记**的条目 ⇒ 查不出「磁盘上有图但没登记」；
--      用户每次往 assets/ 扔一批新图，只有从磁盘反向对账才能看出哪些还没进 ART 表。
--   2) 登记了也不等于接线：`gate_cannon_*` / `fx_gun_smoke` 就是「ART 有、src/ 零引用」，
--      探针 missing=0 与「画面里没用到这张图」可以同时成立。
--   3) 1x/@2x 只有一半时不报错：`artSpriteFromPath` 优先 @2x、退回 1x，只是清晰度差异。
--
-- 动画帧的豁免：帧文件（`villager_builder_walk_02..06`）不由 ART 逐条登记，而是
-- `artAnimFrames(styleId, prefix)` 按 `<同目录><prefix>_NN.png` 探到断号为止
-- （`ANIM_MAX_FRAMES 12`）。所以判定规则是：
--   名字形如 `xxx_NN` 且 `xxx` 这个前缀在 src/ 里作为字面量出现过 ⇒ FAMILY（已覆盖）
--   否则 ⇒ UNREG（真新图，要么登记、要么给它写代码）。
--
-- 接线判定是**字面量边界匹配**：把 src/**/*.ts（排除 Assets.ts 自己）+ 根目录 *.ts
-- 拼成一个 blob，数每个 id 的出现次数，且前后字符不能是 [%w_] —— 否则
-- `lm_EAST_GATE` 会被 `lm_EAST_GATE_lv2` 的引用冒充。零命中进 UNWIRED 名单；
-- ⚠ 用模板拼 id 的（`lm_paddy_lv${n}` / `tower_cannon` + '_lv2'）也会落进名单，
-- 所以字面判定给的从来不是定罪名单 —— 定罪靠第 8 段的规则层：
--   RULE   = 规则可达 ⇒ 假阳性，从闲置名单摘出
--   DEAD   = 规则造不出，但代码注释写明「设计决定不用」⇒ 记账豁免，理由随名单出
--   UNUSED = 规则造不出、也无豁免 ⇒ 真闲置，可直接开「接线或删图」的工单

local ____Dora = require('Dora')
local Content = ____Dora.Content
local Path = ____Dora.Path
local Assets = require('src.config.Assets')
local ART = Assets.ART
local PERSON_TARGET = Assets.PERSON_TARGET
-- 第 8 段的规则层要读配置里的等级上限 / 塔位分型 / 职业分型，不能抄注释里的旧数字
local GC = require('src.config.GameConfig')

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'assetcov.txt')

-- 反斜杠统一正斜杠，并剥掉可能的 assets/ 前缀
local function norm(p)
	local s = (p:gsub('\\', '/'))
	s = s:gsub('^%./', '')
	s = s:gsub('^assets/', '')
	return s
end

-- 'ui/e01_top_bar@2x.png' → 'ui/e01_top_bar', true
local function stemOf(p)
	local base = p:match('([^/]+)$') or p
	local dir = #p > #base and p:sub(1, #p - #base - 1) or ''
	local name = base:gsub('%.[^%.]+$', '')
	local is2x = name:match('@2x$') ~= nil
	if is2x then name = name:gsub('@2x$', '') end
	return dir .. '/' .. name, is2x
end

-- ---------- 1. 代码侧的素材引用面（先建 blob，后面几步都要用它） ----------
-- fileText 另留一份「项目相对路径 → 该文件原文」的映射。blob 是全仓拼接，只够回答
-- 「这句话在代码里出现过吗」；第 9 段的文案承诺对账要回答的是「兑现它的代码在**不在
-- 它该在的那个文件里**」—— 只靠 blob 会在同形语句上假绿（例：外门叩门的兑现代码只能
-- 写在 Enemy.ts，若全仓找 `gs.outerGateHp = Math.max(0`，将来有人在别处写同形语句
-- 就会被误判成「已兑现」）。所以这一层原文必须留，代价是多占一份 src/ 的内存。
local blob = ''
local fileText = {}
local srcFiles = Content:glob(Path(projectRoot, 'src'), { '**/*.ts' })
if srcFiles ~= nil then
	for i = 1, #srcFiles do
		if norm(srcFiles[i]):find('config/Assets%.ts', 1, false) == nil then
			local t = Content:load(Path(projectRoot, 'src', srcFiles[i]))
			if type(t) == 'string' then
				blob = blob .. t .. '\n'
				fileText['src/' .. norm(srcFiles[i])] = t
			end
		end
	end
end
local rootFiles = Content:glob(projectRoot, { '*.ts' })
if rootFiles ~= nil then
	for i = 1, #rootFiles do
		local t = Content:load(Path(projectRoot, rootFiles[i]))
		if type(t) == 'string' then
			blob = blob .. t .. '\n'
			fileText[norm(rootFiles[i])] = t
		end
	end
end

--- 边界匹配的字面量出现次数（前后不能是字母/数字/下划线）
local function countLiteral(needle)
	local n, pos = 0, 1
	while true do
		local a, b = blob:find(needle, pos, true)
		if a == nil then break end
		local bc = a > 1 and blob:sub(a - 1, a - 1) or ''
		local ac = b < #blob and blob:sub(b + 1, b + 1) or ''
		if (bc == '' or bc:find('[%w_]') == nil) and (ac == '' or ac:find('[%w_]') == nil) then
			n = n + 1
		end
		pos = b + 1
		if pos > #blob then break end
	end
	return n
end

-- ---------- 2. 磁盘清单（按 1x/@2x 合并成 stem） ----------
local diskPng = Content:glob(Path(projectRoot, 'assets'), { '**/*.png' })
if diskPng == nil then diskPng = {} end

local stemList = {}
local stemSeen = {}
local stemHas1, stemHas2 = {}, {}
for i = 1, #diskPng do
	local key, is2x = stemOf(norm(diskPng[i]))
	if stemSeen[key] == nil then
		stemSeen[key] = true
		stemList[#stemList + 1] = key
		stemHas1[key] = false
		stemHas2[key] = false
	end
	if is2x then stemHas2[key] = true else stemHas1[key] = true end
end

-- ---------- 3. ART 注册清单 ----------
local regPath, regIds = {}, {}
for id, spec in pairs(ART) do
	if type(spec.path) == 'string' then
		local key = stemOf(norm(spec.path))
		regPath[key] = id
		regIds[#regIds + 1] = { id, key }
	end
end

-- ---------- 4. 磁盘 → 注册：UNREG / FAMILY / ONLY@2x ----------
-- 帧可达性的判据必须对齐 artAnimFrames 的实现：它只在**某个已登记 spec 的同目录**里
-- 按 `<prefix>_NN.png` 探到断号为止，所以「同目录存在任一登记条目」才是帧被扫到的前提。
-- ⚠ 第一版用「前缀在 src/ 里字面出现」判，结果 113 张动画帧全被误判成 UNREG、family=0 ——
-- 因为代码一律写成 `villager_${...}_walk` / `enemy_${this.type.toLowerCase()}` 的模板拼接。
local dirHasReg = {}
for k in pairs(regPath) do
	dirHasReg[k:match('^(.*)/') or ''] = true
end

local lines = {}
local nUnreg, nFamily, nOnly2x = 0, 0, 0
for i = 1, #stemList do
	local key = stemList[i]
	local dir = key:match('^(.*)/') or ''
	if regPath[key] ~= nil then
		-- 已逐条登记
	elseif key:match('_%d%d$') ~= nil and dirHasReg[dir] then
		nFamily = nFamily + 1
	else
		nUnreg = nUnreg + 1
		lines[#lines + 1] = 'UNREG    ' .. key .. '.png'
	end
	if not stemHas1[key] and stemHas2[key] then
		nOnly2x = nOnly2x + 1
		lines[#lines + 1] = 'ONLY@2x  ' .. key .. '.png（缺 1x，@2x 优先命中，不致命）'
	end
end

-- ---------- 5. 注册 → 磁盘：MISSING / NO@2x ----------
local nMissing, nNo2x = 0, 0
for i = 1, #regIds do
	local id, key = regIds[i][1], regIds[i][2]
	if not stemHas1[key] and not stemHas2[key] then
		nMissing = nMissing + 1
		lines[#lines + 1] = string.format('MISSING  %-24s -> %s.png（ART 指了却不在这）', id, key)
	elseif not stemHas2[key] then
		nNo2x = nNo2x + 1
		lines[#lines + 1] = string.format('NO@2x    %-24s -> %s.png', id, key)
	end
end

-- ---------- 6. PERSON_TARGET 孤儿（有人高目标却没美术登记） ----------
local nOrphan = 0
for id in pairs(PERSON_TARGET) do
	if ART[id] == nil then
		nOrphan = nOrphan + 1
		lines[#lines + 1] = 'PT-ORPHAN ' .. id
	end
end

-- ---------- 7. 接线面：ART id 在 src/（除 Assets.ts）里的零引用名单 ----------
--- 零字面命中时，再判一次是不是「模板/拼接」造出来的 id，减少假阳性。
--- 返回命中的拼接头（供人工复核），否则 nil。
--- ⚠ 第一版这里写的是 `blob:find(head .. '$', 1, true)`：plain 模式下 `$` 是**字面字符**
--- 而不是行尾锚，于是前缀分支一次都没命中过，TPL-REF 全靠尾 token（`'_lv2`）侥幸捞人。
--- 改成搜模板插开头 `head .. '${'` 之后这条分支才真正生效。
local function concatHeadOf(id)
	local seg = id
	while true do
		local head = seg:match('^(.-)_[^_]+$')
		if head == nil or head == '' then break end
		if blob:find(head .. '${', 1, true) ~= nil then return head .. '${}' end
		seg = head
	end
	local tok = id:match('_([^_]+)$')
	if tok ~= nil and blob:find("'_" .. tok, 1, true) ~= nil then
		return "'_' .. " .. tok
	end
	return nil
end

-- ---------- 8. 规则化可达性：把「拼出来的 id」从字符串猜测升级成取值推导 ----------
-- 字面 / 拼接判定只能证明「代码里出现过这段文本」，证明不了「玩家真能走到这个等级或状态」。
-- 真正的判据在四个拼 id 的现场，这一层直接拿 GameConfig 把它们的取值范围重算一遍：
--   GameScene.landmarkArtId()       地标 → 等级 / 半毁 / 断掉 / 兜底 lm_<id>
--   DefenseTower.refreshVisual()    敌台 → 分型 base / _lv2 / _onwall
--   Villager|Enemy.refreshVisual()  角色 → villager_<ROLE> / enemy_<TYPE>
-- ⚠ 规则必须与现场同步：每条规则挂一组锚点文本，锚点从 blob 里消失就说明有人改了拼 id
-- 的代码而规则没跟上 —— 那时打 RULE-STALE，并且**不把该规则产出的 id 计入可达**，
-- 宁可退回可疑名单，也不要拿过期规则造假绿。
local CFG = GC.GameConfig

--- 设计豁免：理由取自 GameScene.landmarkArtId 里的注释原文，不是猜的
local DEAD_BY_DESIGN = {
	lm_EAST_GATE_open = '开闭不换图：门楼本体一动就割裂（换 open 图会跳回 lv1 体积，实测高 -60.7 / 宽 +24），开启态一律由铁闸升降表达',
	lm_EAST_OUTER_GATE_open = '同上：外门也有自己的铁闸，两道门说同一种话',
	-- 第十二轮用户令「箭塔都删了吧，把射箭的都放到城墙上面那个栈道上」：
	-- TOWER_SLOTS 里三座 ARROW 敌台（WEST_TOWER/WALL_TOWER/EAST_TOWER）已整条撤掉，
	-- TOWER_STATS.ARROW 也删了，所以「敌台分型/上墙/二级」那条规则再也拼不出这三张图。
	-- 登记（ART + PERSON_TARGET）刻意留着：图还在盘上，只是没有代码再取——
	-- 落 DEAD（设计豁免）而不是 UNUSED，否则素材账目凭空多三条脏账。
	tower_arrow = '第十二轮用户令删箭塔，射箭职能搬到城墙栈道（GameConfig.WALL_WALK），图仍在盘上待删',
	tower_arrow_onwall = '同上：骑墙箭楼段随 WALL_TOWER 一起退役，图仍在盘上待删',
	tower_arrow_lv2 = '同上：二级箭楼图无人取用，图仍在盘上待删',
}

local rules = {}
local function addRule(name, anchors, gen)
	rules[#rules + 1] = { name = name, anchors = anchors, gen = gen }
end

local TOWER_BASE = { ARROW = 'tower_arrow', CANNON = 'tower_cannon' }
-- landmarkArtId 里被特判掉的地标：它们不走 `lm_<id>` 兜底，各自的 id 由专属规则产
local HANDLED_LANDMARK = {
	ANCESTRAL_HALL = true, INNER_GATE = true, EAST_GATE = true, EAST_OUTER_GATE = true,
	WEST_PIER = true, EAST_PIER = true, WEST_COAST = true, EAST_COAST = true,
}

addRule('宗祠等级', { 'lm_ANCESTRAL_HALL_lv${' }, function(mark)
	mark('lm_ANCESTRAL_HALL')
	for lv = 2, CFG.ANCESTRAL_HALL_MAX_LEVEL do mark('lm_ANCESTRAL_HALL_lv' .. lv) end
end)

addRule('内城水门', { 'lm_INNER_GATE_lv${', 'lm_INNER_GATE_broken' }, function(mark)
	mark('lm_INNER_GATE')
	for lv = 2, CFG.INNER_GATE_MAX_LEVEL do mark('lm_INNER_GATE_lv' .. lv) end
	mark('lm_INNER_GATE_broken')
end)

addRule('东门瓮城', { 'lm_EAST_GATE_lv${', 'lm_EAST_GATE_broken' }, function(mark)
	mark('lm_EAST_GATE')
	for lv = 2, CFG.EAST_GATE_MAX_LEVEL do mark('lm_EAST_GATE_lv' .. lv) end
	mark('lm_EAST_GATE_broken')
end)

addRule('外门瓮城', { 'lm_EAST_OUTER_GATE_lv${', 'lm_EAST_OUTER_GATE_broken' }, function(mark)
	mark('lm_EAST_OUTER_GATE')
	for lv = 2, CFG.EAST_OUTER_GATE_MAX_LEVEL do mark('lm_EAST_OUTER_GATE_lv' .. lv) end
	mark('lm_EAST_OUTER_GATE_broken')
end)

-- 码头三态都可达的前提是「玩家真能拆它」：GameScene 的对岸出拳/麒麟步走 damagePier，
-- 半毁判据 hp*2 <= maxHp，断掉判据 pierAlive == false —— 两条都在图里，不是摆设。
addRule('码头三态', { 'lm_pier_${side}_broken', 'lm_pier_${side}_damaged' }, function(mark)
	for _, side in ipairs({ 'W', 'E' }) do
		mark('lm_pier_' .. side)
		mark('lm_pier_' .. side .. '_damaged')
		mark('lm_pier_' .. side .. '_broken')
	end
end)

-- 田的起始等级就是 0（荒地），所以 lv0 是开局第一眼，不是备用图
addRule('垦田等级', { 'lm_paddy_lv${', 'lm_saltflat_lv${' }, function(mark)
	for lv = 0, CFG.RECLAIM.MAX_LEVEL do
		mark('lm_paddy_lv' .. lv)
		mark('lm_saltflat_lv' .. lv)
	end
end)

addRule('民居等级', { 'lm_house_lv${h.level}' }, function(mark)
	for lv = 1, CFG.HOUSE_MAX_LEVEL do mark('lm_house_lv' .. lv) end
end)

addRule('地标兜底 lm_<id>', { 'return `lm_${id}`' }, function(mark)
	for key, lmCfg in pairs(CFG.MAP_LANDMARKS) do
		if HANDLED_LANDMARK[key] == nil and lmCfg.reclaimable == nil then mark('lm_' .. key) end
	end
end)

addRule('海岸', { "return 'lm_coast'" }, function(mark)
	mark('lm_coast')
end)

-- 只遍历 TOWER_SLOTS：门顶炮（GATE_CANNON_SLOTS）走 mount/body 双挂点，不吃这套敌台美术
-- ARROW 这一档自第十二轮删箭塔后已没有任何槽位，保留映射只为读得出历史：
-- 那三张 tower_arrow* 现在走 DEAD_BY_DESIGN 豁免，不再进「可达」名单。
addRule('敌台分型/上墙/二级', { '${baseArt}_lv2', '${baseArt}_onwall' }, function(mark)
	for _, slot in ipairs(CFG.TOWER_SLOTS) do
		local base = TOWER_BASE[slot.defaultType]
		if base ~= nil then
			mark(base)
			if CFG.TOWER_MAX_LEVEL >= 2 then mark(base .. '_lv2') end
			-- _onwall 只对 DefenseTower 里 isOnWall 认的两座地面塔成立
			if slot.id == 'INNER_TOWER' or slot.id == 'WALL_TOWER' then mark(base .. '_onwall') end
		end
	end
end)

addRule('族丁职业', { 'villager_${this.role}' }, function(mark)
	for role in pairs(CFG.ROLES) do mark('villager_' .. role) end
end)

addRule('倭寇分型', { 'enemy_${this.type}' }, function(mark)
	for etype in pairs(CFG.ENEMIES) do mark('enemy_' .. etype) end
end)

local reachable, staleLines, ruleLines = {}, {}, {}
for i = 1, #rules do
	local r = rules[i]
	local missingAnchor
	for j = 1, #r.anchors do
		if blob:find(r.anchors[j], 1, true) == nil then
			missingAnchor = missingAnchor and (missingAnchor .. ' / ' .. r.anchors[j]) or r.anchors[j]
		end
	end
	if missingAnchor ~= nil then
		staleLines[#staleLines + 1] = string.format(
			'RULE-STALE   %-20s 锚点在 src/ 里消失了：%s（拼 id 的现场改了，规则要跟，本条不计可达）',
			r.name, missingAnchor)
	else
		r.gen(function(id)
			if reachable[id] == nil then reachable[id] = r.name end
		end)
	end
end

-- ---------- 9. 分档定罪 ----------
local nWired, nRule, nDead, nTpl, nUnused, nRuleMissing = 0, 0, 0, 0, 0, 0
local tplLines, deadLines, unusedLines, missingLines = {}, {}, {}, {}
for i = 1, #regIds do
	local id, key = regIds[i][1], regIds[i][2]
	if countLiteral(id) > 0 then
		nWired = nWired + 1
	elseif reachable[id] ~= nil then
		nRule = nRule + 1
		ruleLines[#ruleLines + 1] = string.format('RULE     %-24s -> %s.png（可达：%s）', id, key, reachable[id])
	elseif DEAD_BY_DESIGN[id] ~= nil then
		nDead = nDead + 1
		deadLines[#deadLines + 1] = string.format('DEAD     %-24s -> %s.png（设计豁免：%s）', id, key, DEAD_BY_DESIGN[id])
	else
		local head = concatHeadOf(id)
		if head ~= nil then
			nTpl = nTpl + 1
			tplLines[#tplLines + 1] = string.format('TPL-REF  %-24s -> %s.png（拼出来：%s）', id, key, head)
		else
			nUnused = nUnused + 1
			unusedLines[#unusedLines + 1] = string.format('UNUSED   %-24s -> %s.png', id, key)
		end
	end
end

-- 反向账：规则一定会拼出来、ART 却没登记 ⇒ 玩家看到的是程序化色块。这是缺图工单，不是闲置。
for id, ruleName in pairs(reachable) do
	if ART[id] == nil then
		nRuleMissing = nRuleMissing + 1
		missingLines[#missingLines + 1] = string.format(
			'RULE-MISSING %-24s ← 规则「%s」会拼出来，ART 没登记（画面退色块）', id, ruleName)
	end
end

-- regIds 来自 pairs()，顺序不稳定；逐桶排序，免得下一轮的 diff 全是噪声
local function sorted(list)
	table.sort(list)
	return list
end

-- ---------- 8b. 状态生产者看门狗：拼得出 id ≠ 玩家真能走到那个状态 ----------
-- 规则层解决的是「代码会不会拼出这个名字」，解决不了「那个状态能不能到」。
-- 破损/半毁这类素材的触发条件都是某条扣血语句，这里直接拿那条语句当锚点反查：
-- 锚点在 src/ 里不存在 ⇒ 分支永远走不到，素材是**死账** —— 哪怕它有字面引用、
-- 正稳稳坐在 WIRED 桶里，字面扫描也看不见这一层。⚠ 实例：`lm_EAST_OUTER_GATE_broken`
-- 在 GameScene:438 写得明明白白，可 Enemy.ts 的攻击链只有内门(543/547) → 水门(555/560)
-- → 宗祠，外门血量在 src/ 里一共 9 处出现、零处扣减。
local STATE_PRODUCER = {
	{ id = 'lm_EAST_GATE_broken', anchor = 'gs.eastGateHp = Math.max(0', what = '敌人叩东门瓮城' },
	{ id = 'lm_INNER_GATE_broken', anchor = 'gs.innerGateHp = Math.max(0', what = '敌人凿内城水门' },
	{ id = 'lm_EAST_OUTER_GATE_broken', anchor = 'gs.outerGateHp = Math.max(0', what = '敌人叩外门' },
	{ id = 'lm_pier_W_damaged', anchor = 'gs.setPierHp(side, after)', what = '西码头被打到半毁（hp*2<=maxHp）' },
	{ id = 'lm_pier_W_broken', anchor = 'gs.setPierHp(side, after)', what = '西码头被拆断' },
	{ id = 'lm_pier_E_damaged', anchor = 'gs.setPierHp(side, after)', what = '东码头被打到半毁（hp*2<=maxHp）' },
	{ id = 'lm_pier_E_broken', anchor = 'gs.setPierHp(side, after)', what = '东码头被拆断' },
}
local watchLines = {}
-- ⚠ 这里必须是 ipairs 数组而不是 pairs(记录)：Dora 的 Lua 静态检查对
-- `for k, v in pairs(<字面量 record>)` 直接报错（「cast it to {string:any}」），
-- 运行时能过但编译门禁不绿，等于把探针变成欠账。
for _, spec in ipairs(STATE_PRODUCER) do
	if ART[spec.id] ~= nil and blob:find(spec.anchor, 1, true) == nil then
		watchLines[#watchLines + 1] = string.format(
			'WATCH      %-24s 状态「%s」在 src/ 里没有生产者（锚点 %s）⇒ 分支走不到，素材死账',
			spec.id, spec.what, spec.anchor)
	end
end
sorted(watchLines)

-- ---------- 9. 文案承诺对账：话说给玩家听了、代码没兑现 ----------
-- 第 8b 段管「素材等的那个状态到不到得了」，这一段管「玩家读到的那句 toast /
-- interactHint 有没有对应的机制」。两者盲区不同：一句文案可以写得比代码远，
-- 而字面量扫描只会报告「这句话确实被引用了」—— 引用得越稳，谎撒得越久。
-- 判据三条：
--   1) 兑现锚点**限定在该写它的那个文件**里找（见第 1 段 fileText 的理由）；
--   2) 每条规则自带「承诺原文」当自己的锚点：文案被撤 ⇒ 规则自动退役，不打过期报告；
--   3) 承诺文件被改名 / 挪走 ⇒ 打 PROMISE-FILE，绝不静默放过（静默放过就是假绿）。
-- ⚠ 实例（第九轮实测）：外门是一道真闸门（有铁闸、有关闭态、能花 9/18 两加固），
-- 但 Enemy.ts 的攻击链只有东门(543/547) → 水门(555/560) → 宗祠，贼兵直接从 5320
-- 走过去；于是 GameScene:2380「贼兵得先砸开大门才能进口袋」、GameScene:2370「外门已毁，
-- 需由筑城工匠修复」、GameConfig:421 与 GameState:106 的「口袋射杀区」注释，四句话
-- 全在承诺一个不存在的机制。而 GameState.getFrontDefenseX 已经按「外门能挡敌」把前线
-- 推到 5250，弓手据此列阵 —— 逻辑层与 AI 层对同一事实的认知是相反的。
local PROMISE_RULES = {
	{ promise = '外门已毁', file = 'src/entities/Villager.ts',
		anchor = 'gs.outerGateHp = Math.min(', what = '工匠修得好外门' },
	{ promise = '贼兵得先砸开大门才能进口袋', file = 'src/entities/Enemy.ts',
		anchor = 'gs.outerGateHp = Math.max(0', what = '外门关着能逼贼兵砸门' },
	{ promise = '这段口袋就是弓手与门顶炮台的射杀区', file = 'src/entities/Enemy.ts',
		anchor = 'gs.outerGateHp = Math.max(0', what = '贼兵破门先陷进口袋' },
	{ promise = '外门破后贼兵掉进口袋', file = 'src/entities/Enemy.ts',
		anchor = 'gs.outerGateHp = Math.max(0', what = '同上（GameState 注释）' },
	-- ↓↓ 两条反面对照：它们的承诺**已经兑现**，用来证明这套规则不会一上线就满屏报警
	{ promise = '东门已毁', file = 'src/entities/Villager.ts',
		anchor = 'gs.eastGateHp = Math.min(', what = '工匠修得好东门' },
	{ promise = '贼兵也会直接冲到内门跟前', file = 'src/entities/Enemy.ts',
		anchor = 'gs.eastGateHp = Math.max(0', what = '外门开着贼兵直扑内门' },
}
local promiseLines, brokenGroups, brokenOrder = {}, {}, {}
local nPromiseOk, nPromiseRetired, nPromiseFile = 0, 0, 0
for _, spec in ipairs(PROMISE_RULES) do
	if blob:find(spec.promise, 1, true) == nil then
		nPromiseRetired = nPromiseRetired + 1 -- 文案撤了，账自动销
	else
		local ft = fileText[spec.file]
		if ft == nil then
			nPromiseFile = nPromiseFile + 1
			promiseLines[#promiseLines + 1] = string.format(
				'PROMISE-FILE  %-22s 兑现地 %s 不在 src/ 里（文件改名？先修规则再看账目）',
				spec.what, spec.file)
		elseif ft:find(spec.anchor, 1, true) ~= nil then
			nPromiseOk = nPromiseOk + 1
		else
			local gk = spec.file .. '|' .. spec.anchor
			if brokenGroups[gk] == nil then
				brokenGroups[gk] = { file = spec.file, anchor = spec.anchor, whats = {}, sites = {} }
				brokenOrder[#brokenOrder + 1] = gk
			end
			local g = brokenGroups[gk]
			g.whats[#g.whats + 1] = spec.what
			g.sites[#g.sites + 1] = '"' .. spec.promise .. '"'
		end
	end
end
for i = 1, #brokenOrder do
	local g = brokenGroups[brokenOrder[i]]
	promiseLines[#promiseLines + 1] = string.format(
		'PROMISE       %-22s 话已说给玩家（%s），%s 里没有兑现代码（缺锚点 %s）',
		table.concat(g.whats, '、'), table.concat(g.sites, ' / '), g.file, g.anchor)
end
local nPromise = #brokenOrder + nPromiseFile

local headLine = string.format(
	'ASSETCOV diskStems=%d art=%d | unreg=%d family=%d only2x=%d | missing=%d no2x=%d | ptOrphan=%d | wired=%d rule=%d dead=%d tpl=%d unused=%d | ruleMissing=%d stale=%d watchBlocked=%d | promise=%d promiseOk=%d promiseRetired=%d | blob=%dKB',
	#stemList, #regIds, nUnreg, nFamily, nOnly2x, nMissing, nNo2x, nOrphan,
	nWired, nRule, nDead, nTpl, nUnused, nRuleMissing, #staleLines, #watchLines,
	nPromise, nPromiseOk, nPromiseRetired, math.floor(#blob / 1024))
local out = {
	headLine,
	'---- UNREG=磁盘有但代码扫不到（待登记） ----',
	'---- RULE-STALE=拼 id 的现场改了、规则没跟上（先修规则再看账目） ----',
	'---- RULE-MISSING=规则一定拼得出、ART 却没登记（缺图工单） ----',
	'---- DEAD=登记了但设计决定不用（记账豁免，理由随行） ----',
	'---- UNUSED=登记了、规则造不出、也无豁免（真闲置，可开删图或接线工单） ----',
	'---- TPL-REF=只以拼接形式出现且规则未覆盖（须人工看拼接点是否真跑到它） ----',
	'---- RULE=零字面命中但规则可达（假阳性，已从闲置名单摘出） ----',
	'---- WATCH=id 拼得出、状态却没有生产者（死账：要么补逻辑，要么撤素材） ----',
	'---- PROMISE=文案承诺了机制、该兑现的文件里却没有代码（撤文案 或 补机制，二选一） ----',
}
for i = 1, #lines do out[#out + 1] = lines[i] end
for i = 1, #staleLines do out[#out + 1] = staleLines[i] end
for i = 1, #sorted(missingLines) do out[#out + 1] = missingLines[i] end
for i = 1, #sorted(deadLines) do out[#out + 1] = deadLines[i] end
for i = 1, #sorted(unusedLines) do out[#out + 1] = unusedLines[i] end
for i = 1, #sorted(tplLines) do out[#out + 1] = tplLines[i] end
for i = 1, #sorted(ruleLines) do out[#out + 1] = ruleLines[i] end
for i = 1, #watchLines do out[#out + 1] = watchLines[i] end
for i = 1, #promiseLines do out[#out + 1] = promiseLines[i] end

Content:save(marker, table.concat(out, '\n'))
print(table.concat(out, '\n'))

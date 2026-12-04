-- 肉鸽强化真的作用到主角数值上 —— Player 契约访问器的回归探针（第十三轮落地，可持续复用）。
--
-- 这一轮要钉死的是「卡选了到底有没有用」。肉鸽最容易烂在两个地方，且都骗得过静态检查：
--   ① 访问器写了，但出手逻辑还在读 GameConfig.PLAYER.* 原值 —— 于是「力贯千斤」选了
--      三层的伤害与零层一模一样，UI 上还美滋滋地写着「重拳伤害 +25%」；
--   ② 访问器读了，但方向写反（冷却本该 ×0.85 变快，写成 ÷0.85 变慢）—— 于是只断言
--      「不等于原值」照样是绿的。所以 C 段把**值域方向**本身写成断言。
--
-- 七段各管一类证据：
--   A. 零层数逐位等价（回归底线）：rogueMul 无卡 = 1、rogueAdd 无卡 = 0，所以十个访问器
--      必须**逐位**等于 GameConfig.PLAYER.* 原值 —— 用 == 而不是容差，容差会把「基础值
--      被人偷偷改了」也一并放过。
--   B. 逐旋钮生效：直接往 public 表 gs.rogueStacks 写层数（不走 chooseRogue，免得把
--      抽卡运气掺进数值账），期望值一律按契约**现算**（乘算连乘、加算累加，每层值取自
--      GC.rogueCardById(id).value），不在探针里写死 1.25 / 40 这类字面量。
--   C. 值域方向：换气归元必须让冷却**变短**，其余七根必须**变大**。方向错了就是负收益卡。
--   D. 血量补偿：maxHp 从 readonly 字段改成 getter 后，「气血上限 +40」必须真的变成
--      能用的血（hp 同步涨），且夹在 [0, maxHp]、倒地中不补、复活按新上限重装。
--   E. 搏命复合：伤害 = 基础 × rogueMul × attackScale，冷却 = 基础 × rogueMul ÷ attackScale，
--      拿数字对账而不是拿布尔糊弄（47/47 全绿却被一句「怎么是白框啊」打回的教训）。
--   F. 出手真的更远/更痛：造一名贼兵放在「基础够不着、强化后够得着」的位置，先验打不到、
--      再验打得到 —— 这是唯一能证明访问器被**出手逻辑**吃进去的证据（A~E 都只证明读数对）。
--   G. 源码侧纪律：grep Player.ts 断言 ① 十个访问器名字逐字在位（改名会造成 HUD/场景侧
--      编译断裂）② 九根旋钮的基础值只被读一次（多一处就是绕过契约的旁路）③ 旧 readonly
--      字段已删干净 ④ 本文件 0 处 addXp / healOnKill / silverOnKill（击杀结算归 GameScene，
--      Player 里再实现一遍就是双重计数）。
--
-- 手法沿用本仓库已验证的约定：
--   1) 全部在**文件作用域**建台与断言（创建 + addTo 都在顶层，绝不在 schedule 回调里挂新节点，
--      那是 Node.cpp "child already added" 的血案）；
--   2) 隔离实例跑，免镜头平移的坐标换算（本仓库连踩三次的坑）；
--   3) 类构造走 lualib.__TS__New，写 PL.Player(...) 会报 attempt to call a table value；
--   4) ⚠ 帧精灵是 tickAnim 里 artAnimInto 建的，不是构造函数建的：验任何与精灵/动画相关的
--      行为前必须先驱一帧，否则拿到 0 张 —— 那是探针没搭台，不是产品缺陷；
--   5) public get 在生成的 Lua 里是属性（p.attackDamage），方法才用冒号（p:triggerQilinStep）；
--   6) 每阶段落一次盘：探针中途报错时至少能看到它死在哪一步；终行 PASSED / FAILED n。
--
-- ⚠ 不归本探针的：healOnKill / silverOnKill 两张卡的兑现在 GameScene 的死亡单点（另一个子代理
--   的活）。这里只验 gs.rogueAdd 对它们返回正确数值，并反向断言 Player 侧一行都没碰它们。

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path
local GC = require('src.config.GameConfig')
local GS = require('src.config.GameState')
local EN = require('src.entities.Enemy')
local PL = require('src.entities.Player')
local lualib = require('lualib_bundle')

local GameConfig = GC.GameConfig
local gs = GS.GameState.instance
local P = GameConfig.PLAYER

local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'roguestats.txt')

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

local function flush(tag)
	lines[#lines + 1] = '-- flush at ' .. tag .. ' (fails so far ' .. fails .. ')'
	if not Content:save(marker, table.concat(lines, '\n') .. '\n') then
		print('MARKER SAVE FAILED at ' .. tag)
	end
end

-- 本项目跑在 LuaJIT/5.1 上：math.round 不可靠，自己写一个
local function rnd(x)
	return math.floor(x + 0.5)
end

-- 本仓库的 Lua 静态检查按「声明形参个数」实参，默认值兜不住，所以容差单独成函数
local function nearTol(a, b, tol)
	return math.abs(a - b) <= tol
end

--------------------------------------------------------------------------
-- 建台：世界层 + 工厂（全部文件作用域）
--------------------------------------------------------------------------
local world = Node()
world:addTo(Director.entry)

local function mkPlayer()
	local p = lualib.__TS__New(PL.Player)
	world:addChild(p.node)
	-- 帧精灵是 tickAnim 建的：先驱一帧，挂点下才有精灵（不驱就是 0 张，那是没搭台）
	p:tickAnim(0.016)
	return p
end

local function mkEnemy(x)
	local e = lualib.__TS__New(EN.Enemy, 'SCOUT', x, 'E')
	world:addChild(e.node)
	e:tickAnim(0.016)
	return e
end

-- 层数只写 public 表 rogueStacks（chooseRogue 要候选与欠账，会把抽卡运气掺进数值账）
local function clearStacks()
	gs.rogueStacks = {}
end

local function setStack(id, n)
	gs.rogueStacks[id] = n
end

-- 每层值一律从卡表现取，探针里不写 1.25 / 40 这类字面量（配置改了探针跟着走，才会抓到方向错）
local function cardStep(id)
	return GC.rogueCardById(id).value
end

local function cardMax(id)
	return GC.rogueCardById(id).maxStacks
end

--- 乘算旋钮的期望值：base × value^n（连乘，与 GameState.rogueMul 同口径）
local function expectMul(base, id, n)
	local v = base
	for _ = 1, n do
		v = v * cardStep(id)
	end
	return v
end

--- 加算旋钮的期望值：base + value*n（累加，与 GameState.rogueAdd 同口径）
local function expectAdd(base, id, n)
	return base + cardStep(id) * n
end

local function stacksText()
	local parts = {}
	for i = 1, #GameConfig.ROGUE_CARDS do
		local c = GameConfig.ROGUE_CARDS[i]
		parts[#parts + 1] = c.id .. '=' .. tostring(gs:rogueStack(c.id))
	end
	return table.concat(parts, ' ')
end

--------------------------------------------------------------------------
-- A. 零层数逐位等价（回归底线）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== A. 零层数逐位等价 ==='
gs:reset()
clearStacks()
check(gs:rogueStack('FIST_HEAVY') == 0, 'reset 后 rogueStack(FIST_HEAVY) = 0（层数不跨局保留）')
check(gs:rogueMul('fistDamage') == 1 and gs:rogueAdd('maxHp') == 0, string.format(
	'零层数底座：rogueMul = %g、rogueAdd = %g（乘单位 1、加单位 0）',
	gs:rogueMul('fistDamage'), gs:rogueAdd('maxHp')))

local p0 = mkPlayer()
check(p0.attackDamage == P.attackDamage, string.format(
	'A1 attackDamage 零层数 = %g（GameConfig.PLAYER.attackDamage = %g，逐位相等）',
	p0.attackDamage, P.attackDamage))
check(p0.lightDamage == P.lightDamage, string.format(
	'A2 lightDamage 零层数 = %g（原值 %g）', p0.lightDamage, P.lightDamage))
check(p0.attackRange == P.attackRange, string.format(
	'A3 attackRange 零层数 = %g（原值 %g）', p0.attackRange, P.attackRange))
check(p0.moveSpeed == P.moveSpeed, string.format(
	'A4 moveSpeed 零层数 = %g（原值 %g）', p0.moveSpeed, P.moveSpeed))
check(p0.knockbackDistance == P.knockbackDistance, string.format(
	'A5 knockbackDistance 零层数 = %g（原值 %g）', p0.knockbackDistance, P.knockbackDistance))
check(p0.auraRadius == P.auraRadius, string.format(
	'A6 auraRadius 零层数 = %g（原值 %g）', p0.auraRadius, P.auraRadius))
check(p0.attackCooldown == P.attackCooldown, string.format(
	'A7 attackCooldown 零层数 = %g（原值 %g）', p0.attackCooldown, P.attackCooldown))
check(p0.lightCooldown == P.lightCooldown, string.format(
	'A8 lightCooldown 零层数 = %g（原值 %g）', p0.lightCooldown, P.lightCooldown))
check(p0.rallyCooldown == P.rallyCooldown, string.format(
	'A9 rallyCooldown 零层数 = %g（原值 %g）', p0.rallyCooldown, P.rallyCooldown))
check(p0.maxHp == P.maxHp, string.format(
	'A10 maxHp 零层数 = %g（原 readonly 字段值 %g，改成 getter 后仍逐位相等）',
	p0.maxHp, P.maxHp))
check(p0.hp == P.maxHp and p0.hpRatio == 1 and p0.desperate == false and p0.attackScale == 1,
	string.format('A11 满血起步：hp = %d、hpRatio = %g、desperate = %s、attackScale = %g',
		p0.hp, p0.hpRatio, tostring(p0.desperate), p0.attackScale))
check(p0.lastMaxHp == p0.maxHp, string.format(
	'A12 lastMaxHp 构造末尾对齐到当前上限 %g（第一次 onRogueChanged 不会白补）', p0.lastMaxHp))
flush('stageA-zero')

--------------------------------------------------------------------------
-- B. 逐旋钮生效（满层数）+ 十卡同时满层不串味
--------------------------------------------------------------------------
lines[#lines + 1] = '=== B. 逐旋钮生效 ==='
local pb = mkPlayer()

local function knobCase(name, id, n, getter, base, isMul)
	clearStacks()
	setStack(id, n)
	local want = isMul and expectMul(base, id, n) or expectAdd(base, id, n)
	local got = getter(pb)
	check(nearTol(got, want, 0.0001), string.format(
		'%s：%s %d 层 => 实测 %g，契约期望 %g（基础 %g %s 每层 %g × %d 层）',
		name, id, n, got, want, base, isMul and '×' or '+', cardStep(id), n))
	return got
end

knobCase('B1 重拳', 'FIST_HEAVY', cardMax('FIST_HEAVY'), function(p) return p.attackDamage end,
	P.attackDamage, true)
knobCase('B2 轻拳', 'FIST_QUICK', cardMax('FIST_QUICK'), function(p) return p.lightDamage end,
	P.lightDamage, true)
knobCase('B3 出手距离', 'FIST_REACH', cardMax('FIST_REACH'), function(p) return p.attackRange end,
	P.attackRange, false)
knobCase('B4 气血上限', 'BODY_IRON', cardMax('BODY_IRON'), function(p) return p.maxHp end,
	P.maxHp, false)
knobCase('B5 移速', 'STEP_QILIN', cardMax('STEP_QILIN'), function(p) return p.moveSpeed end,
	P.moveSpeed, true)
knobCase('B6 重拳冷却', 'BREATH_SHORT', cardMax('BREATH_SHORT'), function(p) return p.attackCooldown end,
	P.attackCooldown, true)
knobCase('B7 轻拳冷却', 'BREATH_SHORT', cardMax('BREATH_SHORT'), function(p) return p.lightCooldown end,
	P.lightCooldown, true)
knobCase('B8 号令冷却', 'BREATH_SHORT', cardMax('BREATH_SHORT'), function(p) return p.rallyCooldown end,
	P.rallyCooldown, true)
knobCase('B9 击退', 'ARM_SHOCK', cardMax('ARM_SHOCK'), function(p) return p.knockbackDistance end,
	P.knockbackDistance, false)
knobCase('B10 光环半径', 'DRUM_WIDE', cardMax('DRUM_WIDE'), function(p) return p.auraRadius end,
	P.auraRadius, false)

-- 十张卡同时满层：一根旋钮都不许被别人的卡串味（尤其 cooldown 三处共用一张卡）
local allCards = {
	{ 'FIST_HEAVY', 'fistDamage', P.attackDamage, true },
	{ 'FIST_QUICK', 'lightDamage', P.lightDamage, true },
	{ 'FIST_REACH', 'attackRange', P.attackRange, false },
	{ 'BODY_IRON', 'maxHp', P.maxHp, false },
	{ 'STEP_QILIN', 'moveSpeed', P.moveSpeed, true },
	{ 'BREATH_SHORT', 'cooldown', P.attackCooldown, true },
	{ 'ARM_SHOCK', 'knockback', P.knockbackDistance, false },
	{ 'DRUM_WIDE', 'auraRadius', P.auraRadius, false },
	{ 'BLOOD_HEAL', 'healOnKill', 0, false },
	{ 'SPOILS_SILVER', 'silverOnKill', 0, false },
}
clearStacks()
for i = 1, #allCards do
	local row = allCards[i]
	setStack(row[1], cardMax(row[1]))
end
lines[#lines + 1] = '满层现场：' .. stacksText()
check(nearTol(pb.attackDamage, expectMul(P.attackDamage, 'FIST_HEAVY', 3), 0.0001)
	and nearTol(pb.lightDamage, expectMul(P.lightDamage, 'FIST_QUICK', 3), 0.0001)
	and nearTol(pb.attackRange, expectAdd(P.attackRange, 'FIST_REACH', 3), 0.0001)
	and nearTol(pb.maxHp, expectAdd(P.maxHp, 'BODY_IRON', 4), 0.0001)
	and nearTol(pb.moveSpeed, expectMul(P.moveSpeed, 'STEP_QILIN', 3), 0.0001)
	and nearTol(pb.attackCooldown, expectMul(P.attackCooldown, 'BREATH_SHORT', 3), 0.0001)
	and nearTol(pb.lightCooldown, expectMul(P.lightCooldown, 'BREATH_SHORT', 3), 0.0001)
	and nearTol(pb.rallyCooldown, expectMul(P.rallyCooldown, 'BREATH_SHORT', 3), 0.0001)
	and nearTol(pb.knockbackDistance, expectAdd(P.knockbackDistance, 'ARM_SHOCK', 2), 0.0001)
	and nearTol(pb.auraRadius, expectAdd(P.auraRadius, 'DRUM_WIDE', 2), 0.0001), string.format(
	'十卡满层不串味：拳 %g / 轻 %g / 距 %g / 血 %g / 速 %g / 三冷却 %g %g %g / 退 %g / 环 %g',
	pb.attackDamage, pb.lightDamage, pb.attackRange, pb.maxHp, pb.moveSpeed,
	pb.attackCooldown, pb.lightCooldown, pb.rallyCooldown, pb.knockbackDistance, pb.auraRadius))
check(nearTol(gs:rogueAdd('healOnKill'), cardStep('BLOOD_HEAL') * 2, 0.0001)
	and nearTol(gs:rogueAdd('silverOnKill'), cardStep('SPOILS_SILVER') * 2, 0.0001), string.format(
	'击杀类旋钮由 GameState 给数（healOnKill %g / silverOnKill %g）—— 兑现点在 GameScene，Player 不碰',
	gs:rogueAdd('healOnKill'), gs:rogueAdd('silverOnKill')))
flush('stageB-knobs')

--------------------------------------------------------------------------
-- C. 值域方向（只断言相等会漏掉「配置写反照样绿」）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== C. 值域方向（各 1 层）==='
clearStacks()
setStack('FIST_HEAVY', 1)
setStack('FIST_QUICK', 1)
setStack('FIST_REACH', 1)
setStack('BODY_IRON', 1)
setStack('STEP_QILIN', 1)
setStack('BREATH_SHORT', 1)
setStack('ARM_SHOCK', 1)
setStack('DRUM_WIDE', 1)
check(pb.attackDamage > P.attackDamage, string.format(
	'力贯千斤 1 层：attackDamage %g > 基础 %g（伤害必须变高）', pb.attackDamage, P.attackDamage))
check(pb.lightDamage > P.lightDamage, string.format(
	'连环快拳 1 层：lightDamage %g > 基础 %g', pb.lightDamage, P.lightDamage))
check(pb.attackRange > P.attackRange, string.format(
	'梢子鞭长 1 层：attackRange %g > 基础 %g', pb.attackRange, P.attackRange))
check(pb.maxHp > P.maxHp, string.format(
	'铜皮铁骨 1 层：maxHp %g > 基础 %g', pb.maxHp, P.maxHp))
check(pb.moveSpeed > P.moveSpeed, string.format(
	'麒麟健步 1 层：moveSpeed %g > 基础 %g', pb.moveSpeed, P.moveSpeed))
check(pb.knockbackDistance > P.knockbackDistance, string.format(
	'震字诀 1 层：knockbackDistance %g > 基础 %g', pb.knockbackDistance, P.knockbackDistance))
check(pb.auraRadius > P.auraRadius, string.format(
	'鼓角相闻 1 层：auraRadius %g > 基础 %g', pb.auraRadius, P.auraRadius))
check(pb.attackCooldown < P.attackCooldown, string.format(
	'换气归元 1 层：attackCooldown %g < 基础 %g —— 方向必须是**变快**，写成 ÷0.85 就在这条上现形',
	pb.attackCooldown, P.attackCooldown))
check(pb.lightCooldown < P.lightCooldown, string.format(
	'换气归元 1 层：lightCooldown %g < 基础 %g', pb.lightCooldown, P.lightCooldown))
check(pb.rallyCooldown < P.rallyCooldown, string.format(
	'换气归元 1 层：rallyCooldown %g < 基础 %g', pb.rallyCooldown, P.rallyCooldown))
-- 幅度也要对账：一层就是一层的量，不许一层顶三层
check(nearTol(pb.attackCooldown, expectMul(P.attackCooldown, 'BREATH_SHORT', 1), 0.0001),
	string.format('且幅度恰为一层量 %g = %g × %g（不是把满层系数一次吃完）',
		pb.attackCooldown, P.attackCooldown, cardStep('BREATH_SHORT')))
flush('stageC-range')

--------------------------------------------------------------------------
-- D. 血量补偿：涨的上限必须变成能用的血
--------------------------------------------------------------------------
lines[#lines + 1] = '=== D. onRogueChanged 血量补偿 ==='
gs:reset()
clearStacks()
local ph = mkPlayer()
check(ph.maxHp == 200 and ph.hp == 200, string.format(
	'D0 起点：maxHp %g / hp %g（零层数）', ph.maxHp, ph.hp))

setStack('BODY_IRON', 1)
ph:onRogueChanged()
check(ph.maxHp == 240, string.format('D1 上限涨 40：%g（200 + 40）', ph.maxHp))
check(ph.hp == 240, string.format('D1 hp 同步涨 40：%g（不是空杆：200 -> 240）', ph.hp))
check(ph.hp <= ph.maxHp and ph.hpRatio >= 0 and ph.hpRatio <= 1, string.format(
	'D1 夹取与比例：hp %g <= maxHp %g，hpRatio = %g 落在 [0,1]', ph.hp, ph.maxHp, ph.hpRatio))
check(nearTol(ph.hpRatio, 1, 0.0001), string.format('D1 满血比例仍是 %g', ph.hpRatio))

-- 半血后再涨：补的是差额，不是回满
ph.invulnTimer = 0
ph:takeDamage(120)
check(ph.hp == 120, string.format('D2 挨一刀后 hp %g（上限 %g）', ph.hp, ph.maxHp))
setStack('BODY_IRON', 2)
ph:onRogueChanged()
check(ph.maxHp == 280 and ph.hp == 160, string.format(
	'D2 再涨一层：maxHp %g、hp %g = 120 + 40（补差额、不是回满）', ph.maxHp, ph.hp))

-- D3 满血时涨上限：结果贴住新上限、不溢出
ph.hp = ph.maxHp
setStack('BODY_IRON', 3)
ph:onRogueChanged()
check(ph.maxHp == 320 and ph.hp == 320, string.format(
	'D3 满血涨上限：旧 %g -> 新 %g，hp %g（280 + 40 = 320 正好贴住新上限）', 280, ph.maxHp, ph.hp))
check(ph.hp <= ph.maxHp and nearTol(ph.hpRatio, 1, 0.0001), string.format(
	'D3 不越界：hp %g <= maxHp %g，hpRatio %g', ph.hp, ph.maxHp, ph.hpRatio))

-- D4 夹取（Math.min）：人为把血量顶到超过当前上限（非法态），再涨一层必须被夹回新上限
ph.hp = ph.maxHp + 30
setStack('BODY_IRON', 4)
ph:onRogueChanged()
check(ph.maxHp == 360 and ph.hp == 360, string.format(
	'D4 非法入参的夹取：hp 被顶到 %g（> 旧上限 320）后涨 40 => 390，被 Math.min 夹在新上限 %g（实测 hp %g）',
	350, ph.maxHp, ph.hp))
check(ph.hp <= ph.maxHp, string.format('D4 夹取后 hp %g <= maxHp %g', ph.hp, ph.maxHp))

-- D5 倒地中不补
ph.invulnTimer = 0
ph:takeDamage(9999)
check(ph.dead == true and ph.hp == 0, string.format('D5 被打倒：dead = %s、hp %g', tostring(ph.dead), ph.hp))
-- 探针直写 rogueStacks，可以越过 maxStacks（层数由 chooseRogue 把关）；rogueAdd 只按层数累加
setStack('BODY_IRON', 5)
ph:onRogueChanged()
check(ph.maxHp == 400, string.format(
	'D5 倒地中上限照样涨：%g（200 + 40×5，rogueAdd 不夹 maxStacks）', ph.maxHp))
check(ph.hp == 0, string.format('D5 倒地中不补血：hp 仍是 %g（复活按新上限重装，这里补就是双重受益）', ph.hp))

-- D6 复活吃新上限，且不翻旧账
ph.reviveTimer = 0.01
ph:update(0.05, 0)
check(ph.dead == false, string.format('D6 读秒后在宗祠站起：dead = %s', tostring(ph.dead)))
check(ph.hp == rnd(ph.maxHp * P.reviveHpRatio), string.format(
	'D6 复活血 = 新上限 %g × reviveHpRatio %g = %d（实测 %g）',
	ph.maxHp, P.reviveHpRatio, rnd(ph.maxHp * P.reviveHpRatio), ph.hp))
ph:onRogueChanged()
check(ph.hp == rnd(ph.maxHp * P.reviveHpRatio), string.format(
	'D6 lastMaxHp 已推进：复活后再调一次不会翻旧账（hp 仍 %g）', ph.hp))
check(ph.hpRatio > 0 and ph.hpRatio <= 1, string.format('D6 hpRatio %g 仍在 [0,1]', ph.hpRatio))
flush('stageD-hp')

--------------------------------------------------------------------------
-- E. 搏命与肉鸽复合（不互相覆盖）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== E. 搏命 × 肉鸽 合成 ==='
gs:reset()
clearStacks()
local pe = mkPlayer()
setStack('FIST_HEAVY', 2)
setStack('FIST_QUICK', 2)
pe.x = 2000
pe.node.x = 2000
pe.facing = 1
pe.hp = 60
check(pe.desperate == true, string.format(
	'E0 血 %g <= 上限 %g × 阈值 %g = %g => desperate 为真',
	pe.hp, pe.maxHp, P.desperateThreshold, pe.maxHp * P.desperateThreshold))
check(pe.attackScale == P.desperateAttackScale, string.format(
	'E0 attackScale = %g（搏命倍率）', pe.attackScale))

local ee = mkEnemy(2100)
ee.maxHp = 1000
ee.hp = 1000
pe.attackCooldownTimer = 0
local re = pe:triggerQilinStep({ ee })
local wantDmg = expectMul(P.attackDamage, 'FIST_HEAVY', 2) * P.desperateAttackScale
check(re.triggered and re.hitCount == 1, string.format('E1 麒麟步命中 %d 名', re.hitCount))
check(nearTol(1000 - ee.hp, wantDmg, 0.001), string.format(
	'E1 实际伤害 %g == 基础 %g × rogueMul(2层) %g × attackScale %g = %g（拿数字对账）',
	1000 - ee.hp, P.attackDamage, expectMul(1, 'FIST_HEAVY', 2), P.desperateAttackScale, wantDmg))
check(nearTol(pe.attackCooldownTimer, P.attackCooldown / P.desperateAttackScale, 0.0001), string.format(
	'E1 装载冷却 %g == %g ÷ %g（此时换气归元 0 层，搏命单独生效）',
	pe.attackCooldownTimer, P.attackCooldown, P.desperateAttackScale))

-- 再把换气归元叠一层：冷却 = 基础 × 0.85 ÷ 1.5，两个旋钮复合、谁也没覆盖谁
setStack('BREATH_SHORT', 1)
pe.x = 2000
pe.node.x = 2000
pe.attackCooldownTimer = 0
ee.hp = 1000
pe:triggerQilinStep({ ee })
check(nearTol(pe.attackCooldownTimer, expectMul(P.attackCooldown, 'BREATH_SHORT', 1) / P.desperateAttackScale, 0.0001),
	string.format('E2 冷却 %g == %g × %g ÷ %g（肉鸽与搏命复合，不是二选一）',
		pe.attackCooldownTimer, P.attackCooldown, cardStep('BREATH_SHORT'), P.desperateAttackScale))

-- 轻拳同一条路：伤害吃连环快拳 + 搏命，冷却吃换气归元 ÷ 搏命
pe.x = 2000
pe.node.x = 2000
ee.x = 2040
ee.node.x = 2040
ee.hp = 1000
pe.lightCooldownTimer = 0
local dxLight = ee.x - pe.x
local rle = pe:triggerLightAttack({ ee })
local wantLight = expectMul(P.lightDamage, 'FIST_QUICK', 2) * P.desperateAttackScale
check(rle.hitCount == 1 and nearTol(1000 - ee.hp, wantLight, 0.001), string.format(
	'E3 轻拳（主角 x=%g、敌 x=%g，出手时 dx=%g 在 lightRange %g 内）伤害 %g == 基础 %g × %g × %g，实测掉血 %g、命中 %d',
	pe.x, 2040, dxLight, P.lightRange, wantLight, P.lightDamage,
	expectMul(1, 'FIST_QUICK', 2), P.desperateAttackScale, 1000 - ee.hp, rle.hitCount))
check(nearTol(pe.lightCooldownTimer, expectMul(P.lightCooldown, 'BREATH_SHORT', 1) / P.desperateAttackScale, 0.0001),
	string.format('E3 轻拳装载冷却 %g == %g × %g ÷ %g',
		pe.lightCooldownTimer, P.lightCooldown, cardStep('BREATH_SHORT'), P.desperateAttackScale))

-- 号令冷却吃换气归元但不吃搏命（号令不是拳脚），装载值必须等于访问器本身
pe.rallyCooldownTimer = 0
local rr = pe:triggerRally({})
check(rr.triggered and nearTol(pe.rallyCooldownTimer, expectMul(P.rallyCooldown, 'BREATH_SHORT', 1), 0.0001),
	string.format('E4 鸣鼓集结冷却 %g == %g × %g（不除搏命倍率，搏命只抬拳脚）',
		pe.rallyCooldownTimer, P.rallyCooldown, cardStep('BREATH_SHORT')))
flush('stageE-desperate')

--------------------------------------------------------------------------
-- F. 出手真的更远 / 更痛 / 更快 / 推得更开
--------------------------------------------------------------------------
lines[#lines + 1] = '=== F. 访问器被出手逻辑吃进去 ==='
gs:reset()
clearStacks()
local pf = mkPlayer()
pf.facing = 1

-- F1 距离：敌在 2250，起手 2000 + 突进 110 = 2110，落点距敌 140
local far = mkEnemy(2250)
far.maxHp = 1000
far.hp = 1000
pf.x = 2000
pf.node.x = 2000
pf.attackCooldownTimer = 0
local rf = pf:triggerQilinStep({ far })
check(rf.triggered and rf.hitCount == 0 and far.hp == 1000, string.format(
	'F1 零层数打不到：敌 x %g、起手 2000、突进后 %g，落点距 %g > attackRange %g 且前出距 %g > %g => 命中 %d、掉血 %g',
	far.x, pf.x, math.abs(far.x - pf.x), pf.attackRange, far.x - 2000, pf.attackRange + 50,
	rf.hitCount, 1000 - far.hp))

setStack('FIST_REACH', 3)
pf.x = 2000
pf.node.x = 2000
pf.attackCooldownTimer = 0
local gapUp = math.abs(far.x - 2000 - P.dashDistance)
local rg = pf:triggerQilinStep({ far })
check(nearTol(pf.attackRange, expectAdd(P.attackRange, 'FIST_REACH', 3), 0.0001)
	and rg.hitCount == 1, string.format(
	'F1 梢子鞭长 3 层后打得到：attackRange %g（%g + %g×3），出手时落点距 %g 已在射程内 => 命中 %d 名',
	pf.attackRange, P.attackRange, cardStep('FIST_REACH'), gapUp, rg.hitCount))
check(nearTol(1000 - far.hp, P.attackDamage, 0.001), string.format(
	'F1 掉血 %g == 基础重拳 %g（此轮没给力贯千斤，距离卡不该顺带加伤）',
	1000 - far.hp, P.attackDamage))

-- F2 伤害：同一名贼兵放回原位，力贯千斤 3 层后一拳更痛
far.x = 2250
far.node.x = 2250
far.hp = 1000
setStack('FIST_HEAVY', 3)
pf.x = 2000
pf.node.x = 2000
pf.attackCooldownTimer = 0
pf:triggerQilinStep({ far })
check(nearTol(1000 - far.hp, expectMul(P.attackDamage, 'FIST_HEAVY', 3), 0.0001), string.format(
	'F2 力贯千斤 3 层：掉血 %g == %g × %g^3 = %g',
	1000 - far.hp, P.attackDamage, cardStep('FIST_HEAVY'),
	expectMul(P.attackDamage, 'FIST_HEAVY', 3)))

-- F3 击退：贼兵站在够得着的地方，量位移
clearStacks()
local kb = mkEnemy(2100)
kb.maxHp = 1000
kb.hp = 1000
pf.x = 2000
pf.node.x = 2000
pf.attackCooldownTimer = 0
pf:triggerQilinStep({ kb })
local pushBase = kb.x - 2100
kb.x = 2100
kb.node.x = 2100
kb.hp = 1000
setStack('ARM_SHOCK', 2)
pf.x = 2000
pf.node.x = 2000
pf.attackCooldownTimer = 0
pf:triggerQilinStep({ kb })
local pushUp = kb.x - 2100
check(pushBase == P.knockbackDistance and pushUp == expectAdd(P.knockbackDistance, 'ARM_SHOCK', 2),
	string.format('F3 击退 %g -> %g（震字诀 2 层，契约期望 %g；基础 %g）',
		pushBase, pushUp, expectAdd(P.knockbackDistance, 'ARM_SHOCK', 2), P.knockbackDistance))

-- F4 移速：真的多走了一段
clearStacks()
pf.x = 1000
pf:update(0.5, 1)
local walkBase = pf.x - 1000
pf.x = 1000
setStack('STEP_QILIN', 3)
pf:update(0.5, 1)
local walkUp = pf.x - 1000
check(nearTol(walkBase, P.moveSpeed * 0.5, 0.01)
	and nearTol(walkUp, pf.moveSpeed * 0.5, 0.01) and walkUp > walkBase, string.format(
	'F4 半秒位移 %g -> %g（麒麟健步 3 层，moveSpeed %g -> %g）',
	walkBase, walkUp, P.moveSpeed, pf.moveSpeed))

-- F5 光环半径：isInAura 的边界跟着鼓角相闻一起铺
clearStacks()
pf.x = 3000
pf.auraTimer = 5
check(pf:isInAura(3240) == true and pf:isInAura(3260) == false, string.format(
	'F5 零层数光环：240 处在内、260 处在圈外（半径 %g）', pf.auraRadius))
setStack('DRUM_WIDE', 1)
check(pf:isInAura(3260) == true and pf:isInAura(3300) == false, string.format(
	'F5 鼓角相闻 1 层：260 处被罩住、300 处仍在圈外（半径 %g = %g + %g）',
	pf.auraRadius, P.auraRadius, cardStep('DRUM_WIDE')))

-- F6 契约边界（不是缺陷）：梢子鞭长只动 attackRange，平A 的 lightRange 仍是原值
clearStacks()
setStack('FIST_REACH', 3)
local lf = mkEnemy(2100)
lf.maxHp = 1000
lf.hp = 1000
pf.x = 2000
pf.node.x = 2000
pf.lightCooldownTimer = 0
local rlf = pf:triggerLightAttack({ lf })
check(rlf.hitCount == 0 and lf.hp == 1000, string.format(
	'F6 边界：平A 前出判据用 lightRange %g（契约没给它卡），dx=100 打不到 —— 梢子鞭长不延长平A，待主控拍板',
	P.lightRange))
flush('stageF-combat')

--------------------------------------------------------------------------
-- G. 源码侧契约纪律（grep 断言）
--------------------------------------------------------------------------
lines[#lines + 1] = '=== G. 源码纪律 ==='
local srcText = Content:load(Path(projectRoot, 'src', 'entities', 'Player.ts'))
check(type(srcText) == 'string' and #srcText > 0,
	string.format('G 读到 Player.ts 源码 %d 字节', type(srcText) == 'string' and #srcText or 0))

local function countPlain(hay, needle)
	local n, pos = 0, 1
	while true do
		local i = string.find(hay, needle, pos, true)
		if i == nil then
			break
		end
		n = n + 1
		pos = i + #needle
	end
	return n
end

if type(srcText) == 'string' then
	local getters = {
		'attackDamage', 'lightDamage', 'attackRange', 'moveSpeed', 'knockbackDistance',
		'auraRadius', 'attackCooldown', 'lightCooldown', 'rallyCooldown', 'maxHp',
	}
	for i = 1, #getters do
		local g = getters[i]
		local n = countPlain(srcText, 'public get ' .. g .. '(): number {')
		check(n == 1, string.format(
			'G1 契约名 %s 逐字在位且恰好 1 处（实测 %d 处）—— 改名会让 HUD/场景侧编译断裂', g, n))
	end
	local bases = {
		'attackDamage', 'lightDamage', 'attackRange', 'moveSpeed', 'knockbackDistance',
		'auraRadius', 'attackCooldown', 'lightCooldown', 'rallyCooldown',
	}
	for i = 1, #bases do
		local b = bases[i]
		local n = countPlain(srcText, 'GameConfig.PLAYER.' .. b)
		check(n == 1, string.format(
			'G2 基础值 PLAYER.%s 全文件只读 1 次（实测 %d 次）—— 多一处就是绕过契约的旁路', b, n))
	end
	check(countPlain(srcText, 'public readonly maxHp') == 0,
		'G3 旧的 readonly maxHp 字段已删干净（实测 0 处；同名字段与 getter 会冲突）')
	check(countPlain(srcText, 'private lastMaxHp: number = GameConfig.PLAYER.maxHp;') == 1, string.format(
		'G4 lastMaxHp 记账位声明恰好 1 处（实测 %d 处）—— onRogueChanged 靠它算差额，没声明就是 nil 算术',
		countPlain(srcText, 'private lastMaxHp: number = GameConfig.PLAYER.maxHp;')))
	check(countPlain(srcText, 'onRogueChanged') >= 1, string.format(
		'G5 onRogueChanged 出口在位（实测 %d 处：1 处定义 + 调用点）',
		countPlain(srcText, 'onRogueChanged')))
	check(countPlain(srcText, 'addXp') == 0,
		'G6 本文件 0 处 addXp —— 经验结算只属于 GameScene，Player 里再算一遍就是双重计数')
	check(countPlain(srcText, 'healOnKill') == 0 and countPlain(srcText, 'silverOnKill') == 0,
		string.format('G7 本文件 0 处 healOnKill / silverOnKill（实测 %d / %d）—— 击杀结算归 GameScene 的死亡单点',
			countPlain(srcText, 'healOnKill'), countPlain(srcText, 'silverOnKill')))
end
flush('stageG-source')

lines[#lines + 1] = (fails == 0) and 'PASSED' or ('FAILED ' .. tostring(fails))
flush('final')
print('ROGUESTATS PROBE fails=' .. tostring(fails))

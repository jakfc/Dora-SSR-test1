-- =============================================================================
-- tools/_probe_onboard.lua
--
-- 「新手引导与信息可达性」回归探针 —— 可玩性评测的另一半。
--
-- 另一路代理量「数值节奏」（经济曲线、波次压力）；本探针量的是**玩家看不看得懂**：
-- 经济曲线再漂亮，玩家不知道自己在干什么，照样不好玩。
--
-- 九个段位，每条都要「有出口 / 无出口」的实证：
--   A0 取证台自检（源码全加载成功 + HUD 文本遍历器真收得到 label，才配说「没有出口」）
--   A  文案承诺 vs 代码兑现（interactHint 每一档 → 面板档位 → handleInteract 锚点）
--   B  价目对账（文案里念的数字 == GameConfig 实值，防「3 银 / 3 两 / 3 白银」三套账）
--   C  关键状态有没有 HUD 出口（经验/等级/难度/盐田等级/陷阱磨损/肉鸽层数/工匠/人口）
--   D  盐田第三档「重布滩头鹿砦」端到端（有实现、无出口）
--   E  民居扩建（HouseFocus 从未被喂给 HUD ⇒ 面板与那句解释永远不出现）
--   F  首次遇到机制时有没有解释（description 字段零渲染 = 结构性根因）
--   G  隐藏档与死账（代码里有、玩家无从得知；文案在念、代码已退役）
--   H  操作指引一致性（键位说法 / 单位口径 / 门名 / 档位念序）
--   I  文档漂移（docs/ 与磁盘不符的句子 —— 断言写成「文档应已同步」，修好即转绿）
--
-- ⚠ 断言方向的统一口径（本探针的立身之本）：
--   每条断言写的是**产品应该做到的不变量**，红 = 缺陷 / 回归；绝不用「断言一个缺席」
--   把缺陷洗成绿色。所以 FAIL 名单就是诊断报告本身，逐条给修法，不需要二次翻译。
--
-- 手法沿用本仓库已验证的约定（_probe_reloc.lua / _probe_assetcov.lua，此处不重复踩）：
--   1) 所有节点创建与挂载一律在**文件作用域**；schedule 回调里只读属性、只算数字
--      （往 Director.entry 挂新节点会被引擎拒：Node.cpp:482 child already added）。
--      本探针全程在**加载期**跑完：SceneManager:start 内部先 Screen.sync 再建场景，
--      所以加载期的 HUD 几何与文案都是干净的，不必等帧、也就不受每帧 hud.update 干扰。
--   2) 活场景的 handleInteract 是闭包局部量，但 RogueProbe 已把 hud / player 镜像出来，
--      而 HudLayer.callbacks 在生成的 Lua 里是真成员 ⇒
--      「RP.player.x = 地标 x」+「RP.hud.callbacks:onInteract(i)」可按任意档位驱动**真的**
--      handleInteract(i)。扣银 / 捐银池 / 工程 / 陷阱复位全是第一手数字。
--   3) 类构造走 lualib.__TS__New；public get 在 Lua 里是属性；TS 方法用冒号调用；
--      TS 的「函数字段」被转成带 self 的 Lua ⇒ 手写回调必须多留一个首参占位。
--   4) Content.searchPaths 是 Lua 表，索引起于 1。
--   5) 源码锚点一律 **plain 模式**（string.find(s, pat, 1, true)）：绝不把 `$` `.` `(`
--      当正则元字符（历史坑：plain 模式里 `$` 是字面字符 ⇒ 分支从未命中、静默失效）。
--   6) 每段单独 pcall 兜住，每段落一次盘；终行必须是 PASSED 或 FAILED <n>，
--      轮询方要**等到终行**才算完（只等 marker 存在会读到中途 flush，误报条数）。
--   7) 实测原文/数字打进文案：配置一改就当场红，而不是靠写死期望值蒙绿。
--   8) 同一张表的各行字段形状必须对齐（缺字段会让静态检查判成异构 record）⇒
--      TIERS / PRICE_ROWS 每行都把可选字段写成空串占位。
--
-- ⚠ 只读审查员纪律：本探针**不改** src/ 与 docs/ 任何文件，只把缺陷连同证据位置打进报告。
--    它也不替主控判「措辞是否有趣 / 图标画风是否同族 / 配色搭不搭」—— 那些是纯观感项，
--    本环境没有图像视觉分析，只能交用户判（见报告末节）。
--
-- 已知既有账（不重复定罪，只补「可达性」这一层口径）：
--   · 外门「四句文案在撒谎」（outerGateHp 零处扣减）—— _probe_assetcov.lua 的 PROMISE 层
--     已经盯着；G 段引它做对照，不抢功。
--   · 「豁免工匠闸 ≠ 工期会自己走」（_probe_reloc.lua 开头记的契约冲突）——
--     E 段把它翻成玩家语言：放闸让玩家**能扣钱**，却没让工期**能动**。
-- =============================================================================

local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local Content = ____Dora.Content
local Path = ____Dora.Path

local GCM = require('src.config.GameConfig')
local GC = GCM.GameConfig
local difficultyProfile = GCM.difficultyProfile
local GSM = require('src.config.GameState')
local gs = GSM.GameState.instance
local SM = require('src.scenes.SceneManager')
local SceneManager = SM.SceneManager
local GSMod = require('src.scenes.GameScene')
local RP = GSMod.RogueProbe
local TM = require('src.entities.Trap')
local EN = require('src.entities.Enemy')
local TSMod = require('src.scenes.TitleScene')
local lualib = require('lualib_bundle')

local LM = GC.MAP_LANDMARKS

-- ---------------------------------------------------------------------------
-- 落盘与断言基建
-- ---------------------------------------------------------------------------
local searchPaths = Content.searchPaths
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'onboard.txt')

local lines = {}
local fails = 0
local total = 0

local function check(cond, msg)
	if cond then
		total = total + 1
		lines[#lines + 1] = 'PASS ' .. msg
		return true
	end
	total = total + 1
	fails = fails + 1
	lines[#lines + 1] = 'FAIL ' .. msg
	return false
end

local function flush(tag)
	lines[#lines + 1] = '-- flush at ' .. tag .. ' (asserts ' .. total .. ', fails ' .. fails .. ')'
	if not Content:save(marker, table.concat(lines, '\n') .. '\n') then
		print('MARKER SAVE FAILED at ' .. tag)
	end
end

local function dump(fmt, ...)
	lines[#lines + 1] = 'DUMP ' .. string.format(fmt, ...)
end

--- 每段单独兜住：一处抛错不能让后面的测量全部蒸发
local function runSection(fn, tag)
	local ok, err = pcall(fn)
	if not ok then
		total = total + 1
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. tag .. ' 段抛错（探针的锅，不是产品的）：' .. tostring(err)
	end
	flush(tag)
	return ok
end

local function rnd(x)
	return math.floor(x + 0.5)
end

-- ---------------------------------------------------------------------------
-- 源码文本层（静态取证）
-- ---------------------------------------------------------------------------
local F_CFG = 'src/config/GameConfig.ts'
local F_GSCENE = 'src/scenes/GameScene.ts'
local F_HUD = 'src/ui/HudLayer.ts'
local F_PLAYER = 'src/entities/Player.ts'
local F_VILLAGER = 'src/entities/Villager.ts'
local F_ENEMY = 'src/entities/Enemy.ts'
local F_TRAP = 'src/entities/Trap.ts'
local F_GSTATE = 'src/config/GameState.ts'
local F_TITLE = 'src/scenes/TitleScene.ts'
local F_ASSETS = 'src/config/Assets.ts'
local F_DOCS_MAP = 'docs/地图改版说明.md'
local F_DOCS_ART = 'docs/美术素材清单与AI生成规范.md'
local F_DOCS_TODO = 'docs/待补美术资源清单.md'

--- 渲染层名单：一句文案要落到玩家眼前，只可能在这几类文件里被消费
local RENDER_FILES = {
	'src/ui/HudLayer.ts',
	'src/ui/Fx.ts',
	'src/ui/PixelFx.ts',
	'src/ui/HitFlash.ts',
	'src/scenes/GameScene.ts',
	'src/scenes/TitleScene.ts',
	'src/scenes/GameOverScene.ts',
	'src/entities/Player.ts',
	'src/entities/Villager.ts',
	'src/entities/Enemy.ts',
	'src/entities/DefenseTower.ts',
	'src/entities/Trap.ts',
}

local SRC = {}

local function srcOf(rel)
	local ok, txt = pcall(function() return Content:load(Path(projectRoot, rel)) end)
	if ok and type(txt) == 'string' then
		return txt
	end
	return nil
end

SRC[F_CFG] = srcOf(F_CFG)
SRC[F_GSCENE] = srcOf(F_GSCENE)
SRC[F_HUD] = srcOf(F_HUD)
SRC[F_PLAYER] = srcOf(F_PLAYER)
SRC[F_VILLAGER] = srcOf(F_VILLAGER)
SRC[F_ENEMY] = srcOf(F_ENEMY)
SRC[F_TRAP] = srcOf(F_TRAP)
SRC[F_GSTATE] = srcOf(F_GSTATE)
SRC[F_TITLE] = srcOf(F_TITLE)
SRC[F_ASSETS] = srcOf(F_ASSETS)
SRC[F_DOCS_MAP] = srcOf(F_DOCS_MAP)
SRC[F_DOCS_ART] = srcOf(F_DOCS_ART)
SRC[F_DOCS_TODO] = srcOf(F_DOCS_TODO)

--- 全文 plain 命中位置（nil = 没命中；文件没读进来由 A0 段先裁决，免得拿探针盲区冒充产品盲区）
local function has(rel, literal)
	local t = SRC[rel]
	if t == nil then
		return nil
	end
	return string.find(t, literal, 1, true)
end

--- 分支切片：从 head 起、到 tail 之前止
local function sliceOf(rel, head, tail)
	local t = SRC[rel]
	if t == nil then
		return nil
	end
	local h = string.find(t, head, 1, true)
	if h == nil then
		return nil
	end
	local tEnd = string.find(t, tail, h, true)
	if tEnd == nil then
		return string.sub(t, h)
	end
	return string.sub(t, h, tEnd - 1)
end

local BRANCH_TAIL = "} else if (landmark ==="

--- 锚点之后第一颗 onInteract(N) 的档位号（pos = nil 表示锚点根本不在切片里）
local function tierOf(slice, anchor)
	if slice == nil then
		return nil, nil
	end
	local a = string.find(slice, anchor, 1, true)
	if a == nil then
		return nil, nil
	end
	local _, _, num = string.find(slice, 'onInteract%((%d+)%)', a)
	if num == nil then
		return a, nil
	end
	return a, tonumber(num)
end

-- ---------------------------------------------------------------------------
-- 搭台（全部文件作用域）：隔离世界 + 活场景
-- ---------------------------------------------------------------------------
local isoWorld = Node()
isoWorld:addTo(Director.entry)

local function mkEnemy(x, side)
	local e = lualib.__TS__New(EN.Enemy, 'SCOUT', x, side)
	isoWorld:addChild(e.node)
	e:tickAnim(0.016)
	return e
end

SceneManager:register('GAME', GSMod.GameScene)
gs:reset()
SceneManager:start('GAME')

-- ---------------------------------------------------------------------------
-- 运行时文本遍历：把「HUD 上此刻有哪些字」变成可裁决的数字
-- ---------------------------------------------------------------------------
local function collectTexts(node, shown, out)
	if node == nil then
		return out
	end
	local okV, vis = pcall(function() return node.visible end)
	local localShown = shown and (not okV or vis ~= false)
	local okC, ch = pcall(function() return node.children end)
	if not okC or ch == nil then
		return out
	end
	for i = 1, #ch do
		local kid = ch[i]
		local okT, t = pcall(function() return kid.text end)
		if okT and type(t) == 'string' and t ~= '' then
			out[#out + 1] = { text = t, shown = localShown }
		end
		collectTexts(kid, localShown, out)
	end
	return out
end

local function countHit(list, needle)
	local n = 0
	for i = 1, #list do
		if list[i].shown and string.find(list[i].text, needle, 1, true) ~= nil then
			n = n + 1
		end
	end
	return n
end

local function joinTexts(list)
	local parts = {}
	for i = 1, #list do
		if list[i].shown then
			parts[#parts + 1] = list[i].text
		end
	end
	return table.concat(parts, ' | ')
end

--- 面板按钮文字（extraActionNode 的孩子里递归找第一个 .text）
local function btnText(n)
	if n == nil then
		return ''
	end
	local okT, t = pcall(function() return n.text end)
	if okT and type(t) == 'string' and #t > 0 then
		return t
	end
	local okC, ch = pcall(function() return n.children end)
	if not okC or ch == nil then
		return ''
	end
	for i = 1, #ch do
		local r = btnText(ch[i])
		if r ~= '' then
			return r
		end
	end
	return ''
end

local function panelRow(hud)
	local row = hud.extraActionNode
	local okC, ch = pcall(function() return row.children end)
	if not okC or ch == nil then
		return {}, 0
	end
	local out = {}
	for i = 1, #ch do
		out[i] = btnText(ch[i])
	end
	return out, #ch
end

local function infoOf(projects, recruitRemain, stragglers, emptyLots, houseSpawn, donation)
	return {
		projects = projects,
		recruitRemain = recruitRemain,
		stragglers = stragglers,
		housing = gs.housingCapacity,
		emptyLots = emptyLots,
		houseSpawn = houseSpawn,
		donation = donation,
	}
end

--- 升级门槛：与 GameState.xpToNext 同源现算（配置改了这条断言当场红）
local function thresholdOf(level)
	return rnd(GC.PLAYER_XP.base * GC.PLAYER_XP.growth ^ (level - 1))
end

local HINT_IDS = {
	'ANCESTRAL_HALL', 'WEST_PADDY', 'EAST_PADDY', 'SALT_OFFICE', 'INNER_GATE', 'MAIN_WALL',
	'EAST_GATE', 'EAST_OUTER_GATE', 'WEST_SALT_FLAT', 'EAST_SALT_FLAT', 'WEST_PIER', 'EAST_PIER',
}

-- ===========================================================================
-- A0. 取证能力自检（先证明探针的尺子能用，再谈产品的有无）
-- ===========================================================================
local function sectionA0()
	local missing = {}
	local allRel = {
		F_CFG, F_GSCENE, F_HUD, F_PLAYER, F_VILLAGER, F_ENEMY, F_TRAP, F_GSTATE, F_TITLE,
		F_ASSETS, F_DOCS_MAP, F_DOCS_ART, F_DOCS_TODO,
	}
	for i = 1, #allRel do
		if SRC[allRel[i]] == nil then
			missing[#missing + 1] = allRel[i]
		end
	end
	dump('字节数 GameConfig=%d GameScene=%d HudLayer=%d Trap=%d',
		SRC[F_CFG] ~= nil and #SRC[F_CFG] or -1,
		SRC[F_GSCENE] ~= nil and #SRC[F_GSCENE] or -1,
		SRC[F_HUD] ~= nil and #SRC[F_HUD] or -1,
		SRC[F_TRAP] ~= nil and #SRC[F_TRAP] or -1)
	check(#missing == 0, string.format('A0 静态取证台搭好：%d 个文件全部 Content:load 成功（缺 %d 个：%s）',
		#allRel, #missing, table.concat(missing, ',')))

	local hud = RP.hud
	check(hud ~= nil, 'A0 活场景在册：RogueProbe.hud 拿到引用（能读它每一颗 label 的实测文本）')
	check(RP.player ~= nil, 'A0 活场景主角可寻址（能 teleport 到任意地标跟前按 [E] 驱动真的 handleInteract）')
	local list = collectTexts(hud.node, true, {})
	check(#list >= 5, string.format('A0 HUD 文本遍历器收到 %d 条 label（>= 5 才配说「某样东西在 HUD 上没有出口」）', #list))
	dump('HUD 首帧可见文本：%s', joinTexts(list):sub(1, 420))
	dump('开局实况：难度=%s 起手银=%d 白昼=%d 人口=%d/%d 民居等级=[%d,%d,%d,%d] 盐田等级=%d/%d',
		tostring(gs.difficulty), difficultyProfile(gs.difficulty).initialSilver, gs.dayDuration,
		gs.populationCount, gs.maxPopulation,
		gs.houses[1].level, gs.houses[2].level, gs.houses[3].level, gs.houses[4].level,
		gs:landLevelOf('WEST_SALT_FLAT'), gs:landLevelOf('EAST_SALT_FLAT'))
end

-- ===========================================================================
-- A. 文案承诺 vs 代码兑现（逐档：hint 念序 → 面板档位 → handleInteract 锚点）
-- ===========================================================================
-- 每行 = interactHint 承诺的一档。idx 是**按文案念序**该落的 onInteract 档位；
-- idx = -1 表示「这一档注定没有按钮」（文案自己教了 [E] 或攻击），此时 hudAnchor
-- 必须在 HudLayer.ts 里搜不到 —— 搜得到反而是「按钮对着一个不存在的档位」。
local TIERS = {
	-- 王氏宗祠三档（第十九轮：工匠从内门搬来）
	{ what = '宗祠·投银招募族丁', lm = 'ANCESTRAL_HALL', say = '招募族丁', idx = 0,
		hudHead = "landmark === 'ANCESTRAL_HALL'", hudAnchor = '招募族丁 (', scope = '', branchAnchor = '',
		gsHead = "landmark === 'ANCESTRAL_HALL'", gsAnchor = 'gs.startRecruit()' },
	{ what = '宗祠·置办木锤派工匠', lm = 'ANCESTRAL_HALL', say = '木锤', idx = 1,
		hudHead = "landmark === 'ANCESTRAL_HALL'", hudAnchor = '置办木锤 (', scope = '', branchAnchor = '',
		gsHead = "landmark === 'ANCESTRAL_HALL'", gsAnchor = "spawnTool(GameConfig.MAP_LANDMARKS.ANCESTRAL_HALL.x, 'BUILDER')" },
	{ what = '宗祠·升级宗祠', lm = 'ANCESTRAL_HALL', say = '升级宗祠', idx = 2,
		hudHead = "landmark === 'ANCESTRAL_HALL'", hudAnchor = '升级宗祠 Lv.', scope = '', branchAnchor = '',
		gsHead = "landmark === 'ANCESTRAL_HALL'", gsAnchor = "'HALL_UPGRADE'" },
	-- 堡内水田两档：文案念序是「先投银开垦、再置锄头」
	{ what = '水田·投银开垦（文案念的第一件）', lm = 'WEST_PADDY', say = '开垦', idx = 0,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = '开垦 Lv.', scope = '', branchAnchor = '',
		gsHead = "landmark === 'WEST_PADDY'", gsAnchor = 'startReclaim(landmark, lmX)' },
	{ what = '水田·置办锄头（文案念的第二件）', lm = 'WEST_PADDY', say = '锄头', idx = 1,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = "'置办锄头'", scope = '', branchAnchor = '',
		gsHead = "landmark === 'WEST_PADDY'", gsAnchor = "spawnTool(lmX, 'FARMER')" },
	{ what = '水田·投银开垦（东头同文案）', lm = 'EAST_PADDY', say = '开垦', idx = 0,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = '开垦 Lv.', scope = '', branchAnchor = '',
		gsHead = "landmark === 'EAST_PADDY'", gsAnchor = 'startReclaim(landmark, lmX)' },
	-- 盐课司一档
	{ what = '盐课司·置办盐铲', lm = 'SALT_OFFICE', say = '盐铲', idx = 0,
		hudHead = "landmark === 'SALT_OFFICE'", hudAnchor = '置办盐铲 (', scope = '', branchAnchor = '',
		gsHead = "landmark === 'SALT_OFFICE'", gsAnchor = "spawnTool(officeX, 'SALT_WORKER')" },
	-- 内城水门三档（第十九轮摘掉木锤后重排）
	{ what = '内门·开关水门', lm = 'INNER_GATE', say = '开关水门', idx = 0,
		hudHead = "landmark === 'INNER_GATE'", hudAnchor = '开启水门', scope = '', branchAnchor = '',
		gsHead = "landmark === 'INNER_GATE'", gsAnchor = 'gs.innerGateOpen = !gs.innerGateOpen' },
	{ what = '内门·加固水门', lm = 'INNER_GATE', say = '加固水门', idx = 1,
		hudHead = "landmark === 'INNER_GATE'", hudAnchor = '加固水门 Lv.', scope = '', branchAnchor = '',
		gsHead = "landmark === 'INNER_GATE'", gsAnchor = "'INNER_GATE_UPGRADE'" },
	{ what = '内门·修筑内城炮台', lm = 'INNER_GATE', say = '内城炮台', idx = 2,
		hudHead = "landmark === 'INNER_GATE'", hudAnchor = '解锁内城炮台 (', scope = '', branchAnchor = '',
		gsHead = "landmark === 'INNER_GATE'", gsAnchor = "'TOWER_UNLOCK'" },
	-- 主墙校场三档（弓手终于有了 UI 入口）
	{ what = '校场·置办长枪→乡兵', lm = 'MAIN_WALL', say = '长枪', idx = 0,
		hudHead = "landmark === 'MAIN_WALL'", hudAnchor = '置办长枪 (', scope = '', branchAnchor = '',
		gsHead = "landmark === 'MAIN_WALL'", gsAnchor = ": 'MILITIA'" },
	{ what = '校场·置办红绸拳谱→拳师', lm = 'MAIN_WALL', say = '红绸拳谱', idx = 1,
		hudHead = "landmark === 'MAIN_WALL'", hudAnchor = '置办拳谱 (', scope = '', branchAnchor = '',
		gsHead = "landmark === 'MAIN_WALL'", gsAnchor = "=== 1 ? 'KUNG_FU'" },
	{ what = '校场·置办弓→弓手', lm = 'MAIN_WALL', say = '弓', idx = 2,
		hudHead = "landmark === 'MAIN_WALL'", hudAnchor = '置办弓 (', scope = '', branchAnchor = '',
		gsHead = "landmark === 'MAIN_WALL'", gsAnchor = "optionIndex === 2 ? 'ARCHER'" },
	-- 环海楼·东门内门三档（文案称「内门」，按钮称「东门」）
	{ what = '东门·开关（文案念「内门」）', lm = 'EAST_GATE', say = '开关内门', idx = 0,
		hudHead = "landmark === 'EAST_GATE'", hudAnchor = '开关东门', scope = '', branchAnchor = "gateCannonButton(gs, 'EAST_GATE'",
		gsHead = "landmark === 'EAST_GATE'", gsAnchor = 'gs.eastGateOpen = !gs.eastGateOpen' },
	{ what = '东门·加固（文案念「内门」）', lm = 'EAST_GATE', say = '加固内门', idx = 1,
		hudHead = "landmark === 'EAST_GATE'", hudAnchor = '加固东门', scope = '', branchAnchor = '',
		gsHead = "landmark === 'EAST_GATE'", gsAnchor = "'EAST_GATE_UPGRADE'" },
	{ what = '东门·门顶架佛郎机炮', lm = 'EAST_GATE', say = '架佛郎机炮', idx = 2,
		hudHead = "landmark === 'EAST_GATE'", hudAnchor = '架门顶炮 (', scope = 'cannon', branchAnchor = "gateCannonButton(gs, 'EAST_GATE'",
		gsHead = "landmark === 'EAST_GATE'", gsAnchor = "handleGateCannon('EAST_GATE', '内门')" },
	-- 瓮城外门三档
	{ what = '外门·开关', lm = 'EAST_OUTER_GATE', say = '开关外门', idx = 0,
		hudHead = "landmark === 'EAST_OUTER_GATE'", hudAnchor = '开关外门', scope = '', branchAnchor = "gateCannonButton(gs, 'EAST_OUTER_GATE'",
		gsHead = "landmark === 'EAST_OUTER_GATE'", gsAnchor = 'gs.outerGateOpen = !gs.outerGateOpen' },
	{ what = '外门·加固', lm = 'EAST_OUTER_GATE', say = '加固外门', idx = 1,
		hudHead = "landmark === 'EAST_OUTER_GATE'", hudAnchor = '加固外门 Lv.', scope = '', branchAnchor = '',
		gsHead = "landmark === 'EAST_OUTER_GATE'", gsAnchor = "'OUTER_GATE_UPGRADE'" },
	{ what = '外门·门顶架佛郎机炮', lm = 'EAST_OUTER_GATE', say = '架佛郎机炮', idx = 2,
		hudHead = "landmark === 'EAST_OUTER_GATE'", hudAnchor = '架门顶炮 (', scope = 'cannon', branchAnchor = "gateCannonButton(gs, 'EAST_OUTER_GATE'",
		gsHead = "landmark === 'EAST_OUTER_GATE'", gsAnchor = "handleGateCannon('EAST_OUTER_GATE', '外门')" },
	-- 两片盐田三档（第十九轮新增第三档：重布滩头鹿砦）
	{ what = '盐田·置办盐铲派灶户', lm = 'WEST_SALT_FLAT', say = '盐铲', idx = 0,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = "'置办盐铲'", scope = '', branchAnchor = '',
		gsHead = "landmark === 'WEST_SALT_FLAT'", gsAnchor = "spawnTool(lmX, 'SALT_WORKER')" },
	{ what = '盐田·投银升级盐田', lm = 'WEST_SALT_FLAT', say = '升级盐田', idx = 1,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = '开垦 Lv.', scope = '', branchAnchor = '',
		gsHead = "landmark === 'WEST_SALT_FLAT'", gsAnchor = 'startReclaim(landmark, lmX)' },
	{ what = '盐田·重布滩头鹿砦（本轮新档）', lm = 'WEST_SALT_FLAT', say = '重布滩头鹿砦', idx = 2,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = '重布', scope = '', branchAnchor = '',
		gsHead = "landmark === 'WEST_SALT_FLAT'", gsAnchor = 'trap.rearm()' },
	{ what = '东滩·重布滩头鹿砦（同档）', lm = 'EAST_SALT_FLAT', say = '重布滩头鹿砦', idx = 2,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = '重布', scope = '', branchAnchor = '',
		gsHead = "landmark === 'EAST_SALT_FLAT'", gsAnchor = 'trap.rearm()' },
	-- 两头倭寇码头：文案承诺「按 [E] 花 2 两修桥」，注定没有按钮（完好时按 E 只念一句）
	{ what = '码头·按 [E] 修桥（注定无按钮档）', lm = 'WEST_PIER', say = '修桥', idx = -1,
		hudHead = "landmark === 'WEST_PADDY'", hudAnchor = '修桥', scope = '', branchAnchor = '',
		gsHead = "landmark === 'WEST_PIER'", gsAnchor = 'gs.setPierHp(side,' },
}

local function sectionA()
	dump('承诺档位 %d 行，覆盖 %d 处 interactHint（两头海岸不在内：findNearestLandmark 显式跳过它们）',
		#TIERS, #HINT_IDS)
	for i = 1, #TIERS do
		local r = TIERS[i]
		-- 1) 承诺原文必须逐字在 hint 里（配置一改，这条当场红）
		local cfg = LM[r.lm]
		local hint = cfg ~= nil and cfg.interactHint or '<无此地标>'
		check(string.find(hint, r.say, 1, true) ~= nil,
			string.format('%s｜%s 的 interactHint 实测念到「%s」：原文 = %s', r.what, r.lm, r.say, hint))
		-- 2) handleInteract 里必须有兑现锚
		local gsSlice = sliceOf(F_GSCENE, r.gsHead, BRANCH_TAIL)
		check(gsSlice ~= nil, string.format('%s｜GameScene.ts 找到分支头 %q', r.what, r.gsHead))
		check(gsSlice ~= nil and string.find(gsSlice, r.gsAnchor, 1, true) ~= nil,
			string.format('%s｜兑现锚 %q 在该分支切片内（切片 %d 字节）',
				r.what, r.gsAnchor, gsSlice ~= nil and #gsSlice or -1))
		-- 3) 面板档位必须与文案念序逐字一致
		local hudSlice = sliceOf(F_HUD, r.hudHead, BRANCH_TAIL)
		check(hudSlice ~= nil, string.format('%s｜HudLayer.ts 找到面板分支头 %q', r.what, r.hudHead))
		if r.scope == 'cannon' then
			check(hudSlice ~= nil and string.find(hudSlice, r.branchAnchor, 1, true) ~= nil,
				string.format('%s｜门面板切片里确实挂了那颗共用炮按钮 %q（第三颗）', r.what, r.branchAnchor))
		end
		local probeSlice = hudSlice
		if r.scope == 'cannon' then
			probeSlice = sliceOf(F_HUD, 'private gateCannonButton', 'private buildHouseButtons')
		end
		if r.idx < 0 then
			check(has(F_HUD, r.hudAnchor) == nil,
				string.format('%s｜HudLayer.ts 全文搜「%s」= %s（不变量：这一档既然注定没有按钮，面板里就不该冒出它）',
					r.what, r.hudAnchor, tostring(has(F_HUD, r.hudAnchor))))
		else
			local pos, got = tierOf(probeSlice, r.hudAnchor)
			if pos == nil then
				check(false, string.format('%s｜面板切片里找不到锚点 %q ⇒ 文案承诺了、面板没有（切片 %d 字节）',
					r.what, r.hudAnchor, probeSlice ~= nil and #probeSlice or -1))
			elseif got == nil then
				check(false, string.format('%s｜锚点 %q 在偏移 %d 找到了，但它之后没有 onInteract(N) ⇒ 档位判不了',
					r.what, r.hudAnchor, pos))
			else
				check(got == r.idx, string.format('%s｜面板档位实测 onInteract(%d)、文案念序期望第 %d 档%s',
					r.what, got, r.idx, got == r.idx and '' or '  ⇒ 念序与档位序倒挂'))
			end
		end
	end
end

-- ===========================================================================
-- B. 价目对账：文案念的数字 == GameConfig 实值
-- ===========================================================================
local PRICE_ROWS = {
	{ where = '宗祠 hint「1 两一人」', lit = '1 两一人', num = GC.RECRUIT_VILLAGER_COST, name = 'RECRUIT_VILLAGER_COST' },
	{ where = '宗祠 hint「置办【木锤】(3银)」', lit = '(3银) 派工匠', num = GC.ROLES.BUILDER.toolCost, name = 'ROLES.BUILDER.toolCost' },
	{ where = '校场 hint「【长枪】(3银)」', lit = '【长枪】(3银)', num = GC.ROLES.MILITIA.toolCost, name = 'ROLES.MILITIA.toolCost' },
	{ where = '校场 hint「【红绸拳谱】(6银)」', lit = '(6银)', num = GC.ROLES.KUNG_FU.toolCost, name = 'ROLES.KUNG_FU.toolCost' },
	{ where = '校场 hint「【弓】(1银)」', lit = '【弓】(1银)', num = GC.ROLES.ARCHER.toolCost, name = 'ROLES.ARCHER.toolCost' },
	{ where = '盐课司 hint「置办【盐铲】 (3白银)」', lit = '(3白银)', num = GC.ROLES.SALT_WORKER.toolCost, name = 'ROLES.SALT_WORKER.toolCost' },
	{ where = '码头 hint「花 2 两修桥」', lit = '花 2 两修桥', num = GC.PIER.REPAIR_SILVER, name = 'PIER.REPAIR_SILVER' },
}

local function sectionB()
	for i = 1, #PRICE_ROWS do
		local r = PRICE_ROWS[i]
		local at = has(F_CFG, r.lit)
		local spoken = tonumber(string.match(r.lit, '%d+'))
		check(at ~= nil, string.format('%s｜GameConfig.ts 里逐字搜到 %q（位置 %s）', r.where, r.lit, tostring(at)))
		check(spoken == r.num,
			string.format('%s｜文案数字 %s 与 GameConfig.%s 实值 %s 对账%s',
				r.where, tostring(spoken), r.name, tostring(r.num), spoken == r.num and '' or '  ⇒ 文案价与配置价不符'))
	end
	-- 单位口径：SILVER_NAME 是唯一口径，hint 里冒出「银 / 白银」就是三套说法并存
	local hintBlob = ''
	for i = 1, #HINT_IDS do
		hintBlob = hintBlob .. '|' .. LM[HINT_IDS[i]].interactHint
	end
	dump('12 处 interactHint 合订：%s', hintBlob)
	local nYin, nLiang = 0, 0
	for i = 1, #HINT_IDS do
		local h = LM[HINT_IDS[i]].interactHint
		if string.find(h, '银', 1, true) ~= nil then
			nYin = nYin + 1
		end
		if string.find(h, GC.SILVER_NAME, 1, true) ~= nil then
			nLiang = nLiang + 1
		end
	end
	check(nYin == 0,
		string.format('单位口径：念到「银」的 hint %d 条、念到「%s」的 %d 条，而 SILVER_NAME = %q ⇒ 不变量：hint 只用 %q（按钮一律是「%d两」样式）',
			nYin, GC.SILVER_NAME, nLiang, GC.SILVER_NAME, GC.SILVER_NAME, GC.ROLES.ARCHER.toolCost))
end

-- ===========================================================================
-- C. 关键状态有没有 HUD 出口（运行时实测 label 文本）
-- ===========================================================================
local function sectionC()
	local hud = RP.hud
	hud:relayout()
	-- 造一个非零现场，免得断言撞上 0/0 的巧合（值域纪律）
	gs.playerLevel = 3
	gs.playerXp = 17
	gs.silver = 45
	gs.food = 130
	local need = gs:xpToNext()
	dump('现场：Lv.%d xp=%d 下一级=%d（现算 thresholdOf(3)=%d）难度=%s 人口=%d/%d 银=%d',
		gs.playerLevel, gs.playerXp, need, thresholdOf(3), tostring(gs.difficulty),
		gs.populationCount, gs.maxPopulation, gs.silver)
	hud:update(0.016, nil, 0)

	check(hud.levelLabel.text == string.format('Lv.%d', gs.playerLevel),
		string.format('经验/等级出口：levelLabel 实测 %q（应 Lv.%d）', hud.levelLabel.text, gs.playerLevel))
	check(hud.xpLabel.text == string.format('%d/%d', gs.playerXp, need),
		string.format('经验出口：xpLabel 实测 %q（应 %d/%d）', hud.xpLabel.text, gs.playerXp, need))
	check(need == thresholdOf(3) and need > 0,
		string.format('经验口径对账：xpToNext() 实测 %d = 现算 round(base %g × growth %g^2) = %d',
			need, GC.PLAYER_XP.base, GC.PLAYER_XP.growth, thresholdOf(3)))
	local prof = difficultyProfile(gs.difficulty)
	check(hud.difficultyLabel.text == prof.name,
		string.format('难度出口：difficultyLabel 实测 %q = difficultyProfile(%s).name %q',
			hud.difficultyLabel.text, tostring(gs.difficulty), prof.name))
	check(hud.popLabel.text == string.format('%d/%d', gs.populationCount, gs.maxPopulation),
		string.format('民居容量/人口出口：popLabel 实测 %q（住房容量 %d、口粮可养 %d ⇒ 上限取小者 %d）',
			hud.popLabel.text, gs.housingCapacity, math.floor(gs.food / GC.FOOD_PER_PERSON), gs.maxPopulation))
	check(hud.silverLabel.text == string.format('%d %s', gs.silver, GC.SILVER_NAME),
		string.format('白银出口：silverLabel 实测 %q', hud.silverLabel.text))
	check(string.find(hud.statusLabel.text, '工:' .. tostring(gs.builderCount), 1, true) ~= nil,
		string.format('工匠是否在场出口（有）：statusLabel 实测含「工:%d」，全文 = %q', gs.builderCount, hud.statusLabel.text))

	-- 盐田开垦等级：不变量 = 顶栏随时看得见（它决定一趟出多少银）
	local list = collectTexts(hud.node, true, {})
	local nLand = countHit(list, '盐田') + countHit(list, '熟田') + countHit(list, '开垦')
	check(nLand > 0,
		string.format('盐田开垦等级出口：HUD 可见文本里念「盐田/熟田/开垦」的共 %d 条 ⇒ 无常驻出口（只有走到滩头，面板按钮才念「开垦 Lv.%d→%d」）',
			nLand, gs:landLevelOf('WEST_SALT_FLAT'), gs:landLevelOf('WEST_SALT_FLAT') + 1))
	check(has(F_HUD, 'saltLevels') ~= nil,
		string.format('死出口：GameState.saltLevels/paddyLevels 注释写着「HUD 展示」，而 HudLayer.ts 命中 = %s/%s ⇒ 那两个 getter 没有消费者',
			tostring(has(F_HUD, 'saltLevels')), tostring(has(F_HUD, 'paddyLevels'))))

	-- 陷阱磨损：不变量 = 磨坏了玩家在城里也看得见（他得知道要去重布）
	local nTrap = countHit(list, '鹿砦')
	check(nTrap > 0,
		string.format('陷阱磨损 HUD 出口：可见文本 %d 条里含「鹿砦」的 %d 条 ⇒ 无出口（磨损只写在滩头那行世界标签上）',
			#list, nTrap))
	check(has(F_HUD, '鹿砦') ~= nil or has(F_HUD, 'Trap') ~= nil,
		string.format('静态佐证：HudLayer.ts 里「鹿砦」命中 %s、「Trap」命中 %s ⇒ 陷阱状态根本没进 HUD 的数据面',
			tostring(has(F_HUD, '鹿砦')), tostring(has(F_HUD, 'Trap'))))

	-- 肉鸽层数：不变量 = 面关掉掉之后仍然看得见自己已经选了什麼
	local offer = {}
	for i = 1, GC.PLAYER_XP.choices do
		offer[i] = GC.ROGUE_CARDS[i].id
	end
	gs.rogueOffer = offer
	gs.rogueStacks = {}
	gs.rogueStacks[offer[1]] = 2
	hud:showRogueModal(offer, 1)
	local onList = collectTexts(hud.node, true, {})
	check(countHit(onList, '已叠') == GC.PLAYER_XP.choices,
		string.format('肉鸽层数出口（面开着）：含「已叠」的可见文本 %d 条 = PLAYER_XP.choices %d 张卡面（卡面本身是对的）',
			countHit(onList, '已叠'), GC.PLAYER_XP.choices))
	hud:hideRogueModal()
	local offList = collectTexts(hud.node, true, {})
	check(hud:rogueModalVisible() == false and countHit(offList, '已叠') > 0,
		string.format('肉鸽层数出口（面关掉）：modal=%s、含「已叠」的可见文本 %d 条 ⇒ 玩家平时看不见自己的 build，无法规划下一张卡',
			tostring(hud:rogueModalVisible()), countHit(offList, '已叠')))
	dump('关掉面后的可见文本（前 320 字）：%s', joinTexts(offList):sub(1, 320))
end

-- ===========================================================================
-- D. 盐田第三档「重布滩头鹿砦」：有实现、无出口（端到端裁决）
-- ===========================================================================
local function sectionD()
	local hud = RP.hud
	local slot = GC.TRAP.SLOTS[1]
	local trap = TM.trapById(slot.id)
	check(trap ~= nil, string.format('D 西滩鹿砦在册：trapById(%q) = %s（TRAP.SLOTS 共 %d 座、在册 %d 座）',
		slot.id, tostring(trap ~= nil), #GC.TRAP.SLOTS, TM.trapCount()))

	-- 先证明它「会磨坏」：一次 tick 塞进 durability 名斥候，磨损按人扣
	local foes = {}
	for i = 1, GC.TRAP.durability do
		foes[i] = mkEnemy(slot.x, 'W')
	end
	local s0 = trap.snapshot
	trap:tick(0.016, foes)
	local s1 = trap.snapshot
	dump('磨前 wear=%d/%d broken=%s → 磨后 wear=%d/%d broken=%s triggerCount=%d 状态字=%q',
		s0.wear, s0.durability, tostring(s0.broken), s1.wear, s1.durability, tostring(s1.broken),
		s1.triggerCount, trap.wearText)
	check(s1.wear == GC.TRAP.durability and s1.broken == true,
		string.format('D 磨损机制真在跑：%d 名斥候踩过后 wear=%d（应 %d）、broken=%s',
			#foes, s1.wear, GC.TRAP.durability, tostring(s1.broken)))
	check(string.find(trap.wearText, '鹿砦已废', 1, true) ~= nil
		and string.find(trap.wearText, tostring(GC.TRAP.rearmCost), 1, true) ~= nil,
		string.format('D 滩头那行标签念得出报废与重布价：实测 %q（含 rearmCost %d）—— 这是玩家**唯一**看得见的一句',
			trap.wearText, GC.TRAP.rearmCost))

	-- 走到西滩盐田跟前，看提示行念什么、面板给几颗
	RP.player.x = LM.WEST_SALT_FLAT.x
	RP.player.node.x = RP.player.x
	local lm = RP.player:findNearestLandmark()
	hud:update(0.016, lm, 0)
	local row, n = panelRow(hud)
	dump('站在西滩盐田（x=%d）：findNearestLandmark=%s 提示行=%q 面板 %d 颗 = [%s]',
		LM.WEST_SALT_FLAT.x, tostring(lm), hud.hintLabel.text, n, table.concat(row, ' | '))
	check(lm == 'WEST_SALT_FLAT', string.format('D 焦点已归还盐田地标（不再是炮台）：实测 %s', tostring(lm)))
	check(string.find(hud.hintLabel.text, '重布滩头鹿砦', 1, true) ~= nil,
		string.format('D 提示行**念了**第三档：实测 %q', hud.hintLabel.text))
	check(n == 3, string.format('D 面板应给 3 颗（文案念了三档），实测 %d 颗：[%s]', n, table.concat(row, ' | ')))
	local joined = ''
	for i = 1, n do
		joined = joined .. '|' .. row[i]
	end
	check(string.find(joined, '重布', 1, true) ~= nil,
		string.format('D 面板文字里必须有一颗念「重布」：实测 %q ⇒ 玩家读得到承诺、点不到兑现', joined))

	-- 正面证明代码档真能兑现：直接按面板**不会**发出的第 2 档驱动真的 handleInteract
	gs.silver = 60
	local cb = hud.callbacks
	cb:onInteract(2)
	cb:onInteract(2)
	local s2 = trap.snapshot
	dump('投银重布后：silver=%d wear=%d broken=%s 状态字=%q 捐银池=%d',
		gs.silver, s2.wear, tostring(s2.broken), trap.wearText, gs:donationOf('TRAP:' .. slot.id))
	check(s2.wear == 0 and s2.broken == false,
		string.format('D 代码档**有实现**：onInteract(2) 两次后 wear=%d broken=%s ⇒ 缺的不是机制，是出口',
			s2.wear, tostring(s2.broken)))
	check(gs.silver == 56,
		string.format('D 且真扣了银：60 → %d（rearmCost %d，SILVER_BAG %d ⇒ 两袋到位）',
			gs.silver, GC.TRAP.rearmCost, GC.SILVER_BAG))
end

-- ===========================================================================
-- E. 民居扩建：HouseFocus 从未被喂给 HUD（面板 + 解释双双不可见），而 [E] 照扣钱
-- ===========================================================================
local function sectionE()
	local hud = RP.hud
	-- 静态：消费端齐了，生产端没有人喂
	check(has(F_HUD, 'HouseFocus') ~= nil,
		string.format('E 消费端在位：HudLayer.ts 里 HouseFocus 命中 %s（interface + update 第 9 形参 + buildHouseButtons 都写好了）',
			tostring(has(F_HUD, 'HouseFocus'))))
	check(has(F_GSCENE, 'houseFocus') ~= nil,
		string.format('E 生产端缺失：GameScene.ts 里「houseFocus」命中 = %s ⇒ 三处 hud.update 调用点（含主循环那一处）都没传第 9 形参',
			tostring(has(F_GSCENE, 'houseFocus'))))

	-- 运行时：站到民居旁，面板与提示行到底说了什么
	gs.silver = difficultyProfile(gs.difficulty).initialSilver
	RP.player.x = gs.houses[1].x
	RP.player.node.x = RP.player.x
	local lm = RP.player:findNearestLandmark()
	hud:update(0.016, lm, 0)
	local row, n = panelRow(hud)
	dump('主角站到民居 %d（x=%d）：findNearestLandmark=%s 提示行=%q 面板 %d 颗 = [%s]',
		gs.houses[1].index, gs.houses[1].x, tostring(lm), hud.hintLabel.text, n, table.concat(row, ' | '))
	check(lm == nil,
		string.format('E 事实：民居不在 MAP_LANDMARKS 里 ⇒ 站到民居旁 findNearestLandmark() = %s（面板判不出焦点，只能靠第 9 形参）', tostring(lm)))
	check(n >= 1,
		string.format('E 不变量：站到民居旁至少要有一颗「投银扩建民居」按钮，实测 %d 颗：[%s]', n, table.concat(row, ' | ')))
	check(string.find(hud.hintLabel.text, '民居', 1, true) ~= nil,
		string.format('E 不变量：提示行要念出民居与容量收益，实测 %q（那句「投银…可多住 %d 人…不用工匠点头」只在 houseFocus 分支里拼）',
			hud.hintLabel.text, GC.HOUSE_CAPACITY_PER_LEVEL))

	-- 但按 [E] 照扣钱：开局落点 3388 距民居 3480 只有 92 ≤ interactRange 95
	RP.player.x = GC.PLAYER.startX
	RP.player.node.x = RP.player.x
	gs.silver = difficultyProfile(gs.difficulty).initialSilver
	local silver0 = gs.silver
	local cb = hud.callbacks
	for _ = 1, 5 do
		cb:onInteract(0)
	end
	local key = 'HOUSE:' .. tostring(gs.houses[1].index)
	local started = gs:hasProject('HOUSE_UPGRADE', key)
	dump('开局落点 startX=%d 距民居 %d = %d（interactRange %d）：按 [E] ×5 后 silver %d → %d，工程=%s 捐银池=%d',
		GC.PLAYER.startX, gs.houses[1].x, math.abs(gs.houses[1].x - GC.PLAYER.startX), GC.PLAYER.interactRange,
		silver0, gs.silver, tostring(started), gs:donationOf(key))
	check(math.abs(gs.houses[1].x - GC.PLAYER.startX) <= GC.PLAYER.interactRange,
		string.format('E 事实：开局就踩在民居交互点上（%d ≤ interactRange %d）⇒ [E] 是第一件会被试出来的事',
			math.abs(gs.houses[1].x - GC.PLAYER.startX), GC.PLAYER.interactRange))
	check(started and silver0 - gs.silver == GC.HOUSE_UPGRADE_COST_LV2,
		string.format('E 事实：盲按 [E] 真把钱花了、真起了工：silver %d → %d（扣 %d，= HOUSE_UPGRADE_COST_LV2 %d）、工程=%s',
			silver0, gs.silver, silver0 - gs.silver, GC.HOUSE_UPGRADE_COST_LV2, tostring(started)))

	-- 放闸只免「扣银闸」，不免「工期闸」
	check(gs.builderCount == 0,
		string.format('E 前提：场上工匠数 builderCount = %d（开局零工匠，正是放闸要救的那种局）', gs.builderCount))
	local proj = gs.projects[1]
	check(proj ~= nil, string.format('E 事实：projects %d 条，第一条 label = %q', #gs.projects, proj ~= nil and proj.label or ''))
	if proj ~= nil then
		local remain0 = proj.remain
		gs:tickProjects(3.0)
		check(proj.remain < remain0,
			string.format('E 不变量：民居既已豁免工匠闸，工期就该自己往前走；实测 tickProjects(3.0) 后 remain %g → %g（BUILD_STALL_WITHOUT_BUILDER 是全场口径、不看 requiresBuilder）⇒ 放闸只让玩家能扣钱【需拍板】',
				remain0, proj.remain))
		hud:update(0.016, nil, 0, 0, 0, '',
			infoOf({ { label = proj.label, pct = 1 - proj.remain / math.max(0.001, proj.total), workers = proj.workers } }, 0, 0, 0, 0, ''))
		check(string.find(hud.workLabel.text, '无匠停工', 1, true) ~= nil,
			string.format('E 唯一的诚实出口是这条施工行（有）：workLabel 实测 %q', hud.workLabel.text))
	end
	local minLevel = GC.HOUSE_SLOTS[1].level
	for i = 2, #GC.HOUSE_SLOTS do
		if GC.HOUSE_SLOTS[i].level < minLevel then
			minLevel = GC.HOUSE_SLOTS[i].level
		end
	end
	dump('开局民居最低等级 = %d ⇒ emptyLots 恒 0 ⇒ HUD 里「民居空地 N 处待投银起造」那一条永远不出现（死分支，非缺陷）', minLevel)
end

-- ===========================================================================
-- F. 首次遇到机制时有没有解释（结构性根因：description 字段零渲染）
-- ===========================================================================
local function sectionF()
	local ids = {
		'WEST_COAST', 'ANCESTRAL_HALL', 'WEST_PADDY', 'SALT_OFFICE', 'INNER_GATE', 'MAIN_WALL',
		'EAST_OUTER_GATE', 'EAST_GATE', 'EAST_PADDY', 'WEST_SALT_FLAT', 'EAST_SALT_FLAT',
		'EAST_COAST', 'WEST_PIER', 'EAST_PIER',
	}
	local roleIds = { 'IDLE', 'FARMER', 'SALT_WORKER', 'BUILDER', 'MILITIA', 'ARCHER', 'KUNG_FU' }
	local nLandmarkDesc = 0
	for i = 1, #ids do
		if LM[ids[i]].description ~= nil then
			nLandmarkDesc = nLandmarkDesc + 1
		end
	end
	local nDesc = nLandmarkDesc + #roleIds + 2 -- +2 = 两张难度档的 description
	local hits = {}
	for i = 1, #RENDER_FILES do
		local p = has(RENDER_FILES[i], 'description')
		if p ~= nil then
			hits[#hits + 1] = RENDER_FILES[i] .. '@' .. tostring(p)
		end
	end
	dump('配置里 description 条数 = 地标 %d + 职业 %d + 难度 2 = %d；渲染层命中名单 = [%s]',
		nLandmarkDesc, #roleIds, nDesc, table.concat(hits, ','))
	check(#hits > 0,
		string.format('F 结构性根因：%d 条 description（含盐田「开局已开垦」、弓手「入夜登垛口」、灶户「每趟6银」）在 12 个渲染层文件里只有 %d 处消费 ⇒ 一条都没落到屏幕上',
			nDesc, #hits))

	-- 肉鸽三选一：第一次被弹窗打断之前，玩家有没有地方能读到「经验从击杀来」
	local quoteIds = {
		'TITLE_SUBTITLE', 'DUSK_WARNING', 'CURFEW_WARNING', 'SALT_HAUL_LOST', 'SALT_HAUL_ARRIVED',
		'PROJECT_STARTED', 'SPRING_BLESSING', 'LOW_FOOD_WARNING', 'VICTORY_EPILOGUE', 'DEFEAT_EPILOGUE',
	}
	local nXpQuote = 0
	for i = 1, #quoteIds do
		local q = GC.HISTORICAL_QUOTES[quoteIds[i]]
		if q ~= nil and (string.find(q, '经验', 1, true) ~= nil or string.find(q, '境界', 1, true) ~= nil) then
			nXpQuote = nXpQuote + 1
		end
	end
	local ctlText = RP.hud.controlsLabel.text
	dump('HISTORICAL_QUOTES 念到「经验/境界」的条数 = %d / %d；常驻按键说明 = %q', nXpQuote, #quoteIds, ctlText)
	check(nXpQuote > 0 or string.find(ctlText, '经验', 1, true) ~= nil,
		string.format('F 肉鸽首次接触：常驻文案 %d 条里解释经验的 %d 条、按键说明含「经验」= %s ⇒ 玩家第一次被弹窗掐住打仗时才晓得有这回事',
			#quoteIds, nXpQuote, tostring(string.find(ctlText, '经验', 1, true) ~= nil)))

	-- 弓手上墙：唯一出口是族丁头顶那行「·上墙」
	check(has(F_VILLAGER, '·上墙') ~= nil,
		string.format('F 弓手上墙的世界出口（有）：Villager.ts 里「·上墙」位置 %s —— 但那是入夜之后才改的口',
			tostring(has(F_VILLAGER, '·上墙'))))
	local wallSay = 0
	if string.find(LM.MAIN_WALL.interactHint, '墙', 1, true) ~= nil then
		wallSay = wallSay + 1
	end
	if string.find(LM.MAIN_WALL.interactHint, '垛口', 1, true) ~= nil then
		wallSay = wallSay + 1
	end
	check(wallSay > 0,
		string.format('F 不变量：买弓那一刻就该告诉他「入夜自动登垛口」；校场 hint 实测 %q，念到墙/垛口 %d 次（ROLES.ARCHER.description 写了，可它零渲染）',
			LM.MAIN_WALL.interactHint, wallSay))

	-- 灶户脚程：盐田 subtitle 已更正，但「开局已开垦」说不出口
	check(string.find(LM.WEST_SALT_FLAT.subtitle, '盐田', 1, true) ~= nil,
		string.format('F 盐田 subtitle 实测 %q（第十九轮已从「荒地 · 待开垦」改过来，世界名牌上唯一的更正，有）',
			LM.WEST_SALT_FLAT.subtitle))
	local nReady = 0
	if string.find(LM.WEST_SALT_FLAT.interactHint, '已开垦', 1, true) ~= nil then
		nReady = nReady + 1
	end
	if string.find(LM.SALT_OFFICE.interactHint, '已开垦', 1, true) ~= nil then
		nReady = nReady + 1
	end
	check(nReady > 0,
		string.format('F 不变量：RECLAIM.START_LEVEL.WEST_SALT_FLAT = %d（开局已开垦）⇒ hint 该念出「已开垦、买铲就能立刻赚银」，实测念到 %d 次',
			GC.RECLAIM.START_LEVEL.WEST_SALT_FLAT, nReady))

	-- 滩头鹿砦：满血时一行字都没有
	local slot = GC.TRAP.SLOTS[1]
	local fresh = TM.trapById(slot.id)
	check(fresh ~= nil, string.format('F 满血鹿砦在场（x=%d）：trapById(%q) = %s', slot.x, slot.id, tostring(fresh ~= nil)))
	if fresh ~= nil then
		fresh:rearm()
		check(fresh.wearText ~= '',
			string.format('F 不变量：全新鹿砦也要自报家门（玩家怎么知道滩头那堆木头是自己家的？）；实测 wearText = %q', fresh.wearText))
	end
end

-- ===========================================================================
-- G. 隐藏档与死账
-- ===========================================================================
local function sectionG()
	-- 1) 隐藏键位 [L]
	check(has(F_GSCENE, 'KeyName.L') ~= nil,
		string.format('G 事实：[L] 也能出拳（GameScene.ts 命中位置 %s）', tostring(has(F_GSCENE, 'KeyName.L'))))
	local nL = 0
	if has(F_HUD, '[L]') ~= nil then
		nL = nL + 1
	end
	if has(F_CFG, '[L]') ~= nil then
		nL = nL + 1
	end
	check(nL > 0,
		string.format('G 不变量：能用 [L] 就得有地方告诉他；HudLayer.ts 与 GameConfig.ts 里「[L]」命中 %d 处 ⇒ 隐藏键位（技能键只写 [空格] 出拳）', nL))

	-- 2) 幽灵：按钮念「敌台」，而 TOWER_SLOTS 里已经没有敌台
	local ghostId = ''
	for i = 1, #GC.TOWER_SLOTS do
		if string.find(GC.TOWER_SLOTS[i].id, 'EAST_TOWER', 1, true) ~= nil then
			ghostId = GC.TOWER_SLOTS[i].id
		end
	end
	dump('TOWER_SLOTS 实测 %d 座：%s（第十二轮删箭塔、第十九轮撤两座盐田塔后的现状）',
		#GC.TOWER_SLOTS, GC.TOWER_SLOTS[1].id)
	check(has(F_HUD, '加固东门/敌台') == nil and ghostId == '',
		string.format('G 不变量：按钮不该再念「敌台」；HudLayer.ts「加固东门/敌台」命中 %s、TOWER_SLOTS 里的 EAST_TOWER = %q ⇒ 幽灵文案',
			tostring(has(F_HUD, '加固东门/敌台')), ghostId))

	-- 3) 隐藏档：内门第三档在炮台已架后悄悄变成「升级」
	local innerSlice = sliceOf(F_GSCENE, "landmark === 'INNER_GATE'", BRANCH_TAIL)
	local upAt = innerSlice ~= nil and string.find(innerSlice, "'TOWER_UPGRADE'", 1, true) or nil
	check(upAt ~= nil and string.find(LM.INNER_GATE.interactHint, '升级', 1, true) ~= nil,
		string.format('G 不变量：hint 要念全（实测念「升级」= %s）；而内门分支切片里另有 TOWER_UPGRADE（位置 %s）⇒ 炮架好之后那一档自己变成了升级档',
			tostring(string.find(LM.INNER_GATE.interactHint, '升级', 1, true) ~= nil), tostring(upAt)))

	-- 4) 死账：两头海岸的 hint / 面板 / toast 全都到不了
	check(has(F_PLAYER, "key === 'WEST_COAST'") == nil,
		string.format('G 不变量：既然给两头海岸写了 hint 与面板分支，findNearestLandmark 就不该跳过它们；Player.ts 命中 %s ⇒ 三处全是死代码',
			tostring(has(F_PLAYER, "key === 'WEST_COAST'"))))
	dump('两头海岸 hint 实测：%q / %q；HudLayer「东西登岸滩头」%s；GameScene 海岸分支 %s',
		LM.WEST_COAST.interactHint, LM.EAST_COAST.interactHint,
		tostring(has(F_HUD, '东西登岸滩头')), tostring(has(F_GSCENE, "landmark === 'EAST_COAST'")))

	-- 5) 死账：外门「已毁」那句永不触发（outerGateHp 零处扣减）
	check(has(F_ENEMY, 'gs.outerGateHp') ~= nil,
		string.format('G 不变量：文案说「贼兵得先砸开大门」，Enemy.ts 就得真去砸；命中 %s ⇒「外门已毁，需由筑城工匠修复」是永不兑现的一句（既有账，_probe_assetcov 的 PROMISE 层同判）',
			tostring(has(F_ENEMY, 'gs.outerGateHp'))))

	-- 6) 死账：唯一念出「每趟多少银」的那句在不可达的兜底分支里，而且数字少报一半
	local saltSlice = sliceOf(F_GSCENE, "landmark === 'WEST_SALT_FLAT'", BRANCH_TAIL)
	local nGuard = 0
	for i = 0, 2 do
		if saltSlice ~= nil and string.find(saltSlice, 'optionIndex === ' .. tostring(i), 1, true) ~= nil then
			nGuard = nGuard + 1
		end
	end
	local trip = GC.SALT_FETCH.tripSilver
	local startLv = GC.RECLAIM.START_LEVEL.WEST_SALT_FLAT
	local lv1 = trip + startLv * GC.RECLAIM.SALT_YIELD_PER_LEVEL
	dump('盐田分支 early-return 守卫 %d 道（0/1/2）⇒ 其后那句兜底 toast 不可达；tripSilver=%d、实际 lv%d 一趟=%d',
		nGuard, trip, startLv, lv1)
	check(trip == lv1,
		string.format('G 不变量：玩家能读到的「每趟 X 银」必须等于实值；那句兜底念 tripSilver = %d 两，实际 = tripSilver + 级数×%d = %d 两（开局 lv%d）⇒ 既不可达、又少报一半',
			trip, GC.RECLAIM.SALT_YIELD_PER_LEVEL, lv1, startLv))
	check(has(F_VILLAGER, 'tripSilver + level * GameConfig.RECLAIM.SALT_YIELD_PER_LEVEL') ~= nil,
		string.format('G 兑现处对账（有）：Villager.ts 的结算式命中位置 %s',
			tostring(has(F_VILLAGER, 'tripSilver + level * GameConfig.RECLAIM.SALT_YIELD_PER_LEVEL'))))
	-- ⚠ 配置表拼出来的字段在静态检查里推不出 string ⇒ 4 参 string.find 被判「形参不符」，
	--   先 tostring 收窄成明确 string 再走 plain 匹配（既有探针同款处理）
	local saltDescText = tostring(GC.ROLES.SALT_WORKER.description)
	local saltDescAt = string.find(saltDescText, '每趟6银', 1, true)
	check(saltDescAt == nil,
		string.format('G 而 ROLES.SALT_WORKER.description 仍写「每趟6银」（零渲染，所以玩家看不见；一改渲染立刻就是假账）：命中 %s',
			tostring(saltDescAt)))
end

-- ===========================================================================
-- H. 操作指引一致性
-- ===========================================================================
local function sectionH()
	local hud = RP.hud
	hud:update(0.016, nil, 0)
	local ctl = hud.controlsLabel.text
	dump('常驻按键说明实测：%q', ctl)
	local keys = { '[E]', '[J]', '[K]' }
	for i = 1, #keys do
		check(string.find(ctl, keys[i], 1, true) ~= nil,
			string.format('H 按键说明念到 %s（有）：实测 %q', keys[i], ctl))
	end
	check(string.find(ctl, '[空格]', 1, true) ~= nil,
		string.format('H 不变量：技能键上有「[空格] 出拳」，按键说明就该念它；实测 %q ⇒ 漏了', ctl))
	check(string.find(ctl, '[F]', 1, true) ~= nil,
		string.format('H 不变量：技能键上有「[F] 撒银」，按键说明就该念它；实测 %q ⇒ 漏了', ctl))
	check(string.find(ctl, '十八号包干', 1, true) == nil,
		string.format('H 不变量：按键说明不该用只有《史料图鉴》里才解释的历史术语指代 [E]；实测 %q ⇒ 新手读不懂「十八号包干交互」', ctl))

	-- 同一道门三套称呼
	local eastHint = LM.EAST_GATE.interactHint
	check(string.find(eastHint, '内门', 1, true) == nil or has(F_HUD, '开关东门') == nil,
		string.format('H 不变量：一道门一种叫法；hint = %q（称「内门」）而按钮逐字是「开关东门」、statusLabel 又叫它「东门瓮城」⇒ 三种说法', eastHint))

	-- 盐田第二档：hint 念「升级」、按钮念「开垦」
	check(has(F_HUD, "'投银升级盐田'") ~= nil or string.find(LM.WEST_SALT_FLAT.interactHint, '开垦', 1, true) ~= nil,
		string.format('H 不变量：档位措辞一致；hint = %q 念「投银升级盐田」，按钮模板却是「开垦 Lv.→」（水田盐田共用一颗按钮文案）',
			LM.WEST_SALT_FLAT.interactHint))

	-- 遗留图标（上轮账，只做静态复核，落位余量由 _probe_uicons.lua 的 TRIPWIRE 裁决）
	dump('遗留无家图标：HudLayer.ts 里 icon_op_attack 命中 %s、icon_role_farmer 命中 %s（两张仍无诚实挂点）',
		tostring(has(F_HUD, 'icon_op_attack')), tostring(has(F_HUD, 'icon_role_farmer')))

	-- 标题面难度：数字必须真念出来（纯函数出口，不必建场景）
	local prof = difficultyProfile(gs.difficulty)
	local sumText = TSMod.titleDifficultySummaryText(gs.difficulty)
	dump('标题面「本局口径」实测：%q（profile 起手银 %d / 白昼 %d 秒）', sumText, prof.initialSilver, prof.dayDuration)
	check(string.find(sumText, tostring(prof.initialSilver), 1, true) ~= nil
		and string.find(sumText, tostring(prof.dayDuration), 1, true) ~= nil,
		string.format('H 难度两根旋钮在标题面念得出数字（有）：%q', sumText))
	dump('但这句只在 TITLE 出现（HudLayer.ts 命中 %s）⇒ 局内顶栏只剩档名 %q，本局口径要回主菜单才看得见',
		tostring(has(F_HUD, 'titleDifficultySummaryText')), prof.name)
end

-- ===========================================================================
-- I. 文档漂移（断言写成「文档应已同步」：docs 修好即转绿，只报不改）
-- ===========================================================================
local function sectionI()
	local mapDoc = SRC[F_DOCS_MAP]
	local artDoc = SRC[F_DOCS_ART]
	local todoDoc = SRC[F_DOCS_TODO]
	check(mapDoc ~= nil and artDoc ~= nil and todoDoc ~= nil,
		string.format('I 三份文档都读到了（地图改版 %s / 素材清单 %s / 待补清单 %s）',
			tostring(mapDoc ~= nil), tostring(artDoc ~= nil), tostring(todoDoc ~= nil)))
	if mapDoc ~= nil then
		local p = string.find(mapDoc, '远景层不再画山', 1, true)
		dump('漂移①：%s 里「远景层不再画山」位置 %s；磁盘事实：Assets.ts 已登记 daluo_mountain（%s）、Trap 之外的主峰挂载在 farLayer',
			F_DOCS_MAP, tostring(p), tostring(has(F_ASSETS, 'daluo_mountain')))
		check(p == nil,
			string.format('I 不变量：文档不该再写「远景层不再画山」（位置 %s）—— 磁盘已把大罗山主峰挂进 farLayer（tag bg_daluo_peak）', tostring(p)))
	end
	if artDoc ~= nil then
		local h = string.find(artDoc, 'b09_daluo_mountain', 1, true)
		local rowText = h ~= nil and string.sub(artDoc, h, math.min(#artDoc, h + 200)) or ''
		local nl = string.find(rowText, '\n', 1, true)
		local oneRow = nl ~= nil and string.sub(rowText, 1, nl - 1) or rowText
		check(string.find(oneRow, '已停用', 1, true) == nil,
			string.format('I 不变量：b09_daluo_mountain 已登记并使用，该行不该再标「已停用」；该行实测 = %q', oneRow))
	end
	if todoDoc ~= nil then
		local pTrap = string.find(todoDoc, '鹿砦', 1, true)
		check(pTrap ~= nil,
			string.format('I 不变量：本轮新增的**零素材**陷阱（程序化 DrawNode 画法）必须进缺口总表；%s 里搜「鹿砦」= %s',
				F_DOCS_TODO, tostring(pTrap)))
		local pStale = string.find(todoDoc, '弓手全套零图', 1, true)
		check(pStale == nil,
			string.format('I 不变量：弓手族图已到货并验真，%s 不该再把「弓手全套零图」列为最痛的一条（位置 %s）',
				F_DOCS_TODO, tostring(pStale)))
		local pUnreg = string.find(todoDoc, '真正的未登记上盘图', 1, true)
		check(pUnreg == nil,
			string.format('I 不变量：b09 已登记 ⇒「真正的未登记上盘图只有 1 张」这句已过期（%s 位置 %s）',
				F_DOCS_TODO, tostring(pUnreg)))
	end
	check(has(F_TRAP, 'DrawNode') ~= nil and has(F_ASSETS, 'trap') == nil,
		string.format('I 佐证：Trap.ts 用 DrawNode 程序化画法（位置 %s），Assets.ts 里「trap」命中 %s ⇒ 零素材是真的，该进清单',
			tostring(has(F_TRAP, 'DrawNode')), tostring(has(F_ASSETS, 'trap'))))
end

-- ===========================================================================
-- 跑段（串行、每段落盘）
-- ===========================================================================
runSection(sectionA0, 'A0 取证台')
runSection(sectionA, 'A 承诺-兑现')
runSection(sectionB, 'B 价目对账')
runSection(sectionC, 'C 状态出口')
runSection(sectionD, 'D 鹿砦第三档')
runSection(sectionE, 'E 民居扩建')
runSection(sectionF, 'F 首次接触解释')
runSection(sectionG, 'G 隐藏档与死账')
runSection(sectionH, 'H 指引一致性')
runSection(sectionI, 'I 文档漂移')

lines[#lines + 1] = string.format('SUMMARY asserts=%d fails=%d', total, fails)
lines[#lines + 1] = (fails == 0 and 'PASSED' or ('FAILED ' .. tostring(fails)))
Content:save(marker, table.concat(lines, '\n') .. '\n')
print(string.format('onboard probe: asserts=%d fails=%d marker=%s', total, fails, tostring(marker)))

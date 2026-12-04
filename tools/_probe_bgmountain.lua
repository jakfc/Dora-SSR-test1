-- 远景主峰（大帽山 assets/bg/b09_daluo_mountain.png）落位回归探针。
--
-- 「美术到货后补接线」这类改动，静态编译只能证明它跑得起来，证明不了它摆在正确的地方。
-- 这个探针把四件事拆成数字：
--   A. 接线：ART 登记口径（只给 w、ax:0/ay:0 ⇒ artAt 的 (x,y) 是显示矩形左下角）+ 贴图在盘
--      + 活场景树里真的有一座带锚点 tag 的峰节点；
--   B. 落位：底沿 / 顶沿 / 显示宽高全部由节点树逐层累加实测，再与 artSize 对账
--      （配置说 160×380，渲染就必须是 160×380，差 0.5 单位就算漂移）；
--   C. 构图区间：峰顶必须露在屋影顶之上、雾带顶之下，水平覆盖必须落在堡内地标区间里；
--   D. 视差：主峰与 horizon 同层同系数（0.25），比中景（0.55）与主战场（1.0）都慢。
--
-- 断言纪律（本仓库连踩四轮之后定下的，一条都不许退）：
--   ① 值域本身写进断言（峰顶 < 雾带顶、可见比例 ≥ 0.6、|Δx| > 1），不写裸 > 0；
--   ② 实测数字进文案，出错时一眼看得出偏了多少；
--   ③ 加「等于配置常量（容差）」把 Assets.ts / GameConfig 与渲染对账；
--   ④ 动画/运动类必须加一条「半程已在动、方向一致」—— 只断言「两端 Δ 相等」在相机
--      根本没动时是假绿（Δ 两边都是 0）；
--   ⑤ 引用相等/不相等一律不写：层归属、画序、跨帧同一节点全部用「节点路径字符串」比较
--      （路径从 Director.entry 往下逐级编号，稳定、可打印、可跨帧对齐）。
--
-- ⚠ 三处镜像值必须与 GameScene / Assets.ts 同步；不同步时对应断言会当场爆，而不是默默错量：
--   1) FOG_RAISE = 420 —— GameScene 战争迷雾段的局部常量 FOG_TOP = GROUND_Y + 420；
--   2) FAR_COEF 0.25 / MID_COEF 0.55 —— GameScene 每帧滚动段里的字面量；
--   3) CANVAS_ASPECT = 160/380 —— b09_daluo_mountain 的画布比（1x 160×380、@2x 320×760，
--      本轮 read_file 的 PNG 头实测）。重出图改了画布比，这条要和 Assets.ts 的 w 一起改。
-- 锚点 tag 'bg_daluo_peak' 由 GameScene 挂载主峰时写入，是本探针唯一的节点锚。
--
-- 运行：build . 之后 enterEntryAsync({fileName = "tools/_probe_bgmountain.lua"})，
-- 轮询 .agent/test-results/bgmountain.txt，读完 stopEntry()。

local GC = require('src.config.GameConfig')
local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path
local SM = require('src.scenes.SceneManager')
local SCR = require('src.config.Screen')
local Assets = require('src.config.Assets')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')
local GS = require('src.config.GameState')

local GameConfig = GC.GameConfig
local SceneManager = SM.SceneManager
local Screen = SCR.Screen
local artSize = Assets.artSize
local artReady = Assets.artReady
local ART = Assets.ART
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
local projectRoot = searchPaths ~= nil and searchPaths[1] or Content.writablePath
local resultDir = Path(projectRoot, '.agent', 'test-results')
if not Content:exist(resultDir) then
	Content:mkdir(resultDir)
end
local marker = Path(resultDir, 'bgmountain.txt')

local lines = {}
local fails = 0
local checks = 0

local function check(ok, msg)
	checks = checks + 1
	if ok then
		lines[#lines + 1] = 'PASS ' .. msg
	else
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
	return ok
end

-- ---- 镜像常量（见文件头）----
local PEAK_ID = 'daluo_mountain'
local PEAK_PATH = 'assets/bg/b09_daluo_mountain.png'
local PEAK_TAG = 'bg_daluo_peak'
local FOG_RAISE = 420
local FAR_COEF = 0.25
local MID_COEF = 0.55
local CANVAS_ASPECT = 160 / 380

-- ---- 全树累加：一次快照给出 path -> 矩形 的表与每父节点的子节点数 ----
-- 累加口径与 tools/_probe_gategeom.lua 一致：子节点的局部原点 = 父节点矩形的左下角，
-- 再扣掉锚点带来的偏移（anchor 乘实际尺寸，含节点缩放）。
local function snapshot()
	local list = {}
	local byPath = {}
	local childCount = {}
	local function walk(n, ox, oy, depth, ppath, parentPath)
		local p = n.position
		local sz = n.size
		local a = n.anchor
		local sx = n.scaleX
		local sy = n.scaleY
		local blx = ox + p.x - a.x * sz.width * sx
		local bly = oy + p.y - a.y * sz.height * sy
		local ew = sz.width * sx
		local eh = sz.height * sy
		local rec = {
			path = ppath, parent = parentPath, d = depth,
			tag = n.tag ~= nil and n.tag or '',
			l = blx, r = blx + ew, b = bly, t = bly + eh,
			w = ew < 0 and -ew or ew,
			h = eh < 0 and -eh or eh,
			x = p.x, y = p.y,
			vis = n.visible, opa = n.opacity,
		}
		list[#list + 1] = rec
		byPath[ppath] = rec
		local c = childCount[parentPath]
		childCount[parentPath] = (c ~= nil and c or 0) + 1
		local cs = n.children
		if cs ~= nil then
			for ci = 1, #cs do
				walk(cs[ci], blx, bly, depth + 1, ppath .. '/' .. ci, ppath)
			end
		end
	end
	walk(Director.entry, 0, 0, 0, 'E', '-')
	return { list = list, byPath = byPath, childCount = childCount }
end

local function parentOf(p)
	-- 用 match 取「最后一个 / 之前的整段」，避开数值 for 循环变量（number）
	-- 赋给整数初值局部（integer）的类型冲突。
	-- ⚠ 捕获写成 '(.*)/'：贪婪的 .* 会回溯到「最后一个 /」之前，所以返回的就是父路径本体
	--    （'E/1/5' -> 'E/1'），不带头尾斜杠；若写成 '.*()/' 返回的是位置数字，两者不能混。
	local head = string.match(p, '(.*)/')
	if head == nil then
		return '-'
	end
	return head
end

-- 路径最后一段（同一父节点下的第几个孩子）＝ 画序：数字小者先 addChild、画在更后面
local function segNum(p)
	local pp = parentOf(p)
	return tonumber(string.sub(p, #pp + 2)) or 0
end

local function abs(v)
	return v < 0 and -v or v
end

-- ================= 分析 =================
local function analyse(sa, sm, sb)
	local list = sb.list
	local byPath = sb.byPath
	local childCount = sb.childCount
	local GY = GameConfig.GROUND_Y
	local LM = GameConfig.MAP_LANDMARKS
	local fogTop = GY + FOG_RAISE

	lines[#lines + 1] = string.format(
		'BGMOUNTAIN view %dx%d  可视世界 %.1fx%.1f  offsetX %.1f  GROUND_Y %.1f  雾带顶 %.1f',
		View.size.width, View.size.height, Screen.width, Screen.height,
		Screen.offsetX, GY, fogTop)
	lines[#lines + 1] = string.format(
		'堡内地标：INNER_GATE %.0f / ANCESTRAL_HALL %.0f / MAIN_WALL %.0f / EAST_GATE %.0f  ⇒ 门间中点 %.1f',
		LM.INNER_GATE.x, LM.ANCESTRAL_HALL.x, LM.MAIN_WALL.x, LM.EAST_GATE.x,
		(LM.INNER_GATE.x + LM.EAST_GATE.x) / 2)

	-- ---- A. 接线：登记口径 + 素材在盘 ----
	lines[#lines + 1] = '=== A. 接线与登记口径 ==='
	check(artReady(PEAK_ID), string.format("artReady('%s')：贴图可加载", PEAK_ID))
	check(Content:exist(Path(projectRoot, PEAK_PATH)), '磁盘文件存在 ' .. PEAK_PATH)
	local spec = ART[PEAK_ID]
	check(spec ~= nil, 'ART 表里有 daluo_mountain 条目')
	if spec == nil then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL 登记缺失：B/C/D 组断言无法进行'
		return
	end
	-- 只给 w：显示高必须由宽高比推得，而不是被 h 钉死（钉死就会拉伸山体）
	check(spec.w ~= nil and spec.h == nil, string.format(
		'登记只给 w（实测 w=%s h=%s）⇒ 显示高按画布比推', tostring(spec.w), tostring(spec.h)))
	-- ax:0 / ay:0 是「artAt 的 (x,y) = 显示矩形左下角」这条契约的前提
	check(spec.ax == 0 and spec.ay == 0, string.format(
		'锚点 ax=%s ay=%s 必须都是 0，否则落位口径不是左下角', tostring(spec.ax), tostring(spec.ay)))

	local sz = artSize(PEAK_ID)
	check(sz ~= nil, 'artSize 返回显示尺寸')
	if sz == nil then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL artSize 为空：B/C/D 组断言无法进行'
		return
	end
	lines[#lines + 1] = string.format('artSize 实测：w %.2f  h %.2f  宽高比 %.5f',
		sz.width, sz.height, sz.width / sz.height)
	check(abs(sz.width / sz.height - CANVAS_ASPECT) <= 0.005, string.format(
		'显示宽高比 %.5f 与画布比 %.5f（160×380）一致，差 %.5f',
		sz.width / sz.height, CANVAS_ASPECT, abs(sz.width / sz.height - CANVAS_ASPECT)))
	-- 与 Assets.ts 的 w:160 对账：改 w 必须连同峰顶区间断言与这条一起改，否则当场爆
	check(abs(sz.width - 160) <= 0.5 and abs(sz.height - 380) <= 0.5, string.format(
		'登记尺寸对账：实测 %.1f×%.1f，期望 160×380（Assets.ts 的 w 与画布比）', sz.width, sz.height))

	-- ---- B. 活场景挂载 ----
	lines[#lines + 1] = '=== B. 活场景节点 ==='
	local peaks = {}
	for i = 1, #list do
		if list[i].tag == PEAK_TAG then
			peaks[#peaks + 1] = list[i]
		end
	end
	check(#peaks == 1, string.format(
		'带 %s 锚点的主峰节点 %d 座（Assets.ts 注明「只摆一座」；要加副本请连同那条注释与这条断言一起改）',
		PEAK_TAG, #peaks))
	if #peaks == 0 then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL 主峰不在活场景树里：B/C/D 组断言全部无法进行'
		return
	end
	local peak = peaks[1]
	local farPath = peak.parent
	local scenePath = parentOf(farPath)
	local rootPath = parentOf(scenePath)
	local rootRec = byPath[rootPath]
	local farRec = byPath[farPath]
	check(rootRec ~= nil and farRec ~= nil, string.format(
		'祖先链可解析：farLayer 路径 %s，场景 %s，根 %s', farPath, scenePath, rootPath))
	if rootRec == nil or farRec == nil then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL 祖先链断裂：后续断言无法进行'
		return
	end
	local farKids = childCount[farPath] or 0
	check(farKids > 0, string.format('farLayer(%s) 子节点数 %d > 0', farPath, farKids))

	-- horizon / mid_houses 同为 1280×160，靠「父节点路径」区分两层（字符串值比较，非引用比较）
	local hz = artSize('horizon')
	local mh = artSize('mid_houses')
	check(hz ~= nil and mh ~= nil, 'horizon 与 mid_houses 的 artSize 可读（屋影顶的基准）')
	local farTiles = {}
	local midTiles = {}
	for i = 1, #list do
		local rec = list[i]
		-- 同尺寸判别再加两道：自身 y 必须落在地平线（artAt 的 y），父节点必须是场景的直接孩子
		-- （HUD 里也可能出现 1280×160 的底板，不设这道就会被误当成屋影层）
		if hz ~= nil and abs(rec.w - hz.width) < 1 and abs(rec.h - hz.height) < 1
			and abs(rec.y - GY) < 0.5 and parentOf(rec.parent) == scenePath then
			if rec.parent == farPath then
				farTiles[#farTiles + 1] = rec
			else
				midTiles[#midTiles + 1] = rec
			end
		end
	end
	check(#farTiles >= 1, string.format('同一父节点下还有 %d 块 horizon 平铺 ⇒ 主峰确实落在远景层', #farTiles))
	check(#midTiles >= 1, string.format('屋影平铺块 %d 块（mid_houses）', #midTiles))
	if #farTiles == 0 or #midTiles == 0 or hz == nil or mh == nil then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL 参照层缺失：画序与视差对比无法进行'
		return
	end

	local midPath = midTiles[1].parent
	check(midPath ~= farPath, string.format('主峰父层 %s 与屋影父层 %s 不是同一层', farPath, midPath))
	local farIdx = segNum(farPath)
	local midIdx = segNum(midPath)
	check(farIdx < midIdx, string.format(
		'画序：远景层第 %d 个子节点 < 中景层第 %d ⇒ farLayer 先 addChild，主峰永远在屋影背后',
		farIdx, midIdx))
	local peakIdx = segNum(peak.path)
	local maxTileIdx = 0.0
	for i = 1, #farTiles do
		local s = segNum(farTiles[i].path)
		if s > maxTileIdx then
			maxTileIdx = s
		end
	end
	check(peakIdx > maxTileIdx, string.format(
		'远景层内画序：主峰第 %d 个孩子 > 最右 horizon 块第 %d ⇒ 峰不被地平线剪影盖住',
		peakIdx, maxTileIdx))
	check(peak.vis == true, string.format('主峰节点 visible = %s', tostring(peak.vis)))
	-- 值域本身写进断言：不透明必须在 (0,1]，写成 > 0 会把被钳成 1.0 的配置错当成通过
	check(peak.opa ~= nil and peak.opa > 0 and peak.opa <= 1.0, string.format(
		'主峰 opacity 实测 %s，必须落在 (0, 1] 值域内', tostring(peak.opa)))

	-- ---- C. 落位实测（换算回「地图坐标」：减掉所在层的镜头平移）----
	lines[#lines + 1] = '=== C. 落位实测（地图坐标 = 累加坐标 - 层偏移）==='
	local mapL = peak.l - farRec.l
	local mapR = mapL + peak.w
	local mapB = peak.b - rootRec.b
	local mapT = mapB + peak.h
	local centerX = mapL + peak.w / 2
	lines[#lines + 1] = string.format(
		'主峰实测：左 %.2f 右 %.2f 底 %.2f 顶 %.2f 宽 %.2f 高 %.2f 心 x %.2f（层平移 farLayer.x = %.2f）',
		mapL, mapR, mapB, mapT, peak.w, peak.h, centerX, farRec.l - rootRec.l)
	check(abs(mapB - GY) <= 0.5, string.format(
		'底沿实测 %.2f，必须钉在地平线 GROUND_Y %.1f（差 %.2f）', mapB, GY, mapB - GY))
	check(abs(mapT - (GY + peak.h)) <= 0.5, string.format(
		'顶沿实测 %.2f = 底沿 %.2f + 显示高 %.2f', mapT, mapB, peak.h))
	check(abs(peak.w - sz.width) <= 0.5 and abs(peak.h - sz.height) <= 0.5, string.format(
		'渲染 vs 登记：节点 %.2f×%.2f，artSize %.2f×%.2f（差 %.2f / %.2f）',
		peak.w, peak.h, sz.width, sz.height, peak.w - sz.width, peak.h - sz.height))
	check(abs(peak.w / peak.h - CANVAS_ASPECT) <= 0.005, string.format(
		'节点实测宽高比 %.5f（宽 %.2f / 高 %.2f）与画布比 %.5f 一致 ⇒ 山体没被拉扁',
		peak.w / peak.h, peak.w, peak.h, CANVAS_ASPECT))

	local houseTop = GY + mh.height
	check(mapT > houseTop, string.format(
		'峰顶 %.2f 必须在屋影顶 %.2f 之上（高出 %.2f），否则主峰被村舍整块吃掉',
		mapT, houseTop, mapT - houseTop))
	check(mapT - houseTop >= 40, string.format(
		'峰顶露出屋影 %.2f 单位（≥ 40 才算「抬头就看得见一座山」，不是刚冒个尖）', mapT - houseTop))
	check(mapT < fogTop, string.format(
		'峰顶 %.2f 必须在雾带顶 %.2f 之下（低 %.2f），否则未探索区会看到山尖穿出雾层',
		mapT, fogTop, fogTop - mapT))
	check(fogTop - mapT >= 8, string.format(
		'峰顶离雾带顶还有 %.2f 单位余量（≥ 8），不是贴着雾皮', fogTop - mapT))

	-- 镜头裁切：可视区高度随窗口比例变（超宽屏只剩 CAMERA_VIEW_HEIGHT/WORLD_ZOOM 那一截），
	-- 所以这里不断言「必须整峰可见」，只断言「可见部分不少于一半强」，并把余量打成数字。
	local visibleTop = Screen.height
	local shown = (mapT < visibleTop and mapT or visibleTop) - mapB
	local frac = shown / (mapT - mapB)
	lines[#lines + 1] = string.format(
		'可视世界高 %.2f ⇒ 可视顶 %.2f，峰顶 %.2f（余量 %.2f），纵向可见 %.2f/%.2f = %.3f',
		Screen.height, visibleTop, mapT, visibleTop - mapT, shown, mapT - mapB, frac)
	check(frac >= 0.6, string.format(
		'主峰纵向可见比例 %.3f（≥ 0.6）：被镜头裁掉大半就等于没接', frac))

	-- 水平覆盖：全部从 MAP_LANDMARKS 反推，不写魔法数
	local gateMid = (LM.INNER_GATE.x + LM.EAST_GATE.x) / 2
	check(abs(centerX - gateMid) <= 0.5, string.format(
		'峰心 x 实测 %.2f = 两道门中点 (%.0f + %.0f)/2 = %.2f（差 %.2f）',
		centerX, LM.INNER_GATE.x, LM.EAST_GATE.x, gateMid, centerX - gateMid))
	check(mapL >= LM.INNER_GATE.x and mapR <= LM.EAST_GATE.x, string.format(
		'整峰横跨 %.2f..%.2f，落在堡内地标区间 %d..%d 之内（西起内城水门、东至东门内门）',
		mapL, mapR, LM.INNER_GATE.x, LM.EAST_GATE.x))
	check(centerX >= LM.ANCESTRAL_HALL.x and centerX <= LM.MAIN_WALL.x, string.format(
		'峰心 %.2f 落在宗祠 %d 与主城墙 %d 之间 ⇒ 堡后一眼认出',
		centerX, LM.ANCESTRAL_HALL.x, LM.MAIN_WALL.x))
	lines[#lines + 1] = string.format(
		'覆盖区间核对：峰心 %.2f vs 宗祠 %d / 主城墙 %d / 两道门 %d..%d',
		centerX, LM.ANCESTRAL_HALL.x, LM.MAIN_WALL.x, LM.INNER_GATE.x, LM.EAST_GATE.x)

	-- 同层参照：horizon 也必须落在同一条基线上，否则「主峰底沿 = GROUND_Y」就是孤证
	local tile = farTiles[1]
	local tileMapB = tile.b - rootRec.b
	check(abs(tileMapB - GY) <= 0.5, string.format(
		'horizon 块底沿实测 %.2f，与主峰同一条地平线 %.1f（差 %.2f）', tileMapB, GY, tileMapB - GY))

	-- ---- D. 视差同步 ----
	lines[#lines + 1] = '=== D. 视差（三帧采样：起步 / 半程 / 收敛）==='
	local peakA = sa.byPath[peak.path]
	local peakM = sm.byPath[peak.path]
	local farA = sa.byPath[farPath]
	local tileA = sa.byPath[tile.path]
	-- midPath 直接用 B 组已经定好的屋影层路径；这里不能再写 tile.parent（那就是远景层自己）
	local midA = sa.byPath[midPath]
	check(peakA ~= nil and peakM ~= nil and farA ~= nil and tileA ~= nil,
		'三次采样里同一批节点路径都对得上（结构未变）')
	if peakA == nil or peakM == nil or farA == nil or tileA == nil then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL 采样对不上路径：视差断言无法进行'
		return
	end

	-- 主战场层 = 场景孩子里位移最大的那一层（系数 1.0，数据驱动而不是靠 tag）
	local worldD = 0.0
	local worldPath = ''
	for i = 1, #list do
		local rec = list[i]
		if rec.parent == scenePath then
			local ra = sa.byPath[rec.path]
			if ra ~= nil then
				local d = rec.l - ra.l
				if abs(d) > abs(worldD) then
					worldD = d
					worldPath = rec.path
				end
			end
		end
	end
	local farD = farRec.l - farA.l
	local midD = (byPath[midPath] ~= nil and midA ~= nil) and (byPath[midPath].l - midA.l) or 0
	local peakD = peak.l - peakA.l
	local tileD = tile.l - tileA.l
	local peakDm = peakM ~= nil and (peakM.l - peakA.l) or 0
	local peakDb = peakM ~= nil and (peak.l - peakM.l) or 0
	lines[#lines + 1] = string.format(
		'位移：主峰 %.2f / horizon 块 %.2f / 远景层 %.2f / 中景层 %.2f / 主战场层(%s) %.2f',
		peakD, tileD, farD, midD, worldPath, worldD)
	-- ④ 半程已在动 + 值域断言：相机必须真的在滚，否则「Δ 相等」是 0 == 0 的假绿
	check(abs(peakD) > 1, string.format(
		'起步到收敛，主峰屏幕 x 实际移动 %.2f 单位（|Δ| > 1 才证明探针搭了台）', peakD))
	check(abs(peakDm) > 0.5 and abs(peakDb) > 0.5, string.format(
		'半程已在动：起步→半程 %.2f，半程→收敛 %.2f（两段都非零）', peakDm, peakDb))
	check(peakDm * peakDb > 0, string.format(
		'两段方向一致（同号 %.2f × %.2f），是滚动而不是抖动', peakDm, peakDb))
	check(abs(peakD - tileD) <= 0.5, string.format(
		'主峰与 horizon 同步移动：Δ %.2f vs %.2f，差 %.3f ⇒ 同一层同一系数',
		peakD, tileD, peakD - tileD))
	check(abs(farD - tileD) <= 0.5, string.format(
		'远景层整体位移 %.2f 与层内主峰位移 %.2f 一致（差 %.3f）⇒ 主峰没被钉死在世界坐标',
		farD, peakD, farD - peakD))
	check(abs(worldD) > 1, string.format('主战场层位移 %.2f 单位（参照系有效）', worldD))
	check(abs(farD / worldD - FAR_COEF) <= 0.02, string.format(
		'远景系数实测 %.4f，期望 %.2f（差 %.4f）', farD / worldD, FAR_COEF, abs(farD / worldD - FAR_COEF)))
	check(abs(midD / worldD - MID_COEF) <= 0.02, string.format(
		'中景系数实测 %.4f，期望 %.2f（差 %.4f）', midD / worldD, MID_COEF, abs(midD / worldD - MID_COEF)))
	check(abs(farD) < abs(midD) and abs(midD) < abs(worldD), string.format(
		'快慢次序：远景 %.2f < 中景 %.2f < 主战场 %.2f ⇒ 主峰比战场慢，符合远景该有的节奏',
		abs(farD), abs(midD), abs(worldD)))
	-- 视差只该水平动：峰的底沿/顶沿不许上下漂
	local peakBD = peak.b - peakA.b
	check(abs(peakBD) <= 0.01, string.format(
		'主峰底沿纵向位移 %.4f（视差只水平滚，上下漂就是挂点被每帧改写）', peakBD))

	lines[#lines + 1] = string.format('=== 结论：%s（断言 %d 条，FAIL %d 项）===',
		fails == 0 and 'PASS' or '有落位问题', checks, fails)
end

-- ================= 驱动 =================
-- 采样时刻：镜头从 CAMERA_MIN_X 平滑追到主角出生点（startX 3388），全程约 1.5 秒内还在动，
-- 所以 0.15s / 1.2s / 2.6s 三点正好覆盖「起步 → 半程 → 收敛」，能同时量到真实位移与稳态几何。
local clock = 0
local sampleA = nil
local sampleM = nil
local sampleB = nil

local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt
	if sampleA == nil and clock >= 0.15 then
		sampleA = snapshot()
		return false
	end
	if sampleM == nil and clock >= 1.2 then
		sampleM = snapshot()
		return false
	end
	if sampleB == nil and clock >= 2.6 then
		sampleB = snapshot()
		analyse(sampleA, sampleM, sampleB)
		Content:save(marker, table.concat(lines, '\n'))
		print('BGMOUNTAIN_WRITTEN checks=' .. checks .. ' fails=' .. fails .. ' marker=' .. marker)
		return true
	end
	return false
end)

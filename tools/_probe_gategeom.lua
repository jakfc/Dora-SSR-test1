-- 城门/城墙几何勘察探针：把「门有点割裂」拆成可判的数字。
--
-- 三条嫌疑，各配一个量化口径：
--   1. 墙线与门楼的「顶高不齐」——相邻构件顶沿差多少单位；
--   2. 墙线与门楼的「水平断口」——相邻构件之间是留洞还是互相压边；
--   3. 门楼换态时的「尺寸跳变」——lv1/lv2/lv3 与 open/broken 态的宽高差。
-- 第 1、2 条用配置推导的矩形（确定性），第 3 条直接读 ART 登记 + 贴图宽高比。
-- 另外再遍历一次活场景，把闸门（portcullis）挂点的真实矩形打出来，
-- 因为它的落位由每帧滑轨插值决定，静态推导算不出来。
-- 第七轮加第五段：门顶炮的炮口与炮顶必须卡在「女墙之上、屋顶之下」的安区内，
-- 口径统一用离地高（相对 GROUND_Y），期望值全部从 GameConfig 反推。

local GC = require('src.config.GameConfig')
local ____Dora = require('Dora')
local Director = ____Dora.Director
local Node = ____Dora.Node
local View = ____Dora.View
local Content = ____Dora.Content
local Path = ____Dora.Path
local SM = require('src.scenes.SceneManager')
local Assets = require('src.config.Assets')
local GameScene = require('src.scenes.GameScene')
local TitleScene = require('src.scenes.TitleScene')
local GameOverScene = require('src.scenes.GameOverScene')

local GameConfig = GC.GameConfig
local SceneManager = SM.SceneManager
local artSize = Assets.artSize
local GS = require('src.config.GameState')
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
local marker = Path(resultDir, 'gategeom.txt')

local lines = {}
local fails = 0

local function check(ok, msg)
	if not ok then
		fails = fails + 1
		lines[#lines + 1] = 'FAIL ' .. msg
	end
	return ok
end

-- 人高基准：用 villager_IDLE 自校准，避免把「单位」和「像素」混在一起
local personUnit = 0

local function rectOf(id, x, y)
	local s = artSize(id)
	if s == nil then return nil end
	local spec = Assets.ART[id]
	local ax = spec ~= nil and spec.ax or 0.5
	local padBottom = spec ~= nil and spec.padBottom or 0
	local cropTop = spec ~= nil and spec.cropTop or 0
	local visible = 1 - cropTop
	local denom = cropTop > 0 and visible or 1
	local anchorY = padBottom / math.max(0.05, denom)
	local w = s.width
	local h = s.height
	local left = x - ax * w
	local bottom = y - anchorY * h
	return {
		id = id, x = x, w = w, h = h,
		l = left, r = left + w, b = bottom, t = bottom + h,
		persons = personUnit > 0 and h / personUnit or 0,
	}
end

local clock = 0
local probe = Node()
probe:addTo(Director.entry)
probe:schedule(function(dt)
	clock = clock + dt
	-- 3 秒才采样：闸门全程约 0.6 秒，但场景起步 + 首次刷新有延迟，
	-- 1.5 秒时实测只走到 78%（底沿 161.6 而非 178），会把「动画途中」量成「位置错」。
	if clock < 3.0 then return false end

	local idle = artSize('villager_IDLE')
	personUnit = idle ~= nil and idle.height or 0
	local GY = GameConfig.GROUND_Y
	local LM = GameConfig.MAP_LANDMARKS
	local cityMinX = LM.INNER_GATE.x + 60
	local cityMaxX = LM.EAST_GATE.x - 60

	lines[#lines + 1] = string.format(
		'GATEGEOM view %dx%d  GROUND_Y %.1f  personUnit %.3f  城墙线 %d..%d',
		View.size.width, View.size.height, GY, personUnit, cityMinX, cityMaxX)

	-- ---- 1. 墙线构件（按左沿排序后量断口与顶高台阶）----
	local wall = {}
	local we = rectOf('lm_wall_end_w', cityMinX, GY)
	if we ~= nil then wall[#wall + 1] = we end
	local ws, wn, segW = cityMinX + 140, cityMaxX - 140, 640
	local wx = ws
	while wx < wn do
		local cx = (wx + segW > wn) and math.max(ws, wn - segW) or wx
		local r = rectOf('lm_wall_segment', cx, GY)
		if r ~= nil then wall[#wall + 1] = r end
		if wx + segW >= wn then break end
		wx = wx + segW
	end
	local ee = rectOf('lm_wall_end_e', cityMaxX, GY)
	if ee ~= nil then wall[#wall + 1] = ee end
	local bw = rectOf('lm_barbican_wall', LM.EAST_GATE.x, GY)
	if bw ~= nil then wall[#wall + 1] = bw end

	table.sort(wall, function(a, b) return a.l < b.l end)
	lines[#lines + 1] = '=== 墙线构件（左沿排序）：顶高 t / 底沿 b / 跨度 l..r ==='
	local tops = {}
	for i = 1, #wall do
		local it = wall[i]
		lines[#lines + 1] = string.format(
			'%-20s l %7.1f r %7.1f w %5.1f  b %6.1f t %6.1f  %.2f 人',
			it.id, it.l, it.r, it.w, it.b, it.t, it.persons)
		tops[#tops + 1] = it.t
	end
	-- 顶高必须齐：城墙是一条连续线，台阶超过 0.1 人（约 7 单位）就算看得出的断层
	local topMin, topMax = tops[1], tops[1]
	for i = 2, #tops do
		if tops[i] < topMin then topMin = tops[i] end
		if tops[i] > topMax then topMax = tops[i] end
	end
	lines[#lines + 1] = string.format('墙线顶沿区间 %.1f..%.1f，最大台阶 %.1f 单位（%.2f 人）',
		topMin, topMax, topMax - topMin, personUnit > 0 and (topMax - topMin) / personUnit or 0)
	check(topMax - topMin <= 7, string.format('墙线顶高不齐：台阶 %.1f 单位', topMax - topMin))
	-- 底沿也必须齐（都钉在地平线上），否则墙身悬空或插进地里
	local bMin, bMax = wall[1].b, wall[1].b
	for i = 2, #wall do
		if wall[i].b < bMin then bMin = wall[i].b end
		if wall[i].b > bMax then bMax = wall[i].b end
	end
	lines[#lines + 1] = string.format('墙线底沿区间 %.1f..%.1f（差 %.1f）', bMin, bMax, bMax - bMin)
	check(bMax - bMin <= 4, string.format('墙线底沿不齐：差 %.1f 单位', bMax - bMin))
	-- 水平连续性：墙线不许留洞；唯一的例外是「洞被某道门楼盖住」
	local function gateCovers(a, b)
		local gids = { 'INNER_GATE', 'EAST_GATE', 'EAST_OUTER_GATE' }
		for gi = 1, #gids do
			local gr = rectOf('lm_' .. gids[gi], LM[gids[gi]].x, GY)
			if gr ~= nil and gr.l <= a + 0.5 and gr.r >= b - 0.5 then return gids[gi] end
		end
		return nil
	end
	for i = 2, #wall do
		local d = wall[i].l - wall[i - 1].r
		if d > 0.5 then
			local who = gateCovers(wall[i - 1].r, wall[i].l)
			if who ~= nil then
				lines[#lines + 1] = string.format(
					'COVER 墙线断口 %+.1f：%s -> %s（由 %s 门楼盖住，画面无感）',
					d, wall[i - 1].id, wall[i].id, who)
			else
				lines[#lines + 1] = string.format('HOLE   墙线断口 %s -> %s  %+.1f',
					wall[i - 1].id, wall[i].id, d)
				check(false, string.format('墙线留洞 %.1f 单位且无门楼遮挡：%s -> %s',
					d, wall[i - 1].id, wall[i].id))
			end
		end
	end

	-- ---- 2. 门楼与墙线的咬合 ----
	lines[#lines + 1] = '=== 门楼（含各态）与墙线咬合 ==='
	local gates = {
		{ 'INNER_GATE', LM.INNER_GATE.x },
		{ 'EAST_GATE', LM.EAST_GATE.x },
		{ 'EAST_OUTER_GATE', LM.EAST_OUTER_GATE.x },
		{ 'MAIN_WALL', LM.MAIN_WALL.x },
	}
	for i = 1, #gates do
		local gid, gx = gates[i][1], gates[i][2]
		local r = rectOf('lm_' .. gid, gx, GY)
		if r ~= nil then
			lines[#lines + 1] = string.format(
				'%-16s l %7.1f r %7.1f w %5.1f  b %6.1f t %6.1f  %.2f 人',
				gid, r.l, r.r, r.w, r.b, r.t, r.persons)
			-- 门楼底沿要落在地平线上（和墙线同一条底）
			check(math.abs(r.b - GY) <= 6, gid .. ' 底沿离地 ' .. string.format('%.1f', r.b - GY))
			-- 门楼必须盖住它脚下那段墙线，否则门两侧会露出断头墙
			local covered = false
			for k = 1, #wall do
				if wall[k].l < r.r - 1 and wall[k].r > r.l + 1 then covered = true end
			end
			check(covered, gid .. ' 与任何墙线构件都不相交（悬在墙外）')
		end
	end

	-- ---- 3. 换态尺寸跳变：等级态 vs 开启/破损态 ----
	lines[#lines + 1] = '=== 门楼换态的尺寸差（同一道门应当同宽，否则一开门就跳）==='
	local STATES = {
		{ 'lm_EAST_GATE', 'lm_EAST_GATE_open', 'lm_EAST_GATE_broken', 'lm_EAST_GATE_lv2', 'lm_EAST_GATE_lv3' },
		{ 'lm_EAST_OUTER_GATE', 'lm_EAST_OUTER_GATE_open', 'lm_EAST_OUTER_GATE_broken', 'lm_EAST_OUTER_GATE_lv2', 'lm_EAST_OUTER_GATE_lv3' },
		{ 'lm_INNER_GATE', 'lm_INNER_GATE_broken', 'lm_INNER_GATE_lv2', 'lm_INNER_GATE_lv3' },
	}
	for i = 1, #STATES do
		local list = STATES[i]
		local base = artSize(list[1])
		if base ~= nil then
			local row = string.format('%-24s base w %5.1f h %5.1f', list[1], base.width, base.height)
			lines[#lines + 1] = row
			for k = 2, #list do
				local s = artSize(list[k])
				if s ~= nil then
					local dw = s.width - base.width
					local dh = s.height - base.height
					lines[#lines + 1] = string.format(
						'    vs %-26s dw %+6.1f  dh %+6.1f  (%.2f 人)',
						list[k], dw, dh, personUnit > 0 and s.height / personUnit or 0)
					-- 开闭态与破损态必须和常态同宽同高：换态不该改变门的体积
					if list[k]:find('open') or list[k]:find('broken') then
						check(math.abs(dw) <= 2, string.format(
							'%s 换态体积跳变：宽差 %.1f 单位', list[k], dw))
					end
				else
					lines[#lines + 1] = '    vs ' .. list[k] .. '  <无素材>'
				end
			end
		end
	end

	-- ---- 4. 活场景遍历：闸门挂点的真实矩形 ----
	-- ⚠ 第一版直接把「世界 x 区间」拿去筛屏幕坐标，而 worldLayer 被镜头平移了
	-- （dx -2902.5 / dy -243），所以内门闸门（世界 4980）落在屏 x 2043 而被漏筛。
	-- 现在先用 MAP_WIDTH 宽的整层反推出镜头偏移，再把一切换回世界坐标量。
	lines[#lines + 1] = '=== 活场景遍历（换算回世界坐标）==='
	local all = {}
	local found = {}
	local function walk(n, ox, oy, depth)
		local p = n.position
		local sz = n.size
		local a = n.anchor
		local sx = n.scaleX
		local sy = n.scaleY
		local blx = ox + p.x - a.x * sz.width * sx
		local bly = oy + p.y - a.y * sz.height * sy
		local ew = sz.width * sx
		local eh = sz.height * sy
		all[#all + 1] = {
			tag = n.tag ~= nil and n.tag or '', d = depth,
			l = blx, r = blx + ew, b = bly, t = bly + eh, w = ew, h = eh,
			vis = n.visible,
		}
		local cs = n.children
		if cs ~= nil then
			for ci = 1, #cs do
				walk(cs[ci], blx, bly, depth + 1)
			end
		end
	end
	walk(Director.entry, 0, 0, 0)
	-- 参考层：宽 == MAP_WIDTH 的那一层（projectLayer，anchor (0,0) 且自身位于 worldLayer 原点）
	local offX, offY = 0, 0
	for i = 1, #all do
		if math.abs(all[i].w - GameConfig.MAP_WIDTH) < 1 then
			offX, offY = all[i].l, all[i].b
			break
		end
	end
	lines[#lines + 1] = string.format('镜头偏移（屏幕 = 世界 + 偏移）: dx %.1f dy %.1f，遍历 %d 节点',
		offX, offY, #all)
	for i = 1, #all do
		local f = all[i]
		local wl = f.l - offX
		local wb = f.b - offY
		if f.w >= 40 and f.h >= 16 and wl < 5600 and wl + f.w > 2150 then
			found[#found + 1] = {
				tag = f.tag, d = f.d, l = wl, r = wl + f.w, b = wb, t = wb + f.h,
				w = f.w, h = f.h, vis = f.vis,
			}
		end
	end
	table.sort(found, function(x, y)
		if x.l ~= y.l then return x.l < y.l end
		return x.d < y.d
	end)
	for i = 1, #found do
		local f = found[i]
		lines[#lines + 1] = string.format(
			'd%d l %7.1f r %7.1f w %6.1f  b %6.1f t %7.1f h %6.1f  vis=%s tag=%s',
			f.d, f.l, f.r, f.w, f.b, f.t, f.h, tostring(f.vis), f.tag)
	end
	lines[#lines + 1] = string.format('带内命中 %d 个构件矩形', #found)

	-- 闸门：两道门各一副 w 68 的铁栅。gate_portcullis 没有 padBottom（锚点 0），
	-- 所以「栅身底沿 = 挂点 y」，期望值可直接由开关态推：
	--   落闸 = 地平线；提闸 = 地平线 + 行程。行程 74 写在 GameScene 的 PORTCULLIS_TRAVEL，
	--   它不导出，只能在这里镜像一份；两边不同步时这条断言会直接爆，而不是默默错量。
	local TRAVEL = 74
	local PW = 68
	local function near(v, t) return math.abs(v - t) < 1.5 end
	local function liftAt(x)
		for i = 1, #found do
			local f = found[i]
			if near(f.w, PW) and f.h >= 60 and near(f.l + f.w / 2, x) then return f end
		end
		return nil
	end
	lines[#lines + 1] = string.format('闸门行程镜像值 %d（须与 GameScene.PORTCULLIS_TRAVEL 一致）', TRAVEL)
	local CASES = {
		{ '内门', 'EAST_GATE', gs.eastGateOpen, gs.eastGateHp > 0 },
		{ '外门', 'EAST_OUTER_GATE', gs.outerGateOpen, gs.outerGateHp > 0 },
	}
	for i = 1, #CASES do
		local name, gid, open, alive = CASES[i][1], CASES[i][2], CASES[i][3], CASES[i][4]
		local x = LM[gid].x
		local f = liftAt(x)
		if f == nil then
			check(false, name .. '没有闸门构件（两道门开闭语言不一致）')
		else
			local want = GY + (alive and open and TRAVEL or 0)
			lines[#lines + 1] = string.format(
				'闸门·%s 底沿 %6.1f（应为 %6.1f，%s%s）顶沿 %6.1f vis=%s',
				name, f.b, want, alive and '完好' or '破损', open and '·提闸' or '·落闸',
				f.t, tostring(f.vis))
			check(math.abs(f.b - want) <= 6, string.format(
				'%s闸门底沿离期望 %.1f 单位（动画未停稳 / 行程与期望不符）', name, f.b - want))
			check(f.vis == alive, string.format('%s闸门可见性与完好态不符', name))
			-- 提闸后整副栅身必须仍在门楼轮廓内（不许穿屋顶：闸门画在门楼之上，无遮罩）
			local gr = rectOf('lm_' .. gid, x, GY)
			if gr ~= nil and open and alive then
				check(f.t <= gr.t + 1, string.format(
					'%s提闸后栅身穿出屋顶 %.1f 单位', name, f.t - gr.t))
			end
		end
	end

	-- ---- 5. 门顶炮：炮口压在女墙之上，整件炮不许穿出门楼屋顶 ----
	-- 为什么能静态量：炮的挂点高度全在配置里（TowerState.mountY / mouthY 由
	-- GATE_CANNON_SLOTS.mountGround 与 GATE_CANNON.mouthLocal 推得），不靠每帧插值。
	-- 期望区间也从炮的实测尺寸推（炮架 70×35、炮身 80×45），改配置不会把这条改成假绿。
	lines[#lines + 1] = '=== 门顶炮（炮口 vs 女墙，炮顶 vs 屋顶）==='
	local gc = GameConfig.GATE_CANNON
	local slots = GameConfig.GATE_CANNON_SLOTS
	-- 女墙线：取墙线构件里最高的顶沿（实测七件全是 354.0）
	local wallTop = 0
	for i = 1, #wall do
		if wall[i].t > wallTop then wallTop = wall[i].t end
	end
	lines[#lines + 1] = string.format('女墙线顶沿 %.1f（炮口不得低于此）', wallTop)

	-- 安全区下界：炮口 ≥ 女墙；上界：炮顶 ≤ 屋顶。逐门逐炮对账。
	local cannonSeen = 0
	for i = 1, #gs.towers do
		local t = gs.towers[i]
		if t.gateMount ~= nil then
			cannonSeen = cannonSeen + 1
			local mount = t.mountY - GY
			local mouthWorld = t.mountY + t.mouthY
			local topWorld = t.mountY + gc.topLocal
			local gr = rectOf('lm_' .. t.gateMount, LM[t.gateMount].x, GY)
			lines[#lines + 1] = string.format(
				'%-18s 离地 %6.1f  炮口 %6.1f  炮顶 %6.1f  屋顶 %6.1f  安区 %6.1f..%6.1f  unlocked=%s',
				t.gateMount, mount, mouthWorld, topWorld, gr ~= nil and gr.t or -1,
				wallTop - GY - t.mouthY, (gr ~= nil and gr.t or 0) - GY - gc.topLocal,
				tostring(t.unlocked))
			-- 炮必须正对着那道门：x 偏了就是「炮留在原地、门搬走了」
			check(math.abs(t.x - LM[t.gateMount].x) < 0.5, string.format(
				'%s 炮心 %0.1f 与门心 %0.1f 不重合', t.gateMount, t.x, LM[t.gateMount].x))
			-- 口径必须是离地高：旧版把 196/206 写成「相对门中心」，那会抬到 448.9、高出屋顶 44
			check(mount > 100, string.format(
				'%s mount 离地只有 %.1f，口径像是相对门中心而非地平线', t.gateMount, mount))
			check(mouthWorld >= wallTop - 1, string.format(
				'%s 炮口 %.1f 低于女墙 %.1f，一炮轰在自己墙皮上', t.gateMount, mouthWorld, wallTop))
			if gr ~= nil then
				check(topWorld <= gr.t + 1, string.format(
					'%s 炮顶 %.1f 穿出门楼屋顶 %.1f（差 %.1f）', t.gateMount, topWorld, gr.t, topWorld - gr.t))
				-- 也不许贴着瓦面悬着：离屋顶少于 8 单位就是画在瓦上而不是架在台上
				check(gr.t - topWorld >= 8, string.format(
					'%s 炮顶 %.1f 离屋顶 %.1f 不足 8 单位，像浮在瓦面上', t.gateMount, topWorld, gr.t))
				-- 炮底（= mount）不许低到门洞铁闸里：铁闸提满到 GY+74+87.7
				check(mount >= gc.topLocal, string.format(
					'%s 炮架底离地 %.1f 低于炮自身总高 %.1f，炮会坐在闸门轨道里',
					t.gateMount, mount, gc.topLocal))
			end
		end
	end
	check(cannonSeen == #slots, string.format(
		'gs.towers 里的门顶炮 %d 门，GATE_CANNON_SLOTS 配了 %d 门（挂点没挂进状态表）',
		cannonSeen, #slots))
	-- 每道门几门炮：配置写 maxPerGate，实际不许超
	for i = 1, #slots do
		local n = 0
		for k = 1, #gs.towers do
			if gs.towers[k].gateMount == slots[i].gate then n = n + 1 end
		end
		check(n <= gc.maxPerGate, string.format(
			'%s 挂了 %d 门炮，超出 GATE_CANNON.maxPerGate = %d', slots[i].gate, n, gc.maxPerGate))
	end
	-- 炮口烟四帧：帧名写死在 MUZZLE_SMOKE.frames 里，素材缺一张就是哑炮
	local smokeFrames = GameConfig.MUZZLE_SMOKE.frames
	for i = 1, #smokeFrames do
		local s = artSize(smokeFrames[i])
		check(s ~= nil, '炮口烟帧 ' .. smokeFrames[i] .. ' 未登记或素材缺失')
	end
	lines[#lines + 1] = string.format('炮口烟 %d 帧全部登记（step %.2f 游戏秒）',
		#smokeFrames, GameConfig.MUZZLE_SMOKE.stepSeconds)

	lines[#lines + 1] = string.format('=== 结论：%s（FAIL %d 项）===', fails == 0 and 'PASS' or '有割裂', fails)

	local text = table.concat(lines, '\n')
	Content:save(marker, text)
	print('GATEGEOM_WRITTEN lines=' .. #lines .. ' fails=' .. fails)
	return true
end)

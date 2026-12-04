-- [ts]: Fx.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__ArraySplice = ____lualib.__TS__ArraySplice -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Node = ____Dora.Node -- 1
local ____Assets = require("src.config.Assets") -- 2
local artFace = ____Assets.artFace -- 2
local artInto = ____Assets.artInto -- 2
local ____PixelFx = require("src.ui.PixelFx") -- 3
local clearPixelFx = ____PixelFx.clearPixelFx -- 3
local tickPixelFx = ____PixelFx.tickPixelFx -- 3
do -- 3
	local ____PixelFx = require("src.ui.PixelFx") -- 4
	____exports.playPixelFx = ____PixelFx.playPixelFx -- 4
end -- 4
local items = {} -- 33
local pulses = {} -- 34
local moveYs = {} -- 35
--- 让建筑/场景节点播放一次 Q 弹交互回弹动画（投银、置办工具、竣工升级时调用）。
function ____exports.pulseNode(node, intensity, dur) -- 38
	if intensity == nil then -- 38
		intensity = 0.08 -- 38
	end -- 38
	if dur == nil then -- 38
		dur = 0.32 -- 38
	end -- 38
	if node == nil then -- 38
		return -- 39
	end -- 39
	do -- 39
		local i = #pulses - 1 -- 40
		while i >= 0 do -- 40
			if pulses[i + 1].node == node then -- 40
				__TS__ArraySplice(pulses, i, 1) -- 42
			end -- 42
			i = i - 1 -- 40
		end -- 40
	end -- 40
	pulses[#pulses + 1] = {node = node, t = 0, dur = dur, intensity = intensity} -- 45
end -- 38
--- 平滑移动节点的 Y 坐标（例如东门瓮城闸门升降）。
function ____exports.animateMoveY(node, toY, dur) -- 49
	if dur == nil then -- 49
		dur = 0.42 -- 49
	end -- 49
	if node == nil then -- 49
		return -- 50
	end -- 50
	do -- 50
		local i = #moveYs - 1 -- 51
		while i >= 0 do -- 51
			if moveYs[i + 1].node == node then -- 51
				__TS__ArraySplice(moveYs, i, 1) -- 53
			end -- 53
			i = i - 1 -- 51
		end -- 51
	end -- 51
	if math.abs(node.y - toY) < 1 then -- 51
		node.y = toY -- 57
		return -- 58
	end -- 58
	moveYs[#moveYs + 1] = { -- 60
		node = node, -- 60
		fromY = node.y, -- 60
		toY = toY, -- 60
		t = 0, -- 60
		dur = dur -- 60
	} -- 60
end -- 49
--- 在世界层播一个一次性特效：life 秒内放大 grow 倍并淡出，然后自动回收。
-- 
-- 素材缺失时什么都不画（也不报错），所以没有美术资源游戏照样能跑。
-- 
-- @param parent 挂在哪个节点下（一般是世界层，保证画在角色之上）
-- @param id `Assets.ts` 里的素材 id，例如 `fx_slash`
-- @param x ,y    世界坐标
-- @param life 持续时间（秒）
-- @param grow 结束时额外放大的比例，0.45 表示放大到 1.45 倍
-- @param rise 结束时向上飘的像素高度
-- @param facingLeft 是否朝左（自动镜像）
function ____exports.playFx(parent, id, x, y, life, grow, rise, facingLeft) -- 75
	if life == nil then -- 75
		life = 0.22 -- 80
	end -- 80
	if grow == nil then -- 80
		grow = 0.45 -- 81
	end -- 81
	if rise == nil then -- 81
		rise = 0 -- 82
	end -- 82
	if facingLeft == nil then -- 82
		facingLeft = false -- 83
	end -- 83
	if parent == nil then -- 83
		return -- 85
	end -- 85
	local holder = Node() -- 86
	holder.x = x -- 87
	holder.y = y -- 88
	parent:addChild(holder) -- 89
	local sprite = artInto(holder, id) -- 91
	local sign = 1 -- 92
	if sprite ~= nil then -- 92
		artFace(sprite, id, facingLeft) -- 94
		sign = sprite.scaleX < 0 and -1 or 1 -- 95
	end -- 95
	items[#items + 1] = { -- 97
		holder = holder, -- 97
		sprite = sprite, -- 97
		life = life, -- 97
		total = life, -- 97
		grow = grow, -- 97
		rise = rise, -- 97
		baseY = y, -- 97
		sign = sign -- 97
	} -- 97
end -- 75
--- 每帧推进所有特效；特效播完自动从场景里摘掉。
function ____exports.tickFx(dt) -- 101
	do -- 101
		local i = #items - 1 -- 102
		while i >= 0 do -- 102
			do -- 102
				local it = items[i + 1] -- 103
				it.life = it.life - dt -- 104
				if it.life <= 0 then -- 104
					it.holder:removeFromParent(true) -- 106
					__TS__ArraySplice(items, i, 1) -- 107
					goto __continue18 -- 108
				end -- 108
				local t = 1 - it.life / it.total -- 110
				if it.sprite ~= nil then -- 110
					local scale = 1 + it.grow * t -- 112
					it.sprite.scaleX = it.sign * scale -- 113
					it.sprite.scaleY = scale -- 114
					it.sprite.opacity = math.max(0, 1 - t) -- 118
				end -- 118
				if it.rise ~= 0 then -- 118
					it.holder.y = it.baseY + it.rise * t -- 121
				end -- 121
			end -- 121
			::__continue18:: -- 121
			i = i - 1 -- 102
		end -- 102
	end -- 102
	do -- 102
		local i = #pulses - 1 -- 125
		while i >= 0 do -- 125
			do -- 125
				local p = pulses[i + 1] -- 126
				p.t = p.t + dt -- 127
				if p.t >= p.dur then -- 127
					p.node.scaleX = 1 -- 129
					p.node.scaleY = 1 -- 130
					__TS__ArraySplice(pulses, i, 1) -- 131
					goto __continue23 -- 132
				end -- 132
				local u = p.t / p.dur -- 134
				local wave = math.sin(u * math.pi * 2) * (1 - u) -- 135
				p.node.scaleX = 1 + p.intensity * wave -- 136
				p.node.scaleY = 1 - p.intensity * wave -- 137
			end -- 137
			::__continue23:: -- 137
			i = i - 1 -- 125
		end -- 125
	end -- 125
	do -- 125
		local i = #moveYs - 1 -- 140
		while i >= 0 do -- 140
			do -- 140
				local m = moveYs[i + 1] -- 141
				m.t = m.t + dt -- 142
				if m.t >= m.dur then -- 142
					m.node.y = m.toY -- 144
					__TS__ArraySplice(moveYs, i, 1) -- 145
					goto __continue26 -- 146
				end -- 146
				local u = m.t / m.dur -- 148
				local ease = 1 - (1 - u) * (1 - u) * (1 - u) -- 149
				m.node.y = m.fromY + (m.toY - m.fromY) * ease -- 150
			end -- 150
			::__continue26:: -- 150
			i = i - 1 -- 140
		end -- 140
	end -- 140
	tickPixelFx(dt) -- 153
end -- 101
--- 清场（切换场景时调用，避免残留节点）。
function ____exports.clearFx() -- 157
	for ____, it in ipairs(items) do -- 158
		it.holder:removeFromParent(true) -- 159
	end -- 159
	__TS__ArraySplice(items, 0, #items) -- 161
	for ____, p in ipairs(pulses) do -- 162
		p.node.scaleX = 1 -- 163
		p.node.scaleY = 1 -- 164
	end -- 164
	__TS__ArraySplice(pulses, 0, #pulses) -- 166
	__TS__ArraySplice(moveYs, 0, #moveYs) -- 167
	clearPixelFx() -- 168
end -- 157
--- 当前活着的一次性特效个数。
-- 只给回归探针用：本项目运行时不支持 `node.children.length`，
-- 所以「特效真的生成了、且播完自动回收不泄漏」只能从这个出口取确定数字。
function ____exports.fxLiveCount() -- 176
	return #items -- 177
end -- 176
--- 最近一个特效的精灵不透明度（**0~1 值域**）。无特效或无素材时返回 -1。
-- 只给回归探针用：专门守住「把 Node.opacity 当 0~255 写」这类错 ——
--  那种错不会报错，只会让特效卡在满不透明直到突然消失，肉眼以外没人发现。
function ____exports.fxTopOpacity() -- 185
	if #items == 0 then -- 185
		return -1 -- 186
	end -- 186
	local it = items[#items] -- 187
	return it.sprite ~= nil and it.sprite.opacity or -1 -- 188
end -- 185
return ____exports -- 185
-- [ts]: Trap.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__Class = ____lualib.__TS__Class -- 1
local __TS__ArraySetLength = ____lualib.__TS__ArraySetLength -- 1
local __TS__SetDescriptor = ____lualib.__TS__SetDescriptor -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Color = ____Dora.Color -- 1
local DrawNode = ____Dora.DrawNode -- 1
local Label = ____Dora.Label -- 1
local Node = ____Dora.Node -- 1
local Vec2 = ____Dora.Vec2 -- 1
local ____GameConfig = require("src.config.GameConfig") -- 2
local GameConfig = ____GameConfig.GameConfig -- 2
--- 减速余量（游戏秒）。陷阱每帧给带子里的贼兵续期，贼兵一走出带子这几秒自己走完。
-- 
-- 为什么只给 0.2 而不给 1 秒：陷阱磨坏 / 被重布的那一刻必须「啪」地恢复脚程。
-- 余量太长会让一件已经失效的鹿砦继续拖住人，机制就对玩家说不清了。
-- 导出是为了探针能把「slowRemain 的值域」写成断言，而不是只断言「> 0」。
____exports.SLOW_GRACE_SECONDS = 0.2 -- 37
--- 满编时交叉的尖木根数
local LOG_TOTAL = 4 -- 40
--- 木料被磨旧后趋的灰败色（磨损）与彻底报废色
local WORN_GRAY = 4285229931 -- 42
local BROKEN_GRAY = 4283718238 -- 43
--- 模块级注册表：GameScene 建台时推入，探针只读它
local registry = {} -- 46
--- 取 0xAARRGGBB 的一个通道（与 GameScene.paintWater 同一套位运算口径）
local function channel(v, shift) -- 49
	return (v & 4294967295) >> shift & 255 -- 50
end -- 49
--- 两色线性插值（alpha 恒取不透明，与项目其它程序化画法一致）
local function mixColor(a, b, t) -- 54
	local k = math.max( -- 55
		0, -- 55
		math.min(1, t) -- 55
	) -- 55
	local r = math.floor(channel(a, 16) * (1 - k) + channel(b, 16) * k + 0.5) -- 56
	local g = math.floor(channel(a, 8) * (1 - k) + channel(b, 8) * k + 0.5) -- 57
	local bl = math.floor(channel(a, 0) * (1 - k) + channel(b, 0) * k + 0.5) -- 58
	return 4278190080 | r << 16 | g << 8 | bl -- 59
end -- 54
--- 画一根带尖头的木桩：从 (bx,by) 到 (tx,ty)，粗细由 baseW 收到 tipW。
-- 
-- ⚠ 两条 DrawNode 纪律：描边半径是**半宽**（这里 0.8 = 1.6 单位粗的暗边）；
--    drawPolygon 的顶点必须按边界顺序、绝不自相交 —— 所以杆身是梯形、尖头是独立三角形。
local function drawPole(draw, bx, by, tx, ty, baseW, tipW, fill, border) -- 68
	local dx = tx - bx -- 79
	local dy = ty - by -- 80
	local len = math.sqrt(dx * dx + dy * dy) -- 81
	if len <= 0.001 then -- 81
		return -- 82
	end -- 82
	local nx = -dy / len -- 84
	local ny = dx / len -- 85
	local hb = baseW / 2 -- 86
	local ht = tipW / 2 -- 87
	draw:drawPolygon( -- 88
		{ -- 89
			Vec2(bx + nx * hb, by + ny * hb), -- 90
			Vec2(tx + nx * ht, ty + ny * ht), -- 91
			Vec2(tx - nx * ht, ty - ny * ht), -- 92
			Vec2(bx - nx * hb, by - ny * hb) -- 93
		}, -- 93
		Color(fill), -- 95
		0.8, -- 96
		Color(border) -- 97
	) -- 97
	local ex = tx + dx / len * 7 -- 100
	local ey = ty + dy / len * 7 -- 101
	draw:drawPolygon( -- 102
		{ -- 102
			Vec2(tx + nx * ht, ty + ny * ht), -- 102
			Vec2(ex, ey), -- 102
			Vec2(tx - nx * ht, ty - ny * ht) -- 102
		}, -- 102
		Color(border) -- 102
	) -- 102
end -- 68
--- 滩头鹿砦实体。一座 = 一个 x 上宽 2×radius 的减速掉血带子。
____exports.Trap = __TS__Class() -- 122
local Trap = ____exports.Trap -- 122
Trap.name = "Trap" -- 122
function Trap.prototype.____constructor(self, slot) -- 144
	self.wearValue = 0 -- 131
	self.triggerCountValue = 0 -- 133
	self.brokenFlag = false -- 134
	self.contacts = {} -- 140
	self.lastBucket = -999 -- 142
	local cfg = GameConfig.TRAP -- 145
	self.id = slot.id -- 146
	self.x = slot.x -- 147
	self.homeLandmark = slot.homeLandmark -- 148
	self.durabilityValue = cfg.startDurability -- 150
	self.node = Node() -- 152
	self.node.x = self.x -- 153
	self.node.y = GameConfig.GROUND_Y -- 154
	self.draw = DrawNode() -- 156
	self.node:addChild(self.draw) -- 157
	self.wearLabel = Label("sarasa-mono-sc-regular", 11) -- 159
	if self.wearLabel ~= nil then -- 159
		self.wearLabel.y = cfg.bodyHeight + 14 -- 161
		self.wearLabel.color = Color(4293708107) -- 162
		self.wearLabel.visible = false -- 163
		self.node:addChild(self.wearLabel) -- 164
	end -- 164
	self:refreshVisual() -- 167
	registry[#registry + 1] = self -- 168
end -- 144
function Trap.prototype.ratio(self) -- 196
	if self.durabilityValue <= 0 then -- 196
		return 1 -- 197
	end -- 197
	return math.max( -- 198
		0, -- 198
		math.min(1, self.wearValue / self.durabilityValue) -- 198
	) -- 198
end -- 196
function Trap.prototype.polesRemaining(self) -- 202
	if self.brokenFlag then -- 202
		return 1 -- 203
	end -- 203
	return math.max( -- 204
		1, -- 204
		LOG_TOTAL - math.floor(self:ratio() * LOG_TOTAL + 0.0001) -- 204
	) -- 204
end -- 202
function Trap.prototype.bucket(self) -- 208
	if self.brokenFlag then -- 208
		return -1 -- 209
	end -- 209
	return self:polesRemaining() * 4 + (self.wearValue > 0 and 1 or 0) -- 210
end -- 208
function Trap.prototype.rearm(self) -- 219
	local wasWorn = self.wearValue > 0 or self.brokenFlag -- 220
	self.wearValue = 0 -- 221
	self.brokenFlag = false -- 222
	__TS__ArraySetLength(self.contacts, 0) -- 222
	self:refreshVisual() -- 225
	return wasWorn -- 226
end -- 219
function Trap.prototype.tick(self, dt, enemies) -- 242
	if self.brokenFlag then -- 242
		if #self.contacts > 0 then -- 242
			__TS__ArraySetLength(self.contacts, 0) -- 242
		end -- 242
		return -- 245
	end -- 245
	local cfg = GameConfig.TRAP -- 247
	local radius = cfg.radius -- 248
	local next = {} -- 249
	for ____, e in ipairs(enemies) do -- 250
		do -- 250
			if e.dead or e.escaped then -- 250
				goto __continue18 -- 251
			end -- 251
			if math.abs(e.x - self.x) > radius then -- 251
				goto __continue18 -- 252
			end -- 252
			local counted = false -- 254
			for ____, n in ipairs(next) do -- 255
				if n == e then -- 255
					counted = true -- 257
					break -- 258
				end -- 258
			end -- 258
			if not counted then -- 258
				for ____, c in ipairs(self.contacts) do -- 262
					if c == e then -- 262
						counted = true -- 264
						break -- 265
					end -- 265
				end -- 265
			end -- 265
			if not counted then -- 265
				self.wearValue = self.wearValue + 1 -- 270
				self.triggerCountValue = self.triggerCountValue + 1 -- 271
			end -- 271
			e:applySlow(cfg.slowScale, ____exports.SLOW_GRACE_SECONDS) -- 273
			e:terrainDamage(cfg.damagePerSecond * dt) -- 274
			next[#next + 1] = e -- 275
		end -- 275
		::__continue18:: -- 275
	end -- 275
	self.contacts = next -- 277
	if self.wearValue >= self.durabilityValue then -- 277
		self.brokenFlag = true -- 279
		__TS__ArraySetLength(self.contacts, 0) -- 279
	end -- 279
	if self:bucket() ~= self.lastBucket then -- 279
		self:refreshVisual() -- 282
	end -- 282
end -- 242
function Trap.prototype.refreshVisual(self) -- 286
	local cfg = GameConfig.TRAP -- 287
	local d = self.draw -- 288
	d:clear() -- 289
	local ratio = self:ratio() -- 290
	local broken = self.brokenFlag -- 291
	local bw = cfg.bodyWidth -- 292
	local bh = cfg.bodyHeight -- 293
	local wood = broken and mixColor(cfg.color, BROKEN_GRAY, 1) or mixColor(cfg.color, WORN_GRAY, ratio * 0.75) -- 295
	local bark = broken and mixColor(cfg.borderColor, BROKEN_GRAY, 1) or mixColor(cfg.borderColor, WORN_GRAY, ratio * 0.6) -- 296
	d:drawPolygon( -- 299
		{ -- 300
			Vec2(-bw / 2 - 8, -2), -- 300
			Vec2(bw / 2 + 8, -2), -- 300
			Vec2(bw / 2 + 8, 3), -- 300
			Vec2(-bw / 2 - 8, 3) -- 300
		}, -- 300
		Color(1714239304) -- 301
	) -- 301
	local remaining = self:polesRemaining() -- 305
	do -- 305
		local i = 0 -- 306
		while i < remaining do -- 306
			local t = remaining == 1 and 0.5 or i / (remaining - 1) -- 307
			local bx = -bw / 2 + bw * t -- 308
			local lean = i % 2 == 0 and -1 or 1 -- 309
			local tipX = bx + lean * bh * 0.5 -- 310
			local tipY = broken and bh * 0.6 or bh -- 311
			drawPole( -- 312
				d, -- 312
				bx, -- 312
				0, -- 312
				tipX, -- 312
				tipY, -- 312
				5, -- 312
				3, -- 312
				wood, -- 312
				bark -- 312
			) -- 312
			i = i + 1 -- 306
		end -- 306
	end -- 306
	if broken then -- 306
		d:drawSegment( -- 317
			Vec2(-bw / 2 - 2, 4), -- 317
			Vec2(-2, 9), -- 317
			1.2, -- 317
			Color(bark) -- 317
		) -- 317
		d:drawSegment( -- 318
			Vec2(3, 8), -- 318
			Vec2(bw / 2 + 2, 3), -- 318
			1.2, -- 318
			Color(bark) -- 318
		) -- 318
	else -- 318
		d:drawSegment( -- 320
			Vec2(-bw / 2 - 3, bh * 0.42), -- 320
			Vec2(bw / 2 + 3, bh * 0.42), -- 320
			1.4, -- 320
			Color(bark) -- 320
		) -- 320
	end -- 320
	if ratio >= 0.5 or broken then -- 320
		drawPole( -- 325
			d, -- 325
			-bw / 2 - 6, -- 325
			0, -- 325
			-bw / 2 + 2, -- 325
			8, -- 325
			3, -- 325
			2, -- 325
			bark, -- 325
			bark -- 325
		) -- 325
		drawPole( -- 326
			d, -- 326
			bw / 2 + 6, -- 326
			0, -- 326
			bw / 2 - 2, -- 326
			7, -- 326
			3, -- 326
			2, -- 326
			bark, -- 326
			bark -- 326
		) -- 326
	end -- 326
	local label = self.wearLabel -- 329
	if label ~= nil then -- 329
		if broken then -- 329
			label.text = ((("鹿砦已废 · 投 " .. tostring(cfg.rearmCost)) .. " ") .. GameConfig.SILVER_NAME) .. "重布" -- 332
			label.color = Color(4294738305) -- 333
			label.visible = true -- 334
		elseif self.wearValue > 0 then -- 334
			label.text = (("鹿砦余 " .. tostring(self.durabilityValue - self.wearValue)) .. "/") .. tostring(self.durabilityValue) -- 336
			label.color = Color(4293708107) -- 337
			label.visible = true -- 338
		else -- 338
			label.visible = false -- 340
		end -- 340
	end -- 340
	self.lastBucket = self:bucket() -- 343
end -- 286
__TS__SetDescriptor( -- 286
	Trap.prototype, -- 286
	"snapshot", -- 286
	{get = function(self) -- 286
		return { -- 173
			id = self.id, -- 174
			x = self.x, -- 175
			homeLandmark = self.homeLandmark, -- 176
			wear = self.wearValue, -- 177
			durability = self.durabilityValue, -- 178
			broken = self.brokenFlag, -- 179
			triggerCount = self.triggerCountValue -- 180
		} -- 180
	end}, -- 180
	true -- 180
) -- 180
__TS__SetDescriptor( -- 180
	Trap.prototype, -- 180
	"contactCount", -- 180
	{get = function(self) -- 180
		return #self.contacts -- 186
	end}, -- 186
	true -- 186
) -- 186
__TS__SetDescriptor( -- 186
	Trap.prototype, -- 186
	"wearText", -- 186
	{get = function(self) -- 186
		local label = self.wearLabel -- 191
		return label == nil and "" or (label.visible and label.text or "") -- 192
	end}, -- 192
	true -- 192
) -- 192
--- 按 id 取一座陷阱（探针与场景交互用；没有则 undefined）
function ____exports.trapById(id) -- 348
	for ____, t in ipairs(registry) do -- 349
		if t.id == id then -- 349
			return t -- 350
		end -- 350
	end -- 350
	return nil -- 352
end -- 348
--- 全部陷阱的只读快照
function ____exports.trapSnapshots() -- 356
	local list = {} -- 357
	for ____, t in ipairs(registry) do -- 358
		list[#list + 1] = t.snapshot -- 358
	end -- 358
	return list -- 359
end -- 356
--- 在册陷阱座数
function ____exports.trapCount() -- 363
	return #registry -- 364
end -- 363
--- 清空注册表。GameScene 建台前调用一次：
-- 重开一局（GameOver → 新 GameScene）会再建一批陷阱，不清就会攒出第二份，
-- 同一座滩头会出现两层叠加的减速带，探针的 trapCount() 账也会翻倍。
function ____exports.clearTraps() -- 372
	__TS__ArraySetLength(registry, 0) -- 372
end -- 372
return ____exports -- 372
-- [ts]: FrameScale.ts
local ____exports = {} -- 1
--- 帧路径 -> 显示倍率（1 表示无需修正）。
____exports.FRAME_SCALE = { -- 10
	["assets/sprites/enemies/enemy_boss_attack_01.png"] = 0.775, -- 11
	["assets/sprites/enemies/enemy_samurai_attack_02.png"] = 1.278, -- 12
	["assets/sprites/enemies/enemy_samurai_attack_r_02.png"] = 1.295, -- 13
	["assets/sprites/enemies/enemy_scout_attack_01.png"] = 1.62, -- 14
	["assets/sprites/enemies/enemy_scout_attack_02.png"] = 1.92, -- 15
	["assets/sprites/enemies/enemy_scout_attack_r_02.png"] = 1.968, -- 16
	["assets/sprites/player/player_attack_01.png"] = 1.492, -- 17
	["assets/sprites/player/player_attack_02.png"] = 1.76, -- 18
	["assets/sprites/player/player_attack_03.png"] = 1.467, -- 19
	["assets/sprites/player/player_hurt_01.png"] = 1.285, -- 20
	["assets/sprites/player/player_qilin_01.png"] = 1.333, -- 21
	["assets/sprites/player/player_qilin_02.png"] = 1.313, -- 22
	["assets/sprites/player/player_qilin_03.png"] = 1.344, -- 23
	["assets/sprites/villagers/villager_kung_fu_walk_01.png"] = 0.694, -- 24
	["assets/sprites/villagers/villager_kung_fu_walk_02.png"] = 0.694, -- 25
	["assets/sprites/villagers/villager_kung_fu_walk_03.png"] = 0.698, -- 26
	["assets/sprites/villagers/villager_kung_fu_walk_05.png"] = 0.694, -- 27
	["assets/sprites/villagers/villager_kung_fu_walk_06.png"] = 0.694, -- 28
	["assets/sprites/villagers/villager_militia_attack_01.png"] = 1.579, -- 29
	["assets/sprites/villagers/villager_militia_attack_02.png"] = 1.714 -- 30
} -- 30
--- 取某帧的显示倍率；表里没有就是 1。
function ____exports.frameScaleOf(path) -- 34
	local k = ____exports.FRAME_SCALE[path] -- 35
	return k == nil and 1 or k -- 36
end -- 34
return ____exports -- 34
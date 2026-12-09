--!strict
-- Animation hooks. Every move that needs a real animation calls
-- AnimHooks.fire(actor, name, params) at the moment it starts. Nothing here
-- plays an animation: the animation player (owned by the animation work,
-- built on shared/AnimData) registers one handler per side with
-- AnimHooks.setHandler and returns true for every name it plays.
--
-- When no handler is registered, or the handler returns false, the caller
-- falls back to the procedural stand-in (shared/Rig poses and the server's
-- brawl puppet), so the game is always playable.
--
-- The module is required separately on the server and on each client, so a
-- handler must be registered on both: the server fires hooks for the boss,
-- the client fires hooks for the player's own character.
--
-- Names
--   <Boss>_Atk_<AttackId>      boss attack. Fired with phase "Windup"
--                              (duration = seconds until impact, hit = index),
--                              "Strike" and "Recover" (duration).
--   <Boss>_<State>             Recoil, Broken, BrokenEnd, Death, PhaseChange, Idle.
--   Crone_<Move>               player moves, see AnimHooks.Crone below.
--   <Actor>_<Script>_<Stage>   brawl beats for Crone and the boss. Fired with
--                              phase "Intro" (duration), "Prompt" (duration,
--                              speed = slow motion scale) and "Result"
--                              (verdict, anim = the outcome's Anim suffix).
--   <CutsceneId>               cutscenes (for example Grell_HandCut), fired on
--                              both fighters with phase "Cutscene" (duration).
-- AnimHooks.catalog lists every name the current data can fire.

local AnimHooks = {}

export type Params = {
	phase: string?,
	duration: number?, -- seconds the phase lasts (time to impact for a wind-up)
	speed: number?, -- playback scale (slow motion)
	progress: number?, -- 0..1 for meter-driven poses (the lift)
	hit: number?, -- hit index inside a combo
	verdict: string?, -- "Success" | "Perfect" | "Fail" | deflect verdicts
	anim: string?, -- outcome animation suffix
	other: Model?, -- the other fighter
}

export type Handler = (actor: Model, name: string, params: Params) -> boolean

local handler: Handler? = nil

-- Player moves fired by the client.
AnimHooks.Crone = {
	Light1 = "Crone_Light1",
	Light2 = "Crone_Light2",
	Light3 = "Crone_Light3",
	Heavy = "Crone_Heavy",
	Guard = "Crone_Guard",
	GuardEnd = "Crone_GuardEnd",
	Deflect = "Crone_Deflect",
	Dodge = "Crone_Dodge",
	Heal = "Crone_Heal",
	Crit = "Crone_Crit",
	Stagger = "Crone_Stagger",
	GuardBreak = "Crone_GuardBreak",
	Death = "Crone_Death",
	RageOn = "Crone_RageOn",
	SwordBreak = "Crone_SwordBreak",
	Disarm = "Crone_Disarm",
}

-- Boss states fired by the server as <Boss>_<State>.
AnimHooks.BossStates = { "Idle", "Recoil", "Broken", "BrokenEnd", "Death", "PhaseChange" }

function AnimHooks.setHandler(fn: Handler?)
	handler = fn
end

function AnimHooks.hasHandler(): boolean
	return handler ~= nil
end

-- Returns true when a registered handler played it (skip the stand-in).
function AnimHooks.fire(actor: Model?, name: string, params: Params?): boolean
	local fn = handler
	if not fn or not actor then
		return false
	end
	local ok, handled = pcall(fn, actor, name, params or {})
	if not ok then
		warn("[AnimHooks] handler failed for " .. name .. ": " .. tostring(handled))
		return false
	end
	return handled == true
end

function AnimHooks.attack(bossId: string, attackId: string): string
	return bossId .. "_Atk_" .. attackId
end

function AnimHooks.state(actorId: string, state: string): string
	return actorId .. "_" .. state
end

function AnimHooks.brawl(actorId: string, scriptId: string, stageId: string): string
	return actorId .. "_" .. scriptId .. "_" .. stageId
end

-- Every hook name the given boss definitions can fire, sorted. Used by the
-- unit tests and to print the list for the animation work.
function AnimHooks.catalog(bosses: { [string]: any }): { string }
	local seen: { [string]: boolean } = {}
	for _, name in AnimHooks.Crone :: { [string]: string } do
		seen[name] = true
	end
	for bossId, def in bosses do
		for _, state in AnimHooks.BossStates do
			seen[AnimHooks.state(bossId, state)] = true
		end
		for _, phase in def.Phases do
			for _, attackId in phase.Attacks do
				seen[AnimHooks.attack(bossId, attackId)] = true
			end
		end
		for scriptId, brawlScript in def.Brawls do
			for stageId in brawlScript.Stages do
				seen[AnimHooks.brawl(bossId, scriptId, stageId)] = true
				seen[AnimHooks.brawl("Crone", scriptId, stageId)] = true
			end
		end
		for _, events in { def.Enter, def.Exit } do
			for _, event in events do
				if event.Cutscene then
					seen[event.Cutscene] = true
				end
			end
		end
	end
	local names: { string } = {}
	for name in seen do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

return AnimHooks

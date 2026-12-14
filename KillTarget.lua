-- AllForOne: kill target helper (arena 2s / 3s / solo queue)
-- Scores every enemy and marks one KILL (and, when it matters, their healer CC), with the
-- reasons next to the enemy frame and on the nameplate. It can announce changes in party chat.
--
-- What raises a score: low health, PvP trinket used, big defensives on cooldown, weak
-- defensive kit (class/spec), no stun diminishing returns yet, their healer crowd-controlled.
-- What lowers it: immune right now (Divine Shield, Ice Block, Deterrence, Cyclone...), a
-- defensive up. Your team counts too: who your teammates are already hitting, Mass Dispel /
-- Shattering Throw (when ready) make Ice Block and Divine Shield removable, cloth targets are
-- better for melee teams, and defensives that only stop spells (Cloak, Anti-Magic Shell) or
-- only physical damage (Evasion, Hand of Protection) count by your team's kind of damage.
-- Their healer's protection cooldowns (Pain Suppression, Guardian Spirit...) on cooldown make
-- everyone on their team easier.
-- It only knows what the addon can see (cooldowns, auras, health, DR) — no positioning or
-- line of sight — so it's a strong hint, not an order.
local _, ns = ...
local colors = ns.colors
local U = ns.U
local GetTime = GetTime

local HEALER_SPECS = { Holy = true, Discipline = true, Restoration = true }

-- How easy each spec is to kill on its own (higher = squishier / fewer escapes)
local BASE = {
	WARLOCK = { _ = 26 },
	HUNTER = { _ = 22 },
	MAGE = { _ = 18 },
	ROGUE = { _ = 12 },
	WARRIOR = { _ = 20, Fury = 22, Protection = 4 },
	DEATHKNIGHT = { _ = 8 },
	PALADIN = { _ = 8, Retribution = 12, Holy = 0, Protection = 2 },
	PRIEST = { _ = 15, Shadow = 24, Discipline = 0, Holy = 6 },
	DRUID = { _ = 14, Balance = 22, Feral = 12, Restoration = 0 },
	SHAMAN = { _ = 18, Elemental = 25, Enhancement = 18, Restoration = 10 },
}

-- Big defensives per class: each one we've seen used (on cooldown) makes them easier to kill
local DEFENSIVES = {
	WARRIOR = { 871 },                    -- Shield Wall
	PALADIN = { 642, 498 },               -- Divine Shield, Divine Protection
	HUNTER = { 19263 },                   -- Deterrence
	ROGUE = { 31224, 26669, 26889 },      -- Cloak of Shadows, Evasion, Vanish
	PRIEST = { 33206, 47585, 47788 },     -- Pain Suppression, Dispersion, Guardian Spirit
	DRUID = { 22812, 61336 },             -- Barkskin, Survival Instincts
	SHAMAN = { 30823 },                   -- Shamanistic Rage
	MAGE = { 45438 },                     -- Ice Block
	DEATHKNIGHT = { 48792, 48707, 49039 }, -- Icebound Fortitude, Anti-Magic Shell, Lichborne
	WARLOCK = {},
}

-- Active right now: hard immunities force a SWAP; the rest just lower the score
local IMMUNE = { 642, 45438, 19263, 10278 } -- Divine Shield, Ice Block, Deterrence, Hand of Protection
local IMMUNE_DEBUFFS = { 33786 }             -- Cyclone: no damage gets through either
-- { score lowered by, "magic" = only stops spells / "physical" = only stops physical damage }
local REDUCERS = {
	[31224] = { 30, "magic", immune = true }, [48707] = { 30, "magic" }, [26669] = { 15, "physical" }, -- Cloak, Anti-Magic Shell, Evasion
	[47585] = { 40 }, [33206] = { 40 }, [47788] = { 30 }, [48792] = { 20 }, [871] = { 30 },
	[22812] = { 10 }, [61336] = { 20 }, [498] = { 25 }, [30823] = { 15 },
}
-- the same kinds for a defensive on cooldown (Cloak down means little to a melee team)
local DEF_KIND = { [31224] = "magic", [48707] = "magic", [26669] = "physical" }
-- their healer's cooldowns that protect a teammate: on cooldown, the others are easier
local EXTERNALS = {
	{ 33206, 10 }, { 47788, 10 }, { 6940, 6 }, { 10278, 8, "physical" },
} -- Pain Suppression, Guardian Spirit, Hand of Sacrifice, Hand of Protection (only stops physical)

local names = {}   -- built at login: spell id -> localized name
local function N(id)
	if not names[id] then names[id] = GetSpellInfo(id) or tostring(id) end
	return names[id]
end

----------------------------------------------------------------------
-- Reading an enemy
----------------------------------------------------------------------
local function Enemies()
	local list = {}
	for i = 1, 5 do
		local u = "arena" .. i
		if U.Exists(u) and not U.Dead(u) then list[#list + 1] = { unit = u, n = i } end
	end
	return list
end

local function HasAura(unit, id, filter)
	if ns.testing then
		local f = ns.fakeKillAuras and ns.fakeKillAuras[unit]
		return f and f[id]
	end
	return UnitAura(unit, N(id), nil, filter) ~= nil
end

local function IsCCd(unit)
	if ns.testing then return ns.fakeKillCC and ns.fakeKillCC[unit] end
	for i = 1, 40 do
		local name = UnitAura(unit, i, "HARMFUL")
		if not name then break end
		local cc = ns.CC[name]
		if cc and (ns.ccPriority[cc.cat] or 0) >= 6 then return true end
	end
end

local function Read(e)
	local u = e.unit
	e.guid = U.GUID(u)
	e.class = U.Class(u)
	e.name = U.Name(u) or ("arena" .. e.n)
	e.full = (not ns.testing and ns.FullName and ns:FullName(u)) or e.name
	e.history = ns.EnemyHistory and ns:EnemyHistory(e.full) or nil
	e.spec = e.guid and ns.specs[e.guid]
	e.healer = e.spec and HEALER_SPECS[e.spec] or false
	local cur, max = U.Health(u)
	e.hp = (max and max > 0) and (cur / max) or 1
	local used = e.guid and ns.trinkets[e.guid]
	e.trinketDown = used and (used + ns.trinketCooldown > GetTime()) or false
	e.ccd = IsCCd(u)
	e.drinking = U.Drinking(u)
	-- defensives on cooldown
	e.downs = {}
	local cds = e.guid and ns.cds[e.guid]
	local now = GetTime()
	for _, id in ipairs(DEFENSIVES[e.class or ""] or {}) do
		local c = cds and cds[N(id)]
		if c and c.start and c.start + c.dur > now then e.downs[#e.downs + 1] = { id = id, name = N(id) } end
	end
	-- immune / defensive up right now
	e.immune, e.immuneId, e.ups = nil, nil, {}
	for _, id in ipairs(IMMUNE) do
		if HasAura(u, id) then e.immune, e.immuneId = N(id), id break end
	end
	if not e.immune then
		for _, id in ipairs(IMMUNE_DEBUFFS) do
			if HasAura(u, id, "HARMFUL") then e.immune, e.immuneId = N(id), id break end
		end
	end
	for id, r in pairs(REDUCERS) do
		if HasAura(u, id) then e.ups[#e.ups + 1] = { amount = r[1], kind = r[2], immune = r.immune, id = id } end
	end
	-- how many of your teammates are hitting it (you and healers left out: you may be
	-- targeting someone to crowd-control them)
	e.teamOn = 0
	if not ns.testing then
		for i = 1, 4 do
			local p = "party" .. i
			if UnitExists(p) and not UnitIsDeadOrGhost(p) and not HEALER_SPECS[ns.specs[UnitGUID(p) or ""] or ""]
				and UnitExists(p .. "target") and UnitIsUnit(p .. "target", u) then
				e.teamOn = e.teamOn + 1
			end
		end
	end
	-- stun diminishing returns
	e.stunDR = 0
	for _, d in ipairs(ns:GetDR(e.guid)) do
		if d.cat == "stun" or d.cat == "kidney" then e.stunDR = math.max(e.stunDR, d.count) end
	end
end

local function Bracket(n)
	return n <= 2 and 2 or 3
end

----------------------------------------------------------------------
-- Your team: what it's good at changes who the best kill is
----------------------------------------------------------------------
local MELEE_CLASS = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true }
local MELEE_SPEC = { Retribution = true, Enhancement = true, Feral = true }
local CASTER_CLASS = { MAGE = true, WARLOCK = true }
local CASTER_SPEC = { Shadow = true, Elemental = true, Balance = true }
local CLOTH = { MAGE = true, WARLOCK = true, PRIEST = true }
local REMOVABLE = { [45438] = true, [642] = true } -- Ice Block, Divine Shield (Mass Dispel / Shattering Throw)

local function MySpec()
	local best, pts
	for i = 1, 3 do
		local name, _, p = GetTalentTabInfo(i)
		if name and p and (not pts or p > pts) then best, pts = name, p end
	end
	return ns:SpecName(best)
end

-- a teammate's spell is usable: they're alive and it's off cooldown (you: from the game;
-- teammates: from what the cooldown tracker saw)
local function Ready(u, spell)
	if U.Dead(u) then return false end
	if u == "player" then
		if not GetSpellInfo(spell) then return false end -- you don't have it
		local start, dur = GetSpellCooldown(spell)
		return not start or start == 0 or dur <= 1.5 or start + dur - GetTime() <= 1.5
	end
	local g = U.GUID(u)
	local c = g and ns.cds[g] and ns.cds[g][spell]
	return not (c and c.start and c.start + c.dur > GetTime())
end

local function Team()
	local t = { melee = 0, physical = 0, casters = 0, removers = {} }
	for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
		if U.Exists(u) and not U.Dead(u) then
			local class = U.Class(u)
			local spec = (u == "player") and MySpec() or ns.specs[U.GUID(u) or ""]
			if not HEALER_SPECS[spec or ""] then
				if MELEE_CLASS[class] or MELEE_SPEC[spec or ""] then
					t.melee = t.melee + 1
					t.physical = t.physical + 1
				elseif class == "HUNTER" then
					t.physical = t.physical + 1
				elseif CASTER_CLASS[class] or CASTER_SPEC[spec or ""] then
					t.casters = t.casters + 1
				end
			end
			-- abilities that remove Ice Block / Divine Shield, when they can be used now
			if class == "PRIEST" and Ready(u, N(32375)) then t.removers[#t.removers + 1] = N(32375) end   -- Mass Dispel
			if class == "WARRIOR" and Ready(u, N(64382)) then t.removers[#t.removers + 1] = N(64382) end  -- Shattering Throw
		end
	end
	t.canRemove = #t.removers > 0
	t.mostlyPhysical = t.physical > t.casters
	-- how much of your damage is physical (0..1; unknown = half)
	local all = t.physical + t.casters
	t.physShare = all > 0 and (t.physical / all) or 0.5
	return t
end

-- how much a spell-only / physical-only defensive matters against your team (0..1)
local function Factor(kind, team)
	if not kind then return 1 end
	local p = team and team.physShare or 0.5
	return kind == "physical" and p or (1 - p)
end

----------------------------------------------------------------------
-- Scoring
----------------------------------------------------------------------
local function Score(e, enemies, team)
	local reasons = {}
	local base = BASE[e.class or ""] or { _ = 15 }
	local s = base[e.spec or "_"] or base._
	if e.healer then s = s - 12 end
	-- 2s: a sturdy DPS next to a healer makes the healer the better kill
	if e.healer and Bracket(#enemies) == 2 then
		for _, o in ipairs(enemies) do
			if o ~= e and not o.healer then
				local ob = BASE[o.class or ""] or { _ = 15 }
				if (ob[o.spec or "_"] or ob._) <= 12 then s = s + 14; reasons[#reasons + 1] = "partner too tanky" end
			end
		end
	end
	s = s + (1 - e.hp) * 60
	if e.hp < 0.6 then reasons[#reasons + 1] = floor(e.hp * 100 + 0.5) .. "%" end
	if e.trinketDown then s = s + 20; reasons[#reasons + 1] = "trinket down" end
	for _, d in ipairs(e.downs) do
		local f = Factor(DEF_KIND[d.id], team)
		s = s + 12 * f
		if f >= 0.5 then reasons[#reasons + 1] = d.name .. " down" end
	end
	-- their healer's protection on cooldown: nobody can save this one with it
	local now = GetTime()
	for _, o in ipairs(enemies) do
		local cds = o ~= e and o.guid and ns.cds[o.guid]
		if cds then
			for _, x in ipairs(EXTERNALS) do
				local c = cds[N(x[1])]
				if c and c.start and c.start + c.dur > now then
					local f = Factor(x[3], team)
					s = s + x[2] * f
					if f >= 0.5 then reasons[#reasons + 1] = N(x[1]) .. " down" end
				end
			end
		end
	end
	-- your teammates are already on it
	if (e.teamOn or 0) > 0 then
		s = s + 8 * e.teamOn
		reasons[#reasons + 1] = e.teamOn > 1 and ("your team is on it (" .. e.teamOn .. ")") or "your team is on it"
	end
	if e.stunDR == 0 then s = s + 6 elseif e.stunDR >= 2 then s = s - 8 end
	for _, o in ipairs(enemies) do
		if o ~= e and o.healer and o.ccd then s = s + 15; reasons[#reasons + 1] = "healer CC'd" break end
	end
	if e.healer and e.drinking then s = s + 30; reasons[#reasons + 1] = "drinking" end
	-- what you've seen from this player in your last 50 arenas (arena analyzer)
	if e.history then
		s = s + e.history.bonus
		if e.history.reason then reasons[#reasons + 1] = e.history.reason end
	end
	-- your team
	if team then
		-- you can strip their big immunity: it's a weaker escape than it looks
		if team.canRemove and (e.class == "MAGE" or e.class == "PALADIN") then
			s = s + 6
			if not e.immune then reasons[#reasons + 1] = (e.class == "MAGE" and N(45438) or N(642)) .. " removable" end
		end
		-- two or more melee on your team: cloth targets melt
		if team.melee >= 2 and CLOTH[e.class or ""] then
			s = s + 8
			reasons[#reasons + 1] = "cloth vs your melee"
		end
	end
	-- a defensive up right now (the strongest one, by your team's kind of damage); Cloak of
	-- Shadows against a team doing only spell damage is as good as immune
	local reduce = 0
	for _, r in ipairs(e.ups) do
		local f = Factor(r.kind, team)
		reduce = math.max(reduce, r.amount * f)
		if r.immune and f >= 1 and team and (team.physical + team.casters) > 0 and not e.immune then
			e.immune, e.immuneId = N(r.id), r.id
		end
	end
	s = s - reduce
	-- immune right now
	e.hardImmune, e.removableImmune = false, false
	if e.immune then
		if REMOVABLE[e.immuneId] and team and team.canRemove then
			-- don't swap: remove it (the cross stays; the reason says how)
			e.removableImmune = true
			reasons[#reasons + 1] = e.immune .. ": " .. table.concat(team.removers, " / ")
		elseif e.immuneId == 10278 and team and not team.mostlyPhysical then
			-- Hand of Protection only stops physical damage: a caster team can keep going
		else
			s = s - 1000
			e.hardImmune = true
		end
	end
	if #reasons == 0 then reasons[1] = e.healer and "healer" or "fewest defensives" end
	e.score, e.reasons = s, reasons
end

----------------------------------------------------------------------
-- Markers on the enemy frames + nameplates
----------------------------------------------------------------------
-- A raid-marker style sign on the enemy's health bar, just left of the health %: red cross = KILL, blue square = CC.
-- Switching the kill target simply moves the cross. Hover the frame to see why.
local KILL_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7" -- red cross
local CC_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_6"   -- blue square
ns.KILL_ICON, ns.CC_ICON = KILL_ICON, CC_ICON

local marks = {}
local function Mark(row)
	if marks[row] then return marks[row] end
	local holder = CreateFrame("Frame", nil, row.health or row)
	holder:SetAllPoints(row.health or row)
	holder:SetFrameLevel((row.health or row):GetFrameLevel() + 3)
	local m = holder:CreateTexture(nil, "OVERLAY")
	m:SetSize(26, 26)
	-- right next to the health percentage
	if row.hpText then
		m:SetPoint("RIGHT", row.hpText, "LEFT", -4, 0)
	else
		m:SetPoint("CENTER", holder, "CENTER", 0, 0)
	end
	m:Hide()
	m.holder = holder
	marks[row] = m
	-- the reasons go in the frame's tooltip
	row:HookScript("OnEnter", function(self)
		if self.killWhy and self.killWhy ~= "" and GameTooltip:IsOwned(self) then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(self.killKind and ("|T" .. (self.killKind == "CC" and CC_ICON or KILL_ICON) .. ":14|t " .. self.killKind) or "AllForOne", 1, 1, 1)
			GameTooltip:AddLine(self.killWhy, 0.75, 0.76, 0.78, true)
			GameTooltip:Show()
		end
	end)
	return m
end

local function ShowMark(row, kind, why)
	local m = Mark(row)
	row.killWhy, row.killKind = why, kind
	if not kind then m:Hide() return end
	m:SetTexture(kind == "CC" and CC_ICON or KILL_ICON)
	m:Show()
end

----------------------------------------------------------------------
-- Party chat
----------------------------------------------------------------------
-- Messages are short on purpose:  "Kill Warrior"  /  "Switch Priest"
--   Kill   = the first call of the match, once the helper knows enough (see below)
--   Switch = only when YOU target the helper's new kill target (you confirm the swap)
local lastSent, lastOther = 0, 0
local announced -- GUID of the enemy we last called

local function Say(msg)
	if ns.db.announceKill == false or ns.testing then return end
	if not ns:InArena() then return end
	local now = GetTime()
	-- a teammate with AllForOne just called it: don't double up
	if now - lastOther < 3 or now - lastSent < 2 then return end
	if (GetNumPartyMembers and GetNumPartyMembers() or 0) == 0 then return end
	lastSent = now
	SendChatMessage(msg, "PARTY")
	return true
end

ns:On("CHAT_MSG_PARTY", function(_, msg, author)
	if msg and (msg:find("^Kill ") or msg:find("^Switch ")) and author ~= UnitName("player") then lastOther = GetTime() end
end)

-- "Warrior", or "Grimtusk Warrior" when the enemy team has two of that class
local function Label(e)
	local _, class = UnitClass(e.unit)
	local text = UnitClass(e.unit) or e.class or "?"
	local same = 0
	for i = 1, 5 do
		local u = "arena" .. i
		if UnitExists(u) and select(2, UnitClass(u)) == class then same = same + 1 end
	end
	if same > 1 then text = (UnitName(e.unit) or "") .. " " .. text end
	return text
end

----------------------------------------------------------------------
-- Main loop
----------------------------------------------------------------------
local killUnit, ccUnit
local SWITCH_MARGIN = 15

-- The first call waits until the helper knows enough, whichever comes first:
--   * every enemy's spec is known (healers usually show it with their form or first heal)
--   * the fight starts (the first hit or debuff between the teams): you need a target now
--   * 10 seconds after the gates open
-- Never in the starting room. After a /reload inside an arena (no gates message) the clock
-- starts when the enemies show up. Until the call the cross just follows the best score (no
-- "clearly better" rule), so the call is made with everything known by then.
local CALL_MAX = 10
local gatesAt, countdown, firstSeen, fightAt, settledAt
local function Settled(enemies)
	if ns.testing or settledAt then return true end
	local from = gatesAt or (not countdown and firstSeen)
	if not from then return false end
	local now = GetTime()
	local ready = fightAt ~= nil or now >= from + CALL_MAX
	if not ready then
		-- every enemy seen, and every one's spec known
		local size = (GetNumPartyMembers and GetNumPartyMembers() or 0) + 1
		local known = 0
		for _, e in ipairs(enemies) do
			if e.guid and ns.specs[e.guid] then known = known + 1 end
		end
		ready = #enemies >= size and known >= #enemies
	end
	if ready then settledAt = now end
	return ready
end
-- the fight started: the first hit (or debuff, like a Sap or Cheap Shot opener) between the teams
local HOSTILE, OURS = COMBATLOG_OBJECT_REACTION_HOSTILE or 0x40, 0x7 -- ours: you / party / raid
ns:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, _, event, _, _, srcFlags, _, _, dstFlags, _, _, _, auraType)
	if fightAt or settledAt or not (gatesAt or firstSeen) or not (srcFlags and dstFlags) then return end
	if not (event:find("_DAMAGE$") or (event == "SPELL_AURA_APPLIED" and auraType == "DEBUFF")) then return end
	local band = bit.band
	if (band(srcFlags, HOSTILE) > 0 and band(dstFlags, OURS) > 0) or (band(dstFlags, HOSTILE) > 0 and band(srcFlags, OURS) > 0) then
		fightAt = GetTime()
	end
end)
ns:On("CHAT_MSG_BG_SYSTEM_NEUTRAL", function(_, msg)
	if not msg or not ns:InArena() then return end
	local lower = msg:lower()
	if lower:find("has begun") then
		gatesAt = gatesAt or GetTime()
	elseif lower:find("begin") then
		countdown = true -- still in the starting room
	end
end)
local leftFor -- the kill target we left only because it went immune (back to it when it ends)

-- full = new match / left the arena: forget what was called too
local function Clear(full)
	killUnit, ccUnit, leftFor = nil, nil, nil
	if full then announced, gatesAt, countdown, firstSeen, fightAt, settledAt = nil, nil, nil, nil, nil, nil end
	ns.killName, ns.ccName = nil, nil
	for row, m in pairs(marks) do m:Hide(); row.killWhy = nil end
end

local function Update()
	if ns.db.killHelper == false or not ns.frames or not ns.frames.arena then Clear() return end
	if not ns:InArena() and not ns.testing then Clear(true) return end
	local enemies = Enemies()
	if #enemies == 0 then Clear() return end
	firstSeen = firstSeen or GetTime()
	for _, e in ipairs(enemies) do Read(e) end
	-- the "clearly better" rule only starts after the first call: the call itself uses the best score
	local settled = settledAt ~= nil or ns.testing
	Settled(enemies)
	local team = Team()
	for _, e in ipairs(enemies) do Score(e, enemies, team) end

	local best, current
	for _, e in ipairs(enemies) do
		if not best or e.score > best.score then best = e end
		if e.unit == killUnit then current = e end
	end
	local pick, swapReason = best, nil
	if settled and current and current ~= best then
		if current.removableImmune then
			pick = current -- stay on them and strip the immunity
		elseif current.hardImmune then
			swapReason = current.immune .. " on #" .. current.n
			leftFor = current.guid
		elseif best.score < current.score + SWITCH_MARGIN and (best.teamOn or 0) <= (current.teamOn or 0) then
			pick = current -- not clearly better: don't flip-flop (unless your team already went for it)
		end
	end
	-- the target we left for an immunity (Ice Block, Cyclone...): back to it as soon as it can
	-- be hit again, unless someone else is clearly better by then
	if leftFor and not swapReason then
		for _, e in ipairs(enemies) do
			if e.guid == leftFor and not e.hardImmune then
				if pick and pick ~= e and e.score >= pick.score - SWITCH_MARGIN then pick = e end
				leftFor = nil
			end
		end
	end
	if pick.hardImmune then pick = nil end -- everyone immune: no call

	-- CC: their healer, when your kill target is getting low
	local cc
	if pick and pick.hp < 0.6 then
		for _, e in ipairs(enemies) do
			if e ~= pick and e.healer and not e.immune and not e.ccd then cc = e break end
		end
	end

	-- first call of the match: once the helper knows enough; later changes wait for you to target them
	local newKill = pick and pick.unit or nil
	if pick and not announced and Settled(enemies) then
		if Say("Kill " .. Label(pick)) then announced = pick.guid end
	end
	local newCC = cc and cc.unit or nil
	killUnit, ccUnit = newKill, newCC
	ns.killName = pick and pick.name or nil
	ns.ccName = cc and cc.name or nil

	-- markers
	for i, row in ipairs(ns.frames.arena) do
		local u = "arena" .. i
		if pick and u == pick.unit then
			ShowMark(row, "KILL", swapReason and ("swap: " .. swapReason) or table.concat(pick.reasons, " · "))
		elseif cc and u == cc.unit then
			ShowMark(row, "CC", "healer · your kill target is low")
		else
			-- known player: a note from past games, in the tooltip
			local note
			for _, x in ipairs(enemies) do
				if x.unit == u and x.history then note = format("faced %d× · died first %d×", x.history.games, x.history.diedFirst) end
			end
			ShowMark(row, nil, note)
		end
	end
end
ns.UpdateKillTarget = Update

local acc = 0
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, e)
	acc = acc + e
	if acc < 0.5 then return end
	acc = 0
	local ok, err = pcall(Update)
	if not ok then ns:Report(err) end
end)
ticker:Hide()

ns:Listen("LOGIN", function()
	ticker:Show()
end)
ns:On("PLAYER_ENTERING_WORLD", function() Clear(true) end)

-- you targeted the helper's new kill target: tell the party to switch
ns:On("PLAYER_TARGET_CHANGED", function()
	if not killUnit or not UnitExists("target") or not UnitIsUnit("target", killUnit) then return end
	local guid = UnitGUID(killUnit)
	if not announced or guid == announced then return end
	local e = { unit = killUnit, name = UnitName(killUnit) or killUnit, class = select(2, UnitClass(killUnit)) }
	if Say("Switch " .. Label(e)) then announced = guid end
end)

-- AllForOne: combat-log trackers (trinkets, cooldowns, DR, specs, auras by GUID)
local _, ns = ...
local GetTime, UnitGUID, band = GetTime, UnitGUID, bit.band
local PLAYER_FLAG = COMBATLOG_OBJECT_TYPE_PLAYER or 0x400

ns.unitOf = {}     -- guid -> unit token (pets map to their owner)
ns.specs = {}      -- guid -> spec name
ns.cds = {}        -- guid -> { [spellName] = { start, dur, icon } }
ns.trinkets = {}   -- guid -> time the PvP trinket was used
ns.dr = {}         -- guid -> { [category] = { count, reset, icon, active } }
ns.auras = {}      -- guid -> { [spellName] = { icon, dur, expires, cc, mine, dispel } }
ns.nameToGUID = {} -- player name (no realm) -> guid
ns.cdOrder = {}    -- guid -> spell names in display order (icons never change slots)
ns.talents = {}    -- guid -> { [talent name] = rank, spec = ... } for inspected party members
ns.ownerOf = {}    -- guid -> { owner guid, class }: kept even when the unit token goes away
                   -- (stealth, out of sight, target changes), so casts are never lost
ns.DR_RESET = 18

local tokens = { "player", "party1", "party2", "party3", "party4", "arena1", "arena2", "arena3", "arena4", "arena5" }
local petTokens = {
	pet = "player", partypet1 = "party1", partypet2 = "party2", partypet3 = "party3", partypet4 = "party4",
	arenapet1 = "arena1", arenapet2 = "arena2", arenapet3 = "arena3", arenapet4 = "arena4", arenapet5 = "arena5",
}
local lookupTokens = { "target", "focus", "mouseover", "player", "party1", "party2", "party3", "party4",
	"arena1", "arena2", "arena3", "arena4", "arena5", "targettarget", "focustarget" }

local function ShortName(name)
	return name and name:match("^[^%-]+") or name
end

function ns:UpdateUnitMap()
	wipe(ns.unitOf)
	for _, u in ipairs(tokens) do
		local g = UnitGUID(u)
		if g then
			ns.unitOf[g] = u
			local _, c = UnitClass(u)
			ns.ownerOf[g] = { guid = g, class = c }
			if UnitIsPlayer(u) then ns.nameToGUID[ShortName(UnitName(u))] = g end
		end
	end
	for pet, owner in pairs(petTokens) do
		local g = UnitGUID(pet)
		if g then
			ns.unitOf[g] = owner
			local og = UnitGUID(owner)
			local _, c = UnitClass(owner)
			if og then ns.ownerOf[g] = { guid = og, class = c } end
		end
	end
	ns:Send("UNITMAP")
end

-- Find any unit token currently pointing at this GUID
function ns:FindUnit(guid)
	if not guid then return nil end
	for _, u in ipairs(lookupTokens) do
		if UnitGUID(u) == guid then return u end
	end
end

-- Exact aura data when the unit is visible to us
local function ReadAura(unit, spellName, mineOnly)
	for i = 1, 40 do
		local name, _, icon, count, dispel, duration, expires, caster = UnitAura(unit, i, "HARMFUL")
		if not name then return end
		if name == spellName and (not mineOnly or caster == "player") then
			return icon, duration, expires, dispel, count
		end
	end
end

----------------------------------------------------------------------
-- Player spec from talents
----------------------------------------------------------------------
local function UpdatePlayerSpec()
	local best = ns:TopTree(false) -- your active talent group (dual spec)
	local g = UnitGUID("player")
	if g and best then
		ns.specs[g] = ns:SpecName(best)
		ns:Send("SPEC", g)
	end
end

----------------------------------------------------------------------
-- Getters used by frames and nameplates
----------------------------------------------------------------------
-- Display order for a unit: its class's "always" spells first, then its spec's spells once
-- the spec is known, then other cooldowns in the order they were first used.
local function AddName(order, name)
	for _, n in ipairs(order) do
		if n == name then return end
	end
	order[#order + 1] = name
end
local function OrderFor(guid, class)
	local order = ns.cdOrder[guid]
	if not order then
		order = { hasClass = class ~= nil }
		for _, rec in ipairs(class and ns.classCooldowns[class] or {}) do
			if rec.always then order[#order + 1] = rec.name end
		end
		ns.cdOrder[guid] = order
	elseif class and not order.hasClass then
		-- made before the class was known: put the class's spells in front now
		order.hasClass = true
		local i = 1
		for _, rec in ipairs(ns.classCooldowns[class] or {}) do
			if rec.always then
				local found
				for _, n in ipairs(order) do if n == rec.name then found = true break end end
				if not found then table.insert(order, i, rec.name); i = i + 1 end
			end
		end
	end
	local spec = guid and ns.specs[guid]
	if spec and class and order.spec ~= spec then
		local old = order.spec
		order.spec = spec
		-- the spec was corrected: drop the old spec's talent spells (unless they were really used)
		if old then
			local used = ns.cds[guid] or {}
			for i = #order, 1, -1 do
				local rec = ns.CD[class .. ":" .. order[i]]
				if rec and rec.spec and rec.spec[old] and not rec.spec[spec] and not used[order[i]] then
					table.remove(order, i)
				end
			end
		end
		for _, rec in ipairs(ns.classCooldowns[class] or {}) do
			if rec.spec and rec.spec[spec] then AddName(order, rec.name) end
		end
	end
	return order
end

-- Cooldown length for this unit. Party members (talents read by inspecting them): exact,
-- from the untalented length minus their talents. Others: the usual value for their spec.
local function Duration(rec, guid)
	local t = guid and ns.talents[guid]
	if t then
		local d = rec.base or rec.cd
		for _, m in ipairs(rec.talents or {}) do
			local rank = t[m.talent]
			if rank and rank > 0 then
				if m.sec then
					d = d - m.sec * rank
				elseif m.pct then
					d = d * (1 - (m.pct[rank] or m.pct[#m.pct]) / 100)
				end
			end
		end
		return d
	end
	local spec = guid and ns.specs[guid]
	return (spec and rec.cdBySpec and rec.cdBySpec[spec]) or rec.cd
end
ns.CooldownLength = Duration

-- Spec or talents learned after a cooldown started: give the running timers their real length
local function Retime(guid)
	local list = guid and ns.cds[guid]
	local known = guid and ns.ownerOf[guid]
	local class = known and known.class
	if not list then return end
	for name, u in pairs(list) do
		local rec = (class and ns.CD[class .. ":" .. name]) or ns.Racial[name]
		if rec then u.dur = Duration(rec, guid) end
	end
	ns:Send("COOLDOWN", guid)
end

function ns:NoteCooldownUsed(guid, class, name)
	AddName(OrderFor(guid, class), name)
end

-- Your own cooldowns: exact, straight from the game, only spells you know (all of them)
local function OwnCooldowns(class)
	local out = {}
	for _, rec in ipairs(class and ns.classCooldowns[class] or {}) do
		if GetSpellInfo(rec.name) then -- by name: only returns something for spells in your spellbook
			local start, duration = GetSpellCooldown(rec.name)
			local active = start and start > 0 and duration and duration > 1.5
			out[#out + 1] = { icon = rec.icon, start = active and start or nil, dur = active and duration or nil }
		end
	end
	return out
end

-- Cooldowns to show under a unit's frame: every one, no cap (the frame makes room)
function ns:GetCooldowns(guid, class, unit)
	if unit == "player" and not ns.testing then return OwnCooldowns(class) end
	local out = {}
	if not guid then return out end
	local used = ns.cds[guid] or {}
	local now = GetTime()
	for _, name in ipairs(OrderFor(guid, class)) do
		local rec = (class and ns.CD[class .. ":" .. name]) or ns.Racial[name]
		if rec then
			local u = used[name]
			local active = u and (u.start + u.dur > now)
			out[#out + 1] = { icon = rec.icon, start = active and u.start or nil, dur = active and u.dur or nil }
		end
	end
	return out
end

function ns:GetDR(guid)
	local out = {}
	local states = guid and ns.dr[guid]
	if not states then return out end
	local now = GetTime()
	for cat, s in pairs(states) do
		if s.active or s.reset > now then
			-- while the crowd control is still on, the reset is an estimate: its end + 18s
			local full = s.active and s.ccEnds and (s.ccEnds + ns.DR_RESET) or (not s.active and s.reset) or nil
			out[#out + 1] = { cat = cat, count = s.count, reset = s.reset, icon = s.icon, active = s.active, full = full }
		else
			states[cat] = nil
		end
	end
	table.sort(out, function(a, b) return a.cat < b.cat end)
	return out
end

-- Highest-priority CC on a GUID, and my own debuffs on it
function ns:GetAuras(guid)
	local list = guid and ns.auras[guid]
	if not list then return nil, {} end
	local now = GetTime()
	local best, bestPrio, mine = nil, -1, {}
	for name, a in pairs(list) do
		if a.expires and a.expires < now then
			list[name] = nil
		else
			if a.cc then
				local p = ns.ccPriority[a.cc] or 0
				if p > bestPrio then best, bestPrio = a, p end
			end
			if a.mine then mine[#mine + 1] = a end
		end
	end
	ns:Sort(mine, function(x, y) return (ns:AuraTime(x.expires) or 1e9) < (ns:AuraTime(y.expires) or 1e9) end)
	return best, mine
end

----------------------------------------------------------------------
-- Combat log
----------------------------------------------------------------------
-- Who used it: the unit token when we have one, else what we remembered about that GUID,
-- else the combat log itself (any player: class straight from the GUID)
local function CooldownOwner(srcGUID, srcFlags)
	local owner = ns.unitOf[srcGUID]
	local g = owner and UnitGUID(owner)
	if g then return g, select(2, UnitClass(owner)) end
	local known = ns.ownerOf[srcGUID]
	if known then return known.guid, known.class end
	if srcFlags and band(srcFlags, PLAYER_FLAG) > 0 and GetPlayerInfoByGUID then
		local _, class = GetPlayerInfoByGUID(srcGUID)
		if class then
			ns.ownerOf[srcGUID] = { guid = srcGUID, class = class }
			return srcGUID, class
		end
	end
end

-- fromAura: the buff/debuff showed up but we never saw the cast (out of range, missed event):
-- start the cooldown only if it isn't already running, so the timer is never restarted
local function StartCooldown(srcGUID, srcFlags, spellName, spellId, fromAura)
	local ownerGUID, class = CooldownOwner(srcGUID, srcFlags)
	if not ownerGUID or not spellName then return end
	local now = GetTime()
	-- the same cast can arrive twice (combat log + the unit's own cast event): count it once
	local last = ns.cds[ownerGUID] and ns.cds[ownerGUID][spellName]
	if last and now - last.start < 1.5 then return end
	if ns.Trinket[spellName] and ns.trinkets[ownerGUID] and now - ns.trinkets[ownerGUID] < 1.5 then return end
	if fromAura then
		local rec = class and ns.CD[class .. ":" .. spellName] or ns.Racial[spellName]
		local u = ns.cds[ownerGUID] and ns.cds[ownerGUID][spellName]
		if not rec or (u and u.start + u.dur > now) then return end
	end
	if ns.Trinket[spellName] then
		ns.trinkets[ownerGUID] = now
		ns:Send("COOLDOWN", ownerGUID)
		return
	end
	ns.cds[ownerGUID] = ns.cds[ownerGUID] or {}
	-- Preparation / Cold Snap / Readiness: clear what they reset
	local reset = ns.Resets[spellName]
	if reset == "all" then
		-- every class cooldown (Readiness): racials and the ones it leaves alone keep running
		local keep = ns.ResetKeeps[spellName] or {}
		for n in pairs(ns.cds[ownerGUID]) do
			if class and ns.CD[class .. ":" .. n] and not keep[n] then ns.cds[ownerGUID][n] = nil end
		end
	elseif reset then
		for _, n in ipairs(reset) do ns.cds[ownerGUID][n] = nil end
	end
	local rec = class and ns.CD[class .. ":" .. spellName] or ns.Racial[spellName]
	if rec then
		ns.cds[ownerGUID][spellName] = { start = now, dur = Duration(rec, ownerGUID), icon = rec.icon }
		ns:NoteCooldownUsed(ownerGUID, class, spellName)
		-- shared cooldowns (frost traps): the others are blocked just as long
		for _, other in ipairs(ns.Shares[spellName] or {}) do
			local r2 = other ~= spellName and class and ns.CD[class .. ":" .. other]
			local cur = r2 and ns.cds[ownerGUID][other]
			if r2 and not (cur and cur.start + cur.dur > now + Duration(r2, ownerGUID)) then
				ns.cds[ownerGUID][other] = { start = now, dur = Duration(r2, ownerGUID), icon = r2.icon }
			end
		end
	end
	if rec or reset then ns:Send("COOLDOWN", ownerGUID) end
	ns:NoteSpec(ownerGUID, class, spellName)
end

-- A spec-only spell / talent buff / proc seen from a player (or their pet) sets their spec.
function ns:NoteSpec(guid, class, spellName)
	local spec = guid and spellName and ns.Spec[spellName]
	if not spec then return end
	if not class and GetPlayerInfoByGUID then class = select(2, GetPlayerInfoByGUID(guid)) end
	if spec.class ~= class or ns.specs[guid] == spec.spec then return end
	if ns.talents[guid] then return end -- inspected: we already know exactly
	ns.specs[guid] = spec.spec
	Retime(guid)
	ns:Send("SPEC", guid)
end

-- Who really did it: pets count for their owner (arena / party pets via the unit map)
local function SpecSource(srcGUID, srcFlags)
	local owner = ns.unitOf[srcGUID]
	if owner then
		local g = UnitGUID(owner)
		if g then return g, select(2, UnitClass(owner)) end
	end
	if srcFlags and band(srcFlags, PLAYER_FLAG) > 0 then return srcGUID end
end
local SPEC_EVENTS = {
	SPELL_CAST_START = true, SPELL_CAST_SUCCESS = true, SPELL_SUMMON = true, SPELL_DAMAGE = true,
	SPELL_PERIODIC_DAMAGE = true, SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true, SPELL_AURA_APPLIED = true,
	SPELL_AURA_REFRESH = true, SPELL_MISSED = true, SPELL_ENERGIZE = true, SPELL_INTERRUPT = true,
}

-- Talent auras / forms on an enemy (Shadowform, Tree of Life, Moonkin, Trueshot...): read as
-- soon as you can see them, before they cast anything
local function ScanSpec(unit)
	if not (UnitExists(unit) and UnitIsPlayer(unit)) then return end
	for i = 1, 40 do
		local name, _, _, _, _, _, _, caster = UnitAura(unit, i, "HELPFUL")
		if not name then break end
		-- the buff tells us about whoever cast it (self-buffs: this unit; Trueshot / Moonkin
		-- auras: their teammate). Unknown caster: skip, it could be a teammate of the same class.
		if caster and ns.Spec[name] and UnitExists(caster) and UnitIsPlayer(caster) then
			ns:NoteSpec(UnitGUID(caster), select(2, UnitClass(caster)), name)
		end
	end
end
ns.ScanSpec = ScanSpec

----------------------------------------------------------------------
-- Diminishing returns icon: if YOU have a spell in that category, the DR icon is always your
-- spell (only the counter and timer change). Otherwise it's the last crowd control that landed.
----------------------------------------------------------------------
ns.myDRIcon = {} -- category -> icon of your own spell in it
-- spells you cast whose crowd control aura has a different name
local CAST_TO_AURA = { [11578] = 7922, [100] = 7922 } -- Charge -> Charge Stun
local function ScanMyCC()
	wipe(ns.myDRIcon)
	if not (ns.CC and ns.drCategories and GetNumSpellTabs and GetSpellName) then return end
	local alias = {}
	for cast, aura in pairs(CAST_TO_AURA) do
		local c, a = GetSpellInfo(cast), GetSpellInfo(aura)
		if c and a then alias[c] = a end
	end
	local function Add(name, icon)
		local cc = name and (ns.CC[name] or ns.CC[alias[name] or ""])
		if cc and ns.drCategories[cc.cat] and not ns.myDRIcon[cc.cat] then
			ns.myDRIcon[cc.cat] = icon or cc.icon
		end
	end
	-- your spellbook
	for tab = 1, GetNumSpellTabs() do
		local _, _, offset, count = GetSpellTabInfo(tab)
		for i = (offset or 0) + 1, (offset or 0) + (count or 0) do
			local name = GetSpellName(i, BOOKTYPE_SPELL or "spell")
			if name then Add(name, GetSpellTexture and GetSpellTexture(i, BOOKTYPE_SPELL or "spell")) end
		end
	end
	-- your pet (Seduction, Spell Lock...)
	local petCount = HasPetSpells and HasPetSpells()
	if petCount then
		for i = 1, petCount do
			local name = GetSpellName(i, BOOKTYPE_PET or "pet")
			if name then Add(name, GetSpellTexture and GetSpellTexture(i, BOOKTYPE_PET or "pet")) end
		end
	end
end
local function Rescan() local ok, err = pcall(ScanMyCC); if not ok then ns:Report(err) end end
ns:Listen("LOGIN", Rescan)
ns:On("SPELLS_CHANGED", Rescan)          -- learned a spell, respec, dual-spec swap
ns:On("PET_BAR_UPDATE", Rescan)          -- pet summoned / changed
ns:On("PLAYER_TALENT_UPDATE", Rescan)

local function AuraApplied(dstGUID, spellId, spellName, mine, refresh)
	local cc = ns.CC[spellName]
	if not cc and not mine then return end
	local now = GetTime()
	local unit = ns:FindUnit(dstGUID)
	local icon, duration, expires, dispel
	if unit then icon, duration, expires, dispel = ReadAura(unit, spellName, mine and not cc) end
	if not icon then
		local _, _, sicon = GetSpellInfo(spellId)
		icon = sicon
		duration = cc and cc.dur or nil
		expires = duration and (now + duration) or (now + 30)
		dispel = cc and cc.dispel or nil
	end
	if duration == 0 then duration, expires = nil, nil end
	ns.auras[dstGUID] = ns.auras[dstGUID] or {}
	local a = ns.auras[dstGUID][spellName] or {}
	a.icon, a.dur, a.expires, a.dispel = icon, duration, expires, dispel or (cc and cc.dispel)
	a.cc = cc and cc.cat or nil
	a.mine = a.mine or mine
	a.noTimer = (duration == nil)
	ns.auras[dstGUID][spellName] = a

	if cc and ns.drCategories[cc.cat] then
		ns.dr[dstGUID] = ns.dr[dstGUID] or {}
		local s = ns.dr[dstGUID][cc.cat]
		if not s or (not s.active and s.reset < now) then
			s = { count = 0 }
			ns.dr[dstGUID][cc.cat] = s
		end
		s.count = s.count + 1
		s.active = true
		s.reset = math.huge
		s.ccEnds = expires -- when this crowd control should end (the 18s reset starts then)
		s.icon = ns.myDRIcon[cc.cat] or icon -- your spell if you have one in this category
		ns:Send("DR", dstGUID)
	end
	ns:Send("AURAS", dstGUID)
end

local function AuraRemoved(dstGUID, spellName)
	local list = ns.auras[dstGUID]
	if list and list[spellName] then
		list[spellName] = nil
		ns:Send("AURAS", dstGUID)
	end
	local cc = ns.CC[spellName]
	if cc and ns.dr[dstGUID] then
		local s = ns.dr[dstGUID][cc.cat]
		if s then
			s.active = false
			s.reset = GetTime() + ns.DR_RESET
			ns:Send("DR", dstGUID)
		end
	end
end

ns:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, _, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName, _, extra1)
	ns.logAt = GetTime()
	if srcName and srcFlags and band(srcFlags, PLAYER_FLAG) > 0 then ns.nameToGUID[ShortName(srcName)] = srcGUID end
	if dstName and dstFlags and band(dstFlags, PLAYER_FLAG) > 0 then ns.nameToGUID[ShortName(dstName)] = dstGUID end

	if SPEC_EVENTS[event] and spellName and ns.Spec[spellName] then
		local g, class = SpecSource(srcGUID, srcFlags)
		if g then ns:NoteSpec(g, class, spellName) end
	end

	if event == "SPELL_CAST_SUCCESS" or event == "SPELL_SUMMON" then
		StartCooldown(srcGUID, srcFlags, spellName, spellId)
	elseif event == "SPELL_AURA_APPLIED" or event == "SPELL_AURA_REFRESH" then
		if event == "SPELL_AURA_APPLIED" and spellName then StartCooldown(srcGUID, srcFlags, spellName, spellId, true) end
		if extra1 == "DEBUFF" then
			AuraApplied(dstGUID, spellId, spellName, srcGUID == UnitGUID("player"), event == "SPELL_AURA_REFRESH")
		end
	elseif event == "SPELL_AURA_REMOVED" or event == "SPELL_AURA_BROKEN" or event == "SPELL_AURA_BROKEN_SPELL" then
		AuraRemoved(dstGUID, spellName)
	elseif event == "SPELL_INTERRUPT" then
		ns:Send("INTERRUPTED", dstGUID, spellName)
	elseif event == "UNIT_DIED" then
		ns.auras[dstGUID] = nil
		ns:Send("AURAS", dstGUID)
	end
end)

----------------------------------------------------------------------
-- Second source: the units' own cast events. Party members, arena enemies and their pets
-- report finished casts directly, so a cooldown counts even when the combat log misses it.
----------------------------------------------------------------------
local CAST_UNITS = {}
for _, u in ipairs(tokens) do if u ~= "player" then CAST_UNITS[u] = true end end
for pet, owner in pairs(petTokens) do if owner ~= "player" then CAST_UNITS[pet] = true end end

----------------------------------------------------------------------
-- 3.3.5 bug: the combat log can stop reaching addons until it's cleared (CombatLogClearEntries).
-- Then cooldowns, trinkets and DR are all missed. Watch for it all the time, in combat or not:
--  * someone we track finished a cast but no combat log event came within a second -> stuck
--  * in combat and not one combat log event for 6 seconds -> stuck
----------------------------------------------------------------------
ns.logAt = 0
local checkFrom, lastFix = nil, 0
local function InPvP()
	local _, kind = IsInInstance()
	return kind == "arena" or kind == "pvp"
end
function ns:FixCombatLog(minGap)
	if not CombatLogClearEntries or GetTime() - lastFix < (minGap or 3) then return end
	lastFix = GetTime()
	ns.logFixes = (ns.logFixes or 0) + 1
	CombatLogClearEntries()
end
local watchdog, wdAcc = CreateFrame("Frame"), 0
watchdog:SetScript("OnUpdate", function(_, e)
	wdAcc = wdAcc + e
	if wdAcc < 0.25 then return end
	wdAcc = 0
	local ok, err = pcall(function()
		local now = GetTime()
		if checkFrom then
			if ns.logAt >= checkFrom then
				checkFrom = nil
			elseif now - checkFrom > 1 then
				checkFrom = nil
				ns:FixCombatLog()
			end
		end
		if UnitAffectingCombat("player") and now - ns.logAt > 6 and InPvP() then ns:FixCombatLog(10) end
	end)
	if not ok and ns.Report then ns:Report(err) end
end)

ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, spellName)
	if not unit or not spellName then return end
	if (unit == "player" or CAST_UNITS[unit]) and not checkFrom and InPvP() then checkFrom = GetTime() end
	if not CAST_UNITS[unit] then return end
	local g = UnitGUID(unit)
	if g then StartCooldown(g, PLAYER_FLAG, spellName) end
end)

----------------------------------------------------------------------
-- Party members' talents (inspect): spec and exact cooldown lengths from the start of the
-- match. One teammate at a time, only when they're close enough and you aren't using the
-- inspect window yourself. Talent names are matched in English, so other client languages
-- keep the usual values instead.
----------------------------------------------------------------------
local englishClient = (GetLocale and GetLocale() or "enUS"):match("^en") ~= nil
local asking -- { unit, guid, at, spoiled }
local ourInspect, otherInspectAt = false, -10

-- Another addon (GearScore...) or you inspecting someone else: the next talents the game hands
-- out may be that player's, not our teammate's. Throw such a reply away and ask again later.
if NotifyInspect and hooksecurefunc then
	hooksecurefunc("NotifyInspect", function()
		if ourInspect then return end
		otherInspectAt = GetTime()
		if asking then asking.spoiled = true end
	end)
end

local function ReadInspect(p)
	local t, best, bestPts = {}, nil, 0
	local _, class = UnitClass(p.unit)
	local trees = class and ns.specNames and ns.specNames[class]
	local group = ns:TalentGroup(true) -- the spec they're playing, not their primary one
	for tab = 1, (GetNumTalentTabs(true, false) or 0) do
		local tabName, _, pts = GetTalentTabInfo(tab, true, false, group)
		-- someone else's talents slipped in: only take this class's trees
		if not (trees and tabName and trees[ns:SpecName(tabName)]) then return end
		if pts and pts > bestPts then best, bestPts = tabName, pts end
		for i = 1, (GetNumTalents(tab, true, false) or 0) do
			local name, _, _, _, rank = GetTalentInfo(tab, i, true, false, group)
			if name and rank and rank > 0 then t[name] = rank end
		end
	end
	if not best then return end -- the data isn't there (yet): asked again later
	t.spec = ns:SpecName(best)
	ns.talents[p.guid] = t
	ns.specs[p.guid] = t.spec
	Retime(p.guid)
	ns:Send("SPEC", p.guid)
end

local function InspectNext()
	if not (englishClient and NotifyInspect and CanInspect) then return end
	if asking and GetTime() - asking.at < 3 then return end
	asking = nil
	if InspectFrame and InspectFrame:IsShown() then return end
	if GetTime() - otherInspectAt < 2 then return end -- someone else's reply may still be coming
	if (GetNumPartyMembers and GetNumPartyMembers() or 0) == 0 then return end
	for i = 1, 4 do
		local u = "party" .. i
		local g = UnitGUID(u)
		if g and not ns.talents[g] and UnitIsPlayer(u) and (not UnitIsConnected or UnitIsConnected(u))
			and CanInspect(u) and CheckInteractDistance(u, 1) then
			asking = { unit = u, guid = g, at = GetTime() }
			ourInspect = true
			NotifyInspect(u)
			ourInspect = false
			return
		end
	end
end

ns:On("INSPECT_TALENT_READY", function()
	local p = asking
	if not p or UnitGUID(p.unit) ~= p.guid then return end
	asking = nil
	if p.spoiled then return end -- someone else was inspected meanwhile: ask again later
	ReadInspect(p)
	if ClearInspectPlayer and not (InspectFrame and InspectFrame:IsShown()) then ClearInspectPlayer() end
end)

-- Dual spec swap (Activate Primary / Secondary Spec, 5s cast): a teammate who switches after
-- we read them (often in the start room) is read again; anyone else's spec is found again
-- from their spells. Your own swap: ACTIVE_TALENT_GROUP_CHANGED.
local swapNames
local function IsSpecSwap(spellName)
	if not swapNames then
		swapNames = {}
		for _, id in ipairs({ 63644, 63645 }) do
			local name = GetSpellInfo(id)
			if name then swapNames[name] = true end
		end
	end
	return spellName and swapNames[spellName]
end
local function ForgetSpec(g)
	if not g or g == UnitGUID("player") or not (ns.specs[g] or ns.talents[g]) then return end
	ns.talents[g], ns.specs[g] = nil, nil
	if asking and asking.guid == g then asking = nil end
	ns:Send("SPEC", g)
end
ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, spellName)
	if unit and unit ~= "player" and IsSpecSwap(spellName) then ForgetSpec(UnitGUID(unit)) end
end)
ns:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, _, event, srcGUID, _, _, _, _, _, _, spellName)
	if event == "SPELL_CAST_SUCCESS" and IsSpecSwap(spellName) then ForgetSpec(srcGUID) end
end)

local inspectTicker, inspectAcc = CreateFrame("Frame"), 0
inspectTicker:SetScript("OnUpdate", function(_, e)
	inspectAcc = inspectAcc + e
	if inspectAcc < 1 then return end
	inspectAcc = 0
	local ok, err = pcall(InspectNext)
	if not ok and ns.Report then ns:Report(err) end
end)

----------------------------------------------------------------------
-- Keep the unit map fresh; reset state for every new arena/zone
----------------------------------------------------------------------
for _, ev in ipairs({ "PARTY_MEMBERS_CHANGED", "ARENA_OPPONENT_UPDATE", "UNIT_PET", "PLAYER_TARGET_CHANGED" }) do
	ns:On(ev, function() ns:UpdateUnitMap() end)
end

ns:On("PLAYER_ENTERING_WORLD", function()
	wipe(ns.cds); wipe(ns.trinkets); wipe(ns.dr); wipe(ns.auras); wipe(ns.cdOrder); wipe(ns.ownerOf)
	wipe(ns.talents) -- teammates may have switched talents: read again (in the start room)
	local mine = ns.specs[UnitGUID("player") or ""]
	wipe(ns.specs)
	ns:UpdateUnitMap()
	UpdatePlayerSpec()
	-- every arena / battleground starts with a clean, working combat log
	if InPvP() then ns:FixCombatLog(0) end
	if mine and not ns.specs[UnitGUID("player")] then ns.specs[UnitGUID("player")] = mine end
	ns:Send("REFRESH_ALL")
end)
ns:On("PLAYER_TALENT_UPDATE", UpdatePlayerSpec)
ns:On("ACTIVE_TALENT_GROUP_CHANGED", UpdatePlayerSpec)

-- enemy (and party) buffs: forms and talent auras tell the spec before the first cast
ns:On("UNIT_AURA", function(_, unit)
	if unit and (unit:match("^arena%d$") or unit:match("^party%d$")) then ScanSpec(unit) end
end)
ns:On("ARENA_OPPONENT_UPDATE", function(_, unit)
	if unit and unit:match("^arena%d$") then ScanSpec(unit) end
end)
ns:On("PLAYER_TARGET_CHANGED", function() ScanSpec("target") end)
ns:On("PLAYER_FOCUS_CHANGED", function() ScanSpec("focus") end)
ns:On("UPDATE_MOUSEOVER_UNIT", function() ScanSpec("mouseover") end)

----------------------------------------------------------------------
-- Arena only: crowd control and trinkets announced in party chat
--   you:      "I'm stunned - Kidney Shot 6s" / "Trinket used"
--   teammate: "Shade is feared - Psychic Scream 8s" / "Shade used trinket"
--   your CC:  "Polymorph on Vex 8s"
-- Roots are left out (too much spam); anything shorter than 2 seconds too.
----------------------------------------------------------------------
local ANNOUNCE_SKIP = { root = true }
local pending, lastSent = {}, {}
local function PartySay(msg)
	if not msg or not GetNumPartyMembers or GetNumPartyMembers() == 0 then return end
	local now = GetTime()
	if lastSent[msg] and now - lastSent[msg] < 1.5 then return end
	lastSent[msg] = now
	SendChatMessage(msg, "PARTY")
end
local function Pretty(label) return label and (label:sub(1, 1) .. label:sub(2):lower()) or "crowd controlled" end
-- seconds left on that aura (the server sends it a moment after the combat log event)
local function AuraLeft(unit, spell, fallback)
	if unit and UnitExists(unit) then
		local name, _, _, _, _, _, expires = UnitAura(unit, spell, nil, "HARMFUL")
		if name and type(expires) == "number" and expires > 0 then return expires - GetTime() end
	end
	return fallback
end
local announcer = CreateFrame("Frame")
announcer:Hide()
announcer:SetScript("OnUpdate", function(self)
	local now = GetTime()
	for i = #pending, 1, -1 do
		local p = pending[i]
		if now >= p.at then
			table.remove(pending, i)
			local left = AuraLeft(p.unit, p.spell, p.dur)
			if left and left >= 2 then PartySay(format(p.text, floor(left + 0.5))) end
		end
	end
	if #pending == 0 then self:Hide() end
end)
local function Queue(text, unit, spell, dur)
	pending[#pending + 1] = { at = GetTime() + 0.15, text = text, unit = unit, spell = spell, dur = dur }
	announcer:Show()
end

local function PartyUnit(guid)
	for i = 1, 4 do
		local u = "party" .. i
		if UnitGUID(u) == guid then return u end
	end
end

ns:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, _, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName)
	if ns.db.announceCC == false or not ns:InArena() or not spellName then return end
	local me = UnitGUID("player")
	if event == "SPELL_AURA_APPLIED" then
		local cc = ns.CC[spellName]
		if not cc or ANNOUNCE_SKIP[cc.cat] then return end
		local label = Pretty(ns.ccLabel[cc.cat])
		if dstGUID == me then
			Queue("I'm " .. label:lower() .. " - " .. spellName .. " %ds", "player", spellName, cc.dur)
		elseif PartyUnit(dstGUID) then
			local u = PartyUnit(dstGUID)
			Queue((UnitName(u) or dstName or "?") .. " is " .. label:lower() .. " - " .. spellName .. " %ds", u, spellName, cc.dur)
		elseif (srcGUID == me or srcGUID == UnitGUID("pet")) and dstFlags and bit.band(dstFlags, COMBATLOG_OBJECT_REACTION_HOSTILE or 0x40) > 0 then
			local u = ns.unitOf[dstGUID]
			-- your CC lasts less on a diminished target: read the real duration when we can
			local dur = cc.dur
			local s = ns.dr[dstGUID] and ns.dr[dstGUID][cc.cat]
			if s and s.count and s.count > 1 then dur = dur / (2 ^ (s.count - 1)) end
			Queue(spellName .. " on " .. (dstName and dstName:match("^[^-]+") or "?") .. " %ds", u, spellName, dur)
		end
	elseif event == "SPELL_CAST_SUCCESS" and ns.Trinket[spellName] then
		if srcGUID == me then
			PartySay("Trinket used")
		else
			local u = PartyUnit(srcGUID)
			if u then PartySay((UnitName(u) or srcName or "?") .. " used trinket") end
		end
	end
end)

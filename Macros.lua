-- AllForOne: extra macros
-- The game gives each character 18 macro slots plus 36 shared ones, and no addon can add more
-- of those. These macros live in AllForOne instead, so there's no limit on how many you make
-- (and no 255-character limit on a whole macro; each line still has the game's 255).
-- Each one can go:
--   * on any action bar button (bars 1-5): AllForOne puts its own button on top of that slot,
--     with the spell's icon, cooldown and range color, and the slot's keybind runs the macro.
--     Bar 1 works like normal macros: placed while in Cat Form / a stance, it belongs to that
--     form's page; placed in caster form, to the normal page (and bar page 1-6 you're on).
--     Like the game's bars, each talent spec has its own: placed in one spec, a macro's button
--     isn't there in the other (its key of its own works in both).
--   * on a key of its own.
-- A macro can sit on as many buttons as you like, like normal macros.
-- Kept per character. Changes apply right away, or right after combat.
local _, ns = ...
local colors = ns.colors

local MAX_LINE = 255
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
-- what the game shows on a button while its toggled spell is on (Prowl, Stealth, forms, auras)
local TOGGLE_ON = "Interface\\Icons\\Spell_Nature_WispSplode"
local SLOT_BARS = { -- what AllForOne calls bars 1-5, and the game's keybind for each button
	{ prefix = "ActionButton", command = "ACTIONBUTTON", label = "Bar 1", paged = true },
	{ prefix = "MultiBarBottomLeftButton", command = "MULTIACTIONBAR1BUTTON", label = "Bar 2" },
	{ prefix = "MultiBarBottomRightButton", command = "MULTIACTIONBAR2BUTTON", label = "Bar 3" },
	{ prefix = "MultiBarRightButton", command = "MULTIACTIONBAR3BUTTON", label = "Right bar 1" },
	{ prefix = "MultiBarLeftButton", command = "MULTIACTIONBAR4BUTTON", label = "Right bar 2" },
}
local TINT = {
	range = { 0.95, 0.25, 0.25 },
	power = { 0.30, 0.45, 1.00 },
	unusable = { 0.35, 0.35, 0.35 },
	normal = { 1, 1, 1 },
}

----------------------------------------------------------------------
-- Saved macros: AllForOneDB.extraMacros["Name-Realm"] = { { name, body, slot, key }, ... }
----------------------------------------------------------------------
local function List()
	ns.db.extraMacros = ns.db.extraMacros or {}
	local k = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
	ns.db.extraMacros[k] = ns.db.extraMacros[k] or {}
	return ns.db.extraMacros[k]
end

local function SlotInfo(slot)
	if not slot then return end
	for _, bar in ipairs(SLOT_BARS) do
		local n = slot:match("^" .. bar.prefix .. "(%d+)$")
		if n then return bar, tonumber(n) end
	end
end

-- where a macro sits: a list of { slot, bonus (form page), page (bar page), pageName }
-- (older saves kept one place on the macro itself: moved into the list)
local function Places(m)
	if m.slot then
		m.places = m.places or {}
		m.places[#m.places + 1] = { slot = m.slot, bonus = m.bonus, page = m.page, pageName = m.pageName }
		m.slot, m.bonus, m.page, m.pageName = nil, nil, nil, nil
	end
	m.places = m.places or {}
	return m.places
end

-- the talent spec showing now (1 / 2), and whether a place belongs to it. Places saved before
-- specs were kept (no spec) belong to the spec you were in at the next login.
local function Spec() return ns:TalentGroup() end
local function InSpec(place) return place.spec == nil or place.spec == Spec() end
local function DualSpec() return (GetNumTalentGroups and GetNumTalentGroups() or 1) > 1 end
-- a spec's name: its talent tree with the most points ("Feral Combat"), or "spec 2" when both
-- specs are the same tree or talents aren't known
local function SpecName(group)
	local function Top(g)
		local best, bestPts = nil, 0
		for i = 1, (GetNumTalentTabs and GetNumTalentTabs(false, false) or 0) do
			local name, _, pts = GetTalentTabInfo(i, false, false, g)
			if name and pts and pts > bestPts then best, bestPts = name, pts end
		end
		return best
	end
	local mine, other = Top(group), Top(group == 1 and 2 or 1)
	if mine and mine ~= other then return mine end
	return "spec " .. group
end

-- "Bar 2, button 5" / "Bar 1, button 3 (Cat Form)" / "Bar 1, button 3 (page 2)", and with two
-- specs, the other spec's places say so: "Bar 2, button 5 (Restoration)"
local function SlotLabel(m, everyForm)
	local bar, n = SlotInfo(m and m.slot)
	if not bar then return end
	local text = bar.label .. ", button " .. n
	if bar.paged and everyForm then
		text = text .. " (every form)"
	elseif bar.paged then
		if m.bonus then
			text = text .. " (" .. (m.pageName or ("form page " .. m.bonus)) .. ")"
		elseif (m.page or 1) ~= 1 then
			text = text .. " (page " .. m.page .. ")"
		end
	end
	if m.spec and m.spec ~= Spec() and DualSpec() then text = text .. " (" .. SpecName(m.spec) .. ")" end
	return text
end

-- same button of the same page, in the same spec?
local function SamePlace(a, b)
	return a.slot ~= nil and a.slot == b.slot and a.bonus == b.bonus and (a.page or 1) == (b.page or 1)
		and (a.spec == nil or b.spec == nil or a.spec == b.spec)
end

-- bar 1: when this macro's page is the one showing. Never in a vehicle or while mind
-- controlling: bar 1's keys then run the vehicle's / pet's abilities, like without AllForOne.
local ANY_FORM = "[bonusbar:1][bonusbar:2][bonusbar:3][bonusbar:4][bonusbar:5]"
local NOT_OURS = "[vehicleui][bonusbar:5]"
local function PageCondition(m, yes, no, everyForm)
	if everyForm then return format("%s %s; %s", NOT_OURS, no, yes) end -- "Bar 1 in every form"
	if m.bonus then return format("%s %s; [bonusbar:%d] %s; %s", NOT_OURS, no, m.bonus, yes, no) end
	return format("[vehicleui]%s %s; [actionbar:%d] %s; %s", ANY_FORM, no, m.page or 1, yes, no)
end

local function ShortKey(text)
	if not text or text == "" then return "" end
	text = text:gsub("BUTTON", "M"):gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD")
		:gsub("NUMPAD", "N"):gsub("SPACE", "Spc")
		:gsub("SHIFT%-", "S"):gsub("CTRL%-", "C"):gsub("ALT%-", "A")
	return text
end

----------------------------------------------------------------------
-- What the macro would do right now: the spell / item of its #showtooltip line or its first
-- /cast, /use or /castsequence line, with the conditions ([mod], [target=focus]...) evaluated
----------------------------------------------------------------------
local function Resolve(body)
	if not body or not SecureCmdOptionParse then return end
	-- "#showtooltip Cyclone" names the spell but not who it's cast on: keep it, and take the
	-- unit ([@focus], [@arena1], [target=party2]...) from the /cast line, so range is checked
	-- on that unit and not on your target
	local shown
	for line in body:gmatch("[^\r\n]+") do
		local cmd, args = line:match("^%s*([#/]%a+)%s*(.-)%s*$")
		cmd = cmd and cmd:lower()
		if (cmd == "#showtooltip" or cmd == "#show") and args ~= "" then
			local v, unit = SecureCmdOptionParse(args)
			if v and v ~= "" then
				if unit then return v, unit end
				shown = shown or v
			end
		elseif cmd == "/cast" or cmd == "/use" or cmd == "/castrandom" or cmd == "/userandom" then
			local v, unit = SecureCmdOptionParse(args)
			if v and v ~= "" then
				if cmd:find("random") then v = strtrim((strsplit(",", v))) end
				return shown or v, unit
			end
		elseif cmd == "/castsequence" and QueryCastSequence then
			local v, unit = SecureCmdOptionParse(args)
			if v and v ~= "" then
				local _, item, spell = QueryCastSequence(v)
				if spell or item then return shown or spell or item, unit end
			end
		end
	end
	return shown
end

-- kind ("spell" / "item" / "slot"), name, icon, cooldown start, duration, count, enable
-- (enable 0 = the cooldown starts later: Prowl / Stealth while you're in it, a potion in
-- combat... the game shows no swirl then)
local function Info(v)
	v = (v:gsub("^%s*!", "")) -- "/cast !Prowl": the ! only keeps it from being turned off
	local invSlot = tonumber(v)
	if invSlot then
		local start, dur, enable = GetInventoryItemCooldown("player", invSlot)
		return "slot", invSlot, GetInventoryItemTexture("player", invSlot), start, dur, nil, enable
	end
	-- "Mangle (Cat)()" -> "Mangle (Cat)", "Polymorph(Rank 1)" -> "Polymorph" (a name's own
	-- brackets like "(Cat)" stay: cutting them gave the talent's old, blurry Mangle icon)
	local plain = v:gsub("%(%)%s*$", "")
	plain = plain:gsub("%s*%([^()]*%d[^()]*%)%s*$", "")
	local icon = GetSpellTexture(plain) or GetSpellTexture(v)
	if icon then
		local start, dur, enable = GetSpellCooldown(plain)
		if not start then start, dur, enable = GetSpellCooldown(v) end
		return "spell", plain, icon, start, dur, nil, enable
	end
	local name, link, _, _, _, _, _, _, _, tex = GetItemInfo(v)
	if tex then
		local id = link and tonumber(link:match("item:(%d+)"))
		local start, dur, enable
		if id then start, dur, enable = GetItemCooldown(id) end
		return "item", name, tex, start, dur, GetItemCount(name), enable
	end
end

-- A toggled spell that is on right now: Prowl, Stealth, a form, a presence, an aura, an aspect.
-- The game turns such a button's icon into the swirl and lights it; a spell that's only cast
-- or queued (Heroic Strike...) or a buff that isn't a toggle (Barkskin...) doesn't count.
local function ToggleOn(name)
	for i = 1, (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0) do
		local _, formName, isActive = GetShapeshiftFormInfo(i)
		if formName == name then return isActive and true or false end
	end
	return (IsCurrentSpell and IsCurrentSpell(name) and UnitBuff("player", name)) and true or false
end

-- the macro's icon: the one you picked, else its #showtooltip / first spell or item (like the
-- game's question-mark icon), else a question mark
local function MacroIcon(m)
	if m.icon then return m.icon end
	local v = Resolve(m.body)
	local icon
	if v then
		local _, _, tex = Info(v)
		icon = tex
	end
	return icon or QUESTION
end

-- cut a text until it fits (so it never wraps onto a second line)
local function FitText(fs, text, width)
	text = text or ""
	fs:SetText(text)
	while #text > 1 and fs:GetStringWidth() > width do
		text = text:sub(1, -2)
		fs:SetText(text)
	end
end

----------------------------------------------------------------------
-- One secure button per macro: hidden when the macro is only on a key, drawn on top of the
-- bar slot when it's on a bar
----------------------------------------------------------------------
local runners, buttons = {}, {} -- one hidden button per macro (its own key); one per bar place
local StartCarry, EndCarry -- dragging macros onto / off bars (further down)

local function ShowTooltip(self)
	local m = self.macro
	if not m then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local v = Resolve(m.body)
	local kind, name = nil, nil
	if v then kind, name = Info(v) end
	if kind == "slot" then
		GameTooltip:SetInventoryItem("player", name)
	else
		local link = (kind == "spell" and GetSpellLink(name)) or (kind == "item" and select(2, GetItemInfo(name)))
		if link then GameTooltip:SetHyperlink(link) else GameTooltip:AddLine(m.name ~= "" and m.name or "Extra macro", 1, 1, 1) end
	end
	GameTooltip:AddLine("AllForOne extra macro" .. ((m.name and m.name ~= "") and (": " .. m.name) or ""), 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

local function NewButton(name)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:SetSize(36, 36)
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("type", "macro")
	b:Hide()
	local edge = b:CreateTexture(nil, "BACKGROUND")
	edge:SetTexture(0, 0, 0, 1)
	edge:SetPoint("TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", 1, -1)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints(b)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	b.cd:SetAllPoints(b)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture(1, 1, 1, 0.15)
	hl:SetAllPoints(b)
	local pushed = b:CreateTexture(nil, "OVERLAY")
	pushed:SetTexture(1, 1, 1, 0.25)
	pushed:SetAllPoints(b)
	b:SetPushedTexture(pushed)
	-- lit while its spell is on / queued: same as the real bar buttons (ActionBars.lua)
	b.active = b:CreateTexture(nil, "OVERLAY")
	b.active:SetAllPoints(b)
	b.active:SetTexture(colors.kick[1], colors.kick[2], colors.kick[3], 0.35)
	b.active:Hide()
	local top = CreateFrame("Frame", nil, b) -- text above the cooldown swirl
	top:SetAllPoints(b)
	top:SetFrameLevel(b.cd:GetFrameLevel() + 2)
	b.hotkey = ns:CreateText(top, 13, true, "RIGHT")
	b.hotkey:SetPoint("TOPRIGHT", -1, -2)
	b.label = ns:CreateText(top, 10, true, "CENTER")
	b.label:SetPoint("BOTTOM", 0, 2)
	b.label:SetHeight(11)
	b.count = ns:CreateText(top, 12, true, "RIGHT")
	b.count:SetPoint("BOTTOMRIGHT", -1, 2)
	b:SetScript("OnEnter", ShowTooltip)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- drag it to another button, or off the bars to take it off (Shift + drag when the action
	-- bars are locked, like normal buttons)
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnDragStart", function(self)
		if InCombatLockdown() or not self.macro then return end
		if GetCVar and GetCVar("lockActionBars") == "1" and not IsModifiedClick("PICKUPACTION") then return end
		StartCarry(self.macro, self.place)
		-- the button looks empty while you drag, like picking up a normal action
		self:SetAlpha(0)
		self.dragHidden = true
	end)
	b:SetScript("OnDragStop", function() EndCarry() end)
	-- something on the cursor (spell from the spellbook, item, normal macro): it replaces this
	-- macro on the button, like on a normal button
	b:SetScript("OnReceiveDrag", function(self) if ns.MacroReceiveOnto then ns.MacroReceiveOnto(self) end end)
	b:SetScript("PreClick", function(self)
		if not InCombatLockdown() and GetCursorInfo() and self.place then
			self.swapping = true
			self:SetAttribute("type", nil) -- this click places what's on the cursor instead
		end
	end)
	b:SetScript("PostClick", function(self)
		if not self.swapping then return end
		self.swapping = nil
		self:SetAttribute("type", "macro")
		if ns.MacroReceiveOnto then ns.MacroReceiveOnto(self) end
	end)
	return b
end

local function GetRunner(i)
	runners[i] = runners[i] or NewButton("AFOExtraMacro" .. i)
	return runners[i]
end
local function GetButton(k)
	buttons[k] = buttons[k] or NewButton("AFOExtraMacroSlot" .. k)
	return buttons[k]
end

-- the slot's own keybinds (read while our overrides are off, then remembered for the label)
local slotKeys = {}
local function SlotKeys(slot)
	local bar, n = SlotInfo(slot)
	if not bar then return {} end
	local keys = { GetBindingKey(bar.command .. n) }
	slotKeys[slot] = keys
	return keys
end

local function UpdateLook(b)
	local m = b.macro
	if not m then return end
	local v, unit = Resolve(m.body)
	local kind, name, icon, start, dur, count, enable
	if v then kind, name, icon, start, dur, count, enable = Info(v) end
	local on = kind == "spell" and ToggleOn(name)
	-- an icon you picked stays (like the game's macros); the automatic one turns into the swirl
	b.icon:SetTexture(m.icon or (on and TOGGLE_ON) or icon or QUESTION)
	start, dur, enable = start or 0, dur or 0, enable or 1
	if b.cdStart ~= start or b.cdDur ~= dur or b.cdEnable ~= enable then
		b.cdStart, b.cdDur, b.cdEnable = start, dur, enable
		CooldownFrame_SetTimer(b.cd, start, dur, enable)
	end
	-- lit like a normal button while the spell is on / queued (Prowl, Stealth, auto attack...)
	if on or (kind == "spell" and IsCurrentSpell and IsCurrentSpell(name)) then b.active:Show() else b.active:Hide() end
	local state = "normal"
	if ns.db.usableColors ~= false then
		local target = unit or "target"
		if kind == "spell" then
			local usable, noPower = IsUsableSpell(name)
			if IsSpellInRange(name, target) == 0 then state = "range"
			elseif noPower then state = "power"
			elseif not usable then state = "unusable" end
		elseif kind == "item" and IsItemInRange and IsItemInRange(name, target) == 0 then
			state = "range"
		end
	end
	local c = TINT[state]
	b.icon:SetVertexColor(c[1], c[2], c[3])
	local slot = b.place and b.place.slot
	local key = (slot and slotKeys[slot] and slotKeys[slot][1]) or (m.key ~= "" and m.key) or nil
	b.hotkey:SetText(ShortKey(key))
	if state == "range" then b.hotkey:SetTextColor(1, 0.3, 0.3) else b.hotkey:SetTextColor(1, 1, 1) end
	if b.labelFor ~= m.name then
		b.labelFor = m.name
		FitText(b.label, m.name, (b:GetWidth() or 36) - 4)
	end
	b.label:SetAlpha(ns.db.macroNames == false and 0 or 1)
	b.count:SetText((count and count > 1) and count or "")
end

-- keep icons, cooldowns and range colors fresh
local ticker, tickAcc = CreateFrame("Frame"), 0
ticker:SetScript("OnUpdate", function(_, e)
	tickAcc = tickAcc + e
	if tickAcc < 0.15 then return end
	tickAcc = 0
	for _, b in ipairs(buttons) do
		if b.macro and b:IsVisible() then
			local ok, err = pcall(UpdateLook, b)
			if not ok then ns:Report(err) end
		end
	end
end)

----------------------------------------------------------------------
-- Keys: a macro's own key, plus the keybind of the bar slot it sits on (override bindings:
-- your saved keybinds are left alone, AllForOne just takes those keys while it runs)
----------------------------------------------------------------------
local bindOwner = CreateFrame("Frame")
local bindGuard = 0
-- the button a key clicks: with "Cast on key press" on, a key-down button that clicks this one
-- (KeyPress.lua), so extra macros act on key press like the bars
local function KeyTarget(name) return ns.KeyDownTarget and ns.KeyDownTarget(name) or name end

local function ApplyBindings()
	bindGuard = GetTime()
	ClearOverrideBindings(bindOwner)
	-- bars 2-5: the slot's keys run the macro button on that slot (bar 1 has its binders)
	for _, b in ipairs(buttons) do
		local bar = b.place and SlotInfo(b.place.slot)
		if bar and not bar.paged then
			for _, key in ipairs(SlotKeys(b.place.slot)) do
				SetOverrideBindingClick(bindOwner, true, key, KeyTarget(b:GetName()), "LeftButton")
			end
		end
	end
	-- a macro's own key
	for i, m in ipairs(List()) do
		if m.key and m.key ~= "" then
			SetOverrideBindingClick(bindOwner, true, m.key, KeyTarget("AFOExtraMacro" .. i), "LeftButton")
		end
	end
end

-- Bar 1: the slot's keybind must reach the macro only while its page shows (in Cat Form the
-- same key belongs to the cat page). A secure handler switches the binding on and off with
-- the page, also in combat.
local function Binder(b)
	if b.binder then return b.binder end
	local f = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
	f:SetAttribute("button", b:GetName())
	f:SetAttribute("_onstate-page", [[
		self:ClearBindings()
		if newstate == "on" then
			local i = 1
			local key = self:GetAttribute("key" .. i)
			while key do
				self:SetBindingClick(true, key, self:GetAttribute("button"))
				i = i + 1
				key = self:GetAttribute("key" .. i)
			end
		end
	]])
	b.binder = f
	return f
end

local function StopPaging(b)
	if not b.paged then return end
	b.paged = nil
	UnregisterStateDriver(b, "visibility")
	if b.binder then
		UnregisterStateDriver(b.binder, "page")
		ClearOverrideBindings(b.binder)
	end
end

local function PlacePaged(b, m, n)
	local normal = _G["ActionButton" .. n]
	local bonus = _G["BonusActionButton" .. n]
	local anchor = (m.bonus and bonus) or normal -- m = the place
	local every = b.macro and b.macro.everyForm
	b:SetParent(normal:GetParent())
	b:SetAllPoints(anchor)
	b:SetFrameStrata(anchor:GetFrameStrata())
	b:SetFrameLevel(math.max(anchor:GetFrameLevel(), normal:GetFrameLevel(), bonus and bonus:GetFrameLevel() or 0) + 6)
	b.paged = true
	RegisterStateDriver(b, "visibility", PageCondition(m, "show", "hide", every))
	local binder = Binder(b)
	UnregisterStateDriver(binder, "page")
	ClearOverrideBindings(binder)
	local keys = SlotKeys(m.slot)
	for i = 1, 8 do binder:SetAttribute("key" .. i, keys[i]) end
	binder:SetAttribute("button", KeyTarget(b:GetName()))
	binder:SetAttribute("state-page", "init") -- so the driver below always applies its state
	RegisterStateDriver(binder, "page", PageCondition(m, "on", "off", every))
end

local function Place(b, m)
	local bar, n = SlotInfo(m and m.slot)
	local slot = m and m.slot and _G[m.slot]
	b:ClearAllPoints()
	if bar and bar.paged and slot then
		PlacePaged(b, m, n)
		return
	end
	StopPaging(b)
	if slot then
		b:SetParent(slot:GetParent())
		b:SetAllPoints(slot)
		b:SetFrameStrata(slot:GetFrameStrata())
		b:SetFrameLevel(slot:GetFrameLevel() + 6)
		b:Show()
	else
		b:SetParent(UIParent)
		b:SetPoint("CENTER")
		b:Hide()
	end
end

local function ApplyAll()
	local list = List()
	-- hidden runners: a macro's own key
	for i, m in ipairs(list) do
		local r = GetRunner(i)
		r.macro = m
		r:SetAttribute("macrotext", m.body or "")
		Place(r, nil)
	end
	for i = #list + 1, #runners do
		runners[i].macro = nil
		runners[i]:SetAttribute("macrotext", "")
	end
	-- one button for every bar place of every macro, in the spec showing now (the other spec's
	-- slots keep the game's own buttons and keys)
	local k = 0
	for _, m in ipairs(list) do
		for _, place in ipairs(Places(m)) do
			if InSpec(place) then
				k = k + 1
				local b = GetButton(k)
				b.macro, b.place, b.labelFor, b.cdStart, b.cdEnable = m, place, nil, nil, nil
				b:SetAlpha(1)
				b.dragHidden = nil
				b:SetAttribute("macrotext", m.body or "")
				Place(b, place)
			end
		end
	end
	for j = k + 1, #buttons do
		local b = buttons[j]
		b.macro, b.place = nil, nil
		b:SetAttribute("macrotext", "")
		Place(b, nil)
	end
	ApplyBindings()
end

-- every change goes through here: now, or right after combat
local function Apply()
	ns:SafeCall(ApplyAll)
end
ns.ApplyExtraMacros = Apply

ns:Listen("LOGIN", Apply)

-- places saved before specs were kept get one: the spec you're in once talents are known after
-- login, or, if you swap first, the spec you swapped away from
local function GiveSpec(group)
	if not ns.db or not group then return end
	for _, m in ipairs(List()) do
		for _, place in ipairs(Places(m)) do
			if place.spec == nil then place.spec = group end
		end
	end
end
local sorted
local function SortOld()
	if sorted or not ns.db or not ns:TopTree() then return end -- talents not known yet
	sorted = true
	GiveSpec(Spec())
end
ns:Listen("LOGIN", SortOld) -- after a /reload talents are already known
ns:On("PLAYER_TALENT_UPDATE", SortOld)
-- you switched specs (never in combat): that spec's macros on its bars
ns:On("ACTIVE_TALENT_GROUP_CHANGED", function(_, _, previous)
	if not ns.db then return end
	if not sorted then sorted = true; GiveSpec(previous) end
	Apply()
	if ns.RefreshMacroWindow then ns.RefreshMacroWindow() end
end)
-- you changed your keybinds: bar slots follow (but not for our own binding changes)
local lastKeys
local function KeySignature()
	local t = {}
	for _, bar in ipairs(SLOT_BARS) do
		for n = 1, 12 do
			local a, b2 = GetBindingKey(bar.command .. n)
			t[#t + 1] = (a or "") .. "," .. (b2 or "")
		end
	end
	return table.concat(t, ";")
end
ns:On("UPDATE_BINDINGS", function()
	if not ns.db or GetTime() - bindGuard < 1 then return end
	local sig = KeySignature()
	if sig == lastKeys then return end
	lastKeys = sig
	ns:SafeCall(ApplyAll)
end)

----------------------------------------------------------------------
-- The editor window
----------------------------------------------------------------------
local PAD, LISTW, ROWH, ROWS = 18, 300, 40, 13
local W, H = 1040, 720
local win, selected, pickers, capture
local Refresh

local function Text(parent, size, bold, color)
	local fs = ns:CreateText(parent, size, bold, "LEFT")
	if color then fs:SetTextColor(color[1], color[2], color[3]) end
	return fs
end

local function Button(parent, label, w, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, 26)
	ns:Skin(b)
	b.text = ns:CreateText(b, 13, true, "CENTER")
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function() b.text:SetTextColor(colors.kick[1], colors.kick[2], colors.kick[3]) end)
	b:SetScript("OnLeave", function() b.text:SetTextColor(1, 1, 1) end)
	return b
end

local function Status(text, warn)
	if not win then return end
	win.status:SetText(text or "")
	if warn then win.status:SetTextColor(1, 0.45, 0.35) else win.status:SetTextColor(colors.muted[1], colors.muted[2], colors.muted[3]) end
end

local function Current()
	local list = List()
	return selected and list[selected]
end

local function Saved()
	if InCombatLockdown() then
		Status("Saved. In combat: the change takes effect right after combat.")
	else
		Status("Saved.")
	end
end

-- typing: save to the list at once, apply to the button a moment after the last key
local applyAt
local function Changed()
	applyAt = GetTime() + 0.6
end

local function LongestLine(body)
	local longest = 0
	for line in (body or ""):gmatch("[^\r\n]+") do
		if #line > longest then longest = #line end
	end
	return longest
end

local function UpdateCounter()
	local m = Current()
	local body = m and m.body or ""
	local longest = LongestLine(body)
	local text = format("%d characters (no limit)  ·  longest line %d / %d", #body, longest, MAX_LINE)
	win.counter:SetText(text)
	if longest > MAX_LINE then win.counter:SetTextColor(1, 0.45, 0.35) else win.counter:SetTextColor(colors.muted[1], colors.muted[2], colors.muted[3]) end
end

-- the game's action slot under a place (bar 1 pages: 1-72 normal pages, 73-120 form pages;
-- bars 2-5 are pages 6, 5, 3, 4)
local MULTI_PAGE = { MultiBarBottomLeftButton = 6, MultiBarBottomRightButton = 5, MultiBarRightButton = 3, MultiBarLeftButton = 4 }
local function ActionIDFor(place)
	local bar, n = SlotInfo(place and place.slot)
	if not bar then return end
	if bar.paged then
		if place.bonus then return (6 + place.bonus - 1) * 12 + n end
		return ((place.page or 1) - 1) * 12 + n
	end
	local b = _G[place.slot]
	if b and type(b.action) == "number" then return b.action end
	return (MULTI_PAGE[bar.prefix] - 1) * 12 + n
end

local placedAt = 0 -- when a macro was last put on a button (the drop that did it is ignored)
local pickup = CreateFrame("Frame")
pickup:Hide()
pickup:SetScript("OnUpdate", function(self)
	self:Hide()
	local id = self.id
	self.id = nil
	if id and not InCombatLockdown() and not GetCursorInfo() and HasAction(id) then PickupAction(id) end
end)
local function PickupLater(id)
	pickup.id = id
	pickup:Show()
end

-- put a macro on a bar button (bar 1: on the page showing now: form / stance page, or bar page 1-6).
-- Like the game: what was on that button comes to the mouse so you can put it elsewhere
-- (another extra macro: on our drag icon; a spell, item or normal macro: on the game cursor).
local function PlaceOn(m, slotName, paged, moving)
	if not m or not slotName then return end
	local place = { slot = slotName, spec = Spec() }
	if paged then
		local offset = GetBonusBarOffset and GetBonusBarOffset() or 0
		if offset > 0 then
			place.bonus = offset
			local form = GetShapeshiftForm and GetShapeshiftForm() or 0
			if form > 0 and GetShapeshiftFormInfo then
				local _, formName = GetShapeshiftFormInfo(form)
				-- druids: Prowl has its own page (Cat Form = page 1, Cat Form + Prowl = page 2)
				local _, class = UnitClass("player")
				if class == "DRUID" and offset == 2 then formName = (formName or "Cat Form") .. " + " .. (GetSpellInfo(5215) or "Prowl") end
				place.pageName = formName
			end
		else
			place.page = GetActionBarPage and GetActionBarPage() or 1
		end
	end
	-- whatever sat on that button before (another macro, or this one) makes room;
	-- a macro dragged from another button leaves that one
	local displaced
	for _, other in ipairs(List()) do
		local places = Places(other)
		for i = #places, 1, -1 do
			if SamePlace(places[i], place) or places[i] == moving then
				if other ~= m and places[i] ~= moving then displaced = other end
				table.remove(places, i)
			end
		end
	end
	local places = Places(m)
	places[#places + 1] = place
	placedAt = GetTime()
	Apply()
	Refresh()
	local text = "On " .. SlotLabel(place, m.everyForm) .. ". Its keybind now runs this macro" ..
		((paged and not m.everyForm) and " while that page shows." or ".")
	if displaced and #Places(displaced) == 0 then
		StartCarry(displaced, nil, true, text .. " \"" .. (displaced.name or "") ..
			"\" was there: it's on your mouse now. Click a button to put it there, right-click to leave it off the bars.")
		return
	end
	-- the spell / item / macro that was in the game's slot: onto the cursor, like swapping buttons.
	-- One frame later: picked up during this mouse release, the game dropped it right back into
	-- the button under the mouse (the same button), so it never stayed on the cursor.
	local id = ActionIDFor(place)
	if id and HasAction(id) and not InCombatLockdown() and not GetCursorInfo() then
		PickupLater(id)
		text = text .. " What was on that button is on your cursor: click a button to put it there, or drop it on the ground to remove it."
	elseif #places > 1 then
		text = text .. " It's on " .. #places .. " buttons now."
	end
	Status(text)
end

local function RemovePlace(m, place)
	local places = Places(m)
	for i = #places, 1, -1 do
		if places[i] == place then table.remove(places, i) end
	end
end

-- which bar button is under the mouse (also empty, hidden ones)
local function SlotAtCursor()
	local x, y = GetCursorPosition()
	for _, bar in ipairs(SLOT_BARS) do
		for n = 1, 12 do
			local f = _G[bar.prefix .. n]
			local parent = f and f:GetParent()
			if parent and parent:IsVisible() then
				local sc = f:GetEffectiveScale()
				local l, r, t, btm = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
				if l and r and t and btm and x >= l * sc and x <= r * sc and y >= btm * sc and y <= t * sc then
					return bar.prefix .. n, bar.paged
				end
			end
		end
	end
end

-- drag and drop: an icon follows the mouse; let go over a bar button to put the macro there,
-- anywhere else (when it came from a bar) to take it off
local carry = CreateFrame("Frame", nil, UIParent)
carry:SetFrameStrata("TOOLTIP")
carry:SetSize(36, 36)
carry:Hide()
carry.icon = carry:CreateTexture(nil, "ARTWORK")
carry.icon:SetAllPoints(carry)
carry.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
carry.icon:SetAlpha(0.85)
-- dragging inside the macro list reorders it: the gap under the mouse (1 = before the first)
local function ListGapAtCursor()
	if not (win and win:IsShown() and win.listBox) then return end
	local box = win.listBox
	local x, y = GetCursorPosition()
	local sc = box:GetEffectiveScale()
	local l, r, t, btm = box:GetLeft(), box:GetRight(), box:GetTop(), box:GetBottom()
	if not (l and x >= l * sc and x <= r * sc and y >= btm * sc - ROWH * sc and y <= t * sc + ROWH * sc / 2) then return end
	local rows = math.max(0, math.min(ROWS, #List() - win.offset))
	local fromTop = (t * sc - y) / sc
	local gap = math.floor(fromTop / ROWH + 0.5)
	gap = math.max(0, math.min(rows, gap))
	return gap + 1 + win.offset, gap
end

local function MoveInList(m, gap)
	local list = List()
	local from
	for i, x in ipairs(list) do if x == m then from = i end end
	if not from then return end
	local to = gap
	if from < to then to = to - 1 end
	if to == from then return end
	table.remove(list, from)
	table.insert(list, to, m)
	selected = to
	Apply()
	Refresh()
	Status("Moved.")
end

-- the bar button under the mouse lights up while dragging, with the game's own button
-- highlight (the soft blue-white square you see dragging a spell from the spellbook)
local hover = CreateFrame("Frame", nil, UIParent)
hover:SetFrameStrata("FULLSCREEN_DIALOG")
hover:Hide()
hover.glow = hover:CreateTexture(nil, "OVERLAY")
hover.glow:SetAllPoints(hover)
hover.glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
hover.glow:SetBlendMode("ADD")

carry:SetScript("OnUpdate", function(self)
	local x, y = GetCursorPosition()
	local sc = UIParent:GetEffectiveScale()
	self:ClearAllPoints()
	self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / sc, y / sc)
	local slot = SlotAtCursor()
	local target = slot and _G[slot]
	if target then
		if hover.target ~= target then
			hover.target = target
			hover:ClearAllPoints()
			hover:SetAllPoints(target)
		end
		hover:Show()
	else
		hover.target = nil
		hover:Hide()
	end
	-- over the list (and dragged from it): a line shows where the macro will go
	if win and win.dropLine then
		local _, gap = nil, nil
		if self.fromList then _, gap = ListGapAtCursor() end
		if gap then
			win.dropLine:ClearAllPoints()
			win.dropLine:SetPoint("TOPLEFT", win.listBox, "TOPLEFT", 0, -(gap * ROWH) + 3)
			win.dropLine:Show()
		else
			win.dropLine:Hide()
		end
	end
end)
local carrying, carryFromBar -- the macro, and the place it was dragged from (if from a bar)

-- after a swap the macro rides on the mouse until the next click (like a spell on the cursor):
-- left-click puts it on the button under the mouse, right-click leaves it off the bars
local catcher = CreateFrame("Button", nil, UIParent)
catcher:SetAllPoints(UIParent)
catcher:SetFrameStrata("FULLSCREEN")
catcher:RegisterForClicks("AnyUp")
catcher:Hide()

StartCarry = function(m, fromBar, clickMode, message)
	if not m then return end
	if InCombatLockdown() then Status("Macros can't be moved in combat.", true) return end
	carrying, carryFromBar = m, fromBar
	carry.icon:SetTexture(MacroIcon(m))
	carry.fromList = not fromBar and not clickMode
	carry:Show()
	if clickMode then catcher:Show() else catcher:Hide() end
	Status(message or ("Let go over any action bar button." ..
		(fromBar and " Anywhere else takes it off that button." or " Or on the list to move it there.")))
end
-- a dragged button shows again (unless the drop moves / removes it: Apply redraws everything)
local function ShowDragged()
	for _, b in ipairs(buttons) do
		if b.dragHidden then b.dragHidden = nil; b:SetAlpha(1) end
	end
end

EndCarry = function()
	local m, fromBar = carrying, carryFromBar
	carrying, carryFromBar = nil, nil
	ShowDragged()
	local fromList = carry.fromList
	carry:Hide()
	catcher:Hide()
	if win and win.dropLine then win.dropLine:Hide() end
	hover.target = nil
	hover:Hide()
	if not m then return end
	local gap = fromList and ListGapAtCursor()
	if gap then return MoveInList(m, gap) end -- reordering works in combat too (it's only the list)
	if InCombatLockdown() then Status("Macros can't be moved in combat.", true) return end
	local slot, paged = SlotAtCursor()
	if slot then
		PlaceOn(m, slot, paged, fromBar)
	elseif fromBar then
		RemovePlace(m, fromBar)
		Apply()
		Refresh()
		Status("Taken off that button.")
	else
		Status("")
	end
end

-- drop the macro on the mouse without placing it
local function CancelCarry(message)
	carrying, carryFromBar = nil, nil
	ShowDragged()
	carry:Hide()
	catcher:Hide()
	if win and win.dropLine then win.dropLine:Hide() end
	hover.target = nil
	hover:Hide()
	Status(message)
end

catcher:SetScript("OnClick", function(_, button)
	if button == "RightButton" then
		CancelCarry("Left off the bars (it's still in your list).")
	else
		EndCarry()
	end
end)

-- a spell / item / normal macro dropped (or clicked) onto one of our macro buttons: it goes into
-- that button like on any other, and our macro comes onto the mouse to be put somewhere else
local function ReceiveOnto(b)
	if InCombatLockdown() or not GetCursorInfo() then return end
	if GetTime() - placedAt < 0.3 then return end -- the release that just put this macro here
	local m, place = b.macro, b.place
	local id = ActionIDFor(place)
	if not (m and place and id) then return end
	PlaceAction(id)
	RemovePlace(m, place)
	Apply()
	Refresh()
	StartCarry(m, nil, true, "\"" .. (m.name or "") ..
		"\" is on your mouse now: click a button to put it there, right-click to leave it off the bars.")
end
ns.MacroReceiveOnto = ReceiveOnto

local function StopPicking()
	if pickers then for _, p in ipairs(pickers) do p:Hide() end end
end

local function StopCapture()
	if capture then capture:Hide() end
end

-- a fight starts while you're placing a macro: stop, so every click goes to your bars and the
-- world again (the macro stays in your list; place it after the fight)
ns:On("PLAYER_REGEN_DISABLED", function()
	local picking = false
	if pickers then for _, p in ipairs(pickers) do if p:IsShown() then picking = true end end end
	if picking then StopPicking() end
	if carrying or carry:IsShown() or catcher:IsShown() then
		CancelCarry("Fight started: not placed. It's still in your list; place it after combat.")
	elseif picking then
		Status("Fight started: not placed. Place it after combat.")
	end
end)

-- click a button on any bar to put the macro there
local function StartPicking()
	local m = Current()
	if not m then return end
	if InCombatLockdown() then Status("Macros can't be placed in combat.", true) return end
	StopCapture()
	if not pickers then
		pickers = {}
		for _, bar in ipairs(SLOT_BARS) do
			for n = 1, 12 do
				local slot = _G[bar.prefix .. n]
				if slot then
					local p = CreateFrame("Button", nil, UIParent)
					p:SetFrameStrata("FULLSCREEN_DIALOG")
					p:SetAllPoints(slot)
					p.slotName = bar.prefix .. n
					p.paged = bar.paged
					p.bar = slot:GetParent()
					p.fill = p:CreateTexture(nil, "BACKGROUND")
					p.fill:SetAllPoints(p)
					p.edge = p:CreateTexture(nil, "BORDER")
					p.edge:SetPoint("TOPLEFT", 1, -1)
					p.edge:SetPoint("BOTTOMRIGHT", -1, 1)
					p.edge:SetTexture(0, 0, 0, 0.35)
					p.text = ns:CreateText(p, 11, true, "CENTER")
					p.text:SetPoint("CENTER")
					p:SetScript("OnClick", function(self)
						StopPicking()
						PlaceOn(Current(), self.slotName, self.paged)
					end)
					p:Hide()
					pickers[#pickers + 1] = p
				end
			end
		end
	end
	-- what's on each button now (bar 1: on the page showing now)
	local offset = GetBonusBarOffset and GetBonusBarOffset() or 0
	local here = { bonus = offset > 0 and offset or nil, page = offset > 0 and nil or (GetActionBarPage and GetActionBarPage() or 1) }
	local taken = {}
	for _, other in ipairs(List()) do
		for _, place in ipairs(Places(other)) do
			local bar = SlotInfo(place.slot)
			if not InSpec(place) then
				-- the other spec's: its bars aren't showing
			elseif not (bar and bar.paged) or (place.bonus == here.bonus and (place.page or 1) == (here.page or 1)) then
				taken[place.slot] = true
			end
		end
	end
	local shown = 0
	for _, p in ipairs(pickers) do
		if p.bar and p.bar:IsVisible() then
			if taken[p.slotName] then
				p.fill:SetTexture(colors.kick[1], colors.kick[2], colors.kick[3], 0.55)
				p.text:SetText("M")
			else
				p.fill:SetTexture(0.25, 0.85, 0.35, 0.45)
				p.text:SetText("")
			end
			p:Show()
			shown = shown + 1
		end
	end
	if shown == 0 then
		Status("No action bars are shown.", true)
	else
		Status("Click a button on any bar (orange = has a macro). On bar 1 it goes on the page showing now (Cat Form, a stance, or the normal bar), like normal macros.")
	end
end

-- press a key for the macro
local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }
local function KeyName(key)
	return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

local function SetKey(key)
	local m = Current()
	StopCapture()
	if not m or not key then return end
	for _, other in ipairs(List()) do
		if other ~= m and other.key == key then other.key = nil end
	end
	local was = GetBindingAction(key)
	m.key = key
	Apply()
	Refresh()
	local note = ""
	if was and was ~= "" and not was:find("^CLICK AFOExtraMacro") then
		note = " (it was: " .. (GetBindingText(was, "BINDING_NAME_") or was) .. ")"
	end
	Status(key .. " now runs this macro" .. note .. ".")
end

local function StartCapture()
	if not Current() then return end
	StopPicking()
	if not capture then
		capture = CreateFrame("Frame", nil, win)
		capture:SetAllPoints(win)
		capture:SetFrameLevel(win:GetFrameLevel() + 20)
		capture:EnableKeyboard(true)
		capture:EnableMouse(true)
		local shade = capture:CreateTexture(nil, "BACKGROUND")
		shade:SetAllPoints(capture)
		shade:SetTexture(0, 0, 0, 0.75)
		local t = ns:CreateText(capture, 18, true, "CENTER")
		t:SetPoint("CENTER", 0, 10)
		t:SetText("Press a key (with Shift / Ctrl / Alt if you like)")
		local t2 = ns:CreateText(capture, 13, false, "CENTER")
		t2:SetPoint("TOP", t, "BOTTOM", 0, -8)
		t2:SetTextColor(colors.muted[1], colors.muted[2], colors.muted[3])
		t2:SetText("Mouse buttons 3-5 work too · Esc to cancel")
		capture:SetScript("OnKeyDown", function(_, key)
			if key == "ESCAPE" then StopCapture(); Status("") return end
			if MODIFIERS[key] then return end
			SetKey(KeyName(key))
		end)
		capture:SetScript("OnMouseDown", function(_, button)
			local map = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
			if map[button] then SetKey(KeyName(map[button])) end
		end)
	end
	capture:Show()
end

local function Select(i)
	-- leave the boxes first: a box that still had the cursor kept the previous macro's text,
	-- and the next key typed saved that text into the newly selected macro
	if applyAt then applyAt = nil; Apply() end
	win.name:ClearFocus()
	win.body:ClearFocus()
	selected = i
	StopPicking()
	StopCapture()
	Refresh()
end

local function NewMacro()
	local list = List()
	list[#list + 1] = { name = "Macro " .. (#list + 1), body = "#showtooltip\n/cast " }
	Apply()
	Select(#list)
	win.body:SetFocus()
	win.body:SetCursorPosition(#list[#list].body)
end

local function DeleteMacro(self)
	if not Current() then return end
	-- two clicks, so a misclick can't lose a macro
	if not (self.armed and GetTime() - self.armed < 3) then
		self.armed = GetTime()
		self.text:SetText("SURE?")
		return
	end
	self.armed = nil
	self.text:SetText("DELETE")
	table.remove(List(), selected)
	Apply()
	local n = #List()
	Select(n > 0 and math.min(selected, n) or nil)
	Status("Deleted.")
end

local function BuildWindow()
	win = CreateFrame("Frame", "AllForOneMacros", UIParent)
	win:SetSize(W, H)
	win:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
	win:SetFrameStrata("DIALOG")
	win:SetScale((768 / 1080) / UIParent:GetEffectiveScale())
	win:EnableMouse(true)
	win:SetMovable(true)
	win:SetClampedToScreen(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	ns:Skin(win)
	win.fill:SetTexture(0.04, 0.045, 0.05, 0.96)
	tinsert(UISpecialFrames, "AllForOneMacros")
	win:SetScript("OnHide", function()
		StopPicking()
		StopCapture()
		if applyAt then applyAt = nil; Apply() end
	end)
	win:SetScript("OnUpdate", function()
		if applyAt and GetTime() >= applyAt then
			applyAt = nil
			Apply()
			Saved()
		end
	end)

	local title = Text(win, 18, true)
	title:SetPoint("TOPLEFT", PAD, -PAD)
	title:SetText("EXTRA MACROS")
	local sub = Text(win, 12, false, colors.muted)
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	sub:SetText("As many as you want, for this character · they don't use the game's 18 + 36 macro slots")
	local close = Button(win, "×", 26, function() win:Hide() end)
	close:SetPoint("TOPRIGHT", -PAD + 4, -PAD + 4)

	-- list
	local listTop = 70
	win.rows = {}
	win.offset = 0
	local listBox = CreateFrame("Frame", nil, win)
	listBox:SetPoint("TOPLEFT", PAD, -listTop)
	listBox:SetSize(LISTW, ROWS * ROWH)
	win.listBox = listBox
	local lineFrame = CreateFrame("Frame", nil, listBox) -- above the rows
	lineFrame:SetAllPoints(listBox)
	lineFrame:SetFrameLevel(listBox:GetFrameLevel() + 10)
	win.dropLine = lineFrame:CreateTexture(nil, "OVERLAY")
	win.dropLine:SetSize(LISTW, 3)
	win.dropLine:SetTexture(colors.kick[1], colors.kick[2], colors.kick[3], 1)
	win.dropLine:Hide()
	listBox:EnableMouseWheel(true)
	listBox:SetScript("OnMouseWheel", function(_, delta)
		local maxOff = math.max(0, #List() - ROWS)
		win.offset = math.max(0, math.min(maxOff, win.offset - delta))
		Refresh()
	end)
	for r = 1, ROWS do
		local row = CreateFrame("Button", nil, listBox)
		row:SetSize(LISTW, ROWH - 4)
		row:SetPoint("TOPLEFT", 0, -(r - 1) * ROWH)
		ns:Skin(row)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(ROWH - 10, ROWH - 10)
		row.icon:SetPoint("LEFT", 3, 0)
		row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.name = Text(row, 13, true)
		row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
		row.name:SetHeight(14)
		row.where = Text(row, 10, false, colors.muted)
		row.where:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)
		row.where:SetHeight(11)
		row:SetScript("OnClick", function(self) if self.index then Select(self.index) end end)
		-- drag a macro from the list straight onto a bar button
		row:RegisterForDrag("LeftButton")
		row:SetScript("OnDragStart", function(self)
			if not self.index then return end
			Select(self.index)
			StartCarry(Current())
		end)
		row:SetScript("OnDragStop", function() EndCarry() end)
		win.rows[r] = row
	end
	win.empty = Text(listBox, 13, false, colors.muted)
	win.empty:SetPoint("TOPLEFT", 4, -4)
	win.empty:SetWidth(LISTW - 8)
	win.empty:SetText("No extra macros yet. Click NEW.")
	local new = Button(win, "NEW", (LISTW - 8) / 2, NewMacro)
	new:SetPoint("TOPLEFT", listBox, "BOTTOMLEFT", 0, -6)
	win.delete = Button(win, "DELETE", (LISTW - 8) / 2, DeleteMacro)
	win.delete:SetPoint("LEFT", new, "RIGHT", 8, 0)
	local export = Button(win, "EXPORT ALL", (LISTW - 8) / 2, function() ns.OpenMacroIO("export") end)
	export:SetPoint("TOPLEFT", new, "BOTTOMLEFT", 0, -8)
	local import = Button(win, "IMPORT", (LISTW - 8) / 2, function() ns.OpenMacroIO("import") end)
	import:SetPoint("LEFT", export, "RIGHT", 8, 0)
	local hint = Text(win, 11, false, colors.muted)
	hint:SetPoint("TOPLEFT", export, "BOTTOMLEFT", 0, -8)
	hint:SetWidth(LISTW)
	hint:SetText("Drag a macro up or down the list to reorder, or onto a bar button to place it.")

	-- editor
	local x = PAD + LISTW + PAD
	local ew = W - x - PAD
	-- the macro's icon: drag it onto a bar button, click it to choose another icon
	win.icon = CreateFrame("Button", nil, win)
	win.icon:SetSize(46, 46)
	win.icon:SetPoint("TOPLEFT", x, -listTop)
	ns:Skin(win.icon)
	win.icon.tex = win.icon:CreateTexture(nil, "ARTWORK")
	win.icon.tex:SetPoint("TOPLEFT", 1, -1)
	win.icon.tex:SetPoint("BOTTOMRIGHT", -1, 1)
	win.icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local iconHl = win.icon:CreateTexture(nil, "HIGHLIGHT")
	iconHl:SetAllPoints(win.icon)
	iconHl:SetTexture(1, 1, 1, 0.15)
	win.icon:RegisterForDrag("LeftButton")
	win.icon:SetScript("OnDragStart", function() StartCarry(Current()) end)
	win.icon:SetScript("OnDragStop", function() EndCarry() end)
	win.icon:SetScript("OnClick", function() ns.ToggleIconPicker() end)
	win.icon:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Drag onto any action bar button", 1, 1, 1)
		GameTooltip:AddLine("Click to choose an icon (question mark = from #showtooltip)", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	win.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local nameLabel = Text(win, 12, true, colors.muted)
	nameLabel:SetPoint("TOPLEFT", x + 58, -listTop)
	nameLabel:SetText("NAME")
	win.name = CreateFrame("EditBox", nil, win)
	win.name:SetSize(ew - 58, 26)
	win.name:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -4)
	win.name:SetAutoFocus(false)
	win.name:SetMaxLetters(24)
	win.name:SetTextInsets(8, 8, 0, 0)
	ns:Skin(win.name)
	ns:Font(win.name, 14, true)
	win.name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	win.name:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	win.name:SetScript("OnTextChanged", function(self)
		local m = Current()
		if not m or win.showing ~= m or self:GetText() == (m.name or "") then return end -- our own SetText
		m.name = self:GetText()
		Changed()
		for _, row in ipairs(win.rows) do
			if row.index == selected then FitText(row.name, m.name ~= "" and m.name or "(no name)", LISTW - ROWH - 14) end
		end
	end)

	local bodyLabel = Text(win, 12, true, colors.muted)
	bodyLabel:SetPoint("TOPLEFT", win.icon, "BOTTOMLEFT", 0, -12)
	bodyLabel:SetText("MACRO")
	local scrollBg = CreateFrame("Frame", nil, win)
	scrollBg:SetPoint("TOPLEFT", bodyLabel, "BOTTOMLEFT", 0, -4)
	scrollBg:SetSize(ew, 400)
	ns:Skin(scrollBg)
	local scroll = CreateFrame("ScrollFrame", "AllForOneMacrosScroll", scrollBg, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 6, -6)
	scroll:SetPoint("BOTTOMRIGHT", -28, 6)
	win.body = CreateFrame("EditBox", nil, scroll)
	win.body:SetMultiLine(true)
	win.body:SetAutoFocus(false)
	win.body:SetWidth(ew - 40)
	win.body:SetHeight(388)
	win.body:SetMaxLetters(0)
	ns:Font(win.body, 13, false)
	scroll:SetScrollChild(win.body)
	win.body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	win.body:SetScript("OnCursorChanged", function(self, ...)
		if ScrollingEdit_OnCursorChanged then ScrollingEdit_OnCursorChanged(self, ...) end
	end)
	win.body:SetScript("OnUpdate", function(self, e)
		if ScrollingEdit_OnUpdate then ScrollingEdit_OnUpdate(self, e, scroll) end
	end)
	win.body:SetScript("OnTextChanged", function(self)
		if ScrollingEdit_OnTextChanged then ScrollingEdit_OnTextChanged(self, scroll) end
		local m = Current()
		if not m or win.showing ~= m or self:GetText() == (m.body or "") then return end -- our own SetText
		m.body = self:GetText()
		UpdateCounter()
		Changed()
	end)
	-- clicking anywhere in the box puts the cursor in it
	scrollBg:EnableMouse(true)
	scrollBg:SetScript("OnMouseDown", function() win.body:SetFocus() end)
	win.counter = Text(win, 11, false, colors.muted)
	win.counter:SetPoint("TOPLEFT", scrollBg, "BOTTOMLEFT", 0, -6)

	local whereLabel = Text(win, 12, true, colors.muted)
	whereLabel:SetPoint("TOPLEFT", win.counter, "BOTTOMLEFT", 0, -14)
	whereLabel:SetText("WHERE")
	win.where = Text(win, 14, true)
	win.where:SetPoint("TOPLEFT", whereLabel, "BOTTOMLEFT", 0, -6)
	win.where:SetWidth(ew)

	local bw = (ew - 24) / 4
	win.place = Button(win, "PUT ON A BAR", bw, StartPicking)
	win.place:SetScript("OnEnter", function(self)
		self.text:SetTextColor(colors.kick[1], colors.kick[2], colors.kick[3])
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Click, then click a bar button", 1, 1, 1)
		GameTooltip:AddLine("Or drag the icon (or the macro in the list) onto a bar button", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("A macro can be on as many buttons as you like", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	win.place:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1); GameTooltip:Hide() end)
	win.place:SetPoint("TOPLEFT", win.where, "BOTTOMLEFT", 0, -10)
	win.unplace = Button(win, "TAKE OFF BARS", bw, function()
		local m = Current()
		if not m or #Places(m) == 0 then return end
		m.places = {}
		Apply()
		Refresh()
		Status("Taken off every button. The buttons show what they had before. (To take it off one button, drag it off.)")
	end)
	win.unplace:SetPoint("LEFT", win.place, "RIGHT", 8, 0)
	win.bind = Button(win, "SET A KEY", bw, StartCapture)
	win.bind:SetPoint("LEFT", win.unplace, "RIGHT", 8, 0)
	win.unbind = Button(win, "CLEAR KEY", bw, function()
		local m = Current()
		if not m or not m.key then return end
		m.key = nil
		Apply()
		Refresh()
		Status("Key cleared.")
	end)
	win.unbind:SetPoint("LEFT", win.bind, "RIGHT", 8, 0)
	-- bar 1 normally follows your form (like normal macros); macros that shift forms (Cat Form,
	-- then Prowl) are handier on a button that stays in every form
	win.every = Button(win, "", ew, function()
		local m = Current()
		if not m then return end
		m.everyForm = not m.everyForm or nil
		Apply()
		Refresh()
		Status(m.everyForm and "On bar 1 this macro now stays in every form: caster, Cat Form, Prowl, Bear Form... (not in vehicles)"
			or "On bar 1 this macro is only on the page you put it on (like normal macros).")
	end)
	win.every:SetPoint("TOPLEFT", win.place, "BOTTOMLEFT", 0, -8)
	win.every:SetScript("OnEnter", function(self)
		self.text:SetTextColor(colors.kick[1], colors.kick[2], colors.kick[3])
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Bar 1 changes with your form (Cat Form, Prowl, Bear Form, stances).", 1, 1, 1)
		GameTooltip:AddLine("Off: the macro is only on the page you put it on, like normal macros.", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("On: it stays on its bar 1 buttons in every form, with the same key", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("(good for macros that shift forms, e.g. Cat Form then Prowl).", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("In a vehicle or while mind controlling, bar 1's keys run those abilities.", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	win.every:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1); GameTooltip:Hide() end)

	win.status = Text(win, 12, false, colors.muted)
	win.status:SetPoint("BOTTOMLEFT", PAD, PAD)
	win.status:SetPoint("RIGHT", -PAD, 0)

	win.editor = { win.icon, nameLabel, win.name, bodyLabel, scrollBg, win.counter, whereLabel, win.where,
		win.place, win.unplace, win.bind, win.unbind, win.every }
	win:Hide() -- new frames start shown: hidden here, so the first open really opens it
end

Refresh = function()
	if not win then return end
	local list = List()
	local maxOff = math.max(0, #list - ROWS)
	if win.offset > maxOff then win.offset = maxOff end
	if selected and not list[selected] then selected = nil end
	for r, row in ipairs(win.rows) do
		local i = r + win.offset
		local m = list[i]
		if m then
			row.index = i
			row.icon:SetTexture(MacroIcon(m))
			FitText(row.name, m.name ~= "" and m.name or "(no name)", LISTW - ROWH - 14)
			local where = {}
			local places = Places(m)
			if #places == 1 then
				where[#where + 1] = SlotLabel(places[1], m.everyForm) or places[1].slot
			elseif #places > 1 then
				where[#where + 1] = #places .. " buttons"
			end
			if m.key then where[#where + 1] = "key " .. m.key end
			FitText(row.where, #where > 0 and table.concat(where, " · ") or "not placed yet", LISTW - ROWH - 14)
			if i == selected then
				row.fill:SetTexture(colors.kick[1] * 0.35, colors.kick[2] * 0.35, colors.kick[3] * 0.35, 1)
			else
				row.fill:SetTexture(colors.bg[1], colors.bg[2], colors.bg[3], 1)
			end
			row:Show()
		else
			row.index = nil
			row:Hide()
		end
	end
	if #list == 0 then win.empty:Show() else win.empty:Hide() end
	local m = Current()
	for _, w in ipairs(win.editor) do
		if m then w:Show() else w:Hide() end
	end
	win.delete.armed = nil
	win.delete.text:SetText("DELETE")
	if not m then win.showing = nil return end
	win.icon.tex:SetTexture(MacroIcon(m))
	if ns.RefreshIconPicker then ns.RefreshIconPicker() end
	-- the boxes show this macro (always after switching macros; while typing, they're left alone)
	local switched = win.showing ~= m
	win.showing = m
	if switched or not win.name:HasFocus() then win.name:SetText(m.name or "") end
	if switched or not win.body:HasFocus() then win.body:SetText(m.body or "") end
	UpdateCounter()
	local where = {}
	local labels = {}
	for _, place in ipairs(Places(m)) do labels[#labels + 1] = SlotLabel(place, m.everyForm) or place.slot end
	where[#where + 1] = #labels > 0 and ("On " .. table.concat(labels, ", ")) or "Not on a bar"
	where[#where + 1] = m.key and ("key " .. m.key) or "no key of its own"
	win.every.text:SetText(m.everyForm and "BAR 1 IN EVERY FORM: ON" or "BAR 1 IN EVERY FORM: OFF  (follows your form, like normal macros)")
	win.where:SetText(table.concat(where, "  ·  "))
end
-- the window shows the spec you're in (after a spec swap)
function ns.RefreshMacroWindow()
	if win and win:IsShown() then Refresh() end
end

----------------------------------------------------------------------
-- Icon picker: every macro icon the game has; the question mark = from #showtooltip
----------------------------------------------------------------------
local ICOLS, IROWS, ISIZE = 10, 8, 36
local iconPanel

local function IconTotal()
	return 1 + (GetNumMacroIcons and GetNumMacroIcons() or 0) + (GetNumMacroItemIcons and GetNumMacroItemIcons() or 0)
end
local function IconAt(i)
	if i == 1 then return nil end
	local n = GetNumMacroIcons and GetNumMacroIcons() or 0
	if i - 1 <= n then return GetMacroIconInfo(i - 1) end
	return GetMacroItemIconInfo and GetMacroItemIconInfo(i - 1 - n)
end

local function ShowIconPage()
	local perPage = ICOLS * IROWS
	local pages = math.max(1, math.ceil(IconTotal() / perPage))
	iconPanel.page = math.max(1, math.min(pages, iconPanel.page or 1))
	local m = Current()
	for c, cell in ipairs(iconPanel.cells) do
		local i = (iconPanel.page - 1) * perPage + c
		if i <= IconTotal() then
			local tex = IconAt(i)
			cell.value = tex
			cell.tex:SetTexture(tex or QUESTION)
			cell.mark:SetShown(m ~= nil and m.icon == tex)
			cell:Show()
		else
			cell:Hide()
		end
	end
	iconPanel.pageText:SetText(format("page %d / %d  ·  mouse wheel to turn", iconPanel.page, pages))
end

function ns.ToggleIconPicker()
	if not Current() or not win then return end
	if not iconPanel then
		iconPanel = CreateFrame("Frame", nil, win)
		iconPanel:SetSize(ICOLS * (ISIZE + 4) + 2 * PAD - 4, IROWS * (ISIZE + 4) + 70)
		iconPanel:SetPoint("TOPLEFT", win, "TOPRIGHT", 6, 0)
		iconPanel:EnableMouse(true)
		iconPanel:EnableMouseWheel(true)
		ns:Skin(iconPanel)
		iconPanel.fill:SetTexture(0.04, 0.045, 0.05, 0.96)
		local t = Text(iconPanel, 14, true)
		t:SetPoint("TOPLEFT", PAD, -PAD)
		t:SetText("ICON")
		iconPanel.pageText = Text(iconPanel, 11, false, colors.muted)
		iconPanel.pageText:SetPoint("BOTTOMLEFT", PAD, PAD - 4)
		iconPanel.cells = {}
		for r = 1, IROWS do
			for c = 1, ICOLS do
				local cell = CreateFrame("Button", nil, iconPanel)
				cell:SetSize(ISIZE, ISIZE)
				cell:SetPoint("TOPLEFT", PAD + (c - 1) * (ISIZE + 4), -(PAD + 24 + (r - 1) * (ISIZE + 4)))
				cell.tex = cell:CreateTexture(nil, "ARTWORK")
				cell.tex:SetAllPoints(cell)
				cell.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				cell.mark = cell:CreateTexture(nil, "OVERLAY")
				cell.mark:SetPoint("TOPLEFT", -2, 2)
				cell.mark:SetPoint("BOTTOMRIGHT", 2, -2)
				cell.mark:SetTexture(colors.kick[1], colors.kick[2], colors.kick[3], 0.45)
				if not cell.mark.SetShown then
					cell.mark.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
				end
				local hl = cell:CreateTexture(nil, "HIGHLIGHT")
				hl:SetAllPoints(cell)
				hl:SetTexture(1, 1, 1, 0.2)
				cell:SetScript("OnClick", function(self)
					local m = Current()
					if not m then return end
					m.icon = self.value
					Apply()
					Refresh()
					ShowIconPage()
					Status(self.value and "Icon set." or "Icon: from #showtooltip (or the first spell), like the game's question mark.")
				end)
				iconPanel.cells[#iconPanel.cells + 1] = cell
			end
		end
		iconPanel:SetScript("OnMouseWheel", function(_, delta)
			iconPanel.page = (iconPanel.page or 1) - delta
			ShowIconPage()
		end)
		iconPanel:Hide()
	end
	if iconPanel:IsShown() then iconPanel:Hide() else iconPanel:Show(); ShowIconPage() end
end
-- another macro selected: the marks follow it
ns.RefreshIconPicker = function()
	if iconPanel and iconPanel:IsShown() then
		if Current() then ShowIconPage() else iconPanel:Hide() end
	end
end

----------------------------------------------------------------------
-- Export / import: plain text you can copy anywhere (another character, a friend, a file).
-- Importing adds the macros to yours; nothing you have is changed or removed.
--   ### MACRO <name>
--   ### ICON <icon>        (only when an icon was picked)
--   <the macro, line by line>
--   ### END
----------------------------------------------------------------------
local function ExportText()
	local out = { "-- AllForOne extra macros: AllForOne -> Extra macros -> IMPORT, paste, IMPORT" }
	for _, m in ipairs(List()) do
		out[#out + 1] = "### MACRO " .. (m.name or "")
		if m.icon then out[#out + 1] = "### ICON " .. m.icon end
		for line in ((m.body or "") .. "\n"):gmatch("(.-)\r?\n") do out[#out + 1] = line end
		out[#out + 1] = "### END"
	end
	return table.concat(out, "\n")
end

local function ImportText(text)
	local found, cur = {}, nil
	for line in ((text or "") .. "\n"):gmatch("(.-)\r?\n") do
		local name = line:match("^###%s*MACRO%s?(.*)$")
		if name then
			cur = { name = strtrim(name), lines = {} }
		elseif cur and line:match("^###%s*END") then
			while #cur.lines > 0 and strtrim(cur.lines[#cur.lines]) == "" do table.remove(cur.lines) end
			found[#found + 1] = { name = cur.name, icon = cur.icon, body = table.concat(cur.lines, "\n") }
			cur = nil
		elseif cur and line:match("^###%s*ICON%s") then
			local icon = strtrim(line:match("^###%s*ICON%s+(.*)$") or "")
			cur.icon = icon ~= "" and icon or nil
		elseif cur then
			cur.lines[#cur.lines + 1] = line
		end
	end
	-- add them; a name you already have gets " (2)", " (3)"...
	local list = List()
	local names = {}
	for _, m in ipairs(list) do names[m.name or ""] = true end
	for _, m in ipairs(found) do
		local base, n = m.name ~= "" and m.name or "Imported", 1
		local name = base
		while names[name] do
			n = n + 1
			name = base .. " (" .. n .. ")"
		end
		names[name] = true
		list[#list + 1] = { name = name:sub(1, 24), icon = m.icon, body = m.body, places = {} }
	end
	return #found
end
ns.ExportMacroText, ns.ImportMacroText = ExportText, ImportText

local ioPanel
function ns.OpenMacroIO(mode)
	if not win then return end
	if not ioPanel then
		ioPanel = CreateFrame("Frame", nil, win)
		local x = PAD + LISTW + PAD
		ioPanel:SetPoint("TOPLEFT", win, "TOPLEFT", x - 8, -62)
		ioPanel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD + 8, PAD + 24)
		ioPanel:SetFrameLevel(win:GetFrameLevel() + 15)
		ioPanel:EnableMouse(true)
		ns:Skin(ioPanel)
		ioPanel.fill:SetTexture(0.04, 0.045, 0.05, 1)
		ioPanel.title = Text(ioPanel, 14, true)
		ioPanel.title:SetPoint("TOPLEFT", 10, -10)
		ioPanel.note = Text(ioPanel, 12, false, colors.muted)
		ioPanel.note:SetPoint("TOPLEFT", ioPanel.title, "BOTTOMLEFT", 0, -4)
		ioPanel.note:SetPoint("RIGHT", -10, 0)
		local box = CreateFrame("Frame", nil, ioPanel)
		box:SetPoint("TOPLEFT", 10, -54)
		box:SetPoint("BOTTOMRIGHT", -10, 44)
		ns:Skin(box)
		local scroll = CreateFrame("ScrollFrame", "AllForOneMacrosIOScroll", box, "UIPanelScrollFrameTemplate")
		scroll:SetPoint("TOPLEFT", 6, -6)
		scroll:SetPoint("BOTTOMRIGHT", -28, 6)
		ioPanel.edit = CreateFrame("EditBox", nil, scroll)
		ioPanel.edit:SetMultiLine(true)
		ioPanel.edit:SetAutoFocus(false)
		ioPanel.edit:SetMaxLetters(0)
		ioPanel.edit:SetWidth(W - x - PAD - 60)
		ioPanel.edit:SetHeight(400)
		ns:Font(ioPanel.edit, 12, false)
		scroll:SetScrollChild(ioPanel.edit)
		ioPanel.edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		ioPanel.edit:SetScript("OnCursorChanged", function(self, ...)
			if ScrollingEdit_OnCursorChanged then ScrollingEdit_OnCursorChanged(self, ...) end
		end)
		ioPanel.edit:SetScript("OnUpdate", function(self, e)
			if ScrollingEdit_OnUpdate then ScrollingEdit_OnUpdate(self, e, scroll) end
		end)
		ioPanel.edit:SetScript("OnTextChanged", function(self)
			if ScrollingEdit_OnTextChanged then ScrollingEdit_OnTextChanged(self, scroll) end
		end)
		box:EnableMouse(true)
		box:SetScript("OnMouseDown", function() ioPanel.edit:SetFocus() end)
		ioPanel.close = Button(ioPanel, "CLOSE", 120, function() ioPanel:Hide() end)
		ioPanel.close:SetPoint("BOTTOMRIGHT", -10, 10)
		ioPanel.go = Button(ioPanel, "IMPORT", 160, function()
			local n = ImportText(ioPanel.edit:GetText())
			if n == 0 then
				Status("Nothing to import: paste text that starts with ### MACRO lines.", true)
				return
			end
			ioPanel:Hide()
			Apply()
			selected = #List()
			win.offset = math.max(0, #List() - ROWS)
			Refresh()
			Status(format("Imported %d macro%s (added to yours; put them on bars as you like).", n, n == 1 and "" or "s"))
		end)
		ioPanel.go:SetPoint("RIGHT", ioPanel.close, "LEFT", -8, 0)
		ioPanel.selectAll = Button(ioPanel, "SELECT ALL", 160, function() ioPanel.edit:SetFocus(); ioPanel.edit:HighlightText() end)
		ioPanel.selectAll:SetPoint("RIGHT", ioPanel.close, "LEFT", -8, 0)
	end
	StopPicking()
	StopCapture()
	ioPanel:Show()
	if mode == "export" then
		ioPanel.title:SetText("EXPORT ALL MACROS")
		ioPanel.note:SetText(format("%d macros. Ctrl+C copies the selected text; paste it into IMPORT on another character, or keep it in a file.", #List()))
		ioPanel.edit:SetText(ExportText())
		ioPanel.go:Hide()
		ioPanel.selectAll:Show()
		ioPanel.edit:SetFocus()
		ioPanel.edit:HighlightText()
	else
		ioPanel.title:SetText("IMPORT MACROS")
		ioPanel.note:SetText("Paste exported macros here (Ctrl+V), then IMPORT. They're added to yours: nothing you have is changed or removed.")
		ioPanel.edit:SetText("")
		ioPanel.go:Show()
		ioPanel.selectAll:Hide()
		ioPanel.edit:SetFocus()
	end
end

function ns:ToggleExtraMacros()
	if not win then BuildWindow() end
	if win:IsShown() then
		win:Hide()
	else
		if not selected and #List() > 0 then selected = 1 end
		win:Show()
		Refresh()
		Status("")
	end
end

----------------------------------------------------------------------
-- A "More macros" button on the game's macro window
----------------------------------------------------------------------
local function HookMacroUI()
	if not MacroFrame or MacroFrame.afoMore then return end
	local b = CreateFrame("Button", nil, MacroFrame, "UIPanelButtonTemplate")
	b:SetSize(120, 22)
	b:SetPoint("TOPLEFT", MacroFrame, "TOPRIGHT", -32, -20)
	b:SetText("More macros")
	b:SetScript("OnClick", function() ns:ToggleExtraMacros() end)
	MacroFrame.afoMore = b
end
ns:On("ADDON_LOADED", function(_, name)
	if name == "Blizzard_MacroUI" then HookMacroUI() end
end)
ns:Listen("LOGIN", HookMacroUI)

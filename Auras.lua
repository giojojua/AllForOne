-- AllForOne: your buffs/debuffs (by the minimap), loss-of-control alert, proc alerts
local _, ns = ...
local colors, media = ns.colors, ns.media
local GetTime = GetTime

----------------------------------------------------------------------
-- Buffs + debuffs: keep Blizzard's (right-click to cancel still works),
-- move them next to the minimap and restyle them.
----------------------------------------------------------------------
local skinned = {}

local function SkinAura(button, isDebuff)
	if not button or skinned[button] then return end
	skinned[button] = true
	local name = button:GetName()
	local icon = _G[name .. "Icon"]
	if icon then
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		icon:SetAllPoints(button)
	end
	-- outline + dispel-colored ring sit in a frame BEHIND the button, never over the icon
	button.afoBack = ns:Backing(button)
	local border = _G[name .. "Border"]
	if border then
		-- Blizzard colors this by debuff type; we hide it and copy its color to our ring
		border:SetAlpha(0)
		button.afoBorder = border
	end
	local duration = _G[name .. "Duration"]
	if duration then
		ns:Font(duration, isDebuff and 13 or 12, true)
		duration:ClearAllPoints()
		duration:SetPoint("TOP", button, "BOTTOM", 0, -3)
	end
	local count = _G[name .. "Count"]
	if count then
		ns:Font(count, 12, true)
		count:ClearAllPoints()
		count:SetPoint("BOTTOMRIGHT", 2, -2)
	end
end

-- Blizzard's buff frame lives in UIParent; it follows our movable "buffs" holder
local buffHolder

-- Our own grid instead of Blizzard's anchors (which offset the first row by the
-- weapon-enchant frame): rows of 8 growing left from the holder's top-right corner,
-- so the first row's top edge lines up exactly with the minimap's top edge.
local BUFF_SIZE, DEBUFF_SIZE, GAP_X, PER_ROW = 30, 36, 6, 8
local TIMER_H = 18 -- room for the countdown under each icon
local DEBUFF_GAP = 12 -- extra space between the last buff row and the debuff row

local function LayoutAuras()
	if not buffHolder or not BuffFrame then return end
	local col, y, rowH = 0, 0, BUFF_SIZE + TIMER_H
	local function Place(button, size)
		if col == PER_ROW then col, y = 0, y + rowH end
		button:SetSize(size, size)
		button:ClearAllPoints()
		button:SetPoint("TOPRIGHT", BuffFrame, "TOPRIGHT", -col * (size + GAP_X), -y)
		col = col + 1
	end
	for i = 1, 2 do
		local b = _G["TempEnchant" .. i]
		if b and b:IsShown() then Place(b, BUFF_SIZE) end
	end
	for i = 1, BUFF_MAX_DISPLAY or 16 do
		local b = _G["BuffButton" .. i]
		if b and b:IsShown() then Place(b, BUFF_SIZE) end
	end
	-- debuffs start on their own row, a little bigger, with some space above them
	if col > 0 then col, y = 0, y + rowH end
	if y > 0 then y = y + DEBUFF_GAP end
	rowH = DEBUFF_SIZE + TIMER_H
	for i = 1, DEBUFF_MAX_DISPLAY or 8 do
		local b = _G["DebuffButton" .. i]
		if b and b:IsShown() then Place(b, DEBUFF_SIZE) end
	end
end

-- Blizzard puts BuffFrame back at its default spot (13px from the top, 205px from the
-- right) whenever it re-arranges the screen. Every time it does, we put it back.
local placing = false

local function PlaceBuffFrame()
	if not buffHolder or placing then return end
	placing = true
	local scale = buffHolder:GetEffectiveScale() / UIParent:GetEffectiveScale()
	for _, f in ipairs({ BuffFrame, TemporaryEnchantFrame }) do
		if f then
			f:SetScale(scale)
			f:ClearAllPoints()
			f:SetPoint("TOPRIGHT", buffHolder, "TOPRIGHT", 0, 0)
		end
	end
	placing = false
end

local function KeepBuffFramePlaced()
	for _, f in ipairs({ BuffFrame, TemporaryEnchantFrame }) do
		if f then hooksecurefunc(f, "SetPoint", PlaceBuffFrame) end
	end
	if UIParent_ManageFramePositions then hooksecurefunc("UIParent_ManageFramePositions", PlaceBuffFrame) end
end

ns:Listen("LOGIN", function()
	SetCVar("consolidateBuffs", "0")
	SetCVar("buffDurations", "1")
	-- cap your own auras at 2 rows of buffs and 1 row of debuffs,
	-- so a fully buffed character never grows down into the enemy arena frames
	local MAX_BUFFS, MAX_DEBUFFS = 16, 8
	BUFF_MAX_DISPLAY = MAX_BUFFS
	DEBUFF_MAX_DISPLAY = MAX_DEBUFFS
	if BuffFrame_Update then
		hooksecurefunc("BuffFrame_Update", function()
			for i = MAX_BUFFS + 1, 32 do
				local b = _G["BuffButton" .. i]
				if b then b:Hide() end
			end
			for i = MAX_DEBUFFS + 1, 16 do
				local b = _G["DebuffButton" .. i]
				if b then b:Hide() end
			end
		end)
		BuffFrame_Update()
	end
	for _, fn in ipairs({ "BuffFrame_Update", "BuffFrame_UpdateAllBuffAnchors", "DebuffButton_UpdateAnchors",
		"TemporaryEnchantFrame_Update" }) do
		if _G[fn] then hooksecurefunc(fn, LayoutAuras) end
	end
	hooksecurefunc("AuraButton_Update", function(buttonName, index, filter)
		local button = _G[buttonName .. index]
		SkinAura(button, filter == "HARMFUL")
		if button and button.afoBack then
			local border = button.afoBorder
			if border and filter == "HARMFUL" then
				local r, g, b = border:GetVertexColor()
				button.afoBack.ring:SetTexture(r or 0.7, g or 0.27, b or 0.23, 1)
				button.afoBack.ring:Show()
			else
				button.afoBack.ring:Hide()
			end
		end
	end)
	hooksecurefunc("AuraButton_UpdateDuration", function(button, timeLeft)
		local d = button.duration
		if d and timeLeft then
			d:SetText(ns:FormatTime(timeLeft))
			d:SetTextColor(1, 1, 1)
		end
	end)
	for i = 1, 2 do SkinAura(_G["TempEnchant" .. i], false) end
	-- default: left of the minimap (minimap is 168 wide, 24 from the edge, 14px gap)
	buffHolder = CreateFrame("Frame", nil, ns.root)
	buffHolder:SetSize(PER_ROW * (BUFF_SIZE + GAP_X) - GAP_X, 168)
	ns:Mover("buffs", "BUFFS / DEBUFFS", buffHolder, "TOPRIGHT", "TOPRIGHT", -206, -24)
	PlaceBuffFrame()
	KeepBuffFramePlaced()
	LayoutAuras()
end)
ns:Listen("MINIMAP_PLACED", PlaceBuffFrame)
ns:Listen("LAYOUT_CHANGED", PlaceBuffFrame)
ns:On("UI_SCALE_CHANGED", PlaceBuffFrame)

----------------------------------------------------------------------
-- Loss of control: big icon above your character
----------------------------------------------------------------------
local loc

local function CreateLoC()
	-- big icon with the countdown on it; nothing else
	loc = CreateFrame("Frame", nil, ns.root)
	loc:SetSize(72, 72)
	ns:Mover("loc", "LOSS OF CONTROL", loc, "CENTER", "CENTER", 0, 290) -- above the top proc row, below BG capture timers
	loc.icon = ns:CreateIcon(loc, 72, 1)
	loc.icon:SetPoint("CENTER")
	loc.icon.timer:Hide()
	loc.icon:SetBorder(colors.danger[1], colors.danger[2], colors.danger[3])
	loc.time = ns:CreateText(loc.icon.overlay, 26, true, "CENTER") -- above the cooldown swipe
	loc.time:SetPoint("CENTER", loc.icon, "CENTER", 0, 0)
	loc:SetScript("OnUpdate", function(self)
		local left = (self.expires or 0) - GetTime()
		if self.expires and left <= 0 then self:Hide() return end
		self.time:SetText(self.expires and format("%.1f", left) or "")
	end)
	loc:Hide()
end

function ns:ShowLoC(icon, cat, duration, expires)
	if not loc then return end
	if not icon then loc:Hide() return end
	loc.icon:Set(icon, nil, duration, expires, true)
	loc.icon.timer:SetText("")
	loc.expires = expires and expires > 0 and expires or nil
	loc:Show()
end

----------------------------------------------------------------------
-- Procs: glowing icons around your character
----------------------------------------------------------------------
local procSlots, procHolder = {}, nil

-- Where a proc goes: the place you picked for it in /afo procs. Icons only (the name is in the
-- proc window), 48px, 8px apart, so three fit on each side where two named ones used to.
--   left / right: a column next to your character (247px out), the first at the top, more go down
--   top: a row above your character, centered on how many are in it (6 per row, more rows go up),
--        below the loss-of-control icon
-- k = its number within that place (your order), n = how many are up there. No limit.
-- Returns the icon's center in the holder.
local PROC_SIZE, PROC_STEP = 48, 56
local SIDE_X, SIDE_Y, TOP_Y, TOP_ROW = 247, 52, 216, 6 -- top row: icons 162-210px above screen center
local function SlotPos(place, k, n)
	if place == "left" or place == "right" then
		return ((place == "left") and -1 or 1) * SIDE_X, SIDE_Y - (k - 1) * PROC_STEP
	end
	local row, col = math.floor((k - 1) / TOP_ROW), (k - 1) % TOP_ROW
	local inRow = math.min(TOP_ROW, n - row * TOP_ROW)
	return (col - (inRow - 1) / 2) * PROC_STEP, TOP_Y + row * PROC_STEP
end

local function PlaceSlot(s, place, k, n)
	local key = place .. k .. ":" .. n
	if s.at == key then return end
	s.at = key
	local x, y = SlotPos(place, k, n)
	s:ClearAllPoints()
	s:SetPoint("CENTER", procHolder, "CENTER", x, y)
end

local function MakeSlot(i)
	local s = CreateFrame("Frame", nil, procHolder)
	s:SetSize(PROC_SIZE, PROC_SIZE)
	s.icon = ns:CreateIcon(s, PROC_SIZE, 15)
	s.icon:SetPoint("CENTER")
	s.icon:SetBorder(colors.kick[1], colors.kick[2], colors.kick[3])
	s.glow = s:CreateTexture(nil, "BACKGROUND")
	s.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	s.glow:SetBlendMode("ADD")
	s.glow:SetVertexColor(colors.kick[1], colors.kick[2], colors.kick[3], 0.8)
	s.glow:SetPoint("CENTER", s.icon, "CENTER")
	s.glow:SetSize(PROC_SIZE * 1.6, PROC_SIZE * 1.6) -- a tight glow, so close icons don't blur together
	s.icon.count:ClearAllPoints()
	s.icon.count:SetPoint("BOTTOMRIGHT", 3, -4)
	ns:Font(s.icon.count, 16, true)
	s:Hide()
	procSlots[i] = s
	return s
end

local function CreateProcs()
	-- one holder spanning both sides of the character, so procs move/scale as a pair
	procHolder = CreateFrame("Frame", nil, ns.root)
	procHolder:SetSize(630, 250)
	ns:Mover("procs", "PROC ALERTS", procHolder, "CENTER", "CENTER", 0, -30)
	for i = 1, 4 do MakeSlot(i) end
end

-- every tracked proc that's up gets a slot (more are made as needed), in the place you picked
-- (p.place, test mode's sample, wins); one without a place fills left, right (three each), then top
function ns:ShowProcs(list)
	if not procHolder then return end
	for i = #procSlots + 1, #list do MakeSlot(i) end
	local count, place = { left = 0, right = 0, top = 0 }, {}
	for i, p in ipairs(list) do
		local at = p.place or (ns.ProcPlace and ns:ProcPlace(p.name))
		if not at then
			if count.left <= count.right and count.left < 3 then at = "left"
			elseif count.right < 3 then at = "right" else at = "top" end
		end
		place[i] = at
		count[at] = count[at] + 1
	end
	local k = { left = 0, right = 0, top = 0 }
	for i, s in ipairs(procSlots) do
		local p = list[i]
		if p then
			local at = place[i]
			k[at] = k[at] + 1
			PlaceSlot(s, at, k[at], count[at])
			s.icon:Set(p.icon, p.count, p.dur, p.expires)
			s.name = p.name
			s:Show()
		else
			s.icon:Clear()
			s:Hide()
		end
	end
end

----------------------------------------------------------------------
-- Scan your auras
----------------------------------------------------------------------
-- Proc order: your order in /afo procs (drag rows there; top = first slot), so a proc always
-- keeps its place relative to the others
local function OrderProcs(procs)
	for i, p in ipairs(procs) do p.rank = (ns.ProcRank and ns:ProcRank(p.name)) or (1000 + i) end
	return ns:Sort(procs, function(a, b) return a.rank < b.rank end)
end
ns.OrderProcs = OrderProcs

local function ScanPlayer()
	if ns.testing then -- test mode: keep showing your procs' layout (live while you change /afo procs)
		if ns.ShowTestProcs then ns:ShowTestProcs() end
		return
	end
	-- worst crowd control on you
	local best, bestPrio
	for i = 1, 40 do
		local name, _, icon, _, _, duration, expires = UnitAura("player", i, "HARMFUL")
		if not name then break end
		local cc = ns.CC[name]
		if cc then
			local p = ns.ccPriority[cc.cat] or 0
			if not best or p > bestPrio then
				best, bestPrio = { icon = icon, cat = cc.cat, dur = duration, expires = expires }, p
			end
		end
	end
	if best then ns:ShowLoC(best.icon, best.cat, best.dur, best.expires) else ns:ShowLoC(nil) end

	local procs = {}
	for i = 1, 40 do
		local name, _, icon, count, _, duration, expires = UnitAura("player", i, "HELPFUL")
		if not name then break end
		if ns.NoteSeenBuff then ns:NoteSeenBuff(name, icon, duration) end
		if ns.IsProc and ns:IsProc(name) then
			procs[#procs + 1] = { name = name, icon = icon, count = count, dur = duration, expires = expires }
			if ns.RememberProcIcon then ns:RememberProcIcon(name, icon) end
		end
	end
	ns:ShowProcs(OrderProcs(procs))
end
ns.ScanPlayer = ScanPlayer

ns:Listen("LOGIN", function()
	CreateLoC()
	CreateProcs()
	ScanPlayer()
end)
ns:On("UNIT_AURA", function(_, unit) if unit == "player" then ScanPlayer() end end)
ns:On("PLAYER_ENTERING_WORLD", ScanPlayer)

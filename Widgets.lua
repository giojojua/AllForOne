-- AllForOne: building blocks (bars, icons, text, cast bars)
local _, ns = ...
local media, colors = ns.media, ns.colors
local GetTime = GetTime

----------------------------------------------------------------------
-- Flat panel look: 1px black outline + dark fill
----------------------------------------------------------------------
function ns:Skin(frame, noFill)
	local outline = frame:CreateTexture(nil, "BACKGROUND")
	outline:SetTexture(0, 0, 0, 1)
	outline:SetPoint("TOPLEFT", -1, 1)
	outline:SetPoint("BOTTOMRIGHT", 1, -1)
	frame.outline = outline
	if not noFill then
		local fill = frame:CreateTexture(nil, "BORDER")
		fill:SetTexture(colors.bg[1], colors.bg[2], colors.bg[3], 1)
		fill:SetAllPoints(frame)
		frame.fill = fill
	end
end

-- Flat look for a Blizzard button WITHOUT touching its own textures:
-- a separate frame one level below the button holds the 1px outline, the dark fill and
-- an optional colored ring. It follows the button around and shows/hides with it.
-- (Blizzard draws icons on the BACKGROUND layer, so anything we add inside the button
-- on that layer can end up covering the icon.)
-- always: stays even while the button hides itself (the game hides an empty bar 1 slot)
function ns:Backing(button, parent, always)
	local bg = CreateFrame("Frame", nil, parent or button:GetParent())
	bg:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 1)
	bg:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, -1)
	bg:SetFrameStrata(button:GetFrameStrata())
	bg:SetFrameLevel(math.max(0, button:GetFrameLevel() - 1))
	local outline = bg:CreateTexture(nil, "BACKGROUND")
	outline:SetTexture(0, 0, 0, 1)
	outline:SetAllPoints(bg)
	bg.ring = bg:CreateTexture(nil, "BORDER")
	bg.ring:SetPoint("TOPLEFT", -1, 1)
	bg.ring:SetPoint("BOTTOMRIGHT", 1, -1)
	bg.ring:Hide()
	local fill = bg:CreateTexture(nil, "ARTWORK")
	fill:SetTexture(colors.bg[1], colors.bg[2], colors.bg[3], 1)
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", -1, 1)
	if not always then
		button:HookScript("OnShow", function() bg:Show() end)
		button:HookScript("OnHide", function() bg:Hide() end)
		if not button:IsShown() then bg:Hide() end
	end
	return bg
end

-- Thin white ring used for "this is your target"
function ns:SetHighlight(frame, on)
	if not frame.outline then return end
	if on then
		frame.outline:SetTexture(1, 1, 1, 1)
	else
		frame.outline:SetTexture(0, 0, 0, 1)
	end
end

function ns:CreateText(parent, size, bold, justify, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	ns:Font(fs, size or 14, bold)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetTextColor(1, 1, 1)
	return fs
end

-- Modern bar look (same as the nameplates): glossy light top half, darker bottom half
function ns:Gloss(bar)
	local gloss = bar:CreateTexture(nil, "OVERLAY")
	gloss:SetTexture(1, 1, 1, 1)
	gloss:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
	gloss:SetPoint("BOTTOMRIGHT", bar, "RIGHT", 0, 0)
	gloss:SetGradientAlpha("VERTICAL", 1, 1, 1, 0.06, 1, 1, 1, 0.28)
	local shade = bar:CreateTexture(nil, "OVERLAY")
	shade:SetTexture(1, 1, 1, 1)
	shade:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
	shade:SetPoint("TOPRIGHT", bar, "RIGHT", 0, 0)
	shade:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.3, 0, 0, 0, 0.05)
	bar.gloss, bar.shade = gloss, shade
end

-- Empty part of a bar: near-black with a slight top-to-bottom gradient (same everywhere)
function ns:BarBackground(frame)
	if not frame.fill then return end
	frame.fill:SetTexture(1, 1, 1, 1)
	frame.fill:SetGradient("VERTICAL", 0.045, 0.047, 0.055, 0.12, 0.125, 0.14)
end

function ns:CreateBar(parent, w, h)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetSize(w, h)
	bar:SetStatusBarTexture(media.flat)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(1)
	ns:Skin(bar)
	ns:BarBackground(bar)
	ns:Gloss(bar)
	return bar
end

----------------------------------------------------------------------
-- Timers: one shared ticker updates every visible countdown text
----------------------------------------------------------------------
local timed = {}
local ticker = CreateFrame("Frame")
local elapsedAcc = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
	elapsedAcc = elapsedAcc + elapsed
	if elapsedAcc < 0.1 then return end
	elapsedAcc = 0
	local now = GetTime()
	local done
	for icon in pairs(timed) do
		local left = icon.expires - now
		if left <= 0 then
			done = done or {}
			done[#done + 1] = icon
		else
			icon.timer:SetText(ns:FormatTime(left))
		end
	end
	-- after the loop: onExpire may start new timers (changing the table while looping over it errors)
	if done then
		for _, icon in ipairs(done) do
			timed[icon] = nil
			icon.timer:SetText("")
			if icon.onExpire then icon:onExpire() end
		end
	end
end)

----------------------------------------------------------------------
-- Icon: spell texture, colored border, countdown text, stack count
----------------------------------------------------------------------
local Icon = {}

function Icon:SetBorder(r, g, b)
	if r then
		self.ring:SetTexture(r, g, b, 1)
		self.ring:Show()
		self.tex:SetPoint("TOPLEFT", 2, -2)
		self.tex:SetPoint("BOTTOMRIGHT", -2, 2)
	else
		self.ring:Hide()
		self.tex:SetPoint("TOPLEFT", 0, 0)
		self.tex:SetPoint("BOTTOMRIGHT", 0, 0)
	end
end

-- duration/expires in GetTime() seconds; cooldown=true shows a dark sweep
function Icon:Set(texture, count, duration, expires, cooldown)
	self.tex:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
	self.count:SetText((count and count > 1) and count or "")
	if expires and expires > GetTime() then
		self.expires = expires
		timed[self] = true
		self.timer:SetText(ns:FormatTime(expires - GetTime())) -- right away, not on the next tick
		if cooldown and duration and duration > 0 then
			-- show first: a Cooldown started while hidden may never draw its sweep on 3.3.5
			self:Show()
			self.cd:Show()
			self.cd:SetCooldown(expires - duration, duration)
		else
			self.cd:Hide()
		end
	else
		self.expires = nil
		timed[self] = nil
		self.timer:SetText("")
		self.cd:Hide()
	end
	self:Show()
end

function Icon:Clear()
	timed[self] = nil
	self.expires = nil
	self.timer:SetText("")
	self.cd:Hide()
	self:Hide()
end

function ns:CreateIcon(parent, size, timerSize)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	ns:Skin(f)
	f.ring = f:CreateTexture(nil, "BORDER", nil)
	f.ring:SetAllPoints(f)
	f.ring:Hide()
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.tex:SetPoint("TOPLEFT")
	f.tex:SetPoint("BOTTOMRIGHT")
	f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.cd:SetAllPoints(f.tex)
	f.cd.noCooldownCount = true -- keep OmniCC from adding a second number
	f.cd:Hide()
	local overlay = CreateFrame("Frame", nil, f)
	overlay:SetAllPoints(f)
	overlay:SetFrameLevel(f.cd:GetFrameLevel() + 2)
	f.overlay = overlay
	f.timer = ns:CreateText(overlay, timerSize or math.max(11, floor(size * 0.42)), true, "CENTER")
	f.timer:SetPoint("CENTER", 0, 0)
	f.count = ns:CreateText(overlay, math.max(10, floor(size * 0.38)), true, "RIGHT")
	f.count:SetPoint("BOTTOMRIGHT", 2, -2)
	for k, v in pairs(Icon) do f[k] = v end
	f:Hide()
	return f
end

-- Icons placed in a row; grows "RIGHT" or "LEFT" from the anchor
function ns:CreateIconRow(parent, count, size, gap, grow)
	local row = {}
	for i = 1, count do
		local icon = ns:CreateIcon(parent, size)
		row[i] = icon
	end
	row.Layout = function(_, anchor, point, x, y)
		for i, icon in ipairs(row) do
			icon:ClearAllPoints()
			local offset = (i - 1) * (size + gap)
			if grow == "LEFT" then
				icon:SetPoint("TOPRIGHT", anchor, point, x - offset, y)
			else
				icon:SetPoint("TOPLEFT", anchor, point, x + offset, y)
			end
		end
	end
	row.ClearAll = function()
		for _, icon in ipairs(row) do icon:Clear() end
	end
	return row
end

----------------------------------------------------------------------
-- Absorb shields on health bars
-- 3.3.5 has no absorb API: a shield buff's tooltip says how much it absorbs ("Absorbs 2230
-- damage"), so we read that from the buff tooltips of the unit and draw it as a light layer
-- right after the current health (a bright line at the bar's end if it's bigger than the
-- missing health). Frames with room also show the number ("+2.2k").
----------------------------------------------------------------------
local ABSORB_IDS = {
	17,     -- Power Word: Shield
	47753,  -- Divine Aegis
	58597,  -- Sacred Shield
	11426,  -- Ice Barrier
	1463,   -- Mana Shield
	6229,   -- Shadow Ward
	543,    -- Fire Ward
	6143,   -- Frost Ward
	64413,  -- Protection of Ancient Kings (Val'anyr)
	28810,  -- Armor of Faith (priest T5 set)
}
local absorbNames
local scan
local function AbsorbNames()
	if absorbNames then return absorbNames end
	absorbNames = {}
	for _, id in ipairs(ABSORB_IDS) do
		local n = GetSpellInfo(id)
		if n then absorbNames[n] = true end
	end
	return absorbNames
end
-- first "Absorbs / Absorbing N" amount in a tooltip (not "75%"), or nil
local function ReadAbsorb(fill)
	if not scan then
		scan = CreateFrame("GameTooltip", "AllForOneAbsorbScan", nil, "GameTooltipTemplate")
	end
	-- a hidden reading tooltip needs its owner set again before every read
	scan:SetOwner(WorldFrame, "ANCHOR_NONE")
	scan:ClearLines()
	fill(scan)
	for l = 2, (scan:NumLines() or 0) do
		local fs = _G["AllForOneAbsorbScanTextLeft" .. l]
		local text = fs and fs:GetText()
		if text then
			local n = text:match("[Aa]bsorb%a*%s+(%d+)%s*[^%%%d]") or text:match("[Aa]bsorb%a*%s+(%d+)$")
				or text:match("[Aa]bsorb%a*%s+up%s+to%s+(%d+)")
			if n then return tonumber(n) end
		end
	end
end

-- total "Absorbs N" on the unit's shield buffs (0 if none)
local cache, cacheAt = {}, 0
local absorbState = {} -- guid -> { full = tooltip amount, used = absorbed since }
function ns:GetAbsorb(unit)
	if not unit then return 0 end
	if ns.testing and ns.fake and ns.fake[unit] then return ns.fake[unit].absorb or 0 end
	local now = GetTime()
	if now - cacheAt > 0.2 then wipe(cache); cacheAt = now end
	if cache[unit] then return cache[unit] end
	local total, unknown = 0, false
	if UnitExists(unit) then
		local names = AbsorbNames()
		for i = 1, 40 do
			local name, _, _, _, _, _, _, _, _, _, spellId = UnitBuff(unit, i)
			if not name then break end
			if names[name] then
				-- 1) the buff's own tooltip ("Absorbs 2230 damage")
				local n = ReadAbsorb(function(tip) tip:SetUnitBuff(unit, i) end)
				-- 2) some servers' buff tooltips have no number: use the spell's description
				if not n and spellId then
					n = ReadAbsorb(function(tip) tip:SetHyperlink("spell:" .. spellId) end)
				end
				if n then total = total + n else unknown = true end
			end
		end
	end
	-- most servers' tooltips show the shield's full value, not what's left: count down the
	-- damage it absorbed (combat log) until the tooltip value changes (new / refreshed shield)
	local g = UnitGUID(unit)
	if g then
		local st = absorbState[g]
		if total <= 0 then
			if not unknown then absorbState[g] = nil end
		elseif not st or st.full ~= total then
			absorbState[g] = { full = total, used = 0 }
		else
			total = math.max(0, total - st.used)
		end
	end
	-- a shield we can't read a number for: still show that it's there (a short striped piece)
	if total <= 0 and unknown then total = -1 end
	cache[unit] = total
	return total
end

-- absorbed damage from the combat log, per target GUID
ns:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, _, event, _, _, _, dstGUID, _, _, ...)
	local st = dstGUID and absorbState[dstGUID]
	if not st then return end
	local absorbed
	if event == "SWING_DAMAGE" then
		absorbed = select(6, ...)
	elseif event == "SPELL_DAMAGE" or event == "SPELL_PERIODIC_DAMAGE" or event == "RANGE_DAMAGE" then
		absorbed = select(9, ...)
	elseif event == "SWING_MISSED" then
		local missType, amount = ...
		if missType == "ABSORB" then absorbed = amount end
	elseif event == "SPELL_MISSED" or event == "SPELL_PERIODIC_MISSED" or event == "RANGE_MISSED" then
		local _, _, _, missType, amount = ...
		if missType == "ABSORB" then absorbed = amount end
	end
	if absorbed and absorbed > 0 then
		st.used = st.used + absorbed
		wipe(cache)
	end
end)

local absorbBars = {}
-- Layers on a health bar, bottom to top: the bar itself (background, health fill, shine),
-- the absorb shield, then the texts. Separate frames, so the order is guaranteed.
function ns:TextLayer(bar)
	if not bar.textLayer then
		bar.textLayer = CreateFrame("Frame", nil, bar)
		bar.textLayer:SetAllPoints(bar)
		bar.textLayer:SetFrameLevel(bar:GetFrameLevel() + 3)
	end
	return bar.textLayer
end

-- bar: a health StatusBar; getUnit(): the unit it shows. hpText / nameText (optional): the
-- number goes just left of the health text, and the name makes room for it
function ns:AttachAbsorb(bar, getUnit, hpText, nameText)
	-- own frame above the bar (so it's on top of the health fill), below the texts
	local layer = CreateFrame("Frame", nil, bar)
	layer:SetAllPoints(bar)
	layer:SetFrameLevel(bar:GetFrameLevel() + 1)
	bar.absorbLayer = layer
	ns:TextLayer(bar)
	-- bright diagonal stripes (like the modern game's absorb texture) ...
	bar.absorb = layer:CreateTexture(nil, "ARTWORK")
	bar.absorb:SetTexture(media.absorb)
	bar.absorb:Hide()
	-- ... ending in a bright cyan line with a soft glow
	bar.absorbEdge = layer:CreateTexture(nil, "OVERLAY")
	bar.absorbEdge:SetTexture(0.55, 0.95, 1, 1)
	bar.absorbEdge:SetWidth(2)
	bar.absorbEdge:Hide()
	bar.absorbGlow = layer:CreateTexture(nil, "OVERLAY")
	bar.absorbGlow:SetTexture(1, 1, 1, 1)
	bar.absorbGlow:SetGradientAlpha("HORIZONTAL", 0.4, 0.9, 1, 0, 0.4, 0.9, 1, 0.7)
	bar.absorbGlow:SetWidth(8)
	bar.absorbGlow:Hide()
	if hpText then
		bar.absorbText = ns:CreateText(ns:TextLayer(bar), math.max(11, floor(select(2, hpText:GetFont()) or 13) - 2), true, "RIGHT")
		bar.absorbText:SetTextColor(0.8, 0.96, 1)
		bar.absorbText:SetPoint("RIGHT", hpText, "LEFT", -5, 0)
		bar.absorbText:Hide()
		bar.absorbHp, bar.absorbName = hpText, nameText
	end
	absorbBars[#absorbBars + 1] = { bar = bar, getUnit = getUnit }
end

local function ShortNum(n)
	if n >= 1e4 then return format("%.1fk", n / 1e3) end
	return tostring(floor(n + 0.5))
end
local function PaintAbsorb(bar, amount)
	local min, max = bar:GetMinMaxValues()
	local cur = bar:GetValue() or 0
	local w = bar:GetWidth() or 0
	local unknownSize = amount == -1
	if unknownSize then amount = (max or 0) * 0.08 end
	if not amount or amount <= 0 or not max or max <= 0 or w <= 0 then
		bar.absorb:Hide(); bar.absorbEdge:Hide(); bar.absorbGlow:Hide()
		if bar.absorbText and bar.absorbText:IsShown() then
			bar.absorbText:Hide()
			if bar.absorbName then bar.absorbName:SetPoint("RIGHT", bar.absorbHp, "LEFT", -6, 0) end
		end
		return
	end
	local startX = w * (cur - (min or 0)) / (max - (min or 0))
	local width = math.min(w, w * amount / (max - (min or 0)))
	local over = startX + width > w
	if over then
		-- bigger than the missing health (e.g. full health): it would have no room after the
		-- health, so draw it over the end of the health bar instead, from the right, at its
		-- true size - a 10 percent shield covers the last 10 percent of the bar
		startX = w - width
	end
	if width >= 1 then
		bar.absorb:ClearAllPoints()
		bar.absorb:SetPoint("TOPLEFT", bar, "TOPLEFT", startX, 0)
		bar.absorb:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", startX, 0)
		bar.absorb:SetWidth(width)
		-- show a piece of the stripe image as wide as the shield (no stretching)
		bar.absorb:SetTexCoord(0, math.min(1, width / 256), 0, 1)
		bar.absorb:Show()
	else
		bar.absorb:Hide()
	end
	-- the bright line marks where the shield ends; when it overlaps the health it marks where
	-- it starts (the glow then faces into the shield)
	local edgeX = over and startX or math.min(w - 1, startX + math.max(width, 1))
	bar.absorbEdge:ClearAllPoints()
	bar.absorbEdge:SetPoint("TOP", bar, "TOPLEFT", edgeX, 0)
	bar.absorbEdge:SetPoint("BOTTOM", bar, "BOTTOMLEFT", edgeX, 0)
	bar.absorbEdge:Show()
	bar.absorbGlow:ClearAllPoints()
	if over then
		bar.absorbGlow:SetGradientAlpha("HORIZONTAL", 0.4, 0.9, 1, 0.7, 0.4, 0.9, 1, 0)
		bar.absorbGlow:SetPoint("TOPLEFT", bar.absorbEdge, "TOPRIGHT", 0, 0)
		bar.absorbGlow:SetPoint("BOTTOMLEFT", bar.absorbEdge, "BOTTOMRIGHT", 0, 0)
	else
		bar.absorbGlow:SetGradientAlpha("HORIZONTAL", 0.4, 0.9, 1, 0, 0.4, 0.9, 1, 0.7)
		bar.absorbGlow:SetPoint("TOPRIGHT", bar.absorbEdge, "TOPLEFT", 0, 0)
		bar.absorbGlow:SetPoint("BOTTOMRIGHT", bar.absorbEdge, "BOTTOMLEFT", 0, 0)
	end
	bar.absorbGlow:Show()
	if bar.absorbText then
		bar.absorbText:SetText(unknownSize and "+?" or ("+" .. ShortNum(amount)))
		if not bar.absorbText:IsShown() then
			bar.absorbText:Show()
			if bar.absorbName then bar.absorbName:SetPoint("RIGHT", bar.absorbText, "LEFT", -4, 0) end
		end
	end
end

local absorbTicker = CreateFrame("Frame")
local absorbAcc = 0
absorbTicker:SetScript("OnUpdate", function(_, e)
	absorbAcc = absorbAcc + e
	if absorbAcc < 0.25 then return end
	absorbAcc = 0
	for _, a in ipairs(absorbBars) do
		if a.bar:IsVisible() then
			local ok, err = pcall(function()
				local u = a.getUnit()
				PaintAbsorb(a.bar, u and ns:GetAbsorb(u) or 0)
			end)
			if not ok and err ~= a.lastErr then a.lastErr = err; ns:Report(err) end
		end
	end
end)

----------------------------------------------------------------------
-- Cast bars
----------------------------------------------------------------------
local castbars = {} -- unit -> { bar, ... }
local Cast = {}

function Cast:Paint()
	local c
	if self.failed then
		-- the bar holds for a moment after the cast ends: green if it went through, red if not
		c = (self.result == "ok") and (colors.castOk or colors.friendly) or (colors.castFail or colors.danger)
	elseif self.showResult then
		-- your own bar: blue while channeling, orange while casting
		c = self.channel and colors.channel or (self.baseColor or colors.kick)
	elseif self.notInterruptible then
		c = colors.locked
	elseif self.channel then
		c = colors.channel
	else
		c = self.baseColor or colors.kick
	end
	self.bar:SetStatusBarColor(c[1], c[2], c[3])
	-- white text with a black outline reads on both the filled and the unfilled part
	self.spell:SetTextColor(1, 1, 1)
	self.time:SetTextColor(1, 1, 1)
	if self.lock then
		if self.notInterruptible and not self.failed then self.lock:Show() else self.lock:Hide() end
	end
end

local function CastOnUpdate(self)
	local now = GetTime()
	if self.failed then
		if now > self.failed then
			self.failed = nil
			self:Stop()
		end
		return
	end
	if not self.endTime then return end
	if now >= self.endTime then
		self:Stop()
		return
	end
	local total = self.endTime - self.startTime
	local done = now - self.startTime
	if self.channel then
		self.bar:SetValue((total - done) / total)
	else
		self.bar:SetValue(done / total)
	end
	self.time:SetText(format("%.1f", self.endTime - now))
end

function Cast:Begin()
	if self.fake then return end
	local unit = self.unit
	if not unit or not UnitExists(unit) then self:Stop() return end
	local name, _, text, icon, startMS, endMS, _, _, notInt = UnitCastingInfo(unit)
	local channel = false
	if not name then
		name, _, text, icon, startMS, endMS, _, notInt = UnitChannelInfo(unit)
		channel = name and true or false
	end
	if not name then self:Stop() return end
	self.failed, self.result, self.succeeded = nil, nil, nil
	self.channel = channel
	self.notInterruptible = notInt and true or false
	self.startTime = startMS / 1000
	self.endTime = endMS / 1000
	self.spell:SetText(text ~= "" and text or name)
	if self.icon then self.icon.tex:SetTexture(icon); self.icon:Show() end
	self.bar:Show()
	self:Paint()
	self:SetScript("OnUpdate", CastOnUpdate)
	CastOnUpdate(self)
end

-- your own bar: show for a moment how the cast ended (green = went through, red = canceled / failed)
function Cast:Finish(ok, label)
	self.failed = GetTime() + 0.5
	self.result = ok and "ok" or "fail"
	self.endTime = nil
	self.bar:SetValue(1)
	self.bar:Show()
	if label then self.spell:SetText(label) end
	self.time:SetText("")
	self:Paint()
	self:SetScript("OnUpdate", CastOnUpdate)
end

function Cast:Succeeded()
	if self.showResult and self.endTime and not self.channel then self.succeeded = true end
end

function Cast:Stop()
	if self.failed then return end
	if self.showResult and self.endTime and self.bar:IsShown() and not self.fake then
		local left = self.endTime - GetTime()
		-- a cast ends with SUCCEEDED first; a channel that runs out is fine, stopped early is canceled
		local ok = self.succeeded or (self.channel and left < 0.3)
		self.succeeded = nil
		return self:Finish(ok, (not ok) and "CANCELED" or nil)
	end
	self.endTime = nil
	self:SetScript("OnUpdate", nil)
	self.bar:Hide()
	if self.icon then self.icon:Hide() end
end

function Cast:Interrupted(by)
	if not self.bar:IsShown() and not by then return end
	self.failed = GetTime() + 0.6
	self.result = "fail"
	self.endTime = nil
	self.bar:SetValue(1)
	self.bar:Show()
	self.spell:SetText(by and ("INTERRUPTED · " .. by) or (self.showResult and "CANCELED" or "INTERRUPTED"))
	self.time:SetText("")
	self:Paint()
	self:SetScript("OnUpdate", CastOnUpdate)
end

-- Sample cast for test mode
function Cast:Fake(name, icon, progress, notInterruptible, channel)
	self.fake = name and true or nil
	if not name then self:Stop() return end
	self:SetScript("OnUpdate", nil)
	self.failed, self.channel, self.notInterruptible = nil, channel, notInterruptible
	self.spell:SetText(name)
	self.time:SetText(format("%.1f", 1.5 * (1 - progress)))
	self.bar:SetValue(progress)
	if self.icon then self.icon.tex:SetTexture(icon); self.icon:Show() end
	self.bar:Show()
	self:Paint()
end

-- WoW also sends STOP / FAILED / INTERRUPTED for things that don't end the current cast:
-- the start of a channel (Penance), or pressing another spell while casting/channeling.
-- Blizzard's own cast bar checks first, and so do we.
local function StillCasting(unit)
	return unit and (UnitCastingInfo(unit) or UnitChannelInfo(unit))
end

function Cast:StopIfDone()
	if self.fake then return end
	if StillCasting(self.unit) then self:Begin() else self:Stop() end
end

function Cast:InterruptedIfDone(by)
	if self.fake then return end
	if StillCasting(self.unit) then self:Begin() else self:Interrupted(by) end
end

function Cast:SetUnit(unit)
	if self.unit and castbars[self.unit] then
		for i, b in ipairs(castbars[self.unit]) do
			if b == self then table.remove(castbars[self.unit], i) break end
		end
	end
	self.unit = unit
	if unit then
		castbars[unit] = castbars[unit] or {}
		table.insert(castbars[unit], self)
		self:Begin()
	end
end

-- opts: iconSize (0 = no icon), fontSize, color
function ns:CreateCastbar(parent, w, h, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(w, h)
	local iconSize = opts.iconSize or 0
	local barW = w
	if iconSize > 0 then
		f.icon = ns:CreateIcon(f, iconSize)
		f.icon:SetPoint("LEFT", f, "LEFT", 0, 0)
		barW = w - iconSize - 3
	end
	f.bar = ns:CreateBar(f, barW, h)
	f.bar:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	f.fontSize = opts.fontSize or math.max(11, floor(h * 0.7))
	f.spell = ns:CreateText(f.bar, f.fontSize, true, "LEFT")
	f.spell:SetPoint("LEFT", 6, 0)
	f.spell:SetPoint("RIGHT", -34, 0)
	f.time = ns:CreateText(f.bar, f.fontSize, true, "RIGHT")
	f.time:SetPoint("RIGHT", -6, 0)
	if opts.lock ~= false then
		f.lock = f.bar:CreateTexture(nil, "OVERLAY")
		f.lock:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-LOCK")
		f.lock:SetSize(h - 4, h - 4)
		f.lock:SetPoint("RIGHT", f.time, "LEFT", -4, 0)
		f.lock:Hide()
	end
	f.baseColor = opts.color
	f.showResult = opts.showResult
	for k, v in pairs(Cast) do f[k] = v end
	f.bar:Hide()
	if f.icon then f.icon:Hide() end
	return f
end

local function ForUnit(unit, method, ...)
	local list = castbars[unit]
	if not list then return end
	for _, b in ipairs(list) do b[method](b, ...) end
end

for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
	"UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }) do
	ns:On(ev, function(_, unit) ForUnit(unit, "Begin") end)
end
for _, ev in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
	ns:On(ev, function(_, unit) ForUnit(unit, "StopIfDone") end)
end
ns:On("UNIT_SPELLCAST_INTERRUPTED", function(_, unit) ForUnit(unit, "InterruptedIfDone") end)
ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit) ForUnit(unit, "Succeeded") end)

-- Re-check casts when a unit token points at someone new
local function RecheckAll(unit) ForUnit(unit, "Begin") end
ns:On("PLAYER_TARGET_CHANGED", function() RecheckAll("target") end)
ns:On("PLAYER_FOCUS_CHANGED", function() RecheckAll("focus") end)
ns:On("ARENA_OPPONENT_UPDATE", function(_, unit) if unit then RecheckAll(unit) end end)

-- Combat log tells us WHO interrupted
ns:Listen("INTERRUPTED", function(guid, by)
	for unit, list in pairs(castbars) do
		if UnitGUID(unit) == guid then
			for _, b in ipairs(list) do b:InterruptedIfDone(by) end
		end
	end
end)

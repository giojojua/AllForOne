-- AllForOne: arena analyzer — report window, after-match popup, /afo arena
local _, ns = ...
local colors = ns.colors
local A = ns.Analyzer
if not A then return end

local W, H, LIST_W, PAD = 900, 620, 220, 16
local win, popup
local selected -- match shown in the report

-- old saved matches (before the line-by-line report): which of their notes are big mistakes
-- (not cc_quarter: a crowd control at a quarter duration isn't a mistake)
local SHOWN_NOTES = { died_trinket = true, died_def = true, trinket_early = true, trinket_held = true,
	def_early = true, kick_missed = true, cc_wasted = true, cc_broken = true, cc_overlap = true }

local function ClassHex(class)
	local r, g, b = ns:ClassColor(class)
	return format("%02x%02x%02x", r * 255, g * 255, b * 255)
end
local function ClassName(token)
	return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token or ""]) or token or "?"
end
local function Who(p)
	local spec = p.spec and (" " .. ns:SpecName(p.spec)) or ""
	return format("|cff%s%s|r", ClassHex(p.class), ClassName(p.class) .. spec)
end
local function Short(n)
	n = n or 0
	if n >= 1e6 then return format("%.1fm", n / 1e6) end
	if n >= 1e3 then return format("%.1fk", n / 1e3) end
	return tostring(floor(n))
end
local function Top(tbl, n)
	local list = {}
	for k, v in pairs(tbl or {}) do list[#list + 1] = { k = k, v = v } end
	table.sort(list, function(a, b) return a.v > b.v end)
	while #list > n do table.remove(list) end
	return list
end
local RESULT = { win = "|cff4dc764WIN|r", loss = "|cffe5484dLOSS|r", draw = "|cffd9d9d9DRAW|r", left = "|cff8b8f96LEFT|r" }

local function IsMe(name) return name and name == UnitName("player") end
local function DeadName(d)
	if IsMe(d.name) then return "You" end
	return d.class and format("|cff%s%s|r", ClassHex(d.class), d.name or "?") or (d.name or "?")
end
local function IsHealerName(m, name)
	for _, p in ipairs(m.teamInfo or {}) do
		if p.name == name then return p.spec == "Holy" or p.spec == "Discipline" or p.spec == "Restoration" end
	end
end

-- the one or two lines that explain the result
function A:Verdict(m)
	local out = {}
	local first
	if m.result == "win" then
		for _, d in ipairs(m.deaths or {}) do if d.side == "them" then first = d break end end
		if first then
			local e
			for _, x in ipairs(m.enemies or {}) do if x.name == first.name then e = x end end
			out[1] = format("%s died first at %s%s.", DeadName(first), A.Fmt(first.t or 0),
				(e and e.ttd) and format(" (went down in %ds)", floor(e.ttd + 0.5)) or "")
			if e and (e.trinkets or 0) == 0 then out[2] = "They never used their PvP trinket." end
		else
			out[1] = "Nobody died; the match ended without a kill."
		end
		return out
	end
	if m.result ~= "loss" then
		out[1] = m.result == "draw" and "Draw: nobody won in time." or "You left the match before the end."
		return out
	end
	for _, d in ipairs(m.deaths or {}) do if d.side == "us" then first = d break end end
	if not first then
		out[1] = "Nobody on your team died (the match ended on time or someone left)."
		return out
	end
	local r = first.recap or {}
	local line = format("%s died first at %s", DeadName(first), A.Fmt(first.t or 0))
	if (r.total or 0) > 0 then
		local top = Top(r.dmg, 1)[1]
		line = line .. format(": %s damage in 10s%s", Short(r.total), top and (", mostly " .. top.k) or "")
	end
	out[1] = line .. "."
	-- why it worked: crowd control during the kill, no defensive, no trinket
	local selfCC, healerCC
	for _, c in ipairs(r.cc or {}) do
		local spell, who = c:match("^(.-) on (.+)$")
		if spell then
			if who == "them" then selfCC = selfCC or spell
			elseif IsHealerName(m, who) and who ~= first.name then healerCC = healerCC or format("%s (%s)", spell, who) end
		end
	end
	if healerCC then out[#out + 1] = "Your healer was in " .. healerCC .. " during the kill." end
	if selfCC then out[#out + 1] = format("%s in %s during the kill.", IsMe(first.name) and "You were" or "They were", selfCC) end
	if #(r.cds or {}) == 0 and not r.trinket and #out < 3 then
		out[#out + 1] = (IsMe(first.name) and "You" or "They") .. " used no defensive or trinket in those 10 seconds."
	end
	return out
end

----------------------------------------------------------------------
-- Report: the result, who died first and why, then one line per thing that happened
-- (time · who · what): every tracked cooldown of both teams, hard crowd control landing on
-- anyone (with how long it lasted), trinkets, deaths with their
-- last 10 seconds, and big mistakes in orange.
----------------------------------------------------------------------
local ICON_WARN = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:15:15|t "
local ICON_DEATH = "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:15:15|t "
local WARN, DEATH, MUTED = "ff8f52", "e5484d", "9a9ca0"
local function Icon(tex)
	return tex and ("|T" .. tex .. ":15:15:0:0:64:64:5:59:5:59|t ") or ""
end
local function SpellIcon(l)
	if l.k == "trinket" then return ns.trinketIcon end
	local r = l.spell and ((l.class and ns.CD[l.class .. ":" .. l.spell]) or ns.Racial[l.spell] or ns.CC[l.spell])
	return r and r.icon
end
local function WhoText(l)
	if l.k == "warn" or l.k == "gates" then return "" end
	local name = l.me and "You" or (l.who or "?")
	return l.class and format("|cff%s%s|r", ClassHex(l.class), name) or name
end
local function WhatText(l)
	if l.k == "gates" then return "|cff" .. MUTED .. "Gates open|r" end
	if l.k == "warn" then return ICON_WARN .. "|cff" .. WARN .. (l.text or "") .. "|r" end
	if l.k == "death" then return ICON_DEATH .. "|cff" .. DEATH .. "died|r" end
	local text = (l.k == "trinket") and "Trinket" or (l.spell or "?")
	if l.on then text = text .. " on " .. l.on end
	if l.pct then text = text .. format(" (%d%%)", l.pct) end
	if l.res then text = text .. ": " .. l.res end
	if l.warn then return ICON_WARN .. Icon(SpellIcon(l)) .. "|cff" .. WARN .. text .. "|r" end
	return Icon(SpellIcon(l)) .. text
end
-- the last 10 seconds before a teammate died, under their death line
local function RecapRows(m, l, Row)
	for _, d in ipairs(m.deaths or {}) do
		local r = d.recap
		if r and (d.name or ""):match("^[^-]+") == l.who and math.abs((d.t or 0) - l.t) <= 1.5 then
			if (r.total or 0) > 0 then
				local parts = {}
				for _, x in ipairs(Top(r.dmg, 3)) do parts[#parts + 1] = x.k .. " " .. Short(x.v) end
				Row("", "", "last 10s: " .. Short(r.total) .. " damage · " .. table.concat(parts, ", "), true)
			end
			if #(r.cc or {}) > 0 then Row("", "", "crowd control: " .. table.concat(r.cc, ", "), true) end
			if #(r.cds or {}) > 0 then Row("", "", "cooldowns used: " .. table.concat(r.cds, ", "), true) end
			if r.trinket then Row("", "", "used their trinket", true) end
			return
		end
	end
end

function A:ReportLines(m)
	local L = {}
	local function T(t, muted) L[#L + 1] = { text = t, muted = muted } end
	local function Row(a, b, c, muted) L[#L + 1] = { cols = { a, b, c }, muted = muted } end
	local function Gap() L[#L + 1] = { gap = true } end

	L[#L + 1] = { text = format("%s  ·  %s  ·  %s  ·  %s", RESULT[m.result or "left"] or "?", m.map or "?",
		m.bracket and (m.bracket .. "v" .. m.bracket) or "arena", A.Fmt(m.duration or 0)), title = true }
	T(m.date or "", true)
	local us, them = {}, {}
	for _, p in ipairs(m.teamInfo or {}) do us[#us + 1] = Who(p) end
	for _, e in ipairs(m.enemies or {}) do them[#them + 1] = Who(e) end
	T("You: " .. table.concat(us, ", "))
	T("Them: " .. table.concat(them, ", "))
	Gap()
	for _, v in ipairs(A:Verdict(m)) do T(v) end
	Gap()
	if m.lines then
		for _, packed in ipairs(m.lines) do
			local l = A.Unpack(packed)
			Row(A.Fmt(l.t), WhoText(l), WhatText(l))
			if l.k == "death" then RecapRows(m, l, Row) end
		end
		if #m.lines == 0 then T("Nothing recorded.", true) end
	else
		-- recorded before the line-by-line report: its short timeline, then its big mistakes
		for _, t in ipairs(m.timeline or {}) do Row(A.Fmt(t.t), "", t.text) end
		for _, n in ipairs(m.notes or {}) do
			if SHOWN_NOTES[n.kind] then Row("", "", ICON_WARN .. "|cff" .. WARN .. (n.text or "") .. "|r") end
		end
	end
	return L
end

-- big mistakes in a match (the popup counts them)
function A:MistakeCount(m)
	local n = 0
	if m.lines then
		for _, packed in ipairs(m.lines) do
			local l = A.Unpack(packed)
			if l.k == "warn" or l.warn then n = n + 1 end
		end
	else
		for _, x in ipairs(m.notes or {}) do if SHOWN_NOTES[x.kind] then n = n + 1 end end
	end
	return n
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local lines, listButtons = {}, {}
local content, list

local function Button(parent, label, w, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, 24)
	ns:Skin(b)
	b.text = ns:CreateText(b, 12, true, "CENTER")
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function() b.text:SetTextColor(colors.kick[1], colors.kick[2], colors.kick[3]) end)
	b:SetScript("OnLeave", function() b.text:SetTextColor(1, 1, 1) end)
	return b
end

-- A scroll area with a thin scroll bar on its right edge (drag it, click the track,
-- or use the mouse wheel anywhere over the area).
local BAR_W = 8
local function Scroll(parent, w, h)
	local sf = CreateFrame("ScrollFrame", nil, parent)
	sf:SetSize(w - BAR_W - 6, h)
	local child = CreateFrame("Frame", nil, sf)
	child:SetSize(w - BAR_W - 6, 10)
	sf:SetScrollChild(child)

	local bar = CreateFrame("Slider", nil, parent)
	bar:SetOrientation("VERTICAL")
	bar:SetWidth(BAR_W)
	bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 6, 0)
	bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 6, 0)
	ns:Skin(bar)
	local thumb = bar:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture(colors.muted[1], colors.muted[2], colors.muted[3], 1)
	thumb:SetSize(BAR_W, 40)
	bar:SetThumbTexture(thumb)
	bar:SetValueStep(1)
	bar:SetMinMaxValues(0, 0)
	bar:SetValue(0)
	bar:EnableMouseWheel(true)
	bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)

	-- range + thumb size follow the content height
	function sf:UpdateBar()
		local max = math.max(0, child:GetHeight() - self:GetHeight())
		bar:SetMinMaxValues(0, max)
		thumb:SetHeight(math.max(24, h * h / math.max(h, child:GetHeight())))
		if max == 0 then bar:Hide() else bar:Show() end
		if bar:GetValue() > max then bar:SetValue(max) end
	end
	function sf:ScrollTo(v)
		bar:SetValue(v)
		self:SetVerticalScroll(v)
	end
	local function Wheel(_, delta)
		local _, max = bar:GetMinMaxValues()
		local v = math.max(0, math.min(max, bar:GetValue() - delta * 40))
		bar:SetValue(v)
	end
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", Wheel)
	bar:SetScript("OnMouseWheel", Wheel)
	sf.child, sf.bar = child, bar
	return sf
end

local COL_X, COL_W = { 0, 46, 172 }, { 42, 122 } -- time · who · what (the rest of the width)
local function ShowReport(m)
	selected = m
	local child = content.child
	local width = child:GetWidth()
	for _, fs in ipairs(lines) do fs:Hide() end
	if not m then content:UpdateBar(); content:ScrollTo(0) return end
	local used = 0
	local function FS()
		used = used + 1
		local fs = lines[used]
		if not fs then
			fs = child:CreateFontString(nil, "OVERLAY")
			fs:SetJustifyH("LEFT")
			fs:SetJustifyV("TOP")
			lines[used] = fs
		end
		return fs
	end
	local y = 0
	for _, l in ipairs(A:ReportLines(m)) do
		if l.gap then
			y = y + 10
		elseif l.cols then
			local h = 17
			for c = 1, 3 do
				local fs = FS()
				ns:Font(fs, 13, false)
				local w = COL_W[c] or (width - COL_X[c])
				fs:SetWidth(w)
				fs:SetText(l.cols[c] or "")
				if c == 1 or l.muted then fs:SetTextColor(0.6, 0.61, 0.64) else fs:SetTextColor(1, 1, 1) end
				fs:ClearAllPoints()
				fs:SetPoint("TOPLEFT", child, "TOPLEFT", COL_X[c], -y)
				local wraps = math.max(1, ceil((fs:GetStringWidth() or 0) / math.max(1, w)))
				fs:SetHeight(17 * wraps)
				fs:Show()
				h = math.max(h, 17 * wraps)
			end
			y = y + h + 1
		else
			local fs = FS()
			ns:Font(fs, l.title and 18 or 13, l.title)
			fs:SetWidth(width)
			fs:SetText(l.text)
			if l.muted then fs:SetTextColor(0.72, 0.73, 0.75) else fs:SetTextColor(1, 1, 1) end
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
			local lineH = l.title and 22 or 17
			local wraps = math.max(1, ceil((fs:GetStringWidth() or 0) / math.max(1, width)))
			fs:SetHeight(lineH * wraps)
			fs:Show()
			y = y + lineH * wraps + 1
		end
	end
	child:SetHeight(y + 10)
	content:UpdateBar()
	content:ScrollTo(0)
	for _, b in ipairs(listButtons) do
		if b.match == m then b.fill:SetTexture(0.16, 0.17, 0.19, 1) else b.fill:SetTexture(colors.bg[1], colors.bg[2], colors.bg[3], 1) end
	end
end

local function FillList(extra)
	local matches = {}
	if extra then matches[1] = extra end
	local stored = A:Matches()
	for i = #stored, 1, -1 do matches[#matches + 1] = stored[i] end
	local child = list.child
	for _, b in ipairs(listButtons) do b:Hide() end
	for i, m in ipairs(matches) do
		local b = listButtons[i]
		if not b then
			b = CreateFrame("Button", nil, child)
			b:SetSize(LIST_W - BAR_W - 8, 40)
			ns:Skin(b)
			b.top = ns:CreateText(b, 13, true, "LEFT")
			b.top:SetPoint("TOPLEFT", 6, -5)
			b.top:SetPoint("RIGHT", -6, 0)
			b.bottom = ns:CreateText(b, 11, false, "LEFT")
			b.bottom:SetPoint("BOTTOMLEFT", 6, 5)
			b.bottom:SetPoint("RIGHT", -6, 0)
			b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			b:SetScript("OnClick", function(self, button)
				-- right-click: fix a wrong result by hand, WIN -> LOSS -> DRAW -> WIN
				if button == "RightButton" and not self.match.test then
					local nextResult = { win = "loss", loss = "draw", draw = "win" }
					A:SetResult(self.match, nextResult[self.match.result or ""] or "win")
					local keep = selected
					FillList()
					ShowReport(keep)
					return
				end
				ShowReport(self.match)
			end)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(self.match.date or "")
				GameTooltip:AddLine("Right-click to fix the result: WIN > LOSS > DRAW", 0.75, 0.76, 0.78)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			listButtons[i] = b
		end
		b.match = m
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(i - 1) * 44)
		b.top:SetText(format("%s  %s  %s", RESULT[m.result or "left"] or "?", A.Fmt(m.duration or 0), m.test and "|cfff2b33dSAMPLE|r" or (m.map or "")))
		local names = {}
		for _, e in ipairs(m.enemies or {}) do names[#names + 1] = format("|cff%s%s|r", ClassHex(e.class), ClassName(e.class)) end
		b.bottom:SetText(table.concat(names, " "))
		b:Show()
	end
	child:SetHeight(math.max(10, #matches * 44))
	list:UpdateBar()
	return matches
end

local function Build()
	win = CreateFrame("Frame", "AllForOneAnalyzer", UIParent)
	win:SetSize(W, H)
	win:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
	win:SetScale((768 / 1080) / UIParent:GetEffectiveScale())
	win:SetFrameStrata("DIALOG")
	win:EnableMouse(true)
	win:SetMovable(true)
	win:SetClampedToScreen(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	ns:Skin(win)
	win.fill:SetTexture(0.04, 0.045, 0.05, 0.97)
	tinsert(UISpecialFrames, "AllForOneAnalyzer")

	local title = ns:CreateText(win, 18, true, "LEFT")
	title:SetPoint("TOPLEFT", PAD, -PAD)
	title:SetText("ARENA ANALYZER")
	local sub = ns:CreateText(win, 12, false, "LEFT")
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	sub:SetTextColor(colors.muted[1], colors.muted[2], colors.muted[3])
	sub:SetText("This character's last 50 arenas · every cooldown, trinket and death, line by line · big mistakes in orange")
	local close = Button(win, "×", 24, function() win:Hide() end)
	close:SetPoint("TOPRIGHT", -PAD + 4, -PAD + 4)

	local top = 62
	list = Scroll(win, LIST_W, H - top - PAD)
	list:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -top)
	content = Scroll(win, W - LIST_W - 3 * PAD, H - top - PAD)
	content:SetPoint("TOPLEFT", list, "TOPRIGHT", PAD + BAR_W + 6, 0)
	content.child:SetWidth(W - LIST_W - 3 * PAD - BAR_W - 6)

	win.empty = ns:CreateText(content.child, 14, false, "LEFT")
	win.empty:SetPoint("TOPLEFT", 0, 0)
	win.empty:SetWidth(W - LIST_W - 3 * PAD - BAR_W - 6)
	win.empty:SetTextColor(colors.muted[1], colors.muted[2], colors.muted[3])
	win.empty:SetText("No arenas recorded yet. Play an arena match and the report shows up here.\n\n/afo arena test shows a sample report.")
	win:Hide()
end

function A:Open(m, extra)
	if not win then Build() end
	local matches = FillList(extra)
	m = m or matches[1]
	if m then win.empty:Hide() else win.empty:Show() end
	ShowReport(m)
	win:Show()
end

function A:Toggle()
	if win and win:IsShown() then win:Hide() else A:Open() end
end

----------------------------------------------------------------------
-- After a match: a small popup with the headline
----------------------------------------------------------------------
local function ShowPopup(m)
	if ns.db.analyzerPopup == false then return end
	if not popup then
		popup = CreateFrame("Frame", nil, ns.root)
		popup:SetSize(520, 50)
		popup:SetPoint("TOP", ns.root, "TOP", 0, -160)
		popup:SetFrameStrata("HIGH")
		ns:Skin(popup)
		popup.fill:SetTexture(0.04, 0.045, 0.05, 0.95)
		popup.text = ns:CreateText(popup, 14, true, "LEFT")
		popup.text:SetPoint("TOPLEFT", 12, -9)
		popup.reason = ns:CreateText(popup, 12, false, "LEFT")
		popup.reason:SetPoint("BOTTOMLEFT", 12, 9)
		popup.reason:SetPoint("RIGHT", -150, 0)
		popup.reason:SetHeight(14)
		popup.reason:SetTextColor(0.85, 0.86, 0.88)
		popup.open = Button(popup, "OPEN REPORT", 110, function() popup:Hide(); A:Open(popup.match) end)
		popup.open:SetPoint("RIGHT", -38, 0)
		popup.close = Button(popup, "×", 24, function() popup:Hide() end)
		popup.close:SetPoint("RIGHT", -6, 0)
		popup:SetScript("OnUpdate", function(self, e)
			self.left = (self.left or 0) - e
			if self.left <= 0 then self:Hide() end
		end)
	end
	popup.match = m
	local n = A:MistakeCount(m)
	popup.text:SetText(format("%s  %s  ·  %s", RESULT[m.result or "left"] or "?", A.Fmt(m.duration or 0),
		n == 0 and "no big mistakes" or format("%d mistake%s", n, n == 1 and "" or "s")))
	popup.reason:SetText((A:Verdict(m)[1] or ""))
	popup.left = 30
	popup:Show()
end

ns:Listen("ANALYZER_MATCH", function(m) ShowPopup(m) end)

----------------------------------------------------------------------
-- Sample report (/afo arena test): not saved
----------------------------------------------------------------------
function A:Sample()
	local _, myClass = UnitClass("player")
	local me = UnitName("player")
	local function N(id, fallback) return GetSpellInfo(id) or fallback end
	-- your class: a defensive, a class cooldown, and a defensive used too early
	local DEF = { DRUID = { 22812, 61336 }, MAGE = { 43039, 45438 }, PALADIN = { 498, 642 }, ROGUE = { 26669, 31224 },
		WARRIOR = { 55694, 871 }, HUNTER = { 19263, 19263 }, PRIEST = { 33206, 47585 }, SHAMAN = { 30823, 30823 },
		DEATHKNIGHT = { 48707, 48792 }, WARLOCK = { 47860, 47860 } }
	local def = DEF[myClass or ""] or DEF.DRUID
	local mine = ns.classCooldowns and ns.classCooldowns[myClass] or {}
	local c1 = N(def[1], "Barkskin")
	local c2 = mine[1] and mine[1].name or N(29166, "Innervate")
	local c3 = N(def[2], "Survival Instincts")
	local P = A.Pack
	local m = {
		test = true, date = date("%Y-%m-%d %H:%M"), map = "Nagrand Arena", bracket = 3, duration = 163, result = "loss",
		myClass = myClass, mySpec = nil, comp = "PALADIN+ROGUE+WARRIOR",
		teamInfo = { { name = me, class = myClass }, { name = "Lumen", class = "PRIEST", spec = "Discipline" }, { name = "Shade", class = "ROGUE", spec = "Subtlety" } },
		enemies = {
			{ n = 1, name = "Grimtusk", class = "WARRIOR", spec = "Arms", trinkets = 1, defUsed = {} },
			{ n = 2, name = "Vex", class = "ROGUE", spec = "Subtlety", trinkets = 0, defUsed = {} },
			{ n = 3, name = "Valor", class = "PALADIN", spec = "Holy", trinkets = 0, defUsed = {} },
		},
		deaths = {
			{ name = "Lumen", class = "PRIEST", side = "us", t = 158, first = true,
				recap = { total = 24800, dmg = { ["Mortal Strike (Grimtusk)"] = 9100, ["Eviscerate (Vex)"] = 7400, ["Melee (Grimtusk)"] = 5200 },
					cc = { "Fear on " .. (me or "you"), "Kidney Shot on them" }, cds = { N(33206, "Pain Suppression") } } },
		},
		lines = {
			P({ t = 0, k = "gates" }),
			P({ t = 3, k = "cc", who = "Shade", class = "ROGUE", spell = N(51724, "Sap"), on = "Valor", res = "broken after 4.2s" }),
			P({ t = 14, k = "cd", who = "Vex", class = "ROGUE", spell = N(1766, "Kick"), on = "Lumen", res = "interrupted " .. N(48071, "Flash Heal") }),
			P({ t = 19, k = "cc", who = "Vex", class = "ROGUE", spell = N(1833, "Cheap Shot"), on = "Lumen", res = "4.0s" }),
			P({ t = 21, k = "cd", who = "Vex", class = "ROGUE", spell = N(51713, "Shadow Dance") }),
			P({ t = 22, k = "cd", who = me, class = myClass, me = true, spell = c1, pct = 78 }),
			P({ t = 29, k = "cd", who = "Lumen", class = "PRIEST", spell = N(33206, "Pain Suppression"), on = "you", pct = 34 }),
			P({ t = 34, k = "trinket", who = me, class = myClass, me = true, res = N(408, "Kidney Shot") }),
			P({ t = 41, k = "cd", who = "Grimtusk", class = "WARRIOR", spell = N(5246, "Intimidating Shout") }),
			P({ t = 58, k = "cd", who = me, class = myClass, me = true, spell = c2 }),
			P({ t = 64, k = "cd", who = me, class = myClass, me = true, spell = c3, pct = 92, warn = true, res = "little damage coming in" }),
			P({ t = 77, k = "cd", who = "Vex", class = "ROGUE", spell = N(31224, "Cloak of Shadows"), pct = 41 }),
			P({ t = 96, k = "cd", who = "Shade", class = "ROGUE", spell = N(1766, "Kick"), on = "Valor", res = "interrupted " .. N(48782, "Holy Light") }),
			P({ t = 100, k = "cd", who = "Shade", class = "ROGUE", spell = N(2094, "Blind"), on = "Grimtusk", res = "10.0s" }),
			P({ t = 112, k = "warn", me = true, text = N(118, "Polymorph") .. " on Valor: immune" }),
			P({ t = 120, k = "trinket", who = "Grimtusk", class = "WARRIOR", res = N(6215, "Fear") }),
			P({ t = 151, k = "warn", me = true, text = "Sat in " .. N(6215, "Fear") .. " (8s) with trinket ready while Lumen was at 21%" }),
			P({ t = 158, k = "death", who = "Lumen", class = "PRIEST" }),
		},
	}
	A:Open(m, m)
end

----------------------------------------------------------------------
-- /afo arena [test | reset]
----------------------------------------------------------------------
local resetAsked = 0
function ns:AnalyzeCommand(arg)
	arg = strlower(strtrim(arg or ""))
	if arg == "test" then
		A:Sample()
	elseif arg == "reset" then
		if GetTime() - resetAsked < 10 then
			A:Reset()
			resetAsked = 0
			ns:Print("arena history of this character deleted")
			if win and win:IsShown() then A:Open() end
		else
			resetAsked = GetTime()
			ns:Print("this deletes all recorded arenas of this character - type /afo arena reset again within 10 seconds to confirm")
		end
	else
		A:Toggle()
	end
end

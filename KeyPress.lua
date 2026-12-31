local _, ns = ...

----------------------------------------------------------------------
-- Cast on key press (like SnowfallKeyPress): the game runs bar keys when the key comes back UP;
-- with this on, they act the moment the key goes DOWN.
--
-- How: every key bound to a bar button (bar 1, bars 2-5, stances / forms, pet bar) is taken
-- over (override bindings, your saved keybinds are left alone) by a small secure button that
-- fires on key down and clicks the real bar button. The real button does the rest, so pages,
-- forms, self-cast modifiers and macros on the bars all work as before.
-- Bar 1's keys go to BonusActionButton1-12 in Cat / Bear Form, Stealth, stances and possess
-- (the buttons that show there), and back to the game in vehicles (the vehicle bar). A secure
-- handler switches them, also in combat. Extra macros on a bar slot / with a key of their own
-- use the same buttons (Macros.lua asks ns.KeyDownTarget for them).
----------------------------------------------------------------------

-- binding command -> button it runs (and in a form / stance / possess, for bar 1)
local COMMANDS = {}
for i = 1, 12 do
	COMMANDS[#COMMANDS + 1] = { "ACTIONBUTTON" .. i, "ActionButton" .. i, "BonusActionButton" .. i }
	COMMANDS[#COMMANDS + 1] = { "MULTIACTIONBAR1BUTTON" .. i, "MultiBarBottomLeftButton" .. i }
	COMMANDS[#COMMANDS + 1] = { "MULTIACTIONBAR2BUTTON" .. i, "MultiBarBottomRightButton" .. i }
	COMMANDS[#COMMANDS + 1] = { "MULTIACTIONBAR3BUTTON" .. i, "MultiBarRightButton" .. i }
	COMMANDS[#COMMANDS + 1] = { "MULTIACTIONBAR4BUTTON" .. i, "MultiBarLeftButton" .. i }
end
for i = 1, 10 do
	COMMANDS[#COMMANDS + 1] = { "SHAPESHIFTBUTTON" .. i, "ShapeshiftButton" .. i }
	COMMANDS[#COMMANDS + 1] = { "BONUSACTIONBUTTON" .. i, "PetActionButton" .. i } -- the pet bar
end

-- in a vehicle: the game's own keys (vehicle bar); in a form / stance / possess: bar 1's keys
-- go to the bonus buttons
local DRIVER = "[vehicleui] off; [bonusbar:1][bonusbar:2][bonusbar:3][bonusbar:4][bonusbar:5] bonus; normal"

local function On() return ns.db and ns.db.keyDown ~= false end

-- one secure key-down button per real button: it clicks the real one
local proxies = {}
local function Proxy(target)
	if proxies[target] then return proxies[target] end
	local real = _G[target]
	if not real or InCombatLockdown() then return nil end -- set up out of combat only
	local p = CreateFrame("Button", "AFOKeyDown_" .. target, UIParent, "SecureActionButtonTemplate")
	p:RegisterForClicks("AnyDown")
	p:SetAttribute("type", "click")
	p:SetAttribute("clickbutton", real)
	proxies[target] = p:GetName()
	return proxies[target]
end

-- for Macros.lua: the button a key should click (the key-down one when this is on)
function ns.KeyDownTarget(name)
	return (On() and Proxy(name)) or name
end

local header = CreateFrame("Frame", "AFOKeyDownHeader", UIParent, "SecureHandlerStateTemplate")
header:SetAttribute("_onstate-kd", [[
	self:ClearBindings()
	if newstate == "off" then return end
	for i = 1, self:GetAttribute("count") or 0 do
		local key = self:GetAttribute("key" .. i)
		local name = (newstate == "bonus" and self:GetAttribute("bonus" .. i)) or self:GetAttribute("normal" .. i)
		if key and name then self:SetBindingClick(false, key, name) end
	end
]])

local lastSig
local function Build()
	local entries = {}
	if On() then
		for _, c in ipairs(COMMANDS) do
			local normal, bonus = Proxy(c[2]), Proxy(c[3] or c[2])
			if normal and bonus then
				for _, key in ipairs({ GetBindingKey(c[1]) }) do
					entries[#entries + 1] = { key, normal, bonus }
				end
			end
		end
	end
	-- nothing changed (our own override bindings fire UPDATE_BINDINGS too): leave it
	local parts = {}
	for i, e in ipairs(entries) do parts[i] = table.concat(e, "=") end
	local sig = table.concat(parts, ";")
	if sig == lastSig then return end
	lastSig = sig
	for i, e in ipairs(entries) do
		header:SetAttribute("key" .. i, e[1])
		header:SetAttribute("normal" .. i, e[2])
		header:SetAttribute("bonus" .. i, e[3])
	end
	header:SetAttribute("count", #entries)
	if #entries > 0 then
		RegisterStateDriver(header, "kd", DRIVER)
		-- apply now: the driver only fires when the state changes
		header:SetAttribute("state-kd", SecureCmdOptionParse(DRIVER))
	else
		UnregisterStateDriver(header, "kd")
		header:SetAttribute("state-kd", "off")
	end
end

local function Apply() ns:SafeCall(Build) end

-- the setting was switched: bars and extra macros
function ns:ApplyKeyDown()
	Apply()
	if ns.ApplyExtraMacros then ns.ApplyExtraMacros() end
end

ns:Listen("LOGIN", Apply)
ns:On("UPDATE_BINDINGS", function() if ns.db then Apply() end end)

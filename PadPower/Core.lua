-- PadPower: Segen, Aura, Siegel und Zorn der Gerechtigkeit per Gamepad (WoW Forever)
-- Prinzip: Jede Aktion ist ein Button, der sich per CLICK-Binding auf eine
-- Gamepad-Taste legen lässt. Der Segen-Button sucht vor jedem Druck (außerhalb
-- des Kampfes) das nächste Gruppenmitglied, dem dein Segen fehlt. Im Kampf
-- geht er eine beim Pull festgelegte Liste der Reihe nach durch.

local ADDON = ...

if select(2, UnitClass("player")) ~= "PALADIN" then return end

------------------------------------------------------------------------
-- Daten
------------------------------------------------------------------------

-- id = normaler Segen, gid = Großer Segen (zählt beim Prüfen ebenfalls)
local BLESSINGS = {
	{ key = "KINGS",  id = 20217, gid = 25898, en = "Blessing of Kings",     gen = "Greater Blessing of Kings" },
	{ key = "MIGHT",  id = 19740, gid = 25782, en = "Blessing of Might",     gen = "Greater Blessing of Might" },
	{ key = "WISDOM", id = 19742, gid = 25894, en = "Blessing of Wisdom",    gen = "Greater Blessing of Wisdom" },
	{ key = "SANC",   id = 20911, gid = 25899, en = "Blessing of Sanctuary", gen = "Greater Blessing of Sanctuary" },
	{ key = "LIGHT",  id = 19977, gid = 25890, en = "Blessing of Light",     gen = "Greater Blessing of Light" },
	{ key = "SALV",   id = 1038,  gid = 25895, en = "Blessing of Salvation", gen = "Greater Blessing of Salvation" },
}
local BY_KEY = {}
for _, b in ipairs(BLESSINGS) do BY_KEY[b.key] = b end

local FURY_ID, FURY_EN = 25780, "Righteous Fury"
-- Heilig auf WoW Forever (Zauber-IDs laut Guides; Namen als Rückfall)
local OATH_ID, OATH_EN = 1328548, "Oath of Light"
local VIGIL_ID, VIGIL_EN = 1310911, "Light's Vigil"
local SHOCK_ID, SHOCK_EN = 20473, "Holy Shock"
local AURA_ID, AURA_EN = 465, "Devotion Aura"
local SEAL_ID, SEAL_EN = 21084, "Seal of Righteousness"

-- Bevorzugte Reihenfolge je Klasse, falls nichts zugewiesen ist (erster bekannter Segen gewinnt)
local PHYS = { "KINGS", "MIGHT" }
local CASTER = { "KINGS", "WISDOM" }
local CLASS_DEFAULT = {
	WARRIOR = PHYS, ROGUE = PHYS, HUNTER = { "KINGS", "MIGHT", "WISDOM" },
	MAGE = CASTER, WARLOCK = CASTER, PRIEST = CASTER,
	DRUID = CASTER, SHAMAN = CASTER, PALADIN = CASTER,
}
local SELF_DEFAULT = { "SANC", "KINGS", "MIGHT" }
-- Eigener Segen ohne Zuweisung, je nach Spec
local SELF_BY_SPEC = {
	PROT = { "SANC", "KINGS", "MIGHT" },
	HOLY = { "WISDOM", "KINGS" },
	RET  = { "MIGHT", "KINGS" },
}
local SPEC_DE = { HOLY = "Heilig", PROT = "Schutz", RET = "Vergeltung" }
-- Talentbäume in fester Reihenfolge; Dateinamen als zweite Erkennung
local SPEC_TABS = { "HOLY", "PROT", "RET" }
local SPEC_FILES = { PaladinHoly = "HOLY", PaladinProtection = "PROT", PaladinCombat = "RET" }

local ACTIONS = {
	segen    = "PadPowerBlessButton",
	zorn     = "PadPowerFuryButton",
	aura     = "PadPowerAuraButton",
	siegel   = "PadPowerSealButton",
	zuweisen = "PadPowerAssignButton",
	alles    = "PadPowerAllButton",
	menu     = "PadPowerMenuButton",
	eid      = "PadPowerOathButton",
	wacht    = "PadPowerVigilButton",
}

_G.BINDING_HEADER_PADPOWER = "PadPower"
_G["BINDING_NAME_CLICK PadPowerBlessButton:LeftButton"]  = "Nächsten fehlenden Segen verteilen"
_G["BINDING_NAME_CLICK PadPowerFuryButton:LeftButton"]   = "Zorn der Gerechtigkeit"
_G["BINDING_NAME_CLICK PadPowerAuraButton:LeftButton"]   = "Aura wirken"
_G["BINDING_NAME_CLICK PadPowerSealButton:LeftButton"]   = "Siegel wirken"
_G["BINDING_NAME_CLICK PadPowerAssignButton:LeftButton"] = "Segen für Klasse des Ziels wechseln"
_G["BINDING_NAME_CLICK PadPowerAllButton:LeftButton"]    = "Alles durchgehen (Zorn, Aura, Segen, Siegel)"
_G["BINDING_NAME_CLICK PadPowerMenuButton:LeftButton"]   = "Einstellungsmenü öffnen/schließen"
_G["BINDING_NAME_CLICK PadPowerOathButton:LeftButton"]   = "Oath of Light (Eid auf Tank/Fokus)"
_G["BINDING_NAME_CLICK PadPowerVigilButton:LeftButton"]  = "Light's Vigil legen"

local db
local DEFAULTS = {
	assign = {},       -- [CLASS] = BLESSING_KEY
	players = {},      -- ["Name-Realm"] = BLESSING_KEY (hat Vorrang vor der Klasse)
	self = nil,        -- BLESSING_KEY für dich selbst
	aura = nil,        -- Zaubername (nil = Andachtsaura)
	seal = nil,        -- Zaubername (nil = Siegel der Rechtschaffenheit)
	tank = true,       -- Zorn-Warnung an
	allSeal = true,    -- Alles-Taste wirkt am Ende auch das Siegel
	refresh = 60,      -- Sekunden Restlaufzeit, ab der neu gesegnet wird
	binds = {},        -- [aktion] = Tastenname (Override-Bindings)
	locked = false,
	scale = 1,
	overview = true,   -- Segen-Übersicht unter dem HUD anzeigen
	spec = "AUTO",     -- AUTO, HOLY, PROT oder RET
	oathMode = "TANK", -- Eid-Ziel: TANK, FOCUS oder TARGET
	oathTarget = nil,  -- fester Spielername für den Eid (/padp eid NAME)
	vigilMode = "OATH",-- Wacht-Ziel: OATH (wer den Eid hat) oder TARGET
	-- Layout (Menü-Seite "Layout")
	size = 44,         -- Kantenlänge der Buttons
	gap = 6,           -- Abstand zwischen den Buttons
	orient = "H",      -- H = Zeile, V = Spalte, G = Raster (3 breit)
	ovPos = "BOTTOM",  -- Übersicht: BOTTOM, LEFT, RIGHT
	round = true,      -- runde Symbole
	labels = true,     -- Beschriftung unter den Buttons
	alpha = 1,         -- Deckkraft
	showMode = "ALWAYS", -- ALWAYS oder GROUP (allein ausblenden)
	combatHide = false,-- im Kampf ausblenden
	idleFade = false,  -- abdunkeln, wenn nichts zu tun ist
	blessDur = {},     -- gelernte Segensdauer pro Zaubername (für die Übersicht im Kampf)
}

------------------------------------------------------------------------
-- Hilfsfunktionen
------------------------------------------------------------------------

local function Print(msg)
	print("|cfff58cbaPadPower|r: " .. tostring(msg))
end

local function SpellName(id, fallback)
	local n
	if C_Spell and C_Spell.GetSpellName then
		n = C_Spell.GetSpellName(id)
	elseif GetSpellInfo then
		n = GetSpellInfo(id)
	end
	return n or fallback
end

local function SpellIcon(name)
	if not name then return nil end
	if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(name) end
	if GetSpellTexture then return GetSpellTexture(name) end
end

local function IsKnown(id, name)
	if IsPlayerSpell and id and IsPlayerSpell(id) then return true end
	if not name then return false end
	if C_Spell and C_Spell.GetSpellInfo then return C_Spell.GetSpellInfo(name) ~= nil end
	if GetSpellInfo then return GetSpellInfo(name) ~= nil end
	return false
end

local function BlessName(b) return SpellName(b.id, b.en) end
local function GreaterName(b) return SpellName(b.gid, b.gen) end
local function BlessKnown(b) return IsKnown(b.id, BlessName(b)) end

local function FuryName() return SpellName(FURY_ID, FURY_EN) end
local function OathName() return SpellName(OATH_ID, OATH_EN) end
local function VigilName() return SpellName(VIGIL_ID, VIGIL_EN) end
local function ShockName() return SpellName(SHOCK_ID, SHOCK_EN) end
local function AuraName() return db.aura or SpellName(AURA_ID, AURA_EN) end
local function SealName() return db.seal or SpellName(SEAL_ID, SEAL_EN) end

-- Restlaufzeit eines Buffs (nach Name) oder nil, wenn nicht vorhanden.
-- pcall, weil der moderne Client Aura-Daten im Kampf teils verbirgt.
local function BuffRemaining(unit, spellName)
	if not spellName then return nil end
	local now = GetTime()
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
			if not aura then break end
			local ok, hit = pcall(function() return aura.name == spellName end)
			if ok and hit then
				local ok2, exp = pcall(function()
					local e = aura.expirationTime
					if not e or e == 0 then return math.huge end
					return e - now
				end)
				return ok2 and exp or math.huge
			end
		end
	elseif UnitBuff then
		for i = 1, 40 do
			local name, _, _, _, _, exp = UnitBuff(unit, i)
			if not name then break end
			if name == spellName then
				if not exp or exp == 0 then return math.huge end
				return exp - now
			end
		end
	end
	return nil
end

local function BlessingRemaining(unit, b)
	local a = BuffRemaining(unit, BlessName(b))
	local g = BuffRemaining(unit, GreaterName(b))
	if a and g then return math.max(a, g) end
	return a or g
end

------------------------------------------------------------------------
-- Spec: Heilig, Schutz oder Vergeltung – von Hand oder aus den Talenten.
-- Zorn-Warnung und Zorn-Button gibt es nur in Schutz; der eigene Segen
-- ohne Zuweisung richtet sich nach der Spec.
------------------------------------------------------------------------

local detectedSpec -- zuletzt erkannte Spec (nil = unbekannt)

local function TabPoints(tab)
	-- Punkte über die einzelnen Talente zählen: das klappt in allen Client-
	-- Versionen gleich, die Rückgabe von GetTalentTabInfo dagegen nicht.
	local total = 0
	local ok = pcall(function()
		for i = 1, (GetNumTalents(tab) or 0) do
			local rank = select(5, GetTalentInfo(tab, i))
			if type(rank) == "number" then total = total + rank end
		end
	end)
	return ok and total or 0
end

local function DetectSpec()
	if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return nil end
	local ok, n = pcall(GetNumTalentTabs)
	if not ok or not n or n < 1 then return nil end
	local best, bestPts = nil, 0
	for tab = 1, math.min(n, 3) do
		local spec = SPEC_TABS[tab]
		-- Dateiname des Baums prüfen, falls die Reihenfolge abweicht
		pcall(function()
			for _, v in ipairs({ GetTalentTabInfo(tab) }) do
				if type(v) == "string" and SPEC_FILES[v] then spec = SPEC_FILES[v] end
			end
		end)
		local pts = TabPoints(tab)
		if pts > bestPts then best, bestPts = spec, pts end
	end
	return best
end

local function CurrentSpec()
	if db and db.spec and db.spec ~= "AUTO" then return db.spec end
	return detectedSpec
end

-- Schutz-Funktionen an? Unbekannte Spec: wie bisher alles zeigen.
local function IsTankSpec()
	local spec = CurrentSpec()
	return spec == nil or spec == "PROT"
end

local function TankOn()
	return db.tank and IsTankSpec()
end

local function SelfDefault()
	return SELF_BY_SPEC[CurrentSpec() or "PROT"] or SELF_DEFAULT
end

local function FirstKnown(list)
	for _, key in ipairs(list) do
		local b = BY_KEY[key]
		if b and BlessKnown(b) then return b end
	end
end

-- Welcher Segen gehört auf diese Einheit?
-- Eindeutiger Schlüssel pro Mitspieler: "Name-Realm"
local function PlayerKey(unit)
	local name, realm = UnitFullName(unit)
	if not name then return nil end
	if not realm or realm == "" then realm = GetNormalizedRealmName() or "" end
	return name .. "-" .. realm
end

local function ClassBlessing(class)
	local b = db.assign[class] and BY_KEY[db.assign[class]]
	if b and BlessKnown(b) then return b end
	return FirstKnown(CLASS_DEFAULT[class] or CASTER)
end

-- Ist diese Einheit ein Tank? Gruppenrolle oder Haupttank im Schlachtzug.
local function IsTank(unit)
	local ok, res = pcall(function()
		if UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) == "TANK" then return true end
		if GetPartyAssignment and GetPartyAssignment("MAINTANK", unit) then return true end
		return false
	end)
	return ok and res or false
end

local function BlessingFor(unit)
	if UnitIsUnit(unit, "player") then
		local b = db.self and BY_KEY[db.self]
		if b and BlessKnown(b) then return b end
		return FirstKnown(SelfDefault())
	end
	local _, class = UnitClass(unit)
	if not class then return nil end
	local key = PlayerKey(unit)
	local p = key and db.players[key] and BY_KEY[db.players[key]]
	-- Eigene Zuweisung pro Spieler gilt immer, auch Rettung (bewusst gewählt)
	if p and BlessKnown(p) then return p end
	local b = ClassBlessing(class)
	-- Tanks nie automatisch Rettung: die senkt ihren Threat
	if b and b.key == "SALV" and IsTank(unit) then
		return FirstKnown({ "KINGS", "MIGHT", "WISDOM", "LIGHT" })
	end
	return b
end

local function GroupUnits()
	local units = { "player" }
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local u = "raid" .. i
			if UnitExists(u) and not UnitIsUnit(u, "player") then units[#units + 1] = u end
		end
	elseif IsInGroup() then
		for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
	end
	return units
end

local function Buffable(unit)
	return UnitExists(unit) and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit)
		and UnitIsVisible(unit) and UnitCanAssist("player", unit)
end

-- Reichweite: im modernen Client können die Rückgabewerte "geheim" sein,
-- dann wirft schon ein Vergleich einen Fehler. Im Zweifel: in Reichweite.
local function InRange(spell, unit)
	if UnitIsUnit(unit, "player") then return true end
	local ok, res = pcall(function()
		if C_Spell and C_Spell.IsSpellInRange then
			return C_Spell.IsSpellInRange(spell, unit) ~= false
		elseif IsSpellInRange then
			return IsSpellInRange(spell, unit) ~= 0
		end
		return true
	end)
	if ok then return res end
	return true
end

-- Liefert: unit, spellName, Anzahl fehlender Segen (ganze Gruppe)
local function FindNext()
	local bestUnit, bestSpell, bestRem
	local missing = 0
	for _, unit in ipairs(GroupUnits()) do
		if Buffable(unit) then
			local b = BlessingFor(unit)
			if b then
				local rem = BlessingRemaining(unit, b) or 0
				if rem < db.refresh then
					missing = missing + 1
					local spell = BlessName(b)
					if InRange(spell, unit) and (not bestRem or rem < bestRem) then
						bestUnit, bestSpell, bestRem = unit, spell, rem
					end
				end
			end
		end
	end
	return bestUnit, bestSpell, missing
end

------------------------------------------------------------------------
-- Oberfläche (HUD) mit den sicheren Buttons
------------------------------------------------------------------------

local hud = CreateFrame("Frame", "PadPowerHUD", UIParent)
hud:SetSize(5 * 48 + 8, 64)
hud:SetPoint("CENTER", UIParent, "CENTER", 0, -220)
hud:SetMovable(true)
local ApplyLayout, ApplyVisibility -- weiter unten definiert
hud:SetClampedToScreen(true)

------------------------------------------------------------------------
-- Verschieben, auch per Touchscreen: Im Verschiebe-Modus liegt eine große
-- Fläche über dem ganzen HUD. Finger drauf und ziehen verschiebt sofort
-- (ohne Zieh-Schwelle), kurz antippen ohne Ziehen beendet den Modus.
-- Nur außerhalb des Kampfes: Rahmen mit sicheren Buttons sind im Kampf fix.
------------------------------------------------------------------------

local POS_PRESETS = {
	BOTTOM = { "BOTTOM", "BOTTOM", 0, 170 },
	CENTER = { "CENTER", "CENTER", 0, -120 },
	TOP    = { "TOP", "TOP", 0, -110 },
	LEFT   = { "LEFT", "LEFT", 40, 0 },
	RIGHT  = { "RIGHT", "RIGHT", -40, 0 },
}

local mover = CreateFrame("Frame", nil, hud)
mover:SetPoint("TOPLEFT", -10, 10)
mover:SetPoint("BOTTOMRIGHT", 10, -10)
mover:SetFrameStrata("DIALOG")
mover:EnableMouse(true)
mover.bg = mover:CreateTexture(nil, "BACKGROUND")
mover.bg:SetAllPoints()
mover.bg:SetColorTexture(0.96, 0.55, 0.73, 0.35)
mover.text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
mover.text:SetPoint("CENTER")
mover.text:SetText("Ziehen zum Verschieben\nAntippen = fertig")
mover:Hide()

local function SavePosition()
	local p, _, rp, x, y = hud:GetPoint()
	db.pos = { p, rp, x, y }
end

local function StopMoveMode()
	if mover.moving then hud:StopMovingOrSizing() mover.moving = false SavePosition() end
	mover:Hide()
end

local function StartMoveMode()
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage("PadPower: Verschieben nur außerhalb des Kampfes", 1, 0.3, 0.3)
		return
	end
	hud:SetAlpha(1) -- auch bei Ausblende-Einstellungen sichtbar machen
	mover:Show()
end

local function SetPositionPreset(key)
	local p = POS_PRESETS[key]
	if not p or InCombatLockdown() then return end
	hud:ClearAllPoints()
	hud:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	db.pos = { p[1], p[2], p[3], p[4] }
	db.posPreset = key
end

mover:SetScript("OnMouseDown", function(self)
	if InCombatLockdown() then return end
	self.startX, self.startY = GetCursorPosition()
	self.moving = true
	hud:StartMoving()
end)
mover:SetScript("OnMouseUp", function(self)
	if not self.moving then return end
	hud:StopMovingOrSizing()
	self.moving = false
	local x, y = GetCursorPosition()
	local dist = math.abs(x - (self.startX or x)) + math.abs(y - (self.startY or y))
	if dist < 10 then
		-- Nur angetippt: fertig
		StopMoveMode()
	else
		SavePosition()
		db.posPreset = nil
	end
end)

local function ClickMode()
	if GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") then return "AnyDown" end
	return "AnyUp"
end

-- Zustände der Buttons im Minimal-Stil: Symbol + kleiner Statuspunkt.
--   need    = muss gewirkt werden: volle Farbe, roter Punkt, rotes Glühen pulsiert
--   range   = fehlt, aber außer Reichweite: gelber Punkt
--   refresh = Auffrischen-Runde / Kampf-Rotation: blauer Punkt
--   ok      = aktiv: Symbol abgedunkelt, grüner Punkt
--   idle    = nichts zu tun / aus: stark abgedunkelt, kein Punkt
local STATE_STYLE = {
	need    = { dot = { 1, 0.25, 0.2 },  alpha = 1,    desat = false, pulse = true },
	range   = { dot = { 1, 0.8, 0.1 },   alpha = 0.85, desat = false },
	refresh = { dot = { 0.3, 0.65, 1 },  alpha = 1,    desat = false },
	ok      = { dot = { 0.3, 0.9, 0.45 },alpha = 0.5,  desat = true },
	idle    = { dot = nil,               alpha = 0.3,  desat = true },
}

local function SetState(btn, state, badge)
	local st = STATE_STYLE[state]
	if not st then return end
	btn.state = state
	if st.dot then
		btn.dot:SetVertexColor(st.dot[1], st.dot[2], st.dot[3], 1)
		btn.dot:Show()
		btn.dotRing:Show()
	else
		btn.dot:Hide()
		btn.dotRing:Hide()
	end
	btn.icon:SetAlpha(st.alpha)
	btn.icon:SetDesaturated(st.desat)
	btn.badge:SetText(badge or "")
	if st.pulse then
		btn.flash:Show()
		if not btn.pulse:IsPlaying() then btn.pulse:Play() end
	else
		btn.pulse:Stop()
		btn.flash:Hide()
	end
end

local CIRCLE_MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Runde Maske (falls der Client Masken kann)
local function MakeMask(btn, tex)
	if not btn.CreateMaskTexture then return nil end
	local ok, m = pcall(function()
		local mask = btn:CreateMaskTexture()
		mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(tex)
		return mask
	end)
	return ok and m or nil
end

local function SetRound(btn, round)
	if not btn.mask then return end
	if round and not btn.masked then
		pcall(btn.icon.AddMaskTexture, btn.icon, btn.mask)
		pcall(btn.shadow.AddMaskTexture, btn.shadow, btn.shadowMask)
		pcall(btn.flash.AddMaskTexture, btn.flash, btn.flashMask)
		btn.masked = true
	elseif not round and btn.masked then
		pcall(btn.icon.RemoveMaskTexture, btn.icon, btn.mask)
		pcall(btn.shadow.RemoveMaskTexture, btn.shadow, btn.shadowMask)
		pcall(btn.flash.RemoveMaskTexture, btn.flash, btn.flashMask)
		btn.masked = false
	end
	btn.icon:SetTexCoord(round and 0 or 0.08, round and 1 or 0.92, round and 0 or 0.08, round and 1 or 0.92)
end

local function MakeButton(name, index, label)
	local btn = CreateFrame("Button", name, hud, "SecureActionButtonTemplate")
	btn:SetSize(44, 44)
	btn:SetPoint("TOPLEFT", hud, "TOPLEFT", 4 + (index - 1) * 48, 0)
	btn:RegisterForClicks(ClickMode())

	-- Weicher Schatten unter dem Symbol
	btn.shadow = btn:CreateTexture(nil, "BACKGROUND")
	btn.shadow:SetPoint("TOPLEFT", -2, 0)
	btn.shadow:SetPoint("BOTTOMRIGHT", 2, -3)
	btn.shadow:SetTexture(WHITE)
	btn.shadow:SetVertexColor(0, 0, 0, 0.45)

	-- Glühen für "muss gewirkt werden"
	btn.flash = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
	btn.flash:SetPoint("TOPLEFT", -4, 4)
	btn.flash:SetPoint("BOTTOMRIGHT", 4, -4)
	btn.flash:SetTexture(WHITE)
	btn.flash:SetVertexColor(1, 0.3, 0.15, 0.6)
	btn.flash:SetBlendMode("ADD")
	btn.flash:Hide()
	btn.pulse = btn.flash:CreateAnimationGroup()
	btn.pulse:SetLooping("BOUNCE")
	local a = btn.pulse:CreateAnimation("Alpha")
	a:SetFromAlpha(0.1)
	a:SetToAlpha(0.9)
	a:SetDuration(0.6)

	btn.icon = btn:CreateTexture(nil, "ARTWORK")
	btn.icon:SetAllPoints()
	btn.icon:SetTexture(134400) -- Fragezeichen

	btn.mask = MakeMask(btn, btn.icon)
	btn.shadowMask = MakeMask(btn, btn.shadow)
	btn.flashMask = MakeMask(btn, btn.flash)

	-- Statuspunkt unten rechts, mit dunklem Ring
	btn.dotRing = btn:CreateTexture(nil, "OVERLAY", nil, 1)
	btn.dotRing:SetSize(12, 12)
	btn.dotRing:SetPoint("BOTTOMRIGHT", 1, -1)
	btn.dotRing:SetTexture(WHITE)
	btn.dotRing:SetVertexColor(0, 0, 0, 0.85)
	btn.dot = btn:CreateTexture(nil, "OVERLAY", nil, 2)
	btn.dot:SetPoint("CENTER", btn.dotRing)
	btn.dot:SetSize(8, 8)
	btn.dot:SetTexture(WHITE)
	if btn.CreateMaskTexture then
		pcall(function()
			for _, t in ipairs({ btn.dotRing, btn.dot }) do
				local m = btn:CreateMaskTexture()
				m:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
				m:SetAllPoints(t)
				t:AddMaskTexture(m)
			end
		end)
	end

	btn.badge = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	btn.badge:SetPoint("TOPRIGHT", 2, 2)
	btn.badge:SetTextColor(1, 1, 1)
	btn.badge:SetShadowOffset(1, -1)
	btn.count = btn.badge -- Abwärtskompatibel

	btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	btn.label:SetPoint("TOP", btn, "BOTTOM", 0, -2)
	btn.label:SetWidth(60)
	btn.label:SetAlpha(0.85)
	btn.label:SetText(label)

	btn:SetHighlightTexture(WHITE, "ADD")
	local hl = btn:GetHighlightTexture()
	if hl then
		hl:SetVertexColor(1, 1, 1, 0.12)
		if btn.mask then pcall(hl.AddMaskTexture, hl, MakeMask(btn, hl)) end
	end
	SetState(btn, "idle")
	return btn
end

local blessBtn = MakeButton("PadPowerBlessButton", 1, "Segen")
local furyBtn  = MakeButton("PadPowerFuryButton", 2, "Zorn")
local auraBtn  = MakeButton("PadPowerAuraButton", 3, "Aura")
local sealBtn  = MakeButton("PadPowerSealButton", 4, "Siegel")
local allBtn   = MakeButton("PadPowerAllButton", 5, "Alles")
local oathBtn  = MakeButton("PadPowerOathButton", 6, "Eid")
local vigilBtn = MakeButton("PadPowerVigilButton", 7, "Wacht")

-- Unsichtbarer, normaler Button für das Wechseln der Zuweisung
local assignBtn = CreateFrame("Button", "PadPowerAssignButton", UIParent)
assignBtn:RegisterForClicks(ClickMode())

-- Vor jedem Druck: Ziel und Zauber neu berechnen (nur außerhalb des Kampfes erlaubt)
blessBtn:SetScript("PreClick", function(self)
	if InCombatLockdown() then return end
	local unit, spell = FindNext()
	if unit then
		self:SetAttribute("type", "spell")
		self:SetAttribute("spell", spell)
		self:SetAttribute("unit", unit)
	else
		self:SetAttribute("type", nil)
		UIErrorsFrame:AddMessage("PadPower: Alle gesegnet (oder außer Reichweite)", 0.96, 0.55, 0.73)
	end
end)

------------------------------------------------------------------------
-- Segnen im Kampf
-- Im Kampf darf ein Addon die Attribute eines sicheren Buttons nicht mehr
-- ändern. Deshalb wird beim Pull eine Liste (Einheit + Segen) auf dem Button
-- hinterlegt. Ein sicherer Schnipsel – der läuft auch im Kampf – schaltet bei
-- jedem Druck zur nächsten lebenden Einheit weiter. Wem beim Pull der Segen
-- fehlte, steht vorne. Buff-Daten anderer kann der Schnipsel nicht lesen,
-- also wird reihum gesegnet. Änderungen der Zuweisung gelten ab dem nächsten
-- Kampf.
------------------------------------------------------------------------

local function BuildCombatList()
	if InCombatLockdown() then return end
	local list = {}
	for _, unit in ipairs(GroupUnits()) do
		if UnitExists(unit) and UnitIsPlayer(unit) then
			local b = BlessingFor(unit)
			if b then
				local ok, rem = pcall(BlessingRemaining, unit, b)
				local missing = ok and (rem or 0) < db.refresh
				list[#list + 1] = { unit = unit, spell = BlessName(b), missing = missing, order = #list }
			end
		end
	end
	-- Fehlende zuerst, sonst Gruppenreihenfolge (du zuerst)
	table.sort(list, function(a, b)
		if a.missing ~= b.missing then return a.missing end
		return a.order < b.order
	end)
	for i, e in ipairs(list) do
		blessBtn:SetAttribute("pp-unit" .. i, e.unit)
		blessBtn:SetAttribute("pp-spell" .. i, e.spell)
	end
	blessBtn:SetAttribute("pp-n", #list)
	blessBtn:SetAttribute("pp-idx", 0)
end

local COMBAT_SNIPPET = [[
	if not PlayerInCombat() then return end
	local n = self:GetAttribute("pp-n") or 0
	if n == 0 then return false end
	local idx = self:GetAttribute("pp-idx") or 0
	for i = 1, n do
		idx = idx % n + 1
		local u = self:GetAttribute("pp-unit" .. idx)
		if u and UnitExists(u) and not (UnitIsDead and UnitIsDead(u)) then
			self:SetAttribute("pp-idx", idx)
			self:SetAttribute("type", "spell")
			self:SetAttribute("unit", u)
			self:SetAttribute("spell", self:GetAttribute("pp-spell" .. idx))
			return
		end
	end
	return false
]]

local secureHandler = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
SecureHandlerWrapScript(blessBtn, "OnClick", secureHandler, COMBAT_SNIPPET)

-- Anzeige: wen die Taste im Kampf zuletzt gesegnet hat
local lastCombatBless
blessBtn:HookScript("PostClick", function(self)
	if not InCombatLockdown() then return end
	local u = self:GetAttribute("unit")
	lastCombatBless = u and UnitName(u) or nil
end)

------------------------------------------------------------------------
-- Heilig (WoW Forever): Oath of Light und Light's Vigil
-- Eid: genau ein Verbündeter (meist der Tank) bekommt mehr Heilung von dir.
-- Der Button zeigt, wer den Eid hat und wie lange noch, und wirkt ihn auf
-- den Tank, deinen Fokus oder dein Ziel. Wacht: wird gelegt, dein nächster
-- Heiliger Schock auf das Ziel heilt dessen ganze Gruppe. Der Button zeigt
-- Abklingzeit und ob die Wacht gelegt ist und auf den Schock wartet.
------------------------------------------------------------------------

local function HolyOn()
	local spec = CurrentSpec()
	return spec == nil or spec == "HOLY"
end
local function OathKnown() return IsKnown(OATH_ID, OathName()) end
local function VigilKnown() return IsKnown(VIGIL_ID, VigilName()) end

-- Eigener Buff auf einer Einheit: Restzeit (math.huge = dauerhaft) und Kennung
local function OwnAura(unit, spellName)
	for i = 1, 40 do
		local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
		if not aura then return nil end
		local ok, rem, id = pcall(function()
			if aura.name ~= spellName then return nil end
			if aura.sourceUnit and not UnitIsUnit(aura.sourceUnit, "player") then return nil end
			local exp = aura.expirationTime
			if not exp or exp == 0 then return math.huge, aura.auraInstanceID end
			return exp - GetTime(), aura.auraInstanceID
		end)
		if ok and rem then return rem, id end
	end
end

local oath = {}   -- name, unit, expires, auraId
local vigil = {}  -- placedAt, target

local function ClearOath() oath.name, oath.unit, oath.expires, oath.auraId = nil, nil, nil, nil end

-- Außerhalb des Kampfes: echten Stand lesen
local function ScanOath()
	local name = OathName()
	for _, u in ipairs(GroupUnits()) do
		local ok, rem, id = pcall(OwnAura, u, name)
		if ok and rem then
			oath.name, oath.unit, oath.auraId = UnitName(u), u, id
			oath.expires = rem == math.huge and math.huge or GetTime() + rem
			if rem ~= math.huge and rem > (db.blessDur[name] or 0) then
				db.blessDur[name] = math.floor(rem + 0.5)
			end
			return
		end
	end
	-- Allein: auch auf dir selbst nachsehen
	local ok, rem, id = pcall(OwnAura, "player", name)
	if ok and rem then
		oath.name, oath.unit, oath.auraId = UnitName("player"), "player", id
		oath.expires = rem == math.huge and math.huge or GetTime() + rem
		return
	end
	ClearOath()
end

-- Im Kampf: Ist der Eid-Buff vom Pull noch da? Sonst Restzeit schätzen.
local function OathCombatCheck()
	if oath.unit and oath.auraId and C_UnitAuras.GetAuraDataByAuraInstanceID then
		local ok, there = pcall(function()
			return C_UnitAuras.GetAuraDataByAuraInstanceID(oath.unit, oath.auraId) ~= nil
		end)
		if ok and there == false then ClearOath() return end
	end
	if oath.expires and oath.expires ~= math.huge and oath.expires < GetTime() then ClearOath() end
end

-- Wer soll den Eid bekommen? Fester Name > Modus (Tank, Fokus, Ziel).
-- Liefert ein Einheiten-Token oder nil (= aktuelles Ziel).
local function OathTargetUnit()
	if db.oathTarget then
		for _, u in ipairs(GroupUnits()) do
			if UnitName(u) == db.oathTarget then return u end
		end
	end
	if db.oathMode == "FOCUS" then return "focus" end
	if db.oathMode == "TARGET" then return nil end
	for _, u in ipairs(GroupUnits()) do
		if not UnitIsUnit(u, "player") and IsTank(u) then return u end
	end
	return nil
end

local function VigilCooldown()
	if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
	local ok, rem = pcall(function()
		local cd = C_Spell.GetSpellCooldown(VIGIL_ID) or C_Spell.GetSpellCooldown(VigilName())
		if not cd or not cd.duration or cd.duration <= 1.5 then return 0 end
		return math.max(0, cd.startTime + cd.duration - GetTime())
	end)
	return ok and rem or nil
end

-- Eigene Zauber mitverfolgen (auch im Kampf)
local holySent
local function OnHolySent(targetName, spellID)
	local spell = SpellName(spellID)
	if spell and (spell == OathName() or spell == VigilName() or spell == ShockName()) then
		holySent = { name = targetName, spell = spell, t = GetTime() }
	end
end

local function OnHolyDone(spellID)
	local p = holySent
	local spell = SpellName(spellID)
	if not spell then return end
	if spell == ShockName() then vigil.placedAt = nil end
	if not p or p.spell ~= spell or GetTime() - p.t > 3 then return end
	holySent = nil
	if spell == OathName() then
		local unit
		for _, u in ipairs(GroupUnits()) do
			if UnitName(u) == p.name then unit = u break end
		end
		oath.name, oath.unit, oath.auraId = p.name, unit, nil
		oath.expires = GetTime() + (db.blessDur[spell] or 300)
	elseif spell == VigilName() then
		vigil.placedAt, vigil.target = GetTime(), p.name
	end
end

local function HolyNext()
	if not (HolyOn() and OathKnown() and IsInGroup()) then return end
	pcall(ScanOath)
	if oath.name then return end
	local u = OathTargetUnit()
	if u and UnitExists(u) then return OathName(), u, "Eid" end
end

-- Alles-Taste: Was ist als Nächstes dran? Liefert spell, unit, Beschriftung.
-- Reihenfolge: Zorn → Aura → Segen (du zuerst, dann Gruppe) → Siegel.
-- Unbekannte Buff-Daten (nil) zählen als "vorhanden", damit nichts doppelt gewirkt wird.
local function PlayerHasSafe(spellName)
	local ok, rem = pcall(BuffRemaining, "player", spellName)
	if not ok then return true end
	return rem ~= nil
end

local function NextAction()
	local fury = FuryName()
	if TankOn() and IsKnown(FURY_ID, fury) and not PlayerHasSafe(fury) then
		return fury, "player", "Zorn"
	end
	local aura = AuraName()
	if IsKnown(nil, aura) and not PlayerHasSafe(aura) then
		return aura, nil, "Aura"
	end
	local oSpell, oUnit, oLabel = HolyNext()
	if oSpell then return oSpell, oUnit, oLabel end
	local unit, spell = FindNext()
	if unit then
		return spell, unit, UnitName(unit) or "Segen"
	end
	local seal = SealName()
	if db.allSeal and IsKnown(nil, seal) and not PlayerHasSafe(seal) then
		return seal, nil, "Siegel"
	end
end

local function SetSpell(btn, spell, unit)
	if spell then
		btn:SetAttribute("type", "spell")
		btn:SetAttribute("spell", spell)
		btn:SetAttribute("unit", unit)
	else
		btn:SetAttribute("type", nil)
		btn:SetAttribute("spell", nil)
		btn:SetAttribute("unit", nil)
	end
end

-- Auffrischen: Ist alles erledigt und du drückst innerhalb von 3 Sekunden
-- nochmal, geht die Taste alles der Reihe nach erneut durch – auch Buffs,
-- die noch laufen (kürzeste Restzeit zuerst). Jedes Ziel einmal pro Runde.
local DOUBLE_PRESS, REFRESH_IDLE = 3, 20
local refresh = { active = false, done = {}, last = 0, doneMsgAt = 0, pending = nil }

local function Msg(text)
	UIErrorsFrame:AddMessage("PadPower: " .. text, 0.96, 0.55, 0.73)
end

local function NextRefresh()
	local fury = FuryName()
	if TankOn() and not refresh.done.fury and IsKnown(FURY_ID, fury) then
		return fury, "player", "Zorn", "fury"
	end
	local bestUnit, bestSpell, bestRem, bestKey
	for _, unit in ipairs(GroupUnits()) do
		if Buffable(unit) then
			local b = BlessingFor(unit)
			local guid = UnitGUID(unit)
			local key = b and guid and (guid .. ":" .. b.key)
			if key and not refresh.done[key] then
				local spell = BlessName(b)
				local ok, rem = pcall(BlessingRemaining, unit, b)
				rem = (ok and rem) or 0
				if InRange(spell, unit) and (not bestRem or rem < bestRem) then
					bestUnit, bestSpell, bestRem, bestKey = unit, spell, rem, key
				end
			end
		end
	end
	if bestUnit then
		return bestSpell, bestUnit, UnitName(bestUnit) or "Segen", bestKey
	end
end

local function StopRefresh(text)
	refresh.active, refresh.done, refresh.pending = false, {}, nil
	if text then Msg(text) end
end

allBtn:SetScript("PreClick", function(self)
	if InCombatLockdown() then return end -- im Kampf gilt die Belegung vom Kampfbeginn
	local now = GetTime()
	if refresh.active and now - refresh.last > REFRESH_IDLE then StopRefresh() end

	-- Fehlt etwas, hat das immer Vorrang
	local spell, unit = NextAction()
	if spell then
		refresh.pending = nil
		SetSpell(self, spell, unit)
		return
	end

	-- Doppeldruck nach "Alles erledigt" startet das Auffrischen
	if not refresh.active and now - refresh.doneMsgAt <= DOUBLE_PRESS then
		refresh.active, refresh.done = true, {}
		Msg("Auffrischen gestartet")
	end

	if refresh.active then
		refresh.last = now
		local rSpell, rUnit, rLabel, rKey = NextRefresh()
		if rSpell then
			-- Erst bei erfolgreichem Zauber abhaken (sonst z. B. bei GCD erneut)
			refresh.pending = { key = rKey, spell = rSpell }
			SetSpell(self, rSpell, rUnit)
			return
		end
		SetSpell(self, nil)
		StopRefresh("Auffrischen fertig")
		return
	end

	SetSpell(self, nil)
	refresh.doneMsgAt = now
	Msg("Alles erledigt – nochmal drücken zum Auffrischen")
end)

-- Erfolgreichen Zauber im Auffrischen-Modus abhaken
local function OnSpellSucceeded(spellID)
	local p = refresh.pending
	if not (refresh.active and p and spellID) then return end
	local ok, same = pcall(function() return SpellName(spellID, nil) == p.spell end)
	if ok and same then
		refresh.done[p.key] = true
		refresh.pending = nil
	end
end

local function ApplyHolyAttributes()
	if InCombatLockdown() then return end
	SetSpell(oathBtn, OathName(), OathTargetUnit())
	local vUnit
	if db.vigilMode == "OATH" then vUnit = oath.unit or OathTargetUnit() end
	SetSpell(vigilBtn, VigilName(), vUnit)
end
oathBtn:SetScript("PreClick", function() pcall(ScanOath) ApplyHolyAttributes() end)
vigilBtn:SetScript("PreClick", function() pcall(ScanOath) ApplyHolyAttributes() end)

local pendingStatic = false
local function ApplyStaticAttributes()
	if InCombatLockdown() then pendingStatic = true return end
	pendingStatic = false
	furyBtn:SetAttribute("type", "spell")
	furyBtn:SetAttribute("spell", FuryName())
	auraBtn:SetAttribute("type", "spell")
	auraBtn:SetAttribute("spell", AuraName())
	sealBtn:SetAttribute("type", "spell")
	sealBtn:SetAttribute("spell", SealName())
end

local pendingBinds = false
local function ApplyBindings()
	if InCombatLockdown() then pendingBinds = true return end
	pendingBinds = false
	ClearOverrideBindings(hud)
	for action, key in pairs(db.binds) do
		local button = ACTIONS[action]
		if button and key and key ~= "" then
			SetOverrideBindingClick(hud, false, key, button, "LeftButton")
		end
	end
end

local function KeyText(buttonName)
	for action, b in pairs(ACTIONS) do
		if b == buttonName and db.binds[action] then return db.binds[action] end
	end
	local key = GetBindingKey("CLICK " .. buttonName .. ":LeftButton")
	return key
end

local function AddTooltip(btn, title, extra)
	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(title)
		if extra then GameTooltip:AddLine(extra(), 1, 1, 1, true) end
		local key = KeyText(self:GetName())
		GameTooltip:AddLine("Taste: " .. (key and GetBindingText(key) or "keine"), 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

AddTooltip(blessBtn, "Nächsten fehlenden Segen verteilen", function()
	if InCombatLockdown() then
		return string.format("Im Kampf: segnet reihum (%d Spieler, wem beim Pull etwas fehlte zuerst)",
			blessBtn:GetAttribute("pp-n") or 0)
	end
	local unit, spell, missing = FindNext()
	if unit then return string.format("%s → %s (%d fehlen)", spell, UnitName(unit) or unit, missing) end
	return "Alle gesegnet"
end)
AddTooltip(furyBtn, "Zorn der Gerechtigkeit", function() return FuryName() end)
AddTooltip(auraBtn, "Aura", function() return AuraName() end)
AddTooltip(oathBtn, "Oath of Light", function()
	local target = db.oathTarget or ({ TANK = "Tank", FOCUS = "Fokus", TARGET = "Ziel" })[db.oathMode]
	local cur = oath.name and ("Eid auf " .. oath.name) or "Niemand hat deinen Eid"
	return cur .. "\nZiel der Taste: " .. (target or "?")
end)
AddTooltip(vigilBtn, "Light's Vigil", function()
	if vigil.placedAt then return "Gelegt" .. (vigil.target and (" auf " .. vigil.target) or "") .. " – jetzt Heiliger Schock" end
	return "Ziel: " .. (db.vigilMode == "OATH" and "wer den Eid hat" or "dein Ziel")
end)
AddTooltip(sealBtn, "Siegel", function() return SealName() end)
AddTooltip(allBtn, "Alles durchgehen", function()
	if InCombatLockdown() then return "Im Kampf: " .. (db.allSeal and SealName() or "nichts") end
	local spell, unit, label = NextAction()
	if not spell then return "Alles erledigt" end
	return "Als Nächstes: " .. spell .. (unit and unit ~= "player" and (" → " .. label) or "")
end)

-- Prüft, ob du selbst einen Buff hast. true/false, oder nil wenn der Client
-- die Daten gerade verbirgt (dann bleibt die Anzeige, wie sie war).
local function PlayerHas(spellName)
	local ok, rem = pcall(BuffRemaining, "player", spellName)
	if not ok then return nil end
	return rem ~= nil
end

local function BuffState(on, neededState)
	if on == nil then return nil end -- Client verbirgt die Daten: Anzeige bleibt
	return on and "ok" or neededState
end

-- Optik aktualisieren (nur Texturen/Text: auch im Kampf erlaubt)
local function UpdateHUDInner()
	if not db then return end
	local combat = InCombatLockdown()

	local fury = FuryName()
	local aura = AuraName()
	local seal = SealName()
	furyBtn.icon:SetTexture(SpellIcon(fury) or 134400)
	auraBtn.icon:SetTexture(SpellIcon(aura) or 134400)
	sealBtn.icon:SetTexture(SpellIcon(seal) or 134400)

	if not TankOn() then
		SetState(furyBtn, "idle")
	else
		local st = BuffState(PlayerHas(fury), "need")
		if st then SetState(furyBtn, st) end
	end
	local ast = BuffState(PlayerHas(aura), "need")
	if ast then SetState(auraBtn, ast) end
	-- Siegel: nur im Kampf dringend
	local sst = BuffState(PlayerHas(seal), combat and "need" or "idle")
	if sst then SetState(sealBtn, sst) end

	-- Heilig: Eid und Wacht (nur Texturen/Text, auch im Kampf erlaubt)
	if HolyOn() then
		oathBtn.icon:SetTexture(SpellIcon(OathName()) or 134400)
		if combat then OathCombatCheck() else pcall(ScanOath) end
		if not OathKnown() then
			SetState(oathBtn, "idle")
			oathBtn.label:SetText("Eid")
		elseif oath.name then
			local rem = oath.expires and (oath.expires - GetTime())
			local badge
			if rem and rem ~= math.huge then
				badge = rem >= 60 and (math.floor(rem / 60) .. "m") or (math.floor(rem) .. "s")
			end
			SetState(oathBtn, (rem and rem < db.refresh) and "need" or "ok", badge)
			oathBtn.label:SetText(oath.name)
		else
			SetState(oathBtn, IsInGroup() and "need" or "idle")
			oathBtn.label:SetText("Eid")
		end

		vigilBtn.icon:SetTexture(SpellIcon(VigilName()) or 134400)
		if vigil.placedAt and GetTime() - vigil.placedAt > 60 then vigil.placedAt = nil end
		local cd = VigilCooldown()
		if not VigilKnown() then
			SetState(vigilBtn, "idle")
			vigilBtn.label:SetText("Wacht")
		elseif vigil.placedAt then
			SetState(vigilBtn, "ok")
			vigilBtn.label:SetText("→ Schock")
		elseif cd and cd > 0 then
			SetState(vigilBtn, "idle", cd >= 60 and (math.floor(cd / 60) .. "m") or tostring(math.floor(cd)))
			vigilBtn.label:SetText("Wacht")
		else
			SetState(vigilBtn, "refresh")
			vigilBtn.label:SetText("bereit")
		end
	end

	-- Im Kampf keine Gruppenprüfung (der Client verbirgt Aura-/Reichweiten-
	-- daten anderer Spieler): die Segen-Taste geht ihre Liste reihum durch.
	if combat then
		local n = blessBtn:GetAttribute("pp-n") or 0
		blessBtn.icon:SetTexture(SpellIcon(blessBtn:GetAttribute("spell")
			or blessBtn:GetAttribute("pp-spell1")) or 134400)
		SetState(blessBtn, n > 0 and "refresh" or "idle", n > 0 and tostring(n) or nil)
		blessBtn.label:SetText(lastCombatBless or "reihum")
		allBtn.icon:SetTexture(SpellIcon(seal) or 134400)
		if db.allSeal and sst then SetState(allBtn, sst) else SetState(allBtn, "idle") end
		allBtn.label:SetText("Kampf")
		return
	end

	local nextSpell, _, nextLabel = NextAction()
	if nextSpell then
		allBtn.icon:SetTexture(SpellIcon(nextSpell) or 134400)
		SetState(allBtn, "need")
		allBtn.label:SetText(nextLabel)
	elseif refresh.active then
		local rSpell = NextRefresh()
		allBtn.icon:SetTexture((rSpell and SpellIcon(rSpell)) or SpellIcon(fury) or 134400)
		SetState(allBtn, rSpell and "refresh" or "ok")
		allBtn.label:SetText("Auffr.")
	else
		allBtn.icon:SetTexture(SpellIcon(fury) or 134400)
		SetState(allBtn, "ok")
		allBtn.label:SetText("fertig")
	end

	local unit, spell, missing = FindNext()
	if unit then
		blessBtn.icon:SetTexture(SpellIcon(spell) or 134400)
		SetState(blessBtn, "need", tostring(missing))
		blessBtn.label:SetText(UnitName(unit) or "Segen")
	else
		local b = FirstKnown(SelfDefault())
		blessBtn.icon:SetTexture((b and SpellIcon(BlessName(b))) or 134400)
		if missing > 0 then
			SetState(blessBtn, "range", tostring(missing))
			blessBtn.label:SetText("zu weit")
		else
			SetState(blessBtn, "ok")
			blessBtn.label:SetText("Segen")
		end
	end
end

-- Fehler abfangen statt das ganze Addon lahmzulegen; /padp debug zeigt sie
local errorCount, lastError = 0, nil
local function UpdateHUD()
	local ok, err = pcall(UpdateHUDInner)
	if ok and ApplyVisibility then ok, err = pcall(ApplyVisibility) end
	if not ok then
		errorCount = errorCount + 1
		lastError = err
		if db then db.lastError = { err = tostring(err), combat = InCombatLockdown() and true or false } end
		if errorCount == 1 then
			Print("Fehler abgefangen – Details mit /padp debug")
		end
	end
end

-- Viele Ereignisse (UNIT_AURA im Kampf!) nur sammeln, max. 2x pro Sekunde zeichnen
local dirty = true
local function MarkDirty() dirty = true end
local function Tick()
	if dirty then
		dirty = false
		UpdateHUD()
	end
end

------------------------------------------------------------------------
-- Zuweisung per Gamepad wechseln: Ziel anvisieren, Taste drücken
------------------------------------------------------------------------

local CLASS_DE = {
	WARRIOR = "Krieger", ROGUE = "Schurke", HUNTER = "Jäger", MAGE = "Magier",
	WARLOCK = "Hexenmeister", PRIEST = "Priester", DRUID = "Druide",
	SHAMAN = "Schamane", PALADIN = "Paladin",
}

local function CycleAssignment()
	local unit = "target"
	if not (UnitExists(unit) and UnitIsPlayer(unit) and UnitCanAssist("player", unit)) then unit = "player" end
	local isSelf = UnitIsUnit(unit, "player")

	local known = {}
	for _, b in ipairs(BLESSINGS) do
		if BlessKnown(b) and not (isSelf and b.key == "SALV") then known[#known + 1] = b.key end
	end
	if #known == 0 then Print("Du kennst noch keine Segen.") return end

	local _, class = UnitClass(unit)
	local current = isSelf and db.self or db.assign[class]
	local idx = 0
	for i, k in ipairs(known) do if k == current then idx = i end end
	local nextKey = known[idx % #known + 1]

	if isSelf then db.self = nextKey else db.assign[class] = nextKey end
	local who = isSelf and "Du selbst" or (CLASS_DE[class] or class)
	local text = who .. " → " .. BlessName(BY_KEY[nextKey])
	UIErrorsFrame:AddMessage("PadPower: " .. text, 0.96, 0.55, 0.73)
	Print(text)
	UpdateHUD()
end

assignBtn:SetScript("OnClick", CycleAssignment)

------------------------------------------------------------------------
-- D-Pad-Menü: Einstellungen komplett per Controller
-- Steuerkreuz bewegt, A wählt, B schließt, LB/RB wechselt die Seite.
-- Solange das Menü offen ist, gehören diese Tasten nur dem Menü
-- (Override-Bindings). Nur außerhalb des Kampfes.
------------------------------------------------------------------------

local CLASS_ORDER = { "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "SHAMAN", "PALADIN" }
local AURA_IDS = { 465, 7294, 19746, 20218, 19876, 19888, 19891 }
local SEAL_IDS = { 21084, 20375, 21082, 20165, 20166, 20164 }

-- Bekannte Zauber aus dem Zauberbuch, deren Name zum Muster passt
-- (damit auch neue/umbenannte Forever-Auren und -Siegel auftauchen)
local function KnownSpells(ids, patterns)
	local out, seen = {}, {}
	local function add(name)
		if name and not seen[name] then seen[name] = true out[#out + 1] = name end
	end
	for _, id in ipairs(ids) do
		local name = SpellName(id, nil)
		if name and IsKnown(id, name) then add(name) end
	end
	pcall(function()
		if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines) then return end
		local bank = Enum.SpellBookSpellBank.Player
		for l = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local line = C_SpellBook.GetSpellBookSkillLineInfo(l)
			if line then
				for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
					local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
					if info and info.name and not info.isPassive
						and info.itemType == Enum.SpellBookItemType.Spell then
						local lower = info.name:lower()
						for _, p in ipairs(patterns) do
							if lower:find(p, 1, true) then add(info.name) break end
						end
					end
				end
			end
		end
	end)
	return out
end

-- Seiten bauen: jede Zeile hat Optionen; eine Option ist entweder ein
-- Zauber (Symbol) oder ein Text (An/Aus)
local function BlessingRow(label, isSelf, class)
	local options = {}
	for _, b in ipairs(BLESSINGS) do
		if BlessKnown(b) and not (isSelf and b.key == "SALV") then
			options[#options + 1] = {
				spell = BlessName(b),
				apply = function()
					if isSelf then db.self = b.key else db.assign[class] = b.key end
				end,
				selected = function()
					local cur
					if isSelf then
						cur = (db.self and BY_KEY[db.self] and BlessKnown(BY_KEY[db.self])) and BY_KEY[db.self] or FirstKnown(SelfDefault())
					else
						local a = db.assign[class] and BY_KEY[db.assign[class]]
						cur = (a and BlessKnown(a)) and a or FirstKnown(CLASS_DEFAULT[class] or CASTER)
					end
					return cur == b
				end,
			}
		end
	end
	return { label = label, options = options }
end

local function SpellChoiceRow(label, spells, getter, setter)
	local options = {}
	for _, name in ipairs(spells) do
		options[#options + 1] = {
			spell = name,
			apply = function() setter(name) end,
			selected = function() return getter() == name end,
		}
	end
	return { label = label, options = options }
end

local function ToggleRow(label, field)
	return { label = label, options = {
		{ text = "An",  apply = function() db[field] = true end,  selected = function() return db[field] and true or false end },
		{ text = "Aus", apply = function() db[field] = false end, selected = function() return not db[field] end },
	} }
end

-- Auswahlzeile für einen Einstellungswert: choices = { {Text, Wert}, ... }
local function ValueRow(label, field, choices)
	local options = {}
	for _, ch in ipairs(choices) do
		local text, value = ch[1], ch[2]
		options[#options + 1] = {
			text = text,
			apply = function() db[field] = value end,
			selected = function() return db[field] == value end,
		}
	end
	return { label = label, options = options }
end

-- Feste Bildschirmpositionen fürs HUD
local function PositionRow()
	local options = {}
	for _, p in ipairs({ { "unten", "BOTTOM" }, { "Mitte", "CENTER" }, { "oben", "TOP" },
		{ "links", "LEFT" }, { "rechts", "RIGHT" } }) do
		options[#options + 1] = {
			text = p[1],
			apply = function() SetPositionPreset(p[2]) end,
			selected = function() return db.posPreset == p[2] end,
		}
	end
	return { label = "Position", options = options }
end

-- Zeile für einen Mitspieler: erste Option "Klasse" = keine eigene Zuweisung
local function PlayerRow(unit)
	local key = PlayerKey(unit)
	local _, class = UnitClass(unit)
	if not key or not class then return nil end
	local name = UnitName(unit) or key
	local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	local label = color and color:WrapTextInColorCode(name) or name
	local options = {
		{
			text = "Kl.",
			info = "wie Klasse (" .. BlessName(ClassBlessing(class) or BLESSINGS[1]) .. ")",
			apply = function() db.players[key] = nil end,
			selected = function() return db.players[key] == nil end,
		},
	}
	for _, b in ipairs(BLESSINGS) do
		if BlessKnown(b) then
			options[#options + 1] = {
				spell = BlessName(b),
				apply = function() db.players[key] = b.key end,
				selected = function() return db.players[key] == b.key end,
			}
		end
	end
	return { label = label, plain = name, options = options }
end

local PAGES = {
	{
		title = "Segen",
		build = function()
			local rows = {}
			for _, class in ipairs(CLASS_ORDER) do
				rows[#rows + 1] = BlessingRow(CLASS_DE[class], false, class)
			end
			rows[#rows + 1] = BlessingRow("Du selbst", true)
			return rows
		end,
	},
	{
		title = "Gruppe",
		build = function()
			local rows = {}
			for _, unit in ipairs(GroupUnits()) do
				if not UnitIsUnit(unit, "player") and UnitIsPlayer(unit) then
					local row = PlayerRow(unit)
					if row then rows[#rows + 1] = row end
				end
			end
			if #rows == 0 then rows[1] = { label = "Gruppe", empty = "allein", options = {} } end
			return rows
		end,
	},
	{
		title = "Tank",
		build = function()
			return {
				SpellChoiceRow("Aura", KnownSpells(AURA_IDS, { "aura" }), AuraName, function(n) db.aura = n end),
				SpellChoiceRow("Siegel", KnownSpells(SEAL_IDS, { "siegel", "seal" }), SealName, function(n) db.seal = n end),
				ValueRow("Spec", "spec", { { "Auto", "AUTO" }, { "Heilig", "HOLY" }, { "Schutz", "PROT" }, { "Vergelt.", "RET" } }),
				ToggleRow("Zorn-Warnung", "tank"),
				ValueRow("Eid-Ziel", "oathMode", { { "Tank", "TANK" }, { "Fokus", "FOCUS" }, { "Ziel", "TARGET" } }),
				ValueRow("Wacht-Ziel", "vigilMode", { { "Eid", "OATH" }, { "Ziel", "TARGET" } }),
				ToggleRow("Siegel in Alles", "allSeal"),
				ToggleRow("Übersicht", "overview"),
			}
		end,
	},
	{
		title = "Layout",
		build = function()
			return {
				{
					label = "Verschieben",
					options = {
						{
							text = "jetzt",
							apply = function()
								C_Timer.After(0, function() PadPowerMenu:Hide() StartMoveMode() end)
							end,
							selected = function() return false end,
						},
					},
				},
				PositionRow(),
				ValueRow("Größe", "size", { { "S", 34 }, { "M", 44 }, { "L", 52 }, { "XL", 62 } }),
				ValueRow("Abstand", "gap", { { "eng", 2 }, { "mittel", 6 }, { "weit", 12 } }),
				ValueRow("Skalierung", "scale", { { "80%", 0.8 }, { "100%", 1 }, { "125%", 1.25 }, { "150%", 1.5 } }),
				ValueRow("Anordnung", "orient", { { "Zeile", "H" }, { "Spalte", "V" }, { "Raster", "G" } }),
				ValueRow("Übersicht", "ovPos", { { "unten", "BOTTOM" }, { "links", "LEFT" }, { "rechts", "RIGHT" } }),
				ValueRow("Form", "round", { { "rund", true }, { "eckig", false } }),
				ToggleRow("Beschriftung", "labels"),
				ValueRow("Deckkraft", "alpha", { { "100%", 1 }, { "80%", 0.8 }, { "60%", 0.6 }, { "40%", 0.4 } }),
				ValueRow("Sichtbar", "showMode", { { "immer", "ALWAYS" }, { "Gruppe", "GROUP" } }),
				ValueRow("Im Kampf", "combatHide", { { "zeigen", false }, { "ausbl.", true } }),
				ValueRow("Leerlauf", "idleFade", { { "normal", false }, { "dimmen", true } }),
			}
		end,
	},
}

local CELL, GAP, LABELW, PADDING = 34, 4, 96, 12

local menu = CreateFrame("Frame", "PadPowerMenu", UIParent, "BackdropTemplate")
menu:SetFrameStrata("DIALOG")
menu:SetPoint("CENTER")
menu:SetBackdrop({
	bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1,
})
menu:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
menu:SetBackdropBorderColor(0.96, 0.55, 0.73, 0.8)
menu:EnableMouse(true)
menu:Hide()
tinsert(UISpecialFrames, "PadPowerMenu") -- Escape schließt

menu.title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
menu.title:SetPoint("TOPLEFT", PADDING, -PADDING)
menu.pages = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
menu.pages:SetPoint("TOPRIGHT", -PADDING, -PADDING - 2)
menu.info = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
menu.info:SetPoint("BOTTOMLEFT", PADDING, PADDING + 18)
menu.info:SetJustifyH("LEFT")
menu.hint = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
menu.hint:SetPoint("BOTTOMLEFT", PADDING, PADDING)
menu.hint:SetText("Steuerkreuz: bewegen   A: wählen   B: schließen   LB/RB: Seite")

local state = { page = 1, row = 1, col = 1, rows = {} }
local labels, cells = {}, {}

local function GetLabel(i)
	if not labels[i] then
		local fs = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		fs:SetWidth(LABELW - 8)
		fs:SetJustifyH("RIGHT")
		labels[i] = fs
	end
	return labels[i]
end

local Render -- vorwärts deklariert

local function GetCell(i)
	if not cells[i] then
		local c = CreateFrame("Button", nil, menu)
		c:SetSize(CELL, CELL)
		c.bg = c:CreateTexture(nil, "BACKGROUND")
		c.bg:SetAllPoints()
		c.bg:SetColorTexture(1, 1, 1, 0.06)
		c.icon = c:CreateTexture(nil, "ARTWORK")
		c.icon:SetPoint("TOPLEFT", 2, -2)
		c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
		c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		c.text:SetPoint("CENTER")
		c.sel = c:CreateTexture(nil, "OVERLAY")
		c.sel:SetPoint("TOPLEFT", -1, 1)
		c.sel:SetPoint("BOTTOMRIGHT", 1, -1)
		c.sel:SetColorTexture(0.96, 0.55, 0.73, 0.35)
		c.cur = c:CreateTexture(nil, "OVERLAY", nil, 1)
		c.cur:SetPoint("TOPLEFT", -3, 3)
		c.cur:SetPoint("BOTTOMRIGHT", 3, -3)
		c.cur:SetColorTexture(1, 0.82, 0, 0.5)
		c:SetScript("OnClick", function(self)
			state.row, state.col = self.r, self.c
			local opt = state.rows[self.r] and state.rows[self.r].options[self.c]
			if opt then opt.apply() end
			Render(true)
		end)
		cells[i] = c
	end
	return cells[i]
end

local function ClampCursor()
	local rows = state.rows
	if #rows == 0 then state.row, state.col = 1, 1 return end
	state.row = math.max(1, math.min(state.row, #rows))
	local n = #rows[state.row].options
	state.col = math.max(1, math.min(state.col, math.max(n, 1)))
end

-- Cursor beim Betreten einer Zeile auf die gewählte Option setzen
local function CursorToSelected()
	local row = state.rows[state.row]
	if not row then return end
	for i, opt in ipairs(row.options) do
		if opt.selected() then state.col = i return end
	end
end

function Render(changed)
	if changed then
		ApplyStaticAttributes()
		ApplyLayout()
		MarkDirty()
	end
	local page = PAGES[state.page]
	menu.title:SetText("PadPower – " .. page.title)
	menu.pages:SetText(string.format("Seite %d/%d", state.page, #PAGES))
	ClampCursor()

	-- Textzellen werden so breit wie ihr Text (mind. eine Symbolzelle)
	local function CellWidth(opt)
		if opt.spell or not opt.text then return CELL end
		return math.max(CELL, 12 + 7 * #opt.text)
	end
	local maxW = 2 * (CELL + GAP)
	for _, row in ipairs(state.rows) do
		local w = 0
		for _, opt in ipairs(row.options) do w = w + CellWidth(opt) + GAP end
		maxW = math.max(maxW, w)
	end

	local top = -PADDING - 30
	local used = 0
	for _, l in ipairs(labels) do l:Hide() end
	for _, c in ipairs(cells) do c:Hide() end

	for r, row in ipairs(state.rows) do
		local y = top - (r - 1) * (CELL + GAP)
		local l = GetLabel(r)
		l:ClearAllPoints()
		l:SetPoint("TOPLEFT", menu, "TOPLEFT", PADDING, y - 10)
		l:SetText(row.label)
		l:SetTextColor(r == state.row and 1 or 0.8, r == state.row and 0.82 or 0.8, r == state.row and 0 or 0.8)
		l:Show()
		if #row.options == 0 then
			used = used + 1
			local c = GetCell(used)
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", menu, "TOPLEFT", PADDING + LABELW, y)
			c:SetWidth(CELL * 3)
			c.icon:Hide()
			c.text:SetText(row.empty or "nichts gelernt")
			c.sel:Hide()
			c.cur:SetShown(r == state.row)
			c.r, c.c = r, 1
			c:Show()
		end
		local x = PADDING + LABELW
		for i, opt in ipairs(row.options) do
			used = used + 1
			local c = GetCell(used)
			local w = CellWidth(opt)
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", menu, "TOPLEFT", x, y)
			c:SetWidth(w)
			x = x + w + GAP
			if opt.spell then
				c.icon:SetTexture(SpellIcon(opt.spell) or 134400)
				c.icon:Show()
				c.text:SetText("")
			else
				c.icon:Hide()
				c.text:SetText(opt.text)
			end
			c.sel:SetShown(opt.selected())
			c.cur:SetShown(r == state.row and i == state.col)
			c.r, c.c = r, i
			c:Show()
		end
	end

	local cur = state.rows[state.row]
	local opt = cur and cur.options[state.col]
	if opt then
		local name = opt.spell or opt.info or opt.text
		menu.info:SetText((cur.plain or cur.label) .. ": " .. name .. (opt.selected() and "  |cff33ff33(aktiv)|r" or ""))
	else
		menu.info:SetText(cur and (cur.empty and "Du bist in keiner Gruppe" or (cur.label .. ": nichts gelernt")) or "")
	end

	local width = PADDING * 2 + LABELW + maxW
	local height = PADDING * 2 + 30 + #state.rows * (CELL + GAP) + 44
	menu:SetSize(math.max(width, 380), height)
end

local function LoadPage(p)
	state.page = ((p - 1) % #PAGES) + 1
	state.rows = PAGES[state.page].build()
	state.row = 1
	CursorToSelected()
	Render()
end

-- Navigation über einen unsichtbaren Button; die Override-Bindings
-- schicken die Richtung als "Maustaste" mit (Up/Down/…)
local nav = CreateFrame("Button", "PadPowerMenuNav", UIParent)
nav:RegisterForClicks("AnyDown")

local NAV_KEYS = {
	PADDUP = "Up", PADDDOWN = "Down", PADDLEFT = "Left", PADDRIGHT = "Right",
	PAD1 = "Select", PAD2 = "Close", PADLSHOULDER = "PrevPage", PADRSHOULDER = "NextPage",
	UP = "Up", DOWN = "Down", LEFT = "Left", RIGHT = "Right",
	ENTER = "Select", SPACE = "Select", BACKSPACE = "Close", PAGEUP = "PrevPage", PAGEDOWN = "NextPage",
}

local function CloseMenu()
	if not InCombatLockdown() then ClearOverrideBindings(nav) end
	menu:Hide()
end

local function OpenMenu()
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage("PadPower: Menü nur außerhalb des Kampfes", 1, 0.3, 0.3)
		return
	end
	LoadPage(state.page)
	ClearOverrideBindings(nav)
	for key, action in pairs(NAV_KEYS) do
		SetOverrideBindingClick(nav, true, key, "PadPowerMenuNav", action)
	end
	menu:Show()
end

local function ToggleMenu()
	if menu:IsShown() then CloseMenu() else OpenMenu() end
end

menu:SetScript("OnHide", function()
	if not InCombatLockdown() then ClearOverrideBindings(nav) end
end)

nav:SetScript("OnClick", function(_, action)
	if not menu:IsShown() then return end
	if action == "Up" or action == "Down" then
		state.row = state.row + (action == "Up" and -1 or 1)
		if state.row < 1 then state.row = #state.rows end
		if state.row > #state.rows then state.row = 1 end
		CursorToSelected()
		Render()
	elseif action == "Left" or action == "Right" then
		local n = #(state.rows[state.row] and state.rows[state.row].options or {})
		if n > 0 then
			state.col = state.col + (action == "Left" and -1 or 1)
			if state.col < 1 then state.col = n end
			if state.col > n then state.col = 1 end
		end
		Render()
	elseif action == "Select" then
		local row = state.rows[state.row]
		local opt = row and row.options[state.col]
		if opt then
			opt.apply()
			PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
		end
		Render(true)
	elseif action == "PrevPage" then
		LoadPage(state.page - 1)
	elseif action == "NextPage" then
		LoadPage(state.page + 1)
	elseif action == "Close" then
		CloseMenu()
	end
end)

local menuBtn = CreateFrame("Button", "PadPowerMenuButton", UIParent)
menuBtn:RegisterForClicks(ClickMode())
menuBtn:SetScript("OnClick", ToggleMenu)

------------------------------------------------------------------------
-- Slash-Befehle
------------------------------------------------------------------------

local function ShowStatus()
	Print("Zuweisungen (sonst Standard):")
	for class, de in pairs(CLASS_DE) do
		local key = db.assign[class]
		print(string.format("  %s: %s", de, key and BlessName(BY_KEY[key]) or "Standard"))
	end
	print("  Du selbst: " .. (db.self and BlessName(BY_KEY[db.self]) or "Standard"))
	for player, key in pairs(db.players) do
		print("  " .. player .. ": " .. BlessName(BY_KEY[key]))
	end
	print("  Aura: " .. AuraName() .. ", Siegel: " .. SealName())
	local spec = CurrentSpec()
	print("  Spec: " .. (spec and SPEC_DE[spec] or "unbekannt") .. (db.spec == "AUTO" and " (automatisch)" or " (fest)"))
	print("  Tank-Warnung: " .. (db.tank and "an" or "aus") .. ", Erneuern ab " .. db.refresh .. " s")
end

local function FindBlessingKey(text)
	text = text and text:upper() or ""
	if BY_KEY[text] then return text end
	for _, b in ipairs(BLESSINGS) do
		if BlessName(b):upper():find(text, 1, true) then return b.key end
	end
end

local HELP = [[
/padp status – Zuweisungen anzeigen
/padp set KLASSE SEGEN – z. B. /padp set WARRIOR MIGHT (Segen: KINGS MIGHT WISDOM SANC LIGHT SALV)
/padp self SEGEN – deinen eigenen Segen festlegen
/padp aura NAME | /padp seal NAME – Zauber für Aura/Siegel (Name wie im Zauberbuch)
/padp tank on|off – Warnung bei fehlendem Zorn (und Zorn in der Alles-Taste)
/padp allseal on|off – Siegel am Ende der Alles-Taste
/padp refresh SEK – ab welcher Restzeit neu gesegnet wird
/padp bind AKTION TASTE – z. B. /padp bind segen SHIFT-PADDUP
   Aktionen: menu, alles, segen, zorn, aura, siegel, zuweisen
/padp unbind AKTION | /padp binds
/padp move – HUD verschieben (ziehen, antippen = fertig) | lock
/padp pos bottom|center|top|left|right – feste Position
/padp scale ZAHL | reset
/padp liste – Segen-Übersicht ein/aus
/padp spec auto|holy|prot|ret – Spec festlegen oder automatisch erkennen
/padp eid NAME|auto – Oath of Light fest auf einen Spieler (auto = Menü-Einstellung)
/padp debug – letzten abgefangenen Fehler anzeigen
/padp menu – Einstellungsmenü (Steuerkreuz, A, B, LB/RB)]]

SLASH_PADPOWER1 = "/padp"
SLASH_PADPOWER2 = "/padpower"
SlashCmdList.PADPOWER = function(msg)
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	if cmd == "status" then
		ShowStatus()
	elseif cmd == "set" then
		local class, bless = rest:match("^(%S+)%s+(%S+)")
		local key = FindBlessingKey(bless)
		if class and key and CLASS_DE[class:upper()] then
			db.assign[class:upper()] = key
			Print(CLASS_DE[class:upper()] .. " → " .. BlessName(BY_KEY[key]))
		else
			Print("Beispiel: /padp set WARRIOR MIGHT")
		end
	elseif cmd == "self" then
		local key = FindBlessingKey(rest)
		if key then db.self = key Print("Du selbst → " .. BlessName(BY_KEY[key])) else Print("Unbekannter Segen") end
	elseif cmd == "aura" then
		db.aura = rest ~= "" and rest or nil
		ApplyStaticAttributes()
		Print("Aura: " .. AuraName())
	elseif cmd == "seal" then
		db.seal = rest ~= "" and rest or nil
		ApplyStaticAttributes()
		Print("Siegel: " .. SealName())
	elseif cmd == "allseal" then
		db.allSeal = rest:lower() ~= "off"
		Print("Siegel in der Alles-Taste " .. (db.allSeal and "an" or "aus"))
	elseif cmd == "tank" then
		db.tank = rest:lower() ~= "off"
		Print("Tank-Warnung " .. (db.tank and "an" or "aus"))
	elseif cmd == "refresh" then
		db.refresh = tonumber(rest) or db.refresh
		Print("Erneuern ab " .. db.refresh .. " s Restzeit")
	elseif cmd == "bind" then
		local action, key = rest:match("^(%S+)%s+(%S+)")
		action = action and action:lower()
		if action and ACTIONS[action] and key then
			db.binds[action] = key:upper()
			ApplyBindings()
			Print(action .. " → " .. key:upper() .. (InCombatLockdown() and " (nach dem Kampf aktiv)" or ""))
		else
			Print("Beispiel: /padp bind segen SHIFT-PADDUP")
		end
	elseif cmd == "unbind" then
		db.binds[rest:lower()] = nil
		ApplyBindings()
		Print(rest .. " freigegeben")
	elseif cmd == "binds" then
		for action in pairs(ACTIONS) do
			print("  " .. action .. ": " .. (db.binds[action] or KeyText(ACTIONS[action]) or "keine"))
		end
	elseif cmd == "lock" or cmd == "unlock" or cmd == "move" or cmd == "verschieben" then
		if cmd == "lock" then
			StopMoveMode()
			Print("Fixiert")
		else
			StartMoveMode()
			Print("Verschieben: HUD ziehen, antippen = fertig")
		end
	elseif cmd == "pos" then
		local key = rest:upper()
		if POS_PRESETS[key] then
			SetPositionPreset(key)
		else
			Print("Beispiel: /padp pos bottom  (bottom, center, top, left, right)")
		end
	elseif cmd == "scale" then
		local s = tonumber(rest)
		if s and s >= 0.5 and s <= 3 and not InCombatLockdown() then
			db.scale = s
			ApplyLayout()
		end
	elseif cmd == "eid" then
		if rest == "" or rest:lower() == "auto" then
			db.oathTarget = nil
			Print("Eid-Ziel: " .. ({ TANK = "Tank", FOCUS = "Fokus", TARGET = "Ziel" })[db.oathMode])
		else
			db.oathTarget = rest
			Print("Eid-Ziel fest: " .. rest)
		end
		ApplyHolyAttributes()
		MarkDirty()
	elseif cmd == "spec" then
		local map = { auto = "AUTO", holy = "HOLY", heilig = "HOLY", prot = "PROT", schutz = "PROT",
			ret = "RET", vergeltung = "RET" }
		local v = map[rest:lower()]
		if v then
			db.spec = v
			ApplyLayout()
			MarkDirty()
			local spec = CurrentSpec()
			Print("Spec: " .. (spec and SPEC_DE[spec] or "unbekannt") .. (v == "AUTO" and " (automatisch)" or ""))
		else
			Print("Beispiel: /padp spec auto  (oder holy, prot, ret)")
		end
	elseif cmd == "liste" or cmd == "übersicht" then
		db.overview = not db.overview
		Print("Segen-Übersicht " .. (db.overview and "an" or "aus"))
	elseif cmd == "menu" or cmd == "menü" then
		ToggleMenu()
	elseif cmd == "debug" then
		local e = lastError or (db.lastError and db.lastError.err)
		if e then
			Print(string.format("%d Fehler in dieser Sitzung. Letzter%s:", errorCount,
				(db.lastError and db.lastError.combat) and " (im Kampf)" or ""))
			print(e)
		else
			Print("Keine Fehler aufgezeichnet.")
		end
	elseif cmd == "reset" then
		if InCombatLockdown() then Print("Nicht im Kampf") return end
		PadPowerDB = nil
		ReloadUI()
	else
		Print("Befehle:")
		print(HELP)
	end
	UpdateHUD()
end

------------------------------------------------------------------------
-- Segen-Übersicht: wer hat welchen Segen noch wie lange?
-- Gruppe: eine Zeile pro Spieler. Schlachtzug: eine Zeile pro Klasse
-- (Große Segen gelten ohnehin pro Klasse). Fehlende stehen oben.
-- Im Kampf verbirgt der Client die Buff-Daten anderer Spieler. Dann bleibt
-- der Stand vom Pull stehen und die Restzeiten zählen einfach weiter herunter.
------------------------------------------------------------------------

local OV_ROWH, OV_W, OV_MAXROWS = 16, 220, 12

local overview = CreateFrame("Frame", "PadPowerOverview", hud, "BackdropTemplate")
overview:SetWidth(OV_W)
overview:SetPoint("TOP", hud, "BOTTOM", 0, -18)
overview:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
overview:SetBackdropColor(0.04, 0.04, 0.06, 0.55)
overview:SetBackdropBorderColor(0, 0, 0, 0)
overview:Hide()

overview.header = overview:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
overview.header:SetPoint("TOPLEFT", 6, -4)
overview.header:SetPoint("TOPRIGHT", -6, -4)
overview.header:SetJustifyH("LEFT")

local ovRows = {}
local function OvRow(i)
	if not ovRows[i] then
		local r = {}
		local y = -4 - i * OV_ROWH
		r.icon = overview:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(OV_ROWH - 2, OV_ROWH - 2)
		r.icon:SetPoint("TOPLEFT", 6, y)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.name = overview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
		r.name:SetWidth(OV_W - 90)
		r.name:SetJustifyH("LEFT")
		r.status = overview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.status:SetPoint("TOPRIGHT", -6, y - 1)
		r.status:SetJustifyH("RIGHT")
		ovRows[i] = r
	end
	return ovRows[i]
end

-- Einträge: { label, class, spell, expires (GetTime-Zeitpunkt, math.huge = dauerhaft,
-- nil = fehlt), state ("dead", "offline", "range"), have, total }
local ovEntries, ovStamp = {}, nil

local function OvStatus(e, now)
	if e.state == "offline" then return "|cff888888offline|r", 0 end
	if e.state == "dead" then return "|cff888888tot|r", 0 end
	local rem = e.expires and (e.expires - now)
	local text, rank
	if e.live == true and (not rem or rem <= 0) then
		-- Spiel meldet im Kampf: hat einen Segen von dir, Restzeit unbekannt
		text, rank = "|cff33ff33da*|r", 1
	elseif e.live == false then
		text, rank = "|cffff3333fehlt*|r", 3
	elseif not rem or rem <= 0 then
		text, rank = "|cffff3333fehlt|r", 3
	elseif rem == math.huge then
		text, rank = "|cff33ff33an|r", 0
	else
		local t = rem >= 60 and string.format("%d:%02d", rem / 60, rem % 60) or string.format("%ds", rem)
		if e.live then t = t .. "*" end
		if rem < db.refresh then text, rank = "|cffffcc00" .. t .. "|r", 2
		else text, rank = "|cff33ff33" .. t .. "|r", 1 end
	end
	if e.total then text = string.format("%d/%d  %s", e.have, e.total, text) end
	if e.state == "range" and rank >= 2 then text = text .. " |cffffcc00(weit)|r" end
	return text, rank
end

local function ClassColor(class)
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return c.r, c.g, c.b end
	return 1, 1, 1
end

-- Daten neu einlesen (nur außerhalb des Kampfes zuverlässig)
-- Kennung (auraInstanceID) deines Segens auf der Einheit, oder nil
local function BlessingAuraId(unit, b)
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
	local n1, n2 = BlessName(b), GreaterName(b)
	for i = 1, 40 do
		local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
		if not aura then break end
		local ok, id = pcall(function()
			if aura.name == n1 or aura.name == n2 then return aura.auraInstanceID or false end
		end)
		if ok and id ~= nil then return id or nil end
	end
end

local function ScanOverview()
	local now = GetTime()
	local list = {}
	local byClass = IsInRaid() and {} or nil
	for _, unit in ipairs(GroupUnits()) do
		if UnitExists(unit) and UnitIsPlayer(unit) then
			local b = BlessingFor(unit)
			if b then
				local _, class = UnitClass(unit)
				local state
				if not UnitIsConnected(unit) then state = "offline"
				elseif UnitIsDeadOrGhost(unit) then state = "dead"
				elseif not InRange(BlessName(b), unit) then state = "range" end
				local rem
				if not state or state == "range" then
					local ok, r = pcall(BlessingRemaining, unit, b)
					rem = ok and r or nil
				end
				local expires = rem and (rem == math.huge and math.huge or now + rem) or nil
				local okN, remN = pcall(BuffRemaining, unit, BlessName(b))
				if okN and remN and remN ~= math.huge then
					local name = BlessName(b)
					if remN > (db.blessDur[name] or 0) then db.blessDur[name] = math.floor(remN + 0.5) end
				end
				if byClass and not UnitIsUnit(unit, "player") then
					-- Schlachtzug: pro Klasse zusammenfassen, kürzeste Restzeit zählt
					local c = byClass[class]
					if not c then
						c = { label = CLASS_DE[class] or class, class = class, spell = BlessName(b),
							have = 0, total = 0, expires = math.huge, units = {}, ids = {} }
						byClass[class] = c
						list[#list + 1] = c
					end
					if state ~= "offline" and state ~= "dead" then
						c.total = c.total + 1
						c.units[#c.units + 1] = unit
						c.ids[unit] = expires and BlessingAuraId(unit, b) or nil
						if expires then c.have = c.have + 1 end
						if not expires or expires < (c.expires or math.huge) then c.expires = expires end
						if state == "range" then c.state = "range" end
					end
				else
					list[#list + 1] = { label = UnitIsUnit(unit, "player") and "Du" or (UnitName(unit) or "?"),
						name = UnitName(unit), unit = unit, class = class, spell = BlessName(b),
						expires = expires, state = state, auraId = expires and BlessingAuraId(unit, b) or nil }
				end
			end
		end
	end
	ovEntries, ovStamp = list, now
end

local function RenderOverview()
	if not db.overview or not IsInGroup() or #ovEntries == 0 then
		overview:Hide()
		return
	end
	local now = GetTime()
	local rows, missing = {}, 0
	for _, e in ipairs(ovEntries) do
		local text, rank = OvStatus(e, now)
		if rank >= 3 then missing = missing + 1 end
		rows[#rows + 1] = { e = e, text = text, rank = rank }
	end
	table.sort(rows, function(a, b)
		if a.rank ~= b.rank then return a.rank > b.rank end
		return a.e.label < b.e.label
	end)
	local shown = math.min(#rows, OV_MAXROWS)
	for i = 1, shown do
		local r, e = OvRow(i), rows[i].e
		r.icon:SetTexture(SpellIcon(e.spell) or 134400)
		r.name:SetText(e.label)
		r.name:SetTextColor(ClassColor(e.class))
		r.status:SetText(rows[i].text)
		r.icon:Show() r.name:Show() r.status:Show()
	end
	for i = shown + 1, #ovRows do
		ovRows[i].icon:Hide() ovRows[i].name:Hide() ovRows[i].status:Hide()
	end
	local head = missing > 0 and string.format("|cffff3333%d fehlen|r", missing) or "|cff33ff33Alle gesegnet|r"
	if InCombatLockdown() then head = head .. " |cff888888(Kampf, * = live)|r" end
	if #rows > shown then head = head .. string.format(" |cff888888+%d|r", #rows - shown) end
	overview.header:SetText("Segen: " .. head)
	overview:SetHeight(8 + (shown + 1) * OV_ROWH)
	overview:Show()
end

-- Im Kampf: Ist genau der Segen-Buff vom Pull noch da? Das Spiel verbirgt
-- Name und Restzeit, beantwortet aber, ob eine bekannte Buff-Kennung auf
-- der Einheit noch existiert. nil = weiß das Spiel gerade nicht.
local function AuraStillThere(unit, id)
	if not (id and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID) then return nil end
	local ok, res = pcall(function()
		return C_UnitAuras.GetAuraDataByAuraInstanceID(unit, id) ~= nil
	end)
	if ok then return res end
end

local function CombatRefresh()
	for _, e in ipairs(ovEntries) do
		if e.unit then
			if UnitIsDeadOrGhost(e.unit) then
				e.state = "dead"
			elseif not e.recast then
				-- Fällt der Segen weg (z. B. gebannt), springt die Zeile auf rot
				local p = AuraStillThere(e.unit, e.auraId)
				if p == false then e.live, e.expires = false, nil
				elseif p == true then e.live = true end
			end
		elseif e.units and not e.recast then
			local have, known = 0, false
			for _, u in ipairs(e.units) do
				local p = AuraStillThere(u, e.ids[u])
				if p ~= nil then known = true end
				if p then have = have + 1 end
			end
			if known then e.have = have end
		end
	end
end

local function UpdateOverview()
	if not db then return end
	if InCombatLockdown() then pcall(CombatRefresh) else ScanOverview() end
	RenderOverview()
end

-- Im Kampf gewirkte Segen sofort in der Übersicht nachtragen: Der Client
-- verbirgt dort fremde Buffs, aber wen du gerade gesegnet hast, wissen wir.
local sentBless -- { name, spell, t }
local function OnBlessSent(targetName, spellID)
	local spell = SpellName(spellID)
	if not spell then return end
	for _, b in ipairs(BLESSINGS) do
		if spell == BlessName(b) or spell == GreaterName(b) then
			sentBless = { name = targetName, spell = spell, greater = spell == GreaterName(b), t = GetTime() }
			return
		end
	end
	sentBless = nil
end

local function OnBlessDone(spellID)
	local p = sentBless
	sentBless = nil
	if not p or GetTime() - p.t > 3 or SpellName(spellID) ~= p.spell then return end
	if not InCombatLockdown() then return end -- außerhalb liest der Scan echte Daten
	local dur = db.blessDur[p.spell] or (p.greater and 900 or 300)
	local now = GetTime()
	local class
	for _, u in ipairs(GroupUnits()) do
		local ok, same = pcall(function() return UnitName(u) == p.name end)
		if ok and same then class = select(2, UnitClass(u)) break end
	end
	for _, e in ipairs(ovEntries) do
		if (e.name and e.name == p.name) or (p.greater and e.class == class) then
			e.expires = now + dur
			e.state = nil
			e.live = nil
			e.recast = true
			if e.total then e.have = e.total end
		end
	end
	RenderOverview()
end

------------------------------------------------------------------------
-- Layout und Sichtbarkeit
------------------------------------------------------------------------

local ALL_HUD_BUTTONS = { blessBtn, furyBtn, auraBtn, sealBtn, allBtn, oathBtn, vigilBtn }
local HUD_BUTTONS = ALL_HUD_BUTTONS
local pendingLayout = false

function ApplyLayout()
	if not db then return end
	if InCombatLockdown() then pendingLayout = true return end
	pendingLayout = false
	-- Zorn-Button nur in Schutz (Taste bleibt belegt, wirkt aber nichts Falsches)
	HUD_BUTTONS = {}
	for _, btn in ipairs(ALL_HUD_BUTTONS) do
		local show = true
		if btn == furyBtn then show = IsTankSpec() end
		if btn == oathBtn then show = HolyOn() and OathKnown() end
		if btn == vigilBtn then show = HolyOn() and VigilKnown() end
		if show then
			HUD_BUTTONS[#HUD_BUTTONS + 1] = btn
			btn:Show()
		else
			btn:Hide()
		end
	end
	local size, gap = db.size, db.gap
	local labelH = db.labels and 14 or 0
	local n = #HUD_BUTTONS
	local cols = db.orient == "V" and 1 or (db.orient == "G" and 3 or n)
	local rows = math.ceil(n / cols)
	local cellW, cellH = size + gap, size + labelH + gap
	local dot = math.max(8, math.floor(size * 0.22))
	for i, btn in ipairs(HUD_BUTTONS) do
		local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
		btn:SetSize(size, size)
		btn:ClearAllPoints()
		btn:SetPoint("TOPLEFT", hud, "TOPLEFT", gap / 2 + c * cellW, -(gap / 2 + r * cellH))
		btn.label:SetShown(db.labels)
		btn.label:SetWidth(size + gap + 12)
		btn.dot:SetSize(dot, dot)
		btn.dotRing:SetSize(dot + 4, dot + 4)
		SetRound(btn, db.round)
	end
	hud:SetSize(cols * cellW, rows * cellH)
	hud:SetScale(db.scale)
	overview:ClearAllPoints()
	if db.ovPos == "LEFT" then
		overview:SetPoint("TOPRIGHT", hud, "TOPLEFT", -8, 0)
	elseif db.ovPos == "RIGHT" then
		overview:SetPoint("TOPLEFT", hud, "TOPRIGHT", 8, 0)
	else
		overview:SetPoint("TOP", hud, "BOTTOM", 0, -4)
	end
end

-- Nur Deckkraft: Ein- und Ausblenden sicherer Buttons ist im Kampf gesperrt,
-- die Deckkraft nicht. Unsichtbare Buttons reagieren weiter auf ihre Tasten.
function ApplyVisibility()
	if not db then return end
	local combat = InCombatLockdown()
	local a = db.alpha
	if db.showMode == "GROUP" and not IsInGroup() then a = 0 end
	if db.combatHide and combat then a = 0 end
	if a > 0 and db.idleFade and not combat then
		local busy = false
		for _, btn in ipairs(HUD_BUTTONS) do
			if btn.state == "need" or btn.state == "range" then busy = true break end
		end
		if not busy then a = a * 0.35 end
	end
	hud:SetAlpha(a)
end

------------------------------------------------------------------------
-- Ereignisse
------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("SPELLS_CHANGED")
pcall(ev.RegisterEvent, ev, "PLAYER_TALENT_UPDATE")
pcall(ev.RegisterEvent, ev, "CHARACTER_POINTS_CHANGED")
ev:RegisterEvent("UNIT_AURA")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")

ev:SetScript("OnEvent", function(_, event, unit, ...)
	if event == "PLAYER_LOGIN" then
		PadPowerDB = PadPowerDB or {}
		db = PadPowerDB
		for k, v in pairs(DEFAULTS) do
			if db[k] == nil then db[k] = type(v) == "table" and {} or v end
		end
		if not InCombatLockdown() then
			if db.pos then
				hud:ClearAllPoints()
				hud:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
			end
			hud:SetScale(db.scale)
		end
		detectedSpec = DetectSpec()
		ApplyStaticAttributes()
		ApplyHolyAttributes()
		ApplyBindings()
		ApplyLayout()
		C_Timer.NewTicker(0.5, Tick)
		-- Ablaufende Segen auch ohne Ereignis bemerken
		C_Timer.NewTicker(5, MarkDirty)
		-- Segen-Übersicht: Restzeiten jede Sekunde
		C_Timer.NewTicker(1, function()
			pcall(UpdateOverview)
			if HolyOn() then MarkDirty() end -- Eid-Restzeit und Wacht-Abklingzeit
		end)
		Print("geladen – /padp für Hilfe")
	elseif not db then
		return
	elseif event == "PLAYER_REGEN_DISABLED" then
		CloseMenu()
		StopMoveMode()
		pcall(ScanOath)
		ApplyHolyAttributes()
		-- Segen-Taste: Liste für den Kampf festlegen
		lastCombatBless = nil
		BuildCombatList()
		-- Im Kampf kann sich die Taste nicht mehr umentscheiden: sie wirkt das Siegel
		SetSpell(allBtn, db.allSeal and SealName() or nil, nil)
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pendingLayout then ApplyLayout() end
		if pendingStatic then ApplyStaticAttributes() end
		if pendingBinds then ApplyBindings() end
	elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
		or event == "CHARACTER_POINTS_CHANGED" then
		local spec = DetectSpec()
		if spec ~= detectedSpec then
			detectedSpec = spec
			if db.spec == "AUTO" and spec then Print("Spec erkannt: " .. SPEC_DE[spec]) end
		end
		ApplyLayout() -- auch neu gelernte Talente (Eid, Wacht) ein-/ausblenden
		ApplyStaticAttributes()
	elseif event == "UNIT_SPELLCAST_SENT" then
		local target, _, spellID = ...
		pcall(OnBlessSent, target, spellID)
		pcall(OnHolySent, target, spellID)
		return
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		pcall(OnBlessDone, select(2, ...))
		pcall(OnHolyDone, select(2, ...))
		OnSpellSucceeded(select(2, ...))
		MarkDirty()
		return
	elseif event == "UNIT_AURA" then
		-- Im Kampf interessieren nur deine eigenen Buffs (Zorn, Aura, Siegel)
		if unit == "player" or (not InCombatLockdown() and type(unit) == "string"
			and (unit:find("^party") or unit:find("^raid"))) then
			MarkDirty()
		end
		return
	end
	if event == "GROUP_ROSTER_UPDATE" and menu:IsShown() and PAGES[state.page].title == "Gruppe" then
		LoadPage(state.page)
	end
	MarkDirty()
end)

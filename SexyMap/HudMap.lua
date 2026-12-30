local parent = SexyMap
local modName = "HudMap"
local mod = SexyMap:NewModule(modName, "AceTimer-3.0", "AceEvent-3.0", "AceHook-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("SexyMap")
local db

BINDING_HEADER_SexyMap = "SexyMap"
BINDING_NAME_TOGGLESEXYMAPGATHERMAP = L["Enable Hudmap"]

local updateFrame = CreateFrame("Frame")
local updateRotations

local display, helper, routes, tomtom
local astrolabes = {}

local function getDisplay()
	local addon = GatherMate2 or GatherMate
	if addon and addon.GetModule then
		local module = addon:GetModule("Display", true)
		if module and module.ReparentMinimapPins then return module end
	end
end

local function attachPins()
	display = db.useGatherMate and getDisplay()
	if display then
		display:ReparentMinimapPins(HudMapCluster)
		if display.ChangedVars then display:ChangedVars(nil, "ROTATE_MINIMAP", "1") end
	end

	if db.useQuestHelper and QuestHelper and QuestHelper.SetMinimapObject then
		helper = QuestHelper
		helper:SetMinimapObject(HudMapCluster)
	end

	if db.useRoutes and Routes and Routes.ReparentMinimap then
		routes = Routes
		routes:ReparentMinimap(HudMapCluster)
		if routes.CVAR_UPDATE then routes:CVAR_UPDATE(nil, "ROTATE_MINIMAP", "1") end
	end

	if TomTom and TomTom.ReparentMinimap then
		tomtom = TomTom
		tomtom:ReparentMinimap(HudMapCluster)
		if DongleStub and not pcall(DongleStub, "TomTom-Astrolabe-0.4") then
			for _, major in ipairs({"Astrolabe-0.4", "Astrolabe-0.4-Sirus"}) do
				local found, lib = pcall(DongleStub, major)
				local frame = found and lib and lib.processingFrame
				if frame and not astrolabes[frame] then
					astrolabes[frame] = frame:GetParent() or Minimap
					frame:SetParent(HudMapCluster)
				end
			end
		end
	end
end

local function detachPins(rotation)
	if display then
		display:ReparentMinimapPins(Minimap)
		if display.ChangedVars then display:ChangedVars(nil, "ROTATE_MINIMAP", rotation) end
	end
	if helper then helper:SetMinimapObject(Minimap) end
	if routes then
		routes:ReparentMinimap(Minimap)
		if routes.CVAR_UPDATE then routes:CVAR_UPDATE(nil, "ROTATE_MINIMAP", rotation) end
	end
	if tomtom then tomtom:ReparentMinimap(Minimap) end
	for frame, owner in pairs(astrolabes) do
		if frame:GetParent() == HudMapCluster then frame:SetParent(owner) end
		astrolabes[frame] = nil
	end
	display, helper, routes, tomtom = nil, nil, nil, nil
end

local function refreshPins()
	if HudMapCluster:IsVisible() then
		detachPins("1")
		attachPins()
	end
end

local function onShow(self)
	if self.active then return end
	self.active = true
	self.rotSettings = GetCVar("rotateMinimap")
	self.restoreMap = MinimapCluster:IsShown()
	if self.rotSettings ~= "1" then SetCVar("rotateMinimap", "1") end
	mod:SetScales()
	attachPins()
	updateFrame:SetScript("OnUpdate", updateRotations)
	if self.restoreMap then MinimapCluster:Hide() end
end

local function onHide(self)
	if not self.active then return end
	self.active = nil
	updateFrame:SetScript("OnUpdate", nil)
	if self.rotSettings and self.rotSettings ~= "1" and GetCVar("rotateMinimap") == "1" then
		SetCVar("rotateMinimap", self.rotSettings)
	end
	detachPins(GetCVar("rotateMinimap"))
	if self.restoreMap and not MinimapCluster:IsShown() then MinimapCluster:Show() end
	self.restoreMap, self.rotSettings = nil, nil
end

local options = {
	type = "group",
	name = modName,
	args = {
		desc = {
			type = "description",
			order = 0,
			name = L["Enable a HUD minimap. This is very useful for gathering resources, but for technical reasons, the HUD map and the normal minimap can't be shown at the same time. Showing the HUD map will turn off the normal minimap."]
		},
		enable = {
			type = "toggle",
			name = L["Enable Hudmap"],
			order = 1,
			get = function()
				return HudMapCluster:IsVisible()
			end,
			set = function(info, v)
				mod:Toggle(v)
			end,
		},
		binding = {
			type = "keybinding",
			name = L["Keybinding"],
			order = 2,
			get = function()
				return GetBindingKey("TOGGLESEXYMAPGATHERMAP")
			end,
			confirm = function(info, key)
				if not key or key == "" then return false end
				local action = GetBindingAction(key)
				if action and action ~= "" and action ~= "TOGGLESEXYMAPGATHERMAP" then
					return ("%s (%s) → %s?"):format(key, _G["BINDING_NAME_" .. action] or action, BINDING_NAME_TOGGLESEXYMAPGATHERMAP)
				end
				return false
			end,
			set = function(info, v)
				if InCombatLockdown() then return end
				local action = "TOGGLESEXYMAPGATHERMAP"
				local old = GetBindingKey(action)
				if v == "" then v = nil end
				if v == old then return end
				if v and not SetBinding(v, action) then return end
				if old then SetBinding(old) end
				SaveBindings(GetCurrentBindingSet())
			end
		},
		color = {
			type = "color",
			hasAlpha = true,
			order = 3,
			name = L["HUD Color"],
			get = function()
				local c = db.hudColor
				return c.r or 0, c.g or 1, c.b or 0, c.a or 1
			end,
			set = function(info, r, g, b, a)
				local c = db.hudColor
				c.r, c.g, c.b, c.a = r, g, b, a
				mod:UpdateColors()
			end
		},
		textcolor = {
			type = "color",
			hasAlpha = true,
			name = L["Text Color"],
			order = 4,
			get = function()
				local c = db.textColor
				return c.r or 0, c.g or 1, c.b or 0, c.a or 1
			end,
			set = function(info, r, g, b, a)
				local c = db.textColor
				c.r, c.g, c.b, c.a = r, g, b, a
				mod:UpdateColors()
			end
		},		
		scale = {
			type = "range",
			name = L["Scale"],
			order = 5,
			min = 1.0,
			max = 3.0,
			step = 0.1,
			bigStep = 0.1,
			get = function()
				return db.scale
			end,
			set = function(info, v)
				db.scale = v
				mod:SetScales()
			end
		},
		alpha = {
			type = "range",
			name = L["Opacity"],
			order = 6,
			min = 0,
			max = 1,
			step = 0.01,
			bigStep = 0.01,
			get = function()
				return db.alpha
			end,
			set = function(info, v)
				db.alpha = v
				HudMapCluster:SetAlpha(v)
				mod:UpdateColors()
			end
		},
		gathermatedesc = {
			type = "description",
			name = L["GatherMate is a resource gathering helper mod. Installing it allows you to have resource pins on your HudMap."],
			order = 104
		},
		gathermate = {
			type = "toggle",
			order = 105,
			name = L["Use GatherMate pins"],
			disabled = function()
				return not getDisplay()
			end,
			get = function()
				return db.useGatherMate
			end,
			set = function(info, v)
				db.useGatherMate = v
				refreshPins()
			end
		},
		questhelper = {
			type = "toggle",
			order = 106,
			name = L["Use QuestHelper pins"],
			disabled = function()
				return QuestHelper == nil or QuestHelper.SetMinimapObject == nil
			end,
			get = function()
				return db.useQuestHelper
			end,
			set = function(info, v)
				db.useQuestHelper = v
				refreshPins()
			end			
		},
		routesdesc = {
			type = "description",
			name = L["Routes plots the shortest distance between resource nodes. Install it to show farming routes on your HudMap."],
			order = 109,
		},		
		routes = {
			type = "toggle",
			name = L["Use Routes"],
			order = 110,
			disabled = function()
				return Routes == nil or Routes.ReparentMinimap == nil
			end,
			get = function()
				return db.useRoutes
			end,
			set = function(info, v)
				db.useRoutes = v
				refreshPins()
			end
		},
	}
}

local directions = {}
local playerDot

local defaults = {
	profile = {
		useGatherMate = true,
		useQuestHelper = true,
		useRoutes = true,
		hudColor = {},
		textColor = {r = 0.5, g = 1, b = 0.5, a = 1},
		scale = 1.4,
		alpha = 0.7
	}
}

local coloredTextures = {}
local gatherCircle, gatherLine
local indicators = {"N", "NE", "E", "SE", "S", "SW", "W", "NW"}

function mod:OnInitialize()
	self.db = parent.db:RegisterNamespace(modName, defaults)
	db = self.db.profile
	
	SexyMapHudMap:SetPoint("CENTER", UIParent, "CENTER")
	HudMapCluster:SetFrameStrata("BACKGROUND")
	HudMapCluster:SetAlpha(db.alpha)
	SexyMapHudMap:SetAlpha(0)
	SexyMapHudMap:EnableMouse(false)
	
	function HudMapCluster:GetZoom()
		return SexyMapHudMap:GetZoom()
	end
	function HudMapCluster:GetZoomLevels()
		return SexyMapHudMap:GetZoomLevels()
	end
	function HudMapCluster:SetZoom(value)
		SexyMapHudMap:SetZoom(value)
	end
	
	gatherCircle = HudMapCluster:CreateTexture()
	gatherCircle:SetTexture([[SPELLS\CIRCLE.BLP]])
	gatherCircle:SetBlendMode("ADD")
	gatherCircle:SetPoint("CENTER")
	local radius = SexyMapHudMap:GetWidth() * 0.45
	gatherCircle:SetWidth(radius)
	gatherCircle:SetHeight(radius)
	gatherCircle.alphaFactor = 0.5
	tinsert(coloredTextures, gatherCircle)
	
	gatherLine = HudMapCluster:CreateTexture("GatherLine")
	gatherLine:SetTexture([[Interface\BUTTONS\WHITE8X8.BLP]])
	gatherLine:SetBlendMode("ADD")
	local nudge = 0.65
	gatherLine:SetPoint("BOTTOM", HudMapCluster, "CENTER", 0, nudge)
	gatherLine:SetWidth(0.2)
	gatherLine:SetHeight((SexyMapHudMap:GetWidth() * 0.214) - nudge)
	tinsert(coloredTextures, gatherLine)
	
	playerDot = HudMapCluster:CreateTexture()
	playerDot:SetTexture([[Interface\GLUES\MODELS\UI_Tauren\gradientCircle.blp]])
	playerDot:SetBlendMode("ADD")
	playerDot:SetPoint("CENTER")
	playerDot.alphaFactor = 2
	tinsert(coloredTextures, playerDot)
	
	local indicators = {"N", "NE", "E", "SE", "S", "SW", "W", "NW"}
	local radius = SexyMapHudMap:GetWidth() * 0.214
	for k, v in ipairs(indicators) do
		local rot = (0.785398163 * (k-1))
		local ind = HudMapCluster:CreateFontString(nil, nil, "GameFontNormalSmall")
		local x, y = math.sin(rot), math.cos(rot)
		ind:SetPoint("CENTER", HudMapCluster, "CENTER", x * radius, y * radius)
		ind:SetText(v)
		ind:SetShadowOffset(0.2,-0.2)
		ind.rad = rot
		ind.radius = radius
		tinsert(directions, ind)
	end	

	HudMapCluster:Hide()	
	HudMapCluster:SetScript("OnShow", onShow)
	HudMapCluster:SetScript("OnHide", onHide)	
	
	parent:RegisterModuleOptions(modName, options, modName)
	
	HudMapCluster._GetScale = HudMapCluster.GetScale
	HudMapCluster.GetScale = function()
		return 1
	end
end

do
	local target = 1 / 90
	local total = 0
	
	function updateRotations(self, t)
		total = total + t
		if total < target then return end
		total = total % target
		local bearing = GetPlayerFacing() or 0
		for k, v in ipairs(directions) do
			local x, y = math.sin(v.rad + bearing), math.cos(v.rad + bearing)
			v:ClearAllPoints()
			v:SetPoint("CENTER", HudMapCluster, "CENTER", x * v.radius, y * v.radius)
		end
	end
end

function mod:OnEnable()
	db = self.db.profile
	if not db.setNewScale then
		if db.scale < 1 or db.scale > 3 then db.scale = 1.4 end
		db.setNewScale = true
	end
	HudMapCluster:SetAlpha(db.alpha)
	self:UpdateColors()
	self:SetScales()
	self:SecureHookScript(Minimap, "OnShow", "Minimap_OnShow")
	self:SecureHookScript(MinimapCluster, "OnShow", "Minimap_OnShow")
	self:RegisterEvent("PLAYER_LOGOUT")
end

function mod:OnDisable()
	HudMapCluster:Hide()
end

function mod:Minimap_OnShow()
	if HudMapCluster:IsVisible() then
		HudMapCluster:Hide()
	end
end

function mod:PLAYER_LOGOUT()
	HudMapCluster:Hide()
end

function mod:Toggle(flag)
	if not self:IsEnabled() or InCombatLockdown() then return end
	if flag == nil then flag = not HudMapCluster:IsShown() end
	if flag then
		if EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() then return end
		HudMapCluster:Show()
	else
		HudMapCluster:Hide()
	end
end

function mod:UpdateColors()
	local c = db.hudColor
	for k, v in ipairs(coloredTextures) do
		v:SetVertexColor(c.r or 0, c.g or 1, c.b or 0, math.min(1, (c.a or 1) * (v.alphaFactor or 1) / math.max(0.001, HudMapCluster:GetAlpha())))
	end
	
	c = db.textColor
	for k, v in ipairs(directions) do
		v:SetTextColor(c.r, c.g, c.b, c.a)
	end
end

function mod:SetScales()
	SexyMapHudMap:ClearAllPoints()
	SexyMapHudMap:SetPoint("CENTER", UIParent, "CENTER")
	
	HudMapCluster:ClearAllPoints()
	HudMapCluster:SetPoint("CENTER")
	
	local size = UIParent:GetHeight() / math.max(1, db.scale)
	SexyMapHudMap:SetWidth(size)
	SexyMapHudMap:SetHeight(size)
	HudMapCluster:SetHeight(size)
	HudMapCluster:SetWidth(size)
	gatherCircle:SetWidth(size * 0.45)
	gatherCircle:SetHeight(size * 0.45)
	gatherLine:SetHeight((SexyMapHudMap:GetWidth() * 0.214) - 0.65)
	
	HudMapCluster:SetScale(math.max(1, db.scale))
	playerDot:SetWidth(15)
	playerDot:SetHeight(15)
	
	for k, v in ipairs(directions) do
		v.radius = SexyMapHudMap:GetWidth() * 0.214
	end
end

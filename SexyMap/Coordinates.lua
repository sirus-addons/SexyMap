local parent = SexyMap
local modName = "Coordinates"
local mod = SexyMap:NewModule(modName, "AceTimer-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("SexyMap")
local db

local options = {
	type = "group",
	name = L["Coordinates"],
	childGroups = "tab",
	disabled = function() return not db.enabled end,
	args = {
		enable = {
			type = "toggle",
			name = L["Enable Coordinates"],
			order = 1,
			get = function()
				return db.enabled
			end,
			set = function(info, v)
				db.enabled = v
				if v then
					parent:EnableModule(modName)
				else
					parent:DisableModule(modName)
				end
			end,
			disabled = false,
		},
		lock = {
			type = "toggle",
			name = L["Lock coordinates"],
			order = 2,
			get = function()
				return db.locked
			end,
			set = function(info, v)
				db.locked = v
			end,
			width = "full",
		},
		fontSize = {
			type = "range",
			name = L["Font size"],
			order = 3,
			min = 8,
			max = 30,
			step = 1,
			bigStep = 1,
			get = function()
				return db.fontSize or 12
			end,
			set = function(info, v)
				db.fontSize = v
				mod:Update()
				mod:UpdateCoords()
			end
		},
		fontColor = {
			type = "color",
			name = L["Font color"],
			order = 4,
			hasAlpha = true,
			get = function()
				local c = db.fontColor
				local r, g, b, a = c.r or 1, c.g or 1, c.b or 1, c.a or 1
				return r, g, b, a
			end,
			set = function(info, r, g, b, a)
				local c = db.fontColor
				c.r, c.g, c.b, c.a = r, g, b, a
				mod:Update()
			end
		},
		backgroundColor = {
			type = "color",
			name = L["Backdrop color"],
			order = 5,
			hasAlpha = true,
			get = function()
				local c = db.backgroundColor
				local r, g, b, a = c.r or 0, c.g or 0, c.b or 0, c.a or 1
				return r, g, b, a
			end,
			set = function(info, r, g, b, a)
				local c = db.backgroundColor
				c.r, c.g, c.b, c.a = r, g, b, a
				mod:Update()
			end		
		},
		borderColor = {
			type = "color",
			name = L["Border color"],
			order = 5,
			hasAlpha = true,
			get = function()
				local c = db.borderColor
				local r, g, b, a = c.r or 0, c.g or 0, c.b or 0, c.a or 1
				return r, g, b, a
			end,
			set = function(info, r, g, b, a)
				local c = db.borderColor
				c.r, c.g, c.b, c.a = r, g, b, a
				mod:Update()
			end		
		},
		reset = {
			type = "execute",
			name = L["Reset position"],
			order = 6,
			func = function()
				mod:ResetPosition()
			end,
		},
	}
}

local function start(self)
	if db.locked or InCombatLockdown() then return end
	self:StartMoving()
	self.moving = true
end

local function finish(self)
	if not self.moving then return end
	self.moving = nil
	self:StopMovingOrSizing()
	local x, y = self:GetCenter()
	local mx, my = Minimap:GetCenter()
	if not (mx and my and x and y) then return end
	local dx, dy = mx - x, my - y
	self:ClearAllPoints()
	self:SetPoint("CENTER", Minimap, "CENTER", -dx, -dy)
	db.x = dx
	db.y = dy
end

local defaults = {
	profile = {
		borderColor = {},
		backgroundColor = {},
		locked = false,
		fontColor = {},
		enabled = false
	}
}
local coordFrame, xcoords, ycoords, stockCoords, defaultFontSize
function mod:OnInitialize()
	self.db = parent.db:RegisterNamespace(modName, defaults)
	db = self.db.profile
	
	coordFrame = CreateFrame("Frame", "SexyMapCoordFrame", Minimap)
	coordFrame:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		insets = {left = 2, top = 2, right = 2, bottom = 2},
		edgeSize = 12,
		tile = true
	})
	xcoords = coordFrame:CreateFontString(nil, nil, "GameFontNormalSmall")
	xcoords:SetPoint("TOPLEFT", coordFrame, "TOPLEFT", 5, 0)
	xcoords:SetPoint("BOTTOMRIGHT")
	xcoords:SetPoint("TOPRIGHT", coordFrame, "TOP")
	xcoords:SetJustifyH("LEFT")

	ycoords = coordFrame:CreateFontString(nil, nil, "GameFontNormalSmall")
	ycoords:SetPoint("TOPLEFT", xcoords, "TOPRIGHT", 4, 0)
	ycoords:SetPoint("BOTTOMLEFT", xcoords, "BOTTOMRIGHT")
	ycoords:SetPoint("TOPRIGHT", coordFrame, "TOPRIGHT", -3, 0)
	ycoords:SetPoint("BOTTOMRIGHT")
	ycoords:SetJustifyH("LEFT")
	
	coordFrame:SetMovable(true)
	coordFrame:EnableMouse(true)
	coordFrame.sexyMapIgnore = true

	coordFrame:SetScript("OnMouseDown", start)
	coordFrame:SetScript("OnMouseUp", finish)
	
	defaultFontSize = select(2, xcoords:GetFont())
	coordFrame:Hide()
	self:RefreshProfile()
	parent:RegisterModuleOptions(modName, options, L["Coordinates"])
end

function mod:RefreshProfile()
	db = self.db.profile
	self:SetEnabledState(db.enabled)
end

function mod:OnEnable()
	db = self.db.profile
	coordFrame:ClearAllPoints()
	if db.x and db.y then
		coordFrame:SetPoint("CENTER", Minimap, "CENTER", -db.x, -db.y)
	else
		coordFrame:SetPoint("CENTER", Minimap, "BOTTOM")
	end
	
	local container = MinimapCluster.MinimapContainer
	if container and container.PlayerCoords and container.PlayerCoords:IsShown() then
		stockCoords = container.PlayerCoords
		stockCoords:Hide()
	end
	self:Update()
	self:UpdateCoords()
	self.updateTimer = self:ScheduleRepeatingTimer("UpdateCoords", 0.1)
end

function mod:OnDisable()
	self:CancelTimer(self.updateTimer, true)
	finish(coordFrame)
	coordFrame:Hide()
	if stockCoords then
		stockCoords:Show()
		stockCoords = nil
	end
end

function mod:UpdateCoords()
	local x, y
	if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
		local map = C_Map.GetBestMapForUnit("player")
		local pos = map and C_Map.GetPlayerMapPosition(map, "player")
		if pos then x, y = pos:GetXY() end
	elseif GetPlayerMapPosition then
		x, y = GetPlayerMapPosition("player")
	end
	if not x or not y or x < 0 or y < 0 or x > 1 or y > 1 or (x == 0 and y == 0) then
		xcoords:SetText("")
		ycoords:SetText("")
		coordFrame:Hide()
		return
	end
	if self:IsEnabled() then coordFrame:Show() end
	xcoords:SetFormattedText("%2.1f, ", x * 100)
	ycoords:SetFormattedText("%2.1f", y * 100)
end

function mod:Update()
	if db.borderColor then
		local c = db.borderColor
		coordFrame:SetBackdropBorderColor(c.r or 0, c.g or 0, c.b or 0, c.a or 1)
	end

	if db.backgroundColor then
		local c = db.backgroundColor
		coordFrame:SetBackdropColor(c.r or 0, c.g or 0, c.b or 0, c.a or 1)
	end

	if db.fontColor then
		local c = db.fontColor
		xcoords:SetTextColor(c.r or 1, c.g or 1, c.b or 1, c.a or 1)
		ycoords:SetTextColor(c.r or 1, c.g or 1, c.b or 1, c.a or 1)
	end
	
	if db.fontSize or defaultFontSize then
		local f, s, flags = xcoords:GetFont()
		xcoords:SetFont(f, db.fontSize or defaultFontSize, flags)
		ycoords:SetFont(f, db.fontSize or defaultFontSize, flags)
	end
	
	local pt = xcoords:GetText()
	xcoords:SetText(("%2.1f,  %2.1f"):format(22.222,22.222))
	coordFrame:SetWidth(xcoords:GetStringWidth() * 1.2)
	coordFrame:SetHeight(xcoords:GetStringHeight() + 10)
	xcoords:SetText(pt or "")
end

function mod:ResetPosition()
	coordFrame:ClearAllPoints()
	coordFrame:SetPoint("CENTER", Minimap, "BOTTOM")
	db.x, db.y = nil, nil
end

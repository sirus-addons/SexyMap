local parent = SexyMap
local modName = "Fader"
local mod = SexyMap:NewModule(modName)
local L = LibStub("AceLocale-3.0"):GetLocale("SexyMap")
local db

local options = {
	type = "group",
	name = modName,
	childGroups = "tab",
	disabled = function() return not db.enabled end,
	args = {
		enabled = {
			type = "toggle",
			name = L["Enable fader"],
			desc = L["Enable fader functionality"],
			get = function()
				return db.enabled
			end,
			set = function(info, v)
				db.enabled = v
				if v then mod:Enable() else mod:Disable() end
			end,
			disabled = false,
			order = 1,
			width = "full",
		},
		normalOpacity = {
			type = "range",
			name = L["Normal Opacity"],
			min = 0,
			max = 1,
			step = 0.01,
			isPercent = true,
			get = function()
				return db.normalOpacity
			end,
			set = function(info, v)
				db.normalOpacity = math.max(0.0001, v)
				mod:UpdateOpacity(parent.checkExit)
			end,
			order = 2
		},
		hoverOpacity = {
			type = "range",
			name = L["Hover Opacity"],
			min = 0,
			max = 1,
			step = 0.01,
			isPercent = true,
			get = function()
				return db.hoverOpacity
			end,
			set = function(info, v)
				db.hoverOpacity = math.max(0.0001, v)
				mod:UpdateOpacity(parent.checkExit)
			end,
			order = 3
		},
	}
}

local defaults = {
	profile = {
		enabled = false,
		hoverOpacity = 0.25,
		normalOpacity = 1
	}
}
function mod:OnInitialize()
	self.db = parent.db:RegisterNamespace(modName, defaults)
	parent:RegisterModuleOptions(modName, options, modName)
	self:RefreshProfile()
end

function mod:RefreshProfile()
	db = self.db.profile
	self:SetEnabledState(db.enabled)
end

local fader = CreateFrame("Frame")
local from, to, elapsed, originalAlpha
local function fade(self, t)
	elapsed = math.min(1, elapsed + t * 5)
	MinimapCluster:SetAlpha(from + (to - from) * elapsed)
	if elapsed == 1 then self:SetScript("OnUpdate", nil) end
end

function mod:UpdateOpacity(hover)
	if not self:IsEnabled() then return end
	from, to, elapsed = MinimapCluster:GetAlpha(), hover and db.hoverOpacity or db.normalOpacity, 0
	fader:SetScript("OnUpdate", fade)
end

function mod:OnEnable()
	db = self.db.profile
	originalAlpha = MinimapCluster:GetAlpha()
	self:UpdateOpacity(parent.checkExit)
end

function mod:OnDisable()
	fader:SetScript("OnUpdate", nil)
	MinimapCluster:SetAlpha(originalAlpha or 1)
end

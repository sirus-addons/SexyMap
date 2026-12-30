SexyMap = LibStub("AceAddon-3.0"):NewAddon("SexyMap", "AceEvent-3.0", "AceConsole-3.0", "AceHook-3.0", "AceTimer-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("SexyMap")
local mod = SexyMap

local _G = getfenv(0)
local pairs, ipairs, type, select = _G.pairs, _G.ipairs, _G.type, _G.select

local min = _G.math.min
local MinimapCluster = _G.MinimapCluster
local GetMouseFocus = _G.GetMouseFocus

local options = {
	type = "group",
	args = {}
}
mod.options = options

local defaults = {
	profile = {}
}

mod.backdrop = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	insets = {left = 4, top = 4, right = 4, bottom = 4},
	edgeSize = 16,
	tile = true
}

local optionFrames = {}
local ACD3 = LibStub("AceConfigDialog-3.0")
function mod:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("SexyMapDB", defaults)
	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("SexyMap", options)
	self:RegisterChatCommand("minimap", "OpenConfig")
	self:RegisterChatCommand("sexymap", "OpenConfig")
	self:RegisterChatCommand("map", "OpenConfig")
end

function mod:OnEnable()
	if _G.simpleMinimap then
		self:Print("|cffff0000Warning!|r simpleMinimap is enabled. SexyMap may not work correctly.")
	end
	
	if not self.profilesRegistered then
		self:RegisterModuleOptions("Profiles", LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db), L["Profiles"])
		self.profilesRegistered = true
	end
	
	for _, name in ipairs({"Coordinates", "Fader"}) do
		self:GetModule(name):RefreshProfile()
	end
	self:RawHookScript(Minimap, "OnMouseUp", mod.Minimap_OnClick)
	self:HookAll(MinimapCluster, "OnEnter", MinimapCluster:GetChildren())
	if not self:IsHooked(Minimap, "OnEnter") then
		self:SecureHookScript(Minimap, "OnEnter")
	end
	
	self.db.RegisterCallback(self, "OnProfileChanged", "ReloadAddon")
	self.db.RegisterCallback(self, "OnProfileCopied", "ReloadAddon")
	self.db.RegisterCallback(self, "OnProfileReset", "ReloadAddon")
end

function mod:ReloadAddon()
	if InCombatLockdown() then
		self:RegisterEvent("PLAYER_REGEN_ENABLED", "ReloadAddon")
		return
	end
	self:Disable()
	self:Enable()
end

function mod:HookAll(frame, script, ...)
	if frame and frame ~= MinimapBorderTop and not (frame.IsForbidden and frame:IsForbidden()) and not frame:IsProtected() and frame:HasScript(script) and not self:IsHooked(frame, script) then
		self:SecureHookScript(frame, script)
	end
	for i = 1, select("#", ...) do
		self:HookAll((select(i, ...)), script)
	end
end

function mod:OpenConfig(name)
	if InCombatLockdown() then return end
	local frame = optionFrames[name] or optionFrames.default
	if not SettingsPanel then
		InterfaceOptionsFrame_OpenToCategory(optionFrames.Profiles)
	elseif frame and frame.parent and Settings and Settings.GetCategory and SettingsPanel.GetLayout and SettingsPanel.SelectCategory then
		local parent = Settings.GetCategory(frame.parent)
		if parent and parent.GetSubcategories then
			for _, category in ipairs(parent:GetSubcategories()) do
				local layout = SettingsPanel:GetLayout(category)
				if layout and layout.GetFrame and layout:GetFrame() == frame then
					InterfaceOptionsFrame_OpenToCategory(optionFrames.default)
					if SettingsPanel:IsShown() then SettingsPanel:SelectCategory(category) end
					return
				end
			end
		end
	end
	InterfaceOptionsFrame_OpenToCategory(frame)
end

function mod.Minimap_OnClick(frame, button, ...)
	mod:GetModule("Buttons"):ReleaseDrag()
	if button == "RightButton" and mod:GetModule("General").db.profile.rightClickToConfig then
		if not InCombatLockdown() then mod:OpenConfig() end
	else
		return mod.hooks[frame].OnMouseUp(frame, button, ...)
	end
end

function mod:RegisterModuleOptions(name, optionTbl, displayName)
	options.args[name] = (type(optionTbl) == "function") and optionTbl() or optionTbl
	if not optionFrames.default then
		optionFrames.default = ACD3:AddToBlizOptions("SexyMap", nil, nil, name)
	else
		optionFrames[name] = ACD3:AddToBlizOptions("SexyMap", displayName, "SexyMap", name)
	end
end

do
	local faderFrame = CreateFrame("Frame")
	local fading = {}
	local fadeTarget = 0
	local fadeTime
	local totalTime = 0
	local hoverOverrides, hoverExempt = {}, {}
	
	local function fade(self, t)
		totalTime = totalTime + t
		local pct = min(1, totalTime / fadeTime)
		for frame, alpha in pairs(fading) do
			frame:SetAlpha(alpha + (fadeTarget - alpha) * pct)
			if pct == 1 then fading[frame] = nil end
		end
		if not next(fading) then faderFrame:SetScript("OnUpdate", nil) end
	end

	local function startFade(t)
		fadeTime = t or 0.2
		totalTime = 0
		faderFrame:SetScript("OnUpdate", fade)
	end
	
	local hoverButtons = {}
	function mod:RegisterHoverButton(frame)
		if not frame or hoverButtons[frame] then return end
		hoverButtons[frame] = frame:GetAlpha()
		frame:SetAlpha(self.checkExit and 1 or 0)
	end

	function mod:UnregisterHoverButton(frame)
		if not frame or not hoverButtons[frame] then return end
		frame:SetAlpha(hoverButtons[frame])
		hoverButtons[frame], hoverOverrides[frame], hoverExempt[frame], fading[frame] = nil, nil, nil, nil
	end

	local function UpdateHoverOverrides(self, event)
		for frame, check in pairs(hoverOverrides) do
			hoverExempt[frame] = check(frame, event)
			fading[frame] = nil
			frame:SetAlpha((hoverExempt[frame] or mod.checkExit) and 1 or 0)
		end
	end

	function mod:RegisterHoverOverride(frame, func, ...)
		if not hoverButtons[frame] then return end
		hoverOverrides[frame] = func
		for i = 1, select("#", ...) do
			local event = select(i, ...)
			if not faderFrame:IsEventRegistered(event) then faderFrame:RegisterEvent(event) end
		end
		faderFrame:SetScript("OnEvent", UpdateHoverOverrides)
		UpdateHoverOverrides()
	end

	function mod:OnDisable()
		self.checkExit, self.fadeDisabled, self.enableFadeAfter = nil, nil, nil
		for frame in pairs(hoverButtons) do self:UnregisterHoverButton(frame) end
		faderFrame:UnregisterAllEvents()
		faderFrame:SetScript("OnUpdate", nil)
	end

	function mod:OnEnter()
		if self.checkExit then return end
		self.checkExit = self:ScheduleRepeatingTimer("CheckExited", 0.1)
		self:GetModule("Fader"):UpdateOpacity(true)
		self:GetModule("Buttons"):UpdateZoomButtons(self)
		fadeTarget = 1
		for k, v in pairs(hoverButtons) do
			if not hoverExempt[k] then
				fading[k] = k:GetAlpha()
			end
		end
		startFade()
	end

	function mod:OnExit()
		self:CancelTimer(self.checkExit, true)
		self.checkExit = nil
		
		self:GetModule("Fader"):UpdateOpacity(false)
		self:GetModule("Buttons"):UpdateZoomButtons(self)
		fadeTarget = 0
		for k, v in pairs(hoverButtons) do
			if not hoverExempt[k] then
				fading[k] = k:GetAlpha()
			end
		end
		startFade()
	end

	function mod:IsPointerOnMap()
		local frame = GetMouseFocus()
		while frame and frame ~= UIParent do
			if frame.IsForbidden and frame:IsForbidden() then return false end
			if frame == MinimapCluster or frame == Minimap or hoverButtons[frame] then return true end
			frame = frame:GetParent()
		end
		return false
	end

	function mod:CheckExited()
		if not self.fadeDisabled and not self:IsPointerOnMap() then self:OnExit() end
	end

	function mod:EnableFade()
		self.fadeDisabled = false
	end

	function mod:DisableFade(forHowLong)
		self.fadeDisabled = true
		self:OnEnter()
		self:CancelTimer(self.enableFadeAfter, true)
		if forHowLong and forHowLong > 0 then
			self.enableFadeAfter = self:ScheduleTimer("EnableFade", forHowLong)
		end
	end
end

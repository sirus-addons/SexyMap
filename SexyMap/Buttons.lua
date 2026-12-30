local parent = SexyMap
local modName = "Buttons"
local mod = SexyMap:NewModule(modName, "AceTimer-3.0", "AceHook-3.0", "AceEvent-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale("SexyMap")
local Shape
local db

local buttons
local active = {}
local ignoreButtons = {
	MinimapPing = true, MinimapZoneTextButton = true, MiniMapTrackingButton = true,
	MiniMapWorldMapButton = true, MiniMapRecordingButton = true, MiniMapVoiceChatFrame = true,
	MinimapToggleButton = true, MiniMapBattlefieldFrame = true, MiniMapLFGFrame = true,
	MiniMapTracking = true, MiniMapInstanceDifficulty = true, MiniMapMailFrame = true,
	TimeManagerClockButton = true, GameTimeFrame = true, MinimapZoomIn = true, MinimapZoomOut = true,
}

local function canManage(frame)
	return frame and frame.HasScript and not (frame.IsForbidden and frame:IsForbidden()) and not frame:IsProtected()
end

local function buttonKey(name)
	local key = name:gsub(" ", "_")
	if key == "dragPositions" or key == "radius" or key == "allowDragging" or key == "lockDragging" or key == "controlVisibility" then
		return "button_" .. key
	end
	return key
end

local options = {
	type = "group",
	name = modName,
	childGroups = "tab",
	args = {
		custom = {
			type = "group",
			name = L["Addon Buttons"],
			disabled = function()
				return not db.controlVisibility
			end,
			args = {},
			order = 2
		},
		stock = {
			type = "group",
			disabled = function()
				return not db.controlVisibility
			end,
			name = L["Standard Buttons"],
			args = {},
			order = 1
		},
		-- capture = {
			-- type = "execute",
			-- func = mod.CaptureButtons,
			-- name = L["Capture New Buttons"]
		-- },
		lockDragging = {
			type = "toggle",
			name = L["Lock Button Dragging"],
			width = "full",
			order = 101,
			disabled = function()
				return not db.allowDragging
			end,
			get = function()
				return db.lockDragging
			end,
			set = function(info, v)
				db.lockDragging = v
				if v then mod:ReleaseDrag() end
			end		
		},
		enableDragging = {
			type = "toggle",
			name = L["Let SexyMap handle button dragging"],
			desc = L["Allow SexyMap to assume drag ownership for buttons attached to the minimap. Turn this off if you have another mod that you want to use to position your minimap buttons."],
			width = "full",
			order = 102,
			get = function()
				return db.allowDragging
			end,
			set = function(info, v)
				db.allowDragging = v
				if v then
					mod:MakeMovables()
				else
					mod:ReleaseMovables()
				end
			end
		},
		controlVisibility = {
			type = "toggle",
			name = L["Let SexyMap control button visibility"],
			desc = L["Turn this off if you want another mod to handle which buttons are visible on the minimap."],
			width = "full",
			order = 103,
			get = function()
				return db.controlVisibility
			end,
			set = function(info, v)
				db.controlVisibility = v
				mod:Update()
			end		
		},		
		dragRadius = {
			type = "range",
			name = L["Drag Radius"],
			min = -30,
			max = 100,
			step = 1,
			bigStep = 1,
			order = 104,
			disabled = function()
				return not db.allowDragging
			end,
			get = function()
				return db.radius
			end,
			set = function(info, v)
				db.radius = v
				parent:DisableFade(1.5)
				mod:UpdateDraggables()
			end
		}
	}
}

local defaults = {
	profile = {
		radius = 2,
		dragPositions = {},
		allowDragging = true,
		controlVisibility = true
	}
}

do
	local translations = {
		calendar 	= L["Calendar"],
		worldmap 	= L["Map Button"],
		tracking 	= L["Tracking Button"],
		zoom 		= L["Zoom Buttons"],
		mapclock 	= L["Clock"],
		close 		= L["Close button"],
		direction	= L["Compass labels"],
		mail		= L["New mail indicator"],
		voice		= L["Voice chat"],
		pvp			= L["Battlegrounds icon"],
		lfg			= L["Dungeon finder icon"],
		difficulty  = L["Dungeon difficulty"]
	}
	
	buttons = {
		calendar = {"GameTimeFrame", override = function()
			return (CalendarGetNumPendingInvites() or 0) > 0
		end, overrideEvents = {"CALENDAR_UPDATE_PENDING_INVITES", "PLAYER_ENTERING_WORLD"}},
		tracking = {"MiniMapTrackingButton"},
		zoom = {"MinimapZoomIn", "MinimapZoomOut"},
		mapclock = {"TimeManagerClockButton"},
		mail = {"MiniMapMailFrame"},
		difficulty = {"MiniMapInstanceDifficulty"}
	}

	local hideValues = {
		["always"] = L["Always"],
		["never"] = L["Never"],
		["hover"] = L["On hover"]	
	}

	local function hideGet(info, v)		
		local key = buttonKey(info[#info])
		return v == (db[key] and db[key].hide or "hover")
	end
	
	local function hideSet(info, v)
		local key = buttonKey(info[#info])
		db[key] = db[key] or {}
		db[key].hide = v
		mod:Update()
	end

	function mod:addButtonOptions(k, v)
		local key = buttonKey(k)
		local p
		if v and v.custom then
			p = options.args.custom.args
		else
			p = options.args.stock.args
		end
		p[key] = p[key] or {
			type = "multiselect",
			name = ("Show %s..."):format(translations[k] or k),
			values = hideValues,
			get = hideGet,
			set = hideSet
		}
	end	
end

function mod:OnInitialize()
	self.db = parent.db:RegisterNamespace(modName, defaults)
	db = self.db.profile
	parent:RegisterModuleOptions(modName, options, modName)
end

local moving, pressed, pressX, pressY
local dragFrame = CreateFrame("Frame", nil, UIParent)

local function getAngle(x, y)
	local mx, my = Minimap:GetCenter()
	if not (x and y and mx and my) then return end
	local scale = Minimap:GetEffectiveScale()
	local dx, dy = x / scale - mx, y / scale - my
	if dx == 0 and dy == 0 then return end
	return math.deg(math.atan2(dy, dx))
end

local function rememberPoints(entry)
	local frame = entry.frame
	entry.points = {}
	for i = 1, frame:GetNumPoints() do
		entry.points[i] = {frame:GetPoint(i)}
	end
end

local function setPosition(entry, angle)
	local frame = entry.frame
	if not angle or not canManage(frame) or InCombatLockdown() then return end
	if not entry.points then
		rememberPoints(entry)
		entry.ignoreInLayout = frame.ignoreInLayout
		frame.ignoreInLayout = true
	end
	local radius = (Minimap:GetWidth() / 2 + db.radius) * Minimap:GetEffectiveScale() / frame:GetEffectiveScale()
	local x, y = Shape:GetPosition(angle, radius)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function releaseIcon(entry)
	if not entry or not entry.custom then return end
	local handle = entry.handle
	if not canManage(handle) or not handle.isMouseDown then return end
	local name = entry.name:match("^LibDBIcon10_(.+)$")
	local icons = name and LibStub("LibDBIcon-1.0", true)
	if icons and type(icons.GetMinimapButton) == "function" and icons:GetMinimapButton(name) == handle
		and handle.icon and type(handle.icon.UpdateCoord) == "function" then
		handle.isMouseDown = false
		handle.icon:UpdateCoord()
	end
end

function mod:ReleaseDrag()
	if not moving and not pressed then return end
	local changed = moving and moving.custom
	releaseIcon(moving or pressed)
	if moving then parent:EnableFade() end
	moving, pressed = nil, nil
	dragFrame:SetScript("OnUpdate", nil)
	if changed and self.icons then self:UpdateDraggables() end
end

local function updatePosition()
	if not moving or InCombatLockdown() or db.lockDragging or not db.allowDragging or (moving.manual and not IsMouseButtonDown("LeftButton")) then
		mod:ReleaseDrag()
		return
	end
	local angle = getAngle(GetCursorPosition())
	if angle then
		db.dragPositions[moving.name] = angle
		setPosition(moving, angle)
	end
end

local function canDrag()
	return db.allowDragging and not db.lockDragging and not InCombatLockdown()
		and not (EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive())
end

local function start(handle, button, ...)
	if button and button ~= "LeftButton" then
		local entry = active[handle]
		if entry and entry.custom then
			entry.otherDrag = true
			return mod.hooks[handle].OnDragStart(handle, button, ...)
		end
		return
	end
	if not canDrag() then return end
	pressed = nil
	moving = active[handle]
	if not moving then return end
	parent:DisableFade()
	dragFrame:SetScript("OnUpdate", updatePosition)
end

local function finish(handle)
	if moving == active[handle] or pressed == active[handle] then mod:ReleaseDrag() end
end

local function stop(handle, ...)
	local entry = active[handle]
	if entry and entry.otherDrag then
		entry.otherDrag = nil
		return mod.hooks[handle].OnDragStop(handle, ...)
	end
	if entry ~= moving and entry ~= pressed then releaseIcon(entry) end
	finish(handle)
end

local function checkPress()
	if not pressed or not IsMouseButtonDown("LeftButton") or not canDrag() then
		mod:ReleaseDrag()
		return
	end
	local x, y = GetCursorPosition()
	if (x - pressX)^2 + (y - pressY)^2 >= 16 then
		pressed.manual = true
		start(pressed.handle)
	end
end

local function press(handle, button)
	local entry = active[handle]
	if not entry or button ~= "LeftButton" then return end
	entry.manual = nil
	if not canDrag() then return end
	pressed = entry
	pressX, pressY = GetCursorPosition()
	dragFrame:SetScript("OnUpdate", checkPress)
end

local function click(handle, button, ...)
	local entry = active[handle]
	if entry and entry.manual and button == "LeftButton" then
		entry.manual = nil
		return
	end
	return mod.hooks[handle].OnClick(handle, button, ...)
end

local function releaseMovable(entry)
	local handle, frame = entry.handle, entry.frame
	if moving == entry or pressed == entry then mod:ReleaseDrag() end
	if entry.movable and canManage(handle) then
		mod:Unhook(handle, "OnDragStart")
		mod:Unhook(handle, "OnDragStop")
		if entry.custom then
			mod:Unhook(handle, "OnMouseDown")
			mod:Unhook(handle, "OnMouseUp")
			mod:Unhook(handle, "OnClick")
		else
			handle:RegisterForDrag()
		end
		entry.movable, entry.manual, entry.otherDrag = nil, nil, nil
	end
	if entry.points and canManage(frame) then
		local anchor, relative, target = frame:GetPoint(1)
		if anchor == "CENTER" and relative == Minimap and target == "CENTER" then
			frame:ClearAllPoints()
			for _, point in ipairs(entry.points) do frame:SetPoint(unpack(point, 1, 5)) end
		end
		frame.ignoreInLayout = entry.ignoreInLayout
		entry.points, entry.angle = nil, nil
	end
end

local function position(entry, adjusted)
	local angle = db.dragPositions[entry.name] or adjusted
	if not angle and entry.custom then
		local x, y = entry.frame:GetCenter()
		if x and y then
			local scale = entry.frame:GetEffectiveScale()
			entry.angle = entry.angle or getAngle(x * scale, y * scale)
		end
		angle = entry.angle
	end
	setPosition(entry, angle)
end

local function makeMovable(entry)
	local handle = entry.handle
	if entry.movable or not db.allowDragging or not handle:HasScript("OnDragStart") or not handle:HasScript("OnDragStop") then return end
	if entry.custom then
		if mod.waitingForButtons or handle:GetNumPoints() == 0 then return end
		mod:SecureHookScript(handle, "OnMouseDown", press)
		mod:SecureHookScript(handle, "OnMouseUp", finish)
		if handle:HasScript("OnClick") then mod:RawHookScript(handle, "OnClick", click) end
	else
		handle:RegisterForDrag("LeftButton")
	end
	mod:RawHookScript(handle, "OnDragStart", start)
	mod:RawHookScript(handle, "OnDragStop", stop)
	entry.movable = true
	if entry.custom then mod.layoutDirty = true end
	position(entry)
end

function mod:UpdateDraggables()
	if not db.allowDragging or InCombatLockdown() then return end
	local layout
	if self.icons then
		local overrides = {}
		for handle, entry in pairs(active) do
			if entry.custom and entry.movable then overrides[handle] = db.dragPositions[entry.name] or true end
		end
		local radius = (Minimap:GetWidth() / 2 + db.radius) * Minimap:GetEffectiveScale()
		layout = self.icons:GetButtonLayout(overrides, function(angle) return Shape:GetPosition(angle, radius) end)
	end
	for handle, entry in pairs(active) do
		if entry.movable then position(entry, layout and layout[handle]) end
	end
end

function mod:IconLayoutChanged(_, moved)
	if not db.allowDragging then return end
	for handle in pairs(moved) do
		local entry = active[handle]
		if entry and entry.points and canManage(handle) then rememberPoints(entry) end
	end
	self:UpdateDraggables()
end

function mod:HeaderChanged()
	if InCombatLockdown() then return end
	for _, entry in pairs(active) do
		if entry.points and (entry.key == "mail" or entry.key == "difficulty") then rememberPoints(entry) end
	end
	self:UpdateDraggables()
end

function mod:ReleaseMovables()
	self:ReleaseDrag()
	if InCombatLockdown() then return end
	for _, entry in pairs(active) do releaseMovable(entry) end
end

local function restoreVisibility(entry)
	if not entry.mode then return end
	local frame, handle = entry.frame, entry.handle
	if canManage(frame) then
		parent:UnregisterHoverButton(frame)
		frame:SetAlpha(entry.alpha)
	end
	if entry.mouse and canManage(handle) then handle:EnableMouse(true) end
	entry.mode, entry.mouse = nil, nil
end

local function setVisibility(entry)
	local handle, frame = entry.handle, entry.frame
	local setting = db[entry.key]
	local mode = db.controlVisibility and (setting and setting.hide or "hover") or nil
	if entry.mode == mode then return end
	restoreVisibility(entry)
	if not mode then return end
	entry.mode, entry.alpha = mode, frame:GetAlpha()
	if mode == "hover" then
		parent:RegisterHoverButton(frame)
		local group = buttons[entry.key]
		if group and group.override then
			parent:RegisterHoverOverride(frame, group.override, unpack(group.overrideEvents))
		end
	elseif mode == "never" then
		frame:SetAlpha(0)
		entry.mouse = handle:IsMouseEnabled()
		if entry.mouse then handle:EnableMouse(false) end
	else
		frame:SetAlpha(1)
	end
end

function mod:UpdateZoomButtons(source)
	if not EditModeManagerFrame or (source and not db.controlVisibility) then return end
	local mode = db.controlVisibility and (db.zoom and db.zoom.hide or "hover")
	local focus = GetMouseFocus()
	local show = mode == "always" or (mode == "hover" and parent.checkExit)
	if not mode then show = focus == Minimap or focus == MinimapZoomIn or focus == MinimapZoomOut end
	for _, name in ipairs(buttons.zoom) do
		local frame = _G[name]
		if canManage(frame) then
			if show then
				frame:Show()
			else
				frame:Hide()
			end
		end
	end
end

function mod:Update()
	if InCombatLockdown() then return end
	for _, entry in pairs(active) do setVisibility(entry) end
	self:UpdateZoomButtons()
end

local function capture(handle, key, custom)
	if not canManage(handle) or handle.sexyMapIgnore then return end
	local frame = key == "tracking" and MiniMapTracking or handle
	if not canManage(frame) then return end
	local entry = active[handle]
	if not entry then
		entry = {name = handle:GetName(), frame = frame, handle = handle, key = buttonKey(key), custom = custom}
		active[handle] = entry
		mod:addButtonOptions(key, entry)
		parent:HookAll(handle, "OnEnter")
		setVisibility(entry)
	end
	entry.seen = true
	makeMovable(entry)
end

local function captureChildren(...)
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if canManage(frame) then
			local name = frame:GetName()
			if name and not ignoreButtons[name] and not frame.sexyMapIgnore then
				local w, h = frame:GetWidth(), frame:GetHeight()
				local lower = name:lower()
				local icon = lower:find("^libdbicon") or lower:find("minimapbutton") or lower:find("minimapicon")
				if w >= 15 and w < 100 and h >= 15 and h < 100 and
					((icon and frame:IsMouseEnabled()) or (w > 25 and h > 25 and frame:IsObjectType("Button"))) then
					capture(frame, name, true)
				end
			end
		end
	end
end

function mod:MakeMovables()
	if InCombatLockdown() then return end
	if not self.icons then
		local icons = LibStub("LibDBIcon-1.0", true)
		if icons and icons.GetButtonLayout and icons.RegisterCallback then
			self.icons, self.layoutDirty = icons, true
			icons.RegisterCallback(self, "LibDBIcon_LayoutChanged", "IconLayoutChanged")
		end
	end
	for _, entry in pairs(active) do entry.seen = false end
	for key, names in pairs(buttons) do
		for _, name in ipairs(names) do capture(_G[name], key) end
	end
	captureChildren(Minimap:GetChildren())
	captureChildren(MinimapCluster:GetChildren())
	if MinimapBackdrop then captureChildren(MinimapBackdrop:GetChildren()) end
	if MinimapCluster.MinimapContainer then captureChildren(MinimapCluster.MinimapContainer:GetChildren()) end
	for handle, entry in pairs(active) do
		if not entry.seen then
			releaseMovable(entry)
			restoreVisibility(entry)
			if entry.custom then parent:Unhook(handle, "OnEnter") end
			if entry.custom and not (active[_G[entry.name]] and active[_G[entry.name]].seen) then
				options.args.custom.args[entry.key] = nil
			end
			active[handle] = nil
		end
	end
	if self.layoutDirty then
		self.layoutDirty = nil
		self:UpdateDraggables()
	end
end

function mod:OnEnable()
	db = self.db.profile
	Shape = parent:GetModule("Shapes")
	Shape.RegisterCallback(self, "SexyMap_ShapeChanged")
	if EditModeManagerFrame then
		self:SecureHookScript(Minimap, "OnEnter", "UpdateZoomButtons")
		self:SecureHookScript(Minimap, "OnLeave", "UpdateZoomButtons")
		self:SecureHook(MinimapCluster, "SetHeaderUnderneath", "HeaderChanged")
	end
	self:RegisterEvent("PLAYER_REGEN_DISABLED", "ReleaseDrag")
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "Refresh")
	self.waitingForButtons = true
	self.movableTimer = self:ScheduleRepeatingTimer("MakeMovables", 1)
	if IsPlayerInWorld and not IsPlayerInWorld() then
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
	else
		self:PLAYER_ENTERING_WORLD()
	end
	self:Refresh()
end

function mod:PLAYER_ENTERING_WORLD()
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	self.startTimer = self:ScheduleTimer("AttachButtons", 0.05)
end

function mod:AttachButtons()
	self.startTimer, self.waitingForButtons = nil, nil
	self:Refresh()
end

function mod:Refresh()
	self:MakeMovables()
	if not db.allowDragging then self:ReleaseMovables() end
	self:Update()
	self:UpdateDraggables()
end

function mod:OnDisable()
	if self.icons then self.icons.UnregisterCallback(self, "LibDBIcon_LayoutChanged") end
	self.icons, self.layoutDirty = nil, nil
	Shape.UnregisterCallback(self, "SexyMap_ShapeChanged")
	self:CancelTimer(self.movableTimer, true)
	if self.startTimer then self:CancelTimer(self.startTimer, true) end
	self.startTimer, self.waitingForButtons = nil, nil
	self:ReleaseMovables()
	for handle, entry in pairs(active) do
		restoreVisibility(entry)
		active[handle] = nil
	end
	wipe(options.args.custom.args)
end

function mod:SexyMap_ShapeChanged()
	parent:DisableFade(1)
	self:UpdateDraggables()
end

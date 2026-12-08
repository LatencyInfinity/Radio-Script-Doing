--==================================================
-- DEV RADIO
-- FULL CLIENT-SIDED LOCAL SCRIPT
-- DRAGGABLE HEADER + 8-DIRECTION RESIZABLE WINDOW
-- DIRECTIONAL CURSOR REPLACEMENT (^ / v / < / > / ◢)
-- CIRCULAR CHEVRON PREV/NEXT + CENTERED PLAY/PAUSE ICON
-- SEEKABLE TIMELINE + TRUE RESUME FROM PAUSE POSITION
-- 300% VOLUME BOOST (RED AT 200%+)
-- TOGGLEABLE + REBINDABLE KEY CONTROLS IN CONFIGS TAB
-- KEYBIND FILE + SESSION PERSISTENCE ACROSS RELOADS/REJOINS
-- LEFT NAV RAIL: RADIO / CONFIGS / CREDITS (PRESERVES UI DESIGN)
-- ON-SCREEN SEEK MOMENTUM HUD + MINI TIMELINE BAR
-- CLICK-OUTSIDE TO CLOSE SEARCH DROPDOWN
-- ASSETSERVICE:SEARCHAUDIOASYNC CATALOG + AUTOSEARCH + 200/SCROLL BATCHING
-- ALWAYS-ACTIVE CATALOG PAGING (NO PAUSE/UNPAUSE)
-- SPEED & PITCH CONFIG BUTTONS AT BOTTOM OF MENU
-- STAR FAVOURITES + EXECUTOR FILE SAVE/LOAD ACROSS REJOINS
-- SMOOTH OPEN/CLOSE DROPDOWN ANIMATION (ONLY ON OPEN/CLOSE, NOT WHILE TYPING)
-- BLINKING "|" SEARCH INDICATOR ON RIGHT BESIDE MAGNIFYING GLASS
-- NON-DESTRUCTIVE TAB SWITCHING + PLAYBACK QUEUE FOLLOW-ON
-- MICHROMA TRACK INDICATOR ABOVE PHONE HUD (SWITCHES & AUTOPLAY)
--==================================================

print("[DevRadio] Starting...")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local AssetService = game:GetService("AssetService")
local MarketplaceService = game:GetService("MarketplaceService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--==================================================
-- CLEANUP
--==================================================

UserInputService.MouseIconEnabled = true

local oldGui = playerGui:FindFirstChild("DevRadioScreenGui")
if oldGui then oldGui:Destroy() end

local oldSound = SoundService:FindFirstChild("DevRadioSound")
if oldSound then oldSound:Destroy() end

--==================================================
-- CONFIGURATION
--==================================================

local MAX_VISIBLE_ROWS = 200 -- Rate limit: max 200 audios loaded/rendered per scroll batch
local SEARCH_PAGE_SIZE = 50
local INITIAL_SEED_KEYWORD = "music"
local DEBOUNCE_SECONDS = 0.35
local MIN_WINDOW_WIDTH = 560
local MIN_WINDOW_HEIGHT = 650
local SIDEBAR_WIDTH = 126
local MAX_VOLUME = 3.0 -- 300% max volume
local VOLUME_STEP = 0.05 -- 5% per tap / repeat tick
local SEEK_STEP_SECONDS = 5 -- 5 seconds per seek tap / repeat tick

local MIN_SPEED = 0.50
local MAX_SPEED = 2.00
local SPEED_STEP = 0.05

local MIN_PITCH_SEMITONES = -12
local MAX_PITCH_SEMITONES = 12
local PITCH_STEP_SEMITONES = 1

local SAVE_FOLDER = "TeaVR_Radio"
local SAVE_FILE = SAVE_FOLDER .. "/favourites.json"
local KEYBINDS_SAVE_FILE = SAVE_FOLDER .. "/keybinds.json"
local GLOBAL_FALLBACK_KEY = "TeaVR_Radio_SavedFavourites_v1"
local KEYBINDS_FALLBACK_KEY = "TeaVR_Radio_SavedKeybinds_v1"

local defaultKeybinds = {
	prevTrack = Enum.KeyCode.Left,
	nextTrack = Enum.KeyCode.Right,
	volumeUp = Enum.KeyCode.Up,
	volumeDown = Enum.KeyCode.Down,
	togglePlay = Enum.KeyCode.P,
	seekBack = Enum.KeyCode.Comma,
	seekForward = Enum.KeyCode.Period,
	toggleMenu = Enum.KeyCode.N,
}

local keybinds = {
	prevTrack = defaultKeybinds.prevTrack,
	nextTrack = defaultKeybinds.nextTrack,
	volumeUp = defaultKeybinds.volumeUp,
	volumeDown = defaultKeybinds.volumeDown,
	togglePlay = defaultKeybinds.togglePlay,
	seekBack = defaultKeybinds.seekBack,
	seekForward = defaultKeybinds.seekForward,
	toggleMenu = defaultKeybinds.toggleMenu,
}

local listeningAction = nil

local audioLibrary = {}

local defaultFavourites = {
	{name = "Shiawase", artist = "Dion Timmer", id = "rbxassetid://5409360995"},
	{name = "Sevvend Clubstep", artist = "Favourite Songs", id = "rbxassetid://102334781149058"},
	{name = "Stalemate", artist = "KzX", id = "rbxassetid://99822006667169"},
	{name = "GD Gangster Rap", artist = "idk by who brooo", id = "rbxassetid://103193617601576"},
	{name = "Flow", artist = "Creo", id = "rbxassetid://138067100124118"},
}

local favouriteLibrary = {}

local seenAudioIds = {}
local playbackLibrary = favouriteLibrary
local playbackMode = "FAVOURITES"
local currentTrackIndex = 1
local currentTrack = nil

local isPlaying = false
local isPaused = false
local isShuffle = false
local isLoop = false
local isAutoplay = true
local isArrowControlsEnabled = false
local currentVolume = 0.75
local currentSpeed = 1.00
local currentPitchSemitones = 0
local menuVisible = true
local activePage = "RADIO"
local currentMode = "FAVOURITES"

-- SearchAudioAsync state
local catalogToken = 0
local currentPages = nil
local isFetchingCatalogPage = false
local isSearchPending = false
local activeSearchQuery = ""
local filteredCache = {}
local renderedRowCount = 0
local isRenderingBatch = false

local draggingVolume = false
local draggingTimeline = false
local draggingWindow = false
local windowDragStartMouse = Vector2.zero
local windowDragStartPos = Vector2.zero

--==================================================
-- EXECUTOR FAVOURITES & KEYBINDS SAVE / LOAD
--==================================================

local function normalizeTrackEntry(entry)
	if type(entry) ~= "table" then
		return nil
	end
	local rawId = tostring(entry.id or entry.Id or "")
	local numericId = rawId:match("%d+")
	if not numericId or numericId == "" then
		return nil
	end
	local cleanId = "rbxassetid://" .. numericId
	local title = tostring(entry.name or entry.Name or entry.Title or ("Audio " .. numericId))
	local artist = tostring(entry.artist or entry.Creator or "Roblox Audio")
	local duration = (type(entry.duration) == "number") and entry.duration
		or ((type(entry.Duration) == "number") and entry.Duration or nil)

	return {
		name = title,
		artist = artist,
		id = cleanId,
		duration = duration,
	}
end

local function hasExecutorFileIO()
	return type(writefile) == "function"
		and type(readfile) == "function"
		and type(isfile) == "function"
end

local function ensureExecutorFolder()
	if type(makefolder) == "function" and type(isfolder) == "function" then
		pcall(function()
			if not isfolder(SAVE_FOLDER) then
				makefolder(SAVE_FOLDER)
			end
		end)
	end
end

local function getGlobalEnvTable()
	if type(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and type(env) == "table" then
			return env
		end
	end
	return shared
end

local function saveFavouritesToStorage()
	local payload = {}
	for _, item in ipairs(favouriteLibrary) do
		local clean = normalizeTrackEntry(item)
		if clean then
			table.insert(payload, {
				name = clean.name,
				artist = clean.artist,
				id = clean.id,
				duration = clean.duration,
			})
		end
	end

	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(payload)
	end)
	if not ok or type(encoded) ~= "string" then
		return
	end

	local envTable = getGlobalEnvTable()
	if envTable then
		envTable[GLOBAL_FALLBACK_KEY] = encoded
	end

	if hasExecutorFileIO() then
		ensureExecutorFolder()
		pcall(function()
			writefile(SAVE_FILE, encoded)
		end)
	end
end

local function loadFavouritesFromStorage()
	local rawJson = nil

	if hasExecutorFileIO() then
		local existsOk, exists = pcall(function()
			return isfile(SAVE_FILE)
		end)
		if existsOk and exists then
			local readOk, content = pcall(function()
				return readfile(SAVE_FILE)
			end)
			if readOk and type(content) == "string" and content ~= "" then
				rawJson = content
			end
		end
	end

	if not rawJson then
		local envTable = getGlobalEnvTable()
		if envTable and type(envTable[GLOBAL_FALLBACK_KEY]) == "string" and envTable[GLOBAL_FALLBACK_KEY] ~= "" then
			rawJson = envTable[GLOBAL_FALLBACK_KEY]
		end
	end

	table.clear(favouriteLibrary)

	if rawJson then
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(rawJson)
		end)
		if ok and type(decoded) == "table" then
			local seenFavs = {}
			for _, entry in ipairs(decoded) do
				local clean = normalizeTrackEntry(entry)
				if clean and not seenFavs[clean.id] then
					seenFavs[clean.id] = true
					table.insert(favouriteLibrary, clean)
				end
			end
			return
		end
	end

	-- First-time run fallback: seed with default favourites and write file
	for _, entry in ipairs(defaultFavourites) do
		local clean = normalizeTrackEntry(entry)
		if clean then
			table.insert(favouriteLibrary, clean)
		end
	end
	saveFavouritesToStorage()
end

local function resolveSavedKeyCode(savedValue, fallbackKeyCode)
	if typeof(savedValue) == "EnumItem" and savedValue.EnumType == Enum.KeyCode then
		return savedValue
	end
	if type(savedValue) == "string" and savedValue ~= "" then
		local cleanName = savedValue:match("^Enum%.KeyCode%.(.+)$") or savedValue
		local ok, enumItem = pcall(function()
			return Enum.KeyCode:FromName(cleanName)
		end)
		if ok and typeof(enumItem) == "EnumItem" then
			return enumItem
		end
	end
	return fallbackKeyCode
end

local function saveKeybindsToStorage()
	local payload = {}
	for actionName, defaultKey in pairs(defaultKeybinds) do
		local activeKey = resolveSavedKeyCode(keybinds[actionName], defaultKey)
		payload[actionName] = activeKey.Name
	end

	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(payload)
	end)
	if not ok or type(encoded) ~= "string" then
		return
	end

	local envTable = getGlobalEnvTable()
	if envTable then
		envTable[KEYBINDS_FALLBACK_KEY] = encoded
	end

	if hasExecutorFileIO() then
		ensureExecutorFolder()
		pcall(function()
			writefile(KEYBINDS_SAVE_FILE, encoded)
		end)
	end
end

local function loadKeybindsFromStorage()
	for actionName, defaultKey in pairs(defaultKeybinds) do
		keybinds[actionName] = defaultKey
	end

	local rawJson = nil

	if hasExecutorFileIO() then
		local existsOk, exists = pcall(function()
			return isfile(KEYBINDS_SAVE_FILE)
		end)
		if existsOk and exists then
			local readOk, content = pcall(function()
				return readfile(KEYBINDS_SAVE_FILE)
			end)
			if readOk and type(content) == "string" and content ~= "" then
				rawJson = content
			end
		end
	end

	if not rawJson then
		local envTable = getGlobalEnvTable()
		if envTable and type(envTable[KEYBINDS_FALLBACK_KEY]) == "string" and envTable[KEYBINDS_FALLBACK_KEY] ~= "" then
			rawJson = envTable[KEYBINDS_FALLBACK_KEY]
		end
	end

	if rawJson then
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(rawJson)
		end)
		if ok and type(decoded) == "table" then
			for actionName, defaultKey in pairs(defaultKeybinds) do
				keybinds[actionName] = resolveSavedKeyCode(decoded[actionName], defaultKey)
			end
			return
		end
	end

	saveKeybindsToStorage()
end

local function isTrackInFavourites(trackId)
	local cleanId = tostring(trackId or "")
	for _, item in ipairs(favouriteLibrary) do
		if tostring(item.id) == cleanId then
			return true
		end
	end
	return false
end

--==================================================
-- SOUND & AUDIO EFFECTS
--==================================================

local soundObject = Instance.new("Sound")
soundObject.Name = "DevRadioSound"
soundObject.Volume = currentVolume
soundObject.PlaybackSpeed = currentSpeed
soundObject.Looped = false
soundObject.Parent = SoundService

local pitchShiftEffect = Instance.new("PitchShiftSoundEffect")
pitchShiftEffect.Name = "DevRadioPitchShift"
pitchShiftEffect.Octave = 1
pitchShiftEffect.Enabled = true
pitchShiftEffect.Parent = soundObject

--==================================================
-- GUI HELPERS
--==================================================

local function create(className, properties, parent)
	local object = Instance.new(className)

	for property, value in pairs(properties) do
		object[property] = value
	end

	object.Parent = parent
	return object
end

local function corner(parent, radius)
	create("UICorner", {
		CornerRadius = UDim.new(0, radius)
	}, parent)
end

local function stroke(parent, color, thickness)
	create("UIStroke", {
		Color = color,
		Thickness = thickness
	}, parent)
end

local WHITE = Color3.fromRGB(240, 240, 240)
local GREY = Color3.fromRGB(140, 140, 140)
local DARK = Color3.fromRGB(13, 15, 13)
local PANEL = Color3.fromRGB(20, 23, 20)
local GREEN = Color3.fromRGB(50, 220, 100)
local AMBER = Color3.fromRGB(220, 150, 40)
local RED = Color3.fromRGB(235, 65, 65)
local GOLD = Color3.fromRGB(250, 204, 21)

local function formatKeyCodeLabel(keyCode)
	if typeof(keyCode) ~= "EnumItem" then
		return "NONE"
	end
	local name = keyCode.Name
	local specialNames = {
		Left = "←",
		Right = "→",
		Up = "↑",
		Down = "↓",
		Comma = ",",
		Period = ".",
		Slash = "/",
		BackSlash = "\\",
		Semicolon = ";",
		Quote = "'",
		LeftBracket = "[",
		RightBracket = "]",
		Minus = "-",
		Equals = "=",
		Space = "SPACE",
		Return = "ENTER",
		BackSpace = "BACKSPACE",
		LeftShift = "L-SHIFT",
		RightShift = "R-SHIFT",
		LeftControl = "L-CTRL",
		RightControl = "R-CTRL",
		LeftAlt = "L-ALT",
		RightAlt = "R-ALT",
	}
	return specialNames[name] or string.upper(name)
end

--==================================================
-- SCREEN GUI
--==================================================

local screenGui = create("ScreenGui", {
	Name = "DevRadioScreenGui",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 999999
}, playerGui)

local mainFrame = create("Frame", {
	Name = "MainFrame",
	Size = UDim2.new(0, 740, 0, 790),
	Position = UDim2.new(0.5, -370, 0.5, -395),
	BackgroundColor3 = DARK,
	BorderSizePixel = 0,
	Active = true,
	Draggable = false
}, screenGui)

corner(mainFrame, 12)
stroke(mainFrame, Color3.fromRGB(35, 40, 35), 1)

--==================================================
-- LEFT NAVIGATION RAIL (RADIO / CONFIGS / CREDITS)
--==================================================

local sideNavFrame = create("Frame", {
	Name = "SideNavFrame",
	Size = UDim2.new(0, SIDEBAR_WIDTH, 1, 0),
	Position = UDim2.new(0, 0, 0, 0),
	BackgroundColor3 = Color3.fromRGB(16, 19, 16),
	BorderSizePixel = 0,
	ZIndex = 12
}, mainFrame)
corner(sideNavFrame, 12)

-- Square off right edge of left rail so it blends seamlessly into mainFrame
create("Frame", {
	Size = UDim2.new(0, 12, 1, 0),
	Position = UDim2.new(1, -12, 0, 0),
	BackgroundColor3 = Color3.fromRGB(16, 19, 16),
	BorderSizePixel = 0,
	ZIndex = 12
}, sideNavFrame)

-- Subtle vertical divider line between left rail and content area
create("Frame", {
	Size = UDim2.new(0, 1, 1, -24),
	Position = UDim2.new(1, 0, 0, 12),
	BackgroundColor3 = Color3.fromRGB(32, 37, 32),
	BorderSizePixel = 0,
	ZIndex = 13
}, sideNavFrame)

create("TextLabel", {
	Size = UDim2.new(1, -16, 0, 20),
	Position = UDim2.new(0, 14, 0, 20),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "PAGES",
	TextColor3 = Color3.fromRGB(105, 112, 105),
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 14
}, sideNavFrame)

local navButtons = {}
local setActivePage = nil

local function createNavTabButton(tabId, labelText, iconText, yOffset)
	local btn = create("TextButton", {
		Name = "NavTab_" .. tabId,
		Size = UDim2.new(1, -10, 0, 38),
		Position = UDim2.new(0, 5, 0, yOffset),
		BackgroundColor3 = Color3.fromRGB(24, 28, 24),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 14
	}, sideNavFrame)
	corner(btn, 6)

	local accentBar = create("Frame", {
		Name = "AccentBar",
		Size = UDim2.new(0, 3, 0.65, 0),
		Position = UDim2.new(0, 2, 0.175, 0),
		BackgroundColor3 = GREEN,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 15
	}, btn)
	corner(accentBar, 2)

	local iconLabel = create("TextLabel", {
		Size = UDim2.new(0, 22, 1, 0),
		Position = UDim2.new(0, 10, 0, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = iconText,
		TextColor3 = GREY,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 15
	}, btn)

	local textLabel = create("TextLabel", {
		Size = UDim2.new(1, -38, 1, 0),
		Position = UDim2.new(0, 34, 0, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = labelText,
		TextColor3 = GREY,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 15
	}, btn)

	navButtons[tabId] = {
		button = btn,
		accent = accentBar,
		icon = iconLabel,
		label = textLabel,
	}

	btn.MouseButton1Click:Connect(function()
		if setActivePage then
			setActivePage(tabId)
		end
	end)

	return btn
end

createNavTabButton("RADIO", "RADIO", "♪", 48)
createNavTabButton("CONFIGS", "CONFIGS", "⚙", 92)
createNavTabButton("CREDITS", "CREDITS", "★", 136)

--==================================================
-- INNER CONTENT CONTAINER (RIGHT OF LEFT RAIL)
--==================================================

local contentFrame = create("Frame", {
	Name = "ContentFrame",
	Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, 0),
	Position = UDim2.new(0, SIDEBAR_WIDTH, 0, 0),
	BackgroundTransparency = 1
}, mainFrame)

create("UIPadding", {
	PaddingTop = UDim.new(0, 24),
	PaddingBottom = UDim.new(0, 24),
	PaddingLeft = UDim.new(0, 24),
	PaddingRight = UDim.new(0, 28)
}, contentFrame)

create("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 16)
}, contentFrame)

-- Subtle bottom-right resize grip indicator
create("TextLabel", {
	Name = "ResizeGrip",
	Size = UDim2.new(0, 16, 0, 16),
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -4, 1, -2),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "◢",
	TextColor3 = Color3.fromRGB(70, 75, 70),
	TextSize = 11,
	ZIndex = 45
}, mainFrame)

-- True cursor replacement icon (replaces OS mouse pointer on edges/corners)
local customCursor = create("TextLabel", {
	Name = "CustomResizeCursor",
	Size = UDim2.new(0, 24, 0, 24),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = ">",
	TextColor3 = WHITE,
	TextStrokeColor3 = Color3.fromRGB(10, 12, 10),
	TextStrokeTransparency = 0,
	TextSize = 16,
	Visible = false,
	ZIndex = 100
}, screenGui)

--==================================================
-- PHONE-STYLE FLOATING VOLUME HUD (FAR-LEFT EDGE MIDDLE)
--==================================================

local phoneVolHud = create("CanvasGroup", {
	Name = "PhoneVolumeHUD",
	Size = UDim2.new(0, 56, 0, 215),
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 6, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(16, 18, 16),
	GroupTransparency = 1,
	Visible = false,
	ZIndex = 90
}, screenGui)

corner(phoneVolHud, 20)
stroke(phoneVolHud, Color3.fromRGB(45, 52, 45), 1.5)

local phoneVolIcon = create("TextLabel", {
	Name = "VolIcon",
	Size = UDim2.new(1, 0, 0, 28),
	Position = UDim2.new(0, 0, 0, 8),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "🔊",
	TextColor3 = WHITE,
	TextSize = 15,
	ZIndex = 91
}, phoneVolHud)

local phoneTrackBg = create("Frame", {
	Name = "PhoneTrackBg",
	Size = UDim2.new(0, 14, 0, 134),
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 40),
	BackgroundColor3 = Color3.fromRGB(35, 40, 35),
	BorderSizePixel = 0,
	ClipsDescendants = true,
	ZIndex = 91
}, phoneVolHud)

corner(phoneTrackBg, 7)

local phoneTrackFill = create("Frame", {
	Name = "PhoneTrackFill",
	Size = UDim2.new(1, 0, currentVolume / MAX_VOLUME, 0),
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 92
}, phoneTrackBg)

corner(phoneTrackFill, 7)

create("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1 - (1 / MAX_VOLUME), 0),
	BackgroundColor3 = Color3.fromRGB(90, 95, 90),
	BorderSizePixel = 0,
	ZIndex = 93
}, phoneTrackBg)

create("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1 - (2 / MAX_VOLUME), 0),
	BackgroundColor3 = Color3.fromRGB(90, 95, 90),
	BorderSizePixel = 0,
	ZIndex = 93
}, phoneTrackBg)

local phoneVolPctLabel = create("TextLabel", {
	Name = "PhonePctLabel",
	Size = UDim2.new(1, -6, 0, 24),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -8),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "75%",
	TextColor3 = WHITE,
	TextSize = 12,
	ZIndex = 91
}, phoneVolHud)

local hudFadeToken = 0
local hudTween = nil

local function showPhoneVolumeHud()
	hudFadeToken += 1
	local currentToken = hudFadeToken

	if hudTween then
		hudTween:Cancel()
	end

	phoneVolHud.Visible = true
	hudTween = TweenService:Create(
		phoneVolHud,
		TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ GroupTransparency = 0.06 }
	)
	hudTween:Play()

	task.delay(1.5, function()
		if hudFadeToken ~= currentToken then
			return
		end
		hudTween = TweenService:Create(
			phoneVolHud,
			TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ GroupTransparency = 1 }
		)
		hudTween:Play()
		hudTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and hudFadeToken == currentToken then
				phoneVolHud.Visible = false
			end
		end)
	end)
end

--==================================================
-- MICHROMA SONG INDICATOR (ABOVE PHONE HUD ON LEFT)
--==================================================

local songToastGroup = create("CanvasGroup", {
	Name = "SongSwitchToast",
	Size = UDim2.new(0, 320, 0, 32),
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 6, 0.5, -116),
	BackgroundColor3 = Color3.fromRGB(16, 18, 16),
	GroupTransparency = 1,
	Visible = false,
	ZIndex = 120
}, screenGui)

corner(songToastGroup, 10)
stroke(songToastGroup, Color3.fromRGB(45, 52, 45), 1.5)

local songToastLabel = create("TextLabel", {
	Name = "SongToastLabel",
	Size = UDim2.new(1, -16, 1, 0),
	Position = UDim2.new(0, 8, 0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.Michroma,
	Text = "",
	TextColor3 = WHITE,
	TextStrokeColor3 = Color3.fromRGB(10, 12, 10),
	TextStrokeTransparency = 0,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Center,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 121
}, songToastGroup)

local songToastToken = 0
local songToastTween = nil

local function showSongToast(songName)
	songToastToken += 1
	local currentToken = songToastToken

	if songToastTween then
		songToastTween:Cancel()
	end

	songToastLabel.Text = "♪ " .. tostring(songName)
	songToastGroup.Visible = true
	songToastTween = TweenService:Create(
		songToastGroup,
		TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ GroupTransparency = 0.06 }
	)
	songToastTween:Play()

	task.delay(1.5, function()
		if songToastToken ~= currentToken then
			return
		end
		songToastTween = TweenService:Create(
			songToastGroup,
			TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ GroupTransparency = 1 }
		)
		songToastTween:Play()
		songToastTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and songToastToken == currentToken then
				songToastGroup.Visible = false
			end
		end)
	end)
end

--==================================================
-- ON-SCREEN SEEK MOMENTUM HUD + MINI TIMELINE BAR
--==================================================

local seekHudGroup = create("CanvasGroup", {
	Name = "SeekMomentumHUD",
	Size = UDim2.new(0, 180, 0, 48),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.84, 0),
	BackgroundColor3 = Color3.fromRGB(16, 18, 16),
	GroupTransparency = 1,
	Visible = false,
	ZIndex = 125
}, screenGui)

corner(seekHudGroup, 16)
stroke(seekHudGroup, Color3.fromRGB(45, 52, 45), 1.5)

local seekHudLabel = create("TextLabel", {
	Name = "SeekHudLabel",
	Size = UDim2.new(1, -16, 0, 22),
	Position = UDim2.new(0, 8, 0, 6),
	BackgroundTransparency = 1,
	Font = Enum.Font.Michroma,
	Text = "+5s  ▶▶",
	TextColor3 = WHITE,
	TextStrokeColor3 = Color3.fromRGB(10, 12, 10),
	TextStrokeTransparency = 0,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	ZIndex = 126
}, seekHudGroup)

local seekMiniTrackBg = create("Frame", {
	Name = "SeekMiniTrackBg",
	Size = UDim2.new(1, -28, 0, 4),
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 33),
	BackgroundColor3 = Color3.fromRGB(45, 45, 45),
	BorderSizePixel = 0,
	ZIndex = 126
}, seekHudGroup)
corner(seekMiniTrackBg, 2)

local seekMiniTrackFill = create("Frame", {
	Name = "SeekMiniTrackFill",
	Size = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 127
}, seekMiniTrackBg)
corner(seekMiniTrackFill, 2)

local seekMiniKnob = create("Frame", {
	Name = "SeekMiniKnob",
	Size = UDim2.new(0, 8, 0, 8),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0, 0, 0.5, 0),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 128
}, seekMiniTrackBg)
corner(seekMiniKnob, 4)

local accumulatedSeekSeconds = 0
local seekHudToken = 0
local seekHudTween = nil

local function updateSeekMiniSlider()
	local progress = 0
	if soundObject.TimeLength > 0 then
		progress = math.clamp(soundObject.TimePosition / soundObject.TimeLength, 0, 1)
	end
	seekMiniTrackFill.Size = UDim2.new(progress, 0, 1, 0)
	seekMiniKnob.Position = UDim2.new(progress, 0, 0.5, 0)
end

local function showSeekHud(totalSeconds)
	seekHudToken += 1
	local currentToken = seekHudToken

	if seekHudTween then
		seekHudTween:Cancel()
	end

	if totalSeconds >= 0 then
		seekHudLabel.Text = string.format("+%ds  ▶▶", totalSeconds)
	else
		seekHudLabel.Text = string.format("◀◀  %ds", totalSeconds)
	end
	updateSeekMiniSlider()

	seekHudGroup.Visible = true
	seekHudTween = TweenService:Create(
		seekHudGroup,
		TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ GroupTransparency = 0.06 }
	)
	seekHudTween:Play()

	task.delay(1.0, function()
		if seekHudToken ~= currentToken then
			return
		end
		seekHudTween = TweenService:Create(
			seekHudGroup,
			TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ GroupTransparency = 1 }
		)
		seekHudTween:Play()
		seekHudTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and seekHudToken == currentToken then
				seekHudGroup.Visible = false
				accumulatedSeekSeconds = 0
			end
		end)
	end)
end

--==================================================
-- HEADER (DRAGGABLE TITLE BAR)
--==================================================

local header = create("Frame", {
	Name = "HeaderDragBar",
	Size = UDim2.new(1, 0, 0, 30),
	BackgroundTransparency = 1,
	Active = true,
	LayoutOrder = 1
}, contentFrame)

local headerTitleLabel = create("TextLabel", {
	Size = UDim2.new(1, -90, 1, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "<>  TeaVR's Radio",
	TextColor3 = WHITE,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left
}, header)

local readyBadge = create("TextLabel", {
	Size = UDim2.new(0, 70, 0, 24),
	Position = UDim2.new(1, -70, 0.5, -12),
	BackgroundColor3 = Color3.fromRGB(15, 45, 25),
	Font = Enum.Font.GothamBold,
	Text = "READY",
	TextColor3 = GREEN,
	TextSize = 12
}, header)

corner(readyBadge, 6)

header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		draggingWindow = true
		windowDragStartMouse = Vector2.new(input.Position.X, input.Position.Y)
		windowDragStartPos = mainFrame.AbsolutePosition
	end
end)

--==================================================
-- RADIO PAGE SECTIONS (ORDER 2..6)
--==================================================

local nowPlaying = create("Frame", {
	Size = UDim2.new(1, 0, 0, 105),
	BackgroundTransparency = 1,
	LayoutOrder = 2
}, contentFrame)

create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "NOW PLAYING",
	TextColor3 = GREY,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left
}, nowPlaying)

local sourceLabel = create("TextLabel", {
	Size = UDim2.new(0, 150, 0, 18),
	Position = UDim2.new(1, -150, 0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "ROBLOX AUDIO",
	TextColor3 = GREY,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right
}, nowPlaying)

local trackTitle = create("TextLabel", {
	Name = "TrackTitle",
	Size = UDim2.new(1, 0, 0, 26),
	Position = UDim2.new(0, 0, 0, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "Select a track",
	TextColor3 = WHITE,
	TextSize = 20,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd
}, nowPlaying)

local trackSubtitle = create("TextLabel", {
	Name = "TrackSubtitle",
	Size = UDim2.new(1, 0, 0, 16),
	Position = UDim2.new(0, 0, 0, 44),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "Choose something from the library",
	TextColor3 = Color3.fromRGB(160, 160, 160),
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd
}, nowPlaying)

--==================================================
-- PLAYBACK CONTROLS (CIRCULAR CHEVRON < / > & CENTERED PLAY/PAUSE)
--==================================================

local controls = create("Frame", {
	Size = UDim2.new(1, 0, 0, 36),
	Position = UDim2.new(0, 0, 0, 68),
	BackgroundTransparency = 1
}, nowPlaying)

local function createChevronCircleButton(xPos, rotationDeg)
	local btn = create("TextButton", {
		Size = UDim2.new(0, 28, 0, 28),
		Position = UDim2.new(0, xPos, 0, 4),
		BackgroundColor3 = Color3.fromRGB(5, 6, 5),
		Text = "",
		AutoButtonColor = true
	}, controls)
	corner(btn, 14)
	stroke(btn, Color3.fromRGB(35, 40, 35), 1)

	local iconContainer = create("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Rotation = rotationDeg
	}, btn)

	local topArm = create("Frame", {
		Size = UDim2.new(0, 9, 0, 2.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.47, 0, 0.39, 0),
		Rotation = -45,
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0
	}, iconContainer)
	corner(topArm, 2)

	local bottomArm = create("Frame", {
		Size = UDim2.new(0, 9, 0, 2.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.47, 0, 0.61, 0),
		Rotation = 45,
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0
	}, iconContainer)
	corner(bottomArm, 2)

	return btn
end

local prevBtn = createChevronCircleButton(0, 0)

local playPauseBtn = create("TextButton", {
	Size = UDim2.new(0, 32, 0, 32),
	Position = UDim2.new(0, 36, 0, 2),
	BackgroundColor3 = WHITE,
	Text = "",
	AutoButtonColor = true
}, controls)
corner(playPauseBtn, 16)

local playIconLabel = create("TextLabel", {
	Name = "PlayIconLabel",
	Size = UDim2.new(1, 0, 1, 0),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 1.5, 0.45, -1),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "▶",
	TextColor3 = Color3.fromRGB(15, 15, 15),
	TextSize = 35,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	Visible = true
}, playPauseBtn)

local pauseIconGroup = create("Frame", {
	Name = "PauseIconGroup",
	Size = UDim2.new(0, 10, 0, 12),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	BackgroundTransparency = 1,
	Visible = false
}, playPauseBtn)

local leftPauseBar = create("Frame", {
	Size = UDim2.new(0, 3, 1, 0),
	Position = UDim2.new(0, 0, 0, 0),
	BackgroundColor3 = Color3.fromRGB(15, 15, 15),
	BorderSizePixel = 0
}, pauseIconGroup)
corner(leftPauseBar, 1)

local rightPauseBar = create("Frame", {
	Size = UDim2.new(0, 3, 1, 0),
	Position = UDim2.new(1, -3, 0, 0),
	BackgroundColor3 = Color3.fromRGB(15, 15, 15),
	BorderSizePixel = 0
}, pauseIconGroup)
corner(rightPauseBar, 1)

local nextBtn = createChevronCircleButton(76, 180)

--==================================================
-- SEEKABLE TIMELINE
--==================================================

local timelineBar = create("Frame", {
	Name = "TimelineBar",
	Size = UDim2.new(1, -140, 0, 6),
	Position = UDim2.new(0, 120, 0, 15),
	BackgroundColor3 = Color3.fromRGB(45, 45, 45),
	BorderSizePixel = 0,
	Active = true
}, controls)
corner(timelineBar, 6)

local timelineFill = create("Frame", {
	Name = "TimelineFill",
	Size = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	Active = false
}, timelineBar)
corner(timelineFill, 6)

local timelineKnob = create("Frame", {
	Name = "TimelineKnob",
	Size = UDim2.new(0, 12, 0, 12),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0, 0, 0.5, 0),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 3,
	Active = false
}, timelineBar)
corner(timelineKnob, 12)

local timeStart = create("TextLabel", {
	Size = UDim2.new(0, 40, 0, 14),
	Position = UDim2.new(0, 120, 0, 24),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "0:00",
	TextColor3 = GREY,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left
}, controls)

local timeEnd = create("TextLabel", {
	Size = UDim2.new(0, 40, 0, 14),
	Position = UDim2.new(1, -40, 0, 24),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "0:00",
	TextColor3 = GREY,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right
}, controls)

--==================================================
-- MUSIC LIBRARY
--==================================================

local librarySection = create("Frame", {
	Size = UDim2.new(1, 0, 0, 75),
	BackgroundTransparency = 1,
	LayoutOrder = 3,
	ZIndex = 10
}, contentFrame)

local libraryLabel = create("TextLabel", {
	Size = UDim2.new(1, -140, 0, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "MUSIC LIBRARY",
	TextColor3 = GREY,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd
}, librarySection)

local modeButton = create("TextButton", {
	Size = UDim2.new(0, 130, 0, 20),
	Position = UDim2.new(1, -130, 0, -2),
	BackgroundColor3 = Color3.fromRGB(25, 30, 25),
	Font = Enum.Font.GothamBold,
	Text = "FAVOURITES ▼",
	TextColor3 = GREEN,
	TextSize = 10
}, librarySection)
corner(modeButton, 5)

local searchBox = create("TextBox", {
	Name = "SearchBox",
	Size = UDim2.new(1, 0, 0, 36),
	Position = UDim2.new(0, 0, 0, 22),
	BackgroundColor3 = PANEL,
	Font = Enum.Font.Gotham,
	PlaceholderText = "Search songs, artists, or audio IDs...",
	PlaceholderColor3 = Color3.fromRGB(100, 100, 100),
	Text = "",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false
}, librarySection)
corner(searchBox, 6)

create("UIPadding", {
	PaddingLeft = UDim.new(0, 12),
	PaddingRight = UDim.new(0, 46)
}, searchBox)

local searchBlinkIndicator = create("TextLabel", {
	Name = "SearchBlinkIndicator",
	Size = UDim2.new(0, 12, 1, 0),
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, 20, 0.5, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "|",
	TextColor3 = GREEN,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	Visible = false,
	ZIndex = 15
}, searchBox)

local searchMagnifierIcon = create("TextLabel", {
	Name = "SearchMagnifierIcon",
	Size = UDim2.new(0, 20, 1, 0),
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, 36, 0.5, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "🔍",
	TextColor3 = GREY,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	ZIndex = 15
}, searchBox)

local targetSongListHeight = 185

local songList = create("ScrollingFrame", {
	Name = "SongList",
	Size = UDim2.new(1, 0, 0, 0),
	Position = UDim2.new(0, 0, 0, 62),
	BackgroundColor3 = Color3.fromRGB(18, 21, 18),
	BorderSizePixel = 0,
	ScrollBarThickness = 5,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ClipsDescendants = true,
	Visible = false,
	ZIndex = 20
}, librarySection)
corner(songList, 7)
stroke(songList, Color3.fromRGB(45, 50, 45), 1)

create("UIListLayout", {
	Padding = UDim.new(0, 3),
	SortOrder = Enum.SortOrder.LayoutOrder
}, songList)

create("UIPadding", {
	PaddingTop = UDim.new(0, 5),
	PaddingBottom = UDim.new(0, 5),
	PaddingLeft = UDim.new(0, 5),
	PaddingRight = UDim.new(0, 8)
}, songList)

local dropdownAnimTween = nil
local dropdownAnimToken = 0
local isDropdownOpen = false

local function setSongListOpen(shouldOpen, instant)
	local targetOpen = (shouldOpen == true)
	if isDropdownOpen == targetOpen and not instant then
		if targetOpen then
			songList.Visible = true
			songList.Size = UDim2.new(1, 0, 0, targetSongListHeight)
			songList.ScrollBarImageTransparency = 0
		end
		return
	end

	isDropdownOpen = targetOpen
	dropdownAnimToken += 1
	local token = dropdownAnimToken

	if dropdownAnimTween then
		dropdownAnimTween:Cancel()
		dropdownAnimTween = nil
	end

	if targetOpen then
		songList.Visible = true
		if instant then
			songList.Size = UDim2.new(1, 0, 0, targetSongListHeight)
			songList.ScrollBarImageTransparency = 0
			return
		end

		songList.Size = UDim2.new(1, 0, 0, 0)
		songList.ScrollBarImageTransparency = 1
		dropdownAnimTween = TweenService:Create(
			songList,
			TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{
				Size = UDim2.new(1, 0, 0, targetSongListHeight),
				ScrollBarImageTransparency = 0,
			}
		)
		dropdownAnimTween:Play()
	else
		if not songList.Visible then
			songList.Size = UDim2.new(1, 0, 0, 0)
			return
		end

		if instant then
			songList.Size = UDim2.new(1, 0, 0, 0)
			songList.Visible = false
			return
		end

		dropdownAnimTween = TweenService:Create(
			songList,
			TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
			{
				Size = UDim2.new(1, 0, 0, 0),
				ScrollBarImageTransparency = 1,
			}
		)
		dropdownAnimTween:Play()
		dropdownAnimTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and dropdownAnimToken == token then
				songList.Visible = false
			end
		end)
	end
end

--==================================================
-- VOLUME (0% - 300% BOOST, RED AT 200%+)
--==================================================

local volumeSection = create("Frame", {
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundTransparency = 1,
	LayoutOrder = 4
}, contentFrame)

create("TextLabel", {
	Size = UDim2.new(0, 140, 0, 20),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "Volume (up to 300%)",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left
}, volumeSection)

local volumeValLabel = create("TextLabel", {
	Size = UDim2.new(0, 60, 0, 20),
	Position = UDim2.new(1, -60, 0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "75%",
	TextColor3 = Color3.fromRGB(160, 160, 160),
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Right
}, volumeSection)

local volumeSliderBg = create("TextButton", {
	Size = UDim2.new(1, 0, 0, 6),
	Position = UDim2.new(0, 0, 0, 26),
	BackgroundColor3 = Color3.fromRGB(35, 40, 35),
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = ""
}, volumeSection)
corner(volumeSliderBg, 6)

local volumeSliderFill = create("Frame", {
	Size = UDim2.new(currentVolume / MAX_VOLUME, 0, 1, 0),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0
}, volumeSliderBg)
corner(volumeSliderFill, 6)

local volumeKnob = create("Frame", {
	Size = UDim2.new(0, 14, 0, 14),
	Position = UDim2.new(1, -7, 0.5, -7),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0
}, volumeSliderFill)
corner(volumeKnob, 7)

--==================================================
-- PLAYBACK SETTINGS
--==================================================

local settingsSection = create("Frame", {
	Name = "SettingsSection",
	Size = UDim2.new(1, 0, 0, 146),
	BackgroundTransparency = 1,
	LayoutOrder = 5
}, contentFrame)

local settingsHeaderContainer = create("Frame", {
	Size = UDim2.new(1, 0, 0, 20),
	BackgroundTransparency = 1
}, settingsSection)

create("TextLabel", {
	Size = UDim2.new(0, 150, 1, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "Playback settings",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left
}, settingsHeaderContainer)

local customBadge = create("TextLabel", {
	Size = UDim2.new(0, 60, 0, 20),
	Position = UDim2.new(1, -60, 0, 0),
	BackgroundColor3 = Color3.fromRGB(25, 30, 25),
	Font = Enum.Font.GothamBold,
	Text = "Custom",
	TextColor3 = Color3.fromRGB(200, 200, 200),
	TextSize = 11
}, settingsHeaderContainer)
corner(customBadge, 4)

local keyControlsRowLabel = nil

local function createToggleRow(name, defaultState, order, callback, isKeyRow)
	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 0, 26 * order + 6),
		BackgroundTransparency = 1
	}, settingsSection)

	local lbl = create("TextLabel", {
		Size = UDim2.new(1, -54, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = name,
		TextColor3 = Color3.fromRGB(200, 200, 200),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd
	}, row)

	if isKeyRow then
		keyControlsRowLabel = lbl
	end

	local state = defaultState
	local toggle = create("TextButton", {
		Size = UDim2.new(0, 44, 0, 20),
		Position = UDim2.new(1, -44, 0.5, -10),
		BackgroundColor3 = state and Color3.fromRGB(20, 60, 30) or Color3.fromRGB(35, 35, 35),
		Font = Enum.Font.GothamBold,
		Text = state and "ON" or "OFF",
		TextColor3 = state and GREEN or GREY,
		TextSize = 11
	}, row)
	corner(toggle, 10)

	toggle.MouseButton1Click:Connect(function()
		state = not state
		toggle.Text = state and "ON" or "OFF"
		toggle.TextColor3 = state and GREEN or GREY
		toggle.BackgroundColor3 = state and Color3.fromRGB(20, 60, 30) or Color3.fromRGB(35, 35, 35)
		callback(state)
	end)
end

createToggleRow("Autoplay", true, 1, function(value)
	isAutoplay = value
end, false)

createToggleRow("Shuffle", false, 2, function(value)
	isShuffle = value
end, false)

createToggleRow("Loop track", false, 3, function(value)
	isLoop = value
	soundObject.Looped = value
end, false)

createToggleRow("Key controls (configure in CONFIGS tab)", false, 4, function(value)
	isArrowControlsEnabled = value
end, true)

--==================================================
-- BOTTOM SPEED & PITCH CONFIG BUTTONS
--==================================================

local audioTuningSection = create("Frame", {
	Name = "AudioTuningSection",
	Size = UDim2.new(1, 0, 0, 74),
	BackgroundTransparency = 1,
	LayoutOrder = 6
}, contentFrame)

create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "Speed & Pitch",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left
}, audioTuningSection)

local function createStepperRow(labelText, yPos, onMinus, onPlus, onReset)
	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 0, yPos),
		BackgroundTransparency = 1
	}, audioTuningSection)

	create("TextLabel", {
		Size = UDim2.new(0, 110, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = labelText,
		TextColor3 = Color3.fromRGB(200, 200, 200),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left
	}, row)

	local minusBtn = create("TextButton", {
		Size = UDim2.new(0, 30, 0, 22),
		Position = UDim2.new(1, -154, 0.5, -11),
		BackgroundColor3 = PANEL,
		Font = Enum.Font.GothamBold,
		Text = "-",
		TextColor3 = WHITE,
		TextSize = 14
	}, row)
	corner(minusBtn, 5)
	stroke(minusBtn, Color3.fromRGB(45, 50, 45), 1)

	local valueBadge = create("TextButton", {
		Size = UDim2.new(0, 76, 0, 22),
		Position = UDim2.new(1, -120, 0.5, -11),
		BackgroundColor3 = Color3.fromRGB(25, 30, 25),
		Font = Enum.Font.GothamBold,
		Text = "",
		TextColor3 = WHITE,
		TextSize = 11
	}, row)
	corner(valueBadge, 5)
	stroke(valueBadge, Color3.fromRGB(45, 50, 45), 1)

	local plusBtn = create("TextButton", {
		Size = UDim2.new(0, 30, 0, 22),
		Position = UDim2.new(1, -40, 0.5, -11),
		BackgroundColor3 = PANEL,
		Font = Enum.Font.GothamBold,
		Text = "+",
		TextColor3 = WHITE,
		TextSize = 14
	}, row)
	corner(plusBtn, 5)
	stroke(plusBtn, Color3.fromRGB(45, 50, 45), 1)

	minusBtn.MouseButton1Click:Connect(onMinus)
	plusBtn.MouseButton1Click:Connect(onPlus)
	valueBadge.MouseButton1Click:Connect(onReset)

	return valueBadge
end

local speedValueLabel = nil
local pitchValueLabel = nil

local function applySongSpeed(newSpeed)
	currentSpeed = math.clamp(math.floor((newSpeed + 0.005) * 20) / 20, MIN_SPEED, MAX_SPEED)
	soundObject.PlaybackSpeed = currentSpeed
	if speedValueLabel then
		speedValueLabel.Text = string.format("%.2fx", currentSpeed)
		if math.abs(currentSpeed - 1.0) < 0.001 then
			speedValueLabel.TextColor3 = WHITE
		elseif currentSpeed > 1.0 then
			speedValueLabel.TextColor3 = GREEN
		else
			speedValueLabel.TextColor3 = AMBER
		end
	end
end

local function applySongPitch(newSemitones)
	currentPitchSemitones = math.clamp(math.floor(newSemitones + 0.5), MIN_PITCH_SEMITONES, MAX_PITCH_SEMITONES)
	pitchShiftEffect.Octave = 2 ^ (currentPitchSemitones / 12)
	if pitchValueLabel then
		if currentPitchSemitones > 0 then
			pitchValueLabel.Text = string.format("+%d st", currentPitchSemitones)
			pitchValueLabel.TextColor3 = GREEN
		elseif currentPitchSemitones < 0 then
			pitchValueLabel.Text = string.format("%d st", currentPitchSemitones)
			pitchValueLabel.TextColor3 = AMBER
		else
			pitchValueLabel.Text = "0 st"
			pitchValueLabel.TextColor3 = WHITE
		end
	end
end

speedValueLabel = createStepperRow(
	"Song speed",
	20,
	function()
		applySongSpeed(currentSpeed - SPEED_STEP)
	end,
	function()
		applySongSpeed(currentSpeed + SPEED_STEP)
	end,
	function()
		applySongSpeed(1.0)
	end
)

pitchValueLabel = createStepperRow(
	"Song pitch",
	48,
	function()
		applySongPitch(currentPitchSemitones - PITCH_STEP_SEMITONES)
	end,
	function()
		applySongPitch(currentPitchSemitones + PITCH_STEP_SEMITONES)
	end,
	function()
		applySongPitch(0)
	end
)

applySongSpeed(currentSpeed)
applySongPitch(currentPitchSemitones)

--==================================================
-- CONFIGS TAB (FULLY MAPPABLE KEYBINDS, ORDER 2)
--==================================================

local configsSection = create("Frame", {
	Name = "ConfigsSection",
	Size = UDim2.new(1, 0, 0, 560),
	BackgroundTransparency = 1,
	LayoutOrder = 2,
	Visible = false
}, contentFrame)

local configsHeaderRow = create("Frame", {
	Size = UDim2.new(1, 0, 0, 26),
	BackgroundTransparency = 1
}, configsSection)

create("TextLabel", {
	Size = UDim2.new(1, -120, 1, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "KEYBIND CONFIGURATIONS",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left
}, configsHeaderRow)

local resetKeybindsBtn = create("TextButton", {
	Size = UDim2.new(0, 110, 0, 24),
	Position = UDim2.new(1, -110, 0.5, -12),
	BackgroundColor3 = Color3.fromRGB(25, 30, 25),
	Font = Enum.Font.GothamBold,
	Text = "RESET DEFAULTS",
	TextColor3 = GREEN,
	TextSize = 10
}, configsHeaderRow)
corner(resetKeybindsBtn, 5)
stroke(resetKeybindsBtn, Color3.fromRGB(45, 50, 45), 1)

create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 20),
	Position = UDim2.new(0, 0, 0, 28),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "Click any key button and press a key to rebind (auto-saved). Enable Key controls on RADIO.",
	TextColor3 = GREY,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd
}, configsSection)

local keybindDefinitions = {
	{ action = "prevTrack", label = "Previous Track", detail = "Skips to previous song" },
	{ action = "nextTrack", label = "Next Track", detail = "Skips to next song" },
	{ action = "volumeUp", label = "Volume Up (Hold)", detail = "Raises volume up to 300%" },
	{ action = "volumeDown", label = "Volume Down (Hold)", detail = "Lowers volume down to 0%" },
	{ action = "togglePlay", label = "Play / Pause", detail = "Toggles playback state" },
	{ action = "seekBack", label = "Seek Backward 5s (Hold)", detail = "Rewinds timeline by 5s" },
	{ action = "seekForward", label = "Seek Forward 5s (Hold)", detail = "Advances timeline by 5s" },
	{ action = "toggleMenu", label = "Toggle Radio Menu", detail = "Shows or hides the window" },
}

local keybindButtons = {}

local function refreshKeybindButtons()
	for _, def in ipairs(keybindDefinitions) do
		local btn = keybindButtons[def.action]
		if btn then
			if listeningAction == def.action then
				btn.Text = "PRESS KEY..."
				btn.TextColor3 = AMBER
				btn.BackgroundColor3 = Color3.fromRGB(45, 36, 16)
			else
				btn.Text = formatKeyCodeLabel(keybinds[def.action])
				btn.TextColor3 = WHITE
				btn.BackgroundColor3 = Color3.fromRGB(25, 30, 25)
			end
		end
	end

	if keyControlsRowLabel then
		keyControlsRowLabel.Text = string.format(
			"Key controls (%s/%s Skip, %s/%s Vol, [%s] Pause, %s/%s ±5s)",
			formatKeyCodeLabel(keybinds.prevTrack),
			formatKeyCodeLabel(keybinds.nextTrack),
			formatKeyCodeLabel(keybinds.volumeUp),
			formatKeyCodeLabel(keybinds.volumeDown),
			formatKeyCodeLabel(keybinds.togglePlay),
			formatKeyCodeLabel(keybinds.seekBack),
			formatKeyCodeLabel(keybinds.seekForward)
		)
	end
end

for idx, def in ipairs(keybindDefinitions) do
	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 0, 56 + (idx - 1) * 50),
		BackgroundColor3 = PANEL,
		BorderSizePixel = 0
	}, configsSection)
	corner(row, 6)
	stroke(row, Color3.fromRGB(38, 44, 38), 1)

	create("TextLabel", {
		Size = UDim2.new(1, -136, 0, 20),
		Position = UDim2.new(0, 12, 0, 4),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = def.label,
		TextColor3 = WHITE,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left
	}, row)

	create("TextLabel", {
		Size = UDim2.new(1, -136, 0, 16),
		Position = UDim2.new(0, 12, 0, 22),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = def.detail,
		TextColor3 = GREY,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left
	}, row)

	local bindBtn = create("TextButton", {
		Size = UDim2.new(0, 112, 0, 28),
		Position = UDim2.new(1, -122, 0.5, -14),
		BackgroundColor3 = Color3.fromRGB(25, 30, 25),
		Font = Enum.Font.GothamBold,
		Text = formatKeyCodeLabel(keybinds[def.action]),
		TextColor3 = WHITE,
		TextSize = 11
	}, row)
	corner(bindBtn, 5)
	stroke(bindBtn, Color3.fromRGB(50, 58, 50), 1)

	keybindButtons[def.action] = bindBtn

	bindBtn.MouseButton1Click:Connect(function()
		if listeningAction == def.action then
			listeningAction = nil
		else
			listeningAction = def.action
		end
		refreshKeybindButtons()
	end)
end

resetKeybindsBtn.MouseButton1Click:Connect(function()
	listeningAction = nil
	for actionName, defaultKey in pairs(defaultKeybinds) do
		keybinds[actionName] = defaultKey
	end
	saveKeybindsToStorage()
	refreshKeybindButtons()
	if refreshFooterText then
		refreshFooterText()
	end
end)

refreshKeybindButtons()

--==================================================
-- CREDITS TAB (ORDER 2)
--==================================================

local creditsSection = create("Frame", {
	Name = "CreditsSection",
	Size = UDim2.new(1, 0, 0, 560),
	BackgroundTransparency = 1,
	LayoutOrder = 2,
	Visible = false
}, contentFrame)

create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "CREDITS & INFO",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left
}, creditsSection)

local creditCards = {
	{ title = "TeaVR's Radio", body = "Client-side audio player with 300% volume boost, speed & pitch tuning, and persistent favourites." },
	{ title = "Catalog & Search", body = "Powered by AssetService:SearchAudioAsync, MarketplaceService lookups, and instant local filtering." },
	{ title = "Controls & Persistence", body = "Switch tabs without interrupting playback; custom keybinds and favourites save automatically across rejoins." },
}

for idx, card in ipairs(creditCards) do
	local box = create("Frame", {
		Size = UDim2.new(1, 0, 0, 74),
		Position = UDim2.new(0, 0, 0, 34 + (idx - 1) * 84),
		BackgroundColor3 = PANEL,
		BorderSizePixel = 0
	}, creditsSection)
	corner(box, 6)
	stroke(box, Color3.fromRGB(38, 44, 38), 1)

	create("TextLabel", {
		Size = UDim2.new(1, -24, 0, 22),
		Position = UDim2.new(0, 12, 0, 8),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = card.title,
		TextColor3 = GREEN,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left
	}, box)

	create("TextLabel", {
		Size = UDim2.new(1, -24, 0, 34),
		Position = UDim2.new(0, 12, 0, 30),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = card.body,
		TextColor3 = Color3.fromRGB(190, 195, 190),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true
	}, box)
end

--==================================================
-- FOOTER
--==================================================

local footerLabel = create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 16),
	BackgroundTransparency = 1,
	Font = Enum.Font.Michroma,
	Text = "RADIO — Press [N] to Toggle Menu.",
	TextColor3 = Color3.fromRGB(110, 110, 110),
	TextSize = 15,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextTruncate = Enum.TextTruncate.AtEnd,
	LayoutOrder = 7
}, contentFrame)

refreshFooterText = function()
	footerLabel.Text = string.format("RADIO — Press [%s] to Toggle Menu.", formatKeyCodeLabel(keybinds.toggleMenu))
end

refreshFooterText()

setActivePage = function(pageName)
	activePage = pageName
	listeningAction = nil
	refreshKeybindButtons()

	if pageName ~= "RADIO" then
		setSongListOpen(false, true)
	end

	local isRadio = (pageName == "RADIO")
	nowPlaying.Visible = isRadio
	librarySection.Visible = isRadio
	volumeSection.Visible = isRadio
	settingsSection.Visible = isRadio
	audioTuningSection.Visible = isRadio
	configsSection.Visible = (pageName == "CONFIGS")
	creditsSection.Visible = (pageName == "CREDITS")

	if pageName == "RADIO" then
		headerTitleLabel.Text = "<>  TeaVR's Radio"
	elseif pageName == "CONFIGS" then
		headerTitleLabel.Text = "<>  TeaVR's Radio · Configs"
	else
		headerTitleLabel.Text = "<>  TeaVR's Radio · Credits"
	end

	for id, item in pairs(navButtons) do
		local selected = (id == pageName)
		item.button.BackgroundTransparency = selected and 0.15 or 1
		item.accent.BackgroundTransparency = selected and 0 or 1
		item.icon.TextColor3 = selected and GREEN or GREY
		item.label.TextColor3 = selected and WHITE or GREY
	end
end

--==================================================
-- 8-DIRECTION RESIZING + TRUE CURSOR REPLACEMENT
--==================================================

local activeResizeMode = nil
local hoveredResizeMode = nil
local resizeStartMouse = Vector2.zero
local resizeStartSize = Vector2.zero
local resizeStartPos = Vector2.zero

local function updateCursorVisual(mode, mousePos)
	if not mode or not mainFrame.Visible then
		customCursor.Visible = false
		UserInputService.MouseIconEnabled = true
		return
	end

	UserInputService.MouseIconEnabled = false
	customCursor.Text = mode.glyph
	customCursor.Rotation = mode.rotation or 0
	customCursor.Position = UDim2.fromOffset(mousePos.X, mousePos.Y)
	customCursor.Visible = true
end

local function updateDynamicLayout()
	local currentH = mainFrame.AbsoluteSize.Y
	local extraH = math.max(0, currentH - 790)
	targetSongListHeight = math.clamp(185 + extraH, 120, 500)
	if isDropdownOpen and songList.Visible then
		songList.Size = UDim2.new(1, 0, 0, targetSongListHeight)
	end
end

local function createResizeHandle(name, size, pos, anchor, mode)
	local handle = create("TextButton", {
		Name = "Resize_" .. name,
		Size = size,
		Position = pos,
		AnchorPoint = anchor,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 50
	}, mainFrame)

	handle.MouseEnter:Connect(function()
		hoveredResizeMode = mode
		local mouseLoc = UserInputService:GetMouseLocation()
		updateCursorVisual(mode, Vector2.new(mouseLoc.X, mouseLoc.Y - 36))
	end)

	handle.MouseLeave:Connect(function()
		if hoveredResizeMode == mode then
			hoveredResizeMode = nil
			if not activeResizeMode then
				updateCursorVisual(nil)
			end
		end
	end)

	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			draggingWindow = false
			activeResizeMode = mode
			resizeStartMouse = Vector2.new(input.Position.X, input.Position.Y)
			resizeStartSize = mainFrame.AbsoluteSize
			resizeStartPos = mainFrame.AbsolutePosition
			updateCursorVisual(mode, resizeStartMouse)
		end
	end)

	return handle
end

local EDGE = 8
local CORNER = 16

createResizeHandle("Top", UDim2.new(1, -CORNER * 2, 0, EDGE), UDim2.new(0.5, 0, 0, 0), Vector2.new(0.5, 0.5), {top = true, glyph = "^", rotation = 0})
createResizeHandle("Bottom", UDim2.new(1, -CORNER * 2, 0, EDGE), UDim2.new(0.5, 0, 1, 0), Vector2.new(0.5, 0.5), {bottom = true, glyph = "v", rotation = 0})
createResizeHandle("Left", UDim2.new(0, EDGE, 1, -CORNER * 2), UDim2.new(0, 0, 0.5, 0), Vector2.new(0.5, 0.5), {left = true, glyph = "<", rotation = 0})
createResizeHandle("Right", UDim2.new(0, EDGE, 1, -CORNER * 2), UDim2.new(1, 0, 0.5, 0), Vector2.new(0.5, 0.5), {right = true, glyph = ">", rotation = 0})

createResizeHandle("BottomRight", UDim2.new(0, CORNER, 0, CORNER), UDim2.new(1, 0, 1, 0), Vector2.new(0.5, 0.5), {bottom = true, right = true, glyph = "◢", rotation = 0})
createResizeHandle("BottomLeft", UDim2.new(0, CORNER, 0, CORNER), UDim2.new(0, 0, 1, 0), Vector2.new(0.5, 0.5), {bottom = true, left = true, glyph = "◢", rotation = 90})
createResizeHandle("TopLeft", UDim2.new(0, CORNER, 0, CORNER), UDim2.new(0, 0, 0, 0), Vector2.new(0.5, 0.5), {top = true, left = true, glyph = "◢", rotation = 180})
createResizeHandle("TopRight", UDim2.new(0, CORNER, 0, CORNER), UDim2.new(1, 0, 0, 0), Vector2.new(0.5, 0.5), {top = true, right = true, glyph = "◢", rotation = 270})

UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseMovement
		and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end

	local mousePos = Vector2.new(input.Position.X, input.Position.Y)

	if activeResizeMode then
		updateCursorVisual(activeResizeMode, mousePos)
	elseif hoveredResizeMode then
		updateCursorVisual(hoveredResizeMode, mousePos)
	end

	if draggingWindow and not activeResizeMode then
		local delta = mousePos - windowDragStartMouse
		local viewport = screenGui.AbsoluteSize
		local size = mainFrame.AbsoluteSize
		local clampedX = math.clamp(windowDragStartPos.X + delta.X, -size.X + 80, viewport.X - 80)
		local clampedY = math.clamp(windowDragStartPos.Y + delta.Y, 0, viewport.Y - 60)
		mainFrame.Position = UDim2.fromOffset(clampedX, clampedY)
		return
	end

	if activeResizeMode then
		local deltaX = input.Position.X - resizeStartMouse.X
		local deltaY = input.Position.Y - resizeStartMouse.Y
		local newW = resizeStartSize.X
		local newH = resizeStartSize.Y
		local newX = resizeStartPos.X
		local newY = resizeStartPos.Y
		local viewport = screenGui.AbsoluteSize
		local maxW = math.max(MIN_WINDOW_WIDTH, viewport.X - 20)
		local maxH = math.max(MIN_WINDOW_HEIGHT, viewport.Y - 20)

		if activeResizeMode.right then
			newW = math.clamp(resizeStartSize.X + deltaX, MIN_WINDOW_WIDTH, maxW)
		elseif activeResizeMode.left then
			local proposedW = math.clamp(resizeStartSize.X - deltaX, MIN_WINDOW_WIDTH, maxW)
			newX = resizeStartPos.X + (resizeStartSize.X - proposedW)
			newW = proposedW
		end

		if activeResizeMode.bottom then
			newH = math.clamp(resizeStartSize.Y + deltaY, MIN_WINDOW_HEIGHT, maxH)
		elseif activeResizeMode.top then
			local proposedH = math.clamp(resizeStartSize.Y - deltaY, MIN_WINDOW_HEIGHT, maxH)
			newY = resizeStartPos.Y + (resizeStartSize.Y - proposedH)
			newH = proposedH
		end

		mainFrame.Position = UDim2.fromOffset(newX, newY)
		mainFrame.Size = UDim2.fromOffset(newW, newH)
		updateDynamicLayout()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		activeResizeMode = nil
		draggingWindow = false
		if not hoveredResizeMode then
			updateCursorVisual(nil)
		end
	end
end)

--==================================================
-- PLAYBACK LOGIC (WITH TRUE PAUSE / RESUME POSITION)
--==================================================

local function formatTime(seconds)
	if not seconds or seconds ~= seconds then
		return "0:00"
	end
	return string.format("%d:%02d",
		math.floor(seconds / 60),
		math.floor(seconds % 60)
	)
end

local function updatePlayButton()
	playIconLabel.Visible = not isPlaying
	pauseIconGroup.Visible = isPlaying
end

local function updateTimeline()
	if soundObject.TimeLength <= 0 then
		return
	end
	local progress = math.clamp(
		soundObject.TimePosition / soundObject.TimeLength,
		0,
		1
	)
	timelineFill.Size = UDim2.new(progress, 0, 1, 0)
	timelineKnob.Position = UDim2.new(progress, 0, 0.5, 0)
	timeStart.Text = formatTime(soundObject.TimePosition)
	timeEnd.Text = formatTime(soundObject.TimeLength)
	if seekHudGroup.Visible then
		updateSeekMiniSlider()
	end
end

local function seekTimeline(inputX)
	if not soundObject.IsLoaded or soundObject.TimeLength <= 0 then
		return
	end
	local width = timelineBar.AbsoluteSize.X
	if width <= 0 then
		return
	end
	local relativeX = math.clamp(
		(inputX - timelineBar.AbsolutePosition.X) / width,
		0,
		1
	)
	soundObject.TimePosition = relativeX * soundObject.TimeLength
	updateTimeline()
end

local function skipSeconds(deltaSeconds)
	if not soundObject.IsLoaded or soundObject.TimeLength <= 0 then
		return
	end
	local maxTime = math.max(0, soundObject.TimeLength - 0.05)
	soundObject.TimePosition = math.clamp(soundObject.TimePosition + deltaSeconds, 0, maxTime)
	updateTimeline()
end

local function playCurrentTrack()
	if not currentTrack then
		return
	end

	if isPaused and soundObject.SoundId == currentTrack.id then
		isPlaying = true
		isPaused = false
		soundObject.Volume = currentVolume
		soundObject.PlaybackSpeed = currentSpeed
		soundObject.Looped = isLoop
		updatePlayButton()
		local ok, err = pcall(function()
			soundObject:Resume()
		end)
		if not ok then
			isPlaying = false
			updatePlayButton()
			trackSubtitle.Text = "Resume failed: " .. tostring(err)
		end
		return
	end

	isPlaying = true
	isPaused = false
	updatePlayButton()
	soundObject:Stop()
	soundObject.SoundId = currentTrack.id
	soundObject.TimePosition = 0
	soundObject.Volume = currentVolume
	soundObject.PlaybackSpeed = currentSpeed
	soundObject.Looped = isLoop

	local requestedId = currentTrack.id
	task.spawn(function()
		local success, err = pcall(function()
			soundObject:Play()
		end)
		if not success then
			isPlaying = false
			updatePlayButton()
			trackSubtitle.Text = "Playback failed: " .. tostring(err)
			return
		end

		local startTime = os.clock()
		while isPlaying
			and soundObject.SoundId == requestedId
			and not soundObject.IsLoaded
			and os.clock() - startTime < 12 do
			task.wait(0.15)
		end

		if not isPlaying or soundObject.SoundId ~= requestedId then
			return
		end

		if not soundObject.IsLoaded then
			isPlaying = false
			updatePlayButton()
			trackSubtitle.Text = "Audio unavailable or restricted"
		end
	end)
end

local function pauseCurrentTrack()
	isPlaying = false
	isPaused = true
	soundObject:Pause()
	updatePlayButton()
end

local function loadTrack(index, autoPlay, showToast)
	if #playbackLibrary == 0 then
		return
	end
	if index > #playbackLibrary then
		index = 1
	elseif index < 1 then
		index = #playbackLibrary
	end

	currentTrackIndex = index
	currentTrack = playbackLibrary[index]
	trackTitle.Text = currentTrack.name
	trackSubtitle.Text = currentTrack.artist
	sourceLabel.Text = playbackMode == "FAVOURITES" and "MY FAVOURITES" or "ROBLOX AUDIO"

	if showToast then
		showSongToast(currentTrack.name)
	end

	soundObject:Stop()
	soundObject.SoundId = currentTrack.id
	soundObject.TimePosition = 0
	isPlaying = false
	isPaused = false
	updatePlayButton()
	timelineFill.Size = UDim2.new(0, 0, 1, 0)
	timelineKnob.Position = UDim2.new(0, 0, 0.5, 0)
	timeStart.Text = "0:00"
	timeEnd.Text = "0:00"
	updateSeekMiniSlider()

	if autoPlay then
		playCurrentTrack()
	end
end

local function togglePlay()
	if isPlaying then
		pauseCurrentTrack()
	else
		if not currentTrack then
			loadTrack(1, false, false)
		end
		playCurrentTrack()
	end
end

local function nextTrack(showToast)
	if #playbackLibrary == 0 then
		return
	end
	local nextIndex
	if isShuffle and #playbackLibrary > 1 then
		repeat
			nextIndex = math.random(1, #playbackLibrary)
		until nextIndex ~= currentTrackIndex
	else
		nextIndex = currentTrackIndex + 1
	end
	loadTrack(nextIndex, true, showToast == nil and true or showToast)
end

local function previousTrack(showToast)
	if #playbackLibrary == 0 then
		return
	end
	loadTrack(currentTrackIndex - 1, true, showToast == nil and true or showToast)
end

playPauseBtn.MouseButton1Click:Connect(togglePlay)
nextBtn.MouseButton1Click:Connect(function()
	nextTrack(true)
end)
prevBtn.MouseButton1Click:Connect(function()
	previousTrack(true)
end)

--==================================================
-- TIMELINE SEEKING
--==================================================

timelineBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		draggingTimeline = true
		seekTimeline(input.Position.X)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if draggingTimeline and (
		input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch
	) then
		seekTimeline(input.Position.X)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		draggingTimeline = false
	end
end)

--==================================================
-- SONG LIST, 200/SCROLL BATCHING & ALWAYS-ON SEARCH CATALOG
--==================================================

local refreshSongList = nil

local function isPointInsideGui(guiObject, point)
	if not guiObject or not guiObject.Visible then
		return false
	end
	local pos = guiObject.AbsolutePosition
	local size = guiObject.AbsoluteSize
	return point.X >= pos.X and point.X <= pos.X + size.X
		and point.Y >= pos.Y and point.Y <= pos.Y + size.Y
end

local function formatDurationSuffix(seconds)
	if type(seconds) ~= "number" or seconds <= 0 then
		return ""
	end
	local totalSec = math.floor(seconds)
	return string.format(" · %d:%02d", math.floor(totalSec / 60), totalSec % 60)
end

local function updateLibraryHeader(extraNote)
	if currentMode == "FAVOURITES" then
		libraryLabel.Text = string.format("MUSIC LIBRARY (%d FAVOURITES)", #favouriteLibrary)
	else
		local isActivelySearching = isFetchingCatalogPage or isSearchPending or (currentPages and not currentPages.IsFinished)
		local suffix = extraNote or (isActivelySearching and "SEARCHING..." or "LOADED")
		libraryLabel.Text = string.format("MUSIC LIBRARY (%d AUDIOS | %s)", #audioLibrary, suffix)
	end
end

-- Blinking "|" indicator loop while searching or typing/focused
task.spawn(function()
	local visible = true
	while screenGui.Parent do
		local activeSearch = (activePage == "RADIO") and (currentMode == "LIBRARY") and (isFetchingCatalogPage or isSearchPending or searchBox:IsFocused() or searchBox.Text ~= "")
		if activeSearch and mainFrame.Visible then
			searchBlinkIndicator.Visible = true
			searchBlinkIndicator.TextColor3 = (isFetchingCatalogPage or isSearchPending) and GREEN or WHITE
			searchBlinkIndicator.TextTransparency = visible and 0 or 1
			visible = not visible
		else
			searchBlinkIndicator.Visible = false
			searchBlinkIndicator.TextTransparency = 0
			visible = true
		end
		task.wait(0.45)
	end
end)

local function clearSongList()
	for _, child in ipairs(songList:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	renderedRowCount = 0
end

local function toggleFavouriteTrack(track)
	local clean = normalizeTrackEntry(track)
	if not clean then
		return
	end

	local foundIndex = nil
	for idx, item in ipairs(favouriteLibrary) do
		if tostring(item.id) == clean.id then
			foundIndex = idx
			break
		end
	end

	if foundIndex then
		table.remove(favouriteLibrary, foundIndex)
	else
		table.insert(favouriteLibrary, 1, clean)
	end

	saveFavouritesToStorage()
	updateLibraryHeader()

	if refreshSongList then
		refreshSongList(searchBox.Text)
	end
end

local function createTrackRow(track, order)
	local rowFrame = create("Frame", {
		Name = "TrackRow_" .. tostring(order),
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		ZIndex = 21
	}, songList)

	local playButton = create("TextButton", {
		Size = UDim2.new(1, -38, 1, 0),
		Position = UDim2.new(0, 0, 0, 0),
		BackgroundColor3 = Color3.fromRGB(27, 31, 27),
		Font = Enum.Font.Gotham,
		Text = "  " .. track.name .. "   •   " .. track.artist .. formatDurationSuffix(track.duration),
		TextColor3 = WHITE,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 21
	}, rowFrame)
	corner(playButton, 5)

	local starred = isTrackInFavourites(track.id)
	local starButton = create("TextButton", {
		Name = "StarButton",
		Size = UDim2.new(0, 34, 1, 0),
		Position = UDim2.new(1, -34, 0, 0),
		BackgroundColor3 = starred and Color3.fromRGB(48, 42, 16) or Color3.fromRGB(27, 31, 27),
		Font = Enum.Font.GothamBold,
		Text = starred and "★" or "☆",
		TextColor3 = starred and GOLD or GREY,
		TextSize = 15,
		ZIndex = 22
	}, rowFrame)
	corner(starButton, 5)
	stroke(starButton, starred and Color3.fromRGB(115, 95, 25) or Color3.fromRGB(45, 50, 45), 1)

	playButton.MouseButton1Click:Connect(function()
		setSongListOpen(false, false)
		playbackMode = currentMode
		playbackLibrary = (playbackMode == "FAVOURITES") and favouriteLibrary or filteredCache
		for i, item in ipairs(playbackLibrary) do
			if item.id == track.id then
				loadTrack(i, true, true)
				return
			end
		end
		currentTrack = track
		currentTrackIndex = 1
		trackTitle.Text = track.name
		trackSubtitle.Text = track.artist
		sourceLabel.Text = playbackMode == "FAVOURITES" and "MY FAVOURITES" or "ROBLOX AUDIO"
		showSongToast(track.name)
		playCurrentTrack()
	end)

	starButton.MouseButton1Click:Connect(function()
		toggleFavouriteTrack(track)
	end)
end

local function loadNextRenderedBatch()
	if isRenderingBatch then
		return
	end
	isRenderingBatch = true

	if #filteredCache == 0 then
		clearSongList()
		create("TextLabel", {
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			Text = (currentMode == "FAVOURITES") and "No saved favourites yet — star any song to save it!" or "No matching songs found",
			TextColor3 = GREY,
			TextSize = 12,
			LayoutOrder = 1,
			ZIndex = 21
		}, songList)
		isRenderingBatch = false
		return
	end

	if renderedRowCount >= #filteredCache then
		isRenderingBatch = false
		return
	end

	local startIdx = renderedRowCount + 1
	local endIdx = math.min(renderedRowCount + MAX_VISIBLE_ROWS, #filteredCache)

	for i = startIdx, endIdx do
		createTrackRow(filteredCache[i], i)
	end

	renderedRowCount = endIdx
	isRenderingBatch = false
end

local function computeFilteredTracks(query)
	local trimmed = string.lower(((query or ""):gsub("^%s*(.-)%s*$", "%1")))
	local sourceTable = (currentMode == "FAVOURITES") and favouriteLibrary or audioLibrary
	local matches = {}

	for _, track in ipairs(sourceTable) do
		local nameMatch = string.find(string.lower(tostring(track.name or "")), trimmed, 1, true) ~= nil
		local artistMatch = string.find(string.lower(tostring(track.artist or "")), trimmed, 1, true) ~= nil
		local idMatch = string.find(string.lower(tostring(track.id or "")), trimmed, 1, true) ~= nil

		if trimmed == "" or nameMatch or artistMatch or idMatch then
			table.insert(matches, track)
		end
	end

	return matches
end

refreshSongList = function(query)
	activeSearchQuery = query or ""
	filteredCache = computeFilteredTracks(activeSearchQuery)
	songList.CanvasPosition = Vector2.zero
	clearSongList()
	loadNextRenderedBatch()
	updateLibraryHeader()
end

local function appendCatalogPage(pageItems)
	for _, audio in ipairs(pageItems) do
		local numericId = audio.Id
		if numericId then
			local fullId = "rbxassetid://" .. tostring(numericId)
			if not seenAudioIds[fullId] then
				seenAudioIds[fullId] = true
				table.insert(audioLibrary, {
					name = audio.Title or ("Audio " .. tostring(numericId)),
					artist = (audio.Creator and audio.Creator.Name) or "Roblox Audio",
					id = fullId,
					duration = audio.Duration,
				})
			end
		end
	end
end

local function fetchCatalogPage(keyword, rawQuery, token, isNextPage)
	if isFetchingCatalogPage then
		return
	end
	if isNextPage and (not currentPages or currentPages.IsFinished) then
		return
	end

	isFetchingCatalogPage = true
	updateLibraryHeader("SEARCHING...")

	if not isNextPage then
		local params = Instance.new("AudioSearchParams")
		params.SearchKeyword = keyword
		params.AudioSubType = Enum.AudioSubType.Music
		params.MaxPageSize = SEARCH_PAGE_SIZE

		local ok, pages = pcall(function()
			return AssetService:SearchAudioAsync(params)
		end)

		if token ~= catalogToken then
			isFetchingCatalogPage = false
			return
		end

		if ok and pages then
			currentPages = pages
			appendCatalogPage(pages:GetCurrentPage())
			if currentMode == "LIBRARY" then
				refreshSongList(rawQuery)
			end
		else
			updateLibraryHeader("SEARCHING...")
		end
	else
		local ok = pcall(function()
			currentPages:AdvanceToNextPageAsync()
		end)

		if token ~= catalogToken then
			isFetchingCatalogPage = false
			return
		end

		if ok and currentPages then
			appendCatalogPage(currentPages:GetCurrentPage())
			if currentMode == "LIBRARY" then
				filteredCache = computeFilteredTracks(searchBox.Text)
				loadNextRenderedBatch()
				updateLibraryHeader()
			end
		else
			updateLibraryHeader("SEARCHING...")
		end
	end

	isFetchingCatalogPage = false
end

local function lookupExactAudioId(assetId, token)
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(assetId, Enum.InfoType.Asset)
	end)

	if token ~= catalogToken then
		return
	end

	if ok and info and info.AssetTypeId == Enum.AssetType.Audio.Value then
		local fullId = "rbxassetid://" .. tostring(assetId)
		if not seenAudioIds[fullId] then
			seenAudioIds[fullId] = true
			table.insert(audioLibrary, 1, {
				name = info.Name,
				artist = (info.Creator and info.Creator.Name) or "Marketplace Catalog",
				id = fullId,
				duration = nil,
			})
		end
		if currentMode == "LIBRARY" then
			refreshSongList(tostring(assetId))
		end
	else
		if currentMode == "LIBRARY" then
			refreshSongList(tostring(assetId))
			updateLibraryHeader("SEARCHING...")
		end
	end
end

local function handleCatalogQueryChange(rawText)
	catalogToken += 1
	local token = catalogToken
	local trimmed = rawText:gsub("^%s*(.-)%s*$", "%1")

	if trimmed == "" then
		fetchCatalogPage(INITIAL_SEED_KEYWORD, "", token, false)
		return
	end

	local numericId = tonumber(trimmed)
	if numericId and numericId > 0 then
		lookupExactAudioId(numericId, token)
		return
	end

	refreshSongList(trimmed)
	fetchCatalogPage(trimmed, trimmed, token, false)
end

-- Scroll listener: loads up to 200 more rows per scroll batch, and fetches next SearchAudioAsync page when near bottom
songList:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
	if not isDropdownOpen or not songList.Visible then
		return
	end

	local maxScroll = songList.AbsoluteCanvasSize.Y - songList.AbsoluteSize.Y
	if maxScroll <= 0 then
		return
	end

	if songList.CanvasPosition.Y >= maxScroll - 140 then
		if renderedRowCount < #filteredCache then
			loadNextRenderedBatch()
		elseif currentMode == "LIBRARY" and currentPages and not currentPages.IsFinished then
			fetchCatalogPage(activeSearchQuery, searchBox.Text, catalogToken, true)
		end
	end
end)

-- Always-active background catalog search loop (cannot be paused/stopped)
task.spawn(function()
	while screenGui.Parent do
		if currentMode == "LIBRARY" and not isFetchingCatalogPage then
			if currentPages and not currentPages.IsFinished then
				fetchCatalogPage(activeSearchQuery, searchBox.Text, catalogToken, true)
			elseif not currentPages then
				local seed = (activeSearchQuery ~= "") and activeSearchQuery or INITIAL_SEED_KEYWORD
				fetchCatalogPage(seed, searchBox.Text, catalogToken, false)
			end
		end
		task.wait(1.25)
	end
end)

local function setMode(mode, shouldOpenDropdown)
	currentMode = mode
	if mode == "FAVOURITES" then
		modeButton.Text = "FAVOURITES ▼"
		modeButton.TextColor3 = GREEN
	else
		modeButton.Text = "LIBRARY ▼"
		modeButton.TextColor3 = WHITE
	end

	updateLibraryHeader()
	searchBox.Text = ""
	refreshSongList("")
	setSongListOpen(shouldOpenDropdown == true, false)
end

modeButton.MouseButton1Click:Connect(function()
	if currentMode == "FAVOURITES" then
		setMode("LIBRARY", false)
	else
		setMode("FAVOURITES", false)
	end
end)

searchBox.Focused:Connect(function()
	refreshSongList(searchBox.Text)
	setSongListOpen(true, false)
end)

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local typedText = searchBox.Text
	-- Immediately filter & display matching tracks from already-loaded songs (no open/close animation)
	refreshSongList(typedText)
	if searchBox:IsFocused() and not isDropdownOpen then
		setSongListOpen(true, false)
	end

	-- Automatically search Roblox audio catalog for whatever letters/words are typed
	if currentMode == "LIBRARY" then
		isSearchPending = true
		updateLibraryHeader("SEARCHING...")
		catalogToken += 1
		local scheduledToken = catalogToken
		task.delay(DEBOUNCE_SECONDS, function()
			if scheduledToken == catalogToken then
				isSearchPending = false
				handleCatalogQueryChange(typedText)
			end
		end)
	else
		isSearchPending = false
	end
end)

UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		if isDropdownOpen or songList.Visible or searchBox:IsFocused() then
			local clickPos = Vector2.new(input.Position.X, input.Position.Y)
			local clickedSearch = isPointInsideGui(searchBox, clickPos)
			local clickedList = isPointInsideGui(songList, clickPos)
			if not clickedSearch and not clickedList then
				setSongListOpen(false, false)
				if searchBox:IsFocused() then
					searchBox:ReleaseFocus(false)
				end
			end
		end
	end
end)

--==================================================
-- MARKETPLACE ID LOOKUP (ONLY ON ENTER KEY)
--==================================================

searchBox.FocusLost:Connect(function(enterPressed)
	if not enterPressed then
		return
	end

	local query = searchBox.Text
	local rawId = query:match("%d+")

	if rawId and #rawId >= 5 then
		setSongListOpen(false, false)
		trackTitle.Text = "Checking audio..."
		trackSubtitle.Text = "Fetching ID: " .. rawId

		task.spawn(function()
			local success, info = pcall(function()
				return MarketplaceService:GetProductInfo(tonumber(rawId), Enum.InfoType.Asset)
			end)

			if success and info and info.AssetTypeId == Enum.AssetType.Audio.Value then
				local fullId = "rbxassetid://" .. rawId
				local newTrack = {
					name = info.Name,
					artist = (info.Creator and info.Creator.Name) or "Marketplace Catalog",
					id = fullId,
				}
				playbackMode = currentMode
				if playbackMode == "FAVOURITES" then
					table.insert(favouriteLibrary, 1, newTrack)
					saveFavouritesToStorage()
					playbackLibrary = favouriteLibrary
				else
					table.insert(audioLibrary, 1, newTrack)
					playbackLibrary = audioLibrary
				end
				updateLibraryHeader()
				refreshSongList("")
				loadTrack(1, true, true)
			else
				trackTitle.Text = "Invalid or Restricted ID"
				trackSubtitle.Text = "Could not verify ID: " .. rawId
			end
			searchBox.Text = ""
		end)
	else
		refreshSongList(query)
		if not isDropdownOpen then
			setSongListOpen(true, false)
		end
	end
end)

--==================================================
-- VOLUME CONTROL (SLIDER + PHONE-STYLE HUD + HOLD ACCEL)
--==================================================

local function applyVolume(newVolume, showHud)
	currentVolume = math.clamp(newVolume, 0, MAX_VOLUME)
	soundObject.Volume = currentVolume
	local relative = currentVolume / MAX_VOLUME
	local pct = math.floor(currentVolume * 100 + 0.5)
	local fillColor
	local labelColor

	if pct >= 200 then
		fillColor = RED
		labelColor = RED
	elseif pct > 100 then
		fillColor = AMBER
		labelColor = AMBER
	else
		fillColor = WHITE
		labelColor = Color3.fromRGB(160, 160, 160)
	end

	volumeSliderFill.Size = UDim2.new(relative, 0, 1, 0)
	volumeSliderFill.BackgroundColor3 = fillColor
	volumeValLabel.Text = pct .. "%"
	volumeValLabel.TextColor3 = labelColor

	phoneTrackFill.Size = UDim2.new(1, 0, relative, 0)
	phoneTrackFill.BackgroundColor3 = fillColor
	phoneVolPctLabel.Text = pct .. "%"
	phoneVolPctLabel.TextColor3 = (pct > 100) and fillColor or WHITE

	if pct == 0 then
		phoneVolIcon.Text = "🔇"
	elseif pct <= 100 then
		phoneVolIcon.Text = "🔉"
	else
		phoneVolIcon.Text = "🔊"
	end

	if showHud then
		showPhoneVolumeHud()
	end
end

local function setVolumeFromX(x)
	local width = volumeSliderBg.AbsoluteSize.X
	if width <= 0 then
		return
	end
	local relativeX = math.clamp(
		(x - volumeSliderBg.AbsolutePosition.X) / width,
		0,
		1
	)
	applyVolume(relativeX * MAX_VOLUME, false)
end

volumeSliderBg.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		draggingVolume = true
		setVolumeFromX(input.Position.X)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if draggingVolume and (
		input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch
	) then
		setVolumeFromX(input.Position.X)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		draggingVolume = false
	end
end)

local heldVolumeDirection = 0
local holdSessionToken = 0

local function startVolumeHold(direction)
	heldVolumeDirection = direction
	holdSessionToken += 1
	local session = holdSessionToken

	applyVolume(currentVolume + (direction * VOLUME_STEP), true)

	task.spawn(function()
		task.wait(0.30)
		local interval = 0.095
		local minInterval = 0.030

		while screenGui.Parent
			and isArrowControlsEnabled
			and heldVolumeDirection == direction
			and holdSessionToken == session do
			if not searchBox:IsFocused() then
				applyVolume(currentVolume + (direction * VOLUME_STEP), true)
			end
			task.wait(interval)
			interval = math.max(minInterval, interval * 0.88)
		end
	end)
end

local function stopVolumeHold(direction)
	if heldVolumeDirection == direction then
		heldVolumeDirection = 0
		holdSessionToken += 1
	end
end

local heldSeekDirection = 0
local seekSessionToken = 0

local function triggerSeekStep(direction)
	if (direction > 0 and accumulatedSeekSeconds < 0) or (direction < 0 and accumulatedSeekSeconds > 0) then
		accumulatedSeekSeconds = 0
	end

	accumulatedSeekSeconds += (direction * SEEK_STEP_SECONDS)
	skipSeconds(direction * SEEK_STEP_SECONDS)
	showSeekHud(accumulatedSeekSeconds)
end

local function startSeekHold(direction)
	heldSeekDirection = direction
	seekSessionToken += 1
	local session = seekSessionToken

	triggerSeekStep(direction)

	task.spawn(function()
		task.wait(0.30)
		local interval = 0.16
		local minInterval = 0.045

		while screenGui.Parent
			and isArrowControlsEnabled
			and heldSeekDirection == direction
			and seekSessionToken == session do
			if not searchBox:IsFocused() then
				triggerSeekStep(direction)
			end
			task.wait(interval)
			interval = math.max(minInterval, interval * 0.88)
		end
	end)
end

local function stopSeekHold(direction)
	if heldSeekDirection == direction then
		heldSeekDirection = 0
		seekSessionToken += 1
	end
end

--==================================================
-- AUTOMATIC TRACK ADVANCE
--==================================================

soundObject.Ended:Connect(function()
	if not isPlaying or isLoop then
		return
	end
	if isAutoplay then
		nextTrack(true)
	else
		isPlaying = false
		isPaused = false
		updatePlayButton()
	end
end)

--==================================================
-- KEYBINDS (REBINDABLE + TOGGLE MENU + OPTIONAL KEY CONTROLS)
--==================================================

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end

	if listeningAction then
		if input.KeyCode ~= Enum.KeyCode.Unknown then
			if input.KeyCode ~= Enum.KeyCode.Escape then
				keybinds[listeningAction] = input.KeyCode
				saveKeybindsToStorage()
				refreshFooterText()
			end
			listeningAction = nil
			refreshKeybindButtons()
		end
		return
	end

	if input.KeyCode == keybinds.toggleMenu and not gameProcessed then
		menuVisible = not menuVisible
		mainFrame.Visible = menuVisible
		if not menuVisible then
			setSongListOpen(false, true)
			activeResizeMode = nil
			hoveredResizeMode = nil
			updateCursorVisual(nil)
		end
		return
	end

	if input.KeyCode == Enum.KeyCode.Escape then
		setSongListOpen(false, false)
		return
	end

	if isArrowControlsEnabled and not searchBox:IsFocused() then
		if input.KeyCode == keybinds.prevTrack then
			previousTrack(true)
			return
		elseif input.KeyCode == keybinds.nextTrack then
			nextTrack(true)
			return
		end

		if gameProcessed then
			return
		end

		if input.KeyCode == keybinds.volumeUp then
			startVolumeHold(1)
		elseif input.KeyCode == keybinds.volumeDown then
			startVolumeHold(-1)
		elseif input.KeyCode == keybinds.togglePlay then
			togglePlay()
		elseif input.KeyCode == keybinds.seekBack then
			startSeekHold(-1)
		elseif input.KeyCode == keybinds.seekForward then
			startSeekHold(1)
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	if input.KeyCode == keybinds.volumeUp then
		stopVolumeHold(1)
	elseif input.KeyCode == keybinds.volumeDown then
		stopVolumeHold(-1)
	elseif input.KeyCode == keybinds.seekBack then
		stopSeekHold(-1)
	elseif input.KeyCode == keybinds.seekForward then
		stopSeekHold(1)
	end
end)

--==================================================
-- PROGRESS BAR UPDATE
--==================================================

RunService.RenderStepped:Connect(function()
	if soundObject.IsPlaying and soundObject.TimeLength > 0 then
		updateTimeline()
	end
end)

--==================================================
-- INITIALIZE
--==================================================

loadFavouritesFromStorage()
loadKeybindsFromStorage()
refreshKeybindButtons()
refreshFooterText()
setActivePage("RADIO")
setMode("FAVOURITES", false)
setSongListOpen(false, true)
fetchCatalogPage(INITIAL_SEED_KEYWORD, "", catalogToken, false)
print("[DevRadio] TeaVR's Radio initialized!")
print("[DevRadio] Press " .. formatKeyCodeLabel(keybinds.toggleMenu) .. " to toggle the radio.")

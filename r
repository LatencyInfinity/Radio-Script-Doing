--==================================================
-- DEV RADIO
-- FULL CLIENT-SIDED LOCAL SCRIPT
-- DRAGGABLE HEADER + 8-DIRECTION RESIZABLE WINDOW
-- DIRECTIONAL CURSOR REPLACEMENT (^ / v / < / > / ◢)
-- CIRCULAR CHEVRON PREV/NEXT + CENTERED PLAY/PAUSE ICON
-- SEEKABLE TIMELINE + TRUE RESUME FROM PAUSE POSITION
-- 300% VOLUME BOOST (RED AT 200%+)
-- TOGGLEABLE KEY CONTROLS (←/→ SKIP, ↑/↓ VOL, [P] PAUSE, HOLD ,/. ±5S)
-- CLICK-OUTSIDE TO CLOSE SEARCH DROPDOWN
-- CRASH-PROOF MARKETPLACE SCANNER
--==================================================

print("[DevRadio] Starting...")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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

local TOGGLE_KEY = Enum.KeyCode.N
local MAX_VISIBLE_ROWS = 250 -- Caps rendered UI buttons so Roblox never freezes/crashes
local MIN_WINDOW_WIDTH = 440
local MIN_WINDOW_HEIGHT = 565
local MAX_VOLUME = 3.0 -- 300% max volume
local VOLUME_STEP = 0.05 -- 5% per tap / repeat tick
local SEEK_STEP_SECONDS = 5 -- 5 seconds per , / . tap / repeat tick

local audioLibrary = {
    {name = "Clair de Lune", artist = "Marketplace Catalog", id = "rbxassetid://1838457617"},
    {name = "Morning Mood", artist = "Marketplace Catalog", id = "rbxassetid://1846088038"},
    {name = "Life in an Elevator", artist = "Marketplace Catalog", id = "rbxassetid://1837467198"},
    {name = "Relaxed Scene", artist = "Marketplace Catalog", id = "rbxassetid://1848354536"},
    {name = "Sunset Chaser", artist = "Marketplace Catalog", id = "rbxassetid://1841647093"},
    {name = "Sunny Day", artist = "Marketplace Catalog", id = "rbxassetid://1836842889"},
    {name = "Town Talk", artist = "Marketplace Catalog", id = "rbxassetid://1845756489"},
    {name = "Paradise Falls", artist = "Marketplace Catalog", id = "rbxassetid://1837879082"},
    {name = "No More", artist = "Marketplace Catalog", id = "rbxassetid://1846458016"},
    {name = "Retro Synth", artist = "Marketplace Catalog", id = "rbxassetid://1841979451"},
}

local favouriteLibrary = {
    {name = "Shiawase", artist = "Dion Timmer", id = "rbxassetid://5409360995"},
    {name = "Sevvend Clubstep", artist = "Favourite Songs", id = "rbxassetid://102334781149058"},
    {name = "Stalemate", artist = "KzX", id = "rbxassetid://99822006667169"},
    {name = "GD Gangster Rap", artist = "idk by who brooo", id = "rbxassetid://103193617601576"},
    {name = "Flow", artist = "Creo", id = "rbxassetid://138067100124118"},
}

local seenAudioIds = {}
for _, track in ipairs(audioLibrary) do
    seenAudioIds[track.id] = true
end

local currentLibrary = favouriteLibrary
local currentTrackIndex = 1
local currentTrack = nil

local isPlaying = false
local isPaused = false
local isShuffle = false
local isLoop = false
local isAutoplay = true
local isArrowControlsEnabled = false
local currentVolume = 0.75
local menuVisible = true
local currentMode = "FAVOURITES"
local isScanPaused = false
local headerDirty = false

local draggingVolume = false
local draggingTimeline = false
local draggingWindow = false
local windowDragStartMouse = Vector2.zero
local windowDragStartPos = Vector2.zero

--==================================================
-- SOUND
--==================================================

local soundObject = Instance.new("Sound")
soundObject.Name = "DevRadioSound"
soundObject.Volume = currentVolume
soundObject.Looped = false
soundObject.Parent = SoundService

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
    Size = UDim2.new(0, 620, 0, 705),
    Position = UDim2.new(0.5, -310, 0.5, -352),
    BackgroundColor3 = DARK,
    BorderSizePixel = 0,
    Active = true,
    Draggable = false
}, screenGui)

corner(mainFrame, 12)
stroke(mainFrame, Color3.fromRGB(35, 40, 35), 1)

-- Inner content container so resize edge handles sit cleanly around the border
local contentFrame = create("Frame", {
    Name = "ContentFrame",
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1
}, mainFrame)

create("UIPadding", {
    PaddingTop = UDim.new(0, 24),
    PaddingBottom = UDim.new(0, 24),
    PaddingLeft = UDim.new(0, 28),
    PaddingRight = UDim.new(0, 28)
}, contentFrame)

create("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 18)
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
    Position = UDim2.new(0, 6, 0.5, 0), -- Far-left edge, vertically centered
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

-- 100% and 200% threshold tick lines on the phone volume bar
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
-- HEADER (DRAGGABLE TITLE BAR)
--==================================================
local header = create("Frame", {
Name = "HeaderDragBar",
Size = UDim2.new(1, 0, 0, 30),
BackgroundTransparency = 1,
Active = true,
LayoutOrder = 1
}, contentFrame)
create("TextLabel", {
Size = UDim2.new(0, 200, 1, 0),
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
-- NOW PLAYING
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
-- Larger, optically centered Play triangle inside the 32x32 circle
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
-- Custom vector 'II' pause bars inside the white play/pause circle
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
Size = UDim2.new(1, -250, 0, 18),
BackgroundTransparency = 1,
Font = Enum.Font.GothamBold,
Text = "MUSIC LIBRARY",
TextColor3 = GREY,
TextSize = 11,
TextXAlignment = Enum.TextXAlignment.Left,
TextTruncate = Enum.TextTruncate.AtEnd
}, librarySection)
local pauseScanBtn = create("TextButton", {
Name = "PauseScanButton",
Size = UDim2.new(0, 105, 0, 20),
Position = UDim2.new(1, -242, 0, -2),
BackgroundColor3 = Color3.fromRGB(45, 35, 15),
Font = Enum.Font.GothamBold,
Text = "PAUSE SCAN",
TextColor3 = AMBER,
TextSize = 10,
Visible = false
}, librarySection)
corner(pauseScanBtn, 5)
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
PlaceholderText = "🔍 Search songs, artists, or audio IDs...",
PlaceholderColor3 = Color3.fromRGB(100, 100, 100),
Text = "",
TextColor3 = WHITE,
TextSize = 13,
TextXAlignment = Enum.TextXAlignment.Left,
ClearTextOnFocus = false
}, librarySection)
corner(searchBox, 6)
create("UIPadding", {
PaddingLeft = UDim.new(0, 12)
}, searchBox)
local songList = create("ScrollingFrame", {
Name = "SongList",
Size = UDim2.new(1, 0, 0, 185),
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
local function createToggleRow(name, defaultState, order, callback)
local row = create("Frame", {
Size = UDim2.new(1, 0, 0, 26),
Position = UDim2.new(0, 0, 0, 26 * order + 6),
BackgroundTransparency = 1
}, settingsSection)
create("TextLabel", {
Size = UDim2.new(0, 355, 1, 0),
BackgroundTransparency = 1,
Font = Enum.Font.Gotham,
Text = name,
TextColor3 = Color3.fromRGB(200, 200, 200),
TextSize = 13,
TextXAlignment = Enum.TextXAlignment.Left
}, row)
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
end)
createToggleRow("Shuffle", false, 2, function(value)
isShuffle = value
end)
createToggleRow("Loop track", false, 3, function(value)
isLoop = value
soundObject.Looped = value
end)
createToggleRow("Key controls (←/→ Skip, ↑/↓ Vol, [P] Pause, ,/. ±5s)", false, 4, function(value)
isArrowControlsEnabled = value
end)
--==================================================
-- FOOTER
--==================================================
create("TextLabel", {
Size = UDim2.new(1, 0, 0, 16),
BackgroundTransparency = 1,
Font = Enum.Font.Michroma,
Text = "RADIO — Press [N] to Toggle Menu.",
TextColor3 = Color3.fromRGB(110, 110, 110),
TextSize = 15,
TextXAlignment = Enum.TextXAlignment.Center,
TextTruncate = Enum.TextTruncate.AtEnd,
LayoutOrder = 6
}, contentFrame)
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
local extraH = math.max(0, currentH - 705)
songList.Size = UDim2.new(1, 0, 0, math.clamp(185 + extraH, 130, 520))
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
-- 4 Edges (^ for top, v for bottom, < for left, > for right)
createResizeHandle("Top", UDim2.new(1, -CORNER * 2, 0, EDGE), UDim2.new(0.5, 0, 0, 0), Vector2.new(0.5, 0.5), {top = true, glyph = "^", rotation = 0})
createResizeHandle("Bottom", UDim2.new(1, -CORNER * 2, 0, EDGE), UDim2.new(0.5, 0, 1, 0), Vector2.new(0.5, 0.5), {bottom = true, glyph = "v", rotation = 0})
createResizeHandle("Left", UDim2.new(0, EDGE, 1, -CORNER * 2), UDim2.new(0, 0, 0.5, 0), Vector2.new(0.5, 0.5), {left = true, glyph = "<", rotation = 0})
createResizeHandle("Right", UDim2.new(0, EDGE, 1, -CORNER * 2), UDim2.new(1, 0, 0.5, 0), Vector2.new(0.5, 0.5), {right = true, glyph = ">", rotation = 0})
-- 4 Corners (◢ rotated to match each corner direction)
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
-- Keep replacement cursor locked onto exact pointer coordinates
if activeResizeMode then
updateCursorVisual(activeResizeMode, mousePos)
elseif hoveredResizeMode then
updateCursorVisual(hoveredResizeMode, mousePos)
end
-- Drag window via header
if draggingWindow and not activeResizeMode then
local delta = mousePos - windowDragStartMouse
local viewport = screenGui.AbsoluteSize
local size = mainFrame.AbsoluteSize
local clampedX = math.clamp(windowDragStartPos.X + delta.X, -size.X + 80, viewport.X - 80)
local clampedY = math.clamp(windowDragStartPos.Y + delta.Y, 0, viewport.Y - 60)
mainFrame.Position = UDim2.fromOffset(clampedX, clampedY)
return
end
-- Resize window via edges or corners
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
-- Resume directly from the paused TimePosition if this track was paused
if isPaused and soundObject.SoundId == currentTrack.id then
isPlaying = true
isPaused = false
soundObject.Volume = currentVolume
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
local function loadTrack(index, autoPlay)
if #currentLibrary == 0 then
return
end
if index > #currentLibrary then
index = 1
elseif index < 1 then
index = #currentLibrary
end
currentTrackIndex = index
currentTrack = currentLibrary[index]
trackTitle.Text = currentTrack.name
trackSubtitle.Text = currentTrack.artist
sourceLabel.Text = currentMode == "FAVOURITES" and "MY FAVOURITES" or "ROBLOX AUDIO"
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
if autoPlay then
playCurrentTrack()
end
end
local function togglePlay()
if isPlaying then
pauseCurrentTrack()
else
if not currentTrack then
loadTrack(1, false)
end
playCurrentTrack()
end
end
local function nextTrack()
if #currentLibrary == 0 then
return
end
local nextIndex
if isShuffle and #currentLibrary > 1 then
repeat
nextIndex = math.random(1, #currentLibrary)
until nextIndex ~= currentTrackIndex
else
nextIndex = currentTrackIndex + 1
end
loadTrack(nextIndex, true)
end
local function previousTrack()
if #currentLibrary == 0 then
return
end
loadTrack(currentTrackIndex - 1, true)
end
playPauseBtn.MouseButton1Click:Connect(togglePlay)
nextBtn.MouseButton1Click:Connect(nextTrack)
prevBtn.MouseButton1Click:Connect(previousTrack)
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
-- SONG LIST & CLICK-OUTSIDE HANDLER
--==================================================
local function isPointInsideGui(guiObject, point)
if not guiObject or not guiObject.Visible then
return false
end
local pos = guiObject.AbsolutePosition
local size = guiObject.AbsoluteSize
return point.X >= pos.X and point.X <= pos.X + size.X
and point.Y >= pos.Y and point.Y <= pos.Y + size.Y
end
local function updateLibraryHeader()
if currentMode == "FAVOURITES" then
libraryLabel.Text = string.format("MUSIC LIBRARY (%d FAVOURITES)", #favouriteLibrary)
else
local status = isScanPaused and "PAUSED" or "SCANNING..."
libraryLabel.Text = string.format("MUSIC LIBRARY (%d FOUND | %s)", #audioLibrary, status)
end
end
local function clearSongList()
for _, child in ipairs(songList:GetChildren()) do
if child:IsA("TextButton") or child:IsA("TextLabel") then
child:Destroy()
end
end
end
local function createTrackRow(index, track, order)
local button = create("TextButton", {
Size = UDim2.new(1, 0, 0, 34),
BackgroundColor3 = Color3.fromRGB(27, 31, 27),
Font = Enum.Font.Gotham,
Text = "  " .. track.name .. "   •   " .. track.artist,
TextColor3 = WHITE,
TextSize = 12,
TextXAlignment = Enum.TextXAlignment.Left,
TextTruncate = Enum.TextTruncate.AtEnd,
LayoutOrder = order,
ZIndex = 21
}, songList)
corner(button, 5)
button.MouseButton1Click:Connect(function()
songList.Visible = false
loadTrack(index, true)
end)
end
local function refreshSongList(query)
clearSongList()
query = (query or ""):lower()
local matches = 0
for index, track in ipairs(currentLibrary) do
local searchable = (
track.name .. " " ..
track.artist .. " " ..
track.id
):lower()
if query == "" or searchable:find(query, 1, true) then
matches += 1
createTrackRow(index, track, matches)
if matches >= MAX_VISIBLE_ROWS then
break
end
end
end
if matches == 0 then
create("TextLabel", {
Size = UDim2.new(1, 0, 0, 34),
BackgroundTransparency = 1,
Font = Enum.Font.Gotham,
Text = "No matching songs found",
TextColor3 = GREY,
TextSize = 12,
LayoutOrder = 1,
ZIndex = 21
}, songList)
end
end
local function registerScannedAudio(assetId, assetName)
local fullId = "rbxassetid://" .. tostring(assetId)
if seenAudioIds[fullId] then
return
end
seenAudioIds[fullId] = true
local newTrack = {
name = assetName,
artist = "Marketplace [" .. tostring(assetId) .. "]",
id = fullId
}
table.insert(audioLibrary, newTrack)
if currentMode == "LIBRARY" then
headerDirty = true
local currentRows = #songList:GetChildren()
if currentRows < MAX_VISIBLE_ROWS then
local query = (searchBox.Text or ""):lower()
local searchable = (newTrack.name .. " " .. newTrack.artist .. " " .. newTrack.id):lower()
if query == "" or searchable:find(query, 1, true) then
for _, child in ipairs(songList:GetChildren()) do
if child:IsA("TextLabel") then
child:Destroy()
end
end
createTrackRow(#audioLibrary, newTrack, #audioLibrary)
end
end
end
end
pauseScanBtn.MouseButton1Click:Connect(function()
isScanPaused = not isScanPaused
if isScanPaused then
pauseScanBtn.Text = "RESUME SCAN"
pauseScanBtn.TextColor3 = GREEN
pauseScanBtn.BackgroundColor3 = Color3.fromRGB(15, 45, 25)
else
pauseScanBtn.Text = "PAUSE SCAN"
pauseScanBtn.TextColor3 = AMBER
pauseScanBtn.BackgroundColor3 = Color3.fromRGB(45, 35, 15)
end
updateLibraryHeader()
end)
local function setMode(mode)
currentMode = mode
if mode == "FAVOURITES" then
currentLibrary = favouriteLibrary
modeButton.Text = "FAVOURITES ▼"
modeButton.TextColor3 = GREEN
pauseScanBtn.Visible = false
else
currentLibrary = audioLibrary
modeButton.Text = "LIBRARY ▼"
modeButton.TextColor3 = WHITE
pauseScanBtn.Visible = true
end
updateLibraryHeader()
searchBox.Text = ""
currentTrackIndex = 1
currentTrack = nil
soundObject:Stop()
isPlaying = false
isPaused = false
updatePlayButton()
trackTitle.Text = "Select a track"
trackSubtitle.Text = "Choose something from the library"
sourceLabel.Text = mode == "FAVOURITES" and "MY FAVOURITES" or "ROBLOX AUDIO"
timelineFill.Size = UDim2.new(0, 0, 1, 0)
timelineKnob.Position = UDim2.new(0, 0, 0.5, 0)
refreshSongList("")
songList.Visible = true
end
modeButton.MouseButton1Click:Connect(function()
if currentMode == "FAVOURITES" then
setMode("LIBRARY")
else
setMode("FAVOURITES")
end
end)
searchBox.Focused:Connect(function()
refreshSongList(searchBox.Text)
songList.Visible = true
end)
searchBox:GetPropertyChangedSignal("Text"):Connect(function()
if searchBox:IsFocused() then
refreshSongList(searchBox.Text)
songList.Visible = true
end
end)
-- Close the dropdown list immediately when clicking anywhere outside searchBox or songList
UserInputService.InputBegan:Connect(function(input)
if input.UserInputType == Enum.UserInputType.MouseButton1
or input.UserInputType == Enum.UserInputType.Touch then
if songList.Visible or searchBox:IsFocused() then
local clickPos = Vector2.new(input.Position.X, input.Position.Y)
local clickedSearch = isPointInsideGui(searchBox, clickPos)
local clickedList = isPointInsideGui(songList, clickPos)
if not clickedSearch and not clickedList then
songList.Visible = false
if searchBox:IsFocused() then
searchBox:ReleaseFocus(false) -- false = do NOT trigger Enter/autosearch
end
end
end
end
end)
--==================================================
-- CRASH-PROOF MULTI-BLOCK MARKETPLACE AUDIO SCANNER
--==================================================
local AUDIO_BLOCKS = {
1837467190,
1841647000,
1843260700,
1846088000,
9048375000,
9045766000,
}
task.spawn(function()
while screenGui.Parent do
if headerDirty and currentMode == "LIBRARY" then
headerDirty = false
updateLibraryHeader()
end
task.wait(0.3)
end
end)
for _, startCursor in ipairs(AUDIO_BLOCKS) do
local blockCursor = startCursor
task.spawn(function()
while screenGui.Parent do
if isScanPaused then
task.wait(0.25)
continue
end
local id = blockCursor
blockCursor += 1
local ok, info = pcall(function()
return MarketplaceService:GetProductInfo(id, Enum.InfoType.Asset)
end)
if not ok then
task.wait(1.2)
else
if info and info.AssetTypeId == 3 then
registerScannedAudio(id, info.Name)
end
task.wait(0.06)
end
end
end)
end
--==================================================
-- MARKETPLACE ID LOOKUP (ONLY ON ENTER KEY)
--==================================================
searchBox.FocusLost:Connect(function(enterPressed)
-- Do NOT hide songList when enterPressed is false, so clicking a track row works cleanly
if not enterPressed then
return
end
local query = searchBox.Text
local rawId = query:match("%d+")
if rawId and #rawId >= 5 then
songList.Visible = false
trackTitle.Text = "Checking audio..."
trackSubtitle.Text = "Fetching ID: " .. rawId
task.spawn(function()
local success, info = pcall(function()
return MarketplaceService:GetProductInfo(tonumber(rawId), Enum.InfoType.Asset)
end)
if success and info and info.AssetTypeId == 3 then
local newTrack = {
name = info.Name,
artist = "Marketplace Catalog",
id = "rbxassetid://" .. rawId
}
local found = false
for _, track in ipairs(currentLibrary) do
if track.id == newTrack.id then
found = true
break
end
end
if not found then
table.insert(currentLibrary, 1, newTrack)
end
updateLibraryHeader()
refreshSongList("")
loadTrack(1, true)
else
trackTitle.Text = "Invalid or Restricted ID"
trackSubtitle.Text = "Could not verify ID: " .. rawId
end
searchBox.Text = ""
end)
else
refreshSongList(query)
songList.Visible = true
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
-- Sync main radio window volume bar
volumeSliderFill.Size = UDim2.new(relative, 0, 1, 0)
volumeSliderFill.BackgroundColor3 = fillColor
volumeValLabel.Text = pct .. "%"
volumeValLabel.TextColor3 = labelColor
-- Sync phone-style floating HUD pill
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
-- Hold-to-repeat loop for Up / Down arrow volume adjustment with smooth acceleration
local heldVolumeDirection = 0 -- 1 = Up, -1 = Down, 0 = None
local holdSessionToken = 0
local function startVolumeHold(direction)
heldVolumeDirection = direction
holdSessionToken += 1
local session = holdSessionToken
-- Immediate single step on initial press
applyVolume(currentVolume + (direction * VOLUME_STEP), true)
task.spawn(function()
-- Brief pause before auto-repeat kicks in so quick taps only move 5%
task.wait(0.30)
local interval = 0.095 -- Starts around ~10.5 steps/sec
local minInterval = 0.030 -- Caps at ~33 steps/sec (decent, controllable max speed)
while screenGui.Parent
and isArrowControlsEnabled
and heldVolumeDirection == direction
and holdSessionToken == session do
if not searchBox:IsFocused() then
applyVolume(currentVolume + (direction * VOLUME_STEP), true)
end
task.wait(interval)
-- Gradually accelerate the repeat speed the longer the key is held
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
-- Hold-to-repeat loop for Comma (,) / Period (.) ±5s scrubbing with smooth acceleration
local heldSeekDirection = 0 -- 1 = Forward (.), -1 = Backward (,), 0 = None
local seekSessionToken = 0
local function startSeekHold(direction)
heldSeekDirection = direction
seekSessionToken += 1
local session = seekSessionToken
-- Immediate single 5s skip on initial press
skipSeconds(direction * SEEK_STEP_SECONDS)
task.spawn(function()
-- Brief pause before auto-repeat kicks in so quick taps only jump 5s
task.wait(0.30)
local interval = 0.16 -- Starts around ~6.25 skips/sec (31s/sec)
local minInterval = 0.045 -- Caps at ~22 skips/sec (110s/sec max scrub speed)
while screenGui.Parent
and isArrowControlsEnabled
and heldSeekDirection == direction
and seekSessionToken == session do
if not searchBox:IsFocused() then
skipSeconds(direction * SEEK_STEP_SECONDS)
end
task.wait(interval)
-- Gradually accelerate the repeat speed the longer the key is held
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
nextTrack()
else
isPlaying = false
isPaused = false
updatePlayButton()
end
end)
--==================================================
-- KEYBINDS (TOGGLE MENU + OPTIONAL KEY CONTROLS)
--==================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
if gameProcessed then
return
end
if input.KeyCode == TOGGLE_KEY then
menuVisible = not menuVisible
mainFrame.Visible = menuVisible
if not menuVisible then
songList.Visible = false
activeResizeMode = nil
hoveredResizeMode = nil
updateCursorVisual(nil)
end
return
end
if input.KeyCode == Enum.KeyCode.Escape then
songList.Visible = false
return
end
-- Key controls: Left/Right skip, Up/Down holdable volume, P pause/unpause, ,/. holdable ±5s seek
if isArrowControlsEnabled and not searchBox:IsFocused() then
if input.KeyCode == Enum.KeyCode.Left then
previousTrack()
elseif input.KeyCode == Enum.KeyCode.Right then
nextTrack()
elseif input.KeyCode == Enum.KeyCode.Up then
startVolumeHold(1)
elseif input.KeyCode == Enum.KeyCode.Down then
startVolumeHold(-1)
elseif input.KeyCode == Enum.KeyCode.P then
togglePlay()
elseif input.KeyCode == Enum.KeyCode.Comma then
startSeekHold(-1)
elseif input.KeyCode == Enum.KeyCode.Period then
startSeekHold(1)
end
end
end)
UserInputService.InputEnded:Connect(function(input)
if input.KeyCode == Enum.KeyCode.Up then
stopVolumeHold(1)
elseif input.KeyCode == Enum.KeyCode.Down then
stopVolumeHold(-1)
elseif input.KeyCode == Enum.KeyCode.Comma then
stopSeekHold(-1)
elseif input.KeyCode == Enum.KeyCode.Period then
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
setMode("FAVOURITES")
songList.Visible = false
print("[DevRadio] TeaVR's Radio initialized!")
print("[DevRadio] Press N to toggle the radio.")

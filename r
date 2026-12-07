
--==================================================
-- DEV RADIO
-- FULL CLIENT-SIDED LOCAL SCRIPT
-- FIXED POSITION + EXTRA TALL BACKGROUND
-- SEEKABLE TIMELINE
--==================================================

print("[DevRadio] Starting...")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--==================================================
-- CLEANUP
--==================================================

local oldGui = playerGui:FindFirstChild("DevRadioScreenGui")
if oldGui then oldGui:Destroy() end

local oldSound = SoundService:FindFirstChild("DevRadioSound")
if oldSound then oldSound:Destroy() end

--==================================================
-- CONFIGURATION
--==================================================

local TOGGLE_KEY = Enum.KeyCode.N

local audioLibrary = {
    {name = "Chillin' Vibes", artist = "Roblox", id = "rbxassetid://9048375376"},
    {name = "Lofi Study", artist = "Creator Marketplace", id = "rbxassetid://1843260738"},
    {name = "Upbeat Synthwave", artist = "RetroWave", id = "rbxassetid://1843261298"},
    {name = "Peaceful Acoustic", artist = "Ambient Dreams", id = "rbxassetid://1843258525"},
    {name = "Epic Adventure", artist = "Orchestral", id = "rbxassetid://1843303126"},
}

local favouriteLibrary = {
    {name = "Shiawase", artist = "Dion Timmer", id = "rbxassetid://5409360995"},
    {name = "Sevvend Clubstep", artist = "Favourite Songs", id = "rbxassetid://102334781149058"},
    {name = "Stalemate", artist = "KzX", id = "rbxassetid://99822006667169"},
    {name = "GD Gangster Rap", artist = "idk by who brooo", id = "rbxassetid://103193617601576"},
	{name = "Flow", artist = "Creo", id = "rbxassetid://138067100124118"},

}

local currentLibrary = audioLibrary
local currentTrackIndex = 1
local currentTrack = nil

local isPlaying = false
local isShuffle = false
local isLoop = false
local isAutoplay = true
local currentVolume = 0.75
local menuVisible = true
local currentMode = "FAVOURITES"

local draggingVolume = false
local draggingTimeline = false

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

--==================================================
-- SCREEN GUI
--==================================================

local screenGui = create("ScreenGui", {
    Name = "DevRadioScreenGui",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999999
}, playerGui)

-- Extra-tall background: 680 pixels
-- Fixed position: dragging disabled

local mainFrame = create("Frame", {
    Name = "MainFrame",
    Size = UDim2.new(0, 620, 0, 680),
    Position = UDim2.new(0.5, -310, 0.5, -340),
    BackgroundColor3 = DARK,
    BorderSizePixel = 0,
    Active = false,
    Draggable = false
}, screenGui)

corner(mainFrame, 12)
stroke(mainFrame, Color3.fromRGB(35, 40, 35), 1)

create("UIPadding", {
    PaddingTop = UDim.new(0, 24),
    PaddingBottom = UDim.new(0, 24),
    PaddingLeft = UDim.new(0, 28),
    PaddingRight = UDim.new(0, 28)
}, mainFrame)

create("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 18)
}, mainFrame)

--==================================================
-- HEADER
--==================================================

local header = create("Frame", {
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundTransparency = 1,
    LayoutOrder = 1
}, mainFrame)

create("TextLabel", {
    Size = UDim2.new(0, 200, 1, 0),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "📡 DEV RADIO",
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

--==================================================
-- NOW PLAYING
--==================================================

local nowPlaying = create("Frame", {
    Size = UDim2.new(1, 0, 0, 105),
    BackgroundTransparency = 1,
    LayoutOrder = 2
}, mainFrame)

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
    TextXAlignment = Enum.TextXAlignment.Left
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
    TextXAlignment = Enum.TextXAlignment.Left
}, nowPlaying)

--==================================================
-- PLAYBACK CONTROLS
--==================================================

local controls = create("Frame", {
    Size = UDim2.new(1, 0, 0, 36),
    Position = UDim2.new(0, 0, 0, 68),
    BackgroundTransparency = 1
}, nowPlaying)

local prevBtn = create("TextButton", {
    Size = UDim2.new(0, 24, 0, 24),
    Position = UDim2.new(0, 0, 0, 6),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "⏮",
    TextColor3 = WHITE,
    TextSize = 14
}, controls)

local playPauseBtn = create("TextButton", {
    Size = UDim2.new(0, 32, 0, 32),
    Position = UDim2.new(0, 34, 0, 2),
    BackgroundColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    Text = "▶",
    TextColor3 = Color3.fromRGB(15, 15, 15),
    TextSize = 14
}, controls)

corner(playPauseBtn, 16)

local nextBtn = create("TextButton", {
    Size = UDim2.new(0, 24, 0, 24),
    Position = UDim2.new(0, 78, 0, 6),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "⏭",
    TextColor3 = WHITE,
    TextSize = 14
}, controls)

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
    LayoutOrder = 3
}, mainFrame)

create("TextLabel", {
    Size = UDim2.new(0, 180, 0, 18),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "MUSIC LIBRARY",
    TextColor3 = GREY,
    TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left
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
    Size = UDim2.new(1, 0, 0, 150),
    Position = UDim2.new(0, 0, 0, 98),
    BackgroundColor3 = Color3.fromRGB(18, 21, 18),
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    Visible = false,
    ZIndex = 20
}, mainFrame)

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
    PaddingRight = UDim.new(0, 5)
}, songList)

--==================================================
-- VOLUME
--==================================================

local volumeSection = create("Frame", {
    Size = UDim2.new(1, 0, 0, 48),
    BackgroundTransparency = 1,
    LayoutOrder = 4
}, mainFrame)

create("TextLabel", {
    Size = UDim2.new(0, 100, 0, 20),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "Volume",
    TextColor3 = WHITE,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left
}, volumeSection)

local volumeValLabel = create("TextLabel", {
    Size = UDim2.new(0, 50, 0, 20),
    Position = UDim2.new(1, -50, 0, 0),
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
    Size = UDim2.new(currentVolume, 0, 1, 0),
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
    Size = UDim2.new(1, 0, 0, 120),
    BackgroundTransparency = 1,
    LayoutOrder = 5
}, mainFrame)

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
        Size = UDim2.new(0, 200, 1, 0),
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
    LayoutOrder = 6
}, mainFrame)

--==================================================
-- PLAYBACK LOGIC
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
    playPauseBtn.Text = isPlaying and "⏸" or "▶"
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

local function playCurrentTrack()
    if not currentTrack then
        return
    end

    isPlaying = true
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
-- SONG LIST
--==================================================

local function clearSongList()
    for _, child in ipairs(songList:GetChildren()) do
        if child:IsA("TextButton") or child:IsA("TextLabel") then
            child:Destroy()
        end
    end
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

            local button = create("TextButton", {
                Size = UDim2.new(1, -4, 0, 34),
                BackgroundColor3 = Color3.fromRGB(27, 31, 27),
                Font = Enum.Font.Gotham,
                Text = "  " .. track.name .. "   •   " .. track.artist,
                TextColor3 = WHITE,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = matches,
                ZIndex = 21
            }, songList)

            corner(button, 5)

            button.MouseButton1Click:Connect(function()
                songList.Visible = false
                loadTrack(index, true)
            end)
        end
    end

    if matches == 0 then
        create("TextLabel", {
            Size = UDim2.new(1, -4, 0, 34),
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

local function setMode(mode)
    currentMode = mode

    if mode == "FAVOURITES" then
        currentLibrary = favouriteLibrary
        modeButton.Text = "FAVOURITES ▼"
        modeButton.TextColor3 = GREEN
    else
        currentLibrary = audioLibrary
        modeButton.Text = "LIBRARY ▼"
        modeButton.TextColor3 = WHITE
    end

    searchBox.Text = ""
    currentTrackIndex = 1
    currentTrack = nil

    soundObject:Stop()
    isPlaying = false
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
    refreshSongList(searchBox.Text)
    songList.Visible = true
end)

--==================================================
-- MARKETPLACE ID LOOKUP
--==================================================

searchBox.FocusLost:Connect(function(enterPressed)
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
                return MarketplaceService:GetProductInfo(tonumber(rawId))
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
-- VOLUME SLIDER
--==================================================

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

    currentVolume = relativeX
    soundObject.Volume = currentVolume

    volumeSliderFill.Size = UDim2.new(relativeX, 0, 1, 0)
    volumeValLabel.Text = math.floor(relativeX * 100) .. "%"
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
        updatePlayButton()
    end
end)

--==================================================
-- KEYBIND
--==================================================

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then
        return
    end

    if input.KeyCode == TOGGLE_KEY then
        menuVisible = not menuVisible
        mainFrame.Visible = menuVisible
    end

    if input.KeyCode == Enum.KeyCode.Escape then
        songList.Visible = false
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

print("[DevRadio] Successfully initialized!")
print("[DevRadio] Fixed position enabled.")
print("[DevRadio] Extra-tall background enabled.")
print("[DevRadio] Timeline seeking enabled.")
print("[DevRadio] Favourite added: TIDAL WAVE")
print("[DevRadio] Press M to toggle the radio.")

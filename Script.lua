-- BANJO MUSIC PLAYER PRO (Roblox Lua / Luau)
-- Kompletny skrypt klienta z GUI pod Android i PC, biblioteką, edytorem, playlistami i obsługą PlayBanjo.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Usuwanie poprzedniej instancji GUI przy ponownym uruchomieniu
local GUI_NAME = "BanjoMusicPlayerPro_GUI"
local function cleanupPreviousGui()
	for _, container in ipairs({ PlayerGui, CoreGui }) do
		local ok, found = pcall(function()
			return container:FindFirstChild(GUI_NAME)
		end)
		if ok and found then
			found:Destroy()
		end
	end
end
cleanupPreviousGui()

-- Globalny token wyłączający stare instancje skryptu
local SESSION_ID = tostring(os.clock()) .. "_" .. tostring(math.random(100000, 999999))
shared.__BanjoPlayerProSession = SESSION_ID

local function isSessionActive()
	return shared.__BanjoPlayerProSession == SESSION_ID
end

-- ============================================================================
-- KONFIGURACJA I ZAPIS DANYCH
-- ============================================================================
local SAVE_FILE = "BanjoMusicPlayerPro_Save_v1.json"

local DEFAULT_SETTINGS = {
	tempo = 1.0,            -- mnożnik szybkości (0.5 - 2.5)
	noteDelay = 0.25,       -- bazowy odstęp między nutami (min. 0.1s)
	loop = false,
	shuffle = false,
	compactMode = false,
	uiVolume = 0.5,         -- 0.0 - 1.0 (lokalne audio GUI)
	notifications = true,
}

local DEFAULT_STATE = {
	settings = table.clone(DEFAULT_SETTINGS),
	favorites = {
		["Bella Ciao"] = true,
		["Megalovania"] = true,
		["Rickroll"] = true,
	},
	playlists = {
		["Ulubione Mix"] = { "Bella Ciao", "Seven Nation Army", "Megalovania" },
		["Święta"] = { "Jingle Bells", "We Wish You a Merry Christmas", "Silent Night" },
	},
	customSongs = {
		["Prosty Riff"] = {
			category = "Klasyczne",
			notes = { 1, 0, 3, 5, 0, 3, 2, 1 },
		},
	},
	history = {},
	lastSong = "Bella Ciao",
}

local function deepCopy(tbl)
	if type(tbl) ~= "table" then return tbl end
	local copy = {}
	for k, v in pairs(tbl) do
		copy[k] = deepCopy(v)
	end
	return copy
end

local HttpService = game:GetService("HttpService")

local function canUseFileIO()
	return type(isfile) == "function" and type(readfile) == "function" and type(writefile) == "function"
end

local function loadSaveData()
	local data = deepCopy(DEFAULT_STATE)
	if canUseFileIO() then
		local ok, exists = pcall(isfile, SAVE_FILE)
		if ok and exists then
			local rOk, raw = pcall(readfile, SAVE_FILE)
			if rOk and type(raw) == "string" and #raw > 0 then
				local dOk, decoded = pcall(function()
					return HttpService:JSONDecode(raw)
				end)
				if dOk and type(decoded) == "table" then
					if type(decoded.settings) == "table" then
						for k, v in pairs(DEFAULT_SETTINGS) do
							if decoded.settings[k] ~= nil then
								data.settings[k] = decoded.settings[k]
							end
						end
					end
					if type(decoded.favorites) == "table" then data.favorites = decoded.favorites end
					if type(decoded.playlists) == "table" then data.playlists = decoded.playlists end
					if type(decoded.customSongs) == "table" then data.customSongs = decoded.customSongs end
					if type(decoded.history) == "table" then data.history = decoded.history end
					if type(decoded.lastSong) == "string" then data.lastSong = decoded.lastSong end
				end
			end
		end
	elseif type(shared.__BanjoPlayerProFallbackSave) == "table" then
		data = deepCopy(shared.__BanjoPlayerProFallbackSave)
	end
	data.settings.noteDelay = math.max(0.1, tonumber(data.settings.noteDelay) or 0.25)
	data.settings.tempo = math.clamp(tonumber(data.settings.tempo) or 1.0, 0.5, 2.5)
	return data
end

local State = loadSaveData()

local function saveData()
	State.settings.noteDelay = math.max(0.1, tonumber(State.settings.noteDelay) or 0.25)
	if canUseFileIO() then
		local ok, encoded = pcall(function()
			return HttpService:JSONEncode(State)
		end)
		if ok and encoded then
			pcall(writefile, SAVE_FILE, encoded)
		end
	else
		shared.__BanjoPlayerProFallbackSave = deepCopy(State)
	end
end

-- ============================================================================
-- BIBLIOTEKA UTWORÓW (WARTOŚCI NUT: 1-5, PAUZY: 0)
-- ============================================================================
local SONGS = {
	-- Popularne
	["Bella Ciao"] = {
		category = "Popularne",
		notes = { 1, 2, 3, 1, 0, 1, 2, 3, 1, 0, 1, 2, 3, 4, 3, 2, 3, 2, 1, 0, 4, 3, 2, 1 },
	},
	["Seven Nation Army"] = {
		category = "Popularne",
		notes = { 1, 1, 3, 1, 5, 4, 3, 0, 1, 1, 3, 1, 5, 4, 3, 4, 3, 2 },
	},
	["Happy Birthday"] = {
		category = "Popularne",
		notes = { 1, 1, 2, 1, 4, 3, 0, 1, 1, 2, 1, 5, 4, 0, 1, 1, 5, 3, 4, 3, 2 },
	},
	["Golden Brown"] = {
		category = "Popularne",
		notes = { 1, 3, 5, 4, 3, 2, 0, 1, 3, 5, 4, 2, 3, 0, 2, 4, 5, 4, 3, 1 },
	},
	["Love Story"] = {
		category = "Popularne",
		notes = { 3, 3, 3, 2, 0, 1, 1, 1, 2, 0, 3, 3, 4, 5, 4, 3, 2, 1 },
	},

	-- Gry
	["Megalovania"] = {
		category = "Gry",
		notes = { 1, 1, 5, 4, 3, 2, 1, 2, 3, 0, 1, 1, 5, 4, 3, 2, 1, 2, 3 },
	},
	["Tetris Theme"] = {
		category = "Gry",
		notes = { 4, 2, 3, 5, 3, 2, 1, 1, 3, 5, 4, 3, 2, 2, 3, 4, 5, 3, 1, 1 },
	},
	["Super Mario Theme"] = {
		category = "Gry",
		notes = { 3, 3, 3, 0, 1, 3, 0, 5, 0, 0, 1, 0, 0 },
	},
	["Minecraft Theme"] = {
		category = "Gry",
		notes = { 2, 4, 5, 4, 2, 1, 0, 2, 4, 5, 3, 2, 1, 0 },
	},
	["Among Us Theme"] = {
		category = "Gry",
		notes = { 1, 3, 4, 5, 4, 3, 1, 0, 2, 3, 1 },
	},
	["Pirates of the Caribbean Theme"] = {
		category = "Gry",
		notes = { 1, 3, 4, 4, 0, 4, 5, 3, 3, 0, 3, 4, 2, 2, 3, 1 },
	},
	["Harry Potter Theme"] = {
		category = "Gry",
		notes = { 1, 4, 5, 4, 3, 5, 4, 2, 1, 4, 5, 4, 3, 5, 2, 3 },
	},

	-- Memy
	["Rickroll"] = {
		category = "Memy",
		notes = { 2, 3, 5, 3, 0, 5, 5, 4, 0, 2, 3, 5, 3, 4, 4, 3, 2, 1 },
	},
	["Linganguli Guli"] = {
		category = "Memy",
		notes = { 3, 4, 5, 5, 4, 3, 2, 1, 3, 5, 4, 2 },
	},
	["Never Gonna Give You Up"] = {
		category = "Memy",
		notes = { 1, 2, 4, 2, 5, 5, 4, 0, 1, 2, 4, 2, 4, 4, 3, 2, 1 },
	},

	-- Świąteczne
	["Jingle Bells"] = {
		category = "Świąteczne",
		notes = { 3, 3, 3, 0, 3, 3, 3, 0, 3, 5, 1, 2, 3, 0, 4, 4, 4, 4, 4, 3, 3, 3, 3, 2, 2, 3, 2, 5 },
	},
	["We Wish You a Merry Christmas"] = {
		category = "Świąteczne",
		notes = { 1, 4, 4, 5, 4, 3, 2, 2, 2, 5, 5, 1, 5, 4, 3, 1, 1, 2, 4, 3, 2, 1 },
	},
	["Silent Night"] = {
		category = "Świąteczne",
		notes = { 3, 4, 3, 1, 0, 3, 4, 3, 1, 0, 5, 5, 3, 0, 4, 4, 2, 0, 5, 3, 2, 1 },
	},

	-- Klasyczne (dodane dla pełnego pokrycia kategorii z punktu 4)
	["Ode to Joy"] = {
		category = "Klasyczne",
		notes = { 3, 3, 4, 5, 5, 4, 3, 2, 1, 1, 2, 3, 3, 2, 2, 0, 3, 3, 4, 5, 5, 4, 3, 2, 1, 1, 2, 3, 2, 1, 1 },
	},
}

local CATEGORIES = { "Wszystkie", "Popularne", "Gry", "Memy", "Klasyczne", "Świąteczne" }

local function getAllSongNames()
	local names = {}
	for name in pairs(SONGS) do
		table.insert(names, name)
	end
	for name in pairs(State.customSongs) do
		if not SONGS[name] then
			table.insert(names, name)
		end
	end
	table.sort(names)
	return names
end

local function getSongData(name)
	if SONGS[name] then
		return SONGS[name]
	end
	if State.customSongs[name] then
		return State.customSongs[name]
	end
	return nil
end

-- ============================================================================
-- MECHANIZM BANJO I REMOTEEVENT
-- ============================================================================
local function findBanjo()
	local character = LocalPlayer.Character
	if character then
		local banjoInChar = character:FindFirstChild("Banjo")
		if banjoInChar then
			return banjoInChar
		end
	end
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if backpack then
		local banjoInPack = backpack:FindFirstChild("Banjo")
		if banjoInPack then
			return banjoInPack
		end
	end
	return nil
end

local function getPlayBanjoRemote()
	local ok, remote = pcall(function()
		local rep = ReplicatedStorage:FindFirstChild("Shared")
		if not rep then return nil end
		local uni = rep:FindFirstChild("Universe")
		if not uni then return nil end
		local net = uni:FindFirstChild("Network")
		if not net then return nil end
		local reFolder = net:FindFirstChild("RemoteEvent")
		if not reFolder then return nil end
		return reFolder:FindFirstChild("PlayBanjo")
	end)
	if ok then return remote end
	return nil
end

local function fireBanjoNote(noteValue)
	if type(noteValue) ~= "number" or noteValue < 1 or noteValue > 5 then
		return false, "Nieprawidłowa nuta"
	end
	local banjo = findBanjo()
	if not banjo then
		return false, "Brak Banjo w Character/Backpack"
	end
	local remote = getPlayBanjoRemote()
	if not remote then
		return false, "Brak RemoteEvent PlayBanjo"
	end
	local ok, err = pcall(function()
		remote:FireServer(banjo, noteValue)
	end)
	if not ok then
		return false, tostring(err)
	end
	return true, nil
end

-- ============================================================================
-- BUDOWA GUI (CIEMNY MOTYW, POMARAŃCZ/ZŁOTO, ANDROID + PC)
-- ============================================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = GUI_NAME
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 999

local guiParentOk = pcall(function()
	ScreenGui.Parent = CoreGui
end)
if not guiParentOk then
	ScreenGui.Parent = PlayerGui
end

local COLORS = {
	bg = Color3.fromRGB(16, 15, 19),
	panel = Color3.fromRGB(26, 23, 29),
	card = Color3.fromRGB(36, 31, 39),
	cardHover = Color3.fromRGB(49, 41, 52),
	accent = Color3.fromRGB(255, 138, 28),
	gold = Color3.fromRGB(255, 200, 74),
	text = Color3.fromRGB(248, 245, 250),
	subtext = Color3.fromRGB(185, 175, 192),
	border = Color3.fromRGB(72, 58, 52),
	danger = Color3.fromRGB(224, 72, 72),
	success = Color3.fromRGB(78, 204, 128),
}

local Connections = {}
local function trackConn(conn)
	table.insert(Connections, conn)
	return conn
end

local function addCorner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 10)
	c.Parent = inst
	return c
end

local function addStroke(inst, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or COLORS.border
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function tween(inst, props, duration)
	local t = TweenService:Create(inst, TweenInfo.new(duration or 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- Pływająca ikona minimalizacji (🎵)
local MiniButton = Instance.new("TextButton")
MiniButton.Name = "MiniButton"
MiniButton.Size = UDim2.fromOffset(64, 64)
MiniButton.Position = UDim2.new(0.04, 0, 0.2, 0)
MiniButton.BackgroundColor3 = COLORS.accent
MiniButton.Text = "🎵"
MiniButton.TextSize = 30
MiniButton.TextColor3 = COLORS.bg
MiniButton.Font = Enum.Font.GothamBold
MiniButton.Visible = false
MiniButton.Active = true
MiniButton.Parent = ScreenGui
addCorner(MiniButton, 32)
addStroke(MiniButton, COLORS.gold, 2)

-- Główne okno
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.fromOffset(520, 620)
MainFrame.Position = UDim2.fromScale(0.5, 0.5)
MainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
MainFrame.BackgroundColor3 = COLORS.bg
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
addCorner(MainFrame, 16)
addStroke(MainFrame, COLORS.accent, 1.5)

local UIScale = Instance.new("UIScale")
UIScale.Parent = MainFrame

local function updateResponsiveLayout()
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1080, 1920)
	local isPortrait = vp.Y > vp.X
	local baseW = isPortrait and 420 or 620
	local baseH = isPortrait and 680 or 540
	local scaleX = (vp.X * 0.94) / baseW
	local scaleY = (vp.Y * 0.90) / baseH
	local scale = math.clamp(math.min(scaleX, scaleY), 0.55, 1.25)

	MainFrame.Size = UDim2.fromOffset(baseW, baseH)
	UIScale.Scale = scale
end

updateResponsiveLayout()
trackConn(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout))

-- Przeciąganie okna oraz ikony (Android + PC)
local function makeDraggable(frame, dragHandle)
	local dragging = false
	local dragInput = nil
	local dragStart = Vector2.zero
	local startPos = UDim2.new()

	trackConn(dragHandle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			dragInput = input

			local endedConn
			endedConn = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					if endedConn then endedConn:Disconnect() end
				end
			end)
		end
	end))

	trackConn(UserInputService.InputChanged:Connect(function(input)
		if dragging and input == dragInput then
			local delta = input.Position - dragStart
			local scale = (frame == MainFrame) and UIScale.Scale or 1
			frame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X / scale,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y / scale
			)
		end
	end))
end

-- Nagłówek
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 56)
Header.BackgroundColor3 = COLORS.panel
Header.BorderSizePixel = 0
Header.Parent = MainFrame
addCorner(Header, 16)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -130, 1, 0)
TitleLabel.Position = UDim2.fromOffset(14, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "BANJO MUSIC PLAYER PRO"
TitleLabel.TextColor3 = COLORS.gold
TitleLabel.TextSize = 17
TitleLabel.Font = Enum.Font.GothamBlack
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = Header

local MinimizeBtn = Instance.new("TextButton")
MinimizeBtn.Size = UDim2.fromOffset(44, 40)
MinimizeBtn.Position = UDim2.new(1, -98, 0.5, -20)
MinimizeBtn.BackgroundColor3 = COLORS.card
MinimizeBtn.Text = "—"
MinimizeBtn.TextColor3 = COLORS.text
MinimizeBtn.TextSize = 18
MinimizeBtn.Font = Enum.Font.GothamBold
MinimizeBtn.Parent = Header
addCorner(MinimizeBtn, 10)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.fromOffset(44, 40)
CloseBtn.Position = UDim2.new(1, -48, 0.5, -20)
CloseBtn.BackgroundColor3 = COLORS.danger
CloseBtn.Text = "✕"
CloseBtn.TextColor3 = COLORS.text
CloseBtn.TextSize = 16
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.Parent = Header
addCorner(CloseBtn, 10)

makeDraggable(MainFrame, Header)
makeDraggable(MiniButton, MiniButton)

-- Panel statusu na górze
local StatusCard = Instance.new("Frame")
StatusCard.Size = UDim2.new(1, -20, 0, 96)
StatusCard.Position = UDim2.fromOffset(10, 64)
StatusCard.BackgroundColor3 = COLORS.panel
StatusCard.Parent = MainFrame
addCorner(StatusCard, 12)
addStroke(StatusCard, COLORS.border, 1)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(1, -20, 0, 22)
StatusLabel.Position = UDim2.fromOffset(10, 6)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Status: Gotowy"
StatusLabel.TextColor3 = COLORS.accent
StatusLabel.TextSize = 13
StatusLabel.Font = Enum.Font.GothamBold
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.Parent = StatusCard

local SongInfoLabel = Instance.new("TextLabel")
SongInfoLabel.Size = UDim2.new(1, -20, 0, 22)
SongInfoLabel.Position = UDim2.fromOffset(10, 28)
SongInfoLabel.BackgroundTransparency = 1
SongInfoLabel.Text = "Utwór: " .. (State.lastSong or "Brak")
SongInfoLabel.TextColor3 = COLORS.text
SongInfoLabel.TextSize = 14
SongInfoLabel.Font = Enum.Font.GothamBold
SongInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
SongInfoLabel.Parent = StatusCard

local MetaLabel = Instance.new("TextLabel")
MetaLabel.Size = UDim2.new(1, -20, 0, 20)
MetaLabel.Position = UDim2.fromOffset(10, 50)
MetaLabel.BackgroundTransparency = 1
MetaLabel.Text = "Nuta: - | Zagrane: 0 | Czas: 0.0s"
MetaLabel.TextColor3 = COLORS.subtext
MetaLabel.TextSize = 12
MetaLabel.Font = Enum.Font.Gotham
MetaLabel.TextXAlignment = Enum.TextXAlignment.Left
MetaLabel.Parent = StatusCard

local ProgressBg = Instance.new("Frame")
ProgressBg.Size = UDim2.new(1, -20, 0, 10)
ProgressBg.Position = UDim2.fromOffset(10, 77)
ProgressBg.BackgroundColor3 = COLORS.card
ProgressBg.Parent = StatusCard
addCorner(ProgressBg, 5)

local ProgressFill = Instance.new("Frame")
ProgressFill.Size = UDim2.new(0, 0, 1, 0)
ProgressFill.BackgroundColor3 = COLORS.gold
ProgressFill.Parent = ProgressBg
addCorner(ProgressFill, 5)

-- Kontrolki odtwarzania
local ControlsRow = Instance.new("Frame")
ControlsRow.Size = UDim2.new(1, -20, 0, 48)
ControlsRow.Position = UDim2.fromOffset(10, 168)
ControlsRow.BackgroundTransparency = 1
ControlsRow.Parent = MainFrame

local ControlsLayout = Instance.new("UIListLayout")
ControlsLayout.FillDirection = Enum.FillDirection.Horizontal
ControlsLayout.Padding = UDim.new(0, 6)
ControlsLayout.Parent = ControlsRow

local function makeControlBtn(text, color)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.2, -5, 1, 0)
	b.BackgroundColor3 = color or COLORS.card
	b.Text = text
	b.TextColor3 = COLORS.text
	b.TextSize = 13
	b.Font = Enum.Font.GothamBold
	b.Parent = ControlsRow
	addCorner(b, 10)
	return b
end

local PlayBtn = makeControlBtn("▶ Play", COLORS.accent)
local PauseBtn = makeControlBtn("⏸ Pause", COLORS.card)
local ResumeBtn = makeControlBtn("⏯ Resume", COLORS.card)
local StopBtn = makeControlBtn("⏹ Stop", COLORS.card)
local LoopBtn = makeControlBtn("🔁 Loop", COLORS.card)

-- Pasek zakładek (przewijalny na Androidzie)
local TabsScroll = Instance.new("ScrollingFrame")
TabsScroll.Size = UDim2.new(1, -20, 0, 44)
TabsScroll.Position = UDim2.fromOffset(10, 224)
TabsScroll.BackgroundTransparency = 1
TabsScroll.ScrollBarThickness = 3
TabsScroll.ScrollingDirection = Enum.ScrollingDirection.X
TabsScroll.CanvasSize = UDim2.fromOffset(760, 0)
TabsScroll.Parent = MainFrame

local TabsLayout = Instance.new("UIListLayout")
TabsLayout.FillDirection = Enum.FillDirection.Horizontal
TabsLayout.Padding = UDim.new(0, 6)
TabsLayout.Parent = TabsScroll

local TAB_NAMES = { "Biblioteka", "Playlisty", "Ulubione", "Ręcznie", "Edytor", "Historia", "Ustawienia" }
local TabFrames = {}
local TabButtons = {}

local ContentArea = Instance.new("Frame")
ContentArea.Size = UDim2.new(1, -20, 1, -284)
ContentArea.Position = UDim2.fromOffset(10, 276)
ContentArea.BackgroundColor3 = COLORS.panel
ContentArea.Parent = MainFrame
addCorner(ContentArea, 12)
addStroke(ContentArea, COLORS.border, 1)

for _, name in ipairs(TAB_NAMES) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(104, 38)
	btn.BackgroundColor3 = COLORS.card
	btn.Text = name
	btn.TextColor3 = COLORS.subtext
	btn.TextSize = 13
	btn.Font = Enum.Font.GothamBold
	btn.Parent = TabsScroll
	addCorner(btn, 9)
	TabButtons[name] = btn

	local frame = Instance.new("ScrollingFrame")
	frame.Name = name .. "_Tab"
	frame.Size = UDim2.new(1, -12, 1, -12)
	frame.Position = UDim2.fromOffset(6, 6)
	frame.BackgroundTransparency = 1
	frame.ScrollBarThickness = 5
	frame.CanvasSize = UDim2.fromOffset(0, 0)
	frame.Visible = false
	frame.Parent = ContentArea
	TabFrames[name] = frame
end

local function switchTab(name)
	for _, tName in ipairs(TAB_NAMES) do
		local active = (tName == name)
		TabFrames[tName].Visible = active
		TabButtons[tName].BackgroundColor3 = active and COLORS.accent or COLORS.card
		TabButtons[tName].TextColor3 = active and COLORS.bg or COLORS.subtext
	end
end

for _, name in ipairs(TAB_NAMES) do
	trackConn(TabButtons[name].MouseButton1Click:Connect(function()
		switchTab(name)
	end))
end

--

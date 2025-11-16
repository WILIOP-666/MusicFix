local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Remotes = ReplicatedStorage:WaitForChild("ChipperMusicRemotes")
local GetFav = Remotes:WaitForChild("GetFavorites")
local SaveFav = Remotes:WaitForChild("SaveFavorites")
local GetCustom = Remotes:WaitForChild("GetCustomList")
local SaveCustom = Remotes:WaitForChild("SaveCustomList")
local GetAssetInfo = Remotes:WaitForChild("GetAssetInfo")
local AddToQueue = Remotes:WaitForChild("AddToQueue")
local SkipVote = Remotes:WaitForChild("SkipVote")
local SyncStatus = Remotes:WaitForChild("SyncStatus")
local GetPlaylist = Remotes:WaitForChild("GetPlaylist")

local player = Players.LocalPlayer
local gui = script.Parent
local mainFrame = gui:WaitForChild("MainFrame")

-- ✅ Ambil GROUPS dari server (hanya 1 sumber!)
local GROUPS = {}
local ok, serverGroups = pcall(function() return GetPlaylist:InvokeServer() end)
if ok and typeof(serverGroups) == "table" then
	GROUPS = serverGroups
else
	warn("[ChipperMusic] Gagal load playlist dari server!")
end

-- Volume Control
local volBox = mainFrame.NowPlayingFrame.MP2Volume
local vMinus = volBox.Minus
local vPercent = volBox.Percent
local vPlus = volBox.Plus

local function setLocalVol(v)
	v = math.clamp(tonumber(v) or 1, 0, 1)
	gui:SetAttribute("MP2_UserVolume", v)
	vPercent.Text = string.format("%d%%", math.floor(v * 100 + 0.5))

	-- 🔊 Apply volume to all ChipperMusicSound instances (with safety)
	for _, s in ipairs(game:GetService("Workspace"):GetChildren()) do
		if s:IsA("Sound") and s.Name == "ChipperMusicSound" then
			pcall(function()
				if s and s.Parent then
					s.Volume = v * 0.3
				end
			end)
		end
	end
end

local function initLocalVol()
	local v = tonumber(gui:GetAttribute("MP2_UserVolume")) or 1
	setLocalVol(v)
end

initLocalVol()

gui:GetAttributeChangedSignal("MP2_UserVolume"):Connect(function()
	local v = tonumber(gui:GetAttribute("MP2_UserVolume")) or 1
	vPercent.Text = string.format("%d%%", math.floor(v * 100 + 0.5))
end)

-- 🎵 Auto-apply volume to new sounds when they're created
game:GetService("Workspace").ChildAdded:Connect(function(child)
	if child:IsA("Sound") and child.Name == "ChipperMusicSound" then
		task.wait(0.1) -- Wait for sound to be fully initialized
		local v = tonumber(gui:GetAttribute("MP2_UserVolume")) or 1
		pcall(function()
			if child and child.Parent then
				child.Volume = v * 0.3
			end
		end)
	end
end)

vMinus.MouseButton1Click:Connect(function()
	local v = tonumber(gui:GetAttribute("MP2_UserVolume")) or 1
	setLocalVol(v - 0.1)
	vMinus.BackgroundColor3 = Color3.fromRGB(80, 180, 120)
	task.wait(0.1)
	vMinus.BackgroundColor3 = Color3.fromRGB(50, 52, 60)
end)

vPlus.MouseButton1Click:Connect(function()
	local v = tonumber(gui:GetAttribute("MP2_UserVolume")) or 1
	setLocalVol(v + 0.1)
	vPlus.BackgroundColor3 = Color3.fromRGB(80, 180, 120)
	task.wait(0.1)
	vPlus.BackgroundColor3 = Color3.fromRGB(50, 52, 60)
end)

-- ✅ TOPBAR ICON FIXED
local TopbarIcon = nil
local function safeRequire(m)
	if not m or not m:IsA("ModuleScript") then return nil end
	local ok, mod = pcall(require, m)
	return ok and mod or nil
end

local function findIconModule()
	local rs = ReplicatedStorage
	local c = rs:FindFirstChild("TopbarPlus")
	if c then
		if c:IsA("ModuleScript") then return c end
		local names = {"Icon","TopbarPlus","IconModule","Topbar_Icon"}
		for _,n in ipairs(names) do
			local m = c:FindFirstChild(n)
			if m and m:IsA("ModuleScript") then return m end
		end
	end
	local m = rs:FindFirstChild("Icon")
	if m and m:IsA("ModuleScript") then return m end
	return nil
end

do
	local IconModule = findIconModule()
	local Icon = safeRequire(IconModule)
	if Icon then
		local ok = pcall(function()
			local ctor = (typeof(Icon.new)=="function" and Icon.new) or (typeof(Icon.Icon)=="table" and typeof(Icon.Icon.new)=="function" and Icon.Icon.new)
			local i = ctor()
			if i.setName then pcall(function() i:setName("ChipperMusic") end) end
			if i.setLabel then pcall(function() i:setLabel("Music") end) end
			if i.align then pcall(function() i:align("Center") end) end
			
			-- ✅ PERBAIKAN: Gunakan bindToggleItem untuk toggle mainFrame
			if i.bindToggleItem then 
				pcall(function() i:bindToggleItem(mainFrame) end)
			end
			
			-- ✅ Atau manual dengan selected/deselected
			if i.selected then
				i.selected:Connect(function()
					mainFrame.Visible = true
				end)
			end
			if i.deselected then
				i.deselected:Connect(function()
					mainFrame.Visible = false
				end)
			end
			
			if i.bindToggleKey then pcall(function() i:bindToggleKey(Enum.KeyCode.M) end) end
			TopbarIcon = i
		end)
		if not ok then
			warn("[ChipperMusic] TopbarPlus gagal init")
		end
	else
		-- Fallback button
		local playerGui = player:WaitForChild("PlayerGui")
		local fallbackGui = Instance.new("ScreenGui")
		fallbackGui.Name = "ChipperMusic_IconFallback"
		fallbackGui.ResetOnSpawn = false
		fallbackGui.Parent = playerGui
		local btn = Instance.new("TextButton")
		btn.Text = "Music"
		btn.TextScaled = true
		btn.Size = UDim2.fromOffset(120, 36)
		btn.AnchorPoint = Vector2.new(0.5, 0)
		btn.Position = UDim2.new(0.5, 0, 0, 8)
		btn.BackgroundColor3 = Color3.fromRGB(70,130,255)
		btn.TextColor3 = Color3.new(1,1,1)
		btn.Parent = fallbackGui
		btn.Activated:Connect(function()
			mainFrame.Visible = not mainFrame.Visible
		end)
	end
end

-- Mobile detection & scale
local function isMobile()
	local success, platform = pcall(function() return UIS:GetPlatform() end)
	if success and (platform == Enum.Platform.IOS or platform == Enum.Platform.Android) then return true end
	local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920,1080)
	return UIS.TouchEnabled and (viewport.X < 1000 or viewport.Y < 1000) and not GuiService:IsTenFootInterface()
end

if isMobile() then
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.45
	uiScale.Parent = mainFrame
end

-- UI REFS & STATE
local leftScroll = mainFrame.LeftSection.LeftScroll
local searchBox = mainFrame.LeftSection.SearchFrame.SearchBox
local rightScroll = mainFrame.UserBox.RightScroll
local middleScroll = mainFrame.MiddleSection.MiddleScroll
local inputBox = mainFrame.LeftSection.InputFrame.InputBox
local submitBtn = mainFrame.LeftSection.InputFrame.SubmitButton
local nowPlayingLabel = mainFrame.NowPlayingFrame.NowPlayingLabel
local songIdLabel = mainFrame.NowPlayingFrame.SongID
local timeStart = mainFrame.NowPlayingFrame.TimeStart
local timeEnd = mainFrame.NowPlayingFrame.TimeEnd
local progressBar = mainFrame.NowPlayingFrame.ProgressBG.ProgressBar
local skipButton = mainFrame.NowPlayingFrame.SkipButton
local voteLabel = mainFrame.NowPlayingFrame.VoteLabel
local playerNameLabel = mainFrame.UserBox.PlayerName
local avatarImage = mainFrame.UserBox.Avatar
local closeButton = mainFrame:WaitForChild("CloseButton")

avatarImage.Image = "rbxthumb://type=AvatarHeadShot&id="..player.UserId.."&w=150&h=150"
playerNameLabel.Text = player.DisplayName

local favorites = {}
local customList = {}
local serverQueue = {}
local currentPlayingUid = nil

local function getAssetNameSync(id)
	local ok, data = pcall(function() return GetAssetInfo:InvokeServer(id) end)
	if ok and typeof(data)=="table" and data.name and #data.name>0 then return data.name end
	return nil
end

local function uiListContentY(container)
	local list = container:FindFirstChildOfClass("UIListLayout")
	return list and list.AbsoluteContentSize.Y or 0
end

local function clearLeft()
	for _, c in ipairs(leftScroll:GetChildren()) do
		if not c:IsA("UIListLayout") then c:Destroy() end
	end
end

local function saveFavoritesNow() SaveFav:FireServer(favorites) end
local function saveCustomNow() SaveCustom:FireServer(customList) end

local function createFavoriteItem(parent, songData)
	local item = Instance.new("Frame")
	item.Size = UDim2.new(1, -5, 0, 38)
	item.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
	item.BorderSizePixel = 0
	item.Parent = parent
	local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = item

	local icon = Instance.new("Frame")
	icon.Size = UDim2.new(0, 28, 0, 28)
	icon.Position = UDim2.new(0, 6, 0.5, -14)
	icon.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
	icon.BorderSizePixel = 0
	icon.Parent = item
	local ic = Instance.new("UICorner"); ic.CornerRadius = UDim.new(0, 4); ic.Parent = icon
	local iconLabel = Instance.new("TextLabel"); iconLabel.Size=UDim2.new(1,0,1,0); iconLabel.BackgroundTransparency=1; iconLabel.Text="♪"; iconLabel.TextSize=14; iconLabel.Parent=icon

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -120, 0, 18)
	nameLabel.Position = UDim2.new(0, 40, 0, 4)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = songData.name
	nameLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
	nameLabel.TextSize = 11
	nameLabel.Font = Enum.Font.GothamSemibold
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = item

	local idLabel = Instance.new("TextLabel")
	idLabel.Size = UDim2.new(1, -120, 0, 12)
	idLabel.Position = UDim2.new(0, 40, 0, 22)
	idLabel.BackgroundTransparency = 1
	idLabel.Text = "ID: " .. songData.id
	idLabel.TextColor3 = Color3.fromRGB(130, 130, 140)
	idLabel.TextSize = 8
	idLabel.Font = Enum.Font.Gotham
	idLabel.TextXAlignment = Enum.TextXAlignment.Left
	idLabel.Parent = item

	local addBtn = Instance.new("TextButton")
	addBtn.Size = UDim2.new(0, 28, 0, 28)
	addBtn.Position = UDim2.new(1, -34, 0.5, -14)
	addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
	addBtn.Text = "+"
	addBtn.TextSize = 16
	addBtn.Font = Enum.Font.GothamBold
	addBtn.BorderSizePixel = 0
	addBtn.Parent = item
	local ac = Instance.new("UICorner"); ac.CornerRadius=UDim.new(1,0); ac.Parent=addBtn

	local remBtn = Instance.new("TextButton")
	remBtn.Size = UDim2.new(0, 18, 0, 18)
	remBtn.Position = UDim2.new(0, -6, 0, -6)
	remBtn.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
	remBtn.Text = "x"
	remBtn.TextSize = 12
	remBtn.Font = Enum.Font.GothamBold
	remBtn.BorderSizePixel = 0
	remBtn.ZIndex = 4
	remBtn.Parent = item
	local rc = Instance.new("UICorner"); rc.CornerRadius=UDim.new(1,0); rc.Parent=remBtn

	addBtn.MouseButton1Click:Connect(function()
		AddToQueue:FireServer(songData.name, songData.id, true)
		addBtn.BackgroundColor3 = Color3.fromRGB(50, 255, 100); task.wait(0.2); addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
	end)

	remBtn.MouseButton1Click:Connect(function()
		for i, fav in ipairs(favorites) do
			if fav.id == songData.id then table.remove(favorites, i); break end
		end
		updateFavorites(); saveFavoritesNow()
	end)
end

function updateFavorites()
	for _, child in ipairs(rightScroll:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	for _, song in ipairs(favorites) do
		createFavoriteItem(rightScroll, song)
	end
	rightScroll.CanvasSize = UDim2.new(0, 0, 0, uiListContentY(rightScroll) + 5)
end

local function createQueueItem(parent, entry)
	local item = Instance.new("Frame")
	item.Size = UDim2.new(1, -5, 0, 38)
	item.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
	item.BorderSizePixel = 0
	item.Parent = parent
	item:SetAttribute("uid", entry.uid)
	local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = item

	local icon = Instance.new("Frame")
	icon.Size = UDim2.new(0, 28, 0, 28)
	icon.Position = UDim2.new(0, 6, 0.5, -14)
	icon.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
	icon.BorderSizePixel = 0
	icon.Parent = item
	local ic = Instance.new("UICorner"); ic.CornerRadius = UDim.new(0, 4); ic.Parent = icon
	local iconLabel = Instance.new("TextLabel"); iconLabel.Size=UDim2.new(1,0,1,0); iconLabel.BackgroundTransparency=1; iconLabel.Text="♪"; iconLabel.TextSize=14; iconLabel.Parent=icon

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Size = UDim2.new(1, -120, 0, 18)
	nameLabel.Position = UDim2.new(0, 40, 0, 4)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = entry.name
	nameLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
	nameLabel.TextSize = 11
	nameLabel.Font = Enum.Font.GothamSemibold
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = item

	local idLabel = Instance.new("TextLabel")
	idLabel.Size = UDim2.new(1, -120, 0, 12)
	idLabel.Position = UDim2.new(0, 40, 0, 22)
	idLabel.BackgroundTransparency = 1
	idLabel.Text = "ID: " .. entry.id
	idLabel.TextColor3 = Color3.fromRGB(130, 130, 140)
	idLabel.TextSize = 8
	idLabel.Font = Enum.Font.Gotham
	idLabel.TextXAlignment = Enum.TextXAlignment.Left
	idLabel.Parent = item

	local statusText = ""
	local statusColor = Color3.fromRGB(200,200,200)
	if entry.uid == currentPlayingUid then
		statusText = "PLAYING"
		statusColor = Color3.fromRGB(90,220,120)
	elseif entry.status == "checking" then
		statusText = "CHECK"
	elseif entry.status == "success" then
		statusText = "SUCCESS"
		statusColor = Color3.fromRGB(80,255,120)
	elseif entry.status == "verified" then
		statusText = ""
	elseif entry.status == "private" then
		statusText = "PRIVATE"
		statusColor = Color3.fromRGB(255,80,80)
	end

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "Status"
	statusLabel.Size = UDim2.new(0, 70, 0, 16)
	statusLabel.Position = UDim2.new(1, -110, 0.5, -8)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = statusText
	statusLabel.TextColor3 = statusColor
	statusLabel.TextSize = 9
	statusLabel.Font = Enum.Font.GothamBold
	statusLabel.Parent = item

	local loveBtn = Instance.new("TextButton")
	loveBtn.Size = UDim2.new(0, 28, 0, 28)
	loveBtn.Position = UDim2.new(1, -34, 0.5, -14)
	loveBtn.BackgroundColor3 = Color3.fromRGB(255, 80, 100)
	loveBtn.Text = "♥"
	loveBtn.TextSize = 14
	loveBtn.Font = Enum.Font.GothamBold
	loveBtn.BorderSizePixel = 0
	loveBtn.Parent = item
	local lc = Instance.new("UICorner"); lc.CornerRadius=UDim.new(1,0); lc.Parent=loveBtn

	loveBtn.MouseButton1Click:Connect(function()
		for _, fav in ipairs(favorites) do
			if fav.id == entry.id then return end
		end
		table.insert(favorites, {name=entry.name, id=entry.id})
		updateFavorites(); saveFavoritesNow()
		loveBtn.BackgroundColor3 = Color3.fromRGB(50, 255, 100); task.wait(0.3); loveBtn.BackgroundColor3 = Color3.fromRGB(255, 80, 100)
	end)
end

local function refreshPlayingBadges()
	for _, item in ipairs(middleScroll:GetChildren()) do
		if item:IsA("Frame") then
			local status = item:FindFirstChild("Status")
			if status then
				local uid = item:GetAttribute("uid")
				if uid == currentPlayingUid then
					status.Text = "PLAYING"
					status.TextColor3 = Color3.fromRGB(90,220,120)
				elseif status.Text == "PLAYING" then
					status.Text = ""
				end
			end
		end
	end
end

function updateQueue()
	for _, child in ipairs(middleScroll:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	for _, entry in ipairs(serverQueue) do
		createQueueItem(middleScroll, entry)
	end
	middleScroll.CanvasSize = UDim2.new(0, 0, 0, uiListContentY(middleScroll) + 5)
end

local leftMode = "groups"
local currentGroupIndex = nil

local function addBackRow()
	local row = Instance.new("Frame"); row.Size = UDim2.new(1,-5,0,30); row.BackgroundTransparency=1; row.Parent=leftScroll
	local backBtn = Instance.new("TextButton")
	backBtn.Size = UDim2.new(1, -10, 1, 0); backBtn.Position = UDim2.new(0,5,0,0)
	backBtn.BackgroundColor3 = Color3.fromRGB(50, 52, 60)
	backBtn.Text = "← Back"
	backBtn.TextSize = 12; backBtn.Font = Enum.Font.GothamBold
	backBtn.BorderSizePixel = 0; backBtn.Parent = row
	local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0,6); bc.Parent = backBtn
	backBtn.MouseButton1Click:Connect(function()
		searchBox.Text = ""
		leftMode = "groups"; currentGroupIndex = nil
		showGroups()
	end)
end

function showGroups()
	leftMode = "groups"; currentGroupIndex = nil; clearLeft()

	do
		local item = Instance.new("Frame"); item.Size=UDim2.new(1,-5,0,38); item.BackgroundColor3=Color3.fromRGB(40,42,50); item.BorderSizePixel=0; item.Parent=leftScroll
		local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0,6); corner.Parent=item
		local icon = Instance.new("Frame"); icon.Size=UDim2.new(0,28,0,28); icon.Position=UDim2.new(0,6,0.5,-14); icon.BackgroundColor3=Color3.fromRGB(90,200,120); icon.BorderSizePixel=0; icon.Parent=item
		local ic = Instance.new("UICorner"); ic.CornerRadius=UDim.new(0,4); ic.Parent=icon
		local iconLabel = Instance.new("TextLabel"); iconLabel.Size=UDim2.new(1,0,1,0); iconLabel.BackgroundTransparency=1; iconLabel.Text="★"; iconLabel.TextSize=14; iconLabel.Parent=icon
		local nameLabel = Instance.new("TextLabel"); nameLabel.Size=UDim2.new(1,-60,1,0); nameLabel.Position=UDim2.new(0,40,0,0); nameLabel.BackgroundTransparency=1; nameLabel.Text="Custom List"; nameLabel.TextColor3=Color3.fromRGB(230,230,235); nameLabel.TextSize=12; nameLabel.Font=Enum.Font.GothamSemibold; nameLabel.TextXAlignment=Enum.TextXAlignment.Left; nameLabel.Parent=item
		local goBtn = Instance.new("TextButton"); goBtn.Size=UDim2.new(0,28,0,28); goBtn.Position=UDim2.new(1,-34,0.5,-14); goBtn.BackgroundColor3=Color3.fromRGB(50,52,60); goBtn.Text=">"; goBtn.TextSize=16; goBtn.Font=Enum.Font.GothamBold; goBtn.BorderSizePixel=0; goBtn.Parent=item
		local gc = Instance.new("UICorner"); gc.CornerRadius=UDim.new(1,0); gc.Parent=goBtn
		local function openCustom() leftMode="custom"; showCustomTracks() end
		item.InputBegan:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 then openCustom() end end)
		goBtn.MouseButton1Click:Connect(openCustom)
	end

	for idx, g in ipairs(GROUPS) do
		local item = Instance.new("Frame")
		item.Size = UDim2.new(1, -5, 0, 38)
		item.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
		item.BorderSizePixel = 0
		item.Parent = leftScroll
		local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = item

		local icon = Instance.new("Frame")
		icon.Size = UDim2.new(0, 28, 0, 28)
		icon.Position = UDim2.new(0, 6, 0.5, -14)
		icon.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
		icon.BorderSizePixel = 0
		icon.Parent = item
		local ic = Instance.new("UICorner"); ic.CornerRadius = UDim.new(0, 4); ic.Parent = icon
		local iconLabel = Instance.new("TextLabel"); iconLabel.Size=UDim2.new(1,0,1,0); iconLabel.BackgroundTransparency=1; iconLabel.Text="▦"; iconLabel.TextSize=14; iconLabel.Parent=icon

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(1, -60, 1, 0)
		nameLabel.Position = UDim2.new(0, 40, 0, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = g.name
		nameLabel.TextColor3 = Color3.fromRGB(230, 230, 235)
		nameLabel.TextSize = 12
		nameLabel.Font = Enum.Font.GothamSemibold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = item

		local goBtn = Instance.new("TextButton")
		goBtn.Size = UDim2.new(0, 28, 0, 28)
		goBtn.Position = UDim2.new(1, -34, 0.5, -14)
		goBtn.BackgroundColor3 = Color3.fromRGB(50, 52, 60)
		goBtn.Text = ">"
		goBtn.TextSize = 16
		goBtn.Font = Enum.Font.GothamBold
		goBtn.BorderSizePixel = 0
		goBtn.Parent = item
		local gc = Instance.new("UICorner"); gc.CornerRadius = UDim.new(1,0); gc.Parent = goBtn

		local function openGroup() leftMode = "tracks"; currentGroupIndex = idx; showGroupTracks(idx) end
		item.InputBegan:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 then openGroup() end end)
		goBtn.MouseButton1Click:Connect(openGroup)
	end
	leftScroll.CanvasSize = UDim2.new(0,0,0,uiListContentY(leftScroll)+5)
end

function showGroupTracks(idx)
	clearLeft(); addBackRow()
	local g = GROUPS[idx]

	local titleRow = Instance.new("TextLabel")
	titleRow.Size = UDim2.new(1, -10, 0, 22)
	titleRow.BackgroundTransparency = 1
	titleRow.Text = g.name
	titleRow.TextColor3 = Color3.fromRGB(200, 200, 210)
	titleRow.TextSize = 12
	titleRow.Font = Enum.Font.GothamBold
	titleRow.TextXAlignment = Enum.TextXAlignment.Left
	titleRow.Parent = leftScroll

	for _, t in ipairs(g.tracks) do
		local item = Instance.new("Frame")
		item.Size = UDim2.new(1, -5, 0, 38)
		item.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
		item.BorderSizePixel = 0
		item.Parent = leftScroll
		local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = item

		local icon = Instance.new("Frame")
		icon.Size = UDim2.new(0, 28, 0, 28)
		icon.Position = UDim2.new(0, 6, 0.5, -14)
		icon.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
		icon.BorderSizePixel = 0
		icon.Parent = item
		local ic = Instance.new("UICorner"); ic.CornerRadius = UDim.new(0, 4); ic.Parent = icon
		local iconLabel = Instance.new("TextLabel"); iconLabel.Size=UDim2.new(1,0,1,0); iconLabel.BackgroundTransparency=1; iconLabel.Text="♪"; iconLabel.TextSize=14; iconLabel.Parent=icon

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(1, -120, 0, 18)
		nameLabel.Position = UDim2.new(0, 40, 0, 4)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = t.name
		nameLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
		nameLabel.TextSize = 11
		nameLabel.Font = Enum.Font.GothamSemibold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Parent = item

		local idLabel = Instance.new("TextLabel")
		idLabel.Size = UDim2.new(1, -120, 0, 12)
		idLabel.Position = UDim2.new(0, 40, 0, 22)
		idLabel.BackgroundTransparency = 1
		idLabel.Text = "ID: " .. t.id
		idLabel.TextColor3 = Color3.fromRGB(130, 130, 140)
		idLabel.TextSize = 8
		idLabel.Font = Enum.Font.Gotham
		idLabel.TextXAlignment = Enum.TextXAlignment.Left
		idLabel.Parent = item

		local addBtn = Instance.new("TextButton")
		addBtn.Size = UDim2.new(0, 28, 0, 28)
		addBtn.Position = UDim2.new(1, -34, 0.5, -14)
		addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
		addBtn.Text = "+"
		addBtn.TextSize = 16
		addBtn.Font = Enum.Font.GothamBold
		addBtn.BorderSizePixel = 0
		addBtn.Parent = item
		local ac = Instance.new("UICorner"); ac.CornerRadius = UDim.new(1,0); ac.Parent = addBtn

		addBtn.MouseButton1Click:Connect(function()
			AddToQueue:FireServer(t.name, t.id, true)
			addBtn.BackgroundColor3 = Color3.fromRGB(50, 255, 100); task.wait(0.2); addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
		end)
	end

	leftScroll.CanvasSize = UDim2.new(0,0,0,uiListContentY(leftScroll)+5)
end

function showCustomTracks()
	clearLeft(); addBackRow()

	local titleRow = Instance.new("TextLabel")
	titleRow.Size = UDim2.new(1, -10, 0, 22)
	titleRow.BackgroundTransparency = 1
	titleRow.Text = "Custom List"
	titleRow.TextColor3 = Color3.fromRGB(200, 200, 210)
	titleRow.TextSize = 12
	titleRow.Font = Enum.Font.GothamBold
	titleRow.TextXAlignment = Enum.TextXAlignment.Left
	titleRow.Parent = leftScroll

	if #customList == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1,-10,0,18)
		empty.BackgroundTransparency = 1
		empty.Text = "Kosong. Tambahkan ID sukses."
		empty.TextColor3 = Color3.fromRGB(180,180,190)
		empty.TextSize = 11
		empty.Font = Enum.Font.Gotham
		empty.TextXAlignment = Enum.TextXAlignment.Left
		empty.Parent = leftScroll
	end

	for _, t in ipairs(customList) do
		local item = Instance.new("Frame")
		item.Size = UDim2.new(1, -5, 0, 38)
		item.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
		item.BorderSizePixel = 0
		item.Parent = leftScroll
		local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = item

		local icon = Instance.new("Frame")
		icon.Size = UDim2.new(0, 28, 0, 28)
		icon.Position = UDim2.new(0, 6, 0.5, -14)
		icon.BackgroundColor3 = Color3.fromRGB(90, 200, 120)
		icon.BorderSizePixel = 0
		icon.Parent = item
		local ic = Instance.new("UICorner"); ic.CornerRadius = UDim.new(0, 4); ic.Parent = icon
		local iconLabel = Instance.new("TextLabel"); iconLabel.Size=UDim2.new(1,0,1,0); iconLabel.BackgroundTransparency=1; iconLabel.Text="★"; iconLabel.TextSize=14; iconLabel.Parent=icon

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(1, -120, 0, 18)
		nameLabel.Position = UDim2.new(0, 40, 0, 4)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = t.name
		nameLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
		nameLabel.TextSize = 11
		nameLabel.Font = Enum.Font.GothamSemibold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Parent = item

		local idLabel = Instance.new("TextLabel")
		idLabel.Size = UDim2.new(1, -120, 0, 12)
		idLabel.Position = UDim2.new(0, 40, 0, 22)
		idLabel.BackgroundTransparency = 1
		idLabel.Text = "ID: " .. t.id
		idLabel.TextColor3 = Color3.fromRGB(130, 130, 140)
		idLabel.TextSize = 8
		idLabel.Font = Enum.Font.Gotham
		idLabel.TextXAlignment = Enum.TextXAlignment.Left
		idLabel.Parent = item

		local addBtn = Instance.new("TextButton")
		addBtn.Size = UDim2.new(0, 28, 0, 28)
		addBtn.Position = UDim2.new(1, -34, 0.5, -14)
		addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
		addBtn.Text = "+"
		addBtn.TextSize = 16
		addBtn.Font = Enum.Font.GothamBold
		addBtn.BorderSizePixel = 0
		addBtn.Parent = item
		local ac = Instance.new("UICorner"); ac.CornerRadius = UDim.new(1,0); ac.Parent = addBtn

		addBtn.MouseButton1Click:Connect(function()
			AddToQueue:FireServer(t.name, t.id, true)
			addBtn.BackgroundColor3 = Color3.fromRGB(50, 255, 100); task.wait(0.2); addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
		end)
	end

	leftScroll.CanvasSize = UDim2.new(0,0,0,uiListContentY(leftScroll)+5)
end

function showSearchResults(q)
	clearLeft(); addBackRow()
	local titleRow = Instance.new("TextLabel")
	titleRow.Size = UDim2.new(1, -10, 0, 22)
	titleRow.BackgroundTransparency = 1
	titleRow.Text = "Search: \""..q.."\""
	titleRow.TextColor3 = Color3.fromRGB(200,200,210)
	titleRow.TextSize = 12
	titleRow.Font = Enum.Font.GothamBold
	titleRow.TextXAlignment = Enum.TextXAlignment.Left
	titleRow.Parent = leftScroll

	local lower = string.lower(q)
	local playlist = {}
	for _, g in ipairs(GROUPS) do
		for _, t in ipairs(g.tracks or {}) do
			table.insert(playlist, {name=t.name, id=t.id})
		end
	end
	for _, t in ipairs(customList) do
		table.insert(playlist, {name=t.name, id=t.id})
	end

	for _, t in ipairs(playlist) do
		if string.find(string.lower(t.name), lower, 1, true) then
			local item = Instance.new("Frame")
			item.Size = UDim2.new(1, -5, 0, 38)
			item.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
			item.BorderSizePixel = 0
			item.Parent = leftScroll
			local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 6); corner.Parent = item

			local icon = Instance.new("Frame")
			icon.Size = UDim2.new(0, 28, 0, 28)
			icon.Position = UDim2.new(0, 6, 0.5, -14)
			icon.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
			icon.BorderSizePixel = 0
			icon.Parent = item
			local ic = Instance.new("UICorner"); ic.CornerRadius = UDim.new(0, 4); ic.Parent = icon
			local iconLabel = Instance.new("TextLabel"); iconLabel.Size=UDim2.new(1,0,1,0); iconLabel.BackgroundTransparency=1; iconLabel.Text="♪"; iconLabel.TextSize=14; iconLabel.Parent=icon

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Size = UDim2.new(1, -120, 0, 18)
			nameLabel.Position = UDim2.new(0, 40, 0, 4)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Text = t.name
			nameLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
			nameLabel.TextSize = 11
			nameLabel.Font = Enum.Font.GothamSemibold
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
			nameLabel.Parent = item

			local idLabel = Instance.new("TextLabel")
			idLabel.Size = UDim2.new(1, -120, 0, 12)
			idLabel.Position = UDim2.new(0, 40, 0, 22)
			idLabel.BackgroundTransparency = 1
			idLabel.Text = "ID: " .. t.id
			idLabel.TextColor3 = Color3.fromRGB(130, 130, 140)
			idLabel.TextSize = 8
			idLabel.Font = Enum.Font.Gotham
			idLabel.TextXAlignment = Enum.TextXAlignment.Left
			idLabel.Parent = item

			local addBtn = Instance.new("TextButton")
			addBtn.Size = UDim2.new(0, 28, 0, 28)
			addBtn.Position = UDim2.new(1, -34, 0.5, -14)
			addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
			addBtn.Text = "+"
			addBtn.TextSize = 16
			addBtn.Font = Enum.Font.GothamBold
			addBtn.BorderSizePixel = 0
			addBtn.Parent = item
			local ac = Instance.new("UICorner"); ac.CornerRadius = UDim.new(1,0); ac.Parent = addBtn

			addBtn.MouseButton1Click:Connect(function()
				AddToQueue:FireServer(t.name, t.id, true)
				addBtn.BackgroundColor3 = Color3.fromRGB(50, 255, 100); task.wait(0.2); addBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
			end)
		end
	end

	leftScroll.CanvasSize = UDim2.new(0,0,0,uiListContentY(leftScroll)+5)
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local q = (searchBox.Text or ""):gsub("^%s+",""):gsub("%s+$","")
	if q ~= "" then
		leftMode = "search"
		showSearchResults(q)
	else
		if leftMode == "search" then leftMode = "groups" end
		if leftMode == "custom" then showCustomTracks()
		elseif currentGroupIndex then showGroupTracks(currentGroupIndex)
		else showGroups() end
	end
end)

local pendingCustomIds = {}

local function submitInput()
	local musicId = (inputBox.Text or ""):gsub("%s+", "")
	if musicId ~= "" and tonumber(musicId) then
		local real = getAssetNameSync(musicId) or ("Custom Song - "..musicId)
		AddToQueue:FireServer(real, musicId, false)
		pendingCustomIds[musicId] = {name = real, id = musicId}
		inputBox.Text = ""
		submitBtn.BackgroundColor3 = Color3.fromRGB(200, 200, 100); task.wait(0.2); submitBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
	else
		submitBtn.BackgroundColor3 = Color3.fromRGB(255, 80, 80); task.wait(0.2); submitBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 255)
	end
end

submitBtn.MouseButton1Click:Connect(submitInput)
inputBox.FocusLost:Connect(function(enterPressed) if enterPressed then submitInput() end end)

skipButton.MouseButton1Click:Connect(function()
	SkipVote:FireServer()
end)

SyncStatus.OnClientEvent:Connect(function(status)
	if status.success == "verified" and status.verifiedId then
		if pendingCustomIds[status.verifiedId] then
			local pendingSong = pendingCustomIds[status.verifiedId]
			local exists = false
			for _, v in ipairs(customList) do
				if v.id == status.verifiedId then exists = true; break end
			end
			if not exists then
				task.spawn(function()
					local realName = getAssetNameSync(status.verifiedId)
					if realName and realName ~= "" then
						pendingSong.name = realName
					end
					table.insert(customList, pendingSong)
					saveCustomNow()
					if leftMode == "custom" then showCustomTracks() end
				end)
			end
			pendingCustomIds[status.verifiedId] = nil
		end
	end
	
	if status.error == "private" and status.failedId then
		pendingCustomIds[status.failedId] = nil
	end
	
	if status.queue then
		serverQueue = status.queue
		updateQueue()
	end
	
	if status.currentId then
		local oldUid = currentPlayingUid
		currentPlayingUid = status.currentUid
		songIdLabel.Text = status.currentId
		
		if status.currentUid then
			for _, entry in ipairs(serverQueue) do
				if entry.uid == status.currentUid then
					nowPlayingLabel.Text = entry.name
					break
				end
			end
		else
			nowPlayingLabel.Text = "Random Song"
		end
		
		if oldUid ~= currentPlayingUid then
			refreshPlayingBadges()
		end
	end
	
	if status.skipVotes then
		voteLabel.Text = status.skipVotes .. "/10"
	end
	
	if status.timeLen and status.timeLen > 0 then
		local p = math.clamp(status.timePos / status.timeLen, 0, 1)
		progressBar.Size = UDim2.new(p, 0, 1, 0)
		local function mmss(s) return string.format("%d:%02d", math.floor(s/60), math.floor(s%60)) end
		timeStart.Text = mmss(status.timePos)
		timeEnd.Text = mmss(status.timeLen)
	end
end)

closeButton.MouseButton1Click:Connect(function()
	mainFrame.Visible = false
end)

-- DRAGGING
local dragging = false
local dragStart, startPos
local header = mainFrame.Header
header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true; dragStart = input.Position; startPos = mainFrame.Position
		input.Changed:Connect(function() if input.UserInputState == Enum.UserInputState.End then dragging = false end end)
	end
end)

UIS.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local d = input.Position - dragStart
		mainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

-- HOTKEY M
UIS.InputBegan:Connect(function(input, gpe)
	if not gpe and input.KeyCode == Enum.KeyCode.M then
		mainFrame.Visible = not mainFrame.Visible
	end
end)

local okFav, dataFav = pcall(function() return GetFav:InvokeServer() end)
favorites = (okFav and typeof(dataFav)=="table") and dataFav or {}

local okCus, dataCus = pcall(function() return GetCustom:InvokeServer() end)
customList = (okCus and typeof(dataCus)=="table") and dataCus or {}

updateFavorites()
showGroups()

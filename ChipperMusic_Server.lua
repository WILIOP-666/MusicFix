local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local REMOTES = ReplicatedStorage:WaitForChild("ChipperMusicRemotes")
local GetFav = REMOTES:WaitForChild("GetFavorites")
local SaveFav = REMOTES:WaitForChild("SaveFavorites")
local GetCustom = REMOTES:WaitForChild("GetCustomList")
local SaveCustom = REMOTES:WaitForChild("SaveCustomList")
local GetAssetInfo = REMOTES:WaitForChild("GetAssetInfo")
local AddToQueue = REMOTES:WaitForChild("AddToQueue")
local SkipVote = REMOTES:WaitForChild("SkipVote")
local SyncStatus = REMOTES:WaitForChild("SyncStatus")
local GetQueue = REMOTES:WaitForChild("GetQueue")
local GetPlaylist = REMOTES:WaitForChild("GetPlaylist")

local dsFav = DataStoreService:GetDataStore("ChipperMusic_FavoritesV1")
local dsCustom = DataStoreService:GetDataStore("ChipperMusic_CustomListV1")

local lastFav = {}
local lastCustom = {}
local assetNameCache = {}

local queue = {}
local sound = nil
local soundEndedConnection = nil
local skipVotes = {}
local currentSongId = nil
local currentPlayingUid = nil
local uidCounter = 0
local isPlayingSong = false

-- ✅ EDIT LAGU DI SINI (HANYA 1 TEMPAT!)
local GROUPS = {
	{
		name = "Chipper Remix",
		tracks = {
			{name = "Mejikuhibiniu Remix", id = "79960098690922"},
			{name = "DJ phut hon indo", id = "85427648559465"},
		}
	},
	{
		name = "DJ 2",
		tracks = {
			{name = "DJ Arab - Tembak Langit", id = "85533399648515"},
			{name = "DJ Tabola Bale", id = "104207837699519"},
			{name = "Temix Pasobeso", id = "114138177515042"},
			{name = "JJ WORLD MENGKANE", id = "90145710334449"},
		}
	},
}

-- ✅ NEW: Kirim playlist ke client
GetPlaylist.OnServerInvoke = function(player)
	return GROUPS
end

local function newUid() uidCounter += 1; return uidCounter end

local function keyFav(uid) return "fav_"..tostring(uid) end
local function keyCus(uid) return "custom_"..tostring(uid) end

local function sanitize(list)
	local safe = {}
	if typeof(list) ~= "table" then return safe end
	for _, item in ipairs(list) do
		if typeof(item) == "table" then
			local name = tostring(item.name or "")
			local id = tostring(item.id or "")
			if name ~= "" and id ~= "" then
				table.insert(safe, {name = name, id = id})
				if #safe >= 300 then break end
			end
		end
	end
	return safe
end

local function loadList(ds, key)
	local ok, data = pcall(function() return ds:GetAsync(key) end)
	if ok and typeof(data) == "table" then return sanitize(data) end
	return {}
end

local function saveList(ds, key, list)
	local data = sanitize(list)
	local ok, err = pcall(function() ds:SetAsync(key, data) end)
	if not ok then warn("DataStore save failed for "..key..": "..tostring(err)) end
end

GetFav.OnServerInvoke = function(player)
	local data = loadList(dsFav, keyFav(player.UserId))
	lastFav[player.UserId] = data
	return data
end

SaveFav.OnServerEvent:Connect(function(player, list)
	list = sanitize(list)
	lastFav[player.UserId] = list
	saveList(dsFav, keyFav(player.UserId), list)
end)

GetCustom.OnServerInvoke = function(player)
	local data = loadList(dsCustom, keyCus(player.UserId))
	lastCustom[player.UserId] = data
	return data
end

SaveCustom.OnServerEvent:Connect(function(player, list)
	list = sanitize(list)
	lastCustom[player.UserId] = list
	saveList(dsCustom, keyCus(player.UserId), list)
end)

GetAssetInfo.OnServerInvoke = function(player, assetIdStr)
	local id = tonumber(assetIdStr)
	if not id or id <= 0 then return {name = ""} end
	if assetNameCache[id] then return {name = assetNameCache[id]} end
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(id, Enum.InfoType.Asset)
	end)
	if ok and info and typeof(info) == "table" and info.Name then
		assetNameCache[id] = tostring(info.Name)
		return {name = assetNameCache[id]}
	end
	return {name = ""}
end

Players.PlayerRemoving:Connect(function(player)
	if lastFav[player.UserId] then saveList(dsFav, keyFav(player.UserId), lastFav[player.UserId]) end
	if lastCustom[player.UserId] then saveList(dsCustom, keyCus(player.UserId), lastCustom[player.UserId]) end
end)

local function broadcastStatus()
	local status = {
		queue = queue,
		currentUid = currentPlayingUid,
		currentId = currentSongId,
		skipVotes = #skipVotes,
		timePos = sound and sound.TimePosition or 0,
		timeLen = sound and sound.TimeLength or 0,
		isPlaying = sound and sound.IsPlaying or false
	}
	SyncStatus:FireAllClients(status)
end

local function robustVerify(musicId, callback)
	task.spawn(function()
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. musicId
		s.Volume = 0
		s.Parent = Workspace
		local okPlay = pcall(function() s:Play() end)
		pcall(function() ContentProvider:PreloadAsync({s}) end)
		local t0 = os.clock()
		local loaded = false
		while os.clock() - t0 < 3.5 do
			if s.IsLoaded and s.TimeLength and s.TimeLength > 0 then loaded = true; break end
			task.wait(0.1)
		end
		pcall(function() s:Stop() end)
		s:Destroy()
		callback(loaded and okPlay)
	end)
end

local function findQueueIndexByUid(uid)
	for i, s in ipairs(queue) do if s.uid == uid then return i end end
end

local function removeFromQueueByUid(uid)
	local idx = findQueueIndexByUid(uid)
	if idx then table.remove(queue, idx); return true end
end

local playlist = {}
local function rebuildFlatPlaylist()
	playlist = {}
	for _, g in ipairs(GROUPS) do
		for _, t in ipairs(g.tracks or {}) do
			table.insert(playlist, {name=t.name, id=t.id})
		end
	end
end

local rng = Random.new()
local bag, bagIndex = {}, 0
local function rebuildBag()
	rebuildFlatPlaylist()
	bag = {}
	for i = 1, #playlist do bag[i] = i end
	for i = #bag, 2, -1 do
		local j = rng:NextInteger(1, i)
		bag[i], bag[j] = bag[j], bag[i]
	end
	bagIndex = 1
end

local function nextRandomSong()
	if #playlist == 0 then rebuildBag() end
	if #playlist == 0 then return nil end
	if bagIndex == 0 or bagIndex > #bag then rebuildBag() end
	local idx = bag[bagIndex]; bagIndex += 1
	return playlist[idx]
end

local function playSong(entry)
	-- 🔒 Prevent concurrent playSong calls
	if isPlayingSong then
		warn("[ChipperMusic] playSong already in progress, skipping duplicate call")
		return
	end
	isPlayingSong = true

	-- 🧹 Cleanup old sound and connections
	if soundEndedConnection then
		soundEndedConnection:Disconnect()
		soundEndedConnection = nil
	end

	if sound then
		pcall(function() sound:Stop() end)
		pcall(function() sound:Destroy() end)
		sound = nil
	end

	-- 🎵 Create new sound
	sound = Instance.new("Sound")
	sound.Name = "ChipperMusicSound"
	sound.SoundId = "rbxassetid://" .. entry.id
	sound.Volume = 0.3
	sound.Parent = Workspace

	currentSongId = entry.id
	currentPlayingUid = entry.uid
	skipVotes = {}

	if entry.status ~= "verified" then
		entry.status = "verified"
	end

	broadcastStatus()

	local ok = pcall(function() sound:Play() end)
	task.wait(0.5)

	-- ❌ Check if song failed to load
	if not ok or not sound or not sound.IsLoaded or sound.TimeLength == 0 then
		-- Cleanup failed sound
		if sound then
			pcall(function() sound:Stop() end)
			pcall(function() sound:Destroy() end)
			sound = nil
		end

		if currentPlayingUid then
			removeFromQueueByUid(currentPlayingUid)
		end

		isPlayingSong = false
		broadcastStatus()

		-- Play next song
		if #queue > 0 then
			playSong(queue[1])
		else
			local pick = nextRandomSong()
			if pick then
				pick.uid = nil
				pick.status = "verified"
				playSong(pick)
			end
		end
		return
	end

	-- 📝 Fetch real song name in background
	task.spawn(function()
		if not assetNameCache[tonumber(entry.id)] then
			local ok2, data = pcall(function() return MarketplaceService:GetProductInfo(tonumber(entry.id), Enum.InfoType.Asset) end)
			if ok2 and data and data.Name then
				local realName = tostring(data.Name)
				if realName ~= "" then
					entry.name = realName
					assetNameCache[tonumber(entry.id)] = realName
					broadcastStatus()
				end
			end
		end
	end)

	broadcastStatus()

	-- 🎧 Setup sound.Ended listener (only once!)
	soundEndedConnection = sound.Ended:Connect(function()
		isPlayingSong = false

		if currentPlayingUid then
			removeFromQueueByUid(currentPlayingUid)
		end

		-- Disconnect this connection since song ended
		if soundEndedConnection then
			soundEndedConnection:Disconnect()
			soundEndedConnection = nil
		end

		-- Play next song
		if #queue > 0 then
			playSong(queue[1])
		else
			local pick = nextRandomSong()
			if pick then
				pick.uid = nil
				pick.status = "verified"
				playSong(pick)
			end
		end

		broadcastStatus()
	end)

	-- Unlock after setup complete
	isPlayingSong = false
end

AddToQueue.OnServerEvent:Connect(function(player, songName, songId, skipVerification)
	local entry = {name = songName, id = songId, uid = newUid(), addedBy = player.Name, status = skipVerification and "verified" or "checking"}
	
	table.insert(queue, entry)
	broadcastStatus()
	
	if skipVerification then
		if sound and sound.IsPlaying and currentPlayingUid == nil then
			-- 🧹 Cleanup before playing new song
			if soundEndedConnection then
				soundEndedConnection:Disconnect()
				soundEndedConnection = nil
			end
			pcall(function() sound:Stop() end)
			playSong(queue[1])
		elseif not sound or not sound.IsPlaying then
			playSong(queue[1])
		else
			broadcastStatus()
		end
		return
	end
	
	task.spawn(function()
		local ok, data = pcall(function() return MarketplaceService:GetProductInfo(tonumber(songId), Enum.InfoType.Asset) end)
		if ok and data and data.Name then
			local realName = tostring(data.Name)
			if realName ~= "" and realName ~= entry.name then
				entry.name = realName
				assetNameCache[tonumber(songId)] = realName
				broadcastStatus()
			end
		end
	end)
	
	robustVerify(songId, function(valid)
		if not valid then
			entry.status = "private"
			broadcastStatus()
			task.wait(1)
			removeFromQueueByUid(entry.uid)
			SyncStatus:FireClient(player, {error = "private", failedId = songId})
			broadcastStatus()
			return
		end
		
		entry.status = "success"
		broadcastStatus()
		SyncStatus:FireClient(player, {success = "verified", verifiedId = songId})
		task.wait(1.5)
		entry.status = "verified"
		broadcastStatus()

		if sound and sound.IsPlaying and currentPlayingUid == nil then
			-- 🧹 Cleanup before playing new song
			if soundEndedConnection then
				soundEndedConnection:Disconnect()
				soundEndedConnection = nil
			end
			pcall(function() sound:Stop() end)
			playSong(queue[1])
		elseif not sound or not sound.IsPlaying then
			playSong(queue[1])
		else
			broadcastStatus()
		end
	end)
end)

SkipVote.OnServerEvent:Connect(function(player)
	local isOwner = (player.UserId == game.CreatorId)
	if isOwner then
		-- 🧹 Cleanup current song before skipping
		if soundEndedConnection then
			soundEndedConnection:Disconnect()
			soundEndedConnection = nil
		end
		if sound then
			pcall(function() sound:Stop() end)
		end

		if currentPlayingUid then
			removeFromQueueByUid(currentPlayingUid)
		end
		if #queue > 0 then
			playSong(queue[1])
		else
			local pick = nextRandomSong()
			if pick then playSong({name=pick.name, id=pick.id, uid=nil}) end
		end
	else
		if not table.find(skipVotes, player.UserId) then
			table.insert(skipVotes, player.UserId)
			if #skipVotes >= 10 then
				-- 🧹 Cleanup current song before skipping
				if soundEndedConnection then
					soundEndedConnection:Disconnect()
					soundEndedConnection = nil
				end
				if sound then
					pcall(function() sound:Stop() end)
				end

				if currentPlayingUid then
					removeFromQueueByUid(currentPlayingUid)
				end
				if #queue > 0 then
					playSong(queue[1])
				else
					local pick = nextRandomSong()
					if pick then playSong({name=pick.name, id=pick.id, uid=nil}) end
				end
			else
				broadcastStatus()
			end
		end
	end
end)

GetQueue.OnServerInvoke = function(player)
	return {
		queue = queue,
		currentUid = currentPlayingUid,
		currentId = currentSongId,
		skipVotes = #skipVotes
	}
end

task.spawn(function()
	while true do
		task.wait(2)
		if sound and sound.IsPlaying then
			broadcastStatus()
		end
	end
end)

task.wait(2)
rebuildBag()
local pick = nextRandomSong()
if pick then
	pick.uid = nil
	pick.status = "verified"
	playSong(pick)
end

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local DATASTORE_NAME = "TruckBattlesPlayerData"
local MAX_RETRIES = 6
local RETRY_YIELD = 2

local DEFAULT_DATA = {
    Cash = 0,
    Wins = 0,
    Scrap = 0,
    Level = 1,
}

local function deepCopy(tbl)
    local copy = {}
    for key, value in pairs(tbl) do
        if type(value) == "table" then
            copy[key] = deepCopy(value)
        else
            copy[key] = value
        end
    end

    return copy
end

local function mergeData(loadedData)
    local data = deepCopy(DEFAULT_DATA)

    if type(loadedData) ~= "table" then
        return data
    end

    for key, value in pairs(loadedData) do
        if data[key] ~= nil and type(value) == "number" then
            data[key] = value
        end
    end

    return data
end

local function createLeaderstatsFolder(player, data)
    local leaderstats = Instance.new("Folder")
    leaderstats.Name = "leaderstats"
    leaderstats.Parent = player

    for statName, statValue in pairs(data) do
        local valueObject = Instance.new("IntValue")
        valueObject.Name = statName
        valueObject.Value = statValue
        valueObject.Parent = leaderstats
    end

    return leaderstats
end

local function updateLeaderstats(leaderstats, data)
    for statName, statValue in pairs(data) do
        local valueObject = leaderstats:FindFirstChild(statName)
        if valueObject and valueObject:IsA("IntValue") then
            valueObject.Value = statValue
        end
    end
end

local function loadPlayerData(player, dataStore)
    for attempt = 1, MAX_RETRIES do
        local success, result = pcall(dataStore.GetAsync, dataStore, player.UserId)
        if success then
            return mergeData(result)
        end

        warn(string.format("[Truck Battles] Failed to load data for %s (attempt %d/%d): %s", player.Name, attempt, MAX_RETRIES, result))
        task.wait(RETRY_YIELD)
    end

    warn(string.format("[Truck Battles] Using default data for %s after repeated load failures.", player.Name))
    return deepCopy(DEFAULT_DATA)
end

local function savePlayerData(player, dataStore)
    local leaderstats = player:FindFirstChild("leaderstats")
    if not leaderstats then
        return true
    end

    local dataToSave = {}
    for _, valueObject in ipairs(leaderstats:GetChildren()) do
        if valueObject:IsA("IntValue") then
            dataToSave[valueObject.Name] = valueObject.Value
        end
    end

    for attempt = 1, MAX_RETRIES do
        local success, result = pcall(dataStore.SetAsync, dataStore, player.UserId, dataToSave)
        if success then
            return true
        end

        warn(string.format("[Truck Battles] Failed to save data for %s (attempt %d/%d): %s", player.Name, attempt, MAX_RETRIES, result))
        task.wait(RETRY_YIELD)
    end

    warn(string.format("[Truck Battles] Unable to save data for %s after repeated failures.", player.Name))
    return false
end

local PlayerDataStore = DataStoreService:GetDataStore(DATASTORE_NAME)

local function setupPlayer(player)
    local data = loadPlayerData(player, PlayerDataStore)
    local leaderstats = player:FindFirstChild("leaderstats") or createLeaderstatsFolder(player, data)

    updateLeaderstats(leaderstats, data)

    for statName, statValue in pairs(data) do
        player:SetAttribute(statName, statValue)
    end
end

Players.PlayerAdded:Connect(function(player)
    local success, message = pcall(setupPlayer, player)
    if not success then
        warn(string.format("[Truck Battles] Critical error while loading data for %s: %s", player.Name, message))
        player:Kick("Data failed to load. Please try rejoining.")
    end
end)

Players.PlayerRemoving:Connect(function(player)
    savePlayerData(player, PlayerDataStore)
end)

game:BindToClose(function()
    if RunService:IsStudio() then
        return
    end

    for _, player in ipairs(Players:GetPlayers()) do
        savePlayerData(player, PlayerDataStore)
    end
end)

return {
    DefaultData = deepCopy(DEFAULT_DATA),
    SavePlayerData = function(player)
        return savePlayerData(player, PlayerDataStore)
    end,
}

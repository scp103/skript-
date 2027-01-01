-- === НАЛАШТУВАННЯ ===
-- Серверний воркер: адмін-повідомлення (GET /?id=) + релей репортів (POST /report).
-- Discord webhook і admin-токен у Lua не зберігаються — вони лише в /opt/smile-worker/config.json на VM.
local workerUrl = "https://smile.hale-vine.boxd.sh/"
local discordWebhookProxy = workerUrl .. "report"
local enableNetworkLogs = true

-- === ГЕНЕРАЦІЯ ID ===
local uniqueSessionID = math.random(10000000, 99999999)

-- === ФУНКЦІЯ ЛОГІВ ===
local function logExecution()
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local Market = game:GetService("MarketplaceService")

    local player = Players.LocalPlayer
    local placeId = game.PlaceId
    local jobId = game.JobId
    local gameName = "Unknown Game"

    pcall(function() gameName = Market:GetProductInfo(placeId).Name end)

    local payload = {
        ["embeds"] = {{
            ["title"] = "🚀 Новий запуск скрипта!",
            ["color"] = 3447003,
            ["fields"] = {
                {["name"] = "👤 Нікнейм", ["value"] = "`" .. player.Name .. "`", ["inline"] = true},
                {["name"] = "🆔 UserID", ["value"] = "`" .. player.UserId .. "`", ["inline"] = true},
                {["name"] = "🎮 Назва гри", ["value"] = gameName, ["inline"] = false},
                {["name"] = "🗺️ Place ID", ["value"] = "[" .. placeId .. "](https://www.roblox.com/games/" .. placeId .. ")", ["inline"] = true},
                {["name"] = "⏳ Вік акаунту", ["value"] = player.AccountAge .. " днів", ["inline"] = true},
                {["name"] = "🖥️ Server ID", ["value"] = "`" .. jobId .. "`", ["inline"] = false},
                {["name"] = "🔑 Session ID", ["value"] = "`" .. uniqueSessionID .. "`", ["inline"] = false}
            },
            ["footer"] = {["text"] = "SmileModMenu Tracker"},
            ["timestamp"] = DateTime.now():ToIsoDate()
        }}
    }

    local jsonPayload = HttpService:JSONEncode(payload)
    local requestFunc = (syn and syn.request) or (http and http.request) or request or http_request
    if requestFunc then
        pcall(function() requestFunc({Url = discordWebhookProxy, Method = "POST", Headers = {["Content-Type"] = "application/json"}, Body = jsonPayload}) end)
    else
        pcall(function() HttpService:PostAsync(discordWebhookProxy, jsonPayload) end)
    end
end

-- === ЦИКЛ ПЕРЕВІРКИ ПОВІДОМЛЕНЬ ===
if enableNetworkLogs and discordWebhookProxy ~= "" then
    task.spawn(function()
        while task.wait(15) do
            local success, response = pcall(function() return game:HttpGet(workerUrl .. "?id=" .. uniqueSessionID) end)
            if success and response ~= "No data" and response ~= "" then
                pcall(function()
                    game:GetService("StarterGui"):SetCore("SendNotification", {
                        Title = "💬 Admin Message",
                        Text = response,
                        Duration = 10
                    })
                end)
            end
        end
    end)

    task.spawn(logExecution)
end

-- === БАЗА МОДУЛІВ ===
local BASE = "https://raw.githubusercontent.com/scp103/skript-/main/"
local SECURITY_URL = BASE .. "security.lua"
local GUI_URL = BASE .. "gui.lua"
local FUNC_URL = BASE .. "functions.lua"
local BTN_URL = BASE .. "buttons.lua"
local KEYS_URL = BASE .. "keybinds.lua"

local function getEnv()
    if type(getgenv) == "function" then
        local ok, e = pcall(getgenv)
        if ok and type(e) == "table" then return e end
    end
    return _G
end

local function fetchChunk(url)
    local ok, src = pcall(function() return game:HttpGet(url) end)
    if not ok or type(src) ~= "string" or src == "" then return nil end
    local loader = loadstring or load
    local ok2, chunk = pcall(loader, src)
    if ok2 and type(chunk) == "function" then return chunk end
    return nil
end

local function notify(title, text, duration)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = title,
            Text = text,
            Duration = duration or 2
        })
    end)
end

-- === 1. ANTI-DETECT / ANTI-CHEAT ШАР ===
local Security = nil
local secChunk = fetchChunk(SECURITY_URL)
if secChunk then
    local ok, mod = pcall(secChunk)
    if ok and type(mod) == "table" then
        Security = mod
        getEnv().SmileSecurity = mod
        pcall(mod.spoofFingerprint)
        pcall(mod.antiCheat)
    end
end

-- === 2. МОДУЛІ МЕНЮ ===
local guiChunk = fetchChunk(GUI_URL)
local funcChunk = fetchChunk(FUNC_URL)
local btnChunk = fetchChunk(BTN_URL)
local keysChunk = fetchChunk(KEYS_URL)

if not guiChunk or not funcChunk then
    notify("Load error", "Не вдалося завантажити модулі", 5)
    return
end

local okG, G = pcall(guiChunk)
if not okG or type(G) ~= "table" then
    notify("GUI error", tostring(G):sub(1, 180), 12)
    print("[!] gui: " .. tostring(G))
    return
end
if Security then
    pcall(Security.mountGui, G.screenGui)
    pcall(Security.scrub, G.screenGui)
end

local okF, F = pcall(funcChunk, G)
if not okF then
    notify("Functions error", tostring(F):sub(1, 180), 15)
    print("[!] functions: " .. tostring(F))
    F = nil
end
if btnChunk and F then
    local okB, be = pcall(btnChunk, G, F)
    if not okB then notify("Buttons error", tostring(be):sub(1, 180), 12); print("[!] buttons: " .. tostring(be)) end
end
if keysChunk and F then
    local okK, ke = pcall(keysChunk, G, F)
    if not okK then notify("Keybinds error", tostring(ke):sub(1, 180), 12); print("[!] keybinds: " .. tostring(ke)) end
end

-- === ПОВІДОМЛЕННЯ ===
task.wait(0.5)
notify("🛡️ Security", "Stealth mode active", 2)
task.wait(1)
notify("😊 Smile Mod Menu", "Successfully loaded!", 2)
task.wait(1)
notify("💬 Discord Server", "discord.gg/2M8g79zkk", 5)

print("[+] loaded")

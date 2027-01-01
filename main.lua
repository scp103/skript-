-- === НАЛАШТУВАННЯ ===
-- Серверний воркер: адмін-повідомлення (GET /?id=) + релей репортів (POST /report).
-- Discord webhook і admin-токен у Lua не зберігаються — вони лише в /opt/smile-worker/config.json на VM.
local workerUrl = "https://smile.hale-vine.boxd.sh/"
local discordWebhookProxy = workerUrl .. "report"
local enableNetworkLogs = true

-- === ГЕНЕРАЦІЯ ID ===
local uniqueSessionID = math.random(10000000, 99999999)

local function log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
    print("[SMILE] " .. table.concat(parts, " "))
end

log("loader start, session", uniqueSessionID)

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

local function fetchSource(url)
    local name = tostring(url):match("[^/]+$") or tostring(url)
    local ok, src = pcall(function() return game:HttpGet(url) end)
    if not ok then
        log("fetch FAIL", name, tostring(src))
        return nil
    end
    if type(src) ~= "string" or src == "" then
        log("fetch EMPTY", name, type(src))
        return nil
    end
    log("fetch ok", name, tostring(#src) .. " bytes")
    return src
end

local function compile(name, src)
    local loader = loadstring or load
    local ok, chunk = pcall(loader, src)
    if not ok or type(chunk) ~= "function" then
        log("compile FAIL", name, tostring(chunk))
        return nil
    end
    return chunk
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
local secSrc = fetchSource(SECURITY_URL)
if secSrc then
    local secChunk = compile("security.lua", secSrc)
    if secChunk then
        local ok, mod = pcall(secChunk)
        if ok and type(mod) == "table" then
            Security = mod
            getEnv().SmileSecurity = mod
            log("security module: ok")
            local spOk, spRes = pcall(mod.spoofFingerprint)
            log("spoofFingerprint:", spOk, spRes)
            local acOk, acRes = pcall(mod.antiCheat)
            log("antiCheat:", acOk, acRes)
        else
            log("security load FAIL", tostring(mod))
        end
    end
end

-- === 2. МОДУЛІ МЕНЮ ===
local guiSrc = fetchSource(GUI_URL)
local funcSrc = fetchSource(FUNC_URL)
local btnSrc = fetchSource(BTN_URL)
local keysSrc = fetchSource(KEYS_URL)

local guiChunk = guiSrc and compile("gui.lua", guiSrc)
local funcChunk = funcSrc and compile("functions.lua", funcSrc)
local btnChunk = btnSrc and compile("buttons.lua", btnSrc)
local keysChunk = keysSrc and compile("keybinds.lua", keysSrc)

if not guiChunk or not funcChunk then
    log("ABORT: no gui/functions chunk")
    notify("Load error", "Не вдалося завантажити модулі", 5)
    return
end

local okG, G = pcall(guiChunk)
if not okG or type(G) ~= "table" then
    log("gui FAIL:", tostring(G))
    notify("GUI error", tostring(G):sub(1, 180), 12)
    return
end
log("gui: ok")

if Security then
    local mOk, mErr = pcall(Security.mountGui, G.screenGui)
    log("mountGui:", mOk, mErr)
    local sOk, sErr = pcall(Security.scrub, G.screenGui)
    log("scrub:", sOk, sErr)
end

-- functions.lua повертає функцію init, її треба викликати з G
local function loadInit(chunk, name)
    local ok, initFn = pcall(chunk)
    if ok and type(initFn) == "function" then return initFn end
    log(name .. " chunk FAIL:", tostring(initFn))
    notify(name .. " chunk error", tostring(initFn):sub(1, 180), 12)
    return nil
end

local F = nil
local funcInit = loadInit(funcChunk, "functions")
if funcInit then
    local okF, resF = pcall(funcInit, G)
    if okF then
        F = resF
        log("functions: ok", type(resF))
    else
        log("functions FAIL:", tostring(resF))
        notify("Functions error", tostring(resF):sub(1, 180), 15)
    end
end

if btnChunk and F then
    local btnInit = loadInit(btnChunk, "buttons")
    if btnInit then
        local okB, be = pcall(btnInit, G, F)
        if okB then log("buttons: ok") else log("buttons FAIL:", tostring(be)); notify("Buttons error", tostring(be):sub(1, 180), 12) end
    end
end
if keysChunk and F then
    local keysInit = loadInit(keysChunk, "keybinds")
    if keysInit then
        local okK, ke = pcall(keysInit, G, F)
        if okK then log("keybinds: ok") else log("keybinds FAIL:", tostring(ke)); notify("Keybinds error", tostring(ke):sub(1, 180), 12) end
    end
end

-- === ПОВІДОМЛЕННЯ ===
task.wait(0.5)
notify("🛡️ Security", "Stealth mode active", 2)
task.wait(1)
notify("😊 Smile Mod Menu", "Successfully loaded!", 2)
task.wait(1)
notify("💬 Discord Server", "discord.gg/2M8g79zkk", 5)

log("done")

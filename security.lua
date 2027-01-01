--[[
    security.lua — Smile Security (anti-detect + anti-cheat)
    Завантажується ПЕРШИМ у main.lua, кладе себе в getgenv().SmileSecurity.

    Anti-detect:
      * ScreenGui монтується у прихований контейнер (gethui -> protect_gui -> CoreGui)
      * жодних брендових імен у DataModel, усі наші інстанси отримують випадкові імена
      * артефакти (Highlight, Sound) не лишаються в workspace/персонажі
      * підміна відпечатків екзекутора (identifyexecutor, is_*_closure)

    Anti-cheat:
      * __namecall-щит: глушить античіт-репорти (FireServer/InvokeServer) і локальні Kick
      * жодних винятків у власному потоці (checkcaller)

    API (getgenv().SmileSecurity):
      randomName(len)
      hiddenContainer()
      mountGui(gui)
      scrub(root)          -> скільки імен перебрано
      mark(inst)           -> перейменувати один інстанс
      antiCheat()          -> bool
      spoofFingerprint()   -> скільки відпечатків підмінено
      status()             -> таблиця стану
]]

local Security = {}

local CONFIG = {
    spoofFingerprint = true,
    blockRemotes     = true,
}

local CHARSET = "abcdefghijklmnopqrstuvwxyz"

local state = {
    guiMounted        = false,
    hiddenParent      = "none",
    scrubbed          = 0,
    fingerprintHooked = 0,
    namecallHooked    = false,
    remotesBlocked    = 0,
    kicksBlocked      = 0,
}

local function env()
    if type(getgenv) == "function" then
        local ok, e = pcall(getgenv)
        if ok and type(e) == "table" then return e end
    end
    return _G
end

local function log(fmt, ...)
    if CONFIG.debug then
        pcall(warn, "[security] " .. string.format(fmt, ...))
    end
end

-- ============ RANDOM NAMES ============

function Security.randomName(len)
    len = len or math.random(8, 14)
    local out = table.create and table.create(len) or {}
    for i = 1, len do
        local n = math.random(1, #CHARSET)
        out[i] = CHARSET:sub(n, n)
    end
    return table.concat(out)
end

-- ============ HIDDEN PARENT ============

local container = nil

function Security.hiddenContainer()
    if container and container.Parent then return container end

    if type(gethui) == "function" then
        local ok, res = pcall(gethui)
        if ok and typeof(res) == "Instance" then
            container = res
            state.hiddenParent = "gethui"
            return container
        end
    end

    local cg = game:GetService("CoreGui")
    local ok, folder = pcall(function()
        local f = Instance.new("Folder")
        f.Name = Security.randomName()
        f.Parent = cg
        return f
    end)

    if ok and typeof(folder) == "Instance" then
        container = folder
        state.hiddenParent = "coregui-folder"
    else
        container = cg
        state.hiddenParent = "coregui"
    end
    return container
end

local function protectGui(gui)
    local done = false
    local synT = rawget(env(), "syn")
    if type(synT) == "table" and type(synT.protect_gui) == "function" then
        done = pcall(synT.protect_gui, gui)
    end
    if not done then
        local pg = rawget(env(), "protect_gui")
        if type(pg) == "function" then
            done = pcall(pg, gui)
        end
    end
    return done
end

function Security.mountGui(gui)
    if typeof(gui) ~= "Instance" then return gui end

    protectGui(gui)
    pcall(function() gui.Parent = Security.hiddenContainer() end)
    pcall(function() gui.Name = Security.randomName() end)
    pcall(function() gui.ResetOnSpawn = false end)
    pcall(function() gui.DisplayOrder = math.random(2000, 99999) end)

    state.guiMounted = true
    print("[SEC] mountGui parent=" .. tostring(state.hiddenParent))
    return gui
end

-- ============ NAME SCRUB ============

function Security.mark(inst)
    if typeof(inst) ~= "Instance" then return inst end
    pcall(function() inst.Name = Security.randomName() end)
    return inst
end

function Security.scrub(root)
    if typeof(root) ~= "Instance" then return 0 end
    local count = 0
    for _, d in ipairs(root:GetDescendants()) do
        local ok = pcall(function() d.Name = Security.randomName() end)
        if ok then count = count + 1 end
    end
    if pcall(function() root.Name = Security.randomName() end) then
        count = count + 1
    end
    state.scrubbed = state.scrubbed + count
    print("[SEC] scrub renamed " .. tostring(count))
    return count
end

-- ============ EXECUTOR FINGERPRINT SPOOF ============

local FINGERPRINTS = {
    identifyexecutor = function() return "", "" end,
    getexecutorname  = function() return "" end,
    is_synapse_function       = function() return false end,
    is_sirhurt_closure        = function() return false end,
    is_protosmasher_closure   = function() return false end,
    is_sentinel_function      = function() return false end,
    is_lunar_closure          = function() return false end,
    is_oph3lite_closure       = function() return false end,
    is_our_closure            = function() return false end,
}

local function hookClosure(orig, replacement)
    local hf = rawget(env(), "hookfunction")
    if type(hf) == "function" then
        if pcall(hf, orig, replacement) then return true end
    end
    local rc = rawget(env(), "replaceclosure")
    if type(rc) == "function" then
        if pcall(rc, orig, replacement) then return true end
    end
    return false
end

function Security.spoofFingerprint()
    if not CONFIG.spoofFingerprint then return 0 end
    local e = env()
    local hooked = 0
    for name, replacement in pairs(FINGERPRINTS) do
        local orig = rawget(e, name)
        if type(orig) == "function" then
            if hookClosure(orig, replacement) then
                hooked = hooked + 1
            else
                pcall(function() rawset(e, name, replacement) end)
            end
        end
    end
    state.fingerprintHooked = hooked
    print("[SEC] spoofed fingerprints: " .. tostring(hooked))
    log("fingerprints spoofed: %d", hooked)
    return hooked
end

-- ============ ANTI-CHEAT NAMECALL SHIELD ============

local BLOCK_SUBSTR = {
    "anticheat", "anti_cheat", "anti-cheat", "antiexploit", "anti_exploit",
    "cheatdetect", "exploitdetect", "hackdetect", "acclient", "acreport",
    "reporthack", "reportcheat", "reportexploit", "suspicious", "watchdog",
    "integrity", "adminlog", "auditlog", "clientlog", "automod",
    "flagplayer", "flaguser", "kickplayer", "banplayer", "banuser", "autoban",
}

local BLOCK_PREFIX = {
    "ac_", "ac-", "ac.",
}

local function isBlockedRemote(obj)
    if typeof(obj) ~= "Instance" then return false end
    local ok, blocked = pcall(function()
        local path, cur = "", obj
        for _ = 1, 4 do
            if cur == nil or cur == game then break end
            path = string.lower(cur.Name) .. "/" .. path
            cur = cur.Parent
        end
        for _, pat in ipairs(BLOCK_SUBSTR) do
            if string.find(path, pat, 1, true) then return true end
        end
        for _, pat in ipairs(BLOCK_PREFIX) do
            if string.sub(path, 1, #pat) == pat then return true end
            if string.find(path, "/" .. pat, 1, true) then return true end
        end
        return false
    end)
    return ok and blocked == true
end

local function ourCaller()
    local cc = rawget(env(), "checkcaller")
    if type(cc) == "function" then
        local ok, res = pcall(cc)
        return ok and res == true
    end
    return false
end

function Security.antiCheat()
    if not CONFIG.blockRemotes or state.namecallHooked then
        return state.namecallHooked
    end

    local hm = rawget(env(), "hookmetamethod")
    local gnm = rawget(env(), "getnamecallmethod")
    if type(hm) ~= "function" or type(gnm) ~= "function" then
        log("hookmetamethod/getnamecallmethod unavailable")
        return false
    end

    local players = game:GetService("Players")
    local oldNamecall
    local ok = pcall(function()
        oldNamecall = hm(game, "__namecall", function(self, ...)
            local okm, method = pcall(gnm)
            if okm and not ourCaller() then
                if method == "Kick" then
                    if self == players.LocalPlayer then
                        state.kicksBlocked = state.kicksBlocked + 1
                        return
                    end
                elseif method == "FireServer" or method == "InvokeServer" then
                    if isBlockedRemote(self) then
                        state.remotesBlocked = state.remotesBlocked + 1
                        return nil
                    end
                end
            end
            return oldNamecall(self, ...)
        end)
    end)

    state.namecallHooked = ok
    print("[SEC] antiCheat hooked=" .. tostring(ok))
    log("namecall shield: %s", tostring(ok))
    return ok
end

-- ============ STATUS ============

function Security.status()
    return {
        guiMounted        = state.guiMounted,
        hiddenParent      = state.hiddenParent,
        scrubbed          = state.scrubbed,
        fingerprintHooked = state.fingerprintHooked,
        namecallHooked    = state.namecallHooked,
        remotesBlocked    = state.remotesBlocked,
        kicksBlocked      = state.kicksBlocked,
        blockRemotes      = CONFIG.blockRemotes,
        spoofFingerprint  = CONFIG.spoofFingerprint,
    }
end

function Security.configure(opts)
    if type(opts) ~= "table" then return end
    for k, v in pairs(opts) do
        if k ~= "debug" then CONFIG[k] = v else CONFIG.debug = v end
    end
end

env().SmileSecurity = Security
return Security

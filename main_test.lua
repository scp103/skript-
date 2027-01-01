-- main_test.lua — швидкий тест: тягне свіжий main.lua в обхід кешу raw.githubusercontent
-- Запускай саме цей файл, коли треба перевірити, що оновлення реально підхопилось.

local BASE = "https://raw.githubusercontent.com/scp103/skript-/main/"
local cb = tostring(os.time()) .. tostring(math.random(1000, 9999))

local function fetch(name)
    local ok, src = pcall(function()
        return game:HttpGet(BASE .. name .. "?cb=" .. cb)
    end)
    if not ok or type(src) ~= "string" or src == "" then
        print("[TEST] fetch FAIL " .. name .. ": " .. tostring(src))
        return nil
    end
    print("[TEST] " .. name .. ": " .. tostring(#src) .. " bytes")
    return src
end

local main = fetch("main.lua")
if not main then return end

local chunk = loadstring(main)
if type(chunk) ~= "function" then
    print("[TEST] compile FAIL main.lua")
    return
end

print("[TEST] main.lua compiled, running...")
chunk()
print("[TEST] main returned")

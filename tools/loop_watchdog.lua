-- TJTEST Loop Watchdog
-- ใช้ตรวจจับ instance/loop ของ script รุ่นเก่าที่ลงทะเบียนกับ watchdog
-- และตรวจสอบสถานะ Monster loop ที่ main.lua เปิดเผยผ่าน global state
--
-- ข้อจำกัด: Executor ไม่มี API มาตรฐานสำหรับ enumerate thread ของ script อื่น
-- ที่ไม่ได้ลงทะเบียนไว้ ดังนั้น watchdog นี้จะตรวจได้เฉพาะ instance ที่ใช้
-- registry นี้ หรือ global hook ที่ main.lua เปิดเผยเท่านั้น

local function getEnvironment()
    if type(getgenv) == "function" then
        local ok, env = pcall(getgenv)
        if ok and type(env) == "table" then return env end
    end
    return _G
end

local env = getEnvironment()
local REGISTRY_KEY = "TJTEST_LOOP_WATCHDOG"
local now = os.clock()
local previous = env[REGISTRY_KEY]

local function report(level, message)
    local prefix = "[TJTEST WATCHDOG][" .. level .. "] "
    if level == "ERROR" or level == "WARN" then
        warn(prefix .. message)
    else
        print(prefix .. message)
    end
end

-- Re-executing this watchdog invalidates its own previous generation.
if type(previous) == "table" and type(previous.stop) == "function" then
    local oldId = tostring(previous.id or "unknown")
    local oldAge = previous.createdAt and (now - previous.createdAt) or -1
    report("WARN", "พบ watchdog รุ่นก่อน: id=" .. oldId .. ", age=" .. string.format("%.1fs", math.max(oldAge, 0)))
    pcall(previous.stop, "replaced_by_new_watchdog")
else
    report("INFO", "ไม่พบ watchdog รุ่นก่อนที่ลงทะเบียนไว้")
end

local watchdog = {
    id = tostring(math.floor(now * 1000000)) .. "-" .. tostring(math.random(1000, 9999)),
    createdAt = now,
    generation = (type(previous) == "table" and tonumber(previous.generation) or 0) + 1,
    running = true,
    lastTick = now,
    tickCount = 0,
    loops = {},
}

local connections = {}
local stopRequested = false

local function disconnectAll()
    for i = #connections, 1, -1 do
        local connection = connections[i]
        if connection and type(connection.Disconnect) == "function" then
            pcall(function() connection:Disconnect() end)
        end
        connections[i] = nil
    end
end

function watchdog.stop(reason)
    if not watchdog.running then return end
    stopRequested = true
    watchdog.running = false
    watchdog.stopReason = reason or "manual"
    disconnectAll()
    report("INFO", "หยุด watchdog รุ่น " .. tostring(watchdog.generation) .. " เหตุผล: " .. tostring(watchdog.stopReason))
end

function watchdog.register(name, stateReader)
    name = tostring(name or "unnamed")
    watchdog.loops[name] = {
        name = name,
        registeredAt = os.clock(),
        lastSeen = os.clock(),
        stateReader = stateReader,
        status = "registered",
    }
    report("INFO", "ลงทะเบียน loop: " .. name)
    return watchdog.loops[name]
end

function watchdog.mark(name, status)
    local entry = watchdog.loops[tostring(name)]
    if not entry then
        entry = watchdog.register(name)
    end
    entry.lastSeen = os.clock()
    entry.status = status or "alive"
    return true
end

function watchdog.snapshot()
    local snapshot = {
        id = watchdog.id,
        generation = watchdog.generation,
        running = watchdog.running,
        createdAt = watchdog.createdAt,
        lastTick = watchdog.lastTick,
        tickCount = watchdog.tickCount,
        loops = {},
    }
    for name, entry in pairs(watchdog.loops) do
        snapshot.loops[name] = {
            status = entry.status,
            registeredAt = entry.registeredAt,
            lastSeen = entry.lastSeen,
            ageSinceLastSeen = os.clock() - entry.lastSeen,
        }
    end
    return snapshot
end

-- เริ่ม watchdog รุ่นใหม่หลังจากแทนที่รุ่นเก่า
env[REGISTRY_KEY] = watchdog

local RunService = nil
pcall(function()
    RunService = game:GetService("RunService")
end)

if RunService then
    local ok, connection = pcall(function()
        return RunService.Heartbeat:Connect(function()
            if stopRequested then return end
            watchdog.lastTick = os.clock()
            watchdog.tickCount = watchdog.tickCount + 1
        end)
    end)
    if ok and connection then
        table.insert(connections, connection)
    else
        report("WARN", "เชื่อมต่อ RunService.Heartbeat ไม่สำเร็จ")
    end
else
    report("WARN", "ไม่พบ RunService.Heartbeat; จะตรวจได้เฉพาะ registry และ global state")
end

-- ตรวจทุก 2 วินาทีว่า watchdog ยังตอบสนองและรายงาน global ที่ main.lua ใช้
local monitorThread = task.spawn(function()
    while watchdog.running and not stopRequested do
        task.wait(2)
        if not watchdog.running or stopRequested then break end

        local current = os.clock()
        local heartbeatAge = current - watchdog.lastTick
        if heartbeatAge > 4 then
            report("ERROR", "watchdog heartbeat ค้างมา " .. string.format("%.1fs", heartbeatAge))
        end

        for name, entry in pairs(watchdog.loops) do
            local age = current - entry.lastSeen
            if age > 6 then
                report("WARN", "loop ไม่ได้ mark มานาน: " .. name .. " (" .. string.format("%.1fs", age) .. ")")
            end
        end

        local monsterStop = env.TAYJAY_MONSTER_STOP
        if type(monsterStop) == "function" then
            report("INFO", "พบ TAYJAY_MONSTER_STOP: main.lua มี stop hook สำหรับ Monster")
        end

        if env.TAYJAY_STOPPED == true then
            report("WARN", "พบ TAYJAY_STOPPED=true: instance เก่าอาจถูกสั่งหยุดแล้ว แต่ task บางตัวอาจยังรอรอบตรวจ")
        end
    end
end)

watchdog.monitorThread = monitorThread
report("INFO", "ติดตั้ง watchdog id=" .. watchdog.id .. " generation=" .. tostring(watchdog.generation))
report("INFO", "ใช้ env.TJTEST_LOOP_WATCHDOG.snapshot() เพื่อตรวจสถานะ หรือ .stop('manual') เพื่อหยุด")

-- คืนค่า registry เพื่อให้เรียกใช้งานได้ทั้งจาก getgenv() และ _G
return watchdog

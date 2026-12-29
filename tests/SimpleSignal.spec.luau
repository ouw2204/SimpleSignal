--!nocheck
-- Run from the repo root with: lune run tests/SimpleSignal.spec.luau
-- Covers connections being added or removed while the signal is firing.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local task = require("@lune/task")

-- Roblox has a global `task` library and Lune does not, so the module is
-- loaded with one injected instead of being required directly.
local SimpleSignal = luau.load(fs.readFile("SimpleSignal/init.luau"), {
    debugName = "SimpleSignal",
    environment = { task = task },
})()

local passed, failed = 0, 0

local function expect(actual, expected, what)
    if actual ~= expected then
        error(`{what}: expected {expected}, got {actual}`, 2)
    end
end

-- Every scenario runs against both firing methods.
local function test(name, body)
    for _, method in { "Fire", "BasicFire" } do
        local signal = SimpleSignal.new()
        local ok, err = pcall(body, signal, function(...)
            signal[method](signal, ...)
        end)
        if ok then
            passed += 1
            print(`PASS  {method}: {name}`)
        else
            failed += 1
            print(`FAIL  {method}: {name}\n      {err}`)
        end
    end
end

test("runs handlers once each, last connected first", function(signal, fire)
    local order = {}
    signal:Connect(function() table.insert(order, "A") end)
    signal:Connect(function() table.insert(order, "B") end)
    signal:Connect(function() table.insert(order, "C") end)
    fire()
    expect(table.concat(order), "CBA", "order")
end)

test("last-connected handler destroys the signal", function(signal, fire)
    local a, b, c = 0, 0, 0
    signal:Connect(function() a += 1 end)
    signal:Connect(function() b += 1 end)
    signal:Connect(function()
        c += 1
        signal:Destroy()
    end)
    fire()
    expect(c, 1, "C runs")
    expect(a, 0, "A runs (disconnected by Destroy)")
    expect(b, 0, "B runs (disconnected by Destroy)")
    fire()
    expect(a + b + c, 1, "total runs after a second fire")
end)

test("last-connected handler disconnects the other", function(signal, fire)
    local a, b = 0, 0
    local connectionA = signal:Connect(function() a += 1 end)
    signal:Connect(function()
        b += 1
        connectionA:Disconnect()
    end)
    fire()
    expect(b, 1, "B runs")
    expect(a, 0, "A runs (disconnected by B)")
end)

test("handler disconnects itself", function(signal, fire)
    local a, b, c = 0, 0, 0
    local connectionB
    signal:Connect(function() a += 1 end)
    connectionB = signal:Connect(function()
        b += 1
        connectionB:Disconnect()
    end)
    signal:Connect(function() c += 1 end)
    fire()
    expect(a, 1, "A runs")
    expect(b, 1, "B runs")
    expect(c, 1, "C runs")
    fire()
    expect(a, 2, "A runs after a second fire")
    expect(b, 1, "B runs after a second fire")
    expect(c, 2, "C runs after a second fire")
end)

test("Once connection alongside normal ones", function(signal, fire)
    local a, once, c = 0, 0, 0
    signal:Connect(function() a += 1 end)
    signal:Once(function() once += 1 end)
    signal:Connect(function() c += 1 end)
    fire()
    expect(a, 1, "A runs")
    expect(once, 1, "Once runs")
    expect(c, 1, "C runs")
    fire()
    expect(a, 2, "A runs after a second fire")
    expect(once, 1, "Once runs after a second fire")
    expect(c, 2, "C runs after a second fire")
end)

test("handler connects a new handler during the fire", function(signal, fire)
    local a, b, added = 0, 0, 0
    local connected = false
    signal:Connect(function() a += 1 end)
    signal:Connect(function()
        b += 1
        if not connected then
            connected = true
            signal:Connect(function() added += 1 end)
        end
    end)
    fire()
    expect(a, 1, "A runs")
    expect(b, 1, "B runs")
    expect(added, 0, "new handler runs in the same fire")
    fire()
    expect(a, 2, "A runs after a second fire")
    expect(b, 2, "B runs after a second fire")
    expect(added, 1, "new handler runs after a second fire")
end)

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed == 0 then 0 else 1)

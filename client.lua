print('[visn_are_ox_fix] loaded (state-machine)')

local DEBUG = true
local function dbg(...)
    if DEBUG then print('[visn_are_ox_fix]', ...) end
end

local lastUnconscious = nil
local lastChange = 0

local function setStatesDead()
    if LocalPlayer and LocalPlayer.state then
        LocalPlayer.state:set('isDead', true, true)
        LocalPlayer.state:set('dead', true, true)
        LocalPlayer.state:set('invBusy', true, true)
    end

    TriggerEvent('esx:setDead', true)
    TriggerEvent('ox_inventory:disarm', true)

    if exports.ox_inventory then
        -- NEVER true, it enables GTA wheel and disables inv weapons
        exports.ox_inventory:weaponWheel(false)
    end
end

local function setStatesAlive()
    if LocalPlayer and LocalPlayer.state then
        LocalPlayer.state:set('isDead', false, true)
        LocalPlayer.state:set('dead', false, true)
        LocalPlayer.state:set('invBusy', false, true)
    end

    TriggerEvent('esx:setDead', false)
    TriggerEvent('ox_inventory:disarm', false)

    if exports.ox_inventory then
        exports.ox_inventory:weaponWheel(false)
    end
end

local function getUnconscious()
    local ok, hb = pcall(function()
        return exports['visn_are']:GetHealthBuffer()
    end)
    if not ok or not hb then return nil end
    return hb.unconscious == true
end

-- “Alive really means alive” gate:
-- we only unlock if unconscious=false is stable for a moment
-- AND the ped isn't actually dead.
local function canUnlock()
    local ped = PlayerPedId()
    if IsEntityDead(ped) then return false end
    if GetEntityHealth(ped) <= 0 then return false end
    return true
end

-- Main loop: watches visn_are state changes reliably
CreateThread(function()
    -- wait until exports are ready
    Wait(1500)

    while true do
        Wait(150) -- cheap + reliable

        local u = getUnconscious()
        if u == nil then
            -- visn_are not ready yet
            goto continue
        end

        if lastUnconscious == nil then
            lastUnconscious = u
            lastChange = GetGameTimer()
            if u then
                dbg('initial -> unconscious=true (LOCK)')
                setStatesDead()
            else
                dbg('initial -> unconscious=false (UNLOCK)')
                setStatesAlive()
            end
            goto continue
        end

        if u ~= lastUnconscious then
            lastUnconscious = u
            lastChange = GetGameTimer()

            if u then
                dbg('unconscious became TRUE -> LOCK NOW')
                setStatesDead()
            else
                dbg('unconscious became FALSE -> wait to unlock (debounce)')
                -- don't instantly unlock, we debounce below
            end
        end

        -- Debounced unlock:
        if lastUnconscious == false then
            -- require unconscious=false stable for 600ms
            if (GetGameTimer() - lastChange) >= 600 and canUnlock() then
                -- do 2-pass unlock because statebags can be delayed
                dbg('stable unconscious=false -> UNLOCK (pass1)')
                setStatesAlive()
                Wait(200)
                dbg('UNLOCK (pass2)')
                setStatesAlive()
                -- reset timer so we don't spam unlock
                lastChange = GetGameTimer() + 999999
            end
        end

        ::continue::
    end
end)

-- Still keep revive event as a fast-path (optional)
RegisterNetEvent('visn_are:resetHealthBuffer', function()
    dbg('event resetHealthBuffer -> unlock fast-path')
    Wait(250)
    setStatesAlive()
    Wait(200)
    setStatesAlive()
end)

-- Extra revive hooks (different ambulance/medical scripts) – all of them just call our UNLOCK.
local function unlockNow(reason)
    dbg('unlockNow ->', reason or 'unknown')
    -- 2-pass unlock to beat delayed statebags
    setStatesAlive()
    Wait(200)
    setStatesAlive()
end

local reviveEvents = {
    'esx_ambulancejob:revive',
    'esx_ambulancejob:revivePlayer',
    'esx_ambulancejob:revivePed',
    'wasabi_ambulance:revive',
    'wasabi_ambulance:revivePlayer',
    'hospital:client:Revive',
    'qbx_medical:client:revive',
    'qbx_medical:client:revivePlayer',
    'qb-ambulancejob:client:Revive',
    'qb-ambulancejob:client:revive',
}

for _, ev in ipairs(reviveEvents) do
    RegisterNetEvent(ev, function()
        unlockNow('event '..ev)
    end)
end

-- Safety watchdog:
-- If the player is clearly alive (not unconscious, not dead) but the statebags/events got stuck,
-- force the unlock again so phones/menus don't stay blocked.
CreateThread(function()
    Wait(2500)
    while true do
        Wait(2000)

        local u = getUnconscious()
        local ped = PlayerPedId()

        -- only act when visn_are is available
        if u ~= nil and LocalPlayer and LocalPlayer.state then
            local isReallyDead = IsEntityDead(ped) or GetEntityHealth(ped) <= 0
            local stuckDead = (LocalPlayer.state.isDead == true) or (LocalPlayer.state.dead == true) or (LocalPlayer.state.invBusy == true)

            if (not u) and (not isReallyDead) and stuckDead then
                dbg('watchdog: alive but still flagged dead/busy -> UNLOCK')
                setStatesAlive()
                Wait(200)
                setStatesAlive()
            elseif (u or isReallyDead) and (not stuckDead) then
                dbg('watchdog: dead/unconscious but not flagged -> LOCK')
                setStatesDead()
            end
        end
    end
end)

-- Debug commands
RegisterCommand('oxstate', function()
    local u = getUnconscious()
    dbg('visn_are unconscious =', u)
    if LocalPlayer and LocalPlayer.state then
        dbg('LocalPlayer.state.isDead =', LocalPlayer.state.isDead,
            'dead =', LocalPlayer.state.dead,
            'invBusy =', LocalPlayer.state.invBusy)
    end
end)

RegisterCommand('oxlock', function()
    dbg('manual lock')
    setStatesDead()
end)

RegisterCommand('oxunlock', function()
    dbg('manual unlock')
    setStatesAlive()
end)

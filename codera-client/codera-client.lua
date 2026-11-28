local fw = Bridge.Framework
local loggedIn = false

function Bridge.IsLoggedIn()
    return loggedIn
end

if Bridge.IsQB then
    RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() loggedIn = true end)
    RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() loggedIn = false end)
elseif fw == 'esx' then
    RegisterNetEvent('esx:playerLoaded', function() loggedIn = true end)
    RegisterNetEvent('esx:onPlayerLogout', function() loggedIn = false end)
end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if Bridge.IsQB then
        loggedIn = LocalPlayer.state.isLoggedIn == true
    elseif fw == 'esx' then
        loggedIn = Bridge.Core().IsPlayerLoaded()
    end
end)

function Bridge.Notify(message, kind, duration)
    if Bridge.IsActive('notify') then
        exports['notify']:Notify(message, kind, duration)
    elseif Bridge.IsActive('ox_lib') then
        TriggerEvent('ox_lib:notify', { description = message, type = kind, duration = duration })
    elseif fw == 'esx' then
        Bridge.Core().ShowNotification(message, kind, duration)
    elseif Bridge.Core() then
        Bridge.Core().Functions.Notify(message, kind, duration)
    end
end

local FRONT, SHOP = 'HUD_FRONTEND_MP_SOUNDSET', 'HUD_LIQUOR_STORE_SOUNDSET'
local SOUNDS = {
    nav = { 'NAV_UP_DOWN', FRONT }, sweep = { 'NAV_LEFT_RIGHT', FRONT }, tab = { 'NAV_LEFT_RIGHT', FRONT },
    select = { 'SELECT', FRONT }, back = { 'CANCEL', FRONT }, cancel = { 'CANCEL', FRONT },
    toggleOn = { 'SELECT', FRONT }, toggleOff = { 'CANCEL', FRONT }, error = { 'ERROR', FRONT },
    yes = { 'SELECT', FRONT }, no = { 'CANCEL', FRONT },
    purchase = { 'PURCHASE', SHOP }, save = { 'PURCHASE', SHOP },
}

function Bridge.PlaySound(name)
    local entry = SOUNDS[name]
    if entry then PlaySoundFrontend(-1, entry[1], entry[2], true) end
end

RegisterNUICallback('codera:ui:sound', function(data, cb)
    cb({})
    Bridge.PlaySound(type(data) == 'table' and data.name or nil)
end)

CreateThread(function()
    while true do
        if IsNuiFocused() then
            InvalidateIdleCam()
            InvalidateVehicleIdleCam()
            Wait(1000)
        else
            Wait(500)
        end
    end
end)

local Target = {}
Bridge.Target = Target

local picked = GetConvar('codera:target', 'auto')
if picked ~= 'auto' and picked ~= '' then
    Target.Name = picked
else
    for _, name in ipairs({ 'interact', 'ox_target', 'qb-target' }) do
        if Bridge.IsActive(name) then
            Target.Name = name
            break
        end
    end
end

local function allowed(opt, entity, distance, coords)
    if not opt.canInteract then return true end
    return opt.canInteract(entity, distance, coords, opt.args) ~= false
end

local function choose(opt, entity, coords)
    if opt.onSelect then opt.onSelect(entity, coords, opt.args) end
end

local function convert(options, style)
    local out = {}
    for i, opt in ipairs(options) do
        if style == 'ox' then
            out[i] = {
                name = opt.name or opt.label, label = opt.label, icon = opt.icon,
                distance = opt.distance, offset = opt.offset,
                canInteract = function(entity, distance, coords) return allowed(opt, entity, distance, coords) end,
                onSelect = function(data) choose(opt, data.entity, data.coords) end,
            }
        elseif style == 'qb' then
            out[i] = {
                num = i, label = opt.label, icon = opt.icon,
                canInteract = function(entity, distance) return allowed(opt, entity, distance) end,
                action = function(entity) choose(opt, entity, entity and GetEntityCoords(entity)) end,
            }
        else
            out[i] = {
                name = opt.name or opt.label, label = opt.label,
                canInteract = function(entity, coords) return allowed(opt, entity, nil, coords) end,
                action = function(entity, coords) choose(opt, entity, coords) end,
            }
        end
    end
    return out
end

local function reach(options, fallback)
    local d = fallback or 2.0
    for _, opt in ipairs(options) do
        if opt.distance and opt.distance > d then d = opt.distance end
    end
    return d
end

local zones = {}

function Target.AddBoxZone(id, data)
    local options = data.options or {}
    local dist = reach(options, data.distance)
    local size = data.size or vec3(1.5, 1.5, 2.0)

    if Target.Name == 'ox_target' then
        zones[id] = exports.ox_target:addBoxZone({
            name = id, coords = data.coords, size = size,
            rotation = data.rotation or 0.0, debug = data.debug,
            options = convert(options, 'ox'),
        })
    elseif Target.Name == 'qb-target' then
        exports['qb-target']:AddBoxZone(id, data.coords, size.x, size.y, {
            name = id, heading = data.rotation or 0.0, debugPoly = data.debug,
            minZ = data.coords.z - size.z / 2, maxZ = data.coords.z + size.z / 2,
        }, { options = convert(options, 'qb'), distance = dist })
        zones[id] = id
    elseif Target.Name == 'interact' then
        zones[id] = exports.interact:AddInteraction({
            id = id, name = id, coords = data.coords,
            distance = dist + 3.0, interactDst = dist,
            options = convert(options, 'interact'),
        })
    end
    return id
end

function Target.AddModel(models, data)
    local options = data.options or {}
    local dist = reach(options, data.distance)
    if type(models) ~= 'table' then models = { models } end

    if Target.Name == 'ox_target' then
        exports.ox_target:addModel(models, convert(options, 'ox'))
    elseif Target.Name == 'qb-target' then
        exports['qb-target']:AddTargetModel(models, { options = convert(options, 'qb'), distance = dist })
    elseif Target.Name == 'interact' then
        local list = {}
        for i, model in ipairs(models) do
            list[i] = { model = model, offset = data.offset or vec3(0.0, 0.0, 0.0) }
        end
        return exports.interact:AddModelInteraction({
            modelData = list, distance = dist + 3.0, interactDst = dist,
            options = convert(options, 'interact'),
        })
    end
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for id, handle in pairs(zones) do
        if Target.Name == 'ox_target' then
            exports.ox_target:removeZone(handle)
        elseif Target.Name == 'qb-target' then
            exports['qb-target']:RemoveZone(handle)
        elseif Target.Name == 'interact' then
            exports.interact:RemoveInteraction(handle)
        end
    end
end)

local cam, corners
local opened, trackId, lockUntil = false, 0, 0
local cfg = Config

local ALLOWED = {
    deposit = true, withdraw = true, transfer = true, openAccount = true, addMember = true,
    removeMember = true, closeAccount = true, collectPaychecks = true, payBill = true,
}

local function send(kind, payload)
    SendNUIMessage({ type = kind, _argsJson = json.encode({ payload }) })
end

local function call(name, ...)
    return lib.callback.await('banking:' .. name, false, ...)
end

local function cross(a, b)
    return vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end

local function worldCorners(entity)
    local screen = cfg.AtmScreens[GetEntityModel(entity)]
    if not screen then return nil end
    local out = {}
    for key, o in pairs(screen) do
        out[key] = GetOffsetFromEntityInWorldCoords(entity, o.x, o.y, o.z)
    end
    return out
end

local function project(points)
    local x1, y1, x2, y2 = 1.0, 1.0, 0.0, 0.0
    for _, p in pairs(points) do
        local seen, x, y = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
        if not seen then return nil end
        x1, y1 = math.min(x1, x), math.min(y1, y)
        x2, y2 = math.max(x2, x), math.max(y2, y)
    end
    return { left = x1, top = y1, width = x2 - x1, height = y2 - y1 }
end

local function moved(a, b)
    return math.abs(a.left - b.left) + math.abs(a.top - b.top) + math.abs(a.width - b.width) + math.abs(a.height - b.height) > 0.0004
end

local function beginAtmCamera(entity)
    local pts = worldCorners(entity)
    if not pts then return false end
    corners = pts

    local center = (pts.tl + pts.tr + pts.bl + pts.br) / 4
    local up = pts.tl - pts.bl
    local normal = cross(pts.tr - pts.tl, up)
    normal = normal / #normal
    local toPlayer = GetEntityCoords(PlayerPedId()) - center
    if normal.x * toPlayer.x + normal.y * toPlayer.y + normal.z * toPlayer.z < 0 then normal = -normal end

    local fov = cfg.AtmCamera.fov
    local dist = (#up / cfg.AtmCamera.fill) / (2.0 * math.tan(math.rad(fov / 2.0)))
    local eye = center + normal * dist

    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', eye.x, eye.y, eye.z, 0.0, 0.0, 0.0, fov, false, 0)
    PointCamAtCoord(cam, center.x, center.y, center.z)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, cfg.AtmCamera.easeIn, true, true)

    trackId = trackId + 1
    local mine = trackId
    CreateThread(function()
        local previous
        while trackId == mine do
            SetEntityLocallyInvisible(PlayerPedId())
            local rect = project(pts)
            if rect and (not previous or moved(rect, previous)) then
                send('bank:screen', rect)
                previous = rect
            end
            Wait(0)
        end
    end)
    return true
end

local function endAtmCamera(after)
    if not cam then
        if after then after() end
        return
    end

    local ease = cfg.AtmCamera.easeOut
    RenderScriptCams(false, true, ease, true, true)
    lockUntil = GetGameTimer() + ease

    SetTimeout(ease, function()
        trackId = trackId + 1
        if cam then DestroyCam(cam, false) end
        cam = nil
        if after then after() end
    end)
end

local function openBank(mode, entity)
    if opened or GetGameTimer() < lockUntil or IsPauseMenuActive() or not Bridge.IsLoggedIn() then return end

    local data = call('overview')
    if not data then return Bridge.Notify('Your bank details could not be loaded.', 'error') end

    opened = true
    TriggerEvent('hud:client:setVisible', false)

    local mapped = mode == 'atm' and entity and DoesEntityExist(entity) and beginAtmCamera(entity) or false
    if mapped then
        local settle = GetGameTimer() + cfg.AtmCamera.easeIn + 60
        while GetGameTimer() < settle or (cam and IsCamInterpolating(cam) and GetGameTimer() < settle + 1000) do
            DisableAllControlActions(0)
            Wait(0)
        end
        if not opened then return end
    end

    SetNuiFocus(true, true)
    Bridge.PlaySound('open')
    send('bank:open', {
        mode = mode,
        data = data,
        mapped = mapped,
        screen = mapped and corners and project(corners) or false,
    })
end

local function closeBank()
    if not opened then return end
    opened = false
    trackId = trackId + 1
    SetNuiFocus(false, false)
    Bridge.PlaySound('close')
    send('bank:close')
    endAtmCamera(function() TriggerEvent('hud:client:setVisible', true) end)
end

local function lookup(name, field)
    RegisterNUICallback('bank:' .. name, function(data, cb)
        cb(call(name, data and data[field]) or {})
    end)
end

RegisterNUICallback('loaded', function(_, cb) cb(true) end)

RegisterNUICallback('bank:close', function(_, cb)
    cb(true)
    closeBank()
end)

lookup('history', 'account')
lookup('search', 'query')
lookup('members', 'account')

RegisterNUICallback('bank:action', function(data, cb)
    local name = data and data.name
    if not ALLOWED[name] then return cb({ ok = false, error = 'Unknown action.' }) end

    local result = call(name, data.payload or {}) or { ok = false, error = 'No response.' }
    if result.message then Bridge.Notify(result.message, result.ok and 'success' or 'error') end
    cb(result)
end)

local function drawBlips()
    for _, bank in ipairs(cfg.Banks) do
        local blip = AddBlipForCoord(bank.coords.x, bank.coords.y, bank.coords.z)
        SetBlipSprite(blip, cfg.Blip.sprite)
        SetBlipColour(blip, cfg.Blip.colour)
        SetBlipScale(blip, cfg.Blip.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(bank.label)
        EndTextCommandSetBlipName(blip)
    end
end

local function helpText(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, true, -1)
end

local function atmWorking(entity)
    if GetResourceState('atmrobbery') ~= 'started' then return true end
    local ok, broken = pcall(function() return exports.atmrobbery:IsBroken(entity) end)
    return not (ok and broken)
end

local function nearestAtm()
    local at = GetEntityCoords(PlayerPedId())
    for _, model in ipairs(cfg.AtmModels) do
        local obj = GetClosestObjectOfType(at.x, at.y, at.z, 1.4, model, false, false, false)
        if obj ~= 0 then return obj end
    end
end

local function useTargets()
    for i, bank in ipairs(cfg.Banks) do
        local id = ('codera_bank_%d'):format(i)
        Bridge.Target.AddBoxZone(id, {
            coords = bank.coords,
            size = vec3(3.0, 3.0, 2.5),
            options = {{
                name = id,
                label = 'Open Bank',
                icon = 'fas fa-building-columns',
                distance = cfg.InteractDistance,
                onSelect = function() openBank('bank') end,
            }},
        })
    end

    for model, s in pairs(cfg.AtmScreens) do
        Bridge.Target.AddModel(model, {
            offset = (s.tl + s.tr + s.bl + s.br) / 4,
            options = {{
                name = 'codera_atm',
                label = 'Use ATM',
                icon = 'fas fa-credit-card',
                distance = 1.5,
                canInteract = atmWorking,
                onSelect = function(entity) openBank('atm', entity) end,
            }},
        })
    end
end

local function usePrompts()
    for _, bank in ipairs(cfg.Banks) do
        local zone = lib.points.new({ coords = bank.coords, distance = cfg.InteractDistance })
        function zone:nearby()
            if opened then return end
            helpText('Press ~INPUT_CONTEXT~ to open the bank')
            if IsControlJustReleased(0, 38) then openBank('bank') end
        end
    end

    while true do
        local atm = not opened and nearestAtm()
        if atm then
            helpText('Press ~INPUT_CONTEXT~ to use the ATM')
            if IsControlJustReleased(0, 38) then openBank('atm', atm) end
            Wait(0)
        else
            Wait(500)
        end
    end
end

CreateThread(function()
    drawBlips()
    if Bridge.Target.Name then return useTargets() end
    usePrompts()
end)

exports('OpenBank', function() openBank('bank') end)
exports('OpenAtm', function(entity) openBank('atm', entity) end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    trackId = trackId + 1
    if cam then
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(cam, false)
        cam = nil
    end
    if opened then
        SetNuiFocus(false, false)
        TriggerEvent('hud:client:setVisible', true)
    end
end)

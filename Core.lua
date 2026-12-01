local addonName, SS = ...
_G.SpecSync = SS

SS.Adapters = {} -- filled in Adapters.lua: layout, cdm, gear

local PREFIX = "|cff33ff99SpecSync|r: "
function SS.Print(msg) print(PREFIX .. tostring(msg)) end
function SS.Debug(msg)
    if SpecSwapDB and SpecSwapDB.debug then SS.Print("|cff888888" .. tostring(msg) .. "|r") end
end

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if ok then return a, b, c, d, e, f end
end
SS.safe = safe

---------------------------------------------------------------------------
-- Spec detection
-- Mappings are keyed by spec group: "group:1" = Primary, "group:2" = Secondary.
-- Swapping between them (dual spec) is what triggers an apply.
---------------------------------------------------------------------------
local SpecInfo = C_SpecializationInfo or {}

SS.SPEC_GROUPS = {
    { key = "group:1", group = 1, label = "Primary" },
    { key = "group:2", group = 2, label = "Secondary" },
}

local function GetActiveGroup()
    local g = safe(SpecInfo.GetActiveSpecGroup) or safe(_G.GetActiveSpecGroup) or safe(_G.GetActiveTalentGroup)
    return (type(g) == "number" and g > 0) and g or 1
end

-- Returns key, label for the active spec group.
function SS:GetCurrentSpec()
    local g = GetActiveGroup()
    local entry = SS.SPEC_GROUPS[g]
    return "group:" .. g, entry and entry.label or ("Spec " .. g)
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
-- Saved-variable names keep the original SpecSwap prefix so existing data loads.
-- SpecSwapCharDB.mappings[specKey] = {
--     layout = { name = "..." },
--     cdm    = { id = <any>, name = "..." },
--     gear   = { id = <number>, name = "..." },
-- }
local function InitDB()
    SpecSwapDB = SpecSwapDB or {}
    if SpecSwapDB.announce == nil then SpecSwapDB.announce = true end
    if SpecSwapDB.applyOnLogin == nil then SpecSwapDB.applyOnLogin = false end
    if SpecSwapDB.showBadges == nil then SpecSwapDB.showBadges = true end
    if SpecSwapDB.equipFromBank == nil then SpecSwapDB.equipFromBank = true end
    SpecSwapCharDB = SpecSwapCharDB or {}
    SpecSwapCharDB.mappings = SpecSwapCharDB.mappings or {}
end

function SS:GetMapping(specKey)
    local m = SpecSwapCharDB.mappings[specKey]
    if not m then
        m = {}
        SpecSwapCharDB.mappings[specKey] = m
    end
    return m
end

function SS:SetMapping(specKey, kind, value)
    self:GetMapping(specKey)[kind] = value
    if kind == "gear" and self.RefreshBadges then self:RefreshBadges() end
end

---------------------------------------------------------------------------
-- Applying
---------------------------------------------------------------------------
local pendingAfterCombat = false
local applyQueued = false

local ORDER = { "gear", "layout", "cdm" }
local LABEL = { gear = "Gear", layout = "Layout", cdm = "Cooldowns" }

-- onlyKinds: optional set { cdm = true } to apply just those (used for the retry).
function SS:Apply(reason, onlyKinds, isRetry)
    if InCombatLockdown() then
        if not pendingAfterCombat then
            pendingAfterCombat = true
            SS.Print("In combat - will apply your profiles when combat ends.")
        end
        return
    end
    pendingAfterCombat = false

    local key, label = self:GetCurrentSpec()
    local mapping = SpecSwapCharDB.mappings[key]
    SS.Debug(("Apply (%s%s) for %s [%s]"):format(reason or "?", isRetry and ", retry" or "", label, key))
    if not mapping then return end

    local applied, failed, retry = {}, {}, nil
    for _, kind in ipairs(ORDER) do
        local target = mapping[kind]
        local adapter = self.Adapters[kind]
        if target and adapter and (not onlyKinds or onlyKinds[kind]) then
            local ok, result, err, retryable = pcall(adapter.Apply, adapter, target)
            if not ok then
                failed[#failed + 1] = ("%s (%s)"):format(LABEL[kind], tostring(result))
            elseif result == "changed" then
                applied[#applied + 1] = ("%s: %s"):format(LABEL[kind], target.name or "?")
            elseif result == false then
                if retryable and not isRetry then
                    retry = retry or {}
                    retry[kind] = true
                    SS.Debug(("%s not ready (%s), retrying"):format(LABEL[kind], err or "?"))
                else
                    failed[#failed + 1] = ("%s '%s' (%s)"):format(LABEL[kind], target.name or "?", err or "not found")
                end
            end -- result == "unchanged": already active, say nothing
        end
    end

    if SpecSwapDB.announce and #applied > 0 then
        SS.Print(label .. " - " .. table.concat(applied, ", "))
    end
    for _, f in ipairs(failed) do SS.Print("|cffff5555Could not apply|r " .. f) end

    if retry then
        C_Timer.After(2, function() SS:Apply(reason, retry, true) end)
    end
end

-- Spec change fires several events in a burst; coalesce them.
function SS:QueueApply(reason, delay)
    if applyQueued then return end
    applyQueued = true
    C_Timer.After(delay or 0.5, function()
        applyQueued = false
        SS:Apply(reason)
    end)
end

-- Fill a spec's mapping from what is active right now.
function SS:CaptureCurrent(specKey)
    specKey = specKey or self:GetCurrentSpec()
    local captured = {}
    for _, kind in ipairs(ORDER) do
        local adapter = self.Adapters[kind]
        local current = adapter and safe(adapter.GetCurrent, adapter)
        if current then
            self:SetMapping(specKey, kind, current)
            captured[#captured + 1] = ("%s: %s"):format(LABEL[kind], current.name or "?")
        end
    end
    return captured
end

-- At the bank: if the current spec's equipment set isn't fully worn (usually
-- because some pieces were in the bank during the swap), try it again.
function SS:CheckGearAtBank()
    if not SpecSwapDB.equipFromBank or InCombatLockdown() then return end
    local key, label = self:GetCurrentSpec()
    local mapping = SpecSwapCharDB.mappings[key]
    local target = mapping and mapping.gear
    local gear = self.Adapters.gear
    if not target or gear:IsTargetEquipped(target) then return end
    local ok, result, err = pcall(gear.Apply, gear, target)
    if ok and result == "changed" then
        SS.Print(("Bank open - equipping %s set '%s'."):format(label, target.name or "?"))
    elseif not ok or result == false then
        SS.Print(("|cffff5555Could not apply|r Gear '%s' (%s)"):format(target.name or "?", tostring(ok and err or result)))
    end
end

local BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker

local function OnBankOpened()
    if SS.bankOpen then return end
    SS.bankOpen = true
    -- Give the bank contents a moment to load before swapping.
    C_Timer.After(0.3, function()
        if SS.bankOpen then SS:CheckGearAtBank() end
    end)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
SS.frame = frame
local lastSpecKey
local loginTime = 0

local function TryRegister(event)
    pcall(frame.RegisterEvent, frame, event)
end

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            InitDB()
            if SS.InitOptions then SS:InitOptions() end
        end
        return
    end

    if event == "PLAYER_LOGIN" then
        lastSpecKey = SS:GetCurrentSpec()
        loginTime = GetTime()
        if SpecSwapDB.applyOnLogin then SS:QueueApply("login", 3) end
        return
    end

    if event == "PLAYER_REGEN_ENABLED" then
        if pendingAfterCombat then SS:QueueApply("combat ended", 0.2) end
        return
    end

    if event == "BANKFRAME_OPENED"
        or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and BANKER and arg1 == BANKER) then
        OnBankOpened()
        return
    end
    if event == "BANKFRAME_CLOSED"
        or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and BANKER and arg1 == BANKER) then
        SS.bankOpen = false
        return
    end
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        return
    end

    if event == "PLAYER_SPECIALIZATION_CHANGED" and arg1 ~= "player" then return end

    -- Any of the spec-change events: only act if the spec actually changed.
    local key = SS:GetCurrentSpec()
    if key ~= lastSpecKey then
        lastSpecKey = key
        -- Spec info often settles a few seconds after login; that is not a real swap.
        if GetTime() - loginTime > 5 then SS:QueueApply(event) end
        if SS.RefreshOptions then SS:RefreshOptions() end
    end
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
TryRegister("PLAYER_SPECIALIZATION_CHANGED")
TryRegister("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
TryRegister("ACTIVE_TALENT_GROUP_CHANGED")
TryRegister("BANKFRAME_OPENED")
TryRegister("BANKFRAME_CLOSED")
TryRegister("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
TryRegister("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_SPECSYNC1 = "/specsync"
SLASH_SPECSYNC2 = "/specswap" -- old name, kept so existing macros still work
SlashCmdList.SPECSYNC = function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "apply" then
        SS:Apply("manual")
    elseif msg == "save" or msg == "capture" then
        local key, label = SS:GetCurrentSpec()
        local got = SS:CaptureCurrent(key)
        SS.Print(("Saved current setup for %s: %s"):format(label, #got > 0 and table.concat(got, ", ") or "nothing found"))
        if SS.RefreshOptions then SS:RefreshOptions() end
    elseif msg == "debug" then
        SpecSwapDB.debug = not SpecSwapDB.debug
        SS.Print("Debug " .. (SpecSwapDB.debug and "on" or "off"))
    elseif msg == "status" then
        local key, label = SS:GetCurrentSpec()
        SS.Print(("Current spec: %s [%s]"):format(label, key))
        for _, kind in ipairs(ORDER) do
            local a = SS.Adapters[kind]
            local avail = a and safe(a.IsAvailable, a)
            local cur = a and safe(a.GetCurrent, a)
            SS.Print(("  %s: %s, active = %s"):format(LABEL[kind], avail and "available" or "|cffff5555unavailable|r", cur and cur.name or "?"))
        end
    elseif msg == "dumpcdm" then
        SS.Adapters.cdm:Dump()
    elseif msg == "badges" then
        if SS.Badges then SS.Badges:Dump() end
    else
        if SS.OpenOptions then SS:OpenOptions() end
        SS.Print("/specsync apply | save | status | debug | dumpcdm | badges")
    end
end

function SpecSync_OnCompartmentClick()
    if SS.OpenOptions then SS:OpenOptions() end
end

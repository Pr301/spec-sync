local _, SS = ...
local safe = SS.safe

-- Every adapter implements:
--   :IsAvailable()     -> bool
--   :List()            -> array of { id = ..., name = "..." }
--   :GetCurrent()      -> { id = ..., name = "..." } or nil
--   :Apply(target)     -> "changed" | "unchanged" | false, errorText
-- Targets are matched by name first (survives re-creation), then id.

local function findTarget(list, target)
    for _, e in ipairs(list) do
        if target.name and e.name == target.name then return e end
    end
    for _, e in ipairs(list) do
        if target.id ~= nil and e.id == target.id then return e end
    end
end

---------------------------------------------------------------------------
-- Edit Mode layouts
---------------------------------------------------------------------------
local Layout = {}
SS.Adapters.layout = Layout

function Layout:IsAvailable()
    return C_EditMode and C_EditMode.SetActiveLayout and EditModeManagerFrame ~= nil
end

-- Index used by C_EditMode.SetActiveLayout is the position in the combined
-- (presets + custom) list that EditModeManagerFrame:GetLayouts() returns.
function Layout:List()
    local out = {}
    if not self:IsAvailable() or not EditModeManagerFrame.layoutInfo then return out end
    local layouts = safe(EditModeManagerFrame.GetLayouts, EditModeManagerFrame)
    if type(layouts) ~= "table" then return out end
    for index, info in ipairs(layouts) do
        if info.layoutName then
            out[#out + 1] = { id = index, name = info.layoutName }
        end
    end
    return out
end

function Layout:GetCurrent()
    if not self:IsAvailable() then return end
    local active = safe(EditModeManagerFrame.GetActiveLayoutInfo, EditModeManagerFrame)
    if active and active.layoutName then
        local activeIndex = EditModeManagerFrame.layoutInfo and EditModeManagerFrame.layoutInfo.activeLayout
        return { id = activeIndex, name = active.layoutName }
    end
end

function Layout:Apply(target)
    if not self:IsAvailable() then return false, "Edit Mode unavailable" end
    if EditModeManagerFrame:IsShown() then return false, "Edit Mode is open" end
    local entry = findTarget(self:List(), target)
    if not entry then return false, "layout not found" end
    local current = self:GetCurrent()
    if current and current.name == entry.name then return "unchanged" end
    C_EditMode.SetActiveLayout(entry.id)
    return "changed"
end

---------------------------------------------------------------------------
-- Equipment sets
---------------------------------------------------------------------------
local Gear = {}
SS.Adapters.gear = Gear

function Gear:IsAvailable()
    return C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs and C_EquipmentSet.UseEquipmentSet
        and (not C_EquipmentSet.CanUseEquipmentSets or C_EquipmentSet.CanUseEquipmentSets())
end

function Gear:List()
    local out = {}
    if not self:IsAvailable() then return out end
    for _, id in ipairs(safe(C_EquipmentSet.GetEquipmentSetIDs) or {}) do
        local name, icon, setID, isEquipped, numItems, numEquipped, numInInventory, numLost =
            safe(C_EquipmentSet.GetEquipmentSetInfo, id)
        if name then
            out[#out + 1] = {
                id = setID or id, name = name, icon = icon, equipped = isEquipped,
                numItems = numItems or 0, numEquipped = numEquipped or 0,
                numInInventory = numInInventory or 0, numLost = numLost or 0,
            }
        end
    end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end

function Gear:GetCurrent()
    for _, e in ipairs(self:List()) do
        if e.equipped then return { id = e.id, name = e.name } end
    end
end

function Gear:Apply(target)
    if not self:IsAvailable() then return false, "equipment manager unavailable" end
    local entry = findTarget(self:List(), target)
    if not entry then return false, "set not found" end
    if entry.equipped then return "unchanged" end
    if C_EquipmentSet.EquipmentSetContainsLockedItems
        and C_EquipmentSet.EquipmentSetContainsLockedItems(entry.id) then
        return false, "set contains locked items"
    end
    C_EquipmentSet.UseEquipmentSet(entry.id)
    -- Items that are neither worn nor in your bags (usually in the bank) can't be
    -- equipped now; SpecSync retries when the bank is opened (if enabled).
    if entry.numLost > 0 and not SS.bankOpen then
        local msg = SpecSwapDB.equipFromBank
            and "%d item(s) from '%s' are not in your bags. They will be equipped next time you open your bank."
            or "%d item(s) from '%s' are not in your bags, so they weren't equipped."
        SS.Print(msg:format(entry.numLost, entry.name))
    end
    return "changed"
end

-- The set a saved target points at, or nil.
function Gear:Resolve(target)
    if not target or not self:IsAvailable() then return end
    return findTarget(self:List(), target)
end

-- True when the target set is fully worn (or doesn't exist / no target).
function Gear:IsTargetEquipped(target)
    local entry = findTarget(self:List(), target)
    return not entry or entry.equipped
end

---------------------------------------------------------------------------
-- Cooldown Manager layouts (Blizzard_CooldownViewer, "forever" UI source)
-- CooldownViewerSettings:GetLayoutManager() owns the layouts. Each layout is
-- tied to a class/spec tag, and only layouts for the current spec can be
-- activated. CooldownViewerSettings:SetActiveLayoutByID() is what Blizzard's
-- own dropdown uses: it switches, saves (C_CooldownViewer.SetLayoutData) and
-- refreshes. The manager's method of the same name only changes memory.
---------------------------------------------------------------------------
local CDM = {}
SS.Adapters.cdm = CDM

local STARTER_ID = "starter" -- Blizzard's default/starter layout (active ID nil or 0)
local STARTER_NAME = "Starter layout"
local DISABLED_ID = "disabled" -- turns the Cooldown Manager off entirely
local DISABLED_NAME = "Disabled"
local ENABLE_CVAR = "cooldownViewerEnabled"

local function getCVar(name)
    if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
    return GetCVar and GetCVar(name)
end

local function setCVar(name, value)
    if C_CVar and C_CVar.SetCVar then return C_CVar.SetCVar(name, value) end
    return SetCVar and SetCVar(name, value)
end

function CDM:IsEnabled()
    return getCVar(ENABLE_CVAR) ~= "0"
end

-- Returns true if the value actually changed.
function CDM:SetEnabled(enabled)
    if self:IsEnabled() == enabled then return false end
    setCVar(ENABLE_CVAR, enabled and "1" or "0")
    return true
end

local function ensureLoaded()
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.LoadAddOn
        and not C_AddOns.IsAddOnLoaded("Blizzard_CooldownViewer") then
        pcall(C_AddOns.LoadAddOn, "Blizzard_CooldownViewer")
    end
end

function CDM:GetSettings()
    ensureLoaded()
    return _G.CooldownViewerSettings
end

function CDM:GetManager()
    local settings = self:GetSettings()
    if settings and type(settings.GetLayoutManager) == "function" then
        return safe(settings.GetLayoutManager, settings)
    end
end

function CDM:IsAvailable()
    if C_CooldownViewer and C_CooldownViewer.IsCooldownViewerAvailable
        and not safe(C_CooldownViewer.IsCooldownViewerAvailable) then
        return false
    end
    local m = self:GetManager()
    return m ~= nil and type(m.EnumerateLayouts) == "function"
end

local function getName(layout)
    return safe(_G.CooldownManagerLayout_GetName, layout) or layout.layoutName or layout.name
end

local function getTag(layout)
    return safe(_G.CooldownManagerLayout_GetClassAndSpecTag, layout) or layout.classAndSpecTag
end

local function canActivate(m, layout)
    if type(m.CanActivateLayout) == "function" then
        local ok, result = pcall(m.CanActivateLayout, m, layout)
        if ok then return result and true or false end
    end
    return true
end

function CDM:List()
    local out, m = {}, self:GetManager()
    if not m or type(m.EnumerateLayouts) ~= "function" then
        return { { id = DISABLED_ID, name = DISABLED_NAME, usable = true } }
    end

    local ok, iter, state, init = pcall(m.EnumerateLayouts, m)
    if ok and type(iter) == "function" then
        for key, layout in iter, state, init do
            if type(layout) == "table" then
                local id = safe(_G.CooldownManagerLayout_GetID, layout) or layout.layoutID or key
                local usable = canActivate(m, layout)
                out[#out + 1] = {
                    id = id,
                    name = getName(layout) or ("Layout " .. tostring(id)),
                    tag = getTag(layout),
                    usable = usable,
                    note = not usable and " |cff888888(other spec)|r" or nil,
                }
            end
        end
    end
    table.sort(out, function(a, b) return tostring(a.name):lower() < tostring(b.name):lower() end)
    table.insert(out, 1, { id = STARTER_ID, name = STARTER_NAME, usable = true })
    table.insert(out, 1, { id = DISABLED_ID, name = DISABLED_NAME, usable = true })
    return out
end

function CDM:GetCurrent()
    if not self:IsEnabled() then return { id = DISABLED_ID, name = DISABLED_NAME } end
    local m = self:GetManager()
    if not m or type(m.GetActiveLayoutID) ~= "function" then return end
    local id = safe(m.GetActiveLayoutID, m)
    if id == nil or id == 0 then return { id = STARTER_ID, name = STARTER_NAME } end
    local layout = type(m.GetLayout) == "function" and safe(m.GetLayout, m, id)
    return { id = id, name = (layout and getName(layout)) or ("Layout " .. tostring(id)) }
end

local function resolve(entries, target)
    -- IDs survive renames; names are the fallback if the layout was re-imported.
    for _, e in ipairs(entries) do
        if target.id ~= nil and e.id == target.id then return e end
    end
    for _, e in ipairs(entries) do
        if target.name and e.name == target.name then return e end
    end
end

function CDM:Apply(target)
    if target.id == DISABLED_ID then
        return self:SetEnabled(false) and "changed" or "unchanged"
    end

    -- Any real layout needs the Cooldown Manager switched on first.
    local enabledNow = self:SetEnabled(true)

    local settings, m = self:GetSettings(), self:GetManager()
    if not (settings and m) then return false, "Cooldown Manager unavailable", enabledNow end
    if settings:IsShown() then return false, "Cooldown Manager settings are open" end

    local entry = resolve(self:List(), target)
    if not entry then return false, "layout not found" end
    local current = self:GetCurrent()
    if current and current.id == entry.id then return enabledNow and "changed" or "unchanged" end

    if entry.id == STARTER_ID then
        if type(settings.UseDefaultLayout) ~= "function" then return false, "cannot select starter layout" end
        local ok, err = pcall(settings.UseDefaultLayout, settings)
        if not ok then return false, tostring(err) end
        return "changed"
    end

    -- Spec info can lag a moment behind the swap; ask Core to retry once.
    if not entry.usable then return false, "layout belongs to a different spec", true end

    local ok, err
    if type(settings.SetActiveLayoutByID) == "function" then
        ok, err = pcall(settings.SetActiveLayoutByID, settings, entry.id)
    else
        ok, err = pcall(m.SetActiveLayoutByID, m, entry.id)
        if ok and type(m.SaveLayouts) == "function" then pcall(m.SaveLayouts, m) end
    end
    if not ok then return false, tostring(err) end

    local now = self:GetCurrent()
    if not now or now.id ~= entry.id then return false, "switch was rejected", true end
    return "changed"
end

function CDM:Dump()
    local m = self:GetManager()
    SS.Print("CooldownViewerSettings: " .. tostring(_G.CooldownViewerSettings ~= nil)
        .. ", layout manager: " .. tostring(m ~= nil))
    if not m then return end
    for _, e in ipairs(self:List()) do
        SS.Print(("  id=%s name=%s tag=%s usable=%s"):format(
            tostring(e.id), tostring(e.name), tostring(e.tag), tostring(e.usable)))
    end
    local cur = self:GetCurrent()
    SS.Print("Active: " .. (cur and (cur.name .. " (id " .. tostring(cur.id) .. ")") or "?"))
end

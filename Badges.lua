local _, SS = ...
local safe = SS.safe

-- Small badges on equipped, bag and bank items showing the icon of each
-- equipment set they belong to. Which sets show is chosen in settings. The
-- border is blue / orange for sets mapped to Primary / Secondary, grey otherwise.

local BADGE_SIZE = 14
local FALLBACK_ICON = 134400 -- question mark
local PER_ROW, MAX_BADGES = 2, 4 -- what fits on an item icon
-- Border colour: the spec the set is mapped to, grey for any other set.
local SPEC_COLOR = {
    ["group:1"] = { 0.20, 0.55, 1.00 }, -- Primary: blue
    ["group:2"] = { 1.00, 0.55, 0.10 }, -- Secondary: orange
}
local OTHER_COLOR = { 0.55, 0.55, 0.55 }

local Badges = {}
SS.Badges = Badges

-- Sets hidden from badges, per character, by name. Every set shows by default.
function SS:IsBadgeSetShown(name)
    local hidden = SpecSwapCharDB and SpecSwapCharDB.hiddenBadgeSets
    return not (hidden and hidden[name])
end

function SS:SetBadgeSetShown(name, shown)
    SpecSwapCharDB.hiddenBadgeSets = SpecSwapCharDB.hiddenBadgeSets or {}
    SpecSwapCharDB.hiddenBadgeSets[name] = (not shown) or nil
    self:RefreshBadges()
end

local function Enabled()
    return SpecSwapDB and SpecSwapDB.showBadges ~= false
end

---------------------------------------------------------------------------
-- Which bag slots belong to which spec's set
---------------------------------------------------------------------------
-- exact["bag:slot"] = { [groupIndex] = true } for items whose stored
-- location checks out; byItemID[itemID] = { ... } for the rest (location
-- unknown or stale), matched by item ID instead.
local exact, byItemID = {}, {}
-- "group" below is the position of a set in the list of sets shown as badges.
local groupIcon = {} -- [group] = the set's icon
local groupColor = {} -- [group] = border colour
local numGroups = 0
local setItemIDs = {} -- [itemID] = { [groupIndex] = true }, every item in each set
local slotButtons = {} -- character window slots seen so far
local builtAt, dirty = -1, true
local hooked = false

-- Returns bag, slot for a set item stored in a bag (player or bank), "worn" for
-- an equipped item, or nil when the location can't be read.
local function DecodeLocation(location)
    if type(location) ~= "number" or location < 0 or not EquipmentManager_GetLocationData then return end
    local data = safe(EquipmentManager_GetLocationData, location)
    if not data then return end
    if data.isBags and data.bag and data.slot then return data.bag, data.slot end
    if data.isPlayer then return "worn" end
end

local function Mark(map, key, group)
    local t = map[key]
    if not t then
        t = {}
        map[key] = t
    end
    t[group] = true
end

local function Build()
    wipe(exact)
    wipe(byItemID)
    wipe(groupIcon)
    wipe(groupColor)
    numGroups = 0
    wipe(setItemIDs)
    if not (C_EquipmentSet and C_EquipmentSet.GetItemIDs and SpecSwapCharDB) then return end

    local getItemID = C_Container and C_Container.GetContainerItemID
    -- Which spec each set is mapped to, for the border colour.
    local specOf = {}
    for i = #SS.SPEC_GROUPS, 1, -1 do
        local spec = SS.SPEC_GROUPS[i]
        local entry = SS.Adapters.gear:Resolve(SS:GetMapping(spec.key).gear)
        if entry then specOf[entry.name] = spec.key end
    end

    for _, entry in ipairs(SS.Adapters.gear:List()) do
        if SS:IsBadgeSetShown(entry.name) then
            numGroups = numGroups + 1
            local group = numGroups
            groupIcon[group] = entry.icon
            groupColor[group] = SPEC_COLOR[specOf[entry.name]] or OTHER_COLOR
            local ids = safe(C_EquipmentSet.GetItemIDs, entry.id) or {}
            local locations = C_EquipmentSet.GetItemLocations and safe(C_EquipmentSet.GetItemLocations, entry.id) or {}
            for invSlot, itemID in pairs(ids) do
                -- 0/1/nil mean empty or ignored slots.
                if type(itemID) == "number" and itemID > 1 then
                    Mark(setItemIDs, itemID, group)
                    local bag, slot = DecodeLocation(locations[invSlot])
                    if bag == "worn" then
                        -- Equipped, not in a bag: nothing to badge.
                    elseif bag and getItemID and safe(getItemID, bag, slot) == itemID then
                        Mark(exact, bag .. ":" .. slot, group)
                    else
                        Mark(byItemID, itemID, group)
                    end
                end
            end
        end
    end
end

-- Rebuilt at most once per frame, plus whenever mappings change.
local function EnsureBuilt()
    local now = GetTime()
    if dirty or now ~= builtAt then
        Build()
        builtAt, dirty = now, false
    end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function CreateBadge(button, index)
    local badge = CreateFrame("Frame", nil, button)
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    local col, row = (index - 1) % PER_ROW, math.floor((index - 1) / PER_ROW)
    badge:SetPoint("TOPLEFT", button, "TOPLEFT", 1 + col * (BADGE_SIZE + 1), -1 - row * (BADGE_SIZE + 1))
    badge:SetFrameLevel(button:GetFrameLevel() + 5)

    badge.border = badge:CreateTexture(nil, "OVERLAY", nil, 6)
    badge.border:SetAllPoints()

    badge.icon = badge:CreateTexture(nil, "OVERLAY", nil, 7)
    badge.icon:SetPoint("TOPLEFT", 1, -1)
    badge.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    badge.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trim the icon's built-in edge
    return badge
end

local function SetBadges(button, groups)
    local list = button.SpecSyncBadges
    local shown = 0
    if groups then
        for group = 1, numGroups do
            if groups[group] and shown < MAX_BADGES then
                shown = shown + 1
                if not list then
                    list = {}
                    button.SpecSyncBadges = list
                end
                local badge = list[shown] or CreateBadge(button, shown)
                list[shown] = badge
                local c = groupColor[group] or OTHER_COLOR
                badge.border:SetColorTexture(c[1], c[2], c[3], 1)
                badge.icon:SetTexture(groupIcon[group] or FALLBACK_ICON)
                badge:Show()
            end
        end
    end
    if list then
        for i = shown + 1, #list do list[i]:Hide() end
    end
end

-- itemID can be passed for slots that aren't live (e.g. Bagnon's cached bank).
local function UpdateButton(button, bag, slot, itemID)
    if not (Enabled() and bag and slot) then
        SetBadges(button, nil)
        return
    end
    EnsureBuilt()
    local groups = exact[bag .. ":" .. slot]
    if not groups then
        itemID = itemID or (C_Container and C_Container.GetContainerItemID
            and safe(C_Container.GetContainerItemID, bag, slot))
        groups = itemID and byItemID[itemID]
    end
    SetBadges(button, groups)
end

-- Character window gear slots. Matching by item ID also covers rings and
-- trinkets worn in the other slot of the pair.
local function UpdateSlotButton(button)
    local slot = button and button.GetID and button:GetID()
    if not (slot and INVSLOT_FIRST_EQUIPPED and slot >= INVSLOT_FIRST_EQUIPPED
        and slot <= INVSLOT_LAST_EQUIPPED) then
        return -- bag slots use the same function
    end
    slotButtons[button] = true
    local itemID = Enabled() and GetInventoryItemID("player", slot)
    if not itemID then
        SetBadges(button, nil)
        return
    end
    EnsureBuilt()
    SetBadges(button, setItemIDs[itemID])
end

-- Bagnon (BagBrother) item buttons.
local function BagBrotherAddon()
    local addon = _G.BagBrother or _G.Bagnon
    if addon and (addon.ContainerItem or addon.Item) then return addon end
end

local function UpdateBagnonButton(button)
    local addon = BagBrotherAddon()
    if not (addon and button.GetBag and button.GetID) then return end
    local frame = button.frame
    -- Another character's bags: those aren't this character's sets.
    if frame and frame.GetOwner and addon.player and frame:GetOwner() ~= addon.player then
        SetBadges(button, nil)
        return
    end
    local info = button.info
    local itemID = info and info.itemID
    if not itemID then
        SetBadges(button, nil)
        return
    end
    local cached = button.IsCached and button:IsCached()
    UpdateButton(button, button:GetBag(), button:GetID(), cached and itemID or nil)
end

local function UpdateBagButton(button)
    if button.GetBagID then UpdateButton(button, button:GetBagID(), button:GetID()) end
end

local function UpdateBankButton(button)
    if button.GetBankTabID then UpdateButton(button, button:GetBankTabID(), button:GetContainerSlotID()) end
end

local function UpdateContainerFrame(frame)
    if not frame.EnumerateValidItems then return end
    for _, button in frame:EnumerateValidItems() do UpdateBagButton(button) end
end

local function EachContainerFrame(fn)
    if ContainerFrameCombinedBags then fn(ContainerFrameCombinedBags) end
    if ContainerFrameContainer and ContainerFrameContainer.ContainerFrames then
        for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do fn(frame) end
    end
end

-- includeBagnon: also redraw Bagnon. It redraws itself when bags change, so
-- that's only needed when the sets or settings change.
function Badges:RefreshAll(includeBagnon)
    dirty = true
    if includeBagnon and Badges.bagnon and Badges.RefreshBagnon then Badges.RefreshBagnon() end
    EachContainerFrame(function(frame)
        if frame:IsShown() then UpdateContainerFrame(frame) end
    end)
    for button in pairs(slotButtons) do UpdateSlotButton(button) end
    if BankPanel and BankPanel:IsShown() and BankPanel.EnumerateValidItems then
        for button in BankPanel:EnumerateValidItems() do UpdateBankButton(button) end
    end
end

function Badges:Dump()
    local P = SS.Print
    P(("Badges: %s. Hooks: Blizzard UI %s, Bagnon %s."):format(
        Enabled() and "on" or "|cffff5555off|r", hooked and "yes" or "no", self.bagnon and "yes" or "no"))
    dirty = true
    EnsureBuilt()
    local sets = SS.Adapters.gear:List()
    if #sets == 0 then P("  No equipment sets.") end
    local group = 0
    for _, entry in ipairs(sets) do
        if SS:IsBadgeSetShown(entry.name) then
            group = group + 1
            local nExact, nByID = 0, 0
            for _, g in pairs(exact) do if g[group] then nExact = nExact + 1 end end
            for _, g in pairs(byItemID) do if g[group] then nByID = nByID + 1 end end
            P(("  %s: shown, %d item(s) in bags/bank by location, %d by item ID"):format(entry.name, nExact, nByID))
        else
            P(("  %s: hidden"):format(entry.name))
        end
    end
end

function SS:RefreshBadges()
    Badges:RefreshAll(true)
end

---------------------------------------------------------------------------
-- Hooks
---------------------------------------------------------------------------
local function InstallHooks()
    if hooked then return end
    hooked = true

    -- Bags: the frames already exist, so hook each one.
    EachContainerFrame(function(frame)
        if frame.UpdateItems then hooksecurefunc(frame, "UpdateItems", UpdateContainerFrame) end
    end)

    -- Bank: item buttons are created from these mixins when the bank first
    -- opens, so hooking the mixin covers every button.
    local mixin = CamelotBankPanelItemButtonMixin or BankPanelItemButtonMixin
    if mixin and mixin.Refresh then hooksecurefunc(mixin, "Refresh", UpdateBankButton) end

    -- Character window: every gear slot refreshes through this function.
    if PaperDollItemSlotButton_Update then
        hooksecurefunc("PaperDollItemSlotButton_Update", UpdateSlotButton)
    end

    -- Bagnon: buttons look methods up on the class, so hooking it covers all.
    local addon = BagBrotherAddon()
    local class = addon and (addon.ContainerItem or addon.Item)
    if class and class.Update then
        hooksecurefunc(class, "Update", UpdateBagnonButton)
        Badges.bagnon = true
    end
end

-- Bagnon redraws its buttons through its own message bus; asking it to
-- refresh is the simplest way to update every visible button.
local function RefreshBagnon()
    local addon = BagBrotherAddon()
    if addon and addon.Frames and addon.Frames.Update then
        safe(addon.Frames.Update, addon.Frames)
    end
end
Badges.RefreshBagnon = RefreshBagnon

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        InstallHooks()
    end
    Badges:RefreshAll(event == "EQUIPMENT_SETS_CHANGED")
    if event == "EQUIPMENT_SETS_CHANGED" and SS.RefreshOptions then SS:RefreshOptions() end
end)
events:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "EQUIPMENT_SETS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED" }) do
    pcall(events.RegisterEvent, events, e)
end

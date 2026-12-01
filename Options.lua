local _, SS = ...

local NONE = "|cff888888- No change -|r"
local KINDS = {
    { kind = "layout", title = "Edit Mode layout" },
    { kind = "cdm",    title = "Cooldown Manager" },
    { kind = "gear",   title = "Equipment set" },
}

local panel, category
local rows = {}

local function MakeCheckbox(parent, label, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb.text = cb.text or cb.Text
    cb.text:SetText(label)
    cb:SetScript("OnShow", function(self) self:SetChecked(get()) end)
    cb:SetScript("OnClick", function(self) set(self:GetChecked()) end)
    return cb
end

local function SetupDropdown(dropdown, specKey, kind)
    local adapter = SS.Adapters[kind]
    dropdown:SetupMenu(function(_, root)
        local mapping = SS:GetMapping(specKey)
        root:CreateRadio(NONE,
            function() return mapping[kind] == nil end,
            function() SS:SetMapping(specKey, kind, nil) end)

        local entries = adapter:List()
        if #entries == 0 then
            root:CreateTitle(adapter:IsAvailable() and "Nothing saved yet" or "Not available on this client")
        end
        for _, e in ipairs(entries) do
            root:CreateRadio(e.name .. (e.note or ""),
                function() return mapping[kind] ~= nil and mapping[kind].name == e.name end,
                function() SS:SetMapping(specKey, kind, { id = e.id, name = e.name }) end)
        end

        -- Keep a saved target visible even if it no longer exists.
        local saved = mapping[kind]
        if saved then
            local found = false
            for _, e in ipairs(entries) do if e.name == saved.name then found = true end end
            if not found then
                root:CreateRadio("|cffff5555" .. tostring(saved.name) .. " (missing)|r",
                    function() return true end, function() end)
            end
        end
    end)
end

local MARGIN, COLUMN_GAP, COLUMN_HEIGHT = 16, 14, 242
local desc, announce, onLogin, fromBank, badges, badgeHeader, badgeNone
local setChecks = {}
local SET_COLUMNS, SET_ROW_HEIGHT = 3, 26

local function CreateColumn(index, spec)
    local col = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    col:SetHeight(COLUMN_HEIGHT)
    if index == 1 then
        col:SetPoint("TOPLEFT", fromBank, "BOTTOMLEFT", 4, -16)
    else
        col:SetPoint("TOPLEFT", rows[index - 1], "TOPRIGHT", COLUMN_GAP, 0)
    end
    col:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    col:SetBackdropColor(0, 0, 0, 0.35)

    col.title = col:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    col.title:SetPoint("TOPLEFT", 14, -12)
    col.title:SetText(spec.label)

    col.badge = col:CreateFontString(nil, "ARTWORK", "GameFontGreen")
    col.badge:SetPoint("LEFT", col.title, "RIGHT", 8, 0)
    col.badge:SetText("ACTIVE")

    col.dropdowns = {}
    local y = -44
    for _, def in ipairs(KINDS) do
        local label = col:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        label:SetPoint("TOPLEFT", 14, y)
        label:SetText(def.title:upper())

        local dd = CreateFrame("DropdownButton", nil, col, "WowStyle1DropdownTemplate")
        dd:SetPoint("TOPLEFT", 14, y - 14)
        dd:SetPoint("TOPRIGHT", -14, y - 14)
        dd:SetDefaultText(NONE)
        SetupDropdown(dd, spec.key, def.kind)
        col.dropdowns[def.kind] = dd
        y = y - 56
    end

    local capture = CreateFrame("Button", nil, col, "UIPanelButtonTemplate")
    capture:SetSize(130, 22)
    capture:SetPoint("BOTTOMLEFT", 14, 12)
    capture:SetText("Use current")
    capture:SetScript("OnClick", function()
        SS:CaptureCurrent(spec.key)
        for _, dd in pairs(col.dropdowns) do dd:GenerateMenu() end
    end)
    capture:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Use current setup")
        GameTooltip:AddLine("Fill " .. spec.label .. " with the Edit Mode layout, Cooldown Manager layout and equipment set that are active right now.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    capture:SetScript("OnLeave", GameTooltip_Hide)

    return col
end

-- "Gear badges" section under the spec columns: a master switch plus one
-- checkbox per equipment set.
local function CreateBadgeSection()
    badgeHeader = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    badgeHeader:SetPoint("TOPLEFT", rows[1], "BOTTOMLEFT", 0, -18)
    badgeHeader:SetText("Gear badges")

    badges = MakeCheckbox(panel, "Show equipment set icons on gear you're wearing and in your bags and bank",
        function() return SpecSwapDB.showBadges end,
        function(v)
            SpecSwapDB.showBadges = v
            SS:RefreshBadges()
            SS:RefreshOptions()
        end)
    badges:SetPoint("TOPLEFT", badgeHeader, "BOTTOMLEFT", -4, -6)
    badges:SetChecked(SpecSwapDB.showBadges)

    badgeNone = panel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    badgeNone:SetPoint("TOPLEFT", badges, "BOTTOMLEFT", 8, -6)
    badgeNone:SetText("You don't have any equipment sets yet.")
end

local function CreateSetCheck()
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb.text = cb.text or cb.Text
    cb.icon = cb:CreateTexture(nil, "ARTWORK")
    cb.icon:SetSize(18, 18)
    cb.icon:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cb.text:ClearAllPoints()
    cb.text:SetPoint("LEFT", cb.icon, "RIGHT", 6, 0)
    cb.text:SetJustifyH("LEFT")
    cb.text:SetWordWrap(false)
    cb:SetScript("OnClick", function(self) SS:SetBadgeSetShown(self.setName, self:GetChecked()) end)
    return cb
end

local function BuildSetList()
    local sets = SS.Adapters.gear:List()
    local enabled = SpecSwapDB.showBadges
    for i, e in ipairs(sets) do
        local cb = setChecks[i] or CreateSetCheck()
        setChecks[i] = cb
        cb.setName = e.name
        cb.icon:SetTexture(e.icon or 134400)
        cb.icon:SetDesaturated(not enabled)
        cb.text:SetText(e.name)
        cb:SetChecked(SS:IsBadgeSetShown(e.name))
        cb:SetEnabled(enabled)
        cb.text:SetFontObject(enabled and "GameFontHighlight" or "GameFontDisable")
        cb:Show()
    end
    for i = #sets + 1, #setChecks do setChecks[i]:Hide() end
    badgeNone:SetShown(#sets == 0)
end

-- Size everything from the panel's real width so nothing spills outside the
-- settings window, whatever its size.
local function LayoutPanel()
    local width = panel:GetWidth()
    if not width or width <= 0 then return end
    local inner = width - MARGIN * 2
    local colWidth = math.floor((inner - COLUMN_GAP) / 2)
    desc:SetWidth(inner)
    onLogin:ClearAllPoints()
    onLogin:SetPoint("TOPLEFT", announce, "TOPLEFT", colWidth + COLUMN_GAP, 0)
    for _, col in ipairs(rows) do col:SetWidth(colWidth) end
    if badges then
        local setWidth = math.floor((inner - 8) / SET_COLUMNS)
        for i, cb in ipairs(setChecks) do
            local c, r = (i - 1) % SET_COLUMNS, math.floor((i - 1) / SET_COLUMNS)
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", badges, "BOTTOMLEFT", 8 + c * setWidth, -2 - r * SET_ROW_HEIGHT)
            cb.text:SetWidth(setWidth - 52)
        end
    end
end

local function BuildRows()
    local currentKey = SS:GetCurrentSpec()
    for i, spec in ipairs(SS.SPEC_GROUPS) do
        local col = rows[i] or CreateColumn(i, spec)
        rows[i] = col

        local active = spec.key == currentKey
        col.badge:SetShown(active)
        if active then
            col:SetBackdropBorderColor(0.2, 1, 0.6, 0.9)
        else
            col:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.8)
        end
        for _, dd in pairs(col.dropdowns) do dd:GenerateMenu() end
    end
    if not badges then CreateBadgeSection() end
    badges:SetChecked(SpecSwapDB.showBadges)
    BuildSetList()
    LayoutPanel()
end

function SS:InitOptions()
    panel = CreateFrame("Frame")
    panel.name = "SpecSync"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("SpecSync")

    desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetJustifyH("LEFT")
    desc:SetText("Choose what to load for your Primary and Secondary spec. When you swap spec, SpecSync switches your Edit Mode layout, Cooldown Manager layout and equipment set. Mappings are saved per character. Changes made in combat wait until combat ends.")

    announce = MakeCheckbox(panel, "Print a message when profiles are applied",
        function() return SpecSwapDB.announce end, function(v) SpecSwapDB.announce = v end)
    announce:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -4, -10)

    onLogin = MakeCheckbox(panel, "Also apply on login",
        function() return SpecSwapDB.applyOnLogin end, function(v) SpecSwapDB.applyOnLogin = v end)
    onLogin:SetPoint("TOPLEFT", announce, "TOPLEFT", 340, 0)

    fromBank = MakeCheckbox(panel, "Equip set items from the bank when you open it",
        function() return SpecSwapDB.equipFromBank end, function(v) SpecSwapDB.equipFromBank = v end)
    fromBank:SetPoint("TOPLEFT", announce, "BOTTOMLEFT", 0, 0)
    fromBank:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Equip set items from the bank")
        GameTooltip:AddLine("If some pieces of your spec's equipment set were in the bank when you swapped spec, equip them the next time you open the bank.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fromBank:SetScript("OnLeave", GameTooltip_Hide)


    panel:SetScript("OnShow", BuildRows)
    panel:SetScript("OnSizeChanged", function() if #rows > 0 then LayoutPanel() end end)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "SpecSync")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function SS:RefreshOptions()
    if panel and panel:IsShown() then BuildRows() end
end

function SS:OpenOptions()
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end

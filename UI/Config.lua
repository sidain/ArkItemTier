-- ArkItemTier: Options -> AddOns settings panel
--
-- Uses the current retail Settings API (RegisterCanvasLayoutCategory +
-- RegisterAddOnCategory). The old InterfaceOptions_AddCategory path was
-- removed years ago, so this is the only supported way to get a panel
-- listed under Options -> AddOns.

ArkItemTier = ArkItemTier or {}
ArkItemTier.Config = {}

local function RequestRefresh()
    ArkItemTier.Cache.Clear()
    if ArkItemTier.ArkInv and ArkItemTier.ArkInv.RefreshAll then
        ArkItemTier.ArkInv.RefreshAll()
    end
end

function ArkItemTier.Config.BuildSettingsPanel()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end

    local panel = CreateFrame("Frame")
    panel.OnCommit  = function() end
    panel.OnDefault = function() end
    panel.OnRefresh = function() end

    local category, layout = Settings.RegisterCanvasLayoutCategory(panel, "ArkItemTier")
    layout:AddAnchorPoint("TOPLEFT", 10, -10)
    layout:AddAnchorPoint("BOTTOMRIGHT", -10, 10)
    panel:Hide()

    -- Register right away so the category shows up even if a control below fails.
    Settings.RegisterAddOnCategory(category)
    ArkItemTier.Config.CategoryID = category:GetID()

    -- ── layout helper ───────────────────────────────────────────────────
    local lastCtrl = nil
    local function Place(frame, extraY)
        if lastCtrl then
            frame:SetPoint("TOPLEFT", lastCtrl, "BOTTOMLEFT", 0, extraY or -6)
        else
            frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, extraY or -6)
        end
        lastCtrl = frame
    end

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("ArkItemTier")
    lastCtrl = title

    local subtitle = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetText("Upgrade-track badges for ArkInventory item icons.")
    Place(subtitle, -4)

    -- ── checkbox helper ─────────────────────────────────────────────────
    local function AddCheckbox(label, tooltip, getter, setter)
        local cb = CreateFrame("CheckButton", nil, panel, "InterfaceOptionsCheckButtonTemplate")
        cb.Text:SetText(label)
        cb.tooltipText = label
        cb.tooltipRequirement = tooltip
        cb:SetScript("OnShow", function(self) self:SetChecked(getter()) end)
        cb:SetScript("OnClick", function(self)
            setter(self:GetChecked())
            RequestRefresh()
        end)
        Place(cb)
        return cb
    end

    AddCheckbox("Enable ArkItemTier",
        "Show upgrade-track badges on ArkInventory item icons.",
        function() return ArkItemTier.DB and ArkItemTier.DB.enabled end,
        function(v) if ArkItemTier.DB then ArkItemTier.DB.enabled = v end end)

    AddCheckbox("Color-coded Badges",
        "Tint each badge with the color of its upgrade track.",
        function() return ArkItemTier.DB and ArkItemTier.DB.useColors end,
        function(v) if ArkItemTier.DB then ArkItemTier.DB.useColors = v end end)

    AddCheckbox("Debug Output",
        "Print resolved tracks to the chat frame.",
        function() return ArkItemTier.DB and ArkItemTier.DB.debug end,
        function(v) if ArkItemTier.DB then ArkItemTier.DB.debug = v end end)

    -- ── display mode dropdown ───────────────────────────────────────────
    local modeLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    modeLabel:SetText("Display Mode")
    Place(modeLabel, -12)

    local modeDD = CreateFrame("Frame", "ArkItemTierModeDropdown", panel, "UIDropDownMenuTemplate")
    modeDD:SetPoint("TOPLEFT", modeLabel, "BOTTOMLEFT", -15, -2)
    UIDropDownMenu_SetWidth(modeDD, 220)

    local modeChoices = {
        { value = "short",  text = "Short  (E / V / C / H / M)" },
        { value = "abbrev", text = "Abbreviated  (Vet / Chmp / Hero)" },
        { value = "full",   text = "Full  (Veteran / Champion / Hero)" },
    }

    panel:HookScript("OnShow", function()
        UIDropDownMenu_Initialize(modeDD, function()
            for _, m in ipairs(modeChoices) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = m.text
                info.value = m.value
                info.func = function(self)
                    if ArkItemTier.DB then
                        ArkItemTier.DB.displayMode = self.value
                    end
                    UIDropDownMenu_SetSelectedValue(modeDD, self.value)
                    RequestRefresh()
                end
                UIDropDownMenu_AddButton(info)
            end
            UIDropDownMenu_SetSelectedValue(modeDD,
                (ArkItemTier.DB and ArkItemTier.DB.displayMode)
                or ArkItemTier.Constants.DefaultConfig.displayMode)
        end)
    end)

    -- ── anchor dropdown ─────────────────────────────────────────────────
    local anchorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    anchorLabel:SetText("Badge Position")
    anchorLabel:SetPoint("TOPLEFT", modeDD, "BOTTOMLEFT", 15, -18)

    local anchorDD = CreateFrame("Frame", "ArkItemTierAnchorDropdown", panel, "UIDropDownMenuTemplate")
    anchorDD:SetPoint("TOPLEFT", anchorLabel, "BOTTOMLEFT", -15, -2)
    UIDropDownMenu_SetWidth(anchorDD, 220)

    local anchorChoices = {
        { value = "TOPLEFT",     text = "Top Left" },
        { value = "TOPRIGHT",    text = "Top Right" },
        { value = "BOTTOMLEFT",  text = "Bottom Left" },
        { value = "BOTTOMRIGHT", text = "Bottom Right (may overlap stack count)" },
    }

    panel:HookScript("OnShow", function()
        UIDropDownMenu_Initialize(anchorDD, function()
            for _, a in ipairs(anchorChoices) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = a.text
                info.value = a.value
                info.func = function(self)
                    if ArkItemTier.DB then
                        ArkItemTier.DB.anchor = self.value
                    end
                    UIDropDownMenu_SetSelectedValue(anchorDD, self.value)
                    RequestRefresh()
                end
                UIDropDownMenu_AddButton(info)
            end
            UIDropDownMenu_SetSelectedValue(anchorDD,
                (ArkItemTier.DB and ArkItemTier.DB.anchor)
                or ArkItemTier.Constants.DefaultConfig.anchor)
        end)
    end)

    -- ── font size slider ────────────────────────────────────────────────
    local fontSizeSlider = CreateFrame("Slider", "ArkItemTierFontSizeSlider", panel, "OptionsSliderTemplate")
    fontSizeSlider:SetPoint("TOPLEFT", anchorDD, "BOTTOMLEFT", 15, -18)
    fontSizeSlider:SetWidth(220)
    fontSizeSlider:SetMinMaxValues(0.5, 2.0)
    fontSizeSlider:SetValueStep(0.1)
    fontSizeSlider:SetObeyStepOnDrag(true)
    fontSizeSlider.Low:SetText("50%")
    fontSizeSlider.High:SetText("200%")

    local function RefreshFontSizeLabel(value)
        fontSizeSlider.Text:SetText(string.format("Badge Size: %.1fx", value))
    end

    fontSizeSlider:SetScript("OnValueChanged", function(_, value)
        value = tonumber(value)
        if not value then return end
        if ArkItemTier.DB then
            ArkItemTier.DB.fontSize = value
        end
        RefreshFontSizeLabel(value)
        RequestRefresh()
    end)

    local function RefreshFontSizeSlider()
        local value = (ArkItemTier.DB and ArkItemTier.DB.fontSize)
            or ArkItemTier.Constants.DefaultConfig.fontSize
        fontSizeSlider:SetValue(value)
        RefreshFontSizeLabel(fontSizeSlider:GetValue())
    end

    RefreshFontSizeSlider()
    panel:HookScript("OnShow", RefreshFontSizeSlider)

    -- ── track legend ────────────────────────────────────────────────────
    local function ColorHex(color)
        if not color then return "ffffff" end
        return string.format("%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
    end

    local legendLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    legendLabel:SetText("Badge Legend")
    legendLabel:SetPoint("TOPLEFT", fontSizeSlider, "BOTTOMLEFT", -15, -20)

    local primaryOrder = { "Explorer", "Adventurer", "Veteran", "Champion", "Hero", "Myth" }
    local legendParts = {}
    for _, trackName in ipairs(primaryOrder) do
        local info = ArkItemTier.Constants.TrackInfo[trackName]
        if info then
            legendParts[#legendParts + 1] = string.format(
                "|cff%s%s|r - %s", ColorHex(info.color), info.short, trackName)
        end
    end

    local legendText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    legendText:SetPoint("TOPLEFT", legendLabel, "BOTTOMLEFT", 0, -6)
    legendText:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
    legendText:SetJustifyH("LEFT")
    legendText:SetSpacing(4)
    legendText:SetText(table.concat(legendParts, "    "))

    local pvpLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pvpLabel:SetPoint("TOPLEFT", legendText, "BOTTOMLEFT", 0, -8)
    pvpLabel:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
    pvpLabel:SetJustifyH("LEFT")
    pvpLabel:SetSpacing(4)

    local pvpOrder = { "Aspirant", "Combatant", "Challenger", "Rival", "Duelist", "Gladiator" }
    local pvpParts = {}
    for _, trackName in ipairs(pvpOrder) do
        local info = ArkItemTier.Constants.TrackInfo[trackName]
        if info then
            pvpParts[#pvpParts + 1] = string.format(
                "|cff%s%s|r - %s", ColorHex(info.color), info.short, trackName)
        end
    end
    pvpLabel:SetText("PvP: " .. table.concat(pvpParts, "    "))
end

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

    -- Forward-declared so the checkbox setter and the swatch can both see it.
    local colorSwatchBorder
    local function UpdateColorSwatchVisibility()
        if not colorSwatchBorder then return end
        local useColors = ArkItemTier.DB and ArkItemTier.DB.useColors
        colorSwatchBorder:SetShown(not useColors)
    end

    local colorsCheckbox = AddCheckbox("Color-coded Badges",
        "Tint each badge with the color of its upgrade track. When off, pick a single color for all badges below.",
        function() return ArkItemTier.DB and ArkItemTier.DB.useColors end,
        function(v)
            if ArkItemTier.DB then ArkItemTier.DB.useColors = v end
            UpdateColorSwatchVisibility()
        end)

    -- ── generic color picker (shown only while color-coding is off) ─────
    colorSwatchBorder = CreateFrame("Frame", nil, panel)
    colorSwatchBorder:SetSize(20, 20)
    colorSwatchBorder:SetPoint("LEFT", colorsCheckbox.Text, "RIGHT", 10, 0)

    local swatchEdge = colorSwatchBorder:CreateTexture(nil, "BACKGROUND")
    swatchEdge:SetAllPoints()
    swatchEdge:SetColorTexture(0, 0, 0, 1)

    local colorSwatch = CreateFrame("Button", "ArkItemTierColorSwatch", colorSwatchBorder)
    colorSwatch:SetPoint("TOPLEFT", 1, -1)
    colorSwatch:SetPoint("BOTTOMRIGHT", -1, 1)

    local swatchTexture = colorSwatch:CreateTexture(nil, "ARTWORK")
    swatchTexture:SetAllPoints()

    local function GetCustomColor()
        local db = ArkItemTier.DB
        local c = (db and db.customColor) or ArkItemTier.Constants.DefaultConfig.customColor
        return c[1], c[2], c[3]
    end

    local function RefreshSwatchTexture()
        swatchTexture:SetColorTexture(GetCustomColor())
    end

    colorSwatch:SetScript("OnClick", function()
        local r, g, b = GetCustomColor()

        local function ApplyColor()
            local newR, newG, newB = ColorPickerFrame:GetColorRGB()
            if ArkItemTier.DB then
                ArkItemTier.DB.customColor = { newR, newG, newB }
            end
            RefreshSwatchTexture()
            RequestRefresh()
        end

        local function OnCancel(previousValues)
            if previousValues and ArkItemTier.DB then
                ArkItemTier.DB.customColor = { previousValues.r, previousValues.g, previousValues.b }
            end
            RefreshSwatchTexture()
            RequestRefresh()
        end

        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b,
            hasOpacity = false,
            swatchFunc = ApplyColor,
            cancelFunc = OnCancel,
        })
    end)

    colorSwatch:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Badge Color")
        GameTooltip:AddLine("Click to choose the color used for all badges while Color-coded Badges is off.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    colorSwatch:SetScript("OnLeave", function() GameTooltip:Hide() end)

    RefreshSwatchTexture()
    UpdateColorSwatchVisibility()
    panel:HookScript("OnShow", function()
        RefreshSwatchTexture()
        UpdateColorSwatchVisibility()
    end)

    AddCheckbox("Debug Output",
        "Print resolved tracks to the chat frame.",
        function() return ArkItemTier.DB and ArkItemTier.DB.debug end,
        function(v) if ArkItemTier.DB then ArkItemTier.DB.debug = v end end)

    AddCheckbox("Case-Coded Upgrade Status",
        "Show the badge lower-case while the item can still be upgraded, and upper-case once it's at its track's max level.",
        function() return ArkItemTier.DB and ArkItemTier.DB.accentMaxed end,
        function(v) if ArkItemTier.DB then ArkItemTier.DB.accentMaxed = v end end)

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
        { value = "number", text = "Number  (1 - 6, by tier rank)" },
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
        fontSizeSlider.Text:SetText(string.format("Font Size: %.1fx", value))
    end

    local fontSizeBox = CreateFrame("EditBox", "ArkItemTierFontSizeBox", panel, "InputBoxTemplate")
    fontSizeBox:SetSize(50, 20)
    fontSizeBox:SetAutoFocus(false)
    fontSizeBox:SetNumeric(false)
    fontSizeBox:SetPoint("LEFT", fontSizeSlider, "RIGHT", 16, 0)

    fontSizeSlider:SetScript("OnValueChanged", function(_, value)
        value = tonumber(value)
        if not value then return end
        value = tonumber(string.format("%.1f", value))
        if ArkItemTier.DB then
            ArkItemTier.DB.fontSize = value
        end
        RefreshFontSizeLabel(value)
        if not fontSizeBox:HasFocus() then
            fontSizeBox:SetText(string.format("%.1f", value))
        end
        RequestRefresh()
    end)

    fontSizeBox:SetScript("OnEnterPressed", function(self)
        local value = tonumber(self:GetText())
        if not value then
            value = (ArkItemTier.DB and ArkItemTier.DB.fontSize)
                or ArkItemTier.Constants.DefaultConfig.fontSize
        end
        if ArkItemTier.DB then
            ArkItemTier.DB.fontSize = value
        end
        RefreshFontSizeLabel(value)
        local min, max = fontSizeSlider:GetMinMaxValues()
        if value >= min and value <= max then
            fontSizeSlider:SetValue(value)
        end
        self:SetText(string.format("%.1f", value))
        self:ClearFocus()
        RequestRefresh()
    end)
    fontSizeBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local function RefreshFontSizeSlider()
        local value = (ArkItemTier.DB and ArkItemTier.DB.fontSize)
            or ArkItemTier.Constants.DefaultConfig.fontSize
        local min, max = fontSizeSlider:GetMinMaxValues()
        if value >= min and value <= max then
            fontSizeSlider:SetValue(value)
        end
        RefreshFontSizeLabel(value)
        fontSizeBox:SetText(string.format("%.1f", value))
    end

    RefreshFontSizeSlider()
    panel:HookScript("OnShow", RefreshFontSizeSlider)

    -- ── offset sliders ──────────────────────────────────────────────────
    local offsetXSlider = CreateFrame("Slider", "ArkItemTierOffsetXSlider", panel, "OptionsSliderTemplate")
    offsetXSlider:SetPoint("TOPLEFT", fontSizeSlider, "BOTTOMLEFT", 0, -18)
    offsetXSlider:SetWidth(220)
    offsetXSlider:SetMinMaxValues(-20, 20)
    offsetXSlider:SetValueStep(1)
    offsetXSlider:SetObeyStepOnDrag(true)
    offsetXSlider.Low:SetText("-20")
    offsetXSlider.High:SetText("20")

    local function RefreshOffsetXLabel(value)
        offsetXSlider.Text:SetText(string.format("Horizontal Offset: %d", value))
    end

    local offsetXBox = CreateFrame("EditBox", "ArkItemTierOffsetXBox", panel, "InputBoxTemplate")
    offsetXBox:SetSize(50, 20)
    offsetXBox:SetAutoFocus(false)
    offsetXBox:SetNumeric(false)
    offsetXBox:SetPoint("LEFT", offsetXSlider, "RIGHT", 16, 0)

    offsetXSlider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(tonumber(value) or 0)
        if ArkItemTier.DB then
            ArkItemTier.DB.offsetX = value
        end
        RefreshOffsetXLabel(value)
        if not offsetXBox:HasFocus() then
            offsetXBox:SetText(tostring(value))
        end
        RequestRefresh()
    end)

    offsetXBox:SetScript("OnEnterPressed", function(self)
        local value = math.floor(tonumber(self:GetText()) or 0)
        if ArkItemTier.DB then
            ArkItemTier.DB.offsetX = value
        end
        RefreshOffsetXLabel(value)
        -- Only move the slider (and re-sync the box to a clamped value) if
        -- the typed number falls within the slider's range; otherwise leave
        -- the slider at its limit but keep the exact typed value applied.
        local min, max = offsetXSlider:GetMinMaxValues()
        if value >= min and value <= max then
            offsetXSlider:SetValue(value)
        end
        self:SetText(tostring(value))
        self:ClearFocus()
        RequestRefresh()
    end)
    offsetXBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local function RefreshOffsetXSlider()
        local value = (ArkItemTier.DB and ArkItemTier.DB.offsetX)
            or ArkItemTier.Constants.DefaultConfig.offsetX
        local min, max = offsetXSlider:GetMinMaxValues()
        if value >= min and value <= max then
            offsetXSlider:SetValue(value)
        end
        RefreshOffsetXLabel(value)
        offsetXBox:SetText(tostring(value))
    end

    RefreshOffsetXSlider()
    panel:HookScript("OnShow", RefreshOffsetXSlider)

    local offsetYSlider = CreateFrame("Slider", "ArkItemTierOffsetYSlider", panel, "OptionsSliderTemplate")
    offsetYSlider:SetPoint("TOPLEFT", offsetXSlider, "BOTTOMLEFT", 0, -28)
    offsetYSlider:SetWidth(220)
    offsetYSlider:SetMinMaxValues(-20, 20)
    offsetYSlider:SetValueStep(1)
    offsetYSlider:SetObeyStepOnDrag(true)
    offsetYSlider.Low:SetText("-20")
    offsetYSlider.High:SetText("20")

    local function RefreshOffsetYLabel(value)
        offsetYSlider.Text:SetText(string.format("Vertical Offset: %d", value))
    end

    local offsetYBox = CreateFrame("EditBox", "ArkItemTierOffsetYBox", panel, "InputBoxTemplate")
    offsetYBox:SetSize(50, 20)
    offsetYBox:SetAutoFocus(false)
    offsetYBox:SetNumeric(false)
    offsetYBox:SetPoint("LEFT", offsetYSlider, "RIGHT", 16, 0)

    offsetYSlider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(tonumber(value) or 0)
        if ArkItemTier.DB then
            ArkItemTier.DB.offsetY = value
        end
        RefreshOffsetYLabel(value)
        if not offsetYBox:HasFocus() then
            offsetYBox:SetText(tostring(value))
        end
        RequestRefresh()
    end)

    offsetYBox:SetScript("OnEnterPressed", function(self)
        local value = math.floor(tonumber(self:GetText()) or 0)
        if ArkItemTier.DB then
            ArkItemTier.DB.offsetY = value
        end
        RefreshOffsetYLabel(value)
        local min, max = offsetYSlider:GetMinMaxValues()
        if value >= min and value <= max then
            offsetYSlider:SetValue(value)
        end
        self:SetText(tostring(value))
        self:ClearFocus()
        RequestRefresh()
    end)
    offsetYBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local function RefreshOffsetYSlider()
        local value = (ArkItemTier.DB and ArkItemTier.DB.offsetY)
            or ArkItemTier.Constants.DefaultConfig.offsetY
        local min, max = offsetYSlider:GetMinMaxValues()
        if value >= min and value <= max then
            offsetYSlider:SetValue(value)
        end
        RefreshOffsetYLabel(value)
        offsetYBox:SetText(tostring(value))
    end

    RefreshOffsetYSlider()
    panel:HookScript("OnShow", RefreshOffsetYSlider)

    -- ── track legend ────────────────────────────────────────────────────
    local function ColorHex(color)
        if not color then return "ffffff" end
        return string.format("%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
    end

    local legendLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    legendLabel:SetText("Badge Legend")
    legendLabel:SetPoint("TOPLEFT", offsetYSlider, "BOTTOMLEFT", 0, -20)

    local primaryOrder = { "Explorer", "Adventurer", "Veteran", "Champion", "Hero", "Myth" }
    local legendParts = {}
    for _, trackName in ipairs(primaryOrder) do
        local info = ArkItemTier.Constants.TrackInfo[trackName]
        if info then
            legendParts[#legendParts + 1] = string.format(
                "|cff%s%s (%s)|r - %s", ColorHex(info.color), info.short, info.number, trackName)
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

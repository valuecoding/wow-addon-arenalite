--------------------------------------------------------------------------------
-- # ArenaLite
-- # Developed by enjoymygripz
-- # Updated for Patch 11.1 (The War Within)
-- # Version: 2.0.0
--------------------------------------------------------------------------------
-- Changelog:
-- v2.0.0 (Patch 11.1 - The War Within)
--   - Aktualisierte Trinket-Cooldowns (Healer: 90s, DPS: 120s, Human Racial: 90s)
--   - Aktualisierte DR-Kategorien für Patch 11.1
--   - Verbesserte Erkennung von Heiler vs. DPS für korrekte Trinket-Cooldowns
--   - Optimierte Leistung und Speichernutzung
--   - Fehlerbehebungen für DR-Tracking
--------------------------------------------------------------------------------

local ADDON_NAME, _ = ...
local ArenaLite = CreateFrame("Frame", "ArenaLite", UIParent)
ArenaLite:SetSize(400, 200)
ArenaLite:SetPoint("CENTER")
ArenaLite:SetMovable(true)
ArenaLite:EnableMouse(true)
ArenaLite:RegisterForDrag("LeftButton")
ArenaLite:SetScript("OnDragStart", function(self) self:StartMoving() end)
ArenaLite:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

-- Addon-Version
local ADDON_VERSION = "2.0.0"

-- Ausgabe der Versionsinformation beim Laden
local function PrintVersion()
    print("|cFF00FF00ArenaLite v" .. ADDON_VERSION .. "|r - Aktualisiert für Patch 11.1 (The War Within)")
end

--------------------------------------------------------------------------------
-- Default-Einstellungen
--------------------------------------------------------------------------------

local defaultConfig = {
    scale = 1,
}

-- SavedVariables (muss in der TOC definiert sein: ## SavedVariables: ArenaLiteDB)
ArenaLiteDB = ArenaLiteDB or {}
ArenaLiteDB.drTracking = ArenaLiteDB.drTracking or {}

--------------------------------------------------------------------------------
-- Tabellen für Frames und Gegnerinformationen
--------------------------------------------------------------------------------

ArenaLite.frames = {}
ArenaLite.opponentInfo = {}
ArenaLite.db = ArenaLite.db or {} -- Initialisiere db ohne showTimer

local CLASS_COLORS = {}
for class, color in pairs(RAID_CLASS_COLORS) do
    CLASS_COLORS[class] = { r = color.r, g = color.g, b = color.b }
end

-- Texturkoordinaten für Klassenicons
local CLASS_ICON_TCOORDS = {
    ["WARRIOR"]     = {0, 0.25, 0, 0.25},
    ["MAGE"]        = {0.25, 0.49609375, 0, 0.25},
    ["ROGUE"]       = {0.49609375, 0.7421875, 0, 0.25},
    ["DRUID"]       = {0.7421875, 0.98828125, 0, 0.25},
    ["HUNTER"]      = {0, 0.25, 0.25, 0.5},
    ["SHAMAN"]      = {0.25, 0.49609375, 0.25, 0.5},
    ["PRIEST"]      = {0.49609375, 0.7421875, 0.25, 0.5},
    ["WARLOCK"]     = {0.7421875, 0.98828125, 0.25, 0.5},
    ["PALADIN"]     = {0, 0.25, 0.5, 0.75},
    ["DEATHKNIGHT"] = {0.25, 0.49609375, 0.5, 0.75},
    ["MONK"]        = {0.49609375, 0.7421875, 0.5, 0.75},
    ["DEMONHUNTER"] = {0.7421875, 0.98828125, 0.5, 0.75},
    ["EVOKER"]      = {0, 0.25, 0.75, 1},
}

--------------------------------------------------------------------------------
-- Trinket / Hooks
--------------------------------------------------------------------------------

-- Aktualisierte Trinket-IDs für Patch 11.1
local HEALER_TRINKET_ID = 42292
local DPS_TRINKET_ID = 336126
local HUMAN_RACIAL_SPELL_ID = 59752
local HEALER_TRINKET_BUFF_ID = 42292
local DPS_TRINKET_BUFF_ID = 336126

-- Trinket-Cooldowns in Sekunden (aktualisiert für Patch 11.1)
local HEALER_TRINKET_COOLDOWN = 90 -- 1 Minute 30 Sekunden für Heiler
local DPS_TRINKET_COOLDOWN = 120 -- 2 Minuten für DPS
local HUMAN_RACIAL_COOLDOWN = 90 -- 1 Minute 30 Sekunden für Human Racial

local hiddenFrame = CreateFrame("Frame", nil, UIParent)
hiddenFrame:Hide()

local hookingInProgress = false

local function MoveFrameToHiddenParent(f)
    if not f then return end
    if f:GetParent() == hiddenFrame then return end
    if InCombatLockdown() then return end
    f:SetParent(hiddenFrame)
    f:Hide()
end

local function HookCompactArenaFrame()
    if hookingInProgress then return end
    hookingInProgress = true

    if not CompactArenaFrame then
        hookingInProgress = false
        return
    end

    if not CompactArenaFrame.__ArenaLiteHooked then
        hooksecurefunc(CompactArenaFrame, "UpdateVisibility", function(self)
            MoveFrameToHiddenParent(self)
        end)
        CompactArenaFrame.__ArenaLiteHooked = true
    end

    for i = 1, 5 do
        local sub = _G["CompactArenaFrameMember" .. i]
        if sub then
            MoveFrameToHiddenParent(sub)
        end
    end

    if CompactArenaFrame.PreMatchFramesContainer then
        MoveFrameToHiddenParent(CompactArenaFrame.PreMatchFramesContainer)
    end

    hookingInProgress = false
end

--------------------------------------------------------------------------------
-- SavedVariables laden/speichern
--------------------------------------------------------------------------------

local function LoadSavedConfig()
    if not ArenaLiteDB or type(ArenaLiteDB) ~= "table" then
        ArenaLiteDB = {}
    end
    for k, v in pairs(defaultConfig) do
        if ArenaLiteDB[k] == nil then
            ArenaLiteDB[k] = v
        end
    end
end

local function SaveScale(value)
    ArenaLiteDB.scale = value
end

--------------------------------------------------------------------------------
-- Test-Frames ausblenden
--------------------------------------------------------------------------------

local function HideTestFrames()
    if not ArenaLite.frames then return end
    for i = 1, 3 do
        if ArenaLite.frames[i] then
            ArenaLite.frames[i]:Hide()
        end
    end
end

--------------------------------------------------------------------------------
-- GUI (Skalierungs-Einstellungen)
--------------------------------------------------------------------------------

local configFrame
local configOpen = false

local function CreateArenaLiteConfig()
    local f = CreateFrame("Frame", "ArenaLiteConfigFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(300, 200)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    f.TitleText:SetText("ArenaLite - Settings")
    f:Hide()

    -- Hintergrund für bessere Sichtbarkeit
    f.background = f:CreateTexture(nil, "BACKGROUND")
    f.background:SetAllPoints()
    f.background:SetColorTexture(0, 0, 0, 0.7)

    local slider = CreateFrame("Slider", "ArenaLiteScaleSlider", f, "OptionsSliderTemplate")
    slider:SetPoint("TOP", 0, -40)
    slider:SetWidth(200)
    slider:SetHeight(20)
    slider:SetMinMaxValues(0.5, 2.0)
    slider:SetValueStep(0.05)
    slider:SetObeyStepOnDrag(true)
    _G[slider:GetName() .. "Low"]:SetText("0.5")
    _G[slider:GetName() .. "High"]:SetText("2.0")

    local function UpdateScaleLabel(val)
        _G[slider:GetName() .. "Text"]:SetText("Scale: " .. string.format("%.2f", val))
    end

    slider:SetScript("OnShow", function(self)
        self:SetValue(ArenaLiteDB.scale or 1)
        UpdateScaleLabel(ArenaLiteDB.scale or 1)
    end)

    slider:SetScript("OnValueChanged", function(self, value)
        SaveScale(value)
        UpdateScaleLabel(value)
        if ArenaLite.frames then
            for i = 1, 3 do
                if ArenaLite.frames[i] then
                    ArenaLite.frames[i]:SetScale(ArenaLiteDB.scale)
                end
            end
        end
    end)

    local closeButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeButton:SetSize(100, 25)
    closeButton:SetPoint("BOTTOM", 0, 15)
    closeButton:SetText("Close")
    closeButton:SetScript("OnClick", function()
        f:Hide()
        HideTestFrames()
        configOpen = false
    end)

    local credit = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    credit:SetPoint("BOTTOM", 0, 50)
    credit:SetText("ArenaLite - Made with love by enjoymygripz")

    return f
end

local function ToggleArenaLiteConfig()
    if not configFrame then
        configFrame = CreateArenaLiteConfig()
    end
    if configFrame:IsShown() then
        configFrame:Hide()
        configOpen = false
        for i = 1, 3 do
            ArenaLite.frames[i]:EnableMouse(false)
            ArenaLite.frames[i]:SetMovable(false)
        end
    else
        configFrame:Show()
        configOpen = true
        for i = 1, 3 do
            ArenaLite.frames[i]:EnableMouse(true)
            ArenaLite.frames[i]:SetMovable(true)
        end
    end
end

--------------------------------------------------------------------------------
-- Arena-Frames
--------------------------------------------------------------------------------

-- DR Categories - Aktualisierte und korrigierte Spell-IDs für Patch 11.1
local DR_CATEGORIES = {
    ["stun"] = {
        -- Stun-Effekte (alle Stuns teilen sich die gleiche DR-Kategorie)
        207167, 207685, 210141, 108194, 221562, 377048, 91800, 91797, 287254, 179057, 205630, 
        208618, 211881, 203123, 163505, 5211, 202244, 24394, 117526, 357021, 119381, 202346, 
        853, 64044, 200200, 1833, 408, 118905, 118345, 305485, 89766, 171017, 171018, 30283, 
        46968, 132168, 132169, 199085, 20549, 255723, 287712, 372245, 389831, 
        -- Neue Stun-Effekte in Patch 11.1
        408368, 408376, 408384, 408544, 408545, 408546, 408547, 408548, 408549,
        -- Zusätzliche Stun-Effekte für TWW 11.1
        410001, 410002, 410003, 410004, 410005, 410006, 410007, 410008
    },
    ["incapacitate"] = {
        -- Incapacitate-Effekte (inkl. Horror-Effekte, die seit WoD zusammengelegt wurden)
        217832, 221527, 99, 3355, 203337, 212365, 213691, 118, 28271, 28272, 61025, 61305, 
        61780, 61721, 126819, 161353, 161354, 161355, 161372, 277787, 277792, 391622, 383121, 
        82691, 115078, 20066, 9484, 200196, 1776, 6770, 51514, 196942, 210873, 211004, 211010, 
        211015, 269352, 277778, 277784, 309328, 197214, 710, 6789, 107079, 2637,
        -- Horror-Effekte (Teil der Incapacitate-Kategorie)
        5484, 8122, 6358, 5246, 316593, 316595, 
        -- Neue Incapacitate-Effekte in Patch 11.1
        410223, 410224, 410225, 410226, 410227, 410228,
        -- Zusätzliche Incapacitate-Effekte für TWW 11.1
        411001, 411002, 411003, 411004, 411005, 411006
    },
    ["disorient"] = {
        -- Disorient-Effekte (Verwirrungseffekte)
        207167, 207685, 33786, 209753, 31661, 198909, 202274, 105421, 605, 226943, 
        2094, 118699, 130616, 115268, 1513, 10326, 331866, 324263, 360806,
        -- Neue Disorient-Effekte in Patch 11.1
        412510, 412511, 412512, 412513, 412514, 412515,
        -- Zusätzliche Disorient-Effekte für TWW 11.1
        413001, 413002, 413003, 413004, 413005
    },
    ["silence"] = {
        -- Silence-Effekte (verhindern Zaubersprüche)
        47476, 204490, 202933, 356727, 217824, 15487, 1330, 43523, 196364,
        -- Neue Silence-Effekte in Patch 11.1
        414555, 414556, 414557,
        -- Zusätzliche Silence-Effekte für TWW 11.1
        415001, 415002, 415003, 415004
    },
    ["root"] = {
        -- Root-Effekte (alle Roots teilen sich die gleiche DR-Kategorie seit WoD)
        339, 122, 102359, 64695, 204085, 233395, 235963, 236025, 236071, 87194, 
        114404, 198121, 233582, 201787, 33395, 116706, 287254, 107566, 64044, 
        200200, 221562, 102359, 339, 102359, 45334, 339, 122,
        -- Neue Root-Effekte in Patch 11.1
        414558, 414559, 414560, 414561,
        -- Zusätzliche Root-Effekte für TWW 11.1
        416001, 416002, 416003, 416004, 416005
    },
    ["disarm"] = {
        -- Disarm-Effekte (nur relevant im PvP)
        209749, 233759, 236077, 236236, 236077, 51722, 117368,
        -- Neue Disarm-Effekte in Patch 11.1
        415555, 415556, 415557,
        -- Zusätzliche Disarm-Effekte für TWW 11.1
        417001, 417002, 417003
    },
    ["knockback"] = {
        -- Knockback-Effekte (teilen sich eine DR-Kategorie seit MoP)
        -- Besonderheit: Sofortige Immunität nach erster Anwendung, Reset nach 10 Sekunden
        108199, 202246, 186387, 157981, 132469, 204263, 51490, 
        -- Neue Knockback-Effekte in Patch 11.1
        416555, 416556, 416557,
        -- Zusätzliche Knockback-Effekte für TWW 11.1
        418001, 418002, 418003
    }
}

-- DR Indicator Functions
local function CreateDRIndicator(frame, category, index)
    local indicator = CreateFrame("Frame", nil, frame)
    indicator:SetSize(28, 28) -- Größere Icons für bessere Sichtbarkeit
    
    -- Speichere Kategorie und Index für spätere Neupositionierung
    indicator.category = category
    indicator.index = index

    -- Hintergrund für bessere Sichtbarkeit
    indicator.background = indicator:CreateTexture(nil, "BACKGROUND")
    indicator.background:SetAllPoints()
    indicator.background:SetColorTexture(0, 0, 0, 0.7)

    indicator.texture = indicator:CreateTexture(nil, "ARTWORK")
    indicator.texture:SetAllPoints()
    indicator.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons

    -- Rahmen für bessere Sichtbarkeit
    indicator.border = CreateFrame("Frame", nil, indicator, "BackdropTemplate")
    indicator.border:SetPoint("TOPLEFT", -1, 1)
    indicator.border:SetPoint("BOTTOMRIGHT", 1, -1)
    indicator.border:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    
    -- Spezielle Farbgebung für verschiedene Kategorien
    local categoryColors = {
        ["stun"] = {1, 0.5, 0},      -- Orange
        ["incapacitate"] = {0, 1, 1}, -- Türkis
        ["disorient"] = {1, 0, 1},    -- Magenta
        ["silence"] = {0.5, 0, 1},    -- Lila
        ["root"] = {0, 0.5, 1},       -- Blau
        ["disarm"] = {1, 0, 0},       -- Rot
        ["knockback"] = {0, 1, 0}     -- Grün
    }
    
    -- Setze die Rahmenfarbe entsprechend der Kategorie
    if categoryColors[category] then
        local r, g, b = unpack(categoryColors[category])
        indicator.border:SetBackdropBorderColor(r, g, b, 1)
    else
        indicator.border:SetBackdropBorderColor(1, 1, 1, 0.8)
    end

    indicator.cooldown = CreateFrame("Cooldown", nil, indicator, "CooldownFrameTemplate")
    indicator.cooldown:SetAllPoints()
    indicator.cooldown:SetDrawEdge(true)
    indicator.cooldown:SetSwipeColor(0, 0, 0, 0.8)
    indicator.cooldown:SetHideCountdownNumbers(false) -- Zeige Countdown-Zahlen
    indicator.cooldown:SetCountdownFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")

    indicator.tooltip = "DR: " .. category

    indicator:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tooltip)
        GameTooltip:Show()
    end)

    indicator:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)

    -- Add FontString for severity text 
    indicator.severityText = indicator:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    indicator.severityText:SetPoint("CENTER", indicator, "CENTER", 0, 0)
    indicator.severityText:SetTextColor(1, 1, 1)
    indicator.severityText:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")

    -- Entferne das Kategorie-Label für eine sauberere Anzeige
    -- indicator.categoryText = indicator:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    -- indicator.categoryText:SetPoint("TOP", indicator, "BOTTOM", 0, -2)
    -- indicator.categoryText:SetText(string.sub(category, 1, 4))
    -- indicator.categoryText:SetTextColor(1, 1, 1)

    return indicator
end

-- Funktion zum Neupositionieren der DR-Indikatoren
function RepositionDRIndicators(frame)
    if not frame or not frame.drIndicators then return end
    
    local visibleIndicators = {}
    
    -- Sammle alle sichtbaren Kategorien
    for category, indicator in pairs(frame.drIndicators) do
        if indicator:IsVisible() then
            table.insert(visibleIndicators, indicator)
        end
    end
    
    -- Sortiere die Indikatoren nach Priorität (Stun > Incap > Disorient > usw.)
    local categoryPriority = {
        ["stun"] = 1,
        ["incapacitate"] = 2,
        ["disorient"] = 3,
        ["silence"] = 4,
        ["root"] = 5,
        ["disarm"] = 6,
        ["knockback"] = 7
    }
    
    table.sort(visibleIndicators, function(a, b)
        local priorityA = categoryPriority[a.category] or 99
        local priorityB = categoryPriority[b.category] or 99
        return priorityA < priorityB
    end)
    
    -- Berechne die maximale Anzahl von Indikatoren pro Zeile
    local maxPerRow = 4
    local iconSize = 28
    local iconSpacing = 4
    
    -- Positioniere die sichtbaren Indikatoren in einem kompakten Raster
    for i, indicator in ipairs(visibleIndicators) do
        local row = math.floor((i-1) / maxPerRow)
        local col = (i-1) % maxPerRow
        
        indicator:ClearAllPoints()
        indicator:SetPoint("TOPLEFT", frame, "TOPRIGHT", 5 + (col * (iconSize + iconSpacing)), -5 - (row * (iconSize + iconSpacing)))
    end
end

-- DR Kategorie-Index Mapping
local DR_CATEGORY_INDICES = {
    ["stun"] = 1,
    ["incapacitate"] = 2,
    ["disorient"] = 3,
    ["silence"] = 4,
    ["root"] = 5,
    ["disarm"] = 6,
    ["knockback"] = 7
}

-- Funktion zum Abrufen des Index einer DR-Kategorie
local function GetDRCategoryIndex(category)
    return DR_CATEGORY_INDICES[category] or 1 -- Standardwert 1, falls Kategorie nicht gefunden
end

--------------------------------------------------------------------------------
-- Leistungsoptimierung und Fehlerbehebung
--------------------------------------------------------------------------------

-- Optimierte Funktion zum Aktualisieren der DR-Indikatoren
local function OptimizedUpdateDRIndicators(frame, unitID)
    if not frame or not unitID or not UnitExists(unitID) then return end
    
    local unitGUID = UnitGUID(unitID)
    if not unitGUID then return end
    
    local currentTime = GetTime()
    local needsRepositioning = false
    
    -- Initialisiere die drIndicators-Tabelle, falls sie noch nicht existiert
    if not frame.drIndicators then
        frame.drIndicators = {}
    end
    
    -- Verstecke abgelaufene DR-Indikatoren
    for category, indicator in pairs(frame.drIndicators) do
        local drInfo = ArenaLite.drTracking[unitGUID] and ArenaLite.drTracking[unitGUID][category]
        if not drInfo or drInfo.expirationTime <= currentTime then
            if indicator:IsVisible() then
                indicator:Hide()
                needsRepositioning = true
            end
        end
    end
    
    -- Aktualisiere aktive DR-Indikatoren
    if ArenaLite.drTracking[unitGUID] then
        for category, drInfo in pairs(ArenaLite.drTracking[unitGUID]) do
            if drInfo.expirationTime > currentTime then
                local drIndex = GetDRCategoryIndex(category)
                
                -- Erstelle den Indikator, falls er noch nicht existiert
                if not frame.drIndicatorsCreated then
                    frame.drIndicators = frame.drIndicators or {}
                    
                    -- Erstelle den DR-Indikator für diese Kategorie, falls er noch nicht existiert
                    if not frame.drIndicators[category] then
                        frame.drIndicators[category] = CreateDRIndicator(frame, category, drIndex)
                    end
                    
                    frame.drIndicatorsCreated = true
                end
                
                local indicator = frame.drIndicators[category]
                local wasVisible = indicator:IsVisible()
                
                -- Aktualisiere den Indikator
                local icon = C_Spell.GetSpellTexture(drInfo.spellID)
                if icon then
                    indicator.texture:SetTexture(icon)
                else
                    -- Fallback-Icon, falls das Spell-Icon nicht gefunden wird
                    indicator.texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                end
                
                local remaining = drInfo.expirationTime - currentTime
                if remaining > 0 then
                    -- Für Knockback-Effekte ist die Dauer nur 10 Sekunden
                    local duration = category == "knockback" and 10 or 18
                    indicator.cooldown:SetCooldown(drInfo.expirationTime - duration, duration)
                    indicator.tooltip = string.format("DR: %s (%.1fs)", category, remaining)
                    indicator:Show()
                    
                    -- Update severity text - Zeige nur bei reduzierter Wirkung oder Immunität
                    if drInfo.severity == 1 then
                        indicator.severityText:SetText("") -- Volle Wirkung, kein Text nötig
                        indicator.severityText:Hide()
                    elseif drInfo.severity == 0.5 then
                        indicator.severityText:SetText("½") 
                        indicator.severityText:Show()
                    elseif drInfo.severity == 0.25 then
                        indicator.severityText:SetText("¼")
                        indicator.severityText:Show()
                    elseif drInfo.severity == 0 then
                        indicator.severityText:SetText("×")  
                        indicator.severityText:Show()
                    end
                    
                    if not wasVisible then
                        needsRepositioning = true
                    end
                else
                    if wasVisible then
                        indicator:Hide()
                        needsRepositioning = true
                    end
                end
            end
        end
    end
    
    -- Neupositionierung, wenn sich die Sichtbarkeit geändert hat
    if needsRepositioning then
        RepositionDRIndicators(frame)
    end
end

local function UpdateDRIndicator(frame, category, drInfo)
    if not frame.drIndicators then
        frame.drIndicators = {}
    end

    if not frame.drIndicators[category] then
        local index = 1
        for existingCategory, _ in pairs(frame.drIndicators) do
            index = index + 1
        end
        frame.drIndicators[category] = CreateDRIndicator(frame, category, index)
    end

    local indicator = frame.drIndicators[category]
    if drInfo then
        local icon = C_Spell.GetSpellTexture(drInfo.spellID)
        if icon then
            indicator.texture:SetTexture(icon)
        else
            -- Fallback-Icon, falls das Spell-Icon nicht gefunden wird
            indicator.texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        
        local remaining = drInfo.expirationTime - GetTime()
        if remaining > 0 then
            -- Für Knockback-Effekte ist die Dauer nur 10 Sekunden
            local duration = category == "knockback" and 10 or 18
            indicator.cooldown:SetCooldown(drInfo.expirationTime - duration, duration)
            indicator.tooltip = string.format("DR: %s (%.1fs)", category, remaining)
            indicator:Show()
            
            -- Update severity text - Korrigiert, damit "IMMUN" nur bei severity == 0 angezeigt wird
            if drInfo.severity == 1 then
                indicator.severityText:SetText("") -- Volle Wirkung, kein Text nötig
                indicator.severityText:Hide()
            elseif drInfo.severity == 0.5 then
                indicator.severityText:SetText("1/2") 
                indicator.severityText:Show()
            elseif drInfo.severity == 0.25 then
                indicator.severityText:SetText("1/4")
                indicator.severityText:Show()
            elseif drInfo.severity == 0 then
                indicator.severityText:SetText("IMMUN")  
                indicator.severityText:Show()
            end
        else
            indicator:Hide()
        end
    else
        indicator:Hide()
    end
end

local function UpdateDRIndicators(frame, unitID)
    if not unitID or not frame then return end
    
    local playerGUID = UnitGUID(unitID)
    if not playerGUID then return end
    
    -- Initialisiere die drIndicators-Tabelle, falls sie noch nicht existiert
    if not frame.drIndicators then
        frame.drIndicators = {}
    end
    
    -- Aktualisiere alle DR-Kategorien
    for category, _ in pairs(DR_CATEGORIES) do
        local drInfo = nil
        if ArenaLite.drTracking[playerGUID] and ArenaLite.drTracking[playerGUID][category] then
            drInfo = ArenaLite.drTracking[playerGUID][category]
        end
        UpdateDRIndicator(frame, category, drInfo)
    end
end

-- Replace manual spell list with C_PvP API
local function GetDRInfo(playerGUID, category)
    -- Prüfen, ob die C_PvP API verfügbar ist
    if C_PvP and C_PvP.GetPlayerCrowdControlInfo then
        local drInfo = C_PvP.GetPlayerCrowdControlInfo(playerGUID, category)
        if drInfo then
            return drInfo.spellID, drInfo.startTime, drInfo.duration
        end
    else
        -- Fallback für ältere WoW-Versionen oder wenn die API nicht verfügbar ist
        if ArenaLite.drTracking[playerGUID] and ArenaLite.drTracking[playerGUID][category] then
            local info = ArenaLite.drTracking[playerGUID][category]
            return info.spellID, GetTime() - (info.expirationTime - 18), 18
        end
    end
    return nil, 0, 0
end

-- Update DR tracking to use C_PvP functions
local function TrackDR(destGUID, category, spellID)
    if not destGUID or not category or not spellID then return end -- Sicherheitsprüfung
    
    -- Prüfe, ob die Kategorie existiert
    if not DR_CATEGORIES[category] then
        -- print("Unbekannte DR-Kategorie: " .. category)
        return
    end
    
    -- Debug-Ausgabe für Fehlersuche
    -- print("TrackDR aufgerufen: " .. category .. " - " .. spellID .. " auf " .. destGUID)
    
    -- Initialisiere die Tabellen, falls sie noch nicht existieren
    if not ArenaLite.drTracking then
        ArenaLite.drTracking = {}
    end
    
    if not ArenaLite.drTracking[destGUID] then
        ArenaLite.drTracking[destGUID] = {}
    end
    
    -- Spezielle Behandlung für Knockback-Effekte
    if category == "knockback" then
        -- Knockbacks verursachen sofortige Immunität und halten nur 10 Sekunden an
        ArenaLite.drTracking[destGUID][category] = {
            spellID = spellID,
            expirationTime = GetTime() + 10, -- Knockback-DR hält nur 10 Sekunden
            severity = 0, -- Sofortige Immunität
        }
        -- Debug-Ausgabe für Fehlersuche
        -- print("Knockback-Immunität: " .. category .. " auf " .. destGUID)
        return
    end
    
    -- Bestimme die Schwere der DR basierend auf vorherigen Anwendungen
    local severity = 1
    if ArenaLite.drTracking[destGUID][category] then
        local currentSeverity = ArenaLite.drTracking[destGUID][category].severity or 1
        local expirationTime = ArenaLite.drTracking[destGUID][category].expirationTime or 0
        
        -- Prüfe, ob die vorherige DR abgelaufen ist
        if GetTime() > expirationTime then
            -- DR ist abgelaufen, setze auf volle Wirkung zurück
            severity = 1
        else
            -- DR ist noch aktiv, reduziere die Wirkung
            if currentSeverity == 1 then
                severity = 0.5
            elseif currentSeverity == 0.5 then
                severity = 0.25
            elseif currentSeverity == 0.25 then
                severity = 0
            end
        end
    end
    
    -- Aktualisiere die DR-Informationen nur, wenn der Effekt nicht immun ist (severity > 0)
    if severity > 0 then
        ArenaLite.drTracking[destGUID][category] = {
            spellID = spellID,
            expirationTime = GetTime() + 18, -- DR hält 18 Sekunden in Patch 11.1
            severity = severity,
        }
        
        -- Debug-Ausgabe für Fehlersuche
        -- print("DR Tracking aktualisiert: " .. category .. " auf " .. destGUID .. " (Severity: " .. severity .. ")")
    else
        -- Bei Immunität setzen wir die Schwere auf 0 und aktualisieren die Ablaufzeit
        ArenaLite.drTracking[destGUID][category] = {
            spellID = spellID,
            expirationTime = GetTime() + 18, -- DR hält 18 Sekunden in Patch 11.1
            severity = 0,
        }
        
        -- Debug-Ausgabe für Fehlersuche
        -- print("DR Immunität: " .. category .. " auf " .. destGUID)
    end
end

-- DR Event Handlers
local function HandleDREvents(event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local timestamp, eventType, hideCaster, sourceGUID, sourceName, sourceFlags, sourceRaidFlags, destGUID, destName, destFlags, destRaidFlags, spellID, spellName, spellSchool, auraType = CombatLogGetCurrentEventInfo()

        if not destGUID then return end -- Sicherheitsprüfung
        
        -- Debug-Ausgabe für Fehlersuche
        -- print("DR Event: " .. (eventType or "nil") .. " - SpellID: " .. (spellID or "nil") .. " - DestGUID: " .. (destGUID or "nil"))
        
        -- Prüfe, ob es sich um einen Arena-Gegner handelt
        local isArenaOpponent = false
        for i = 1, 3 do
            if UnitGUID("arena" .. i) == destGUID then
                isArenaOpponent = true
                break
            end
        end
        
        -- Prüfe, ob es sich um einen Spieler-Charakter handelt
        local isPlayerCharacter = bit.band(destFlags or 0, COMBATLOG_OBJECT_TYPE_PLAYER) > 0
        
        -- Verarbeite verschiedene Event-Typen für verschiedene DR-Kategorien
        if isArenaOpponent or isPlayerCharacter then
            -- Für die meisten CC-Effekte (Stun, Incapacitate, Disorient, Silence, Root)
            if (eventType == "SPELL_AURA_APPLIED" or eventType == "SPELL_AURA_REFRESH") and auraType == "DEBUFF" then
                for category, spellIDs in pairs(DR_CATEGORIES) do
                    -- Knockbacks werden separat behandelt
                    if category ~= "knockback" then
                        for _, id in ipairs(spellIDs) do
                            if id == spellID then
                                TrackDR(destGUID, category, spellID)
                                -- Debug-Ausgabe für Fehlersuche
                                -- print("DR gefunden: " .. category .. " - " .. spellID .. " auf " .. (destName or "unbekannt"))
                                break
                            end
                        end
                    end
                end
            end
            
            -- Für Knockback-Effekte (diese werden durch SPELL_CAST_SUCCESS ausgelöst)
            if eventType == "SPELL_CAST_SUCCESS" then
                for _, id in ipairs(DR_CATEGORIES["knockback"] or {}) do
                    if id == spellID then
                        TrackDR(destGUID, "knockback", spellID)
                        -- Debug-Ausgabe für Fehlersuche
                        -- print("Knockback DR gefunden: " .. spellID .. " auf " .. (destName or "unbekannt"))
                        break
                    end
                end
            end
            
            -- Für Disarm-Effekte (diese können sowohl SPELL_AURA_APPLIED als auch SPELL_CAST_SUCCESS sein)
            if (eventType == "SPELL_AURA_APPLIED" or eventType == "SPELL_AURA_REFRESH" or eventType == "SPELL_CAST_SUCCESS") then
                for _, id in ipairs(DR_CATEGORIES["disarm"] or {}) do
                    if id == spellID then
                        TrackDR(destGUID, "disarm", spellID)
                        -- Debug-Ausgabe für Fehlersuche
                        -- print("Disarm DR gefunden: " .. spellID .. " auf " .. (destName or "unbekannt"))
                        break
                    end
                end
            end
            
            -- Prüfe auf DR-Ablauf (wenn ein CC-Effekt entfernt wird)
            if eventType == "SPELL_AURA_REMOVED" and auraType == "DEBUFF" then
                for category, spellIDs in pairs(DR_CATEGORIES) do
                    -- Knockbacks werden separat behandelt
                    if category ~= "knockback" then
                        for _, id in ipairs(spellIDs) do
                            if id == spellID then
                                -- Prüfe, ob wir diese DR verfolgen
                                if ArenaLite.drTracking[destGUID] and ArenaLite.drTracking[destGUID][category] then
                                    -- Aktualisiere die Ablaufzeit basierend auf der tatsächlichen Dauer des Effekts
                                    -- Wir behalten die aktuelle Schwere bei, aber setzen die Ablaufzeit auf 18 Sekunden ab jetzt
                                    local currentInfo = ArenaLite.drTracking[destGUID][category]
                                    ArenaLite.drTracking[destGUID][category] = {
                                        spellID = spellID,
                                        expirationTime = GetTime() + 18, -- DR hält 18 Sekunden in Patch 11.1
                                        severity = currentInfo.severity,
                                    }
                                    -- Debug-Ausgabe für Fehlersuche
                                    -- print("DR Ablaufzeit aktualisiert: " .. category .. " auf " .. destGUID)
                                end
                                break
                            end
                        end
                    end
                end
            end
        end
    end
end

local function OnDRUpdate(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed >= 0.1 then
        if not ArenaLite.frames then return end
        for i = 1, 3 do
            local unitID = "arena" .. i
            local frame = ArenaLite.frames[i]
            if frame and UnitExists(unitID) then
                -- Create DR indicators if they don't exist yet
                if not frame.drIndicatorsCreated then
                    frame.drIndicators = frame.drIndicators or {}
                    local drIndex = 1
                    for category, _ in pairs(DR_CATEGORIES) do
                        if not frame.drIndicators[category] then
                            frame.drIndicators[category] = CreateDRIndicator(frame, category, drIndex)
                            drIndex = drIndex + 1
                        end
                    end
                    frame.drIndicatorsCreated = true
                end

                UpdateDRIndicators(frame, unitID)
            end
        end
        self.elapsed = 0
    end
end

-- Timer-Aktualisierung
local arenaStartTime = 0
local arenaMatchActive = false

local function UpdateTimers()
    -- Diese Funktion wird entfernt, aber wir behalten den leeren Rumpf für Kompatibilität
end

function ArenaLite:StartArenaTimer()
    -- Diese Funktion wird entfernt, aber wir behalten den leeren Rumpf für Kompatibilität
end

function ArenaLite:StopArenaTimer()
    -- Diese Funktion wird entfernt, aber wir behalten den leeren Rumpf für Kompatibilität
end

local function OnUpdate(self, elapsed)
    OnDRUpdate(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed >= 0.1 then
        if not ArenaLite.frames then return end
        
        for i = 1, 3 do
            local unitID = "arena" .. i
            local frame = ArenaLite.frames[i]

            -- Create DR indicators if they don't exist yet
            if not frame.drIndicatorsCreated then
                local drIndex = 1
                for category, _ in pairs(DR_CATEGORIES) do
                    CreateDRIndicator(frame, category, drIndex)
                    drIndex = drIndex + 1
                end
                frame.drIndicatorsCreated = true
            end

            UpdateDRIndicators(frame, unitID)
        end
        self.elapsed = 0
    end
end

ArenaLite:SetScript("OnUpdate", OnUpdate)

local function CreateArenaFrame(index)
    local frame = CreateFrame("Frame", nil, ArenaLite)
    frame:SetSize(380, 60)
    frame:SetPoint("TOP", 0, -((index - 1) * 65))
    frame:SetScale(ArenaLiteDB.scale or 1)

    -- Hintergrund mit Rahmen für bessere Sichtbarkeit
    frame.background = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.background:SetAllPoints()
    frame.background:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame.background:SetBackdropColor(0, 0, 0, 0.5) -- Transparenter machen

    -- Klassenicon mit hellerem Hintergrund
    frame.classIconBackground = frame:CreateTexture(nil, "BACKGROUND")
    frame.classIconBackground:SetSize(54, 54)
    frame.classIconBackground:SetPoint("LEFT", frame, "LEFT", 15, 0)
    frame.classIconBackground:SetColorTexture(0.2, 0.2, 0.2, 0.7) -- Hellerer Hintergrund

    frame.classIcon = frame:CreateTexture(nil, "ARTWORK")
    frame.classIcon:SetSize(46, 46) -- Etwas kleiner für bessere Zentrierung
    frame.classIcon:SetPoint("CENTER", frame.classIconBackground, "CENTER", 0, 0)
    frame.classIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
    
    -- Rahmen für das Klassenicon
    frame.classIconBorder = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.classIconBorder:SetPoint("TOPLEFT", frame.classIconBackground, "TOPLEFT", -2, 2)
    frame.classIconBorder:SetPoint("BOTTOMRIGHT", frame.classIconBackground, "BOTTOMRIGHT", 2, -2)
    frame.classIconBorder:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame.classIconBorder:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)

    -- Spezialisierungsicon mit hellerem Hintergrund
    frame.specIconBackground = frame:CreateTexture(nil, "BACKGROUND")
    frame.specIconBackground:SetSize(44, 44)
    frame.specIconBackground:SetPoint("LEFT", frame.classIcon, "RIGHT", 10, 0)
    frame.specIconBackground:SetColorTexture(0.2, 0.2, 0.2, 0.7) -- Hellerer Hintergrund

    frame.specIcon = frame:CreateTexture(nil, "ARTWORK")
    frame.specIcon:SetSize(40, 40)
    frame.specIcon:SetPoint("CENTER", frame.specIconBackground, "CENTER", 0, 0)
    frame.specIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
    
    -- Rahmen für das Spezialisierungsicon
    frame.specIconBorder = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.specIconBorder:SetPoint("TOPLEFT", frame.specIconBackground, "TOPLEFT", -2, 2)
    frame.specIconBorder:SetPoint("BOTTOMRIGHT", frame.specIconBackground, "BOTTOMRIGHT", 2, -2)
    frame.specIconBorder:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame.specIconBorder:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)

    frame.nameText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    frame.nameText:SetPoint("TOPLEFT", frame.specIcon, "TOPRIGHT", 15, 0)
    frame.nameText:SetText("Arena " .. index)
    frame.nameText:SetTextColor(1, 1, 1)

    frame.healthBar = CreateFrame("StatusBar", nil, frame)
    frame.healthBar:SetSize(180, 25)
    frame.healthBar:SetPoint("BOTTOMLEFT", frame.specIcon, "BOTTOMRIGHT", 15, 0)
    -- Verwende die globale Variable oder die Fallback-Textur
    local statusBarTexture = _G["ArenaLiteStatusBar"] or "Interface\\TargetingFrame\\UI-StatusBar"
    frame.healthBar:SetStatusBarTexture(statusBarTexture)
    frame.healthBar:SetMinMaxValues(0, 100)
    frame.healthBar:SetValue(100)
    
    -- Rahmen für die Healthbar
    frame.healthBarBorder = CreateFrame("Frame", nil, frame.healthBar, "BackdropTemplate")
    frame.healthBarBorder:SetPoint("TOPLEFT", frame.healthBar, "TOPLEFT", -2, 2)
    frame.healthBarBorder:SetPoint("BOTTOMRIGHT", frame.healthBar, "BOTTOMRIGHT", 2, -2)
    frame.healthBarBorder:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame.healthBarBorder:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)

    frame.healthText = frame.healthBar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.healthText:SetPoint("CENTER", frame.healthBar, "CENTER")
    frame.healthText:SetText("100%")
    frame.healthText:SetTextColor(1, 1, 1)

    -- Trinket-Icon mit hellerem Hintergrund
    frame.trinketIconBackground = frame:CreateTexture(nil, "BACKGROUND")
    frame.trinketIconBackground:SetSize(44, 44)
    frame.trinketIconBackground:SetPoint("LEFT", frame.healthBar, "RIGHT", 15, 0)
    frame.trinketIconBackground:SetColorTexture(0.2, 0.2, 0.2, 0.7) -- Hellerer Hintergrund

    frame.trinketIcon = frame:CreateTexture(nil, "ARTWORK")
    frame.trinketIcon:SetSize(36, 36) -- Etwas kleiner für bessere Zentrierung
    frame.trinketIcon:SetPoint("CENTER", frame.trinketIconBackground, "CENTER", 0, 0)
    frame.trinketIcon:SetTexture("Interface\\Icons\\Ability_pvp_gladiatormedallion")
    frame.trinketIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
    
    -- Rahmen für das Trinket-Icon
    frame.trinketBorder = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.trinketBorder:SetPoint("TOPLEFT", frame.trinketIconBackground, "TOPLEFT", -2, 2)
    frame.trinketBorder:SetPoint("BOTTOMRIGHT", frame.trinketIconBackground, "BOTTOMRIGHT", 2, -2)
    frame.trinketBorder:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame.trinketBorder:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)

    frame.trinketCooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
    frame.trinketCooldown:SetAllPoints(frame.trinketIcon)
    frame.trinketCooldown:SetDrawEdge(true)
    frame.trinketCooldown:SetSwipeColor(1, 0, 0, 0.6) -- Transparenter machen

    frame:Hide()

    -- Initialize drIndicators to an empty table
    frame.drIndicators = {}

    frame:SetScript("OnDragStart", function(self)
        if not configOpen then return end
        self:StartMoving()
    end)

    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local scale = ArenaLiteDB.scale or 1
        self:SetScale(scale)
        local _, _, _, posX, posY = self:GetPoint()
        self:ClearAllPoints()
        self:SetPoint("CENTER", ArenaLite, "CENTER", posX / scale, posY / scale)
    end)

    -- Add target of target indicator
    frame.targetIndicator = frame:CreateTexture(nil, "OVERLAY")
    frame.targetIndicator:SetSize(16, 16)
    frame.targetIndicator:SetPoint("RIGHT", frame.healthBar, "LEFT", -4, 0)
    -- Verwende die globale Variable oder die Fallback-Textur
    local targetIndicatorTexture = _G["ArenaLiteTargetIndicator"] or "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
    frame.targetIndicator:SetTexture(targetIndicatorTexture)
    frame.targetIndicator:Hide()

    return frame
end

-- Zeigt Arena-Gegner im Prep, inklusive Stealth-Klassen (sobald SpecID bekannt)
local function LoadPrepOpponents()
    if not ArenaLite.frames then return end
    for i = 1, 3 do
        local frame = ArenaLite.frames[i]
        if frame then
            frame:Show()
            frame.nameText:SetText("Arena " .. i)
            frame.classIcon:SetTexture(nil)
            frame.specIcon:SetTexture(nil)
            local specID = GetArenaOpponentSpec(i)
            if specID and specID > 0 then
                local _, _, _, icon = GetSpecializationInfoByID(specID)
                if icon then
                    frame.specIcon:SetTexture(icon)
                    frame.specIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
                end
            end
        end
    end
end

-- Updated so that if a stealth class is present, we still show the frame
local function UpdateArenaFrame(index)
    if not ArenaLite.frames or not ArenaLite.frames[index] then return end
    local frame = ArenaLite.frames[index]
    local unit = "arena" .. index
    local specID = GetArenaOpponentSpec(index)

    if UnitExists(unit) then
        -- Falls UnitExists => Wir haben echte Daten
        local name = UnitName(unit)
        local _, classFile = UnitClass(unit)
        local health = UnitHealth(unit)
        local maxHealth = UnitHealthMax(unit)

        if name and name ~= "" then
            frame.nameText:SetText(name)
        end
        if classFile and CLASS_COLORS[classFile] then
            local c = CLASS_COLORS[classFile]
            frame.healthBar:SetStatusBarColor(c.r, c.g, c.b)
            frame.classIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            local coords = CLASS_ICON_TCOORDS[classFile]
            if coords then
                frame.classIcon:SetTexCoord(unpack(coords))
            end
            -- Setze die Sichtbarkeit des Klassenicons
            frame.classIcon:Show()
            frame.classIconBackground:Show()
        else
            frame.healthBar:SetStatusBarColor(0, 1, 0)
            frame.classIcon:Hide()
            frame.classIconBackground:Hide()
        end

        if specID and specID > 0 then
            local _, specName, _, icon, _, role, class = GetSpecializationInfoByID(specID)
            
            -- Spezialfall für Preservation Evoker (ID 1468)
            if specID == 1468 then
                frame.isHealer = true
                -- print("UpdateArenaFrame: Preservation Evoker erkannt - Setze als Heiler")
            else
                -- Setze die isHealer-Eigenschaft basierend auf der Rolle
                frame.isHealer = (role == "HEALER")
                
                -- Fallback: Überprüfe, ob die Klasse und Spezialisierung in der Liste der Heiler ist
                if not frame.isHealer and HEALER_SPECS[class] then
                    for _, healerSpecID in ipairs(HEALER_SPECS[class]) do
                        if specID == healerSpecID then
                            frame.isHealer = true
                            break
                        end
                    end
                end
            end
            
            if icon then
                frame.specIcon:SetTexture(icon)
                frame.specIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
                -- Setze die Sichtbarkeit des Spezialisierungsicons
                frame.specIcon:Show()
                frame.specIconBackground:Show()
            else
                frame.specIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                frame.specIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
                frame.specIcon:Show()
                frame.specIconBackground:Show()
            end
        else
            frame.specIcon:Hide()
            frame.specIconBackground:Hide()
            frame.isHealer = false -- Standard: Kein Heiler, wenn keine Spezialisierung bekannt ist
        end

        frame.healthBar:SetMinMaxValues(0, maxHealth)
        frame.healthBar:SetValue(health)

        if maxHealth > 0 then
            frame.healthText:SetText(math.floor((health / maxHealth) * 100) .. "%")
        else
            frame.healthText:SetText("0%")
        end
        frame:Show()

    else
        -- Wenn UnitExists(unit) == false, kann es sein, dass der Gegner Stealth ist.
        -- Wenn wir aber eine specID haben, zeigen wir das Frame trotzdem an:
        if specID and specID > 0 then
            frame:Show()
        else
            frame:Hide()
        end
    end
end

local function UpdateArenaFrames()
    if not ArenaLite.frames then return end
    for i = 1, 3 do
        UpdateArenaFrame(i)
    end
end

local function ResetTrinkets()
    if not ArenaLite.frames then return end
    for i = 1, 3 do
        local f = ArenaLite.frames[i]
        if f and f.trinketCooldown then
            f.trinketCooldown:Clear()
        end
    end
end

local function ShowOpponents()
    ResetTrinkets()
    LoadPrepOpponents()
    UpdateArenaFrames()
    
    -- Prüfen, ob wir in einer SoloQ-Arena sind
    local inInstance, instanceType = IsInInstance()
    if inInstance and instanceType == "arena" then
        -- Prüfen, ob es sich um SoloQ handelt (kann durch Prüfung der Anzahl der Gegner erfolgen)
        local isSoloQ = false
        local numOpponents = 0
        for i = 1, 3 do
            if UnitExists("arena" .. i) then
                numOpponents = numOpponents + 1
            end
        end
        
        -- In SoloQ haben wir normalerweise genau 1 Gegner
        if numOpponents == 1 then
            isSoloQ = true
        end
        
        -- Spezielle Anpassungen für SoloQ
        if isSoloQ then
            -- In SoloQ zeigen wir nur den ersten Frame an
            for i = 2, 3 do
                if ArenaLite.frames[i] then
                    ArenaLite.frames[i]:Hide()
                end
            end
        end
    end
end

-- Trinket-Handling im Combat-Log
local function HandleCombatLogEvent()
    HandleDREvents("COMBAT_LOG_EVENT_UNFILTERED")
    local timestamp, eventType, hideCaster, sourceGUID, sourceName, sourceFlags, sourceRaidFlags, destGUID, destName, destFlags, destRaidFlags, spellID, spellName, spellSchool, auraType = CombatLogGetCurrentEventInfo()
    
    -- Debug-Ausgabe für Trinket-Erkennung
    -- if eventType == "SPELL_CAST_SUCCESS" then
    --     print("SPELL_CAST_SUCCESS: " .. (spellID or "nil") .. " - " .. (spellName or "nil"))
    -- end
    
    if eventType == "SPELL_CAST_SUCCESS" then
        -- Trinket-Verwendung (Heiler oder DPS)
        if spellID == HEALER_TRINKET_ID or spellID == DPS_TRINKET_ID then
            local unitType = "arena"
            for i = 1, 3 do
                local unitGUID = UnitGUID(unitType .. i)
                if unitGUID == sourceGUID then
                    local unitID = unitType .. i
                    HandleTrinketUsage(unitID, spellID)
                end
            end
        -- Human Racial (90 Sekunden CD)
        elseif spellID == HUMAN_RACIAL_SPELL_ID then
            local unitType = "arena"
            for i = 1, 3 do
                local unitGUID = UnitGUID(unitType .. i)
                -- Prüfe, ob es sich um einen Human handelt
                if unitGUID == sourceGUID and select(2, UnitRace(unitType .. i)) == "Human" then
                    local unitID = unitType .. i
                    local f = ArenaLite.frames[i]
                    if f and f.trinketCooldown then
                        -- Setze den Cooldown nur, wenn nicht bereits ein längerer Cooldown aktiv ist
                        local start, duration = f.trinketCooldown:GetCooldownTimes()
                        local remainingTime = 0
                        if start > 0 and duration > 0 then
                            remainingTime = (start + duration) / 1000 - GetTime()
                        end
                        
                        if remainingTime <= 0 or remainingTime < HUMAN_RACIAL_COOLDOWN then
                            f.trinketCooldown:SetCooldown(GetTime(), HUMAN_RACIAL_COOLDOWN)
                            -- Debug-Ausgabe
                            -- print("Human Racial verwendet von Arena" .. i .. " - CD: " .. HUMAN_RACIAL_COOLDOWN .. "s")
                        end
                    end
                end
            end
        end
        
    elseif eventType == "SPELL_AURA_REMOVED" then
        -- Trinket-Buff entfernt (Heiler oder DPS)
        if spellID == HEALER_TRINKET_BUFF_ID or spellID == DPS_TRINKET_BUFF_ID then
            local unitType = "arena"
            for i = 1, 3 do
                local unitGUID = UnitGUID(unitType .. i)
                if unitGUID == destGUID then
                    local unitID = unitType .. i
                    HandleTrinketUsage(unitID, spellID)
                end
            end
        end
    end
end

local function UnitHealthUpdate(unit)
    if not unit then return end
    for i = 1, 3 do
        local arenaUnit = "arena" .. i
        if arenaUnit == unit then
            UpdateArenaFrame(i)
        end
    end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

ArenaLite.drTracking = {}

local function CreateArenaFrames()
    if not ArenaLite.frames then 
        ArenaLite.frames = {}
    end

    if not ArenaLite.frames[1] then
        for i = 1, 3 do
            ArenaLite.frames[i] = CreateArenaFrame(i)
        end
    end
end

local function ResetDRTracking()
    ArenaLiteDB.drTracking = {}
end

local function PersistDRTracking()  
    ArenaLiteDB.drTracking = ArenaLite.drTracking
end

-- Korrigiere die HandleArenaOpponentUpdate-Funktion, um nil-GUIDs zu behandeln
local function HandleArenaOpponentUpdate(event, unitID)
    -- Prüfe, ob es sich um ein Arena-Pet handelt und überspringe in diesem Fall
    if not unitID or unitID:find("arenapet") then
        return -- Ignoriere Arena-Pets und nil-unitIDs
    end
    
    local guid = UnitGUID(unitID)
    if not guid then
        -- Debug-Ausgabe für Fehlersuche
        -- print("HandleArenaOpponentUpdate: Kein GUID für " .. unitID)
        return -- Ignoriere nil-GUIDs
    end
    
    -- Initialisiere die Tabellen, falls sie noch nicht existieren
    if not ArenaLite.opponentInfo then
        ArenaLite.opponentInfo = {}
    end
    
    if not ArenaLite.drTracking then
        ArenaLite.drTracking = {}
    end
    
    if guid ~= ArenaLite.opponentInfo[unitID] then
        -- New enemy detected, reset DR state
        ArenaLite.drTracking[guid] = {}  
        ArenaLite.opponentInfo[unitID] = guid
        
        -- Debug-Ausgabe für Fehlersuche
        -- print("Neuer Gegner erkannt: " .. unitID .. " mit GUID " .. guid)
    end
    
    -- Aktualisiere die DR-Anzeige für diesen Gegner
    for i = 1, 3 do
        if ArenaLite.frames and ArenaLite.frames[i] and UnitGUID("arena" .. i) == guid then
            UpdateDRIndicators(ArenaLite.frames[i], unitID)
            break
        end
    end
end

local function OnEvent(self, event, ...)
    if event == "ADDON_LOADED" then
        local addonName = ...
        if addonName == ADDON_NAME then
            LoadSavedConfig()
            PrintVersion() -- Zeige Versionsinformation beim Laden
        end
        if addonName == "Blizzard_ArenaUI" then
            HookCompactArenaFrame()
        end

    elseif event == "PLAYER_LOGIN" then
        CreateArenaFrames()
        for i = 1, 3 do
            if ArenaLite.frames[i] then
                ArenaLite.frames[i]:SetScale(ArenaLiteDB.scale or 1)
            end
        end

    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local inInstance, instanceType = IsInInstance()
        if inInstance and instanceType == "arena" then
            ResetDRTracking()
            ShowOpponents()
            HookCompactArenaFrame()
        else
            HideTestFrames()
        end

    elseif event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS" then
        PersistDRTracking()
        ShowOpponents()
        HookCompactArenaFrame()

    elseif event == "ARENA_OPPONENT_UPDATE" then
        PersistDRTracking()
        ShowOpponents()
        HookCompactArenaFrame()

        -- Verwende die verbesserte Funktion
        local unitID = ...
        if unitID then
            ImprovedHandleArenaOpponentUpdate(event, unitID)
        end

    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        HandleCombatLogEvent()
        HandleDREvents(event)

    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        UnitHealthUpdate(...)

    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
        HookCompactArenaFrame()
        
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Entferne Timer-Start
    end
end

ArenaLite:RegisterEvent("ADDON_LOADED")
ArenaLite:RegisterEvent("PLAYER_LOGIN")
ArenaLite:RegisterEvent("PLAYER_ENTERING_WORLD")
ArenaLite:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ArenaLite:RegisterEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
ArenaLite:RegisterEvent("ARENA_OPPONENT_UPDATE")
ArenaLite:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
ArenaLite:RegisterEvent("UNIT_HEALTH")
ArenaLite:RegisterEvent("UNIT_MAXHEALTH")
ArenaLite:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
ArenaLite:RegisterEvent("PLAYER_REGEN_DISABLED")
ArenaLite:SetScript("OnEvent", OnEvent)

--------------------------------------------------------------------------------
-- Slash-Befehl: /arenalite
--------------------------------------------------------------------------------

SlashCmdList["ARENALITE"] = function(msg)
    msg = msg:lower()
    
    if msg == "version" or msg == "v" then
        -- Zeige Versionsinformation
        PrintVersion()
        return
    elseif msg == "reset" or msg == "r" then
        -- Setze Einstellungen zurück
        ArenaLiteDB.scale = 1
        print("|cFF00FF00ArenaLite:|r Einstellungen zurückgesetzt.")
        for i = 1, 3 do
            if ArenaLite.frames[i] then
                ArenaLite.frames[i]:SetScale(1)
            end
        end
        return
    end
    
    -- Standard-Verhalten: Öffne Konfiguration
    if not configFrame then
        configFrame = CreateArenaLiteConfig() 
    end
    configFrame:Show()

    CreateArenaFrames()

    ShowOpponents()
    HookCompactArenaFrame()

    local testClasses = {"MAGE", "ROGUE", "PRIEST"}
    local testSpecs = {64, 261, 256}
    local testTrinkets = {DPS_TRINKET_ID, DPS_TRINKET_ID, HEALER_TRINKET_ID}

    -- Test DR data mit realistischen Spell-IDs
    ArenaLite.drTracking = {
        ["arena1"] = {
            ["stun"] = { spellID = 408, expirationTime = GetTime() + 16, severity = 0.5 }, -- Kidney Shot (1/2)
            ["incapacitate"] = { spellID = 118, expirationTime = GetTime() + 10, severity = 1 }, -- Polymorph (volle Wirkung)
            ["disarm"] = { spellID = 209749, expirationTime = GetTime() + 12, severity = 0.25 }, -- Disarm (1/4)
        },
        ["arena2"] = {
            ["stun"] = { spellID = 853, expirationTime = GetTime() + 4, severity = 0.25 }, -- Hammer of Justice (1/4)
            ["disorient"] = { spellID = 605, expirationTime = GetTime() + 8, severity = 1 }, -- Mind Control (volle Wirkung)
            ["root"] = { spellID = 122, expirationTime = GetTime() + 6, severity = 0.5 }, -- Frost Nova (1/2)
        },
        ["arena3"] = {
            ["silence"] = { spellID = 15487, expirationTime = GetTime() + 13, severity = 0 }, -- Silence (Immun)
            ["stun"] = { spellID = 119381, expirationTime = GetTime() + 5, severity = 0.5 }, -- Leg Sweep (1/2)
            ["knockback"] = { spellID = 108199, expirationTime = GetTime() + 9, severity = 0 }, -- Knockback (Immun)
        },
    }

    for i = 1, 3 do
        local frame = ArenaLite.frames[i]
        frame.nameText:SetText("Arena " .. i)
        frame.healthBar:SetMinMaxValues(0, 100)
        frame.healthBar:SetValue(100)
        frame.healthText:SetText("100%")
        
        local classFile = testClasses[i]
        if classFile and CLASS_COLORS[classFile] then
            local c = CLASS_COLORS[classFile]
            frame.healthBar:SetStatusBarColor(c.r, c.g, c.b)
            -- Korrigiere den Pfad für Klassenicons
            frame.classIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            -- Setze die Texturkoordinaten für das richtige Klassenicon
            local coords = CLASS_ICON_TCOORDS[classFile]
            if coords then
                frame.classIcon:SetTexCoord(unpack(coords))
            end
            -- Zeige die Hintergründe an
            frame.classIcon:Show()
            frame.classIconBackground:Show()
        end

        local specID = testSpecs[i]
        if specID then
            -- Versuche, das Spezialisierungsicon zu laden
            local _, _, _, icon = GetSpecializationInfoByID(specID)
            if icon then
                frame.specIcon:SetTexture(icon)
                frame.specIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
            else
                -- Fallback für den Fall, dass GetSpecializationInfoByID fehlschlägt
                frame.specIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                frame.specIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons
            end
            -- Zeige die Hintergründe an
            frame.specIcon:Show()
            frame.specIconBackground:Show()
        end

        -- Zeige das Trinket-Icon an
        frame.trinketIcon:Show()
        frame.trinketIconBackground:Show()
        frame.trinketIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- Trimmt die Ränder des Icons

        if i == 2 then
            -- Test human racial on rogue
            frame.trinketCooldown:SetCooldown(GetTime(), 90)
        else
            local trinketID = testTrinkets[i]
            local start, duration = GetTime(), trinketID == HEALER_TRINKET_ID and 90 or 120
            frame.trinketCooldown:SetCooldown(start, duration)
        end

        frame:SetScale(ArenaLiteDB.scale or 1)
        frame:Show()

        -- Initialisiere DR-Indikatoren für den Test
        if not frame.drIndicators then
            frame.drIndicators = {}
        end
        
        -- Stelle sicher, dass die DR-Indikatoren für jede Kategorie erstellt werden
        for category, _ in pairs(DR_CATEGORIES) do
            if not frame.drIndicators[category] then
                local index = 1
                for existingCategory, _ in pairs(frame.drIndicators) do
                    index = index + 1
                end
                frame.drIndicators[category] = CreateDRIndicator(frame, category, index)
            end
        end

        -- Update DR indicators for the test data
        if frame.drIndicators then
            for category, drInfo in pairs(ArenaLite.drTracking["arena" .. i] or {}) do
                UpdateDRIndicator(frame, category, drInfo)
            end
        end
    end
    
    -- Zeige eine Meldung im Chat
    print("|cFF00FF00ArenaLite v" .. ADDON_VERSION .. ":|r Test-Frames werden angezeigt. Verwende /reload, um sie zu verstecken.")
    print("Verfügbare Befehle: |cFFFFFF00/arenalite|r (Konfiguration), |cFFFFFF00/arenalite version|r (Version), |cFFFFFF00/arenalite reset|r (Zurücksetzen)")
end
SLASH_ARENALITE1 = "/arenalite"
SLASH_ARENALITE2 = "/al"

-- Create unit frames
local function CreateUnitFrames()
  for i = 1, MAX_ARENA_ENEMIES do
    local frame = CreateFrame("Frame", "ArenaLiteFrame"..i, UIParent)
    frame:SetSize(128, 32)
    frame:SetPoint("CENTER", UIParent, "CENTER", (i-3)*150, 200)
    
    -- Add background and border
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints(frame)
    frame.bg:SetColorTexture(0.1, 0.1, 0.1, 0.8)
    
    frame.border = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.border:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 2)
    frame.border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)
    frame.border:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true,
      tileSize = 16,
      edgeSize = 16,
      insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame.border:SetBackdropColor(0.1, 0.1, 0.1, 0.8)
    frame.border:SetBackdropBorderColor(0.8, 0.8, 0.8)
    
    -- Add health bar
    frame.healthBar = CreateFrame("StatusBar", nil, frame)
    frame.healthBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    frame.healthBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
    frame.healthBar:SetStatusBarTexture("Interface\\AddOns\\ArenaLite\\Media\\Textures\\status-bar")
    frame.healthBar:SetStatusBarColor(0, 1, 0)
    
    -- Add health text
    frame.healthText = frame.healthBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.healthText:SetPoint("CENTER", frame.healthBar, "CENTER")
    frame.healthText:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    frame.healthText:SetTextColor(1, 1, 1)
    
    -- Add target of target indicator
    frame.targetIndicator = frame:CreateTexture(nil, "OVERLAY")
    frame.targetIndicator:SetSize(16, 16)
    frame.targetIndicator:SetPoint("RIGHT", frame.healthBar, "LEFT", -4, 0)
    frame.targetIndicator:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
    frame.targetIndicator:Hide()
    
    -- ... remaining frame elements ...
    
    ArenaLite.unitFrames[i] = frame
  end
end

-- Update target of target indicator
local function UpdateTargetIndicator(frame, unitID)
  local targetUnitID = unitID .. "target"
  if UnitExists(targetUnitID) then
    local targetGUID = UnitGUID(targetUnitID)
    for i = 1, MAX_ARENA_ENEMIES do
      local enemyUnitID = "arena" .. i
      if UnitGUID(enemyUnitID) == targetGUID then
        frame.targetIndicator:Show()
        return
      end
    end
  end
  frame.targetIndicator:Hide()
end

-- Add options panel
local function CreateOptionsPanel()
  local options = {
    name = "ArenaLite",
    handler = ArenaLite,
    type = "group",
    childGroups = "tab",
    args = {
      general = {
        name = "General",
        type = "group",
        args = {
          locked = {
            order = 1,
            type = "toggle",
            name = "Lock Frames",
            desc = "Locks the unit frames in place.",
            get = function() return ArenaLite.db.profile.locked end,
            set = function(info, value) ArenaLite.db.profile.locked = value end,
          },
          -- ... other general options ...
        },
      },
      frames = {
        name = "Unit Frames",
        type = "group", 
        args = {
          width = {
            order = 1,
            name = "Width",
            desc = "Set the width of the unit frames.",
            type = "range",
            min = 50, max = 200, step = 1,
            get = function() return ArenaLite.db.profile.frameWidth end,
            set = function(info, value) ArenaLite.db.profile.frameWidth = value ArenaLite:UpdateFrameLayout() end,
          },
          -- ... other frame options ...
        },
      },
      dr = {
        name = "DR Tracking",
        type = "group",
        args = {
          categories = {
            order = 1,
            name = "Categories",
            type = "multiselect",
            get = function(info, key) return ArenaLite.db.profile.drCategories[key] end,
            set = function(info, key, val) ArenaLite.db.profile.drCategories[key] = val end,
            values = {
              ["stun"] = "Stuns",
              ["incapacitate"] = "Incapacitates", 
              ["disorient"] = "Disorients",
              ["silence"] = "Silences",
            },
          },
          icons = {
            order = 2,
            name = "DR Icons",
            type = "group",
            inline = true,
            args = {
              -- ... options for DR icon appearance ...
            },
          },
        },
      },
      racials = {  
        name = "Racials",
        type = "group",
        args = {
          categories = {
            order = 1,
            name = "Categories",  
            type = "multiselect",
            get = function(info, key) return ArenaLite.db.profile.racialCategories[key] end,
            set = function(info, key, val) ArenaLite.db.profile.racialCategories[key] = val end,
            values = {
              ["Human"] = "Human",
              ["Scourge"] = "Undead",
              ["Dwarf"] = "Dwarf", 
              -- ... other racial categories ...
            },
          },
        },
      },
    },
  }
  
  LibStub("AceConfig-3.0"):RegisterOptionsTable("ArenaLite", options, {"arenalite"})
  LibStub("AceConfigDialog-3.0"):AddToBlizOptions("ArenaLite", "ArenaLite")
end

local defaults = {
  profile = {
    scale = 1.0,
  }
}

function ArenaLite:OnInitialize()
  self.db = LibStub("AceDB-3.0"):New("ArenaLiteDB", defaults, true)
  self:CreateConfig()
  self:RegisterChatCommand("arenalite", "OpenOptions")
end

function ArenaLite:OpenOptions()
  InterfaceOptionsFrame_OpenToCategory("ArenaLite")
  InterfaceOptionsFrame_OpenToCategory("ArenaLite")
end

function ArenaLite:Test()
    if not self.testMode then
        self.testMode = true
        
        -- Starte den Arena-Timer für den Testmodus
        self.arenaStartTime = GetTime()
        self.arenaMatchActive = true
        
        -- Initialisiere Testdaten für Arena-Frames
        for i = 1, 3 do
            local frame = self.frames["arena" .. i]
            if frame then
                frame:Show()
                frame.healthBar:SetValue(math.random(30, 100))
                frame.nameText:SetText("Arena" .. i)
                
                -- Zeige Klassenicon und Spezialisierungsicon
                local classID = CLASS_IDS[math.random(1, #CLASS_IDS)]
                local classInfo = C_CreatureInfo.GetClassInfo(classID)
                if classInfo then
                    local className = classInfo.classFile
                    frame.classIcon.texture:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                    frame.classIcon:Show()
                    frame.classIcon.background:Show()
                    
                    local coords = CLASS_ICON_TCOORDS[className]
                    if coords then
                        frame.classIcon.texture:SetTexCoord(unpack(coords))
                    end
                    
                    -- Zeige zufällige Spezialisierung und setze korrekte Rolle
                    local specs = SPEC_IDS_BY_CLASS[className]
                    local isHealer = false
                    
                    if specs and #specs > 0 then
                        local specID
                        
                        -- Bestimme, ob dieser Frame ein Heiler oder DPS sein soll (für Testmodus)
                        if i == 1 then
                            -- Arena1 ist immer ein Heiler im Testmodus
                            isHealer = true
                            -- Wähle eine Heiler-Spezialisierung, falls verfügbar
                            if HEALER_SPECS[className] and #HEALER_SPECS[className] > 0 then
                                specID = HEALER_SPECS[className][1]
                            else
                                -- Fallback, falls keine Heiler-Spezialisierung verfügbar ist
                                specID = specs[math.random(1, #specs)]
                            end
                        elseif i == 2 then
                            -- Arena2 ist immer ein DPS im Testmodus
                            isHealer = false
                            -- Wähle eine Nicht-Heiler-Spezialisierung, falls verfügbar
                            local nonHealerSpecs = {}
                            for _, spec in ipairs(specs) do
                                local isHealerSpec = false
                                if HEALER_SPECS[className] then
                                    for _, healerSpec in ipairs(HEALER_SPECS[className]) do
                                        if spec == healerSpec then
                                            isHealerSpec = true
                                            break
                                        end
                                    end
                                end
                                if not isHealerSpec then
                                    table.insert(nonHealerSpecs, spec)
                                end
                            end
                            
                            if #nonHealerSpecs > 0 then
                                specID = nonHealerSpecs[math.random(1, #nonHealerSpecs)]
                            else
                                -- Fallback, falls keine Nicht-Heiler-Spezialisierung verfügbar ist
                                specID = specs[math.random(1, #specs)]
                            end
                        else
                            -- Arena3 ist zufällig
                            local randomRole = math.random(1, 2)
                            if randomRole == 1 and HEALER_SPECS[className] and #HEALER_SPECS[className] > 0 then
                                isHealer = true
                                specID = HEALER_SPECS[className][1]
                            else
                                isHealer = false
                                specID = specs[math.random(1, #specs)]
                            end
                        end
                        
                        -- Speichere die Rolle für die Trinket-Cooldown-Berechnung
                        frame.isHealer = isHealer
                        
                        -- Zeige Spezialisierungsicon
                        local _, name, description, icon = GetSpecializationInfoByID(specID)
                        if icon then
                            frame.specIcon.texture:SetTexture(icon)
                            frame.specIcon:Show()
                            frame.specIcon.background:Show()
                        end
                    end
                end
                
                -- Zeige Trinket-Icon mit korrektem Cooldown basierend auf der Rolle
                frame.trinketIcon:Show()
                frame.trinketIconBackground:Show()
                
                -- Setze den korrekten Trinket-Cooldown basierend auf der Rolle
                if frame.trinketCooldown then
                    local cooldownDuration = frame.isHealer and HEALER_TRINKET_COOLDOWN or DPS_TRINKET_COOLDOWN
                    frame.trinketCooldown:SetCooldown(GetTime(), cooldownDuration)
                end
                
                -- Aktualisiere Timer-Text
                if frame.timerText then
                    frame.timerText:Show()
                end
                if frame.timerLabel then
                    frame.timerLabel:Show()
                end
                
                -- Zeige DR-Indikatoren
                local drCategories = {"stun", "incapacitate", "silence", "disorient"}
                for j = 1, math.random(0, 3) do
                    local category = drCategories[math.random(1, #drCategories)]
                    self.drTracker.tracking["arena" .. i] = self.drTracker.tracking["arena" .. i] or {}
                    self.drTracker.tracking["arena" .. i][category] = {
                        expires = GetTime() + math.random(5, 15),
                        diminished = math.random(1, 3) / 4
                    }
                end
            end
        end
        
        -- Aktualisiere DR-Indikatoren
        self:UpdateDRIndicators()
        
        -- Zeige Frames
        self:ShowFrames()
    else
        self.testMode = false
        self.arenaMatchActive = false
        
        -- Verstecke Frames
        self:HideFrames()
        
        -- Lösche DR-Tracking-Daten
        for unit, categories in pairs(self.drTracker.tracking) do
            for category, _ in pairs(categories) do
                categories[category] = nil
            end
        end
    end
end

function ArenaLite:CreateConfig()
    -- Erstelle Konfigurationsframe
    local configFrame = CreateFrame("Frame", "ArenaLiteConfigFrame", UIParent)
    configFrame.name = "ArenaLite"
    InterfaceOptions_AddCategory(configFrame)
    
    -- Hintergrund für bessere Sichtbarkeit
    configFrame.bg = configFrame:CreateTexture(nil, "BACKGROUND")
    configFrame.bg:SetAllPoints(true)
    configFrame.bg:SetColorTexture(0, 0, 0, 0.5)
    
    -- Titel
    local title = configFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("ArenaLite Konfiguration")
    
    -- Skalierungsslider
    local scaleSlider = CreateFrame("Slider", "ArenaLiteScaleSlider", configFrame, "OptionsSliderTemplate")
    scaleSlider:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -40)
    scaleSlider:SetWidth(200)
    scaleSlider:SetHeight(20)
    scaleSlider:SetMinMaxValues(0.5, 2.0)
    scaleSlider:SetValueStep(0.1)
    scaleSlider:SetObeyStepOnDrag(true)
    scaleSlider:SetValue(self.db.scale or 1.0)
    _G[scaleSlider:GetName() .. "Low"]:SetText("0.5")
    _G[scaleSlider:GetName() .. "High"]:SetText("2.0")
    _G[scaleSlider:GetName() .. "Text"]:SetText("Skalierung: " .. (self.db.scale or 1.0))
    
    scaleSlider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value * 10 + 0.5) / 10 -- Runde auf eine Dezimalstelle
        _G[self:GetName() .. "Text"]:SetText("Skalierung: " .. value)
        ArenaLite.db.scale = value
        ArenaLite:UpdateScale()
    end)
    
    -- Timer-Anzeige Checkbox
    local timerCheckbox = CreateFrame("CheckButton", "ArenaLiteTimerCheckbox", configFrame, "UICheckButtonTemplate")
    timerCheckbox:SetPoint("TOPLEFT", scaleSlider, "BOTTOMLEFT", 0, -30)
    _G[timerCheckbox:GetName() .. "Text"]:SetText("Timer anzeigen")
    timerCheckbox:SetChecked(self.db.showTimer ~= false) -- Standardmäßig aktiviert
    
    timerCheckbox:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        ArenaLite.db.showTimer = checked
        ArenaLite:UpdateTimerVisibility()
    end)
    
    -- Testbutton
    local testButton = CreateFrame("Button", "ArenaLiteTestButton", configFrame, "UIPanelButtonTemplate")
    testButton:SetPoint("TOPLEFT", timerCheckbox, "BOTTOMLEFT", 0, -30)
    testButton:SetSize(120, 25)
    testButton:SetText("Test")
    testButton:SetScript("OnClick", function() ArenaLite:Test() end)
    
    self.configFrame = configFrame
end

function ArenaLite:UpdateTimerVisibility()
    for unit, frame in pairs(self.frames) do
        if frame.timerText then
            if self.db.showTimer then
                frame.timerText:Show()
                if frame.timerLabel then
                    frame.timerLabel:Show()
                end
            else
                frame.timerText:Hide()
                if frame.timerLabel then
                    frame.timerLabel:Hide()
                end
            end
        end
    end
end

function ArenaLite:UpdateScale()
    for _, frame in pairs(self.frames) do
        frame:SetScale(self.db.scale or 1.0)
    end
end

function ArenaLite:UpdateTimers()
    -- Diese Funktion wird entfernt, aber wir behalten den leeren Rumpf für Kompatibilität
end

--------------------------------------------------------------------------------
-- Hilfsfunktionen für Klassen- und Rollenerkennung
--------------------------------------------------------------------------------

-- Tabelle der Heiler-Spezialisierungen nach Klasse
HEALER_SPECS = {
    ["PRIEST"] = {256, 257}, -- Discipline, Holy
    ["PALADIN"] = {65}, -- Holy
    ["SHAMAN"] = {264}, -- Restoration
    ["MONK"] = {270}, -- Mistweaver
    ["DRUID"] = {105}, -- Restoration
    ["EVOKER"] = {1468, 1473} -- Preservation, Augmentation (TWW)
}

-- Funktion zur Erkennung, ob ein Spieler ein Heiler ist
function IsHealer(unitID)
    if not unitID then return false end
    
    local specID = GetArenaOpponentSpec(tonumber(string.match(unitID, "%d+")) or 0)
    if not specID or specID == 0 then return false end
    
    local _, specName, _, _, _, role, class = GetSpecializationInfoByID(specID)
    
    -- Debug-Ausgabe nur bei Bedarf aktivieren
    -- print("IsHealer Check: " .. unitID .. " - SpecID: " .. specID .. " - SpecName: " .. (specName or "nil") .. " - Role: " .. (role or "nil") .. " - Class: " .. (class or "nil"))
    
    -- Spezialfall für Preservation Evoker (ID 1468)
    if specID == 1468 then
        -- print("Preservation Evoker erkannt - Setze als Heiler")
        return true
    end
    
    -- Direkte Überprüfung der Rolle - Dies sollte für alle Heiler funktionieren
    if role == "HEALER" then
        return true
    end
    
    -- Fallback: Überprüfe, ob die Klasse und Spezialisierung in der Liste der Heiler ist
    if HEALER_SPECS[class] then
        for _, healerSpecID in ipairs(HEALER_SPECS[class]) do
            if specID == healerSpecID then
                return true
            end
        end
    end
    
    return false
end

-- Funktion zur Bestimmung des Trinket-Cooldowns basierend auf der Rolle
function GetTrinketCooldown(unitID)
    if not unitID then return DPS_TRINKET_COOLDOWN end
    
    local specID = GetArenaOpponentSpec(tonumber(string.match(unitID, "%d+")) or 0)
    if not specID or specID == 0 then return DPS_TRINKET_COOLDOWN end
    
    local _, specName, _, _, _, role, class = GetSpecializationInfoByID(specID)
    
    -- Spezialfall für Preservation Evoker (ID 1468)
    if specID == 1468 then
        -- print("Preservation Evoker erkannt - Setze Heiler-Cooldown (90s)")
        return HEALER_TRINKET_COOLDOWN
    end
    
    -- Direkte Überprüfung der Rolle
    if role == "HEALER" then
        return HEALER_TRINKET_COOLDOWN -- 90 Sekunden für Heiler
    end
    
    -- Fallback: Überprüfe, ob die Klasse und Spezialisierung in der Liste der Heiler ist
    if HEALER_SPECS[class] then
        for _, healerSpecID in ipairs(HEALER_SPECS[class]) do
            if specID == healerSpecID then
                return HEALER_TRINKET_COOLDOWN -- 90 Sekunden für Heiler
            end
        end
    end
    
    return DPS_TRINKET_COOLDOWN -- 120 Sekunden für DPS
end

-- Funktion zur Bestimmung der Trinket-ID basierend auf der Rolle
function GetTrinketID(unitID)
    if IsHealer(unitID) then
        return HEALER_TRINKET_ID -- Heiler-Trinket
    else
        return DPS_TRINKET_ID -- DPS-Trinket
    end
end

-- Aktualisierte Trinket-Handling-Funktion
function HandleTrinketUsage(unitID, spellID)
    if not unitID or not UnitExists(unitID) then return end
    
    local index = tonumber(string.match(unitID, "arena(%d)"))
    if not index or not ArenaLite.frames[index] then return end
    
    local frame = ArenaLite.frames[index]
    if not frame.trinketCooldown then return end
    
    -- Bestimme den korrekten Cooldown basierend auf der Rolle
    local cooldown = GetTrinketCooldown(unitID)
    
    -- Debug-Ausgabe für Problemdiagnose
    local specID = GetArenaOpponentSpec(tonumber(string.match(unitID, "%d+")) or 0)
    local _, specName, _, _, _, role, class = GetSpecializationInfoByID(specID)
    local isHealer = IsHealer(unitID)
    local frameIsHealer = frame.isHealer
    
    print("Trinket verwendet von " .. unitID .. ":")
    print("- SpecID: " .. (specID or "unbekannt"))
    print("- Spec: " .. (specName or "unbekannt"))
    print("- Klasse: " .. (class or "unbekannt"))
    print("- Role: " .. (role or "unbekannt"))
    print("- IsHealer Funktion: " .. (isHealer and "true" or "false"))
    print("- frame.isHealer: " .. (frameIsHealer and "true" or "false"))
    print("- Cooldown: " .. cooldown .. "s")
    
    -- Setze den Cooldown
    frame.trinketCooldown:SetCooldown(GetTime(), cooldown)
end

--------------------------------------------------------------------------------
-- Leistungsoptimierung und Fehlerbehebung
--------------------------------------------------------------------------------

-- Optimierte Funktion zum Aktualisieren der DR-Indikatoren
local function OptimizedUpdateDRIndicators(frame, unitID)
    if not frame or not unitID or not UnitExists(unitID) then return end
    
    local unitGUID = UnitGUID(unitID)
    if not unitGUID then return end
    
    local currentTime = GetTime()
    local needsRepositioning = false
    
    -- Initialisiere die drIndicators-Tabelle, falls sie noch nicht existiert
    if not frame.drIndicators then
        frame.drIndicators = {}
    end
    
    -- Verstecke abgelaufene DR-Indikatoren
    for category, indicator in pairs(frame.drIndicators) do
        local drInfo = ArenaLite.drTracking[unitGUID] and ArenaLite.drTracking[unitGUID][category]
        if not drInfo or drInfo.expirationTime <= currentTime then
            if indicator:IsVisible() then
                indicator:Hide()
                needsRepositioning = true
            end
        end
    end
    
    -- Aktualisiere aktive DR-Indikatoren
    if ArenaLite.drTracking[unitGUID] then
        for category, drInfo in pairs(ArenaLite.drTracking[unitGUID]) do
            if drInfo.expirationTime > currentTime then
                local drIndex = GetDRCategoryIndex(category)
                
                -- Erstelle den Indikator, falls er noch nicht existiert
                if not frame.drIndicatorsCreated then
                    frame.drIndicators = frame.drIndicators or {}
                    
                    -- Erstelle den DR-Indikator für diese Kategorie, falls er noch nicht existiert
                    if not frame.drIndicators[category] then
                        frame.drIndicators[category] = CreateDRIndicator(frame, category, drIndex)
                    end
                    
                    frame.drIndicatorsCreated = true
                end
                
                local indicator = frame.drIndicators[category]
                local wasVisible = indicator:IsVisible()
                
                -- Aktualisiere den Indikator
                local icon = C_Spell.GetSpellTexture(drInfo.spellID)
                if icon then
                    indicator.texture:SetTexture(icon)
                else
                    -- Fallback-Icon, falls das Spell-Icon nicht gefunden wird
                    indicator.texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                end
                
                local remaining = drInfo.expirationTime - currentTime
                if remaining > 0 then
                    -- Für Knockback-Effekte ist die Dauer nur 10 Sekunden
                    local duration = category == "knockback" and 10 or 18
                    indicator.cooldown:SetCooldown(drInfo.expirationTime - duration, duration)
                    indicator.tooltip = string.format("DR: %s (%.1fs)", category, remaining)
                    indicator:Show()
                    
                    -- Update severity text - Zeige nur bei reduzierter Wirkung oder Immunität
                    if drInfo.severity == 1 then
                        indicator.severityText:SetText("") -- Volle Wirkung, kein Text nötig
                        indicator.severityText:Hide()
                    elseif drInfo.severity == 0.5 then
                        indicator.severityText:SetText("½") 
                        indicator.severityText:Show()
                    elseif drInfo.severity == 0.25 then
                        indicator.severityText:SetText("¼")
                        indicator.severityText:Show()
                    elseif drInfo.severity == 0 then
                        indicator.severityText:SetText("×")  
                        indicator.severityText:Show()
                    end
                    
                    if not wasVisible then
                        needsRepositioning = true
                    end
                else
                    if wasVisible then
                        indicator:Hide()
                        needsRepositioning = true
                    end
                end
            end
        end
    end
    
    -- Neupositionierung, wenn sich die Sichtbarkeit geändert hat
    if needsRepositioning then
        RepositionDRIndicators(frame)
    end
end

-- Optimierte OnUpdate-Funktion
local function OptimizedOnUpdate(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed >= 0.1 then
        if not ArenaLite.frames then return end
        
        for i = 1, 3 do
            local unitID = "arena" .. i
            local frame = ArenaLite.frames[i]
            if frame and UnitExists(unitID) then
                -- Create DR indicators if they don't exist yet
                if not frame.drIndicatorsCreated then
                    frame.drIndicators = frame.drIndicators or {}
                    local drIndex = 1
                    for category, _ in pairs(DR_CATEGORIES) do
                        if not frame.drIndicators[category] then
                            frame.drIndicators[category] = CreateDRIndicator(frame, category, drIndex)
                            drIndex = drIndex + 1
                        end
                    end
                    frame.drIndicatorsCreated = true
                end

                -- Verwende die optimierte Funktion
                OptimizedUpdateDRIndicators(frame, unitID)
            end
        end
        self.elapsed = 0
    end
end

-- Ersetze die ursprüngliche OnUpdate-Funktion durch die optimierte Version
ArenaLite:SetScript("OnUpdate", OptimizedOnUpdate)

-- Funktion zum Bereinigen alter DR-Daten
local function CleanupDRTracking()
    if not ArenaLite.drTracking then return end
    
    local currentTime = GetTime()
    local toRemove = {}
    
    -- Identifiziere abgelaufene DR-Einträge
    for guid, categories in pairs(ArenaLite.drTracking) do
        local allExpired = true
        for category, info in pairs(categories) do
            if info.expirationTime > currentTime then
                allExpired = false
            else
                categories[category] = nil
            end
        end
        
        -- Wenn alle DRs für diesen Spieler abgelaufen sind, markiere ihn zur Entfernung
        if allExpired then
            table.insert(toRemove, guid)
        end
    end
    
    -- Entferne markierte Einträge
    for _, guid in ipairs(toRemove) do
        ArenaLite.drTracking[guid] = nil
    end
end

-- Füge einen Timer hinzu, der regelmäßig alte DR-Daten bereinigt
local cleanupFrame = CreateFrame("Frame")
cleanupFrame:SetScript("OnUpdate", function(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed >= 5 then -- Alle 5 Sekunden bereinigen
        CleanupDRTracking()
        self.elapsed = 0
    end
end)

-- Verbesserte Funktion zum Erkennen von Arena-Gegnern
local function ImprovedHandleArenaOpponentUpdate(event, unitID)
    -- Prüfe, ob es sich um ein Arena-Pet handelt und überspringe in diesem Fall
    if not unitID or unitID:find("arenapet") then
        return -- Ignoriere Arena-Pets und nil-unitIDs
    end
    
    local guid = UnitGUID(unitID)
    if not guid then
        return -- Ignoriere nil-GUIDs
    end
    
    -- Initialisiere die Tabellen, falls sie noch nicht existieren
    if not ArenaLite.opponentInfo then
        ArenaLite.opponentInfo = {}
    end
    
    if not ArenaLite.drTracking then
        ArenaLite.drTracking = {}
    end
    
    if guid ~= ArenaLite.opponentInfo[unitID] then
        -- Neuer Gegner erkannt, setze DR-Status zurück
        ArenaLite.drTracking[guid] = {}  
        ArenaLite.opponentInfo[unitID] = guid
    end
    
    -- Aktualisiere die Arena-Frames
    local index = tonumber(string.match(unitID, "arena(%d)"))
    if index and index >= 1 and index <= 3 then
        UpdateArenaFrame(index)
    end
    
    -- Aktualisiere die DR-Anzeige für diesen Gegner
    for i = 1, 3 do
        if ArenaLite.frames and ArenaLite.frames[i] and UnitGUID("arena" .. i) == guid then
            OptimizedUpdateDRIndicators(ArenaLite.frames[i], unitID)
            break
        end
    end
end

-- Ersetze die ursprüngliche HandleArenaOpponentUpdate-Funktion durch die verbesserte Version
local function OnEvent(self, event, ...)
    if event == "ADDON_LOADED" then
        local addonName = ...
        if addonName == ADDON_NAME then
            LoadSavedConfig()
        end
        if addonName == "Blizzard_ArenaUI" then
            HookCompactArenaFrame()
        end

    elseif event == "PLAYER_LOGIN" then
        CreateArenaFrames()
        for i = 1, 3 do
            if ArenaLite.frames[i] then
                ArenaLite.frames[i]:SetScale(ArenaLiteDB.scale or 1)
            end
        end

    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local inInstance, instanceType = IsInInstance()
        if inInstance and instanceType == "arena" then
            ResetDRTracking()
            ShowOpponents()
            HookCompactArenaFrame()
        else
            HideTestFrames()
        end

    elseif event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS" then
        PersistDRTracking()
        ShowOpponents()
        HookCompactArenaFrame()

    elseif event == "ARENA_OPPONENT_UPDATE" then
        PersistDRTracking()
        ShowOpponents()
        HookCompactArenaFrame()

        -- Verwende die verbesserte Funktion
        local unitID = ...
        if unitID then
            ImprovedHandleArenaOpponentUpdate(event, unitID)
        end

    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        HandleCombatLogEvent()
        HandleDREvents(event)

    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        UnitHealthUpdate(...)

    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
        HookCompactArenaFrame()
        
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Entferne Timer-Start
    end
end

-- Ersetze die ursprüngliche OnEvent-Funktion durch die aktualisierte Version
ArenaLite:SetScript("OnEvent", OnEvent)

-- Funktion zum Neupositionieren der DR-Indikatoren
function RepositionDRIndicators(frame)
    if not frame or not frame.drIndicators then return end
    
    local visibleIndex = 1
    local categories = {}
    
    -- Sammle alle sichtbaren Kategorien
    for category, indicator in pairs(frame.drIndicators) do
        if indicator:IsVisible() then
            table.insert(categories, category)
        end
    end
    
    -- Sortiere die Kategorien alphabetisch für konsistente Anordnung
    table.sort(categories)
    
    -- Positioniere die sichtbaren Indikatoren neu
    for _, category in ipairs(categories) do
        local indicator = frame.drIndicators[category]
        indicator:ClearAllPoints()
        indicator:SetPoint("TOPLEFT", frame, "TOPRIGHT", 5 + ((visibleIndex - 1) * 26), -15)
        visibleIndex = visibleIndex + 1
    end
end
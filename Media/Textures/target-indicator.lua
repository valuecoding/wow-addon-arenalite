-- Diese Datei definiert eine einfache Textur für den Target-Indikator
-- Da wir keine echte Textur haben, verwenden wir eine Fallback-Textur aus dem WoW-Client

local ADDON_NAME, _ = ...
local targetIndicatorTexture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" -- Standard Totenkopf-Symbol

-- Registriere die Textur, damit sie im AddOn verfügbar ist
_G["ArenaLiteTargetIndicator"] = targetIndicatorTexture 
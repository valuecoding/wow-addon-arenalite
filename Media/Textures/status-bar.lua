-- Diese Datei definiert eine einfache Textur für die Statusbar
-- Da wir keine echte Textur haben, verwenden wir eine Fallback-Textur aus dem WoW-Client

local ADDON_NAME, _ = ...
local statusBarTexture = "Interface\\TargetingFrame\\UI-StatusBar"

-- Registriere die Textur, damit sie im AddOn verfügbar ist
_G["ArenaLiteStatusBar"] = statusBarTexture 
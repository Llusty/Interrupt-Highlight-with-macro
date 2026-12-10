local ADDON_NAME, IH = ...
if IH.client ~= "Forever" then return end

IH = IH or {}
IH.name = ADDON_NAME
IH.interface = 16001
IH.scanPending = false
IH.scanCount = 0
IH.slotCount = 0
IH.interruptSlots = 0
IH.secretSkipped = 0
IH.lastScanResult = "not scanned"
IH.interruptActions = {}
IH.actionButtons = {}
IH.actionButtonCount = 0
IH.cooldownManagerInterruptIcons = 0
IH.combatRefreshPending = false
IH.runtimeMode = "Forever"
IH.db = nil

local defaults = {
    enabled = true,
    onlyInRange = false,
    detectionMode = "all",
    showMinimap = true,
    highlightCDM = true,
    enableCastStopHighlight = true,
    highlightPotentialCastStops = true,
    highlightCastStopInCooldownManager = true,
    castStopColor = {r=168/255, g=85/255, b=247/255},
    style = "CLASSIC",
    language = "enUS",
    glowScale = 1,
    glowThickness = 3,
    color = {r=1, g=0.45, b=0.05},
}

local function Chat(message)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00[Interrupt Highlight]|r " .. tostring(message))
    end
end
IH.Chat = Chat

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() or false
end

local function IsPublicValue(value)
    -- Do not branch on data returned as a Secret Value.
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then
            return false
        end
    end
    if type(canaccessvalue) == "function" then
        local ok, canAccess = pcall(canaccessvalue, value)
        if not ok or not canAccess then
            return false
        end
    end
    return true
end
IH.IsPublicValue = IsPublicValue
IH.InCombat = InCombat

function IH.BuildInfo()
    if type(GetBuildInfo) ~= "function" then
        return "unknown", "unknown", "unknown"
    end
    local ok, version, build, _, interface = pcall(GetBuildInfo)
    if not ok then
        return "unknown", "unknown", "unknown"
    end
    if not IsPublicValue(version) or not IsPublicValue(build) or not IsPublicValue(interface) then
        return "restricted", "restricted", "restricted"
    end
    return tostring(version or "?"), tostring(build or "?"), tostring(interface or "?")
end

function IH.RefreshPanel()
    if type(IH.UpdateOptions) == "function" then
        IH.UpdateOptions()
    end
end

function IH.ScanActionSlots(reason)
    if InCombat() then
        IH.scanPending = true
        IH.lastScanResult = "deferred until combat ends"
        IH.RefreshPanel()
        return false
    end

    IH.scanPending = false
    if IH.PrepareMacroResolution then IH.PrepareMacroResolution() end
    local inspected, interrupts, skipped = 0, 0, 0
    local actions, diagnostics = {}, {}
    IH.nativeCount, IH.catalogCount = 0, 0
    for slot = 1, 180 do
        inspected = inspected + 1
        local action, detail = IH.QualifySlot(slot)
        if detail.restricted then skipped = skipped + 1 end
        if detail.native then IH.nativeCount = IH.nativeCount + 1 end
        if detail.catalog then IH.catalogCount = IH.catalogCount + 1 end
        if detail.occupied or detail.restricted or action then
            diagnostics[#diagnostics+1] = detail
        end
        if action then
            if not action.castStop then interrupts = interrupts + 1 end
            actions[#actions+1] = action
        end
    end
    IH.slotDiagnostics = diagnostics
    IH.slotCount = inspected
    IH.interruptSlots = interrupts
    IH.interruptActions = actions
    IH.secretSkipped = skipped
    IH.scanCount = IH.scanCount + 1
    IH.lastScanResult = "completed (" .. tostring(reason or "manual") .. ")"
    if type(IH.RebuildRuntimeCache) == "function" then IH.RebuildRuntimeCache(reason) end
    IH.RefreshPanel()
    return true
end

function IH.Status()
    local version, build, interface = IH.BuildInfo()
    Chat("version=" .. IH.version .. ", trace=" .. tostring(IH.traceEnabled == true))
    Chat("client=" .. version .. ", build=" .. build .. ", interface=" .. interface)
    Chat("slots=" .. tostring(IH.slotCount) .. ", interrupt actions=" .. tostring(IH.interruptSlots)
        .. ", restricted/unknown=" .. tostring(IH.secretSkipped)
        .. ", scan=" .. IH.lastScanResult)
    Chat("action buttons=" .. tostring(IH.actionButtonCount or 0)
        .. ", CDM icons=" .. tostring(IH.cooldownManagerInterruptIcons or 0)
        .. ", cache pending=" .. tostring(IH.combatRefreshPending or false))
    Chat("native=" .. tostring(IH.nativeCount or 0) .. ", catalog=" .. tostring(IH.catalogCount or 0)
        .. ", catalog build=" .. tostring(IH.catalogBuild))
    if IH.GlowCapabilities then
        local fallback=IH.GlowCapabilities()
        Chat("style="..IH.db.style..", size="..math.floor(IH.db.glowScale*100+0.5).."%, thickness="..IH.db.glowThickness..", fallback overlays="..fallback)
    end
    if IH.MacroCompatibility then local _,why=IH.MacroCompatibility();Chat("macro capability: "..why) end
end

local function InitializeSavedVariables()
    if type(InterruptHighlightForeverTestDB) ~= "table" then
        InterruptHighlightForeverTestDB = {}
    end
    IH.db = InterruptHighlightForeverTestDB
    for key, value in pairs(defaults) do
        if IH.db[key] == nil then
            IH.db[key] = type(value)=="table" and {r=value.r,g=value.g,b=value.b} or value
        end
    end
    if IH.NormalizeGlowSettings then IH.NormalizeGlowSettings() end
    if IH.db.style=="LEGACY" then
        IH.db.legacyStyleBeforeRC1="LEGACY"
        IH.db.style="CLASSIC"
        Chat("RC1: legacy border migrated to Classic WoW Glow; color and size retained. TEST3.3 rollback unchanged.")
    end
end

local function HandleSlash(message)
    message = type(message) == "string" and message or ""
    local command = message:lower():match("^%s*(%S*)") or ""
    if command == "scan" then
        IH.ScanActionSlots("slash")
        IH.Status()
    elseif command == "diagnose" then
        IH.Diagnose()
    elseif command == "trace" then
        IH.traceEnabled = (message or ""):lower():match("trace%s+on%s*$") ~= nil
        Chat("runtime trace " .. (IH.traceEnabled and "ON; last active snapshot retained" or "OFF"))
    elseif command == "test" then
        IH.PreviewGlow()
    elseif command == "status" then
        IH.Status()
    elseif command == "on" then
        IH.db.enabled = true
        IH.RefreshPanel()
        if IH.UpdateRuntime then IH.UpdateRuntime() end
        Chat("saved preference: enabled")
    elseif command == "off" then
        IH.db.enabled = false
        IH.RefreshPanel()
        if IH.UpdateRuntime then IH.UpdateRuntime() end
        Chat("saved preference: disabled")
    elseif command == "reset" then
        if IH.InCombat() then Chat("reset refused: combat");return end
        if IH.CloseOptionsPicker then IH.CloseOptionsPicker(false) end
        IH.db.uiTheme = nil
        if IH.UITheme then IH.UITheme.Refresh() end
        for key, value in pairs(defaults) do
            IH.db[key] = type(value)=="table" and {r=value.r,g=value.g,b=value.b} or value
        end
        if IH.RebuildCooldownManagerCache then IH.RebuildCooldownManagerCache() end
        if IH.ApplyGlowSettings then IH.ApplyGlowSettings() end
        IH.RefreshPanel()
        if IH.UpdateRuntime then IH.UpdateRuntime() end
        Chat("Preferences reset")
    else
        if type(IH.ToggleOptions) == "function" then
            IH.ToggleOptions()
        else
            Chat("GUI not initialized; /ih status is available")
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        InitializeSavedVariables()
    elseif event == "PLAYER_LOGIN" then
        if not IH.db then
            InitializeSavedVariables()
        end
        if type(IH.RegisterCooldownManagerCallbacks) == "function" then
            IH.RegisterCooldownManagerCallbacks()
        end
        if type(IH.CreateOptions) == "function" then
            IH.CreateOptions()
        end
        if type(IH.CreateMinimapButton) == "function" then
            IH.CreateMinimapButton()
        end
        if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
            C_Timer.After(4.5, function() IH.ScanActionSlots("startup") end)
        else
            IH.ScanActionSlots("startup")
        end
        IH.RegisterSlash()
        Chat(IH.version .. " — /ih")
    elseif event == "PLAYER_REGEN_ENABLED" then
        if IH.scanPending or IH.combatRefreshPending then IH.QueueRefresh("combat-deferred") end
    end
end)

function IH.RegisterSlash()
SLASH_INTERRUPTHIGHLIGHTFOREVER1 = "/ih"
SLASH_INTERRUPTHIGHLIGHTFOREVER2 = "/interrupthighlight"
SlashCmdList["INTERRUPTHIGHLIGHTFOREVER"] = HandleSlash

SLASH_INTERRUPTHIGHLIGHTFOREVER3 = "/ihf"
SLASH_INTERRUPTHIGHLIGHTFOREVERSTATUS1 = "/ihstatus"
SlashCmdList["INTERRUPTHIGHLIGHTFOREVERSTATUS"] = function() IH.Status() end
end
IH.RegisterSlash()

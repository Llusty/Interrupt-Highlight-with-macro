local _, IH = ...
if IH.client ~= "Forever" then return end

local viewers = {
    "EssentialCooldownViewer", "UtilityCooldownViewer",
    "BuffIconCooldownViewer", "BuffBarCooldownViewer",
}
local cached = {}

local function BlizzardCDMEnabled()
    if not IH.db or not IH.db.highlightCDM then return false end
    if type(GetCVarBool) == "function" then
        local ok, enabled = pcall(GetCVarBool, "cooldownViewerEnabled")
        if ok and IH.IsPublicValue(enabled) and enabled ~= nil then return enabled == true end
    end
    if type(GetCVar) == "function" then
        local ok, value = pcall(GetCVar, "cooldownViewerEnabled")
        if ok and IH.IsPublicValue(value) then return value == "1" end
    end
    return false -- Unknown CVar state: avoid scanning protected viewer data.
end
IH.BlizzardCDMEnabled = BlizzardCDMEnabled

function IH.ClearCooldownManagerCache()
    local wasPopulated = #cached > 0
    for _, record in ipairs(cached) do IH.SetGlow(record.button, false) end
    cached = {}
    IH.cooldownManagerInterruptIcons = 0
    if wasPopulated then IH.RefreshPanel() end
end

function IH.GetCDMRecords()
    return cached
end

function IH.RebuildCooldownManagerCache()
    if not BlizzardCDMEnabled() then
        IH.ClearCooldownManagerCache()
        return false
    end
    if IH.InCombat() then
        IH.combatRefreshPending = true
        return false
    end
    local bySpell = {}
    for _, action in ipairs(IH.interruptActions or {}) do
        local entry = IH.CatalogEntry(action.spellID)
        local known = entry and IH.IsKnownCatalogSpell(action.spellID)
            or (not entry and IH.IsKnownSpell(action.spellID, false) == true)
        if known and IH.IsPublicValue(action.spellID) and type(action.spellID) == "number"
            and (not action.castStop or IH.db.highlightCastStopInCooldownManager) then
            local bucket = bySpell[action.spellID]
            if not bucket then bucket={} bySpell[action.spellID]=bucket end
            bucket[#bucket+1] = action
        end
    end
    local result = {}
    for _, frameName in ipairs(viewers) do
        local viewer = _G[frameName]
        if viewer and viewer.itemFramePool and type(viewer.itemFramePool.EnumerateActive) == "function" then
            local pool = viewer.itemFramePool
            local ok, iterator, state, start = pcall(pool.EnumerateActive, pool)
            if ok and type(iterator) == "function" then
                -- EnumerateActive is a pool-supplied iterator; it need not be
                -- compatible with ipairs/pairs or a table of active objects.
                for item in iterator, state, start do
                    if item and type(item.GetSpellID) == "function" then
                        local spellOK, spellID = pcall(item.GetSpellID, item)
                        if spellOK and IH.IsPublicValue(spellID) and type(spellID) == "number" then
                            local actions = bySpell[spellID]
                            -- Independently known actual icon spell; no action
                            -- bar dependency. Do not qualify by base ID alone.
                            if not actions and IH.IsKnownCatalogSpell(spellID) then
                                actions = {{spellID=spellID, source="catalog-cdm"}}
                            end
                            local cc = IH.macroOnlyCC[spellID]
                            if not actions and IH.db.highlightCastStopInCooldownManager
                                and cc and cc.stun and IH.IsKnownSpell(spellID, cc.pet) == true then
                                actions = {{spellID=spellID, source="cast-stop-cdm", castStop=true}}
                            end
                            if actions then
                                result[#result+1] = {button=item, actions=actions, spellID=spellID}
                            end
                        end
                    end
                end
            end
        end
    end
    IH.ClearCooldownManagerCache()
    cached = result
    for _, record in ipairs(cached) do IH.GetGlowOverlay(record.button) end
    IH.cooldownManagerInterruptIcons = #cached
    IH.RefreshPanel()
    return true
end

local callbacksRegistered = false
function IH.RegisterCooldownManagerCallbacks()
    if callbacksRegistered then return end
    if not EventRegistry or type(EventRegistry.RegisterCallback) ~= "function" then return end
    local ok = pcall(EventRegistry.RegisterCallback, EventRegistry,
        "CooldownViewerSettings.OnDataChanged", function()
            if not IH.db then return end
            if IH.previewRemaining then IH.EndPreview("CDM-layout-changed") end
            IH.QueueRefresh("CDM-layout")
            IH.UpdateRuntime()
        end, IH)
    if ok then callbacksRegistered = true end
end

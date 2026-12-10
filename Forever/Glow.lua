local _, IH = ...
if IH.client ~= "Forever" then return end

-- RC3 original procedural flipbooks; unchanged accepted gate composition below. It creates its own child textures and
-- never touches Blizzard spell icons, cooldown swipe or protected attributes.
local overlays = setmetatable({}, {__mode="k"})

IH.styles = {LEGACY="TEST3.3 orange border", CLASSIC="Classic WoW Glow", MODERN="Modern WoW Glow", ASSISTED="Blizzard Assisted Highlight"}
local function Number(value, fallback, low, high)
    if type(value)~="number" or value~=value then return fallback end
    return math.max(low,math.min(high,value))
end
function IH.NormalizeGlowSettings()
    local db=IH.db
    if not IH.styles[db.style] then db.style="LEGACY" end
    db.glowScale=Number(db.glowScale,1,0,1.5)
    db.glowThickness=Number(db.glowThickness,3,1,8)
    for field, fallback in pairs({
        color = {r=1, g=0.45, b=0.05},
        castStopColor = {r=168/255, g=85/255, b=247/255},
    }) do
        if type(db[field]) ~= "table" then db[field] = {} end
        for key, value in pairs(fallback) do db[field][key] = Number(db[field][key], value, 0, 1) end
    end
end
local function Border(overlay)
    local t=overlay.edges
    for _,edge in ipairs(t) do edge:ClearAllPoints();edge:Show() end
    local width=IH.db.glowThickness
    t[1]:SetPoint("TOPLEFT");t[1]:SetPoint("TOPRIGHT");t[1]:SetHeight(width)
    t[2]:SetPoint("BOTTOMLEFT");t[2]:SetPoint("BOTTOMRIGHT");t[2]:SetHeight(width)
    t[3]:SetPoint("TOPLEFT");t[3]:SetPoint("BOTTOMLEFT");t[3]:SetWidth(width)
    t[4]:SetPoint("TOPRIGHT");t[4]:SetPoint("BOTTOMRIGHT");t[4]:SetWidth(width)
end
local function Tint(overlay, castStop)
    local color = castStop and IH.db.castStopColor or IH.db.color
    overlay.texture:SetVertexColor(color.r,color.g,color.b,0.95)
    for _,edge in ipairs(overlay.edges) do edge:SetColorTexture(color.r,color.g,color.b,0.95) end
    overlay.castStop = castStop == true
end
local function Configure(overlay,button,overrideStyle)
    overlay:Hide()
    if overlay.animation then overlay.animation:Stop() end
    overlay.texture:Hide()
    for _,edge in ipairs(overlay.edges) do edge:Hide() end
    overlay:ClearAllPoints()
    local db=IH.db
    local style=overrideStyle or db.style
    overlay.fallback=false
    local texture=overlay.texture
    local supported=false
    if style=="CLASSIC" then
        local ok,result=pcall(texture.SetTexture,texture,"Interface\\AddOns\\InterruptHighlight\\Media\\GlowClassic")
        supported=ok and IH.IsPublicValue(result) and result==true
    elseif style~="LEGACY" then
        local atlas=style=="MODERN" and "UI-HUD-ActionBar-Proc-Loop-Flipbook" or "rotationhelper_ants_flipbook"
        local api=C_Texture and C_Texture.GetAtlasInfo
        local ok,info=false,nil
        if type(api)=="function" then ok,info=pcall(api,atlas) end
        if ok and IH.IsPublicValue(info) and type(info)=="table" then supported=pcall(texture.SetAtlas,texture,atlas,false) end
    end
    if supported then
        local ok=pcall(function()
            if not overlay.animation then
                overlay.animation=texture:CreateAnimationGroup()
                overlay.flip=overlay.animation:CreateAnimation("FlipBook")
            end
            overlay.animation:SetLooping("REPEAT")
            local f=overlay.flip
            f:SetDuration(style=="CLASSIC" and .8 or 1);f:SetOrder(1)
            f:SetFlipBookRows(style=="CLASSIC" and 4 or 6);f:SetFlipBookColumns(style=="CLASSIC" and 4 or 5)
            f:SetFlipBookFrames(style=="CLASSIC" and 16 or 30)
            f:SetFlipBookFrameWidth(style=="CLASSIC" and 64 or 0)
            f:SetFlipBookFrameHeight(style=="CLASSIC" and 64 or 0)
        end)
        supported=ok
    end
    if style=="LEGACY" or not supported then
        if style~="LEGACY" then overlay.fallback="texture/atlas/FlipBook unavailable: border geometry" end
        local inset=1
        local insetY=1
        if style~="LEGACY" then
            local ok,w=pcall(button.GetWidth,button)
            local hok,h=pcall(button.GetHeight,button)
            if not ok or not IH.IsPublicValue(w) or type(w)~="number" then w=36 end
            if not hok or not IH.IsPublicValue(h) or type(h)~="number" then h=36 end
            local base=style=="CLASSIC" and 1.40 or 1.65
            inset=-math.max(0.5,4+math.max(w,36)*base*(db.glowScale-1)*0.5)
            insetY=-math.max(0.5,4+math.max(h,36)*base*(db.glowScale-1)*0.5)
        else inset=1+(1-db.glowScale)*16;insetY=inset end
        overlay:SetPoint("TOPLEFT",button,"TOPLEFT",inset,-insetY)
        overlay:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",-inset,insetY)
        Border(overlay)
    else
        overlay:SetAllPoints(button)
        local ok,w=pcall(button.GetWidth,button)
        local hok,h=pcall(button.GetHeight,button)
        if not ok or not IH.IsPublicValue(w) or type(w)~="number" then w=36 end
        if not hok or not IH.IsPublicValue(h) or type(h)~="number" then h=36 end
        texture:SetSize(math.max(w,36)*(style=="CLASSIC" and 1.40 or 1.65)*db.glowScale,math.max(h,36)*(style=="CLASSIC" and 1.40 or 1.65)*db.glowScale)
        texture:SetPoint("CENTER");texture:Show()
        pcall(texture.SetDesaturated,texture,true)
    end
    Tint(overlay, overlay.castStop)
    if db.glowScale==0 then for _,edge in ipairs(overlay.edges) do edge:Hide() end;texture:Hide() end
    overlay.style=style
end
function IH.GetGlowOverlay(button)
    if not button then return nil end
    if overlays[button] then return overlays[button] end
    if IH.InCombat() then return nil end
    local ok,overlay=pcall(CreateFrame,"Frame",nil,button)
    if not ok or not overlay then return nil end
    local levelOK,level=pcall(button.GetFrameLevel,button)
    if levelOK and IH.IsPublicValue(level) and type(level)=="number" then overlay:SetFrameLevel(level+3) end
    local strataOK,strata=pcall(function()return button:GetFrameStrata()end)
    if strataOK and IH.IsPublicValue(strata) and type(strata)=="string" then overlay:SetFrameStrata(strata) end
    overlay.animation=false;overlay.flip=false
    overlay:EnableMouse(false)
    overlay.edges={}
    for i=1,4 do overlay.edges[i]=overlay:CreateTexture(nil,"OVERLAY") end
    overlay.texture=overlay:CreateTexture(nil,"OVERLAY")
    Configure(overlay,button)
    overlay:SetScript("OnShow",function(self)
        if self.animation and not self.fallback and self.style~="LEGACY" then self.animation:Play() end
    end)
    overlay:SetScript("OnHide",function(self)if self.animation then self.animation:Stop() end end)
    overlay:SetAlpha(0);overlay:Show()
    overlays[button]=overlay
    return overlay
end
-- UI samples use the exact Configure path, outside the runtime overlay cache.
function IH.RefreshStyleSamples(samples)
    if IH.InCombat() then return end
    for _,button in ipairs(samples) do
        local overlay=rawget(button,"sampleOverlay")
        if not overlay then
            overlay=CreateFrame("Frame",nil,button);overlay.animation=false;overlay.flip=false;overlay:EnableMouse(false)
            overlay.edges={};for i=1,4 do overlay.edges[i]=overlay:CreateTexture(nil,"OVERLAY") end
            overlay.texture=overlay:CreateTexture(nil,"OVERLAY")
            button.sampleOverlay=overlay
        end
        Configure(overlay,button,button.sampleStyle);overlay:SetAlpha(1);overlay:Show()
        if overlay.animation and not overlay.fallback then overlay.animation:Play() end
    end
end
function IH.HideStyleSamples(samples)
    for _,button in ipairs(samples) do
        local overlay=rawget(button,"sampleOverlay")
        if overlay then if overlay.animation then overlay.animation:Stop() end;overlay:Hide() end
    end
end
function IH.ApplyGlowSettings()
    if IH.InCombat() then IH.Chat("glow changes refused: combat");return false end
    IH.NormalizeGlowSettings()
    for button,overlay in pairs(overlays) do Configure(overlay,button) end
    if IH.UpdateRuntime then IH.UpdateRuntime() end
    return true
end
function IH.SetGlowSetting(key,value)
    if IH.InCombat() then IH.Chat("glow changes refused: combat");return false end
    if key~="style" and key~="glowScale" and key~="glowThickness" and key~="color" and key~="castStopColor" then return false end
    IH.db[key]=value
    IH.ApplyGlowSettings();IH.RefreshPanel()
    return true
end
function IH.GlowCapabilities()
    local fallback=0
    for _,overlay in pairs(overlays) do if overlay.fallback then fallback=fallback+1 end end
    return fallback,IH.db.style=="LEGACY" or fallback>0
end

function IH.SetGlow(button, shown, castStop)
    local overlay = overlays[button]
    if not overlay then
        if not shown then return end
        overlay = IH.GetGlowOverlay(button)
    end
    if not overlay then return end
    if shown and overlay.castStop ~= (castStop == true) then Tint(overlay, castStop) end
    overlay:SetAlpha(shown and 1 or 0)
    if shown then overlay:Show() else overlay:Hide() end
end

function IH.HideAllGlows()
    for _, overlay in pairs(overlays) do
        overlay:SetAlpha(0);overlay:Hide()
    end
end

function IH.HasCachedGlow(button) return overlays[button] ~= nil end

-- Native selector composition on ONE unchanged overlay. No alpha readback,
-- arithmetic, comparison, indexing or Lua truth test of restricted operands.
-- For each path: success=1; each failed gate selects the previous OR result.
local function Select(gate, yes, ys, no, ns)
    if gate.class=="public-true" then return true,yes,ys end
    if gate.class=="public-false" then return true,no,ns end
    if gate.class~="secret" then return false,0,0 end
    local api=C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if type(api)~="function" then return false,0,0,"unsupported" end
    local ok,value=pcall(api,gate.value,yes,no)
    if not ok then return false,0,0,"error" end
    -- Return from documented native API is forwarded, never interpreted.
    return true,value,2
end
function IH.RenderRuntimeGates(button,actions,units,flags,castStop)
    local overlay=overlays[button]
    if not overlay then return "hide" end
    if overlay.castStop ~= (castStop == true) then Tint(overlay, castStop) end
    local accumulated,astate=0,0
    if #units>128 or #actions>180 then overlay:SetAlpha(0);return "hide" end
    for _,action in ipairs(actions) do
        local readiness,detail,why=IH.ReadinessGates(action)
        local report={realStage=detail.realStage,includingGCDStage=detail.includingGCDStage,real=detail.real,includingGCD=detail.includingGCD,usable=detail.usable,range=IH.db.onlyInRange and "not-evaluated" or "off",gate=why or "public",forwarded=false}
        IH.runtimeDetails[action]=report
        if not why then
            for _,unit in ipairs(units) do
                local range,rc=IH.RangeGate(action,unit)
                report.range=IH.db.onlyInRange and rc or "off"
                local flag=false
                if not castStop then flag=flags[unit] end
                local gates={{value=flag,class=IH.ResultClass(flag),pass=false},{value=range,class=rc,pass=true}}
                for _,g in ipairs(readiness) do gates[#gates+1]=g end
                local candidate,cstate=1,1
                local valid=true
                for _,g in ipairs(gates) do
                    local ok,value,state,failure
                    if g.pass then ok,value,state,failure=Select(g,candidate,cstate,accumulated,astate)
                    else ok,value,state,failure=Select(g,accumulated,astate,candidate,cstate) end
                    if not ok then
                        valid=false;report.gate=g.class=="secret" and "secret-forwarding-"..(failure or "unknown") or g.class
                        break
                    end
                    candidate,cstate=value,state
                    if g.class=="secret" then report.forwarded=true end
                end
                if valid then accumulated,astate=candidate,cstate end
            end
        end
        if report.forwarded and not why and report.gate=="public" then report.gate="secret-forwarded" end
    end
    overlay:Show()
    local ok=pcall(overlay.SetAlpha,overlay,accumulated)
    if not ok then overlay:SetAlpha(0);return "hide" end
    if astate==2 then return "conditional-alpha" end
    return astate==1 and "show" or "hide"
end

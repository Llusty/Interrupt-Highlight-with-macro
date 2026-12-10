local _, IH = ...
local _, _, _, interface = GetBuildInfo()
if interface == 16001 then
    IH.client = "Forever"
elseif type(interface) == "number" and interface >= 120100 then
    IH.client = "Retail"
end
IH.version = "1.1.0"

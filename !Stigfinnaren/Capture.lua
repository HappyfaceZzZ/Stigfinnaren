-- Capture: wrap Guidelime.registerGuide so we receive every guide text that
-- TUG registers. Guidelime keeps working exactly as before.
-- This only works because this addon loads before TUG (folder name starts with "!").
local _, SF = ...

local function isLoaded(name)
  if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
  return IsAddOnLoaded and IsAddOnLoaded(name)
end

SF.tugLoadedTooEarly = isLoaded("GuideLime_TUGs_Forever") and true or false

if Guidelime and type(Guidelime.registerGuide) == "function" then
  local original = Guidelime.registerGuide
  Guidelime.registerGuide = function(text, group, ...)
    if type(text) == "string" then
      table.insert(SF.raw, { text = text, group = group, order = #SF.raw + 1 })
    end
    return original(text, group, ...)
  end
  SF.captureReady = true
end

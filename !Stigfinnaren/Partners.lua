-- Partners: Stigfinnaren as the harness for your other leveling addons.
-- Every job (accepting quests, selling junk, ...) should be done by ONE addon. This file
-- knows which installed addons can do which job, reads their own settings to see whether
-- they do it right now, and:
--  * Stigfinnaren steps aside where another addon does the job;
--  * jobs done by two other addons at once are shown as a conflict;
--  * "Use Stigfinnaren" turns the job off in the other addons, where their setting can
--    be changed from outside (Ellesmere, OneForAll: read live). Leatrix Plus writes its
--    settings back at logout from its own private table, and AllClassPlan's trainer
--    reminder has no switch, so for those we only say where to turn it off.
-- Settings read (checked against the installed addons' code):
--   Leatrix Plus       LeaPlusDB.AutomateQuests / AutoSellJunk / AutoRepairGear == "On"
--   EllesmereUIQoL     EllesmereUIDB.autoSellJunk / autoRepair (nil counts as on)
--   Ellesmere tracker  <profile>.questTracker.autoAccept / autoTurnIn / autoTrackZone
--   OneForAll          OneForAllDB.qol.autoAccept / autoTurnIn / sellJunk / autoRepair; its info bar
--                      (qol.infoBar == true) with the "trainer" element shows new trainer spells
--   AllClassPlan       its class part (AllClassPlan_Warrior, ...) has a trainer reminder and
--                      reminds you of unspent talent points; no switch: not needed with OneForAll's bar
--   Guidelime          GuidelimeData.autoAcceptQuests / autoTurnInQuests ("Current" by default:
--                      its own current guide = TUG, even with its window hidden), autoSelectFlight
--   RestedXP           RXPSettings (AceDB) enableQuestAutomation / enableFPAutomation (on unless false),
--                      autoSellJunk. Only while it runs a guide with its window up: it touches nothing
--                      but its own guide's quests, so without a guide the jobs stay ours
--   Questie            Questie.db.profile.autoAccept.enabled / autocomplete (off by default);
--                      its tracker (trackerEnabled + autoTrackQuests, on by default) tracks every quest;
--                      turned off like its own /questie tracker toggle: the flag, then QuestieTracker:Update()
local _, SF = ...
SF = SF or {}
local P = {}
SF.Partners = P

P.JOBS = { "accept", "turnin", "fly", "sell", "repair", "tracker", "trainer", "talents" }
P.JOB_LABEL = {
  accept = "Accept quests", turnin = "Turn in quests", fly = "Pick the flight", sell = "Sell junk", repair = "Repair",
  tracker = "Quest tracker", trainer = "Trainer reminder", talents = "Talent points",
}
local WORDS = { accept = "accepting quests", turnin = "turning in quests", fly = "picking the flight",
                sell = "selling junk", repair = "repairing", tracker = "the quest tracker",
                trainer = "the trainer reminder", talents = "the talent reminder" }

-- our options and the jobs they cover
P.OPTION_JOBS = { auto = { "accept", "turnin" }, vendor = { "sell", "repair" }, trainer = { "trainer" },
                  tracker = { "tracker" }, fly = { "fly" }, talents = { "talents" } }
P.JOB_OPTION = { accept = "auto", turnin = "auto", sell = "vendor", repair = "vendor", trainer = "trainer",
                 tracker = "tracker", fly = "fly", talents = "talents" }

local function lea(env, key) return env.lea and env.lea[key] == "On" end
local function eui(env, key) return env.eui ~= nil and env.eui[key] ~= false end
local function eqt(env, key) return env.eqt and env.eqt[key] == true end
local function ofa(env, key) return env.ofa and env.ofa[key] == true end
local function gl(env, key) local v = env.gl and env.gl[key]; return v ~= nil and v ~= false end
local function qp(env) return env.qp end
-- RestedXP does a job: its switch isn't off and it is running a guide
local function rxp(env, key)
  local p = env.rxp
  return p ~= nil and env.rxpGuide == true and p[key] ~= false and p.hideGuideWindow ~= true and p.showEnabled ~= false
end
local function classPart(e) return e.loaded("AllClassPlan_" .. (e.classPart or "")) end
-- OneForAll's info bar is on and shows this element
local function ofaBar(e, key)
  if not (e.ofa and e.ofa.infoBar == true and type(e.ofa.infoBarItems) == "table") then return false end
  for _, k in ipairs(e.ofa.infoBarItems) do if k == key then return true end end
  return false
end
local function set(tbl, key, value) return function(env) if env[tbl] then env[tbl][key] = value end end end

-- { job, addon folder, name shown, on(env), fix(env) or nil, where to turn it off }
P.RULES = {
  { job = "accept", addon = "Leatrix_Plus", name = "Leatrix Plus", on = function(e) return lea(e, "AutomateQuests") end,
    where = "Leatrix Plus (/ltp) > Automation > Automate quests" },
  { job = "turnin", addon = "Leatrix_Plus", name = "Leatrix Plus", on = function(e) return lea(e, "AutomateQuests") end,
    where = "Leatrix Plus (/ltp) > Automation > Automate quests" },
  { job = "sell", addon = "Leatrix_Plus", name = "Leatrix Plus", on = function(e) return lea(e, "AutoSellJunk") end,
    where = "Leatrix Plus (/ltp) > Automation > Sell junk automatically" },
  { job = "repair", addon = "Leatrix_Plus", name = "Leatrix Plus", on = function(e) return lea(e, "AutoRepairGear") end,
    where = "Leatrix Plus (/ltp) > Automation > Repair automatically" },

  { job = "sell", addon = "EllesmereUIQoL", name = "EllesmereUI", on = function(e) return eui(e, "autoSellJunk") end,
    fix = set("eui", "autoSellJunk", false), where = "EllesmereUI options > Quality of Life" },
  { job = "repair", addon = "EllesmereUIQoL", name = "EllesmereUI", on = function(e) return eui(e, "autoRepair") end,
    fix = set("eui", "autoRepair", false), where = "EllesmereUI options > Quality of Life" },
  { job = "accept", addon = "EllesmereUIQuestTracker", name = "Ellesmere Quest Tracker",
    on = function(e) return eqt(e, "autoAccept") end, fix = set("eqt", "autoAccept", false),
    where = "EllesmereUI options > Quest Tracker" },
  { job = "turnin", addon = "EllesmereUIQuestTracker", name = "Ellesmere Quest Tracker",
    on = function(e) return eqt(e, "autoTurnIn") end, fix = set("eqt", "autoTurnIn", false),
    where = "EllesmereUI options > Quest Tracker" },
  { job = "tracker", addon = "EllesmereUIQuestTracker", name = "Ellesmere Quest Tracker",
    on = function(e) return eqt(e, "autoTrackZone") end, fix = set("eqt", "autoTrackZone", false),
    where = "EllesmereUI options > Quest Tracker" },

  { job = "accept", addon = "OneForAll", name = "OneForAll", on = function(e) return ofa(e, "autoAccept") end,
    fix = set("ofa", "autoAccept", false), where = "OneForAll (/ofa) > QoL" },
  { job = "turnin", addon = "OneForAll", name = "OneForAll", on = function(e) return ofa(e, "autoTurnIn") end,
    fix = set("ofa", "autoTurnIn", false), where = "OneForAll (/ofa) > QoL" },
  { job = "sell", addon = "OneForAll", name = "OneForAll", on = function(e) return ofa(e, "sellJunk") end,
    fix = set("ofa", "sellJunk", false), where = "OneForAll (/ofa) > QoL" },
  { job = "repair", addon = "OneForAll", name = "OneForAll", on = function(e) return ofa(e, "autoRepair") end,
    fix = set("ofa", "autoRepair", false), where = "OneForAll (/ofa) > QoL" },

  { job = "trainer", addon = "OneForAll", name = "OneForAll", on = function(e) return ofaBar(e, "trainer") end,
    where = "OneForAll's info bar (right-click it) > New trainer spells" },

  { job = "trainer", addon = "AllClassPlan", name = "AllClassPlan", on = classPart,
    where = "AllClassPlan has no switch: turn it off under AddOns at the character screen" },
  { job = "talents", addon = "AllClassPlan", name = "AllClassPlan", on = classPart,
    where = "AllClassPlan has no switch: turn it off under AddOns at the character screen" },

  -- Guidelime keeps running its own copy of the TUG guide even with its window hidden
  { job = "accept", addon = "Guidelime", name = "Guidelime", on = function(e) return gl(e, "autoAcceptQuests") end,
    fix = set("gl", "autoAcceptQuests", false), where = "Guidelime options > Automation" },
  { job = "turnin", addon = "Guidelime", name = "Guidelime", on = function(e) return gl(e, "autoTurnInQuests") end,
    fix = set("gl", "autoTurnInQuests", false), where = "Guidelime options > Automation" },
  { job = "fly", addon = "Guidelime", name = "Guidelime", on = function(e) return e.gl and e.gl.autoSelectFlight == true end,
    fix = set("gl", "autoSelectFlight", false), where = "Guidelime options > Automation" },

  { job = "accept", addon = "RXPGuides", name = "RestedXP", on = function(e) return rxp(e, "enableQuestAutomation") end,
    fix = set("rxp", "enableQuestAutomation", false), where = "RestedXP options (/rxp) > Quest automation" },
  { job = "turnin", addon = "RXPGuides", name = "RestedXP", on = function(e) return rxp(e, "enableQuestAutomation") end,
    fix = set("rxp", "enableQuestAutomation", false), where = "RestedXP options (/rxp) > Quest automation" },
  { job = "fly", addon = "RXPGuides", name = "RestedXP", on = function(e) return rxp(e, "enableFPAutomation") end,
    fix = set("rxp", "enableFPAutomation", false), where = "RestedXP options (/rxp) > Flight path automation" },
  { job = "sell", addon = "RXPGuides", name = "RestedXP",
    on = function(e) local p = e.rxp; return p and p.autoSellJunk == true and p.enableInventoryManager ~= false end,
    fix = set("rxp", "autoSellJunk", false), where = "RestedXP options (/rxp) > Sell junk" },

  { job = "accept", addon = "Questie", name = "Questie",
    on = function(e) local p = qp(e); return p and type(p.autoAccept) == "table" and p.autoAccept.enabled == true end,
    fix = function(e) e.qp.autoAccept.enabled = false end, where = "Questie options (/questie) > Auto" },
  { job = "turnin", addon = "Questie", name = "Questie",
    on = function(e) local p = qp(e); return p and p.autocomplete == true end,
    fix = function(e) e.qp.autocomplete = false end, where = "Questie options (/questie) > Auto" },
  { job = "tracker", addon = "Questie", name = "Questie",
    on = function(e) local p = qp(e); return p and p.trackerEnabled ~= false and p.autoTrackQuests ~= false end,
    fix = function(e) e.qp.trackerEnabled = false; if e.questieTracker then e.questieTracker() end end,
    where = "Questie options (/questie) > Tracker > Enable tracker" },
}

-- What we recommend for each job, and why. OneForAll's info bar already shows new trainer
-- spells when you have put that element on it; AllClassPlan isn't needed.
P.RECOMMEND = {
  accept = "only the quests the route wants",
  turnin = "rewards: picks the upgrade or the best sell value",
  sell = "also sells old quest items and buys supplies in the same visit",
  repair = "one vendor visit does everything",
  tracker = "shows the quests of the next steps",
  trainer = "a reminder at even levels",
  fly = "flies to the route's next step",
  talents = "a card for unspent points",
}
function P.Recommended(env, job)
  if job == "trainer" and env.loaded("OneForAll") and ofaBar(env, "trainer") then
    return "OneForAll", "its info bar shows new trainer spells"
  end
  return "Stigfinnaren", P.RECOMMEND[job]
end

-- job -> list of rules that are on right now (in the order above)
function P.Doers(env)
  local out = {}
  for _, job in ipairs(P.JOBS) do out[job] = {} end
  for _, r in ipairs(P.RULES) do
    if env.loaded(r.addon) and r.on(env) then table.insert(out[r.job], r) end
  end
  return out
end

-- job -> name of the (first) other addon that does it
function P.Evaluate(env)
  local out = {}
  for job, list in pairs(P.Doers(env)) do
    if list[1] then out[job] = list[1].name end
  end
  return out
end

-- Every job: who does it, is there a conflict, can Stigfinnaren take it over by itself.
-- ours(job) -> is Stigfinnaren's own option for the job on
function P.Status(env, ours)
  local doers, out = P.Doers(env), {}
  for _, job in ipairs(P.JOBS) do
    local list, names, seen, fixable, manual = doers[job], {}, {}, true, {}
    for _, r in ipairs(list) do
      if not seen[r.name] then seen[r.name] = true; names[#names + 1] = r.name end
      if not r.fix then fixable = false; manual[#manual + 1] = r.where end
    end
    local owner = names[1] or ((ours and ours(job)) and "Stigfinnaren" or nil)
    local rec, why = P.Recommended(env, job)
    out[#out + 1] = { job = job, label = P.JOB_LABEL[job], owner = owner, names = names,
                      conflict = #names > 1, fixable = #list > 0 and fixable, manual = manual,
                      partner = #list > 0, recommended = rec, why = why,
                      asRecommended = owner == rec and #names <= 1 }
  end
  return out
end

-- Turn a job off in every other addon that can be changed from here. Returns
-- (changed addon names, instructions for the ones that can't be).
function P.TakeOver(env, job)
  local changed, manual, seen = {}, {}, {}
  for _, r in ipairs(P.Doers(env)[job] or {}) do
    if r.fix then
      r.fix(env)
      if not seen[r.name] then seen[r.name] = true; changed[#changed + 1] = r.name end
    else
      manual[#manual + 1] = r.where
    end
  end
  return changed, manual
end

-- "Leatrix Plus" (or "EllesmereUI, OneForAll") when other addons do every job of an option
function P.ForOption(handled, key)
  local jobs = P.OPTION_JOBS[key]
  if not jobs then return nil end
  local names, seen = {}, {}
  for _, j in ipairs(jobs) do
    local n = handled[j]
    if not n then return nil end
    if not seen[n] then seen[n] = true; names[#names + 1] = n end
  end
  return table.concat(names, ", ")
end

-- One chat line: who does what, and conflicts. nil when nobody does anything of ours.
function P.Summary(handled, status)
  local byName, order = {}, {}
  for _, job in ipairs(P.JOBS) do
    local n = handled[job]
    if n then
      if not byName[n] then byName[n] = {}; order[#order + 1] = n end
      table.insert(byName[n], WORDS[job])
    end
  end
  if #order == 0 then return nil end
  local parts = {}
  for _, n in ipairs(order) do parts[#parts + 1] = n .. " handles " .. table.concat(byName[n], ", ") end
  local text = "Working together: " .. table.concat(parts, "; ") .. ". Stigfinnaren leaves that to them."
  local clashes = {}
  for _, s in ipairs(status or {}) do
    if s.conflict then clashes[#clashes + 1] = WORDS[s.job] .. " (" .. table.concat(s.names, " + ") .. ")" end
  end
  if #clashes > 0 then
    text = text .. " Two addons do the same: " .. table.concat(clashes, ", ") .. ". /sf addons to sort it out."
  end
  if handled.accept == "Leatrix Plus" then
    text = text .. " Note: Leatrix Plus accepts every quest, not only the route's."
  elseif handled.accept == "RestedXP" then
    text = text .. " Note: RestedXP only takes its own guide's quests."
  end
  return text
end

-- WoW side ------------------------------------------------------------------------
local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
local PARTS = { DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", PALADIN = "Paladin", PRIEST = "Priest",
                ROGUE = "Rogue", SHAMAN = "Shaman", WARLOCK = "Warlock", WARRIOR = "Warrior" }

-- Ellesmere's quest tracker settings (its own global, or straight from its profile)
local function eqtSettings()
  local d = rawget(_G, "_EQT_DB")
  if type(d) == "table" and type(d.profile) == "table" and type(d.profile.questTracker) == "table" then
    return d.profile.questTracker
  end
  local db = rawget(_G, "EllesmereUIDB")
  if type(db) ~= "table" or type(db.profiles) ~= "table" then return nil end
  local prof = db.profiles[db.activeProfile or "Default"]
  local addon = type(prof) == "table" and type(prof.addons) == "table" and prof.addons.EllesmereUIQuestTracker
  return type(addon) == "table" and type(addon.questTracker) == "table" and addon.questTracker or nil
end

-- Questie's settings (AceDB: unset keys read its defaults)
local function questieProfile()
  local q = rawget(_G, "Questie")
  local ok, p = pcall(function() return q.db.profile end)
  return ok and type(p) == "table" and p or nil
end

-- RestedXP's settings for this character (AceDB: the profile is a plain table, defaults filled in)
local function rxpProfile()
  local d = rawget(_G, "RXPSettings")
  if type(d) ~= "table" or type(d.profiles) ~= "table" then return nil end
  local me = UnitName and UnitName("player")
  local full = GetUnitName and GetUnitName("player", true)
  local realm = GetRealmName and GetRealmName() or ""
  for char, prof in pairs(type(d.profileKeys) == "table" and d.profileKeys or {}) do
    if me and (char == me or char == full or char == me .. " - " .. realm or char:sub(1, #me + 1) == me .. " ") then
      return type(d.profiles[prof]) == "table" and d.profiles[prof] or {}
    end
  end
  return nil
end
local function rxpGuide()
  local c = rawget(_G, "RXPCData")
  return type(c) == "table" and type(c.currentGuideName) == "string" and c.currentGuideName ~= ""
end

function P.Env()
  local class
  if UnitClass then class = select(2, UnitClass("player")) end
  local ofaDB = rawget(_G, "OneForAllDB")
  return {
    loaded = function(name) return isLoaded and isLoaded(name) and true or false end,
    lea = type(rawget(_G, "LeaPlusDB")) == "table" and LeaPlusDB or nil,
    eui = type(rawget(_G, "EllesmereUIDB")) == "table" and EllesmereUIDB or nil,
    eqt = eqtSettings(),
    ofa = type(ofaDB) == "table" and type(ofaDB.qol) == "table" and ofaDB.qol or nil,
    gl = type(rawget(_G, "GuidelimeData")) == "table" and GuidelimeData or nil,
    qp = questieProfile(),
    rxp = rxpProfile(),
    rxpGuide = rxpGuide(),
    -- hide Questie's tracker now, the way its own toggle does (in combat: at its next update)
    questieTracker = function()
      pcall(function() QuestieLoader:ImportModule("QuestieTracker"):Update() end)
    end,
    classPart = PARTS[class or ""],
  }
end

function P.Handled() return P.Evaluate(P.Env()) end

-- Is this job done by another addon? Returns its name.
function P.By(job) return P.Handled()[job] end

function P.Ours(job)
  local key = P.JOB_OPTION[job]
  return key and StigfinnarenDB and StigfinnarenDB[key] and true or false
end

return P

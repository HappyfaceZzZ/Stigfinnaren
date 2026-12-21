-- Story: the zone's main story, in a gold box in the window (Zone mode). A zone is told in
-- chapters (S.Arc: its one to three biggest quest chains, lowest level first); after the last
-- one the zone is done and the story leads on to the next zone (S.Onward).
-- Questie doesn't say which quests are "the main story", so it is worked out: how many quests
-- a chain has here, how many people it takes you to, whether it ends with an elite, in a
-- dungeon or in another zone. The links are Questie's prerequisites, "next in chain" and
-- breadcrumbs, read once in the background. No quest or zone is named in the code.
local _, SF = ...
SF = SF or {}
local S = {}
SF.Story = S

S.MIN = 3         -- quests in a chain before it counts as a story
S.AWAY = 4        -- steps a chain is followed outside the zone
S.CAP = 80        -- quests in one chain at most
S.data = nil      -- id -> { pre = { ids }, nxt = { ids }, area } (after the scan)
local scanning = false
local zoneCache, arcCache, infoCache = {}, {}, nil

-- the zone's map for a quest area (a starting valley or a cave counts as its zone)
local function mapOf(area, Game)
  local m = Game.UiMapForArea(area)
  return m and Game.ZoneMap and Game.ZoneMap(m) or m
end

local function list(v) return type(v) == "table" and v or {} end

-- links = the scanned quests; one entry per quest, then the links both ways
local function linkUp(data)
  local function link(a, b)   -- a comes before b
    if a == b or not (data[a] and data[b]) then return end
    for _, x in ipairs(data[b].pre) do if x == a then return end end
    for _, x in ipairs(data[a].pre) do if x == b then return end end
    table.insert(data[b].pre, a); table.insert(data[a].nxt, b)
  end
  local ids = {}
  for id in pairs(data) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do for _, p in ipairs(data[id].needs) do link(p, id) end end
  for _, id in ipairs(ids) do
    if data[id].follow then link(id, data[id].follow) end
    if data[id].crumb then link(id, data[id].crumb) end
  end
end

local function num(v) return type(v) == "number" and v > 0 and v or nil end

function S.Read(id, Game)
  local needs = {}
  for _, p in ipairs(list(Game.Questie(id, "preQuestSingle"))) do needs[#needs + 1] = p end
  for _, p in ipairs(list(Game.Questie(id, "preQuestGroup"))) do needs[#needs + 1] = math.abs(p) end
  return { needs = needs, pre = {}, nxt = {}, area = Game.Questie(id, "zoneOrSort"),
           follow = num(Game.Questie(id, "nextQuestInChain")), crumb = num(Game.Questie(id, "breadcrumbForQuestId")) }
end

function S.Scan(Game, done)
  if scanning or S.data then return end
  local ids = Game.AllQuestIds()
  if not ids then return end
  scanning = true
  local data, i, any = {}, 1, false
  local ticker
  ticker = C_Timer.NewTicker(0.02, function()
    local stop = math.min(i + 250, #ids)
    for k = i, stop do
      data[ids[k]] = S.Read(ids[k], Game)
      if #data[ids[k]].needs > 0 then any = true end
    end
    i = stop + 1
    if i > #ids then
      ticker:Cancel()
      scanning = false
      if not any then return end   -- Questie wasn't ready: another scan may follow
      linkUp(data)
      S.Set(data)
      if done then done() end
    end
  end)
end

function S.Set(data) S.data, zoneCache, arcCache, infoCache = data, {}, {}, nil end

-- the chains of a zone: { { title, ids = { in order }, set } }, longest first
function S.Chains(map, Game, forYou)
  if not (S.data and map) then return {} end
  if zoneCache[map] then return zoneCache[map] end
  local data, yes = S.data, {}
  local function ok(id)
    if yes[id] == nil then
      local d = data[id]
      -- a zone's quest (class, profession and holiday quests have a negative "zone")
      yes[id] = d ~= nil and num(d.area) ~= nil and (not forYou or forYou(id)) and true or false
    end
    return yes[id]
  end
  local areaMap, own = {}, {}
  for id, d in pairs(data) do
    if num(d.area) then
      if areaMap[d.area] == nil then areaMap[d.area] = mapOf(d.area, Game) or false end
      if areaMap[d.area] == map and ok(id) then own[#own + 1] = id end
    end
  end
  table.sort(own)
  local isOwn, seen, out = {}, {}, {}
  for _, id in ipairs(own) do isOwn[id] = true end
  for _, id in ipairs(own) do
    if not seen[id] then
      -- everything linked to it: the zone's quests, and a few steps into other zones
      local ids, set, away, k = { id }, { [id] = true }, { [id] = 0 }, 1
      while ids[k] and #ids < S.CAP do
        local cur = ids[k]
        for _, side in ipairs({ data[cur].pre, data[cur].nxt }) do
          for _, x in ipairs(side) do
            local far = isOwn[x] and 0 or away[cur] + 1
            if not set[x] and #ids < S.CAP and far <= S.AWAY and ok(x) then
              set[x], away[x] = true, far
              ids[#ids + 1] = x
            end
          end
        end
        k = k + 1
      end
      for _, x in ipairs(ids) do if isOwn[x] then seen[x] = true end end
      if #ids >= S.MIN then
        -- in order: a quest after everything it needs; the lowest level first among equals
        local level, placed, order = {}, {}, {}
        for _, x in ipairs(ids) do level[x] = num(Game.Questie(x, "questLevel")) or 0 end
        table.sort(ids, function(a, b) if level[a] ~= level[b] then return level[a] < level[b] end return a < b end)
        while #order < #ids do
          local pick
          for _, x in ipairs(ids) do
            if not placed[x] then
              local free = true
              for _, p in ipairs(data[x].pre) do if set[p] and not placed[p] then free = false break end end
              -- keep on with the thread you're in before starting a side branch
              if free then
                pick = pick or x
                local last = order[#order]
                for _, p in ipairs(data[x].pre) do if p == last then pick = x end end
              end
            end
          end
          if not pick then for _, x in ipairs(ids) do if not placed[x] then pick = x break end end end
          placed[pick] = true
          order[#order + 1] = pick
        end
        -- its name: the one most of its quests share, else its last quest's
        local count, title, best = {}, nil, 1
        for _, x in ipairs(order) do
          local n = Game.Questie(x, "name")
          if type(n) == "string" then
            count[n] = (count[n] or 0) + 1
            if count[n] > best then title, best = n, count[n] end
          end
        end
        title = title or Game.Questie(order[#order], "name") or "?"
        out[#out + 1] = { title = title, ids = order, set = set, own = isOwn, key = order[1] }
      end
    end
  end
  table.sort(out, function(a, b) if #a.ids ~= #b.ids then return #a.ids > #b.ids end return a.key < b.key end)
  zoneCache[map] = out
  return out
end

-- How far you are in a chain. o = { level, doable(id) }
-- { title, key, done, total, state = "active"|"take"|"wait"|"done", next = { id, action, level }, steps }
function S.Status(chain, Game, o)
  local data, done, inLog = S.data, {}, {}
  -- a quest you did means the ones before it are behind you (skipped or done another way)
  local function past(id)
    for _, p in ipairs(data[id].pre) do
      if chain.set[p] and not done[p] and not inLog[p] then done[p] = true; past(p) end
    end
  end
  for _, id in ipairs(chain.ids) do if Game.LogQuest(id) then inLog[id] = Game.LogQuest(id) end end
  for _, id in ipairs(chain.ids) do if not inLog[id] and Game.IsCompleted(id) then done[id] = true end end
  for _, id in ipairs(chain.ids) do if done[id] or inLog[id] then past(id) end end
  local steps, nDone, handIn, doing, take, low = {}, 0, nil, nil, nil, nil
  for _, id in ipairs(chain.ids) do
    local st = { id = id, name = Game.QuestName(id) or Game.Questie(id, "name") or ("Quest " .. id) }
    if done[id] then
      st.state = "done"
    elseif inLog[id] then
      st.state = inLog[id].complete and "handin" or "do"
      if inLog[id].complete then handIn = handIn or st else doing = doing or st end
    elseif not Game.ExclusiveDone(id) then       -- (one you gave up for another isn't in the count)
      st.state = "later"
      if Game.MissingPre(id) == nil then
        local req = Game.RequiredLevel(id)
        if req and req > o.level then
          st.level = req
          if not low or req < low.level then low = st end
        elseif not o.doable or o.doable(id) then
          st.state = "take"
          take = take or st
        end
      end
    end
    if st.state then
      steps[#steps + 1] = st
      if st.state == "done" then nDone = nDone + 1 end
    end
  end
  local r = { title = chain.title, key = chain.key, steps = steps, done = nDone, total = #steps }
  local n = handIn or doing or take
  if nDone == #steps then r.state = "done"
  elseif n then
    r.state = (n == take) and "take" or "active"
    r.next = { id = n.id, name = n.name, kind = n == handIn and "QT" or n == doing and "QC" or "QA",
               action = n == handIn and "Hand in" or n == doing and "Do" or "Take" }
  else
    r.state = "wait"
    r.level = low and low.level or nil
  end
  return r
end

-- the same person all the way (bring wool, then silk, then mageweave): no story
function S.OnePerson(c, Game)
  if not Game.Npc then return false end
  local who
  for _, id in ipairs(c.ids) do
    for _, f in ipairs({ "startedBy", "finishedBy" }) do
      local npc = S.Who(id, f, Game)
      if not npc or (who and npc ~= who) then return false end
      who = npc
    end
  end
  return who ~= nil
end

local RANK = { active = 1, take = 2, wait = 3, done = 4 }
-- every chain of the zone, the ones you're in first, then the ones you can start, then the rest
function S.Zone(map, Game, o)
  local out = {}
  for i, c in ipairs(S.Chains(map, Game, o.forYou)) do
    local st = S.Status(c, Game, o)
    st.order = i
    if st.total >= S.MIN and not S.OnePerson(c, Game) then out[#out + 1] = st end
  end
  table.sort(out, function(a, b)
    if RANK[a.state] ~= RANK[b.state] then return RANK[a.state] < RANK[b.state] end
    return a.order < b.order
  end)
  return out
end

-- The main story ----------------------------------------------------------------
S.CHAPTERS = 3    -- chapters in a zone at most
S.SHARE = 0.6     -- a chain is a chapter when it scores this share of the biggest one
S.PEOPLE = 3      -- people it takes you to at least (not the same quest over and over)
S.TOP = 60        -- raid and endgame quests are at this level
S.READY = 8       -- quests you can do at your level a zone needs before the story leads you there
S.CHOICES = 4     -- next zones to choose between
S.GAIN = 2        -- levels you're expected to gain while this zone's story isn't told yet
S.BAND = 9        -- levels from the zone's own level a chapter may be (no level 60 chain in a level 45 zone)

local function median(t)
  table.sort(t)
  return t[math.floor((#t + 1) / 2)]
end

-- who starts or ends a quest: npc id, name, the zone's map
function S.Who(id, field, Game)
  local by = Game.Questie(id, field)
  local npc = type(by) == "table" and type(by[1]) == "table" and by[1][1]
  if not npc then return nil end
  local spawns, area = Game.Npc(npc, "spawns"), nil
  for a in pairs(list(spawns)) do if not area or a < area then area = a end end
  return npc, Game.Npc(npc, "name"), area and mapOf(area, Game) or nil
end

-- does it have you kill an elite?
local function elite(id, Game)
  local obj = Game.Questie(id, "objectives")
  for _, o in ipairs(list(type(obj) == "table" and obj[1])) do
    local rank = type(o) == "table" and type(o[1]) == "number" and Game.Npc(o[1], "rank")
    if type(rank) == "number" and rank > 0 then return true end
  end
  return false
end

-- how much of a story a chain is
function S.Score(c, map, Game)
  local own, people, seen, dungeon = 0, 0, {}, 0
  for _, id in ipairs(c.ids) do
    if c.own[id] then own = own + 1 end
    if Game.QuestDungeonZone and Game.QuestDungeonZone(id) then dungeon = dungeon + 1 end
    for _, f in ipairs({ "startedBy", "finishedBy" }) do
      local npc = S.Who(id, f, Game)
      if npc and not seen[npc] then seen[npc] = true; people = people + 1 end
    end
  end
  local boss, n = false, #c.ids
  for k = math.max(1, n - 2), n do boss = boss or elite(c.ids[k], Game) end
  local _, _, last = S.Who(c.ids[n], "finishedBy", Game)
  return own + 2 * math.min(people, 10) + 3 * math.min(dungeon, 2) + (boss and 4 or 0)
    + (last and last ~= map and 2 or 0), people
end

-- per zone map: its quests' level (median), and how many quests there are for you
function S.Info(Game, forYou)
  if infoCache or not S.data then return infoCache or {} end
  local areas, out = {}, {}
  for id, d in pairs(S.data) do
    if num(d.area) then
      local a = areas[d.area]
      if a == nil then
        -- not inside a dungeon
        a = not (Game.QuestDungeonZone and Game.QuestDungeonZone(id)) and mapOf(d.area, Game) or false
        areas[d.area] = a
      end
      if a and forYou(id) then
        local l = num(Game.Questie(id, "questLevel"))
        out[a] = out[a] or { ids = {}, levels = {} }
        table.insert(out[a].ids, id)
        if l then table.insert(out[a].levels, l) end
      end
    end
  end
  for _, i in pairs(out) do
    -- level 60 quests came later to many zones: they don't say what level the zone is
    local low = {}
    for _, l in ipairs(i.levels) do if l < S.TOP then low[#low + 1] = l end end
    if #low >= 10 then i.levels = low end
    i.level = #i.levels > 0 and median(i.levels) or 0
  end
  infoCache = out
  return out
end

-- the zone's chapters: its biggest chains, lowest level first
function S.Arc(map, Game, forYou)
  if not (S.data and map) then return {} end
  if arcCache[map] then return arcCache[map] end
  local info, scored, best = S.Info(Game, forYou)[map], {}, 0
  for i, c in ipairs(S.Chains(map, Game, forYou)) do
    local levels = {}
    for _, id in ipairs(c.ids) do
      local l = c.own[id] and num(Game.Questie(id, "questLevel"))
      if l then levels[#levels + 1] = l end
    end
    c.level = #levels > 0 and median(levels) or 0
    local people
    c.score, people = S.Score(c, map, Game)
    c.order = i
    if info and people >= S.PEOPLE and math.abs(c.level - info.level) <= S.BAND
       and not (c.level >= S.TOP and info.level < S.TOP) then
      scored[#scored + 1] = c
      best = math.max(best, c.score)
    end
  end
  table.sort(scored, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.order < b.order end)
  local out = {}
  for _, c in ipairs(scored) do
    if #out < S.CHAPTERS and c.score >= best * S.SHARE then out[#out + 1] = c end
  end
  table.sort(out, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.score < b.score end)
  arcCache[map] = out
  return out
end

-- Where the story can go after this zone, best first: { { map, name, level, quest = a quest here that leads
-- there (nil when you just travel) }. o = { level, forYou, doable, leads = NextZone.Leads, skip = { map } }
function S.Onward(map, Game, o) return S.Onwards(map, Game, o)[1] end
function S.Onwards(map, Game, o)
  if not S.data then return {} end
  local info = S.Info(Game, o.forYou)
  local here = info[map] and info[map].level or o.level
  local tail = {}     -- zones the chapters themselves take you to
  local leave = o.level   -- your level when you leave
  for _, c in ipairs(S.Arc(map, Game, o.forYou)) do
    local st = S.Status(c, Game, o).state
    if st == "active" or st == "take" then leave = o.level + S.GAIN end
    for _, id in ipairs(c.ids) do
      local _, _, m = S.Who(id, "finishedBy", Game)
      if m and m ~= map then tail[m] = true end
    end
  end
  local crumb = {}
  for _, q in ipairs(o.leads or {}) do if q.map and not crumb[q.map] then crumb[q.map] = q end end
  local zones = {}
  for m, i in pairs(info) do
    local name = o.zoneName(m)
    if m ~= map and name and not (o.city and o.city(name)) and not (o.skip and o.skip[m]) then
      -- quests there at your level that you haven't done, and how many of them you can
      -- do when you get there
      local n, now = 0, 0
      for _, id in ipairs(i.ids) do
        local l = num(Game.Questie(id, "questLevel"))
        if l and l >= o.level - 2 and l <= o.level + 6 and not Game.IsCompleted(id) then
          n = n + 1
          if l <= leave + 3 and (Game.RequiredLevel(id) or 0) <= leave then now = now + 1 end
        end
      end
      -- with a story you haven't been told
      local new = false
      for _, c in ipairs(n >= 5 and S.Arc(m, Game, o.forYou) or {}) do
        if S.Status(c, Game, o).state ~= "done" then new = true break end
      end
      if new then
        local score = math.min(n, 25) + (crumb[m] and 25 or 0) + (tail[m] and 12 or 0)
          - 3 * math.max(0, i.level - o.level - 3) - 3 * math.max(0, here - i.level)
          - (i.level < math.min(here + 2, 55) and 15 or 0)   -- onwards, not to a zone of the same level
        -- (same continent when we know: no needless boat)
        if o.near and o.near(m) then score = score + 10 end
        -- a zone still too hard for you comes after every zone that isn't
        zones[#zones + 1] = { map = m, name = name, level = i.level, quest = crumb[m], fits = now,
                              ready = now >= S.READY, score = score }
      end
    end
  end
  table.sort(zones, function(a, b)
    if a.ready ~= b.ready then return a.ready end
    if a.score ~= b.score then return a.score > b.score end
    return a.map < b.map
  end)
  -- (too hard ones only when nothing else is left)
  local out = {}
  for _, z in ipairs(zones) do
    if #out < S.CHOICES and (z.ready or #out == 0) then out[#out + 1] = z end
  end
  return out
end

-- is it time to choose the next zone? (nothing more to do in this one's story, no zone chosen)
function S.Asks(d)
  return d and d.choose and not d.loading and (not d.told.now or d.told.now.state == "wait") or false
end

-- Where you are in the zone's story:
-- { chapters = { Status }, n = the chapter you're on, now = its Status, done = all told, side = the other chains }
-- pick = the key of a chain you chose to follow instead
function S.Told(map, Game, o, pick)
  local r = { chapters = {}, side = {} }
  local main = {}
  for _, c in ipairs(S.Arc(map, Game, o.forYou)) do
    local st = S.Status(c, Game, o)
    -- one you can't even begin (it starts with a quest that isn't for you) is no chapter
    if st.total > 0 and not (st.state == "wait" and st.done == 0 and not st.level) then main[c.key] = true; r.chapters[#r.chapters + 1] = st end
  end
  for _, st in ipairs(S.Zone(map, Game, o)) do
    if st.key == pick and not main[st.key] and st.state ~= "done" then r.now, r.picked = st, true end
    if not main[st.key] then r.side[#r.side + 1] = st end
  end
  local open, wait
  for i, st in ipairs(r.chapters) do
    if st.state == "wait" then
      -- waiting for a level; without one the rest can't be done (another way chosen, a quest
      -- that isn't for you), and it doesn't hold the zone up
      if st.level then wait = wait or i end
    elseif st.state ~= "done" then open = open or i end
    if st.key == pick and st.state ~= "done" then open = i break end
  end
  r.done = #r.chapters > 0 and not open and not wait
  if not r.now then
    r.n = open or wait
    r.now = r.n and r.chapters[r.n]
  end
  return r
end

-- The box -----------------------------------------------------------------------
-- A section of the window between XP / hour and Now:
--   Duskwood                      chapter 2 of 3
--   The Legend of Stalvan          quest 5 of 13
--   o--o--o--o--O--.--.--.--.--.--.--.--.
--   Hand in to Clerk Daltry, Duskwood
--   Then: Morbent Fel                    +6 more
local SIDE_ROWS = 10
local box
S.open = false    -- the other stories are listed

local function label(parent, size, c, right)
  local t = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  local font, _, flags = t:GetFont()
  t:SetFont(font, size, flags)
  t:SetTextColor(c[1], c[2], c[3])
  t:SetJustifyH(right and "RIGHT" or "LEFT"); t:SetWordWrap(false)
  return t
end

-- "Clerk Daltry, Duskwood"
local function whoWhere(id, field, zoneName)
  local _, name, map = S.Who(id, field, SF.Game)
  local zone = map and zoneName and zoneName(map)
  return name and (name .. (zone and (", " .. zone) or "")) or nil
end

-- what a quest in a story wants from you, in words
function S.What(st, title, zoneName)
  local G = SF.Game
  if st.state == "do" then
    for _, o in ipairs(list((G.LogQuest(st.id) or {}).objectives)) do
      if o.text and o.text ~= "" and not o.done then return o.text end
    end
    return "Do: " .. st.name
  elseif st.state == "handin" then
    local who = whoWhere(st.id, "finishedBy", zoneName)
    return who and ("Hand in to " .. who) or ("Hand in: " .. st.name)
  elseif st.state == "take" then
    local who = whoWhere(st.id, "startedBy", zoneName)
    if st.name == title then return who and ("Take it from " .. who) or "Take the quest" end
    return "Take " .. st.name .. (who and (" from " .. who) or "")
  end
end

local function stepTip(self)
  local st = self.st
  if not st then return end
  local G = SF.Game
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine((self.n and (self.n .. ". ") or "") .. st.name)
  if st.state == "done" then
    GameTooltip:AddLine("Done", 0.44, 0.77, 0.42)
  else
    for _, t in ipairs(list(G.Questie(st.id, "objectivesText"))) do
      if type(t) == "string" then GameTooltip:AddLine(t, 1, 1, 1, true) end
    end
    local who = whoWhere(st.id, "finishedBy", S.shown and S.shown.zoneName)
    if who then GameTooltip:AddLine("Hand in to " .. who, 0.57, 0.59, 0.65, true) end
    if st.level then GameTooltip:AddLine("From level " .. st.level, 0.57, 0.59, 0.65) end
    if st.state ~= "later" then GameTooltip:AddLine("Click: the arrow shows the way.", 0.96, 0.77, 0.33) end
  end
  GameTooltip:Show()
end
local function go(self)
  local st = self.st
  if st and st.state ~= "done" and st.state ~= "later" and S.onGo then S.onGo(st.id) end
end
local function hide() GameTooltip:Hide() end

function S.Create(parent)
  local T, C, MEDIA = SF.UI.THEME, SF.color, SF.UI.MEDIA
  local sec = CreateFrame("Frame", nil, parent)
  sec:Hide()
  S.section = sec
  box = CreateFrame("Frame", nil, sec, BackdropTemplateMixin and "BackdropTemplate" or nil)
  S.box = box
  S.head = SF.UI.Heading(sec, "Zone story", "the main quests here, in order")
  box:SetPoint("TOPLEFT", 9, -20); box:SetPoint("TOPRIGHT", -9, -20)
  if box.SetBackdrop then
    local W8 = "Interface\\Buttons\\WHITE8X8"
    box:SetBackdrop({ bgFile = W8, edgeFile = W8, edgeSize = 1 })
    box:SetBackdropColor(T.surface[1], T.surface[2], T.surface[3], 1)
    box:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.8)
  end
  local function line(y, size, c, h)
    local b = CreateFrame("Button", nil, box)
    b:SetPoint("TOPLEFT", 8, y); b:SetPoint("TOPRIGHT", -8, y); b:SetHeight(h or 14)
    b.right = label(b, 10, C.muted, true); b.right:SetPoint("RIGHT")
    b.t = label(b, size, c); b.t:SetPoint("LEFT"); b.t:SetPoint("RIGHT", b.right, "LEFT", -6, 0)
    b:SetScript("OnLeave", hide)
    return b
  end
  box.zone = line(-6, 10, C.gold)
  box.title = line(-20, 13, C.text, 16)
  box.what = line(-52, 11, C.muted)
  box.next = line(-67, 10, C.muted)
  box.what:SetScript("OnEnter", stepTip); box.what:SetScript("OnClick", go)
  box.next:SetScript("OnClick", function() S.open = not S.open; S.Paint(); SF.UI.Render() end)
  box.next:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Other stories in this zone")
    GameTooltip:AddLine("Click to list them. Click one to follow it here instead.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  -- the line with a dot per quest
  box.track = CreateFrame("Frame", nil, box)
  box.track:SetPoint("TOPLEFT", 13, -38); box.track:SetPoint("TOPRIGHT", -13, -38); box.track:SetHeight(12)
  box.line = box.track:CreateTexture(nil, "BACKGROUND"); box.line:SetHeight(2)
  box.line:SetPoint("LEFT"); box.line:SetPoint("RIGHT"); box.line:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
  box.fill = box.track:CreateTexture(nil, "BORDER"); box.fill:SetHeight(2)
  box.fill:SetPoint("LEFT"); box.fill:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
  box.dots = {}
  box.dot = function(i)
    local d = box.dots[i]
    if not d then
      d = CreateFrame("Button", nil, box.track)
      d.edge = d:CreateTexture(nil, "ARTWORK"); d.edge:SetTexture(MEDIA .. "dot"); d.edge:SetPoint("CENTER")
      d.core = d:CreateTexture(nil, "OVERLAY"); d.core:SetTexture(MEDIA .. "dot"); d.core:SetPoint("CENTER")
      d:SetScript("OnEnter", stepTip); d:SetScript("OnLeave", hide); d:SetScript("OnClick", go)
      box.dots[i] = d
    end
    return d
  end
  box.rows = {}
  for i = 1, SIDE_ROWS do
    local b = line(-84 - (i - 1) * 15, 11, C.text)
    b:SetScript("OnEnter", function(self)
      local z = self.zone
      if not z then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(z.name)
      GameTooltip:AddLine((z.fits or 0) .. " quests there that fit your level.", 1, 1, 1, true)
      if z.quest then GameTooltip:AddLine("Take " .. z.quest.name .. " here on the way.", 1, 1, 1, true) end
      GameTooltip:AddLine(self.chosen and "Your choice. Click to choose again." or "Click to go there next.", 0.96, 0.77, 0.33)
      GameTooltip:Show()
    end)
    b:SetScript("OnClick", function(self)
      if self.zone then
        if S.onZone then S.open = false; hide(); S.onZone(self.zone.map) end
      elseif self.story and S.onPick then S.open = false; S.onPick(self.story.key) end
    end)
    box.rows[i] = b
  end
  return sec
end

-- the text of the box, apart from the frames: { zone, chapter, title, count, what, whatStep, next, more }
function S.Words(d)
  local t = d.told
  local w = { zone = d.zone or "Story", chapter = "", title = "", count = "", what = "", next = "", more = "" }
  local n = #t.chapters
  local st = t.now
  local onward = d.onward and (d.onward.quest and ("Take " .. d.onward.quest.name .. " to " .. d.onward.name)
    or ("Go to " .. d.onward.name)) or ""
  if d.loading then
    w.title, w.what = "Reading the story...", ""
  elseif st then
    w.chapter = t.picked and "side story" or (n > 1 and ("chapter " .. t.n .. " of " .. n) or "main story")
    w.title = st.title
    w.count = (st.done > 0 or st.state == "active") and ("quest " .. math.min(st.done + 1, st.total) .. " of " .. st.total)
      or (st.total .. " quests")
    for _, q in ipairs(st.steps) do if st.next and q.id == st.next.id then w.whatStep = q end end
    if w.whatStep then w.what = S.What(w.whatStep, st.title, d.zoneName) or ""
    else w.what = st.level and ("Goes on at level " .. st.level) or "Waits for another quest first" end
    local after = not t.picked and t.chapters[t.n + 1]
    if after and after.state ~= "done" then w.next = "Then: " .. after.title
    elseif d.choose and not S.Asks(d) then
      local names = {}
      for i, z in ipairs(d.choices) do names[i] = z.name end
      w.next = "Then you choose: " .. table.concat(names, ", ")
    elseif d.onward then w.next = "Leads on to " .. d.onward.name end
  elseif t.done then
    w.chapter, w.title, w.what = "done", "The story here is told", onward
    w.whatStep = d.onward and d.onward.quest and { id = d.onward.quest.id, name = d.onward.quest.name, state = "take" } or nil
  else
    w.title, w.what = "No long story here", onward
    w.whatStep = d.onward and d.onward.quest and { id = d.onward.quest.id, name = d.onward.quest.name, state = "take" } or nil
  end
  if S.Asks(d) then w.next = "Where do you want to go next?" end
  local side = 0
  for _, s2 in ipairs(t.side) do if s2.state ~= "done" and s2 ~= t.now then side = side + 1 end end
  if side > 0 or t.picked then w.more = S.open and "hide" or (t.picked and "main story" or ("+" .. side .. " more")) end
  if not t.now and d.onward and #(d.choices or {}) > 1 then w.more = S.open and "hide" or "change zone" end
  return w
end

function S.Paint()
  local d = S.shown
  if not (box and d) then return end
  local C, w, t = SF.color, S.Words(d), d.told
  box.zone.t:SetText(w.zone); box.zone.right:SetText(w.chapter)
  box.title.t:SetText(w.title); box.title.right:SetText(w.count)
  box.what.t:SetText(w.what)
  box.what.st = w.whatStep or false
  local on = w.whatStep and SF.UI.goalId == "story:" .. w.whatStep.id
  box.what.t:SetTextColor(unpack(on and C.gold or C.muted))
  box.next.t:SetText(w.next); box.next.right:SetText(w.more)
  box.next:EnableMouse(w.more ~= "")
  -- the dots: this chapter's quests; between chapters and when all is told, one per chapter
  local steps, at = {}, nil
  if t.now then
    steps = t.now.steps
    for i, q in ipairs(steps) do if t.now.next and q.id == t.now.next.id then at = i end end
  elseif t.done then
    for i, c in ipairs(t.chapters) do steps[i] = { id = c.steps[#c.steps].id, name = c.title, state = "done" } end
  end
  local width = (SF.UI.frame:GetWidth() or 300) - 2 - 18 - 26
  local gap = #steps > 1 and width / (#steps - 1) or 0
  local size = math.max(4, math.min(8, gap > 0 and gap * 0.7 or 8))
  local last = 0
  for i, q in ipairs(steps) do
    local b = box.dot(i)
    b.st, b.n = q, i
    local now, big = i == at, size
    if q.state == "done" then last = i end
    if now then big = size + 5; last = i end
    b:SetSize(math.max(8, gap > 0 and math.min(gap, 14) or 14), 12)
    b:ClearAllPoints(); b:SetPoint("CENTER", box.track, "LEFT", #steps > 1 and (i - 1) * gap or width / 2, 0)
    b:SetFrameLevel(box.track:GetFrameLevel() + (now and 3 or 1))
    b.edge:SetSize(big, big); b.core:SetSize(big - 3, big - 3)
    local e = (now or q.state == "done") and C.gold or C.muted
    b.edge:SetVertexColor(e[1], e[2], e[3], 1)
    if q.state == "done" then b.core:SetVertexColor(e[1], e[2], e[3], 1)
    elseif now then b.core:SetVertexColor(1, 1, 1, 1)
    else b.core:SetVertexColor(0.11, 0.115, 0.135, 1) end
    b:Show()
  end
  for i = #steps + 1, #box.dots do box.dots[i]:Hide() end
  box.line:SetShown(#steps > 1)
  box.fill:SetShown(#steps > 1 and last > 1)
  box.fill:SetWidth(math.max(1, (last - 1) * gap))
  -- the other stories; with one of them followed, the main story's chapters come back here
  local rows = {}
  -- the next zones: when it's time to choose, or to change your mind
  local asks = S.Asks(d)
  if asks or (S.open and not t.now) then
    for _, z in ipairs(#(d.choices or {}) > 1 and d.choices or {}) do rows[#rows + 1] = { zone = z } end
  end
  if S.open then
    if t.picked then for _, c in ipairs(t.chapters) do if c.state ~= "done" then rows[#rows + 1] = c end end end
    for _, s2 in ipairs(t.side) do if s2 ~= t.now and s2.state ~= "done" then rows[#rows + 1] = s2 end end
  end
  local n = 0
  for i, b in ipairs(box.rows) do
    local s2 = rows[i]
    local z = s2 and s2.zone
    b.zone, b.story = z or false, not z and s2 or false
    b.chosen = z and d.onward and d.onward.map == z.map or false
    b.t:SetTextColor(unpack((b.chosen or (z and asks)) and C.gold or C.text))
    b:SetShown(s2 ~= nil)
    if s2 then
      n = n + 1
      if z then b.t:SetText(z.name); b.right:SetText((z.fits or 0) .. " quests for you")
      else b.t:SetText(s2.title); b.right:SetText(s2.done .. "/" .. s2.total) end
    end
  end
  local foot = w.next ~= "" or w.more ~= ""
  box.next:SetShown(foot)
  local h = 68 + (foot and 16 or 0) + (n > 0 and n * 15 + 4 or 0)
  box:SetHeight(h)
  S.section:SetHeight(h + 25)
end

-- d = { zone, told = S.Told, choices = S.Onwards, onward = the one chosen (or the only one), choose = not chosen yet, zoneName, loading } or nil to hide it
function S.Show(d)
  if not S.section then return end
  if S.shown and d and S.shown.zone ~= d.zone then S.open = false end
  S.shown = d or nil
  S.section:SetShown(d ~= nil)
  if d then S.Paint() end
end

return S

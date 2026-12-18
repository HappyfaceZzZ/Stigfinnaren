# Zone mode on the real quest data: for many TUG parts, take the part's quests (log of 20)
# and print the route's zones, Take steps (should be 0), hand-ins before their objectives (0).
# Run: python tests/zone_check.py
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run_tests as T
import playthrough as P
wow = T.DEFAULT_WOW
tug = T.tug_files(wow, "Alliance")
lua = T.make_player(tug, "XP_MAX = {" + ",".join(map(str, P.XP_MAX)) + "}")
lua.execute("SF = ADDON_NS; LibQuestieDB = nil")
qdb = os.path.join(wow, P.QUESTIEDB)
P.QL.load(lua, qdb, T.read)
zones = P.zone_table(qdb)
lua.execute("ZONEINFO = {}")
zi = lua.globals().ZONEINFO
mk = lua.eval("function(n, c) return { name = n, cont = c } end")
for k, (n, c) in zones.items(): zi[k] = mk(n, c)
lua.execute(P.WORLD)
lua.execute("ZONE_SECS = 180")
lua.execute(P.PLAY)
lua.execute("""
  FireEvent('PLAYER_LOGIN'); RunTimers()
  SF.NextZone.Scan(SF.Game)
  for _ = 1, 400 do RunTickers(1) if SF.NextZone.list then break end end
  StigfinnarenDB.zoneMode = true
  function ZoneRun(partName)
    local G = SF.Game
    local part, pi
    for i, gd in ipairs(SF.guides) do if gd.name == partName then part, pi = gd, i end end
    if not part then return partName .. ': no such part' end
    -- everything before this part done; this part's quests taken (log cap 20)
    for k in pairs(COMPLETED) do COMPLETED[k] = nil end
    for i, gd in ipairs(SF.guides) do
      if i < pi and gd.maxLevel <= part.minLevel + 1 then
        for _, st in ipairs(gd.steps) do for _, q in ipairs(st.quests) do COMPLETED[q.id] = true end end
      end
    end
    G.LoadCompleted()
    PLAYER.level = part.minLevel
    QUESTLOG = {}
    local firstAcc
    for _, st in ipairs(part.steps) do
      for _, q in ipairs(st.quests) do
        if q.kind == 'QA' and #QUESTLOG < 20 and not COMPLETED[q.id] and G.QuestName(q.id) then
          local dup = false
          for _, e in ipairs(QUESTLOG) do if e.id == q.id then dup = true end end
          if not dup then
            QUESTLOG[#QUESTLOG + 1] = { title = G.QuestName(q.id), level = part.minLevel, id = q.id,
              objectives = { { 'x: 0/1', 'monster', false } } }
            firstAcc = firstAcc or st
          end
        end
      end
    end
    local p = firstAcc and SF.Locate.Point(firstAcc, nil, G)
    if p then BotGo(p) end
    SF.Game.ClearQuestieCache(); SF.Refresh(); RunTimers()
    local r = SF.UI.result
    local all = {}
    for _, s in ipairs(SF.lastRoute or {}) do all[#all + 1] = s end
    local seq, zonesSeen, switches, last, takes, bad, nopoint = {}, {}, 0, nil, 0, 0, 0
    local doneAt = {}
    for k, s in ipairs(all) do
      if s.kind == 'accept' then takes = takes + 1 end
      local pt = SF.Locate.Point(s, nil, G)
      local m = pt and pt.map
      if not pt then nopoint = nopoint + 1; NOPT = (NOPT or '') .. ' || ' .. s.kind .. ' ' .. tostring(s.key) .. ' ' .. tostring(s.quests[1] and G.QuestName(s.quests[1].id)) .. ' obj=' .. tostring(s.quests[1] and type(G.Questie(s.quests[1].id, 'objectives'))) end
      local zname = m and (ZONEINFO[m] and ZONEINFO[m].name or tostring(m)) or (s.kind)
      if zname ~= last then seq[#seq + 1] = zname; if last then switches = switches + 1 end; last = zname end
      zonesSeen[zname] = true
      for _, q in ipairs(s.quests or {}) do
        if q.kind == 'QC' then doneAt[q.id] = k end
      end
    end
    for k, s in ipairs(all) do
      for _, q in ipairs(s.quests or {}) do
        if q.kind == 'QT' and doneAt[q.id] and doneAt[q.id] > k then bad = bad + 1; BADS = (BADS or '') .. ' || ' .. partName .. ': ' .. tostring(s.key) .. ' at ' .. k .. ' do at ' .. doneAt[q.id] .. ' ' .. tostring(all[doneAt[q.id]].key) .. ' qs ' .. #(all[doneAt[q.id]].todoQuests or {}) end
      end
    end
    local nz = 0
    for _ in pairs(zonesSeen) do nz = nz + 1 end
    return string.format('%s (lvl %d, %d in log): %d steps, takes %d, zones %d, switches %d, turnin-before-do %d, no place %d\\n    %s',
      partName, part.minLevel, #QUESTLOG, #all, takes, nz, switches, bad, nopoint, table.concat(seq, ' > '))
  end
""")


parts = ["6-9 Elwynn Forest", "14-15 Westfall", "16-18 Loch Modan", "22-23 Redridge Mountains", "24-25 Duskwood",
         "29-30 Wetlands", "32-33 Stranglethorn Vale", "36-37Arathi", "38-39Dustwallow Marsh,STV", "44-45Feralas",
         "47-49Searing Gorge", "49-51Un'Goro", "52-53Felwood", "56-60WPL,EPL,BS"]
for pn in parts:
    try:
        print(lua.eval("ZoneRun(%r)" % pn))
    except Exception as e:
        print(pn, "ERROR", str(e)[:300])

print(lua.globals().BADS)
errs = [m for m in lua.globals().PRINTED.values() if "Error in" in m]
print("errors:", errs[:3])

-- XP: how much a step is worth, and whether you are ahead of or behind TUG.
-- Quest XP is exact when the quest is in your log (the game tells us);
-- otherwise it is estimated from the quest level and marked with "~".
local _, SF = ...
SF = SF or {}
local X = {}
SF.XP = X

-- Rough XP for a normal quest of a given level (classic curve).
function X.BaseQuestXP(level)
  local xp = 100 + 85 * level + 0.6 * level * level
  return math.floor(xp / 5 + 0.5) * 5
end

-- Classic penalty for quests far below your level.
function X.LowLevelFactor(questLevel, playerLevel)
  local diff = playerLevel - questLevel
  if diff <= 5 then return 1 end
  if diff == 6 then return 0.8 end
  if diff == 7 then return 0.6 end
  if diff == 8 then return 0.4 end
  if diff == 9 then return 0.2 end
  return 0.1
end

-- returns xp, exact
function X.QuestXP(id, playerLevel, Game)
  local exact = Game.LogXP and Game.LogXP(id)
  if exact then return exact, true end
  local ql = Game.QuestLevel(id)
  if not ql then return nil, false end
  return math.floor(X.BaseQuestXP(ql) * X.LowLevelFactor(ql, playerLevel)), false
end

-- XP for killing one mob (classic formula, no rested bonus).
local ZERO_DIFF = { {7, 5}, {9, 6}, {11, 7}, {15, 8}, {19, 9}, {29, 11}, {39, 12}, {44, 13}, {49, 14}, {54, 15}, {59, 16}, {999, 17} }
function X.MobXP(mobLevel, playerLevel)
  if not mobLevel then return 0 end
  local base = 45 + 5 * playerLevel
  if mobLevel >= playerLevel then
    return math.floor(base * (1 + 0.05 * math.min(mobLevel - playerLevel, 4)))
  end
  local zd = 17
  for _, row in ipairs(ZERO_DIFF) do if playerLevel <= row[1] then zd = row[2] break end end
  local diff = playerLevel - mobLevel
  if diff >= zd then return 0 end
  return math.floor(base * (1 - diff / zd))
end

-- Your share of mob XP in a party of `size` (classic: group bonus, split between members).
local BONUS = { 1, 1, 1.166, 1.3, 1.4 }
function X.GroupShare(size)
  size = math.max(1, math.min(5, size or 1))
  return BONUS[size] / size
end

-- XP still needed to reach `target` (TUG writes e.g. 22 or 22.5 = halfway into 22).
function X.XPTo(player, target)
  local lvl = math.floor(target or 0)
  local frac = (target or 0) - lvl
  local max = math.max(1, player.xpMax)
  if player.level > lvl then return 0 end
  if player.level == lvl then return math.max(0, frac * max - player.xp) end
  -- next levels: roughly 10 % more XP each
  local need = max - player.xp
  local m = max
  for _ = player.level + 1, lvl - 1 do m = m * 1.1; need = need + m end
  return math.floor(need + frac * m * 1.1)
end

-- XP you get *at this step*: turn-ins give quest XP, kill objectives give mob XP.
-- returns xp, exact
function X.StepXP(step, player, Game)
  local total, exact = 0, true
  for _, q in ipairs(step.todoQuests or {}) do
    if q.kind == "QT" then
      local xp, ex = X.QuestXP(q.id, player.level, Game)
      if xp then total = total + xp end
      if not ex then exact = false end
    elseif q.kind == "QC" then
      local lq = Game.LogQuest(q.id)
      local obj = Game.Questie(q.id, "objectives")
      if lq and type(obj) == "table" and obj[1] then
        for i, o in ipairs(obj[1]) do
          local lo = lq.objectives[i]
          local left = lo and lo.need and lo.have and (lo.need - lo.have) or 0
          if left > 0 then
            local lvl = Game.Npc(o[1], "maxLevel") or Game.Npc(o[1], "minLevel")
            total = total + left * math.floor(X.MobXP(lvl, player.level) * X.GroupShare(player.groupSize))
            exact = false
          end
        end
      end
    end
  end
  return total, exact
end

-- XP the whole quest gives when handed in (shown on accept/do steps)
function X.QuestValue(step, player, Game)
  local total, exact = 0, true
  for _, q in ipairs(step.todoQuests or {}) do
    local xp, ex = X.QuestXP(q.id, player.level, Game)
    if xp then total = total + xp end
    if not ex then exact = false end
  end
  return total, exact
end

-- Where TUG expects you to be: level grows linearly through a guide part.
function X.ExpectedLevel(guide, stepIndex)
  if not (guide and guide.minLevel and guide.maxLevel) then return nil end
  local n = math.max(1, #guide.steps)
  return guide.minLevel + (guide.maxLevel - guide.minLevel) * ((stepIndex - 1) / n)
end

-- positive = ahead of TUG, in levels
function X.Ahead(player, guide, stepIndex)
  local exp = X.ExpectedLevel(guide, stepIndex)
  if not exp then return nil end
  return (player.level + player.xp / math.max(1, player.xpMax)) - exp
end

return X

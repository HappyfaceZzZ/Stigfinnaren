-- Trails: the ground you have actually walked, so the route line can follow it instead of
-- a straight line over mountains and cliffs. The game has no walkable-terrain data an addon
-- can read, so Stigfinnaren learns it: while you walk it drops a node every STEP yards and
-- links it to the one before. Later a leg looks for a way along those links (A*) and uses it
-- when it isn't a big detour. Saved per character in StigfinnarenDB.trails[instance].
local _, SF = ...
local T = {}
SF.Trails = T

T.STEP = 25        -- yards between nodes
T.SNAP = 15        -- a node this close is the same place
T.JUMP = 80        -- moved further than this between two ticks: a teleport, not a walk
T.CELL = 40        -- grid cell size for finding nodes nearby
T.REACH = 60       -- a leg's ends must be this close to the trail to use it
T.MAX_NODES = 8000 -- per continent; after that it only links what it has
T.MIN_LEG = 60     -- shorter legs just go straight
T.DETOUR = 2       -- a trail may be at most this many times the straight line...
T.DETOUR_ADD = 100 -- ...plus this many yards
T.MAX_EXPAND = 6000

local function dist(ax, ay, bx, by)
  local dx, dy = ax - bx, ay - by
  return math.sqrt(dx * dx + dy * dy)
end

-- runtime-only helpers per instance (not saved): the grid index and a path cache
local grids, caches = {}, {}
local function key(cx, cy) return cx * 100000 + cy end

local function grid(tr, inst)
  local g = grids[inst]
  if g and g.tr == tr and g.n == #tr.x then return g end
  g = { tr = tr, n = 0, cells = {} }
  for i = 1, #tr.x do
    local k = key(math.floor(tr.x[i] / T.CELL), math.floor(tr.y[i] / T.CELL))
    local c = g.cells[k] or {}
    g.cells[k] = c
    c[#c + 1] = i
  end
  g.n = #tr.x
  grids[inst] = g
  return g
end

local function trail(db, inst, make)
  if not db then return nil end
  local tr = db[inst]
  if not tr and make then
    tr = { x = {}, y = {}, e = {} }
    db[inst] = tr
  end
  return tr
end

-- the node nearest (x, y) within r yards
function T.Nearest(db, inst, x, y, r)
  local tr = trail(db, inst)
  if not (tr and #tr.x > 0) then return nil end
  local g = grid(tr, inst)
  local best, bestD
  local c0x, c1x = math.floor((x - r) / T.CELL), math.floor((x + r) / T.CELL)
  local c0y, c1y = math.floor((y - r) / T.CELL), math.floor((y + r) / T.CELL)
  for cx = c0x, c1x do
    for cy = c0y, c1y do
      for _, i in ipairs(g.cells[key(cx, cy)] or {}) do
        local d = dist(x, y, tr.x[i], tr.y[i])
        if d <= r and (not bestD or d < bestD) then best, bestD = i, d end
      end
    end
  end
  return best, bestD
end

local function link(tr, a, b)
  if a == b then return end
  local ea, eb = tr.e[a] or {}, tr.e[b] or {}
  tr.e[a], tr.e[b] = ea, eb
  for _, n in ipairs(ea) do if n == b then return end end
  ea[#ea + 1] = b
  eb[#eb + 1] = a
end

local function addNode(tr, inst, x, y)
  if #tr.x >= T.MAX_NODES then return nil end
  local i = #tr.x + 1
  tr.x[i], tr.y[i], tr.e[i] = math.floor(x * 10 + 0.5) / 10, math.floor(y * 10 + 0.5) / 10, {}
  local g = grids[inst]
  if g and g.tr == tr and g.n == i - 1 then
    local k = key(math.floor(tr.x[i] / T.CELL), math.floor(tr.y[i] / T.CELL))
    g.cells[k] = g.cells[k] or {}
    table.insert(g.cells[k], i)
    g.n = i
  end
  return i
end

-- Called about once a second with where you are (nil when on a flight, in an instance,
-- dead...). state is the caller's own table (not saved). Returns true when it learned something.
function T.Record(db, state, p)
  if not (db and state) then return false end
  if not (p and p.wx and p.inst) then state.node, state.inst, state.last = nil, nil, nil return false end
  local last = state.last
  state.last = p
  if not last or last.inst ~= p.inst or dist(last.wx, last.wy, p.wx, p.wy) > T.JUMP then
    state.node, state.inst = nil, p.inst  -- a new start: don't link across a teleport
  end
  local tr = trail(db, p.inst, true)
  local near = T.Nearest(db, p.inst, p.wx, p.wy, T.SNAP)
  local cur = state.node and state.inst == p.inst and state.node
  if not cur then
    state.node = near or addNode(tr, p.inst, p.wx, p.wy)
    state.inst = p.inst
    return state.node ~= nil
  end
  if near and near ~= cur then
    link(tr, cur, near)  -- walked onto a trail you know: join them
    state.node = near
    caches[p.inst] = nil
    return true
  end
  if dist(tr.x[cur], tr.y[cur], p.wx, p.wy) < T.STEP then return false end
  local new = near or addNode(tr, p.inst, p.wx, p.wy)
  if not new then return false end
  link(tr, cur, new)
  state.node = new
  caches[p.inst] = nil
  return true
end

-- a tiny binary heap for A*
local function push(h, f, i)
  h[#h + 1] = { f, i }
  local c = #h
  while c > 1 do
    local p = math.floor(c / 2)
    if h[p][1] <= h[c][1] then break end
    h[p], h[c] = h[c], h[p]
    c = p
  end
end
local function pop(h)
  local top = h[1]
  local last = table.remove(h)
  if #h > 0 then
    h[1] = last
    local c = 1
    while true do
      local l, r, m = c * 2, c * 2 + 1, c
      if h[l] and h[l][1] < h[m][1] then m = l end
      if h[r] and h[r][1] < h[m][1] then m = r end
      if m == c then break end
      h[m], h[c] = h[c], h[m]
      c = m
    end
  end
  return top[2]
end

local function search(tr, s, t)
  local gx, gy = tr.x[t], tr.y[t]
  local g, from, closed, h, n = { [s] = 0 }, {}, {}, {}, 0
  push(h, dist(tr.x[s], tr.y[s], gx, gy), s)
  while #h > 0 do
    local i = pop(h)
    if i == t then
      local out = {}
      while i do table.insert(out, 1, i) i = from[i] end
      return out, g[t]
    end
    if not closed[i] then
      closed[i] = true
      n = n + 1
      if n > T.MAX_EXPAND then return nil end
      for _, j in ipairs(tr.e[i] or {}) do
        if not closed[j] then
          local ng = g[i] + dist(tr.x[i], tr.y[i], tr.x[j], tr.y[j])
          if not g[j] or ng < g[j] then
            g[j], from[j] = ng, i
            push(h, ng + dist(tr.x[j], tr.y[j], gx, gy), j)
          end
        end
      end
    end
  end
  return nil
end

-- The way from a to b along walked trails: a list of {wx, wy, inst} between them (not a and
-- b themselves), or nil when the trails don't connect them or the way is a big detour.
function T.Path(db, a, b)
  if not (db and a and b and a.wx and b.wx and a.inst and a.inst == b.inst) then return nil end
  local straight = dist(a.wx, a.wy, b.wx, b.wy)
  if straight < T.MIN_LEG then return nil end
  local tr = trail(db, a.inst)
  if not tr then return nil end
  local s, ds = T.Nearest(db, a.inst, a.wx, a.wy, T.REACH)
  local t, dt = T.Nearest(db, a.inst, b.wx, b.wy, T.REACH)
  if not (s and t) or s == t then return nil end
  caches[a.inst] = caches[a.inst] or {}
  local cache = caches[a.inst]
  local ck = s * 100000 + t
  local hit = cache[ck]
  if hit == nil then
    local nodes, len = search(tr, s, t)
    hit = nodes and { nodes = nodes, len = len } or false
    cache[ck] = hit
  end
  if not hit then return nil end
  if ds + hit.len + dt > straight * T.DETOUR + T.DETOUR_ADD then return nil end
  local out = {}
  for _, i in ipairs(hit.nodes) do out[#out + 1] = { wx = tr.x[i], wy = tr.y[i], inst = a.inst } end
  return out
end

-- how much is known (for /sf and the tests)
function T.Count(db)
  local nodes = 0
  for _, tr in pairs(db or {}) do nodes = nodes + #(tr.x or {}) end
  return nodes
end

function T.Forget(db, inst)
  if not db then return end
  if inst then db[inst] = nil else for k in pairs(db) do db[k] = nil end end
  grids, caches = {}, {}
end

return T

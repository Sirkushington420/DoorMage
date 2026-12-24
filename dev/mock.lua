-- A small fake WoW: one server, several clients, a shared clock.
World = { now = 1000, timers = {}, clients = {}, channel = {}, log = {}, channelNotices = true, whispers = 0, dropped = 0 }

local function after(delay, fn, every) table.insert(World.timers, { at = World.now + delay, fn = fn, every = every }) end
function World.advance(seconds)
  local stop = World.now + seconds
  while true do
    local best
    for i, t in ipairs(World.timers) do if t.at <= stop and (not best or t.at < World.timers[best].at) then best = i end end
    if not best then break end
    local t = table.remove(World.timers, best)
    World.now = math.max(World.now, t.at)
    if t.every then after(t.every, t.fn, t.every) end
    t.fn()
  end
  World.now = stop
  if FRAME_TICK then FRAME_TICK(math.max(0.05, seconds)) FRAME_TICK(0.05) end
end

-- widgets: each kind only has the methods it has in the real client
local M = {}
local function def(names, fn) for m in names:gmatch("%S+") do M[m] = fn end end
local none = function() end
def("SetMovable SetClampedToScreen EnableMouse EnableMouseWheel RegisterForDrag RegisterForClicks StartMoving StopMovingOrSizing SetAutoFocus SetNumeric SetMaxLetters", none)
def("ClearFocus AddMessage SetOwner HighlightText SetPushedTextOffset SetMotionScriptsWhileDisabled SetHitRectInsets SetShadowColor", none)
local POINTS = { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 1, CENTER = 1, RIGHT = 1, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }
function M.SetPoint(w, point, a, b, x, y)
  assert(POINTS[point], "bad anchor " .. tostring(point))
  local rel, relPoint = w.parent, point
  if type(a) == "table" then
    rel = a assert(a ~= w, "anchored to itself")
    if type(b) == "string" then assert(POINTS[b]) relPoint = b else assert(b == nil or type(b) == "number") x, y = b, x end
  elseif type(a) == "number" then x, y = a, b else assert(a == nil, "bad anchor target") end
  w.points = w.points or {}
  for i, p in ipairs(w.points) do if p[1] == point then table.remove(w.points, i) break end end
  table.insert(w.points, { point, rel, relPoint, x or 0, y or 0 })
end
function M.ClearAllPoints(w) w.points = {} end
function M.SetAllPoints(w) w.all = true end
function M.GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function M.SetSize(w, a, b) assert(type(a) == "number" and type(b) == "number") w.w, w.h = a, b end
function M.SetWidth(w, a) assert(type(a) == "number") w.w = a ~= 0 and a or nil end
function M.SetHeight(w, a) assert(type(a) == "number") w.h = a end
function M.GetWidth(w) return w.w or 100 end
function M.GetHeight(w) return w.h or 100 end
function M.GetCenter() return 700, 600 end
function M.GetLeft() return 300 end
function M.GetTop() return 700 end
function M.SetScale(w, v) assert(v > 0) w.scale = v end
function M.GetEffectiveScale() return 1 end
function M.SetAlpha(w, v) assert(v >= 0 and v <= 1) w.alpha = v end
function M.SetFrameStrata(w, v) w.strata = v end
function M.SetFrameLevel(w, v) w.level = v end
function M.GetFrameLevel(w) return w.level or (w.parent and w.parent.kind ~= "UIParent" and w.parent:GetFrameLevel() + 1) or 1 end
function M.SetScript(w, k, f) assert(f == nil or type(f) == "function") w.scripts[k] = f end
function M.IsShown(w) return w.shown end
function M.IsVisible(w) while w do if w.shown == false then return false end w = w.parent end return true end
local function children(w, script) for _, c in ipairs(w.client.widgets or {}) do local p = c.parent while p do if p == w then if c.shown and c.scripts[script] then c.scripts[script](c) end break end p = p.parent end end end
function M.Show(w) if not w.shown then w.shown = true if w.scripts.OnShow then w.scripts.OnShow(w) end end end
function M.Hide(w) if w.shown then w.shown = false if w.scripts.OnHide then w.scripts.OnHide(w) end if w.kind == "Frame" then children(w, "OnHide") end end end
function M.SetShown(w, v) assert(type(v) == "boolean", "SetShown wants a boolean, got " .. type(v)) if v then w:Show() else w:Hide() end end
function M.RegisterEvent(w, e) if e == "NOT_REAL" then error("bad event") end w.client.eventFrames[w] = w.client.eventFrames[w] or {} w.client.eventFrames[w][e] = true end
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
local Widget
local function region(w, kind, layer, sub)
  assert(LAYER[layer or "ARTWORK"], "bad layer") assert(sub == nil or (sub >= -8 and sub <= 7), "sublevel out of range")
  local r = Widget(w.client, kind, w) r.layer, r.sub = LAYER[layer or "ARTWORK"], sub or 0 table.insert(w.client.widgets, r) r.order = #w.client.widgets return r
end
function M.CreateFontString(w, _, layer) return region(w, "FontString", layer) end
function M.CreateTexture(w, _, layer, _, sub) return region(w, "Texture", layer, sub) end
-- pictures
local function channel(...) for i = 1, select("#", ...) do local v = select(i, ...) assert(type(v) == "number" and v >= -0.001 and v <= 1.001, "color out of range: " .. tostring(v)) end end
function M.SetTexture(w, f) assert(type(f) == "string") FILES_USED[f] = true w.file, w.plain = f, nil end
function M.SetTexCoord(w, a, b, c, d) channel(a, b, c, d) w.coord = { a, b, c, d } end
function M.SetVertexColor(w, r, g, b, a) channel(r, g, b, a or 1) w.tint = { r, g, b, a or 1 } end
function M.SetColorTexture(w, r, g, b, a) channel(r, g, b, a or 1) w.plain, w.file = { r, g, b, a or 1 }, nil end
function M.SetBlendMode(w, m) assert(m == "ADD" or m == "BLEND") w.blend = m end
function M.SetRotation(w, r) w.rotation = r end
-- text
MEASURE = MEASURE or function(text, size, weight, width) local n = #text * size * 0.52 return (width and math.min(width, n) or n), size * 1.2 * (width and math.ceil(n / width) or 1) end
FILES_USED = FILES_USED or {}
function M.SetFontObject(w, f) assert(f == "GameFontHighlight") w.font = w.font or { size = 12, weight = "Regular" } end
function M.SetFont(w, f, size, flags) assert(type(size) == "number" and flags) FILES_USED[f] = true w.font = { size = size, weight = f:match("Rubik%-(%a+)%.ttf") } assert(w.font.weight, f) end
function M.SetText(w, t) assert(type(t) == "string" or type(t) == "number", "SetText(" .. type(t) .. ")") if w.kind ~= "FontString" then if w.fs then w.fs.text = tostring(t) end else assert(w.font, "text before font") end w.text = tostring(t) end
function M.GetText(w) return w.text end
function M.SetTextColor(w, r, g, b, a) channel(r, g, b, a or 1) w.tint = { r, g, b, a or 1 } end
function M.SetJustifyH(w, j) assert(j == "LEFT" or j == "CENTER" or j == "RIGHT") w.justify = j end
function M.SetWordWrap(w, v) w.nowrap = not v end
local function plain(t) return ((t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
function M.GetStringWidth(w) return (MEASURE(plain(w.text), w.font.size, w.font.weight, w.w)) end
function M.GetStringHeight(w) return (select(2, MEASURE(plain(w.text), w.font.size, w.font.weight, w.w))) end
-- buttons and boxes
function M.SetFontString(w, f) assert(f.kind == "FontString") w.fs = f end
function M.SetEnabled(w, v) assert(type(v) == "boolean", "SetEnabled wants a boolean, got " .. type(v)) if v ~= w.enabled then w.enabled = v local f = w.scripts[v and "OnEnable" or "OnDisable"] if f then f(w) end end end
function M.IsEnabled(w) return w.enabled end
function M.SetAttribute(w, k, v) assert(not w.client.combat, "SetAttribute in combat") w.attrs[k] = v end
function M.SetTextInsets(w, a) w.inset = a end
function M.SetNumber(w, n) assert(type(n) == "number") w.num = n w.text = tostring(n) if w.scripts.OnTextChanged then w.scripts.OnTextChanged(w) end end
function M.GetNumber(w) return w.num or 0 end
local BASE = "SetPoint ClearAllPoints SetAllPoints GetPoint SetSize SetWidth SetHeight GetWidth GetHeight GetCenter GetLeft GetTop SetAlpha IsShown IsVisible Show Hide SetShown "
local FRAME = BASE .. [[SetMovable SetClampedToScreen EnableMouse EnableMouseWheel RegisterForDrag StartMoving StopMovingOrSizing SetHitRectInsets SetScale GetEffectiveScale
  SetFrameStrata SetFrameLevel GetFrameLevel SetScript RegisterEvent CreateFontString CreateTexture SetAttribute ]]
local HAS = {
  Frame = FRAME, UIParent = FRAME, Minimap = FRAME,
  Button = FRAME .. "RegisterForClicks SetPushedTextOffset SetMotionScriptsWhileDisabled SetFontString SetText GetText SetEnabled IsEnabled ",
  EditBox = FRAME .. "SetAutoFocus SetNumeric SetMaxLetters ClearFocus HighlightText SetTextInsets SetNumber GetNumber SetText GetText SetFontObject SetFont SetTextColor SetEnabled IsEnabled ",
  Texture = BASE .. "SetTexture SetTexCoord SetVertexColor SetColorTexture SetBlendMode SetRotation ",
  FontString = BASE .. "SetFontObject SetFont SetText GetText SetTextColor SetJustifyH SetWordWrap GetStringWidth GetStringHeight SetShadowColor ",
}
local METAS = {}
for kind, list in pairs(HAS) do
  local set = {} for m in list:gmatch("%S+") do set[m] = assert(M[m], "mock lacks " .. m) end
  METAS[kind] = { __index = function(_, k)
    if set[k] then return set[k] end
    if type(k) == "string" and k:match("^[A-Z]") then error(kind .. " has no method " .. k, 2) end
  end }
end
function Widget(client, kind, parent)
  assert(METAS[kind], "unknown frame type " .. tostring(kind))
  return setmetatable({ kind = kind, scripts = {}, attrs = {}, shown = true, enabled = true, events = {}, parent = parent, client = client }, METAS[kind])
end
local function frameTick(seconds) -- what the client does every frame
  for _, c in pairs(World.clients) do
    if c.g and c.widgets then for _, w in ipairs(c.widgets) do if w.scripts.OnUpdate and w:IsVisible() then w.scripts.OnUpdate(w, seconds) end end end
  end
end
FRAME_TICK = frameTick

local LEVELS = {} -- item level requirement not needed
function NewClient(o)
  local c = { first = o.first, last = o.last, class = o.class or "ROGUE", level = o.level or 35, eventFrames = {}, prints = {},
    bags = {}, spells = {}, items = o.items or {}, target = nil, buffs = {}, session = 0, map = o.map or 1, x = o.x or .5, y = o.y or .5, resting = o.resting or false,
    party = {}, faction = o.faction or "Alliance", guild = o.guild, chat = {}, cursor = nil, trade = nil, money = 0 }
  c.full = o.first .. " " .. o.last
  for _, s in ipairs(o.spells or {}) do c.spells[s] = true end
  for i = 1, 5 do c.bags[i - 1] = {} end
  World.clients[c.full:lower()] = c

  function c.fire(event, ...)
    for w, ev in pairs(c.eventFrames) do if ev[event] then w.scripts.OnEvent(w, event, ...) end end
  end
  local function unitOf(u)
    if u == "player" then return c end
    if u == "target" then return c.target end
    if u == "NPC" then return c.trade and c.trade.other end
    local i = tonumber(tostring(u):match("^party(%d)$"))
    local n = 0
    for _, m in ipairs(c.party) do if m ~= c then n = n + 1 if n == i then return m end end end
  end
  local allowNil = { issecretvalue = true, RegionalUniqueNamesEnabled = o.noRegional or nil, DoorMageDB = true, NUM_BAG_SLOTS = true,
    ChatFrameUtil = true, C_SuperTrack = true, SOUNDKIT = true, IsPlayerSpell = true, DoorMageWindow = true, DoorMageBar = true, FlashClientIcon = true, DoorMageMinimapButton = true }
  local g = {}
  local function buildEnv()
  g = {}
  c.g = g
  c.session = c.session + 1
  local session = c.session
  local function after(delay, fn, every) table.insert(World.timers, { at = World.now + delay, every = every, fn = function() if c.session == session then fn() end end }) end
  c.eventFrames, c.widgets, c.filters = {}, {}, {}
  g._G = g
  for _, k in ipairs({ "type", "tostring", "tonumber", "pairs", "ipairs", "next", "select", "setmetatable", "pcall", "math", "table", "error", "assert", "string" }) do g[k] = _G[k] end
  g.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
  g.tinsert = table.insert
  g.UISpecialFrames = {}
  g.UIParent = Widget(c, "UIParent")
  g.Minimap = Widget(c, "Minimap", g.UIParent) g.Minimap:SetSize(180, 180)
  g.GetCursorPosition = function() return 800, 700 end
  g.GetLocale = function() return o.locale or "enUS" end
  g.SlashCmdList = {}
  g.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) table.insert(c.prints, (m:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end }
  g.CreateFrame = function(kind, name, parent, template)
    local w = Widget(c, kind, parent)
    assert(template == nil or template == "SecureActionButtonTemplate", "Blizzard look: " .. tostring(template))
    if name then rawset(g, name, w) end
    table.insert(c.widgets, w) w.order = #c.widgets
    return w
  end
  g.GetTime = function() return World.now end
  g.time = function() return math.floor(World.now) + 1700000000 end
  g.UnitIsAFK = function() return c.afk or false end
  g.IsInInstance = function() return c.instance or false, "none" end
  g.FlashClientIcon = function() c.flashes = (c.flashes or 0) + 1 end
  g.GetChannelList = function() return unpack(c.channels or { 1, "General - Elwynn", false, 2, "Trade (Services)", false, 3, "Trade - City", false }) end
  g.GetBuildInfo = function() return "1.60.1", "71542", "", 16001 end
  g.PlaySound = function() c.sounds = (c.sounds or 0) + 1 end
  g.ERR_TRADE_COMPLETE = "Trade complete."
  g.ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
  g.RegionalUniqueNamesEnabled = not o.noRegional and function() return true end or nil
  g.UnitName = function(u) local t = unitOf(u) if t then return t.first, t.last end end
  g.UnitExists = function(u) return unitOf(u) ~= nil end
  g.UnitClass = function(u) local t = unitOf(u) return t.class, t.class end
  g.UnitFactionGroup = function() return c.faction end
  g.UnitLevel = function(u) return unitOf(u).level end
  g.UnitIsGroupLeader = function() return c.party.leader == c end
  g.IsInGroup = function() return #c.party > 1 end
  g.IsInRaid = function() return c.raid or false end
  g.GetNumGroupMembers = function() return #c.party > 1 and #c.party or 0 end
  g.IsInGuild = function() return c.guild ~= nil end
  g.IsResting = function() return c.resting end
  g.InCombatLockdown = function() return c.combat or false end
  g.CheckInteractDistance = function(u) assert(not c.combat) local t = unitOf(u) assert(t, "no unit " .. tostring(u)) return t.map == c.map and math.abs(t.x - c.x) + math.abs(t.y - c.y) < .01 end
  g.CreateVector2D = function(x, y) return { x = x, y = y } end
  g.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
  g.C_Map = {
    GetBestMapForUnit = function(u) return unitOf(u) and unitOf(u).map end,
    GetPlayerMapPosition = function(_, u) local t = unitOf(u) return { GetXY = function() return t.x, t.y end } end,
    GetMapInfo = function(m) return { name = ({ "Elwynn Forest", "Stormwind City", "Dun Morogh", "Ironforge" })[m] or "Zone" .. m } end,
    GetWorldPosFromMapPos = function(m, v) return m <= 4 and 0 or 1, { x = m * 5000 + v.x * 3000, y = v.y * 2000 } end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(p) c.waypoint = p end,
  }
  g.C_Spell = { GetSpellName = function(id)
    return ({ [10059] = "Portal: Stormwind", [11416] = "Portal: Ironforge", [11419] = "Portal: Darnassus",
      [3561] = "Teleport: Stormwind", [3562] = "Teleport: Ironforge", [3565] = "Teleport: Darnassus",
      [1459] = "Arcane Intellect", [1460] = "Arcane Intellect", [1461] = "Arcane Intellect", [10156] = "Arcane Intellect" })[id] end }
  g.C_SpellBook = { IsSpellKnown = function(id) return c.spells[id] or false end }
  g.C_Item = { GetItemCount = function(id) return c.items[id] or 0 end, GetItemNameByID = function(id) return "Item" .. id end }
  g.C_Timer = { After = function(d, f) after(d, f) end, NewTicker = function(d, f) after(d, f, d) end }
  -- bags, 16 slots each
  g.C_Container = {
    GetContainerNumSlots = function() return 16 end,
    GetContainerItemInfo = function(b, s) local i = c.bags[b][s] return i and { itemID = i.id, stackCount = i.n, isLocked = i.locked or false } end,
    PickupContainerItem = function(b, s) local i = c.bags[b][s] if i and not i.locked then c.cursor = i i.locked = true end end,
  }
  g.CursorHasItem = function() return c.cursor ~= nil end
  g.ClearCursor = function() if c.cursor then c.cursor.locked = nil c.cursor = nil end end
  -- trade
  g.GetTradePlayerItemLink = function(i) local it = c.trade and c.trade.mine[i] return it and "|Hitem:" .. it.id .. "::|h[x]|h" end
  g.GetTradePlayerItemInfo = function(i) local it = c.trade and c.trade.mine[i] if it then return "x", 1, it.n end end
  g.GetTargetTradeMoney = function() return c.trade and c.trade.other.trade.gold or 0 end
  g.ClickTradeButton = function(i) assert(c.trade, "no trade open") assert(i <= 6)
    if c.cursor and not c.trade.mine[i] then c.trade.mine[i] = c.cursor c.cursor = nil c.fire("TRADE_PLAYER_ITEM_CHANGED", i) end end
  g.InitiateTrade = function(u) local t = unitOf(u) assert(t, "trade without unit") if not c.near(t) or t.trade or c.trade then c.redErrors = (c.redErrors or 0) + 1 return end
    c.trade, t.trade = { mine = {}, other = t, gold = 0 }, { mine = {}, other = c, gold = 0 }
    c.fire("TRADE_SHOW") t.fire("TRADE_SHOW") end
  -- group
  local function roster(list) for _, m in ipairs(list) do m.fire("GROUP_ROSTER_UPDATE") end end
  g.C_PartyInfo = {
    InviteUnit = function(name) c.lastInvite = name
      local t = World.clients[name:lower()] assert(t, "invited unknown player: " .. tostring(name))
      if t.refuse or #t.party > 1 then c.failedInvites = (c.failedInvites or 0) + 1 return end
      if #c.party == 0 then c.party = { c, leader = c } end
      assert(c.party.leader == c, "invited without being leader")
      if #c.party >= 5 then c.failedInvites = (c.failedInvites or 0) + 1 return end
      table.insert(c.party, t) t.party = c.party roster(c.party) end,
    LeaveParty = function() local old = c.party for i, m in ipairs(old) do if m == c then table.remove(old, i) break end end
      if old.leader == c then old.leader = old[1] end
      c.party = {} if #old == 1 then old[1].party = {} end roster({ c, unpack(old) }) end,
  }
  -- chat
  local function chanEvent(ev, who, text) for _, m in ipairs(World.channel) do
    if m ~= who then m.fire(ev, text or "", who.full, "", "5. DoorMageNet", "", "", 0, 5, "DoorMageNet") end end end
  g.GetChannelName = function() for _, m in ipairs(World.channel) do if m == c then return 5, "DoorMageNet" end end return 0 end
  g.JoinTemporaryChannel = function(n) assert(not n:find("-")) if World.channelFull then return end table.insert(World.channel, c) if World.channelNotices then chanEvent("CHAT_MSG_CHANNEL_JOIN", c) end end
  g.LeaveChannelByName = function() for i, m in ipairs(World.channel) do if m == c then table.remove(World.channel, i) break end end chanEvent("CHAT_MSG_CHANNEL_LEAVE", c) end
  g.ListChannelByName = function() local n = {} for i, m in ipairs(World.channel) do n[i] = (i == 1 and "*" or "") .. m.full end
    c.fire("CHAT_MSG_CHANNEL_LIST", table.concat(n, ", "), "", "", "5. DoorMageNet", "", "", 0, 5, "DoorMageNet") end
  g.ChatFrame_AddMessageEventFilter = function(e, f) assert(type(f) == "function") c.filters = c.filters or {} c.filters[e] = f end
  g.C_ChatInfo = {
    RegisterAddonMessagePrefix = function(p) assert(#p <= 16) c.prefix = p end,
    SendAddonMessage = function(p, text, chat, target)
      assert(#text <= 255, "message too long")
      if c.lockdown then return 11 end
      if chat == "CHANNEL" then World.dropped = World.dropped + 1 return 0 end -- what live Forever does
      if chat == "GUILD" then for _, m in pairs(World.clients) do if m.guild == c.guild then after(.1, function() m.fire("CHAT_MSG_ADDON", p, text, chat, c.full) end) end end return 0 end
      assert(chat == "WHISPER") World.whispers = World.whispers + 1
      local t = World.clients[target:lower()]
      table.insert(World.log, c.first .. ">" .. target .. " " .. text)
      if not t or t.offline then after(.2, function() c.fire("CHAT_MSG_SYSTEM", ("No player named '%s' is currently playing."):format(target)) end) return 0 end
      after(.1, function() t.fire("CHAT_MSG_ADDON", p, text, chat, o.senderRealm and c.full .. "-CAMWOWEU4" or c.full) end)
      return 0 end,
    SendChatMessage = function(m, chat, _, target) assert(#m <= 255, "chat line too long") assert(chat == "WHISPER" or (chat == "CHANNEL" and type(target) == "number"))
      table.insert(c.chat, target .. ": " .. m) end,
  }
  setmetatable(g, { __index = function(_, k) if allowNil[k] then return nil end error("unknown global: " .. tostring(k), 2) end })
  end
  function c.near(t) return t.map == c.map and math.abs(t.x - c.x) + math.abs(t.y - c.y) < .01 end
  -- what the game does with saved variables: plain data only, written and read back
  local function copy(v, path, seen)
    local t = type(v)
    if t ~= "table" then assert(t == "nil" or t == "string" or t == "number" or t == "boolean", "can't save a " .. t .. " at " .. path) return v end
    assert(not seen[v], "table loop at " .. path) seen[v] = true
    local out = {} for k, x in pairs(v) do out[k] = copy(x, path .. "." .. tostring(k), seen) end
    seen[v] = nil return out
  end
  function c.logout() c.fire("PLAYER_LOGOUT") c.saved = copy(c.g.DoorMageDB, "db", {}) c.session = c.session + 1 c.eventFrames = {}
    for i, m in ipairs(World.channel) do if m == c then table.remove(World.channel, i) break end end end
  function c.reload(seconds) c.logout() World.advance(seconds or 5) c.load(FILES) end
  function c.load(files)
    buildEnv()
    if c.saved then rawset(g, "DoorMageDB", c.saved) end
    c.ns = {}
    local fighting = c.combat c.combat = false
    for _, f in ipairs(files) do local fn = assert(loadstring(f.src, "=" .. f.name)) setfenv(fn, g) fn("DoorMage", c.ns) end
    c.fire("ADDON_LOADED", "DoorMage") c.combat = fighting c.fire("PLAYER_ENTERING_WORLD", true, false)
  end
  -- helpers used by tests
  function c.addStack(id, n) for b = 0, 4 do for s = 1, 16 do if not c.bags[b][s] then c.bags[b][s] = { id = id, n = n or 20 } c.fire("BAG_UPDATE_DELAYED") return end end end end
  function c.press() -- one real click on the big button
    local b = g.DoorMageStepButton
    assert(b.enabled, "button is disabled: " .. tostring(b.text)) assert(g.DoorMageBar.shown, "bar hidden")
    local a = b.attrs
    if a.type == "macro" then
      local who = World.clients[a.macrotext:match("^/targetexact (.+)$"):lower()] if who and c.near(who) then c.target = who end
    elseif a.type == "spell" then c.cast(a.spell, a.unit) elseif a.type == "item" then c.useItem(a.item, a.unit) end
    b.scripts.PostClick(b) World.advance(.2)
  end
  function c.cast(id, unit) assert(c.spells[id], "casting unknown spell " .. tostring(id))
    for _, kind in pairs(c.ns.GOODS) do for _, e in ipairs(kind) do if e.spell == id then c.addStack(e.item) c.conjured = (c.conjured or 0) + 1 end end end
    for _, city in pairs(c.ns.CITIES) do
      if city.portal == id then c.items[17032] = c.items[17032] - 1 end
      if city.teleport == id then c.items[17031] = c.items[17031] - 1 c.map, c.x, c.y = ({ [3561] = 2, [3562] = 4 })[id], .9, .9 end
    end
    for _, rank in ipairs(c.ns.BUFFS) do if rank.spell == id then
      local t = unitOf(unit) if not t or t.map ~= c.map then c.redErrors = (c.redErrors or 0) + 1 return end assert(t.level + 10 >= rank.level, "Target is too low level") t.buffs[#t.buffs + 1] = id end end
    c.lastCast = id c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", id) end
  function c.useItem(item, unit) assert(item == "item:213548") local t = unitOf(unit) assert(t and t.resting and c.resting, "scroll needs both resting")
    c.items[213548] = c.items[213548] - 1 c.map, c.x, c.y = t.map, t.x, t.y c.scrolled = true end
  function c.pay(copper) c.trade.gold = copper c.trade.other.fire("TRADE_MONEY_CHANGED") end
  function c.completeTrade() local t = c.trade.other c.fire("TRADE_ACCEPT_UPDATE", 1, 1) t.fire("TRADE_ACCEPT_UPDATE", 1, 1)
    c.money, t.money = c.money + t.trade.gold - c.trade.gold, t.money + c.trade.gold - t.trade.gold
    for _, p in ipairs({ { c, t }, { t, c } }) do for _, it in pairs(p[1].trade.mine) do
      for b = 0, 4 do for s = 1, 16 do if p[1].bags[b][s] == it then p[1].bags[b][s] = nil end end end p[2].addStack(it.id, it.n) end end
    c.trade, t.trade = nil, nil
    for _, p in ipairs({ c, t }) do if World.closeFirst then p.fire("TRADE_CLOSED") p.fire("UI_INFO_MESSAGE", 1, "Trade complete.") else p.fire("UI_INFO_MESSAGE", 1, "Trade complete.") p.fire("TRADE_CLOSED") end p.fire("BAG_UPDATE_DELAYED") end end
  function c.count(id) local n = 0 for b = 0, 4 do for _, i in pairs(c.bags[b]) do if i.id == id then n = n + i.n end end end return n end
  function c.step() return c.ns.job and c.ns.job.step end
  function c.said(p) for _, m in ipairs(c.prints) do if m:find(p, 1, true) then return true end end return false end
  return c
end

function MakeParty(leader, ...)
  leader.party = { leader, leader = leader }
  for _, m in ipairs({ ... }) do table.insert(leader.party, m) m.party = leader.party end
  for _, m in ipairs(leader.party) do m.fire("GROUP_ROSTER_UPDATE") end
end

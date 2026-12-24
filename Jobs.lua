-- Jobs.lua: the mage side. Duty, requests, the queue, the current delivery and the portal bus.
--
-- A job is one delivery run. It holds "drops": the people who get something.
--   order: drop 1 is the customer who pays; a party order has one drop per member.
--   bus:   every passenger is a drop with an own seat price.
-- ReadState collects what the game shows, NextStep decides, DoStep acts on a click.
local _, ns = ...

ns.onDuty = false
ns.paused = nil    -- reason text while on duty but away
ns.requests = {}   -- open requests, newest last
ns.queue = {}      -- accepted jobs waiting for their turn
ns.job = nil       -- the delivery in progress
ns.trade = { open = false }

local REQUEST_TTL, MAX_REQUESTS, PORTAL_LIFE, INVITE_WAIT, HOLD = 180, 20, 60, 30, 20
local KINDS = { "water", "food" }

---------------------------------------------------------------- duty and the beacon
local watchers = {}          -- [lowercase name] = name of a customer who is looking
local lastBeacon, lastBeaconAt = nil, 0
local holds = {}             -- [lowercase name] = bus seat waiting for the customer's confirm

local function TopRank(kind)
  local list = ns.GOODS[kind]
  for i = #list, 1, -1 do
    if ns.Knows(list[i].spell) then return i end
  end
  return 0
end

local function Ahead() return #ns.queue + (ns.job and 1 or 0) end
local function Minutes(ahead) return math.ceil(ahead * ns.db.stats.avg / 60) end

local function Beacon()
  local cities = {}
  for _, code in ipairs(ns.Cities()) do
    if ns.CanPortal(code) then cities[#cities + 1] = code end
  end
  local fees = ns.db.fees
  return UnitLevel("player"), (ns.MyPosition()), table.concat(cities, ","), TopRank("water"), TopRank("food"),
    ns.BestBuff(100) and 1 or 0, ns.ItemCount(ns.ITEM_SCROLL) > 0 and 1 or 0, ns.db.travels and 1 or 0,
    fees.portal, fees.water, fees.food, fees.buff, Ahead(), Minutes(Ahead()), ns.paused and 1 or 0
end

local function FreeSeats(job)
  local free, now = job.seats - #job.drops, GetTime()
  for key, hold in pairs(holds) do
    if now > hold.expires then holds[key] = nil else free = free - 1 end
  end
  return math.max(0, free)
end

local function BusFields()
  local job = ns.job
  if not job or job.kind ~= "bus" or job.portalAt then return 0, "-", 0, 0, 0, 0 end
  return job.id, job.city, math.max(0, math.floor(job.departs - GetTime())), FreeSeats(job), job.fee, (ns.MyPosition())
end

local function Introduce(name)
  ns.Send(name, "B", Beacon())
  if ns.job and ns.job.kind == "bus" then ns.Send(name, "U", BusFields()) end
end

local function TellWatchers(op, ...)
  for _, name in pairs(watchers) do ns.Send(name, op, ...) end
end

local function BusChanged() TellWatchers("U", BusFields()) end
local function BeaconSoon() lastBeacon, lastBeaconAt = nil, 0 end

function ns.SetDuty(on, quiet)
  if on and not ns.IsMage() then ns.Print("Only mages can go on duty. Everyone can order.") return end
  if on == ns.onDuty then return end
  ns.onDuty = on
  ns.WantNet("duty", on)
  if on then
    ns.SendGuild("B", Beacon())
    if not quiet then ns.Print("You are on duty. You get an alert for every request.") end
    ns.CheckRunes(true)
  else
    TellWatchers("X")
    ns.SendGuild("X")
    for _, r in ipairs(ns.requests) do
      if r.source == "addon" then ns.Send(r.who, "N", r.id, "unavailable") end
    end
    watchers, ns.requests, ns.paused = {}, {}, nil
    ns.Print(Ahead() > 0 and "You are off duty. Accepted orders stay in your queue." or "You are off duty.")
  end
  ns.Fire("REQUESTS")
end

local function Watched(name)
  if not ns.onDuty then return end
  watchers[name:lower()] = name
  Introduce(name)
end
ns.On("PEER_JOINED", Watched)
ns.handlers.Q = Watched
ns.On("PEER_LEFT", function(name)
  if name then watchers[name:lower()] = nil end
end)

---------------------------------------------------------------- pausing by itself
local combatSince

local function PauseReason()
  combatSince = InCombatLockdown() and (combatSince or GetTime()) or nil -- checked, not counted from events: also right after /reload
  if ns.Safe(UnitIsAFK("player")) then return "AFK" end
  if (IsInInstance()) then return "in an instance" end
  if combatSince and GetTime() - combatSince > 20 then return "in combat" end
end

local function CheckPause()
  local reason = PauseReason()
  if reason == ns.paused then return end
  local before = ns.paused
  ns.paused = reason
  if (reason == nil) ~= (before == nil) then
    ns.Print(reason and ("Paused: " .. reason .. ". Customers see you as away.") or "Back on duty.")
    BeaconSoon()
  end
  ns.Fire("REQUESTS")
end

---------------------------------------------------------------- stock
local lastRunes
function ns.CheckRunes(always)
  local portals = false
  for _, code in ipairs(ns.Cities()) do portals = portals or ns.Knows(ns.CITIES[code].portal) end
  local runes = ns.ItemCount(ns.ITEM_RUNE_PORTAL)
  if ns.onDuty and portals and runes < ns.LOW_RUNES and (always or (lastRunes and runes < lastRunes)) then
    ns.Print("Low stock: " .. runes .. " Rune(s) of Portals left. Reagent vendors sell them.")
  end
  lastRunes = runes
end
ns.Event("BAG_UPDATE_DELAYED", function() ns.CheckRunes() ns.Fire("REQUESTS") end)

---------------------------------------------------------------- requests
local ONE = { { mana = true } } -- a chat customer: one person, level not known yet

function ns.CanServe(r)
  if r.city and not ns.CanPortal(r.city) then return false end
  if r.water > 0 and TopRank("water") == 0 then return false end
  if r.food > 0 and TopRank("food") == 0 then return false end
  if r.buff and not ns.BestBuff(100) then return false end
  return true
end

local function RemoveRequest(who, id)
  for i = #ns.requests, 1, -1 do
    local r = ns.requests[i]
    if ns.SameName(r.who, who) and (id == nil or tostring(r.id) == tostring(id)) then
      table.remove(ns.requests, i)
      ns.Fire("REQUESTS")
      return r
    end
  end
end

local function DropFor(job, name)
  for i, drop in ipairs(job and job.drops or {}) do
    if ns.SameName(drop.name, name) then return drop, i end
  end
end

local function Waiting(who) -- already accepted?
  if ns.job and DropFor(ns.job, who) then return true end
  for _, job in ipairs(ns.queue) do if ns.SameName(job.who, who) then return true end end
  return false
end

local function AddRequest(r)
  if Waiting(r.who) then return end
  RemoveRequest(r.who) -- one line per person, newest wins
  r.time = GetTime()
  r.fee = ns.TotalFee(ns.db.fees, r, r.crew)
  ns.requests[#ns.requests + 1] = r
  if #ns.requests > MAX_REQUESTS then table.remove(ns.requests, 1) end
  ns.Alert()
  if not ns.Showing("Work") then
    ns.Toast(ns.Clean(r.who), ns.ShortBasket(r, #r.crew) .. ", " .. ns.Money(r.fee), "Take", function() ns.TakeRequest(r) end)
  end
  ns.Fire("REQUESTS")
end

local function AskForSeat(sender, id, busID, city, level)
  local job = ns.job
  if not job or job.kind ~= "bus" or job.id ~= busID or job.city ~= city or job.portalAt or ns.paused
    or GetTime() >= job.departs or DropFor(job, sender) or FreeSeats(job) <= 0 then
    ns.Send(sender, "N", id, "full")
    return
  end
  holds[sender:lower()] = { id = id, level = level, expires = GetTime() + HOLD }
  ns.Send(sender, "A", id, job.fee, 0, 0, 0, 0)
  BusChanged()
end

ns.handlers.O = function(sender, f)
  local id, crew = ns.ToInt(f[1], 1, 999999), ns.DecodeCrew(f[6])
  if not id or not crew then return end
  local r = {
    who = sender, source = "addon", id = id,
    city = ns.CITIES[f[2]] and f[2] or nil,
    water = ns.ToInt(f[3], 0, ns.MAX_STACKS) or 0,
    food = ns.ToInt(f[4], 0, ns.MAX_STACKS) or 0,
    buff = f[5] == "1" or nil,
    crew = crew,
    map = ns.ToInt(f[7], 0, 100000) or 0,
    resting = f[8] == "1",
    group = ns.ToInt(f[9], 0, 2) or 0,
  }
  if ns.BasketEmpty(r) or r.water + r.food > ns.MAX_STACKS then return end
  local bus = ns.ToInt(f[10], 1, 999999)
  if bus then return AskForSeat(sender, id, bus, r.city, crew[1].level) end
  if ns.paused then
    ns.Send(sender, "N", id, "paused")
  elseif not ns.onDuty or not ns.CanServe(r) or (r.city and r.group == 2) then
    ns.Send(sender, "N", id, "unavailable")
  else
    AddRequest(r)
  end
end

ns.handlers.K = function(sender, f)
  RemoveRequest(sender, f[1])
  local hold = holds[sender:lower()]
  if hold and tostring(hold.id) == f[1] then holds[sender:lower()] = nil BusChanged() end
end

local function ReadChat(text, sender, direct)
  if not ns.onDuty or ns.paused or not ns.db.readChat then return end
  text, sender = ns.Safe(text), ns.NormalizeName(sender)
  if not text or not sender or ns.SameName(sender, ns.Me()) or ns.IsBlocked(sender) then return end
  local r = ns.ParseRequest(text, direct)
  if not r or not ns.CanServe(r) then return end
  r.who, r.source, r.text, r.crew = sender, "chat", ns.Clean(text, 60), ONE
  AddRequest(r)
end
ns.Event("CHAT_MSG_WHISPER", function(text, sender) ReadChat(text, sender, true) end)
for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }) do
  ns.Event(event, function(text, sender) ReadChat(text, sender, false) end)
end

---------------------------------------------------------------- telling customers how it goes
local function Tell(job, drop, code, a, b)
  if drop.source ~= "addon" or drop.told == code then return end
  drop.told = code
  ns.Send(drop.name, "S", drop.id, code, a or 0, b or 0)
end

local function TellQueue()
  for i, job in ipairs(ns.queue) do
    job.drops[1].told = nil -- the number changed, so say it again
    Tell(job, job.drops[1], "QUEUED", i - 1 + (ns.job and 1 or 0), Minutes(i - 1 + (ns.job and 1 or 0)))
  end
end

---------------------------------------------------------------- starting and ending jobs
local function MakeJob(r)
  local job = {
    kind = "order", source = r.source, id = r.id, who = r.who, city = r.city, fee = r.fee,
    group = r.group or 0, travels = ns.db.travels, map = r.map, x = r.x, y = r.y, resting = r.resting,
    drops = {}, people = #r.crew, water = r.water, food = r.food, buff = r.buff,
  }
  for i, c in ipairs(r.crew) do
    job.drops[i] = {
      name = i == 1 and r.who or c.name or r.who, level = c.level,
      water = c.mana and r.water or 0, food = r.food, buff = c.mana and r.buff or nil,
      fee = i == 1 and r.fee or 0, paid = 0,
      source = i == 1 and r.source or "member", id = i == 1 and r.id or nil,
    }
  end
  return job
end

local function Begin(job)
  ns.job = job
  if job then job.started = GetTime() end
  TellQueue()
  BeaconSoon()
  ns.Fire("REQUESTS")
  ns.Fire("JOB")
end

local function Accept(r)
  local job = MakeJob(r)
  if ns.job then
    ns.queue[#ns.queue + 1] = job
    TellQueue()
    BeaconSoon()
    ns.Fire("REQUESTS")
  else
    Begin(job)
  end
end

local function EndJob() Begin(table.remove(ns.queue, 1)) end

local function AddPassenger(who, id, level, source)
  local job = ns.job
  job.drops[#job.drops + 1] = { name = who, id = id, level = level, water = 0, food = 0, fee = job.fee, paid = 0, source = source }
  ns.Print(ns.Clean(who) .. " takes a seat. " .. FreeSeats(job) .. " left.")
  ns.Alert()
  BusChanged()
  ns.Fire("JOB")
end

local function QueueFull()
  if ns.job and #ns.queue >= ns.MAX_QUEUE then ns.Print("Your queue is full. Finish a delivery first.") return true end
end

local function Whisper(who, text) C_ChatInfo.SendChatMessage(text, "WHISPER", nil, who) end

-- Called from a Take button, so the whisper to a chat customer is a real click.
function ns.TakeRequest(r)
  local live = false
  for _, other in ipairs(ns.requests) do live = live or other == r end
  if not live then ns.Print("That request is gone.") return end
  local job = ns.job
  if job and job.kind == "bus" and r.source == "chat" and r.city == job.city and r.water + r.food == 0 and not r.buff
    and not job.portalAt and FreeSeats(job) > 0 then
    RemoveRequest(r.who)
    AddPassenger(r.who, nil, nil, "chat")
    Whisper(r.who, ("Hi! My portal to %s leaves in %s from %s, %s. Sending you an invite now."):format(
      ns.CITIES[job.city].name, ns.Clock(job.departs - GetTime()), ns.Place(ns.MyPosition()), job.fee > 0 and ns.Money(job.fee) or "tips welcome"))
    return
  end
  if QueueFull() then return end
  if not ns.CanServe(r) then ns.Print("You are missing the spell or a Rune of Portals for this one.") return end
  r.fee = ns.TotalFee(ns.db.fees, r, r.crew)
  if r.source == "addon" then
    r.offered = true
    ns.Send(r.who, "A", r.id, r.fee, ns.ItemCount(ns.ITEM_SCROLL) > 0 and 1 or 0, ns.db.travels and 1 or 0, Ahead(), Minutes(Ahead()))
    ns.Fire("REQUESTS")
    return
  end
  local ahead = Ahead()
  RemoveRequest(r.who)
  Accept(r)
  local price = r.fee > 0 and ("for " .. ns.Money(r.fee)) or "for a tip"
  local text = "Hi! I can do " .. ns.DescribeBasket(r) .. " " .. price .. ". "
  if ahead > 0 then
    text = text .. "You are number " .. (ahead + 1) .. ", about " .. Minutes(ahead) .. " min."
  elseif ns.db.travels then
    text = text .. "Sending you an invite now. Where are you?"
  else
    text = text .. "Sending you an invite now. I am at " .. ns.Place(ns.MyPosition()) .. "."
  end
  Whisper(r.who, text)
end

function ns.DropRequest(r)
  RemoveRequest(r.who, r.id)
  if r.source == "addon" then ns.Send(r.who, "N", r.id, "declined") end
end

ns.handlers.M = function(sender, f)
  local index, name = ns.ToInt(f[2], 2, ns.MAX_CREW), ns.NormalizeName(f[3])
  for _, r in ipairs(ns.requests) do
    if ns.SameName(r.who, sender) and tostring(r.id) == f[1] and r.offered and index and name and r.crew[index] then
      r.crew[index].name = name
    end
  end
end

ns.handlers.C = function(sender, f)
  local fee = ns.ToInt(f[2], 0, ns.MAX_FEE)
  local hold, bus = holds[sender:lower()], ns.job
  if hold and tostring(hold.id) == f[1] then
    holds[sender:lower()] = nil
    if bus and bus.kind == "bus" and not bus.portalAt and fee == bus.fee and FreeSeats(bus) > 0 then
      AddPassenger(sender, hold.id, hold.level, "addon")
    else
      ns.Send(sender, "N", f[1], "full")
    end
    return
  end
  local found
  for _, r in ipairs(ns.requests) do
    if ns.SameName(r.who, sender) and tostring(r.id) == f[1] and r.offered then found = r end
  end
  if not found or fee ~= found.fee or not ns.onDuty or (ns.job and #ns.queue >= ns.MAX_QUEUE) then
    -- A repeated confirm of a job that is already running needs no answer.
    if not Waiting(sender) then ns.Send(sender, "N", f[1], "busy") end
    return
  end
  RemoveRequest(sender, f[1])
  found.map = ns.ToInt(f[3], 0, 100000) or 0
  found.x, found.y = ns.ToShare(f[4]), ns.ToShare(f[5])
  found.resting = f[6] == "1"
  found.group = ns.ToInt(f[7], 0, 2) or 0
  Accept(found)
  ns.Print(ns.Clean(sender) .. " confirmed: " .. ns.DescribeBasket(found, #found.crew) .. " for " .. ns.Money(found.fee) .. ".")
end

ns.handlers.P = function(sender, f)
  local jobs = { ns.job }
  for _, job in ipairs(ns.queue) do jobs[#jobs + 1] = job end
  for _, job in ipairs(jobs) do
    local drop = DropFor(job, sender)
    if drop and tostring(drop.id) == f[1] then
      -- A bus passenger has an own position; an order has one meeting point.
      local target = job.kind == "bus" and drop or job
      target.map = ns.ToInt(f[2], 0, 100000) or target.map
      target.x, target.y = ns.ToShare(f[3]), ns.ToShare(f[4])
      target.resting = f[5] == "1"
    end
  end
end

---------------------------------------------------------------- portal bus
function ns.PostBus(city)
  if not ns.onDuty then ns.Print("Go on duty first.") return end
  if ns.job then ns.Print("Finish your current delivery first.") return end
  if IsInGroup() then ns.Print("Leave your group first. The passengers need the spots.") return end
  if not ns.CanPortal(city) then ns.Print("You need the " .. ns.CITIES[city].name .. " portal spell and a Rune of Portals.") return end
  holds = {}
  Begin({ kind = "bus", id = math.random(100000, 999999), city = city, fee = ns.db.fees.seat, seats = ns.BUS_SEATS,
    departs = GetTime() + ns.db.busMinutes * 60, drops = {}, water = 0, food = 0 })
  BusChanged()
  ns.Print(("Bus to %s posted: %d seats at %s, leaves in %d min. Stay where you are."):format(
    ns.CITIES[city].name, ns.BUS_SEATS, ns.Money(ns.db.fees.seat), ns.db.busMinutes))
end

---------------------------------------------------------------- bags and the trade window
local function EachStack(itemID, fn)
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and ns.Safe(info.itemID) == itemID and info.stackCount >= ns.STACK then
        if fn(bag, slot, info) then return end
      end
    end
  end
end

local function StacksInBags(itemID, unlockedOnly)
  local count = 0
  EachStack(itemID, function(_, _, info)
    if not (unlockedOnly and info.isLocked) then count = count + 1 end
  end)
  return count
end
ns.StacksInBags = StacksInBags

local function StacksInTrade(itemID)
  local units = 0
  for i = 1, ns.MAX_STACKS do
    local link = ns.Safe(GetTradePlayerItemLink(i))
    if link and tonumber(link:match("item:(%d+)")) == itemID then
      units = units + (ns.Safe((select(3, GetTradePlayerItemInfo(i)))) or 0)
    end
  end
  return math.floor(units / ns.STACK)
end

local function OwesTrade(drop) return drop.water + drop.food > 0 or (drop.fee > 0 and not drop.settled) end
local function IsOpen(drop) return OwesTrade(drop) or (drop.buff and not drop.buffed) or false end

-- The drop behind the open trade window, or nil when it is someone else.
local function TradeDrop(job)
  if not job then return nil end
  local who = ns.trade.partner
  if not who and job.tradeAsked and GetTime() - job.tradeAsked < 60 then who = job.tradeWith end
  local first
  for _, drop in ipairs(job.drops) do
    if who and ns.SameName(drop.name, who) then
      if OwesTrade(drop) then return drop end
      first = first or drop
    end
  end
  return first
end

ns.Event("TRADE_SHOW", function()
  ns.trade = { open = true, partner = ns.UnitFullName("NPC"), money = 0, water = 0, food = 0 }
  ns.Fire("JOB")
end)

-- Remember what was on the table; after the trade closes it can't be read any more.
local function NoteTrade()
  local drop, trade = TradeDrop(ns.job), ns.trade
  if not trade.open then return end
  trade.money = ns.Safe(GetTargetTradeMoney()) or trade.money or 0
  if drop and drop.level then
    for _, kind in ipairs(KINDS) do
      local goods = ns.BestGoods(kind, drop.level)
      trade[kind] = goods and StacksInTrade(goods.item) or 0
    end
  end
  ns.Fire("JOB")
end
for _, event in ipairs({ "TRADE_MONEY_CHANGED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE" }) do
  ns.Event(event, NoteTrade)
end

ns.Event("TRADE_CLOSED", function()
  ns.trade.open = false
  ns.Fire("JOB")
end)

ns.Event("UI_INFO_MESSAGE", function(_, message)
  if ns.Safe(message) ~= ERR_TRADE_COMPLETE then return end
  local trade, drop = ns.trade, TradeDrop(ns.job)
  if not drop or trade.counted then return end
  trade.counted = true
  drop.paid = drop.paid + (trade.money or 0)
  drop.water = math.max(0, drop.water - (trade.water or 0))
  drop.food = math.max(0, drop.food - (trade.food or 0))
  -- You accepted this trade, so the price is settled once the goods are gone.
  if drop.water + drop.food == 0 then drop.settled = true end
  ns.Fire("JOB")
end)

---------------------------------------------------------------- where is the customer
local function TravelInfo(job, drop, s)
  local source = job.kind == "bus" and drop or job
  local map, x, y = source.map, source.x, source.y
  local unit = drop and ns.PartyUnit(drop.name)
  if unit then
    local unitMap = ns.Safe(C_Map.GetBestMapForUnit(unit))
    local pos = unitMap and C_Map.GetPlayerMapPosition(unitMap, unit)
    if pos then
      local px, py = pos:GetXY()
      px, py = ns.Safe(px), ns.Safe(py)
      if px and py and (px > 0 or py > 0) then map, x, y = unitMap, px, py end
    elseif unitMap then
      map, x, y = unitMap, nil, nil
    end
  end
  s.map, s.x, s.y = map, x, y
  local myMap, mx, my = ns.MyPosition()
  s.yards = ns.Yards(myMap, mx, my, map, x, y)
end

-- Known teleport to the city the customer is standing in, if we are elsewhere.
local function TeleportFor(map)
  if not map or map == 0 or ns.ItemCount(ns.ITEM_RUNE_TELEPORT) == 0 then return nil end
  local there, here = ns.MapName(map), ns.MapName((ns.MyPosition()))
  for _, code in ipairs(ns.Cities()) do
    local city = ns.CITIES[code]
    local name = (C_Spell.GetSpellName(city.teleport) or ""):match("[:：]%s*(.+)$") or city.name
    if there:find(name, 1, true) and not here:find(name, 1, true) and ns.Knows(city.teleport) then
      return city.teleport
    end
  end
end

local function IsNear(unit)
  if not unit or InCombatLockdown() then return false end
  return ns.Safe(CheckInteractDistance(unit, 2)) and true or false -- 2 = trade range
end

---------------------------------------------------------------- reading the situation
local function ReadGoods(job, s) -- what still has to be conjured for everyone together
  local wants = {}
  for _, drop in ipairs(job.drops) do
    for _, kind in ipairs(KINDS) do
      local goods = drop[kind] > 0 and drop.level and ns.BestGoods(kind, drop.level)
      if goods then
        local entry
        for _, w in ipairs(wants) do if w.goods == goods then entry = w end end
        if not entry then entry = { goods = goods, kind = kind, n = 0 } wants[#wants + 1] = entry end
        entry.n = entry.n + drop[kind]
      end
    end
  end
  s.toMake = 0
  for _, w in ipairs(wants) do
    local short = w.n - StacksInBags(w.goods.item)
    if short > 0 then
      s.toMake = s.toMake + short
      if not s.make then s.make, s.makeKind = w.goods, w.kind end
    end
  end
end

function ns.ReadState(job)
  local s = { now = GetTime(), runes = ns.ItemCount(ns.ITEM_RUNE_PORTAL), aboard = 0, around = false }
  local myMap = ns.MyPosition()
  local firstOpen, nearOpen, invite
  s.allSettled = true
  for _, drop in ipairs(job.drops) do
    local party = ns.PartyUnit(drop.name)
    local unit = party or ns.FindUnit(drop.name)
    if unit and not drop.level then drop.level = ns.Safe(UnitLevel(unit)) end
    local near = IsNear(unit)
    if party then
      s.aboard = s.aboard + 1
      drop.joined = true
      if near or ns.Safe(C_Map.GetBestMapForUnit(party)) == myMap then s.around = true end
    elseif not invite and s.now < (job.departs or 0) and (not drop.invitedAt or s.now - drop.invitedAt > INVITE_WAIT) then
      invite = drop
    end
    if IsOpen(drop) then
      firstOpen = firstOpen or drop
      if near then nearOpen = nearOpen or drop end
    end
    if drop.fee > 0 and not drop.settled then s.allSettled = false end
  end
  ReadGoods(job, s)

  local trading = ns.trade.open and TradeDrop(job) or nil
  s.tradeOpen = trading ~= nil and OwesTrade(trading)
  if job.kind == "bus" then
    s.drop = s.tradeOpen and trading or invite or nearOpen
    s.invite = invite
    s.full = #job.drops >= job.seats and s.aboard == #job.drops
  else
    s.drop = s.tradeOpen and trading or nearOpen or firstOpen or job.drops[1]
    s.lead = ns.PartyUnit(job.who)
  end
  s.open = firstOpen ~= nil
  s.unit = s.drop and ns.FindUnit(s.drop.name)
  s.near = IsNear(s.unit)

  s.toPlace = 0
  if s.tradeOpen and trading.level then
    for _, kind in ipairs(KINDS) do
      local goods = trading[kind] > 0 and ns.BestGoods(kind, trading.level)
      if goods then
        s.toPlace = s.toPlace + math.max(0, math.min(trading[kind] - StacksInTrade(goods.item), StacksInBags(goods.item, true)))
      end
    end
  end
  if s.drop then
    TravelInfo(job, s.drop, s)
    s.canScroll = ns.PartyUnit(s.drop.name) ~= nil and ns.ItemCount(ns.ITEM_SCROLL) > 0 and IsResting()
      and job.resting ~= false and (s.yards == nil or s.yards > 100)
    s.teleport = TeleportFor(s.map)
  end
  return s
end

---------------------------------------------------------------- the decision: job + state in, step name out
local function AfterPortal(job, s)
  -- They must stay in the group to click it, so don't offer Finish while they are still around.
  if s.now - job.portalAt < PORTAL_LIFE and s.around then return "WAITPORTAL" end
  return "FINISH"
end

local function NextBusStep(job, s)
  if job.portalAt then return AfterPortal(job, s) end
  if s.tradeOpen then return "WAITPAY" end
  if s.invite then return "INVITE" end
  if s.drop and s.near then return "TRADE" end -- s.drop is a passenger here who still has to pay
  if s.now >= job.departs or (s.full and s.allSettled and s.around) then
    if s.aboard == 0 then return "FINISH" end
    return s.runes == 0 and "NORUNE" or "PORTAL"
  end
  return "WAITBUS"
end

function ns.NextStep(job, s)
  if job.kind == "bus" then return NextBusStep(job, s) end
  if job.portalAt then return AfterPortal(job, s) end
  if s.tradeOpen then return s.toPlace > 0 and "FILL" or "WAITPAY" end
  if s.toMake > 0 and not job.noMake then return "CONJURE" end
  if not s.open and not job.city then return "FINISH" end
  if job.group == 0 and not s.lead then return job.wasGrouped and "LOST" or "INVITE" end
  if job.group == 1 and not s.lead then return "WAITINVITE" end
  if not s.near and not s.drop.arrived then
    if not job.travels then return "WAITCOME" end
    if s.canScroll then return "SCROLL" end
    if s.teleport then return "TELEPORT" end
    if not s.unit and s.yards and s.yards < 40 then return "TARGET" end
    return "TRAVEL"
  end
  if not s.unit then return "TARGET" end
  if s.open then return OwesTrade(s.drop) and "TRADE" or "BUFF" end
  return s.runes == 0 and "NORUNE" or "PORTAL"
end

-- Several mage steps look the same to the customer.
local TELL = {
  CONJURE = "CONJURE", INVITE = "INVITE", LOST = "INVITE", WAITINVITE = "INVITEME", WAITCOME = "COME",
  SCROLL = "TRAVEL", TELEPORT = "TRAVEL", TRAVEL = "TRAVEL", TARGET = "TRADE", TRADE = "TRADE", BUFF = "BUFF",
  PORTAL = "PORTAL", WAITPORTAL = "WAITPORTAL",
}

function ns.UpdateJob()
  local job = ns.job
  if not job then return end
  if job.kind == "bus" and not job.portalAt then
    for i = #job.drops, 1, -1 do -- a passenger who left the group gives the seat back
      local drop = job.drops[i]
      -- Names can be blank for a moment after loading, so wait before believing it.
      drop.goneAt = drop.joined and not ns.PartyUnit(drop.name) and (drop.goneAt or GetTime()) or nil
      if drop.goneAt and GetTime() - drop.goneAt > 5 then
        table.remove(job.drops, i)
        if drop.source == "addon" then ns.Send(drop.name, "N", drop.id, "missed") end
        BusChanged()
      end
    end
  end
  local s = ns.ReadState(job)
  if s.lead then job.wasGrouped = true end
  job.state, job.step = s, ns.NextStep(job, s)
  if job.kind == "order" then
    if TELL[job.step] then Tell(job, job.drops[1], TELL[job.step]) end
    return
  end
  for _, drop in ipairs(job.drops) do
    if job.step == "PORTAL" or job.step == "WAITPORTAL" then Tell(job, drop, job.step)
    elseif not ns.PartyUnit(drop.name) then Tell(job, drop, "INVITE")
    else Tell(job, drop, "BOARD") end
  end
end

---------------------------------------------------------------- actions that are plain clicks
local function FillTrade(drop)
  if CursorHasItem() then ClearCursor() end
  local free = {}
  for i = 1, ns.MAX_STACKS do
    if not GetTradePlayerItemLink(i) then free[#free + 1] = i end
  end
  for _, kind in ipairs(KINDS) do
    local goods = drop[kind] > 0 and ns.BestGoods(kind, drop.level)
    if goods then
      local need = drop[kind] - StacksInTrade(goods.item)
      EachStack(goods.item, function(bag, slot, info)
        if need <= 0 or #free == 0 then return true end
        if info.isLocked then return false end
        C_Container.PickupContainerItem(bag, slot)
        ClickTradeButton(table.remove(free, 1))
        if CursorHasItem() then ClearCursor() return true end -- refused: the next click tries again
        need = need - 1
      end)
    end
  end
end

local function OnlyCustomersInGroup(job)
  for i = 1, 4 do
    local unit = "party" .. i
    if UnitExists(unit) and not DropFor(job, ns.UnitFullName(unit)) then return false end
  end
  return true
end

local function FinishJob()
  local job, stats = ns.job, ns.db.stats
  local paid, served = 0, 0
  for _, drop in ipairs(job.drops) do
    paid = paid + drop.paid
    local missed = job.kind == "bus" and not drop.joined
    if drop.source == "addon" then
      if missed then ns.Send(drop.name, "N", drop.id, "missed") else ns.Send(drop.name, "S", drop.id, "DONE") end
    end
    if job.kind == "bus" and not missed then served = served + 1 end
  end
  if job.kind == "order" then
    served = 1
    local took = math.max(30, math.min(1200, GetTime() - job.started))
    stats.avg = math.floor(stats.avg * 0.7 + took * 0.3) -- recent deliveries count most
  end
  stats.orders, stats.copper = stats.orders + served, stats.copper + paid
  ns.Print(("%s done. Earned: %s."):format(job.kind == "bus" and "Bus" or "Delivery", paid > 0 and ns.Money(paid) or "nothing this time"))
  -- Leave when we joined their group for this, or when only customers are in ours.
  if IsInGroup() and (job.group == 1 or OnlyCustomersInGroup(job)) then C_PartyInfo.LeaveParty() end
  EndJob()
  if job.kind == "bus" then BusChanged() end
end

function ns.DoStep()
  local job = ns.job
  if not job or not job.state then return end
  local step, s = job.step, job.state
  if step == "INVITE" or step == "LOST" then
    local name = s.drop.name
    if IsInGroup() and not UnitIsGroupLeader("player") then
      ns.Print("You are in a group you don't lead. Leave it or ask the leader to invite " .. ns.Clean(name) .. ".")
    else
      s.drop.invitedAt, job.wasGrouped = GetTime(), nil
      C_PartyInfo.InviteUnit(name)
    end
  elseif step == "TRAVEL" then
    ns.ShowTheWay(s.map, s.x, s.y)
  elseif step == "TRADE" then
    job.tradeAsked, job.tradeWith = GetTime(), s.drop.name
    InitiateTrade(s.unit)
  elseif step == "FILL" then
    FillTrade(s.drop)
  elseif step == "FINISH" then
    FinishJob()
  end
  ns.Fire("JOB")
end

local function CloseDrop(drop) drop.water, drop.food, drop.settled, drop.buffed = 0, 0, true, true end

-- For when the game does something the addon could not see.
function ns.SkipStep()
  local job = ns.job
  if not job or not job.state then return end
  local step, drop = job.step, job.state.drop
  if step == "CONJURE" then
    job.noMake = true
  elseif step == "TRADE" or step == "FILL" or step == "WAITPAY" then
    drop.water, drop.food, drop.settled = 0, 0, true
  elseif step == "BUFF" then
    drop.buffed = true
  elseif step == "TARGET" then
    CloseDrop(drop)
    job.city = nil
  elseif step == "INVITE" and job.kind == "bus" then
    ns.RemovePassenger(drop)
  elseif step == "INVITE" or step == "LOST" or step == "WAITINVITE" then
    if job.city then ns.Print("Going on without a group. A portal needs one, so it is off this order.") end
    job.group, job.city = 2, nil
  elseif step == "SCROLL" or step == "TELEPORT" or step == "TRAVEL" or step == "WAITCOME" then
    drop.arrived = true
  elseif step == "WAITBUS" then
    job.departs = GetTime()
    BusChanged()
  elseif step == "PORTAL" or step == "NORUNE" then
    job.portalAt = GetTime() - PORTAL_LIFE
  elseif step == "WAITPORTAL" then
    job.portalAt = GetTime() - PORTAL_LIFE
  end
  ns.Fire("JOB")
end

function ns.RemovePassenger(drop)
  local _, i = DropFor(ns.job, drop.name)
  if not i then return end
  table.remove(ns.job.drops, i)
  if drop.source == "addon" then ns.Send(drop.name, "N", drop.id, "missed") end
  BusChanged()
end

function ns.DropJob()
  local job = ns.job
  if not job then return end
  for _, drop in ipairs(job.drops) do
    if drop.source == "addon" then ns.Send(drop.name, "N", drop.id, "cancelled") end
  end
  ns.Print(job.kind == "bus" and "Bus cancelled." or "Delivery to " .. ns.Clean(job.who) .. " dropped.")
  if job.kind == "bus" then job.portalAt = 0 BusChanged() end
  EndJob()
end

function ns.DropQueued(job)
  for i, queued in ipairs(ns.queue) do
    if queued == job then
      table.remove(ns.queue, i)
      if job.source == "addon" then ns.Send(job.who, "N", job.id, "cancelled") end
      TellQueue()
      BeaconSoon()
      ns.Fire("REQUESTS")
      return
    end
  end
end

function ns.OnCustomerCancel(sender, id)
  RemoveRequest(sender, id)
  local hold = holds[sender:lower()]
  if hold and tostring(hold.id) == id then holds[sender:lower()] = nil BusChanged() end
  for i, job in ipairs(ns.queue) do
    if ns.SameName(job.who, sender) and tostring(job.id) == id then
      table.remove(ns.queue, i)
      ns.Print(ns.Clean(sender) .. " cancelled a queued order.")
      TellQueue()
      BeaconSoon()
      ns.Fire("REQUESTS")
      return
    end
  end
  local job = ns.job
  local drop, index = DropFor(job, sender)
  if not drop or tostring(drop.id) ~= id then return end
  if job.kind == "bus" then
    if job.portalAt then return end
    table.remove(job.drops, index)
    ns.Print(ns.Clean(sender) .. " gave the seat back.")
    BusChanged()
    ns.Fire("JOB")
  else
    ns.Alert()
    ns.Print(ns.Clean(sender) .. " cancelled the order.")
    EndJob()
  end
end

ns.Event("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
  local job = ns.job
  spellID = ns.Safe(spellID)
  if ns.Safe(unit) ~= "player" or not job or not spellID then return end
  if job.city and spellID == ns.CITIES[job.city].portal then
    job.portalAt = GetTime()
    if job.kind == "bus" then BusChanged() end
    ns.Fire("JOB")
  elseif job.step == "BUFF" and job.state then
    for _, rank in ipairs(ns.BUFFS) do
      if rank.spell == spellID then job.state.drop.buffed = true ns.Fire("JOB") end
    end
  end
end)

---------------------------------------------------------------- advert in Trade chat
function ns.TradeChannel()
  local list, spare = { GetChannelList() }, nil
  for i = 1, #list, 3 do
    local id, name, disabled = list[i], ns.Safe(list[i + 1]), list[i + 2]
    if type(name) == "string" and not disabled then
      name = name:lower()
      for _, word in ipairs(ns.TRADE_NAMES) do
        if name:find(word, 1, true) == 1 then
          if not name:find("(", 1, true) then return id end -- plain Trade beats "Trade (Services)"
          spare = spare or id
        end
      end
    end
  end
  return spare
end

function ns.AdvertText()
  local fees, parts, cities = ns.db.fees, {}, {}
  for _, code in ipairs(ns.Cities()) do
    if ns.CanPortal(code) then cities[#cities + 1] = ns.CITIES[code].name end
  end
  local function price(fee) return fee > 0 and " " .. ns.Money(fee) or "" end
  if #cities > 0 then parts[#parts + 1] = "portals to " .. table.concat(cities, ", ") .. price(fees.portal) end
  if TopRank("water") > 0 then parts[#parts + 1] = "water" .. price(fees.water) end
  if TopRank("food") > 0 then parts[#parts + 1] = "food" .. price(fees.food) end
  if ns.BestBuff(100) then parts[#parts + 1] = "Arcane Intellect" .. price(fees.buff) end
  return "[DoorMage] Mage on duty: " .. table.concat(parts, ", ") .. ". "
    .. (ns.db.travels and "I come to you. " or "") .. "Whisper me what you need, or order with the DoorMage addon."
end

local lastAdvert = -60
function ns.Advertise() -- from the button only: public chat needs a real click
  local channel = ns.TradeChannel()
  if not ns.onDuty then ns.Print("Go on duty first, so people can order.") return end
  if not channel then ns.Print("Trade chat works in cities only. Join it there and try again.") return end
  if GetTime() - lastAdvert < 60 then ns.Print("Wait " .. math.ceil(60 - (GetTime() - lastAdvert)) .. " seconds before the next advert.") return end
  lastAdvert = GetTime()
  C_ChatInfo.SendChatMessage(ns.AdvertText():sub(1, 255), "CHANNEL", nil, channel)
end

---------------------------------------------------------------- upkeep
local ticks, lastPlace = 0, nil
ns.On("TICK", function()
  ticks = ticks + 1
  local now, job = GetTime(), ns.job
  if job and ticks % 5 == 0 then -- live tracking for the people being served
    local map, x, y = ns.MyPosition()
    local place = ("%d;%.4f;%.4f"):format(map, x, y)
    for _, drop in ipairs(job.drops) do
      if drop.source == "addon" and drop.place ~= place then
        drop.place = place
        ns.Send(drop.name, "W", drop.id, map, ("%.4f"):format(x), ("%.4f"):format(y))
      end
    end
  end
  if not ns.onDuty then return end
  CheckPause()
  for i = #ns.requests, 1, -1 do
    if now - ns.requests[i].time > REQUEST_TTL then
      table.remove(ns.requests, i)
      ns.Fire("REQUESTS")
    end
  end
  -- Tell customers who are looking when something changed, at most every 15 seconds.
  if now - lastBeaconAt >= 15 then
    local text = table.concat({ Beacon() }, ";")
    if text ~= lastBeacon or now - lastBeaconAt > 180 then
      lastBeacon, lastBeaconAt = text, now
      for _, name in pairs(watchers) do Introduce(name) end
    end
  end
end)

---------------------------------------------------------------- surviving /reload
ns.On("SAVE", function(s)
  s.onDuty, s.requests, s.queue, s.job = ns.onDuty, ns.requests, ns.queue, ns.job
  if ns.job then ns.job.state = nil end -- read again after the reload
end)

ns.On("RESTORE", function(s, by)
  ns.requests, ns.queue, ns.job = s.requests or {}, s.queue or {}, s.job
  for _, r in ipairs(ns.requests) do ns.Shift(r, { "time" }, by) end
  local jobs = { ns.job }
  for _, job in ipairs(ns.queue) do jobs[#jobs + 1] = job end
  for _, job in ipairs(jobs) do
    ns.Shift(job, { "started", "departs", "portalAt", "tradeAsked" }, by)
    for _, drop in ipairs(job.drops) do
      ns.Shift(drop, { "invitedAt", "goneAt" }, by)
      drop.told, drop.place = nil, nil -- tell them again; a customer who is gone answers "gone"
    end
  end
  if s.onDuty then ns.SetDuty(true, true) end
  if ns.job then ns.Print("Your delivery is still running.") end
  TellQueue()
  ns.Fire("REQUESTS")
  ns.Fire("JOB")
end)

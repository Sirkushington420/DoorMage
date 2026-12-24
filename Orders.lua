-- Orders.lua: the customer side. Any class.
local _, ns = ...

ns.mages = {}                              -- [lowercase name] = mage on duty
ns.basket = { city = nil, water = 0, food = 0, buff = false, party = false }
ns.order = nil                             -- the one live order

local DIRECT_WAIT, ANY_WAIT, MAX_ASKED, ENOUGH = 60, 120, 15, 12

---------------------------------------------------------------- who is on duty
local function Watch() return ns.db.watch[ns.Me()] end

function ns.WantsMages()
  return ns.windowOpen or ns.order ~= nil or Watch() ~= nil
end

-- The newcomer may be a mage. With enough mages listed there is no need to ask,
-- which keeps traffic flat when many customers are online.
ns.On("PEER_JOINED", function(name)
  if not ns.WantsMages() or ns.mages[name:lower()] then return end
  local known = 0
  for _ in pairs(ns.mages) do known = known + 1 end
  if known < ENOUGH or Watch() or ns.db.favs[name:lower()] then ns.Send(name, "Q") end
end)

ns.On("PEER_LEFT", function(name)
  if not name then return end
  ns.mages[name:lower()] = nil
  ns.Fire("MARKET")
end)

local function CheckWatch(mage)
  local w = Watch()
  if not w or ns.order or not ns.Quote(mage, w) then return end
  ns.SetWatch(nil)
  ns.Alert()
  ns.Print(ns.Clean(mage.name) .. " can do your order: " .. ns.DescribeBasket(w) .. ".")
  ns.Toast(ns.Clean(mage.name) .. " is on duty", ns.ShortBasket(w) .. ", " .. ns.Money((ns.Quote(mage, w))), "Order", function()
    ns.SetBasket(w)
    ns.PlaceOrder(mage.name)
  end)
end

ns.handlers.B = function(sender, f)
  local cities = {}
  for code in (f[3] or ""):gmatch("[^,]+") do
    if ns.CITIES[code] then cities[code] = true end
  end
  local old = ns.mages[sender:lower()]
  local mage = {
    name = sender,
    level = ns.ToInt(f[1], 1, 100) or 1,
    map = ns.ToInt(f[2], 0, 100000) or 0,
    cities = cities,
    water = ns.ToInt(f[4], 0, #ns.GOODS.water) or 0,
    food = ns.ToInt(f[5], 0, #ns.GOODS.food) or 0,
    buff = f[6] == "1",
    scroll = f[7] == "1",
    travels = f[8] == "1",
    fees = {
      portal = ns.ToInt(f[9], 0, ns.MAX_FEE),
      water = ns.ToInt(f[10], 0, ns.MAX_FEE),
      food = ns.ToInt(f[11], 0, ns.MAX_FEE),
      buff = ns.ToInt(f[12], 0, ns.MAX_FEE),
    },
    ahead = ns.ToInt(f[13], 0, 50) or 0,
    minutes = ns.ToInt(f[14], 0, 600) or 0,
    paused = f[15] == "1",
    bus = old and old.bus,
    seen = GetTime(),
  }
  local fees = mage.fees
  if not (fees.portal and fees.water and fees.food and fees.buff) then return end
  ns.mages[sender:lower()] = mage
  CheckWatch(mage)
  ns.Fire("MARKET")
end

ns.handlers.U = function(sender, f)
  local mage = ns.mages[sender:lower()]
  if not mage then return end
  local id, seconds, free, fee = ns.ToInt(f[1], 1, 999999), ns.ToInt(f[3], 0, 900), ns.ToInt(f[4], 0, ns.BUS_SEATS), ns.ToInt(f[5], 0, ns.MAX_FEE)
  if id and seconds and fee and free and free > 0 and ns.CITIES[f[2]] then
    mage.bus = { id = id, city = f[2], leaves = GetTime() + seconds, free = free, fee = fee, map = ns.ToInt(f[6], 0, 100000) or 0 }
  else
    mage.bus = nil
  end
  ns.Fire("MARKET")
end

ns.handlers.X = function(sender)
  ns.mages[sender:lower()] = nil
  ns.Fire("MARKET")
end

---------------------------------------------------------------- choosing a mage
-- Price for this basket, or nil and the reason this mage cannot do it.
function ns.Quote(mage, b, crew)
  if mage.paused then return nil, "is away right now" end
  if b.city and not mage.cities[b.city] then return nil, "has no " .. ns.CITIES[b.city].name .. " portal" end
  if b.water > 0 and mage.water == 0 then return nil, "has no water" end
  if b.food > 0 and mage.food == 0 then return nil, "has no food" end
  if b.buff and not mage.buff then return nil, "has no Arcane Intellect" end
  return ns.TotalFee(mage.fees, b, crew or ns.Crew(b))
end

function ns.ToggleFavourite(name)
  local key = name:lower()
  ns.db.favs[key] = not ns.db.favs[key] or nil
  ns.Fire("MARKET")
end

local function Disliked(name)
  local v = ns.db.votes[name:lower()]
  return v ~= nil and v.bad > v.good
end

-- Able first, disliked last, then favourites, short queue, price, name.
function ns.SortedMages()
  local list, crew = {}, ns.Crew(ns.basket)
  for key, mage in pairs(ns.mages) do
    list[#list + 1] = { mage = mage, fee = (ns.Quote(mage, ns.basket, crew)), fav = ns.db.favs[key] == true, bad = Disliked(key) }
  end
  table.sort(list, function(a, b)
    if (a.fee ~= nil) ~= (b.fee ~= nil) then return a.fee ~= nil end
    if a.bad ~= b.bad then return not a.bad end
    if a.fav ~= b.fav then return a.fav end
    if a.mage.ahead ~= b.mage.ahead then return a.mage.ahead < b.mage.ahead end
    if a.fee ~= b.fee then return (a.fee or 0) < (b.fee or 0) end
    return a.mage.name < b.mage.name
  end)
  return list
end

-- Portal buses that still take people, soonest first.
function ns.Buses()
  local list, now = {}, GetTime()
  for _, mage in pairs(ns.mages) do
    if mage.bus and mage.bus.leaves > now then list[#list + 1] = { mage = mage, bus = mage.bus } end
  end
  table.sort(list, function(a, b)
    if a.bus.leaves ~= b.bus.leaves then return a.bus.leaves < b.bus.leaves end
    return a.mage.name < b.mage.name
  end)
  return list
end

---------------------------------------------------------------- placing an order
local nextOrderAt = 0

function ns.SetBasket(b)
  local city
  for _, code in ipairs(ns.Cities()) do if b.city == code then city = code end end -- never the other faction's city
  ns.basket = { city = city, water = b.water or 0, food = b.food or 0, buff = b.buff and true or false, party = b.party and true or false }
end

local function Send(order)
  local map = ns.MyPosition()
  for _, name in ipairs(order.names) do
    ns.Send(name, "O", order.id, order.city or "-", order.water, order.food, order.buff and 1 or 0, ns.EncodeCrew(order.crew),
      map, IsResting() and 1 or 0, ns.GroupState(), order.bus and order.bus.id or 0, order.asked[name:lower()])
  end
end

local function NewOrder(fields)
  fields.id = math.random(100000, 999999)
  fields.offers, fields.state, fields.created = {}, "OPEN", GetTime()
  ns.order, ns.lastDone = fields, nil
  ns.WantNet("order", true)
  Send(fields)
  ns.Fire("ORDER")
end

local function MayOrder()
  if ns.order then ns.Print("You already have a live order.") return false end
  if GetTime() < nextOrderAt then ns.Print("One moment, then order again.") return false end
  return true
end

-- target = one mage's name, or nil for "whoever answers".
function ns.PlaceOrder(target)
  if not MayOrder() then return end
  local b = ns.basket
  if ns.BasketEmpty(b) then ns.Print("Pick a portal, water, food or Arcane Intellect first.") return end
  if b.city and ns.GroupState() == 2 then
    ns.Print("Your group is full. The mage needs a free spot in it to open a portal for you.")
    return
  end
  local crew = ns.Crew(b)
  local asked, names, quote = {}, {}, 0
  if target then
    local mage = ns.mages[target:lower()]
    if not mage then return end
    local fee, reason = ns.Quote(mage, b, crew)
    if not fee then ns.Print(ns.Clean(mage.name) .. " " .. reason .. ".") return end
    asked[mage.name:lower()], names[1], quote = fee, mage.name, fee
  else
    for _, row in ipairs(ns.SortedMages()) do
      if row.fee and not row.bad and #names < MAX_ASKED then
        asked[row.mage.name:lower()] = row.fee
        names[#names + 1] = row.mage.name
      end
    end
    if #names == 0 then ns.Print("No mage on duty can do this order right now.") return end
  end
  ns.db.usual[ns.Me()] = { city = b.city, water = b.water, food = b.food, buff = b.buff, party = b.party, mage = target }
  NewOrder({ city = b.city, water = b.water, food = b.food, buff = b.buff, crew = crew,
    target = target, asked = asked, names = names, quote = quote })
end

-- Same as last time: the same mage if possible, otherwise anyone.
function ns.OrderUsual()
  local usual = ns.db.usual[ns.Me()]
  if not usual then ns.Print("Order once, then this repeats it.") return end
  if ns.order then ns.Print("You already have a live order.") return end
  ns.SetBasket(usual)
  local mage = usual.mage and ns.mages[usual.mage:lower()]
  ns.PlaceOrder(mage and ns.Quote(mage, ns.basket) and mage.name or nil)
  ns.Fire("ORDER")
end

function ns.TakeSeat(name)
  local mage = ns.mages[name:lower()]
  local bus = mage and mage.bus
  if not bus or not MayOrder() then return end
  if ns.GroupState() > 0 then ns.Print("Leave your group first, so the mage can invite you.") return end
  NewOrder({ city = bus.city, water = 0, food = 0, crew = ns.Crew({}), target = mage.name,
    asked = { [name:lower()] = bus.fee }, names = { mage.name }, quote = bus.fee,
    bus = { id = bus.id, leaves = bus.leaves } })
end

---------------------------------------------------------------- "tell me when a mage can do this"
function ns.SetWatch(b)
  ns.db.watch[ns.Me()] = b and { city = b.city, water = b.water, food = b.food, buff = b.buff } or nil
  ns.WantNet("watch", b ~= nil)
  ns.Fire("ORDER")
end

function ns.ToggleWatch()
  if Watch() then
    ns.SetWatch(nil)
    ns.Print("Alert off.")
  elseif ns.BasketEmpty(ns.basket) then
    ns.Print("Pick what you need first.")
  else
    ns.SetWatch(ns.basket)
    ns.Print("You get an alert when a mage can do: " .. ns.DescribeBasket(ns.basket) .. ".")
    for _, mage in pairs(ns.mages) do CheckWatch(mage) end
  end
end
function ns.IsWatching() return Watch() ~= nil end

---------------------------------------------------------------- ending and confirming
local function CloseOrder(message)
  if message then ns.Print(message) end
  ns.toast.frame:Hide()
  ns.order = nil
  nextOrderAt = GetTime() + 5
  ns.WantNet("order", false)
  ns.Fire("ORDER")
end

function ns.CancelOrder()
  local order = ns.order
  if not order then return end
  if order.mage then
    ns.Send(order.mage, "N", order.id, "cancelled")
  else
    for _, name in ipairs(order.names) do ns.Send(name, "K", order.id) end
  end
  CloseOrder("Order cancelled.")
end

-- The customer agrees to one mage's price. Only now is the position shared.
function ns.ConfirmOffer(name)
  local order = ns.order
  local offer = order and order.state == "OPEN" and order.offers[name:lower()]
  if not offer then return end
  order.state, order.mage, order.fee, order.scroll = "CONFIRMED", offer.name, offer.fee, offer.scroll
  order.step = "WAITING"
  ns.toast.frame:Hide() -- another mage's offer is outdated now
  for i = 2, #order.crew do ns.Send(offer.name, "M", order.id, i, order.crew[i].name) end
  local map, x, y = ns.MyPosition()
  ns.Send(offer.name, "C", order.id, offer.fee, map, ("%.4f"):format(x), ("%.4f"):format(y), IsResting() and 1 or 0, ns.GroupState())
  for _, other in ipairs(order.names) do
    if not ns.SameName(other, offer.name) then ns.Send(other, "K", order.id) end
  end
  ns.Print(ns.Clean(offer.name) .. " took your order. Price: " .. ns.Money(offer.fee) .. ".")
  if offer.scroll and offer.travels and not order.bus and not IsResting() then
    ns.Print("Tip: wait inside an inn or a city. This mage has a scroll that can teleport straight to you there.")
  end
  ns.Fire("ORDER")
end

-- Private: only you see your votes.
function ns.Vote(good)
  local done = ns.lastDone
  if not done then return end
  local key = done.mage:lower()
  local v = ns.db.votes[key] or { good = 0, bad = 0 }
  ns.db.votes[key] = v
  if good then v.good = v.good + 1 else v.bad = v.bad + 1 end
  ns.lastDone = nil
  ns.Print(good and "Noted: good." or "Noted: bad. This mage now goes to the bottom of your list.")
  ns.Fire("ORDER")
end

---------------------------------------------------------------- answers from mages
local function Mine(id) -- order for this id, or nil
  local order = ns.order
  if order and tostring(order.id) == id then return order end
end

local function MineWith(id, sender) -- my confirmed order with this mage
  local order = Mine(id)
  if order and order.mage and ns.SameName(order.mage, sender) then return order end
end

ns.handlers.A = function(sender, f)
  local order = Mine(f[1])
  local fee = ns.ToInt(f[2], 0, ns.MAX_FEE)
  if not fee then return end
  if not order or order.state ~= "OPEN" or not order.asked[sender:lower()] then
    ns.Send(sender, "K", f[1])
    return
  end
  local offer = { name = sender, fee = fee, scroll = f[3] == "1", travels = f[4] == "1",
    ahead = ns.ToInt(f[5], 0, 50) or 0, minutes = ns.ToInt(f[6], 0, 600) or 0 }
  order.offers[sender:lower()] = offer
  -- Same or lower price than shown when ordering from this mage: no second click.
  if order.target and fee <= order.quote then
    ns.ConfirmOffer(sender)
  else
    ns.Alert()
    if not ns.Showing("Order") then
      ns.Toast(ns.Clean(sender), "Offers it for " .. ns.Money(fee) .. (offer.ahead > 0 and ", " .. offer.minutes .. " min wait" or ", free now"),
        "Take", function() ns.ConfirmOffer(sender) end)
    end
    ns.Fire("ORDER")
  end
end

local WHY = { full = "has no seat left", paused = "is away right now", unavailable = "cannot do this order", missed = "left without you" }

ns.handlers.N = function(sender, f)
  local order = Mine(f[1])
  local why = ns.Clean(sender) .. " " .. (WHY[f[2]] or "had to cancel your order") .. "."
  if order and order.mage and ns.SameName(order.mage, sender) then
    ns.Alert()
    CloseOrder(why)
  elseif order and order.state == "OPEN" and order.asked[sender:lower()] then
    order.offers[sender:lower()] = nil
    if order.target then
      CloseOrder(WHY[f[2]] and why or ns.Clean(sender) .. " cannot take it right now.")
    else
      ns.Fire("ORDER")
    end
  else
    ns.OnCustomerCancel(sender, f[1])
  end
end

---------------------------------------------------------------- following the delivery
local function MageDistance(order)
  local map, x, y = ns.MyPosition()
  return ns.Yards(map, x, y, order.mageMap, order.mageX, order.mageY)
end

function ns.Clock(seconds)
  seconds = math.max(0, math.floor(seconds))
  return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local STATUS = {
  WAITING = "Your mage is getting ready.",
  CONJURE = "Your mage is conjuring your order.",
  INVITE = "Accept the group invite.",
  INVITEME = "You are in a group. Invite your mage with the button.",
  TRADE = "Your mage is here. Accept the trade.",
  BUFF = "Arcane Intellect is coming. Stay close.",
  PORTAL = "Opening your portal (10 seconds).",
  WAITPORTAL = "The portal is open. Click it within a minute.",
}
local TOASTED = { INVITEME = true, COME = true, TRADE = true, WAITPORTAL = true, BOARD = true }

function ns.OrderStatus(order)
  local step = order.step
  if step == "QUEUED" then
    return ("%d ahead of you, about %d min."):format(order.ahead or 1, order.minutes or 0)
  elseif step == "TRAVEL" then
    local yards = MageDistance(order)
    if yards then return "On the way: " .. yards .. " yards from you." end
    if order.mageMap then return "On the way, now in " .. ns.MapName(order.mageMap) .. "." end
    return "On the way to you."
  elseif step == "COME" or step == "BOARD" then
    local yards = MageDistance(order)
    local text = order.mageMap and ("Go to " .. ns.Place(order.mageMap, order.mageX, order.mageY) .. (yards and ", " .. yards .. " yards" or "")) or "Go to your mage"
    if step == "BOARD" and order.bus then text = "Seat reserved, leaves in " .. ns.Clock(order.bus.leaves - GetTime()) .. ". " .. text end
    return text .. "."
  end
  return STATUS[step] or ""
end

-- For the window: one big word and one line under it. The big part can be nil.
function ns.OrderHeadline(order)
  local step = order.step
  if step == "QUEUED" then
    return (order.ahead or 1) .. " ahead of you", "About " .. (order.minutes or 0) .. " min. Keep playing, you get an alert."
  elseif step == "TRAVEL" then
    local yards = MageDistance(order)
    local line = "Your mage is on the way to you."
    if order.scroll and not IsResting() then line = "On the way. Rest at an inn and a scroll brings them to you." end
    return yards and yards .. " yards" or order.mageMap and ns.MapName(order.mageMap) or nil, line
  elseif step == "COME" or step == "BOARD" then
    local yards = MageDistance(order)
    local line = order.mageMap and "Go to " .. ns.Place(order.mageMap, order.mageX, order.mageY) .. "." or "Go to your mage."
    if step == "COME" or not order.bus then return yards and yards .. " yards" or nil, line end
    return ns.Clock(order.bus.leaves - GetTime()), "Your seat is reserved. " .. line .. (yards and " " .. yards .. " yards." or "")
  end
  return nil, STATUS[step] or ""
end

-- The one extra button a customer sometimes needs: label and action, or nil.
function ns.OrderAction(order)
  if order.step == "INVITEME" then
    return "Invite mage", function()
      if IsInGroup() and not UnitIsGroupLeader("player") then
        ns.Print("Ask your group leader to invite " .. ns.Clean(order.mage) .. ".")
      else
        C_PartyInfo.InviteUnit(order.mage)
      end
    end
  elseif order.step == "COME" or order.step == "BOARD" then
    return "Show the way", function() ns.ShowTheWay(order.mageMap, order.mageX, order.mageY) end
  end
end

ns.handlers.W = function(sender, f)
  local order = MineWith(f[1], sender)
  local map, x, y = ns.ToInt(f[2], 0, 100000), ns.ToShare(f[3]), ns.ToShare(f[4])
  if not order or not map then return end
  order.mageMap, order.mageX, order.mageY = map, x, y
  ns.Fire("ORDER")
end

ns.handlers.S = function(sender, f)
  local order = MineWith(f[1], sender)
  if not order then
    -- Lost after a long logout or already closed: let the mage stop.
    if not Mine(f[1]) and f[1] and f[1] ~= "" and f[2] ~= "DONE" then ns.Send(sender, "N", f[1], "gone") end
    return
  end
  local step = f[2]
  if step == "DONE" then
    ns.lastDone = { mage = order.mage, at = GetTime() }
    CloseOrder("Order complete. Enjoy!")
  elseif STATUS[step] or step == "QUEUED" or step == "TRAVEL" or step == "COME" or step == "BOARD" then
    order.step = step
    order.ahead, order.minutes = ns.ToInt(f[3], 0, 50), ns.ToInt(f[4], 0, 600)
    if step ~= "CONJURE" and step ~= "BUFF" then ns.Print(ns.OrderStatus(order)) end
    if TOASTED[step] then
      ns.Alert()
      ns.Toast(ns.Clean(order.mage), ns.OrderStatus(order), ns.OrderAction(order))
    end
    ns.Fire("ORDER")
  end
end

ns.Event("TRADE_SHOW", function()
  local order = ns.order
  if not order or not order.mage then return end
  local partner = ns.UnitFullName("NPC")
  if partner and not ns.SameName(partner, order.mage) then return end
  if order.fee > 0 then
    ns.Print("Agreed price: " .. ns.Money(order.fee) .. ". Type it in the trade window yourself.")
  end
end)

---------------------------------------------------------------- upkeep
local ticks, lastPosition = 0, nil
ns.On("TICK", function()
  ticks = ticks + 1
  local order, now = ns.order, GetTime()
  if order and order.state == "OPEN" then
    if now - order.created > (order.target and DIRECT_WAIT or ANY_WAIT) and not next(order.offers) then
      for _, name in ipairs(order.names) do ns.Send(name, "K", order.id) end
      CloseOrder("No answer this time. Try another mage.")
    end
  elseif order and ticks % 5 == 0 then
    local map, x, y = ns.MyPosition()
    local text = ("%d;%d;%.3f;%.3f;%d"):format(order.id, map, x, y, IsResting() and 1 or 0)
    if text ~= lastPosition then
      lastPosition = text
      ns.Send(order.mage, "P", order.id, map, ("%.4f"):format(x), ("%.4f"):format(y), IsResting() and 1 or 0)
    end
  end
  if ns.lastDone and now - ns.lastDone.at > 180 then ns.lastDone = nil ns.Fire("ORDER") end
  if ticks % 30 == 0 then
    for key, mage in pairs(ns.mages) do
      if now - mage.seen > 420 then ns.mages[key] = nil ns.Fire("MARKET") end
    end
  end
end)

ns.On("SAVE", function(s) s.order = ns.order end)
ns.On("RESTORE", function(s, by)
  if not s.order then return end
  ns.order = s.order
  ns.Shift(ns.order, { "created" }, by)
  if ns.order.bus then ns.Shift(ns.order.bus, { "leaves" }, by) end
  ns.WantNet("order", true)
  ns.Print("Your order is still running.")
  ns.Fire("ORDER")
end)
ns.On("STARTED", function() if Watch() then ns.WantNet("watch", true) end end)

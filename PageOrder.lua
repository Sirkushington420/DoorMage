-- PageOrder.lua: what a customer sees. Choosing, then following the delivery.
local _, ns = ...
local UI = ns.UI
local C, Tint = UI.C, UI.Tint

local CITY_ICON = { SW = "castle-turret", IF = "hammer", DAR = "tree-evergreen", ORG = "axe", UC = "skull", TB = "mountains" }
UI.CITY_ICON = CITY_ICON
local DOT = "  |cff71668f·|r  "

---------------------------------------------------------------- choosing
local function BuildStepper(form, kind, icon, label, x)
  local card = UI.Card(form, x, -86, 156, 50)
  local pic = UI.Icon(card, icon, 20, kind == "water" and "blue" or "gold")
  pic:SetPoint("LEFT", 9, 0)
  local name = UI.Text(card, 12, "medium")
  name:SetPoint("TOPLEFT", 34, -11)
  name:SetText(label)
  local unit = UI.Text(card, 10, "regular", "muted")
  unit:SetPoint("TOPLEFT", 34, -27)
  unit:SetText("stacks")
  local function Add(n)
    return function()
      local b = ns.basket
      local value = b[kind] + n
      if value >= 0 and b.water + b.food + n <= ns.MAX_STACKS then b[kind] = value end
      UI.Draw("Order")
    end
  end
  card.plus = UI.IconButton(card, "plus", 22, { kind = "soft", corner = 7, onClick = Add(1), tip = "One stack is 20. Six stacks fit in one order." })
  card.plus:SetPoint("RIGHT", -8, 0)
  card.value = UI.Text(card, 15, "bold")
  card.value:SetPoint("CENTER", card.plus, "LEFT", -12, 0)
  card.minus = UI.IconButton(card, "minus", 22, { kind = "soft", corner = 7, onClick = Add(-1) })
  card.minus:SetPoint("RIGHT", card.plus, "LEFT", -24, 0)
  return card
end

local function BuildForm(page)
  local form = CreateFrame("Frame", nil, page)
  form:SetSize(UI.IW, 226)
  form:SetPoint("TOPLEFT")
  UI.Caption(form, "PORTAL TO", 2, -2)
  form.cities = {}
  for i, code in ipairs(ns.Cities()) do
    local tile = UI.Tile(form, CITY_ICON[code], ns.CITIES[code].name, 156, 44, function()
      ns.basket.city = ns.basket.city ~= code and code or nil
      UI.Draw("Order")
    end)
    tile:SetPoint("TOPLEFT", (i - 1) * 166, -18)
    form.cities[code] = tile
  end
  UI.Caption(form, "BRING ME", 2, -70)
  form.water = BuildStepper(form, "water", "drop", "Water", 0)
  form.food = BuildStepper(form, "food", "bread", "Food", 166)

  local buff = UI.Card(form, 332, -86, 156, 50)
  local pic = UI.Icon(buff, "brain", 20, "lilac")
  pic:SetPoint("LEFT", 12, 0)
  local name = UI.Text(buff, 12, "medium")
  name:SetPoint("TOPLEFT", 39, -11)
  name:SetText("Intellect")
  local unit = UI.Text(buff, 10, "regular", "muted")
  unit:SetPoint("TOPLEFT", 39, -27)
  unit:SetText("1 hour buff")
  form.buff = UI.Switch(buff, "", function(on) ns.basket.buff = on UI.Draw("Order") end)
  form.buff:SetPoint("RIGHT", -10, 0)

  form.party = UI.Switch(form, "For my whole party", function(on) ns.basket.party = on UI.Draw("Order") end,
    "Everyone gets the stacks you picked, in the right rank for their level. Warriors and rogues get no water. You pay for all.")
  form.party:SetPoint("TOPLEFT", 4, -149)
  form.watch = UI.Button(form, { text = "Alert me", icon = "bell", kind = "ghost", w = 94, h = 26, onClick = function() ns.ToggleWatch() UI.Draw("Order") end,
    tip = "Tells you when a mage comes on duty who can do what you picked. You can close this window." })
  form.watch:SetPoint("TOPRIGHT", 0, -145)
  form.usual = UI.Button(form, { text = "My usual", icon = "repeat", kind = "ghost", w = 94, h = 26, onClick = function() ns.OrderUsual() end,
    tip = "Repeats your last order in one click: the same mage if on duty, otherwise it asks everyone." })
  form.usual:SetPoint("RIGHT", form.watch, "LEFT", -4, 0)

  form.go = UI.Button(form, { text = "", kind = "primary", w = UI.IW, h = 38, size = 14, corner = 10, onClick = function() ns.PlaceOrder(nil) end,
    tip = "Sends your order to every mage who can do it. You pick from the answers." })
  form.go:SetPoint("TOPLEFT", 0, -180)
  return form
end

local function DrawForm(form)
  local b, grouped = ns.basket, IsInGroup() and not IsInRaid()
  for code, tile in pairs(form.cities) do tile:Pick(b.city == code) end
  for _, kind in ipairs({ "water", "food" }) do
    form[kind].value:SetText(b[kind])
    local c = C[b[kind] > 0 and "text" or "dim"]
    form[kind].value:SetTextColor(c[1], c[2], c[3])
    form[kind].minus:SetEnabled(b[kind] > 0)
    form[kind].plus:SetEnabled(b.water + b.food < ns.MAX_STACKS)
  end
  if not grouped then b.party = false end
  form.buff:Set(b.buff)
  form.party:SetEnabled(grouped)
  form.party:Set(b.party)
  form.usual:SetEnabled(ns.db.usual[ns.Me()] ~= nil)
  form.watch:Label(ns.IsWatching() and "Alert is on" or "Alert me")
  form.watch:Tone(ns.IsWatching() and "gold" or nil)

  local best
  for _, entry in ipairs(ns.SortedMages()) do
    if entry.fee and not entry.bad and (not best or entry.fee < best) then best = entry.fee end
  end
  local empty = ns.BasketEmpty(b)
  form.go:SetEnabled(not empty and best ~= nil)
  form.go:Label(empty and "Pick what you need" or not best and "No mage can do this right now"
    or "Ask every mage   " .. (best > 0 and "from " .. ns.Money(best) or "for a tip"))
end

---------------------------------------------------------------- the list below the form
-- "water", or "water 25" when this mage's best is below what the customer could use.
local function GoodsShown(kind, top)
  local list, mine, best = ns.GOODS[kind], UnitLevel("player"), 1
  for i, rank in ipairs(list) do if rank.level <= mine then best = i end end
  return top < best and kind .. " " .. list[top].level or kind
end

local function MageDetail(mage)
  local out, cities = {}, {}
  if not mage.travels then out[1] = Tint("gold", ns.MapName(mage.map)) end -- you go there
  for _, code in ipairs(ns.Cities()) do
    if mage.cities[code] then cities[#cities + 1] = code end
  end
  if #cities > 0 then out[#out + 1] = table.concat(cities, " ") end
  if mage.water > 0 then out[#out + 1] = GoodsShown("water", mage.water) end
  if mage.food > 0 then out[#out + 1] = GoodsShown("food", mage.food) end
  if mage.buff then out[#out + 1] = "buff" end
  if mage.travels then out[#out + 1] = Tint("dim", ns.MapName(mage.map)) end
  return table.concat(out, ", ")
end

-- Your own vote colors the name.
local function MageName(name)
  local vote = ns.db.votes[name:lower()]
  if not vote then return ns.Clean(name) end
  return Tint(vote.bad > vote.good and "red" or "cyan", ns.Clean(name))
end

local function MageState(mage)
  if mage.paused then return "   " .. Tint("dim", "away") end
  if mage.ahead > 0 then return "   " .. Tint("gold", mage.minutes .. " min") end
  return "   " .. Tint("blue", "free")
end

local function MarketItems()
  local items, b = {}, ns.basket
  local empty = ns.BasketEmpty(b)
  for _, entry in ipairs(ns.Buses()) do
    local mage, bus = entry.mage, entry.bus
    items[#items + 1] = function(row)
      UI.FillPerson(row, { icon = "bus", tint = "blue",
        top = "Bus to " .. ns.CITIES[bus.city].name .. "   " .. Tint("cyan", ns.Clock(bus.leaves - GetTime())),
        sub = bus.free .. (bus.free == 1 and " seat" or " seats") .. DOT .. ns.Clean(mage.name) .. " in " .. ns.MapName(bus.map),
        price = ns.Money(bus.fee), label = "Seat", enabled = true, onClick = function() ns.TakeSeat(mage.name) end })
    end
  end
  for _, entry in ipairs(ns.SortedMages()) do
    local mage = entry.mage
    items[#items + 1] = function(row)
      UI.FillPerson(row, { icon = not mage.travels and "footprints" or "magic-wand", tint = mage.paused and "dim" or not mage.travels and "gold" or "violet",
        top = MageName(mage.name) .. MageState(mage), sub = MageDetail(mage),
        price = empty and "" or entry.fee and ns.Money(entry.fee) or Tint("dim", "can't"),
        label = "Order", enabled = not empty and entry.fee ~= nil, onClick = function() ns.PlaceOrder(mage.name) end,
        side = { "star", function() ns.ToggleFavourite(mage.name) end, entry.fav and "gold" or "dim", entry.fav and "Remove favourite" or "Make favourite" } })
    end
  end
  return items
end

---------------------------------------------------------------- following an order
local PLAN_AT = { WAITING = 1, QUEUED = 1, CONJURE = 1, INVITE = 2, INVITEME = 2, TRAVEL = 2, COME = 2, BOARD = 2, TRADE = 3, BUFF = 3, PORTAL = 4, WAITPORTAL = 4 }

local function BuildLive(page)
  local live = UI.Card(page, 0, -2, UI.IW, 246, "card", "lineHi")
  live.halo = UI.Picture(live, "radial", 420, 200, "BACKGROUND", 1)
  live.halo:SetPoint("TOP", 0, 40)
  live.halo:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 0.16)
  live.name = UI.Line(live, 16, "bold", "text", 320)
  live.name:SetPoint("TOPLEFT", 18, -16)
  live.what = UI.Line(live, 11, "regular", "muted", 340)
  live.what:SetPoint("TOPLEFT", 18, -38)
  live.price = UI.Text(live, 16, "bold", "gold")
  live.price:SetPoint("TOPRIGHT", -18, -17)
  live.steps = UI.Steps(live, 4, UI.IW - 40)
  live.steps:SetPoint("TOPLEFT", 20, -66)
  live.big = UI.Text(live, 26, "bold", "cyan")
  live.big:SetPoint("TOP", 0, -124)
  live.line = UI.Text(live, 12, "regular", "text")
  live.line:SetPoint("TOP", 0, -158)
  live.line:SetWidth(UI.IW - 60)
  live.line:SetJustifyH("CENTER")
  live.spinner = UI.Spinner(live, 38)
  live.spinner:SetPoint("TOP", 0, -98)
  live.action = UI.Button(live, { text = "", kind = "primary", w = 220, h = 34, size = 13, corner = 10, onClick = function()
    local _, act = nil, nil
    if ns.order and ns.order.mage then _, act = ns.OrderAction(ns.order) end
    if act then act() end
  end })
  live.cancel = UI.Button(live, { text = "Cancel order", kind = "danger", w = 120, h = 34, corner = 10, onClick = function() ns.CancelOrder() end })
  return live
end

local function DrawLive(live, order)
  local step, big, line, label = order.step, nil, nil, nil
  local people = #order.crew
  if order.mage then
    label = ns.OrderAction(order)
    live.name:SetText(MageName(order.mage))
    live.price:SetText(ns.Money(order.fee))
    big, line = ns.OrderHeadline(order)
    local city = order.city and ns.CITIES[order.city]
    local plan = { { "check", "Booked" }, { step == "COME" and "footprints" or step == "BOARD" and "footprints" or "navigation-arrow", (step == "COME" or step == "BOARD") and "Go there" or "On the way" },
      { "handshake", "Trade" }, { city and "spiral" or "package", city and "Portal" or "Done" } }
    live.steps:Go(plan, PLAN_AT[step] or 1)
  else
    live.name:SetText(#order.names == 1 and "Asking " .. ns.Clean(order.names[1]) or "Asking " .. #order.names .. " mages")
    live.price:SetText("")
    line = next(order.offers) and "Pick an answer below." or "Waiting for an answer..."
  end
  live.what:SetText(ns.DescribeBasket(order, people))
  live.steps:SetShown(order.mage ~= nil)
  live.spinner:SetShown(order.mage == nil)
  live.big:SetText(big or "")
  live.line:SetText(line or "")
  live.line:ClearAllPoints()
  live.line:SetPoint("TOP", 0, big and -158 or -136)
  live.action:SetShown(label ~= nil)
  live.cancel:ClearAllPoints()
  if label then
    live.action:Label(label)
    live.action:ClearAllPoints()
    live.action:SetPoint("BOTTOMRIGHT", live, "BOTTOM", 46, 16)
    live.cancel:SetPoint("LEFT", live.action, "RIGHT", 10, 0)
  else
    live.cancel:SetPoint("BOTTOM", 0, 16)
  end
end

local function OfferItems(order)
  local offers, items = {}, {}
  for _, offer in pairs(order.offers) do offers[#offers + 1] = offer end
  table.sort(offers, function(a, b)
    if a.fee ~= b.fee then return a.fee < b.fee end
    return a.name < b.name
  end)
  for i, offer in ipairs(offers) do
    local how = offer.travels and "Comes to you" or Tint("gold", "You go to them")
    if offer.travels and offer.scroll then how = "Can teleport to you if you rest at an inn" end
    items[i] = function(row)
      UI.FillPerson(row, { icon = offer.travels and "magic-wand" or "footprints", tint = offer.travels and "violet" or "gold", top = MageName(offer.name) .. MageState({ ahead = offer.ahead, minutes = offer.minutes }),
        sub = how, price = ns.Money(offer.fee), label = "Take", enabled = true, onClick = function() ns.ConfirmOffer(offer.name) end })
    end
  end
  return items
end

---------------------------------------------------------------- the page
local function Build(page)
  page.form = BuildForm(page)
  page.live = BuildLive(page)
  page.head = UI.Caption(page, "", 2, -232)
  page.refresh = UI.IconButton(page, "arrows-clockwise", 22, { onClick = function() ns.AskAround() end, tip = "Look for mages again" })
  page.refresh:SetPoint("TOPRIGHT", 0, -226)
  page.list = UI.List(page, 0, -252, UI.IW, 4, 48, 6, UI.PersonRow)

  -- After a delivery: a private thumbs up or down.
  page.vote = UI.Card(page, 0, -468, UI.IW, 36, "cardHi", "lineHi")
  page.vote.text = UI.Line(page.vote, 12, "medium", "text", 300)
  page.vote.text:SetPoint("LEFT", 14, 0)
  page.vote.bad = UI.Button(page.vote, { text = "Bad", icon = "thumbs-down", kind = "ghost", w = 66, h = 26, onClick = function() ns.Vote(false) end })
  page.vote.bad:SetPoint("RIGHT", -8, 0)
  page.vote.good = UI.Button(page.vote, { text = "Good", icon = "thumbs-up", iconColor = "cyan", w = 74, h = 26, onClick = function() ns.Vote(true) end })
  page.vote.good:SetPoint("RIGHT", page.vote.bad, "LEFT", -4, 0)
  page.note = UI.Line(page, 10, "regular", "dim", UI.IW)
  page.note:SetPoint("BOTTOMLEFT", 2, 6)
  page.note:SetJustifyH("CENTER")
  page.note:SetText("You pay by hand in the trade window. Only the mage you pick gets your exact position.")
end

local function Draw(page)
  local order = ns.order
  page.form:SetShown(not order)
  page.live:SetShown(order ~= nil)
  local open = order and not order.mage
  local following = order ~= nil and order.mage ~= nil
  page.head:SetShown(not following)
  page.refresh:SetShown(not order)
  page.list:SetShown(not following)
  page.head:ClearAllPoints()
  page.head:SetPoint("TOPLEFT", 2, open and -262 or -232)
  page.list:ClearAllPoints()
  page.list:SetPoint("TOPLEFT", 0, open and -282 or -252)
  if not order then
    DrawForm(page.form)
    local items = MarketItems()
    page.head:SetText("ON DUTY NOW")
    page.list:Fill(items, "No mage on duty found yet. The list fills up by itself.")
  else
    DrawLive(page.live, order)
    if open then
      local items = OfferItems(order)
      page.head:SetText("ANSWERS")
      page.list:Fill(items, "Answers show up here. This can take a minute.")
    end
  end
  local done = not order and ns.lastDone
  page.vote:SetShown(done and true or false)
  page.note:SetShown(not done and not open)
  UI.Fit(following and 248 + 22 or nil)
  if done then page.vote.text:SetText("How was " .. ns.Clean(done.mage) .. "?  " .. Tint("muted", "Only you see this")) end
end

UI.Page("Order", Build, Draw)

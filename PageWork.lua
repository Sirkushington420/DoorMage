-- PageWork.lua: what a mage sees. Duty, stock, portal bus, requests and queue.
local _, ns = ...
local UI = ns.UI
local C, Tint = UI.C, UI.Tint

local STOCK = {
  { "spiral", "lilac", "Runes of Portals. One per portal." },
  { "navigation-arrow", "lilac", "Runes of Teleportation. One per teleport." },
  { "scroll", "cyan", "Scrolls of Liminal Passage. They bring you to a customer who rests at an inn." },
  { "drop", "blue", "Full stacks of water of your own level." },
  { "bread", "gold", "Full stacks of food of your own level." },
}

local function BuildEmpty(page)
  local logo = UI.Picture(page, "logo", 150, 150)
  logo:SetPoint("TOP", 0, -34)
  local head = UI.Text(page, 16, "bold")
  head:SetPoint("TOP", 0, -204)
  head:SetText("This page is for mages")
  local text = UI.Text(page, 12, "regular", "muted")
  text:SetPoint("TOP", 0, -230)
  text:SetWidth(320)
  text:SetJustifyH("CENTER")
  text:SetText("On this character you can order. Log in on a mage to take deliveries, post a portal bus and earn gold.")
end

local function Build(page)
  if not ns.IsMage() then BuildEmpty(page) return end
  local duty = UI.Card(page, 0, -2, UI.IW, 56, "cardHi", "lineHi")
  page.duty = duty
  duty.halo = UI.Picture(duty, "radial", 180, 110, "BACKGROUND", 1)
  duty.halo:SetPoint("CENTER", duty, "LEFT", 34, 0)
  duty.switch = UI.Switch(duty, "", function(on) ns.SetDuty(on) UI.Draw("Work") end)
  duty.switch:SetPoint("LEFT", 16, 0)
  duty.head = UI.Text(duty, 14, "bold")
  duty.head:SetPoint("TOPLEFT", 64, -12)
  duty.sub = UI.Line(duty, 11, "regular", "muted", 250)
  duty.sub:SetPoint("TOPLEFT", 64, -31)
  duty.advert = UI.Button(duty, { text = "Post in Trade", icon = "megaphone", w = 126, h = 30, onClick = function() ns.Advertise() end,
    tip = function() return "Posts this once in Trade chat:\n\n" .. ns.AdvertText() end })
  duty.advert:SetPoint("RIGHT", -12, 0)

  page.stats = {}
  for i, label in ipairs({ "customers", "earned", "per delivery" }) do
    local card = UI.Card(page, (i - 1) * 166, -68, 156, 46)
    card.value = UI.Line(card, 15, "bold", i == 2 and "gold" or "text", 132)
    card.value:SetPoint("TOPLEFT", 14, -8)
    local text = UI.Text(card, 10, "regular", "muted")
    text:SetPoint("TOPLEFT", 14, -28)
    text:SetText(label)
    page.stats[i] = card
  end

  page.stock = {}
  for i, info in ipairs(STOCK) do
    local chip = CreateFrame("Frame", nil, page)
    chip:SetSize(90, 26)
    chip:SetPoint("TOPLEFT", (i - 1) * 99.5, -124)
    UI.Panel(chip, "deep", "line", 13)
    chip.icon = UI.Icon(chip, info[1], 14, info[2])
    chip.icon:SetPoint("CENTER", -14, 0)
    chip.count = UI.Text(chip, 12, "bold")
    chip.count:SetPoint("LEFT", chip.icon, "RIGHT", 8, 0)
    chip:EnableMouse(true)
    chip:SetScript("OnEnter", function(self) UI.Tip(self, info[3]) end)
    chip:SetScript("OnLeave", function(self) UI.Tip(self, nil) end)
    page.stock[i] = chip
  end

  UI.Caption(page, "PORTAL BUS", 2, -164)
  local hint = UI.Text(page, 10, "regular", "dim")
  hint:SetPoint("TOPRIGHT", -2, -164)
  hint:SetText("four seats, one rune, they come to you")
  page.bus = {}
  for i, code in ipairs(ns.Cities()) do
    local tile = UI.Tile(page, UI.CITY_ICON[code], ns.CITIES[code].name, 126, 34, function() ns.PostBus(code) end,
      "Post a bus to " .. ns.CITIES[code].name .. ". Passengers pay by trade and everyone takes the same portal.")
    tile:SetPoint("TOPLEFT", (i - 1) * 132, -180)
    page.bus[code] = tile
  end
  page.busTime = UI.Button(page, { text = "", icon = "clock", kind = "ghost", w = 90, h = 34, tip = "Time until the bus leaves", onClick = function()
    local list, at = ns.BUS_MINUTES, 1
    for i, m in ipairs(list) do if m == ns.db.busMinutes then at = i end end
    ns.db.busMinutes = list[at % #list + 1]
    UI.Draw("Work")
  end })
  page.busTime:SetPoint("TOPRIGHT", 0, -180)

  page.head = UI.Caption(page, "REQUESTS", 2, -232)
  page.list = UI.List(page, 0, -252, UI.IW, 4, 48, 6, UI.PersonRow)
end

local function Items()
  local items = {}
  for i, queued in ipairs(ns.queue) do
    items[#items + 1] = function(row)
      UI.FillPerson(row, { icon = "hourglass", tint = "gold", top = ns.Clean(queued.who) .. "   " .. Tint("gold", "number " .. i),
        sub = ns.ShortBasket(queued, queued.people), price = ns.Money(queued.fee),
        side = { "x", function() ns.DropQueued(queued) end, nil, "Cancel this order. The customer is told." } })
    end
  end
  for _, r in ipairs(ns.requests) do
    items[#items + 1] = function(row)
      local chat = r.source == "chat"
      UI.FillPerson(row, { icon = chat and "chat-circle-dots" or "storefront", tint = chat and "blue" or "violet",
        top = ns.Clean(r.who) .. "   " .. Tint("dim", chat and "chat" or ns.MapName(r.map)),
        sub = ns.ShortBasket(r, #r.crew) .. (r.text and "   " .. Tint("dim", r.text) or ""), price = ns.Money(r.fee),
        label = r.offered and "Offered" or "Take", enabled = not r.offered, onClick = function() ns.TakeRequest(r) end,
        side = { "x", function() ns.DropRequest(r) end, nil, chat and "Hide this request" or "Decline. The customer is told." } })
    end
  end
  return items
end

local function Draw(page)
  if not ns.IsMage() then UI.Fit(340) return end
  UI.Fit(nil)
  local duty, job, stats = page.duty, ns.job, ns.db.stats
  duty.switch:Set(ns.onDuty)
  duty.head:SetText(not ns.onDuty and "Off duty" or ns.paused and "Paused" or "On duty")
  duty.sub:SetText(job and "Delivering. Use the button bar." or not ns.onDuty and "Customers can't see you."
    or ns.paused and "You are " .. ns.paused .. ". It resumes by itself." or "Customers can see and book you.")
  local glow = not ns.onDuty and C.dim or ns.paused and C.gold or C.violet
  duty.halo:SetVertexColor(glow[1], glow[2], glow[3], ns.onDuty and 0.5 or 0.15)
  duty.advert:SetEnabled(ns.onDuty)

  page.stats[1].value:SetText(stats.orders)
  page.stats[2].value:SetText(stats.copper > 0 and ns.Money(stats.copper) or "nothing yet")
  page.stats[3].value:SetText(math.ceil(stats.avg / 60) .. " min")

  local level = UnitLevel("player")
  local water, food = ns.BestGoods("water", level), ns.BestGoods("food", level)
  local counts = { ns.ItemCount(ns.ITEM_RUNE_PORTAL), ns.ItemCount(ns.ITEM_RUNE_TELEPORT), ns.ItemCount(ns.ITEM_SCROLL),
    water and ns.StacksInBags(water.item) or 0, food and ns.StacksInBags(food.item) or 0 }
  for i, chip in ipairs(page.stock) do
    local low = i == 1 and counts[1] < ns.LOW_RUNES
    local c = C[low and "red" or counts[i] == 0 and "dim" or "text"]
    chip.count:SetText(counts[i])
    chip.count:SetTextColor(c[1], c[2], c[3])
    chip.ring:Color(low and C.red or C.line)
  end

  for code, tile in pairs(page.bus) do
    tile:SetEnabled(ns.onDuty and not job and ns.CanPortal(code))
    tile:Pick(job ~= nil and job.kind == "bus" and job.city == code)
  end
  page.busTime:Label("in " .. ns.db.busMinutes .. " min")

  local items = Items()
  page.head:SetText(#ns.queue > 0 and "QUEUE AND REQUESTS" or "REQUESTS")
  page.list:Fill(items, ns.onDuty and "Waiting for requests. You get an alert when one comes in." or "Go on duty to receive requests.")
end

UI.Page("Work", Build, Draw)

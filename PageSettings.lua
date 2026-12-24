-- PageSettings.lua: prices, switches, size.
local _, ns = ...
local UI = ns.UI

local PRICES = {
  { "portal", "Portal", "spiral", "per person" }, { "water", "Water", "drop", "per stack" }, { "food", "Food", "bread", "per stack" },
  { "buff", "Intellect", "brain", "per person" }, { "seat", "Bus seat", "bus", "per person" },
}
local TINT = { portal = "lilac", water = "blue", food = "gold", buff = "lilac", seat = "blue" }

local function BuildPrices(page)
  UI.Caption(page, "YOUR PRICES, IN SILVER", 2, -2)
  local hint = UI.Text(page, 10, "regular", "dim")
  hint:SetPoint("TOPRIGHT", -2, -2)
  hint:SetText("100 silver is 1 gold, 0 means tips")
  for i, price in ipairs(PRICES) do
    local key = price[1]
    local card = UI.Card(page, (i - 1) * 99.5, -18, 90, 104)
    local pic = UI.Icon(card, price[3], 16, TINT[key])
    pic:SetPoint("TOPLEFT", 10, -10)
    local name = UI.Text(card, 11, "medium")
    name:SetPoint("LEFT", pic, "RIGHT", 6, 0)
    name:SetText(price[2])
    local shown = UI.Text(card, 12, "bold", "gold")
    shown:SetPoint("TOP", 0, -66)
    local unit = UI.Text(card, 10, "regular", "muted")
    unit:SetPoint("TOP", 0, -83)
    unit:SetText(price[4])
    local function Show() shown:SetText(ns.Money(ns.db.fees[key])) end
    local box = UI.Input(card, 70, 26, function(self)
      ns.db.fees[key] = math.min(ns.MAX_FEE, self:GetNumber() * 100)
      self:SetNumber(math.floor(ns.db.fees[key] / 100))
      Show()
    end)
    box:SetPoint("TOP", 0, -33)
    box:SetNumber(math.floor(ns.db.fees[key] / 100))
    box:SetScript("OnTextChanged", function(self) shown:SetText(ns.Money(math.min(ns.MAX_FEE, self:GetNumber() * 100))) end)
    Show()
  end
end

local function BuildSwitches(page, top)
  UI.Caption(page, "OPTIONS", 2, -top)
  local list = {
    { "sound", "Alert sound", "For new requests, offers and alerts" },
    { "minimap", "Minimap button", "Left click: window. Right click: duty" },
  }
  if ns.IsMage() then
    table.insert(list, 1, { "travels", "I travel to customers", "Off: they come to you" })
    table.insert(list, 2, { "readChat", "Read chat requests", "Lines like \"LF port to SW\"" })
  end
  page.switches = {}
  for i, option in ipairs(list) do
    local key = option[1]
    local card = UI.Card(page, ((i - 1) % 2) * 249, -(top + 16 + math.floor((i - 1) / 2) * 60), 239, 52)
    local name = UI.Text(card, 12, "medium")
    name:SetPoint("TOPLEFT", 14, -11)
    name:SetText(option[2])
    local text = UI.Text(card, 10, "regular", "muted")
    text:SetPoint("TOPLEFT", 14, -29)
    text:SetText(option[3])
    local switch = UI.Switch(card, "", function(on)
      ns.db[key] = on
      if key == "minimap" then ns.ShowMinimapButton(on) end
    end)
    switch:SetPoint("RIGHT", -14, 0)
    page.switches[key] = switch
  end
  return top + 16 + math.ceil(#list / 2) * 60
end

local function Build(page)
  local top = 2
  if ns.IsMage() then
    BuildPrices(page)
    top = 138
  end
  top = BuildSwitches(page, top) + 8

  UI.Caption(page, "WINDOW", 2, -top)
  local card = UI.Card(page, 0, -(top + 16), UI.IW, 52)
  local name = UI.Text(card, 12, "medium")
  name:SetPoint("LEFT", 14, 0)
  name:SetText("Size")
  local function Resize(by)
    return function()
      ns.SetScale(math.floor((ns.db.scale + by) * 20 + 0.5) / 20)
      UI.Draw("Settings")
    end
  end
  page.smaller = UI.IconButton(card, "minus", 24, { kind = "soft", onClick = Resize(-0.05) })
  page.smaller:SetPoint("LEFT", 60, 0)
  page.size = UI.Text(card, 13, "bold")
  page.size:SetPoint("CENTER", card, "LEFT", 112, 0)
  page.bigger = UI.IconButton(card, "plus", 24, { kind = "soft", onClick = Resize(0.05) })
  page.bigger:SetPoint("LEFT", 140, 0)
  local reset = UI.Button(card, { text = "Reset positions", kind = "ghost", w = 116, h = 28, onClick = function() ns.ResetPositions() UI.Draw("Settings") end })
  reset:SetPoint("RIGHT", -118, 0)
  local test = UI.Button(card, { text = "Self-test", w = 100, h = 28, onClick = function() ns.Diagnose() end, tip = "Prints a check in chat. Send a screenshot of it when something fails." })
  test:SetPoint("RIGHT", -12, 0)

  page.fit = top + 16 + 52 + 124
  local logo = UI.Picture(page, "logo-m", 64, 64)
  logo:SetPoint("BOTTOM", 0, 34)
  logo:SetVertexColor(1, 1, 1, 0.9)
  local version = UI.Text(page, 10, "regular", "dim")
  version:SetPoint("BOTTOM", 0, 14)
  version:SetText("DoorMage " .. ns.VERSION .. "   /door")
end

local function Draw(page)
  UI.Fit(page.fit)
  for key, switch in pairs(page.switches) do switch:Set(ns.db[key]) end
  page.size:SetText(math.floor(ns.db.scale * 100 + 0.5) .. "%")
  page.smaller:SetEnabled(ns.db.scale > 0.7)
  page.bigger:SetEnabled(ns.db.scale < 1.4)
end

UI.Page("Settings", Build, Draw)

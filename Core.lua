-- Core.lua: helpers, names, events, saved settings, slash commands.
local ADDON, ns = ...

---------------------------------------------------------------- output
function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0DoorMage|r " .. tostring(msg))
end

-- Text from other players must never carry WoW escape codes (links, textures).
function ns.Clean(text, max)
  text = tostring(text or ""):gsub("|", ""):gsub("[%c]", "")
  return text:sub(1, max or 80)
end

function ns.Money(copper)
  copper = math.max(0, math.floor(tonumber(copper) or 0))
  if copper == 0 then return "tip" end
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if c > 0 then out[#out + 1] = c .. "c" end
  return table.concat(out, " ")
end

---------------------------------------------------------------- secret values
-- The client can hand addons "secret" values that error when read.
function ns.Safe(value)
  if type(issecretvalue) == "function" and issecretvalue(value) then return nil end
  return value
end

---------------------------------------------------------------- names
-- Forever characters are "First Surname" and unique across the region.
-- UnitName returns the surname where other clients return the realm.
function ns.HasSurnames()
  if ns.surnames == nil then
    if type(RegionalUniqueNamesEnabled) == "function" then
      ns.surnames = RegionalUniqueNamesEnabled() and true or false
    else
      local _, second = UnitName("player")
      ns.surnames = (second ~= nil and second ~= "")
    end
  end
  return ns.surnames
end

-- Any sender or typed name to the one form used as a key and whisper target.
function ns.NormalizeName(name)
  name = ns.Safe(name)
  if type(name) ~= "string" then return nil end
  name = strtrim(name)
  if name == "" then return nil end
  if not ns.HasSurnames() then return name end
  local base, rest = name:match("^([^%-]+)%-(.+)$")
  if not base then return name end
  if base:find(" ", 1, true) then return base end -- "First Last-Realm"
  return base .. " " .. rest:match("^[^%-]+")     -- "First-Last" or "First-Last-Realm"
end

function ns.UnitFullName(unit)
  local first, second = UnitName(unit)
  first, second = ns.Safe(first), ns.Safe(second)
  if not first or first == "" then return nil end
  if not second or second == "" then return first end
  if ns.HasSurnames() then
    if first:find(" ", 1, true) then return first end
    return first .. " " .. second
  end
  return first .. "-" .. second
end

function ns.Me()
  if not ns.me then ns.me = ns.UnitFullName("player") end
  return ns.me
end

function ns.SameName(a, b)
  return a ~= nil and b ~= nil and a:lower() == b:lower()
end

-- Party unit token for a player name, or nil.
function ns.PartyUnit(name)
  if not name or IsInRaid() then return nil end
  for i = 1, 4 do
    local unit = "party" .. i
    if UnitExists(unit) and ns.SameName(ns.UnitFullName(unit), name) then return unit end
  end
end

-- Also finds someone outside the party when they are the current target.
function ns.FindUnit(name)
  local unit = ns.PartyUnit(name)
  if unit then return unit end
  if name and UnitExists("target") and ns.SameName(ns.UnitFullName("target"), name) then return "target" end
end

---------------------------------------------------------------- who an order is for
local NO_MANA = { WARRIOR = true, ROGUE = true }

-- 0 = alone, 1 = party with a free spot, 2 = full party or raid
function ns.GroupState()
  if not IsInGroup() then return 0 end
  if IsInRaid() or GetNumGroupMembers() >= 5 then return 2 end
  return 1
end

-- The people a basket is for. In a party order warriors and rogues get no water.
function ns.Crew(b)
  local level = UnitLevel("player")
  if not b.party or not IsInGroup() or IsInRaid() then
    return { { name = ns.Me(), level = level, mana = true } }
  end
  local crew = {}
  for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
    local name = UnitExists(unit) and ns.UnitFullName(unit)
    if name then
      local _, class = UnitClass(unit)
      local theirs = ns.Safe(UnitLevel(unit))
      crew[#crew + 1] = { name = name, level = theirs and theirs > 0 and theirs or level, mana = not NO_MANA[ns.Safe(class) or ""] }
    end
  end
  return crew
end

function ns.EncodeCrew(crew) -- "36m,38": level, m = uses mana
  local out = {}
  for i, c in ipairs(crew) do out[i] = c.level .. (c.mana and "m" or "") end
  return table.concat(out, ",")
end

function ns.DecodeCrew(text)
  local crew = {}
  for part in (text or ""):gmatch("[^,]+") do
    local level = ns.ToInt(part:match("^(%d+)m?$"), 1, 100)
    if not level or #crew >= ns.MAX_CREW then return nil end
    crew[#crew + 1] = { level = level, mana = part:sub(-1) == "m" }
  end
  if #crew > 0 then return crew end
end

---------------------------------------------------------------- baskets and prices
function ns.BasketEmpty(b)
  return not b.city and b.water == 0 and b.food == 0 and not b.buff
end

function ns.TotalFee(fees, b, crew)
  local mana = 0
  for _, c in ipairs(crew) do if c.mana then mana = mana + 1 end end
  return (b.city and fees.portal or 0) + b.water * mana * fees.water + b.food * #crew * fees.food
    + (b.buff and mana * fees.buff or 0)
end

function ns.DescribeBasket(b, people)
  local out, each = {}, (people or 1) > 1 and " each" or ""
  if b.city then out[#out + 1] = "Portal: " .. ns.CITIES[b.city].name end
  if b.water > 0 then out[#out + 1] = b.water .. "x water" .. each end
  if b.food > 0 then out[#out + 1] = b.food .. "x food" .. each end
  if b.buff then out[#out + 1] = "Arcane Intellect" end
  if each ~= "" then out[#out + 1] = people .. " players" end
  return table.concat(out, ", ")
end

---------------------------------------------------------------- player facts
function ns.IsMage()
  local _, class = UnitClass("player")
  return class == "MAGE"
end

function ns.Cities()
  local faction = UnitFactionGroup("player")
  return ns.CITY_ORDER[faction] or ns.CITY_ORDER.Alliance
end

function ns.Knows(spellID)
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    if C_SpellBook.IsSpellKnown(spellID) then return true end
  end
  if IsPlayerSpell and IsPlayerSpell(spellID) then return true end
  return false
end

function ns.ItemCount(itemID)
  local count = C_Item.GetItemCount(itemID)
  return ns.Safe(count) or 0
end

function ns.CanPortal(code)
  local city = ns.CITIES[code]
  return city ~= nil and ns.Knows(city.portal) and ns.ItemCount(ns.ITEM_RUNE_PORTAL) > 0
end

-- Best rank this mage can conjure that a customer of this level can use.
function ns.BestGoods(kind, level)
  local list, top = ns.GOODS[kind], 0
  for i = #list, 1, -1 do
    if ns.Knows(list[i].spell) then top = i break end
  end
  for i = top, 1, -1 do
    if list[i].level <= (level or 1) then return list[i] end
  end
end

-- Best Arcane Intellect rank this mage knows that a player of this level can take.
function ns.BestBuff(level)
  local list, top = ns.BUFFS, 0
  for i = #list, 1, -1 do
    if ns.Knows(list[i].spell) then top = i break end
  end
  for i = top, 1, -1 do -- like BestGoods: knowing a rank means knowing the lower ones
    if list[i].level <= (level or 1) + ns.BUFF_REACH then return list[i].spell end
  end
end

function ns.MapName(mapID)
  if not mapID or mapID == 0 then return "?" end
  local info = C_Map.GetMapInfo(mapID)
  return info and info.name or "?"
end

function ns.MyPosition()
  local mapID = ns.Safe(C_Map.GetBestMapForUnit("player"))
  if not mapID then return 0, 0, 0 end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return mapID, 0, 0 end
  local x, y = pos:GetXY()
  x, y = ns.Safe(x), ns.Safe(y)
  return mapID, x or 0, y or 0
end

-- Distance in yards, or nil when the two spots are not on the same continent.
function ns.Yards(m1, x1, y1, m2, x2, y2)
  if not (m1 and m2 and x1 and x2 and y1 and y2) or m1 == 0 or m2 == 0 then return nil end
  if (x1 == 0 and y1 == 0) or (x2 == 0 and y2 == 0) then return nil end
  local c1, p1 = C_Map.GetWorldPosFromMapPos(m1, CreateVector2D(x1, y1))
  local c2, p2 = C_Map.GetWorldPosFromMapPos(m2, CreateVector2D(x2, y2))
  if c1 and c1 == c2 and p1 and p2 then
    return math.floor(math.sqrt((p1.x - p2.x) ^ 2 + (p1.y - p2.y) ^ 2) + 0.5)
  end
end

function ns.Place(map, x, y)
  if not map or map == 0 then return "position unknown" end
  if x and y and (x > 0 or y > 0) then return ("%s (%d, %d)"):format(ns.MapName(map), x * 100, y * 100) end
  return ns.MapName(map)
end

function ns.ShowTheWay(map, x, y)
  if not (map and map > 0 and x and y and (x > 0 or y > 0)) then
    ns.Print("No exact position yet. Try again in a moment.")
  elseif C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(map) then
    ns.Print("Go to " .. ns.Place(map, x, y) .. ".")
  else
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
  end
end

-- Same in few words, for rows and the button bar.
function ns.ShortBasket(b, people)
  local out = {}
  if b.city then out[#out + 1] = b.city .. " portal" end
  if b.water > 0 then out[#out + 1] = b.water .. " water" end
  if b.food > 0 then out[#out + 1] = b.food .. " food" end
  if b.buff then out[#out + 1] = "buff" end
  return table.concat(out, ", ") .. ((people or 1) > 1 and ", for " .. people .. " players" or "")
end

---------------------------------------------------------------- number fields from the network
function ns.ToInt(value, low, high)
  value = tonumber(value)
  if not value or value ~= value or value == math.huge or value == -math.huge then return nil end
  value = math.floor(value)
  if value < low or value > high then return nil end
  return value
end

function ns.ToShare(value) -- a map coordinate between 0 and 1
  value = tonumber(value)
  if value and value >= 0 and value <= 1 then return value end
end

---------------------------------------------------------------- internal signals
local listeners = {}
function ns.On(signal, fn)
  listeners[signal] = listeners[signal] or {}
  table.insert(listeners[signal], fn)
end
function ns.Fire(signal, ...)
  for _, fn in ipairs(listeners[signal] or {}) do fn(...) end
end

---------------------------------------------------------------- game events
local frame = CreateFrame("Frame")
local handlers = {}
function ns.Event(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    -- An event missing from this client must not stop the addon from loading.
    local ok = pcall(frame.RegisterEvent, frame, event)
    if not ok then ns.missingEvents = (ns.missingEvents or "") .. " " .. event end
  end
  table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end)

local function FillDefaults(target, defaults)
  for key, value in pairs(defaults) do
    if type(value) == "table" then
      if type(target[key]) ~= "table" then target[key] = {} end
      FillDefaults(target[key], value)
    elseif target[key] == nil then
      target[key] = value
    end
  end
end

ns.Event("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  DoorMageDB = DoorMageDB or {}
  FillDefaults(DoorMageDB, ns.DEFAULTS)
  ns.db = DoorMageDB
  C_ChatInfo.RegisterAddonMessagePrefix(ns.PREFIX)
end)

ns.Event("PLAYER_ENTERING_WORLD", function()
  if ns.started then return end
  ns.started = true
  ns.RestoreSession()
  ns.Fire("STARTED")
  -- Wait so General and Trade get their channel numbers first.
  C_Timer.After(10, function() ns.netReady = true ns.UpdateNet() end)
  C_Timer.NewTicker(1, function() ns.Fire("TICK") end)
end)

---------------------------------------------------------------- surviving /reload
function ns.SaveSession()
  if not ns.db or not ns.Me() then return end
  local s = { at = time(), clock = GetTime() }
  ns.Fire("SAVE", s)
  ns.db.sessions[ns.Me()] = s
end
ns.Event("PLAYER_LOGOUT", function() ns.SaveSession() end)

function ns.RestoreSession()
  local s = ns.db.sessions[ns.Me()]
  ns.db.sessions[ns.Me()] = nil
  if not s or time() - s.at > 600 then return end -- older than ten minutes: start clean
  -- GetTime can restart, so saved times are moved onto the current clock.
  ns.Fire("RESTORE", s, GetTime() - (s.clock + (time() - s.at)))
end

function ns.Shift(entry, keys, by)
  for _, key in ipairs(keys) do
    if entry[key] then entry[key] = entry[key] + by end
  end
end

---------------------------------------------------------------- slash commands
function ns.Diagnose()
  ns.Print("Self-test, version " .. ns.VERSION)
  local function line(label, value) ns.Print("  " .. label .. ": " .. tostring(value)) end
  line("Interface", (select(4, GetBuildInfo())))
  line("My name", ns.Me())
  line("Surnames", ns.HasSurnames())
  line("Channel number", ns.ChannelIndex() or "not joined")
  line("Joins / member lists / messages seen", ns.seen.joins .. " / " .. ns.seen.lists .. " / " .. ns.seen.messages)
  line("Last send result (0 is good)", ns.lastSend or "nothing sent yet")
  line("Missing events", ns.missingEvents or "none")
  for _, name in ipairs({ "InitiateTrade", "ClickTradeButton", "GetTargetTradeMoney",
    "GetTradePlayerItemInfo", "CheckInteractDistance", "IsResting" }) do
    if type(_G[name]) ~= "function" then line("Missing function", name) end
  end
  if not (C_PartyInfo and C_PartyInfo.InviteUnit) then line("Missing function", "InviteUnit") end
  if not (C_Container and C_Container.PickupContainerItem) then line("Missing function", "PickupContainerItem") end
  if ns.IsMage() then
    for _, code in ipairs(ns.Cities()) do
      local city = ns.CITIES[code]
      line("Portal " .. city.name, (C_Spell.GetSpellName(city.portal) or "wrong ID") ..
        (ns.Knows(city.portal) and " (known)" or " (not learned)"))
    end
    local level = UnitLevel("player")
    for kind in pairs(ns.GOODS) do
      local best = ns.BestGoods(kind, level)
      line("Best " .. kind, best and (C_Item.GetItemNameByID(best.item) or best.item) or "none")
    end
    local buff = ns.BestBuff(level)
    line("Intellect buff", buff and (C_Spell.GetSpellName(buff) or "wrong ID") or "not learned")
    line("Trade channel", ns.TradeChannel() or "not in Trade right now")
    line("Runes of Portals", ns.ItemCount(ns.ITEM_RUNE_PORTAL))
    line("Liminal scrolls", ns.ItemCount(ns.ITEM_SCROLL))
  end
end

SLASH_DOORMAGE1 = "/doormage"
SLASH_DOORMAGE2 = "/door"
SlashCmdList["DOORMAGE"] = function(msg)
  local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "" then
    ns.ToggleWindow()
  elseif cmd == "test" then
    ns.Diagnose()
  elseif cmd == "duty" then
    ns.SetDuty(not ns.onDuty)
  elseif cmd == "chat" then
    ns.db.readChat = not ns.db.readChat
    ns.Print("Reading chat requests: " .. (ns.db.readChat and "on" or "off"))
  elseif cmd == "sound" then
    ns.db.sound = not ns.db.sound
    ns.Print("Alert sound: " .. (ns.db.sound and "on" or "off"))
  elseif cmd == "usual" then
    ns.OrderUsual()
  elseif cmd == "block" and rest ~= "" then
    local name = ns.NormalizeName(rest)
    ns.db.blocked[name:lower()] = true
    ns.Print("Blocked " .. ns.Clean(name))
  elseif cmd == "unblock" and rest ~= "" then
    local name = ns.NormalizeName(rest)
    ns.db.blocked[name:lower()] = nil
    ns.Print("Unblocked " .. ns.Clean(name))
  else
    ns.Print("/door opens the window. Also: usual, duty, sound, chat, test, block Name, unblock Name")
  end
end

function ns.IsBlocked(name)
  return name ~= nil and ns.db.blocked[name:lower()] == true
end

function DoorMage_OnCompartmentClick() ns.ToggleWindow() end

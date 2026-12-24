-- Bar.lua: one big button that always does the next step of the delivery.
-- Casting is only possible from a secure button, and a secure button can't
-- change in combat, so the bar hides while you fight.
local _, ns = ...

local UI = ns.UI
local C = UI.C

local bar = CreateFrame("Frame", "DoorMageBar", UIParent)
bar:SetSize(380, 118)
bar:SetPoint("CENTER", 462, -150) -- beside the window, not behind it
bar:SetFrameStrata("DIALOG")
bar:SetMovable(true)
bar:SetClampedToScreen(true)
bar:EnableMouse(true)
bar:RegisterForDrag("LeftButton")
bar:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
bar:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, relative, x, y = self:GetPoint()
  ns.db.barPoint = { point, relative, x, y }
end)
bar:Hide()

UI.Slice(bar, "glow", "BACKGROUND", -8, 50, 28):Color(0, 0, 0, 0.8)
UI.Slice(bar, "round", "BACKGROUND", -7, 14):Color(C.bg)
UI.Slice(bar, "ring", "BORDER", 0, 14):Color(C.lineHi)
local halo = UI.Picture(bar, "radial", 120, 120, "BACKGROUND", -5)
halo:SetPoint("CENTER", bar, "TOPLEFT", 38, -36)
halo:SetVertexColor(C.violet[1], C.violet[2], C.violet[3], 0.5)
local logo = UI.Picture(bar, "logo-m", 46, 46, "ARTWORK", 1)
logo:SetPoint("TOPLEFT", 14, -12)

local title = UI.Line(bar, 14, "bold", "text", 226)
title:SetPoint("TOPLEFT", 72, -12)
local price = UI.Text(bar, 13, "bold", "gold")
price:SetPoint("TOPRIGHT", -14, -13)
local waiting = UI.Text(bar, 11, "regular", "dim")
waiting:SetPoint("TOPRIGHT", -14, -31)
local basket = UI.Line(bar, 11, "regular", "muted", 224)
basket:SetPoint("TOPLEFT", 72, -30)
local detail = UI.Line(bar, 11, "medium", "cyan", 294)
detail:SetPoint("TOPLEFT", 72, -46)

-- How far the delivery is.
local track = UI.Picture(bar, "round", 352, 2, "ARTWORK", 0)
track:SetPoint("TOPLEFT", 14, -65)
track:SetColorTexture(C.soft[1], C.soft[2], C.soft[3], 1)
local reach = UI.Picture(bar, "primary", 10, 2, "ARTWORK", 1)
reach:SetPoint("TOPLEFT", 14, -65)
reach:SetTexCoord(0.2, 0.8, 0.45, 0.55)

local main = UI.Button(bar, { name = "DoorMageStepButton", template = "SecureActionButtonTemplate", kind = "primary", w = 268, h = 36, size = 14, corner = 10 })
main:SetPoint("BOTTOMLEFT", 14, 12)
main:RegisterForClicks("LeftButtonUp")
main:SetAttribute("useOnKeyDown", false)

local skip = UI.IconButton(bar, "fast-forward", 36, { kind = "soft", corner = 10, iconSize = 16, onClick = function() ns.SkipStep() end,
  tip = "Skip this step if it is already done. For a bus: leave now." })
skip:SetPoint("LEFT", main, "RIGHT", 6, 0)
local drop = UI.IconButton(bar, "x", 36, { kind = "danger", corner = 10, iconSize = 14, onClick = function() ns.DropJob() end,
  tip = "Cancel this delivery. The customer is told." })
drop:SetPoint("LEFT", skip, "RIGHT", 6, 0)

local FAR = { CONJURE = 0.12, INVITE = 0.24, LOST = 0.24, WAITINVITE = 0.24, WAITCOME = 0.4, SCROLL = 0.4, TELEPORT = 0.4, TRAVEL = 0.4, TARGET = 0.5,
  WAITBUS = 0.5, TRADE = 0.58, FILL = 0.66, WAITPAY = 0.72, BUFF = 0.8, NORUNE = 0.86, PORTAL = 0.88, WAITPORTAL = 0.95, FINISH = 1 }

---------------------------------------------------------------- what the button says and does
local function Where(s)
  return ns.Place(s.map, s.x, s.y) .. (s.yards and ", " .. s.yards .. " yd" or "")
end

-- Returns button text, detail text, secure action, and whether it can be pressed.
local function Describe(job, s)
  local step, who = job.step, s.drop and ns.Clean(s.drop.name:match("^%S+")) or "" -- first name, so it fits
  if step == "CONJURE" then
    return "Conjure " .. s.makeKind, s.toMake .. " full stack(s) to make", { "spell", s.make.spell }, true
  elseif step == "INVITE" then
    return "Invite " .. who, s.drop.invitedAt and "Invite sent, waiting for them to join" or "Group up so the portal works for them", nil, true
  elseif step == "LOST" then
    return "Invite again", "They left the group", nil, true
  elseif step == "WAITINVITE" then
    return "Waiting for invite", IsInGroup() and "They have a group: leave yours first" or "They have a group and will invite you", nil, false
  elseif step == "WAITCOME" then
    return "Waiting for them", "They come to you. Now: " .. Where(s), nil, false
  elseif step == "SCROLL" then
    return "Scroll to them", "Uses 1 Scroll of Liminal Passage. They must rest too", { "item", "item:" .. ns.ITEM_SCROLL, s.unit }, true
  elseif step == "TELEPORT" then
    return "Teleport", Where(s), { "spell", s.teleport }, true
  elseif step == "TRAVEL" then
    local hint = ns.ItemCount(ns.ITEM_SCROLL) > 0 and not IsResting() and ". Rest at an inn to use your scroll" or ""
    return "Set waypoint", Where(s) .. hint, nil, true
  elseif step == "TARGET" then
    return "Target " .. who, "Not in your group: stand close and target them", { "macro", "/targetexact " .. s.drop.name }, true
  elseif step == "TRADE" then
    return "Trade " .. who, s.drop.fee > 0 and "Price: " .. ns.Money(s.drop.fee) or "Nothing to pay", nil, true
  elseif step == "FILL" then
    return "Put items in trade", s.toPlace .. " stack(s) to add", nil, true
  elseif step == "WAITPAY" then
    local paid, fee = ns.trade.money or 0, s.drop.fee
    if fee == 0 then return "Press Accept in the trade", "Nothing to pay" .. (paid > 0 and ". Tip: " .. ns.Money(paid) or ""), nil, false end
    return "Press Accept in the trade", "They put in " .. UI.Tint(paid < fee and "red" or "gold", paid > 0 and ns.Money(paid) or "nothing") .. " of " .. ns.Money(fee), nil, false
  elseif step == "BUFF" then
    return "Buff " .. who, "Arcane Intellect", { "spell", ns.BestBuff(s.drop.level), s.unit }, true
  elseif step == "NORUNE" then
    return "No Rune of Portals", "Buy one at a reagent vendor", nil, false
  elseif step == "PORTAL" then
    return "Open portal", ns.CITIES[job.city].name .. ", " .. s.runes .. " rune(s) left", { "spell", ns.CITIES[job.city].portal }, true
  elseif step == "WAITPORTAL" then
    return "Portal is open", "Waiting for them to step through", nil, false
  elseif step == "WAITBUS" then
    return "Leaves in " .. ns.Clock(job.departs - s.now), #job.drops .. " of " .. job.seats .. " seats taken, " .. s.aboard .. " in the group", nil, false
  end
  local paid = 0
  for _, drop in ipairs(job.drops) do paid = paid + drop.paid end
  if job.kind == "bus" and s.aboard == 0 and not job.portalAt then return "Close the bus", "Nobody joined this time", nil, true end
  return "Finish", "Earned: " .. (paid > 0 and ns.Money(paid) or "nothing yet"), nil, true
end

local current
local function SetAction(action)
  local kind, value, unit = nil, nil, nil
  if action then kind, value, unit = action[1], action[2], action[3] end
  local key = tostring(kind) .. "/" .. tostring(value) .. "/" .. tostring(unit)
  if key == current then return end
  current = key
  main:SetAttribute("type", kind)
  main:SetAttribute("spell", kind == "spell" and value or nil)
  main:SetAttribute("item", kind == "item" and value or nil)
  main:SetAttribute("macrotext", kind == "macro" and value or nil)
  main:SetAttribute("unit", unit)
end
ns.bar = { frame = bar, main = main, Describe = Describe }

function ns.RefreshBar()
  if InCombatLockdown() then return end
  local job = ns.job
  if not job then
    SetAction(nil)
    bar:Hide()
    return
  end
  ns.UpdateJob()
  local label, info, action, enabled = Describe(job, job.state)
  SetAction(action)
  main:Label(label)
  main:SetEnabled(enabled)
  local bus = job.kind == "bus"
  title:SetText(bus and "Portal bus" or ns.Clean(job.who))
  waiting:SetText(#ns.queue > 0 and "+" .. #ns.queue .. " waiting" or "")
  price:SetText(ns.Money(job.fee))
  basket:SetText(bus and "To " .. ns.CITIES[job.city].name or ns.ShortBasket(job, job.people))
  detail:SetText(info)
  UI.Glide(reach, FAR[job.step] or 0.5, 0.25, function(v) reach:SetWidth(math.max(4, 352 * v)) end)
  if not bar:IsShown() then
    local p = ns.db.barPoint
    if p then bar:ClearAllPoints() bar:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    bar:Show()
  end
end

-- Secure steps act on their own; the plain ones run here, still inside the click.
main:SetScript("PostClick", function()
  if not InCombatLockdown() and ns.job then ns.DoStep() end
end)

local pending
local function Queue() -- many events can land in one frame; refresh once
  if pending then return end
  pending = true
  C_Timer.After(0, function() pending = nil ns.RefreshBar() end)
end
ns.On("JOB", Queue)
ns.On("TICK", function() if ns.job then ns.RefreshBar() end end)
ns.Event("BAG_UPDATE_DELAYED", Queue)
ns.Event("GROUP_ROSTER_UPDATE", Queue)
ns.Event("PLAYER_REGEN_DISABLED", function() bar:Hide() end)
ns.Event("PLAYER_REGEN_ENABLED", Queue)

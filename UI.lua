-- UI.lua: the window itself: header, tabs, pages. The pages live in Page*.lua.
local _, ns = ...
local UI = ns.UI
local C = UI.C

UI.W, UI.PAD = 520, 16
UI.IW = UI.W - 2 * UI.PAD -- inner width of a page
local HEIGHT, PAGE_TOP = 634, 116

local win
local pages = {}   -- [name] = { build, draw, frame }
local ORDER = { "Order", "Work", "Settings" }
local active = "Order"

-- Called by the page files.
function UI.Page(name, build, draw) pages[name] = { build = build, draw = draw } end

-- Pages ask for the height they need; the top edge stays where it is.
function UI.Fit(inner)
  local goal = inner and PAGE_TOP + inner + 12 or HEIGHT
  if win and win.goal ~= goal then
    win.goal = goal
    UI.Glide(win, goal, 0.16, function(v) win:SetHeight(v) end)
  end
end

-- Is this page on screen right now? Then an alert needs no pop-up.
function ns.Showing(name) return win ~= nil and win:IsShown() and active == name end

function UI.Draw(name)
  local page = pages[name]
  if win and win:IsShown() and active == name and page.frame then page.draw(page.frame) end
end

local function DrawHeader()
  if not win or not win:IsShown() then return end
  local text, color = nil, "blue"
  if ns.job then
    text = ns.job.kind == "bus" and "Portal bus running" or "Delivering to " .. ns.Clean(ns.job.who)
  elseif ns.order then
    text = ns.order.mage and "Your mage: " .. ns.Clean(ns.order.mage) or "Asking around..."
  elseif ns.onDuty then
    text, color = ns.paused and "Paused: " .. ns.paused or "You are on duty", ns.paused and "gold" or "blue"
  else
    local n = 0
    for _ in pairs(ns.mages) do n = n + 1 end
    text = n == 0 and "Looking for mages..." or n == 1 and "1 mage on duty" or n .. " mages on duty"
    color = n == 0 and "muted" or "blue"
  end
  win.status:SetText(text)
  win.dot:SetVertexColor(C[color][1], C[color][2], C[color][3])
end

local function ShowPage(name)
  active = name
  for _, key in ipairs(ORDER) do
    local page = pages[key]
    if key == name and not page.frame then
      page.frame = CreateFrame("Frame", nil, win)
      page.frame:SetPoint("TOPLEFT", UI.PAD, -PAGE_TOP)
      page.frame:SetPoint("BOTTOMRIGHT", -UI.PAD, 12)
      page.build(page.frame)
    end
    if page.frame then page.frame:SetShown(key == name) end
    win.tabs[key].color = key == name and "white" or nil
    win.tabs[key]:Tone(key == name and "white" or nil)
  end
  -- The marker slides to the chosen tab.
  local x = win.tabs[name].x
  UI.Glide(win.marker, x, 0.16, function(v)
    win.marker:ClearAllPoints()
    win.marker:SetPoint("TOPLEFT", win.track, "TOPLEFT", v, -3)
  end)
  UI.Draw(name)
end
ns.ShowPage = function(name) if win then ShowPage(name) end end

local function PlaceWindow()
  local p = ns.db.winPoint
  win:ClearAllPoints()
  if p and p[1] and p[2] then win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
  else win:SetPoint("TOP", UIParent, "TOP", 0, -64) end
end

local closeToken = 0
local function Build()
  win = CreateFrame("Frame", "DoorMageWindow", UIParent)
  win:SetSize(UI.W, HEIGHT)
  win:SetScale(ns.db.scale)
  win:SetFrameStrata("HIGH")
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    ns.db.winPoint = { self:GetLeft(), self:GetTop() }
    PlaceWindow()
  end)
  win.glide, win.goal = HEIGHT, HEIGHT
  PlaceWindow()
  win:Hide()
  tinsert(UISpecialFrames, "DoorMageWindow") -- Escape closes it

  local shadow = UI.Slice(win, "glow", "BACKGROUND", -8, 60, 34)
  shadow:Color(0, 0, 0, 0.85)
  UI.Slice(win, "round", "BACKGROUND", -7, 14):Color(C.bg)
  local head = UI.Picture(win, "header", UI.W - 2, 76, "BACKGROUND", -6)
  head:SetPoint("TOP", 0, -1)
  UI.Slice(win, "ring", "BORDER", 0, 14):Color(C.lineHi)

  local halo = UI.Picture(win, "radial", 130, 130, "BACKGROUND", -5)
  halo:SetPoint("CENTER", win, "TOPLEFT", 42, -36)
  halo:SetVertexColor(C.violet[1], C.violet[2], C.violet[3], 0.55)
  local logo = UI.Picture(win, "logo-m", 52, 52, "ARTWORK", 1)
  logo:SetPoint("TOPLEFT", 16, -10)
  local title = UI.Text(win, 20, "bold", "text")
  title:SetPoint("TOPLEFT", 80, -15)
  title:SetText("Door" .. UI.Tint("lilac", "Mage"))
  win.dot = UI.Picture(win, "round", 7, 7, "ARTWORK", 1)
  win.dot:SetPoint("TOPLEFT", 81, -45)
  win.status = UI.Line(win, 12, "regular", "muted", 330)
  win.status:SetPoint("LEFT", win.dot, "RIGHT", 6, 0)
  local close = UI.IconButton(win, "x", 28, { onClick = function() win:Hide() end })
  close:SetPoint("TOPRIGHT", -12, -12)

  win.track = CreateFrame("Frame", nil, win)
  win.track:SetSize(UI.IW, 32)
  win.track:SetPoint("TOPLEFT", UI.PAD, -76)
  UI.Panel(win.track, "deep", "line", 10)
  local each = (UI.IW - 6) / #ORDER
  win.marker = CreateFrame("Frame", nil, win.track)
  win.marker:SetSize(each, 26)
  win.marker:SetPoint("TOPLEFT", 3, -3)
  UI.Panel(win.marker, "softHi", "lineHi", 8)
  win.tabs = {}
  for i, name in ipairs(ORDER) do
    local tab = UI.Button(win.track, { text = name, w = each, h = 26, kind = "ghost", size = 13,
      icon = ({ Order = "storefront", Work = "magic-wand", Settings = "gear" })[name], onClick = function() ShowPage(name) end })
    tab.x = 3 + (i - 1) * each
    tab:SetPoint("TOPLEFT", tab.x, -3)
    tab:SetFrameLevel(win.marker:GetFrameLevel() + 2) -- words above the marker
    win.tabs[name] = tab
  end
  win.marker.glide = 3

  win:SetScript("OnShow", function()
    ns.windowOpen = true
    closeToken = closeToken + 1
    ns.WantNet("window", true)
    if IsInGuild() then ns.SendGuild("Q") end
    -- Join notices normally fill the list. If they stay silent, ask for the member list once.
    C_Timer.After(4, function() if ns.windowOpen and not next(ns.mages) then ns.AskAround() end end)
    DrawHeader()
    ShowPage(active)
  end)
  win:SetScript("OnHide", function()
    ns.windowOpen = false
    closeToken = closeToken + 1
    local mine = closeToken
    -- Stay a little, so opening and closing does not spam joins.
    C_Timer.After(30, function() if closeToken == mine then ns.WantNet("window", false) end end)
  end)
  if ns.IsMage() then active = "Work" end
end

function ns.ToggleWindow()
  if not win then Build() end
  win:SetShown(not win:IsShown())
end

function ns.SetScale(scale)
  ns.db.scale = math.max(0.7, math.min(1.4, scale))
  if win then win:SetScale(ns.db.scale) end
end

function ns.ResetPositions()
  ns.db.winPoint, ns.db.barPoint, ns.db.scale = nil, nil, 1
  if win then
    win:SetScale(1)
    PlaceWindow()
  end
  if not InCombatLockdown() then
    ns.bar.frame:ClearAllPoints()
    ns.bar.frame:SetPoint("CENTER", 462, -150)
  end
  ns.Print("Windows are back in the middle.")
end

local function DrawFor(name) return function() DrawHeader() UI.Draw(name) end end
ns.On("MARKET", DrawFor("Order"))
ns.On("ORDER", DrawFor("Order"))
ns.On("REQUESTS", DrawFor("Work"))
ns.On("JOB", DrawFor("Work"))
ns.On("TICK", function() -- countdowns and distances
  if win and win:IsShown() and (ns.order or #ns.Buses() > 0) then UI.Draw("Order") end
end)
ns.Event("GROUP_ROSTER_UPDATE", DrawFor("Order"))

-- Skin.lua: the look. Colors from the logo, own font and icons, and every
-- building block the windows are made of. No Blizzard templates here.
local _, ns = ...

local MEDIA = "Interface\\AddOns\\DoorMage\\Media\\"
local UI = {}
ns.UI = UI

local function Hex(code, a)
  return { tonumber(code:sub(1, 2), 16) / 255, tonumber(code:sub(3, 4), 16) / 255, tonumber(code:sub(5, 6), 16) / 255, a or 1 }
end

local C = {
  bg = Hex("0d0a1e", 0.98), deep = Hex("080614"), card = Hex("1a1436"), cardHi = Hex("261c50"),
  soft = Hex("2e2260"), softHi = Hex("43318c"), line = Hex("3b2b70"), lineHi = Hex("6a46c8"),
  violet = Hex("a138f1"), lilac = Hex("c9a2ff"), blue = Hex("55b0fb"), cyan = Hex("93e8fc"),
  gold = Hex("fdb95a"), red = Hex("ff5c72"),
  text = Hex("f4eeff"), muted = Hex("ab9fd0"), dim = Hex("71668f"), black = Hex("000000"), white = Hex("ffffff"),
}
UI.C = C

-- Color code for part of a text: UI.Tint("gold", "1g 50s")
local codes = {}
for name, c in pairs(C) do codes[name] = ("|cff%02x%02x%02x"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5) end
function UI.Tint(name, text) return codes[name] .. text .. "|r" end

local function Mix(a, b, t)
  local a4, b4 = a[4] or 1, b[4] or 1
  return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a4 + (b4 - a4) * t
end
local function Fade(c, a) return { c[1], c[2], c[3], a } end
UI.Fade = Fade

---------------------------------------------------------------- motion
-- One driver moves every running value and sleeps when nothing moves.
local moving = {}
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self, elapsed)
  local done
  for key, m in pairs(moving) do
    local step = elapsed * m.speed
    if math.abs(m.goal - m.value) <= step then
      m.value = m.goal
      done = done or {}
      done[#done + 1] = key
    else
      m.value = m.value + (m.goal > m.value and step or -step)
    end
    m.fn(m.value)
  end
  for _, key in ipairs(done or {}) do moving[key] = nil end
  if not next(moving) then self:Hide() end
end)

-- Moves the value stored on key from where it is to goal, calling fn on the way.
function UI.Glide(key, goal, seconds, fn)
  local value = moving[key] and moving[key].value or key.glide or 0
  key.glide = goal
  moving[key] = { value = value, goal = goal, speed = math.max(0.001, math.abs(goal - value)) / seconds, fn = fn }
  driver:Show()
end

---------------------------------------------------------------- text
local FONTS = { regular = "Rubik-Regular.ttf", medium = "Rubik-Medium.ttf", bold = "Rubik-SemiBold.ttf" }
local locale = GetLocale()
local OWN_FONT = not (locale == "koKR" or locale == "zhCN" or locale == "zhTW") -- Rubik has no such letters

function UI.SetFont(region, size, weight)
  region:SetFontObject("GameFontHighlight") -- a working font first, in case ours can't load
  if OWN_FONT then region:SetFont(MEDIA .. "Fonts\\" .. FONTS[weight or "regular"], size, "") end
end

function UI.Text(parent, size, weight, color, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  UI.SetFont(fs, size, weight)
  fs:SetShadowColor(0, 0, 0, 0)
  fs:SetJustifyH("LEFT")
  local c = C[color or "text"]
  fs:SetTextColor(c[1], c[2], c[3])
  return fs
end

-- One line that ends in "..." instead of growing.
function UI.Line(parent, size, weight, color, width)
  local fs = UI.Text(parent, size, weight, color)
  fs:SetWidth(width)
  fs:SetWordWrap(false)
  return fs
end

function UI.Caption(parent, text, x, y)
  local fs = UI.Text(parent, 10, "medium", "muted")
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetText(text)
  return fs
end

---------------------------------------------------------------- pictures
-- Nine pieces of one picture, so rounded corners keep their shape at any size.
-- corner = size on screen, cu and cv = corner share of the picture, out = overhang.
function UI.Slice(parent, file, layer, sub, corner, out, cu, cv)
  cu, cv, out = cu or 0.4375, cv or 0.4375, out or 0
  local us, vs = { 0, cu, 1 - cu, 1 }, { 0, cv, 1 - cv, 1 }
  local p = {}
  for row = 1, 3 do
    for col = 1, 3 do
      local t = parent:CreateTexture(nil, layer, nil, sub)
      t:SetTexture(MEDIA .. file .. ".tga")
      t:SetTexCoord(us[col], us[col + 1], vs[row], vs[row + 1])
      p[(row - 1) * 3 + col] = t
    end
  end
  for i, point in pairs({ [1] = "TOPLEFT", [3] = "TOPRIGHT", [7] = "BOTTOMLEFT", [9] = "BOTTOMRIGHT" }) do
    p[i]:SetSize(corner, corner)
    p[i]:SetPoint(point, parent, point, (i == 1 or i == 7) and -out or out, i <= 3 and out or -out)
  end
  local function Fill(i, a, aPoint, b, bPoint)
    p[i]:SetPoint("TOPLEFT", p[a], aPoint)
    p[i]:SetPoint("BOTTOMRIGHT", p[b], bPoint)
  end
  Fill(2, 1, "TOPRIGHT", 3, "BOTTOMLEFT")    -- top
  Fill(4, 1, "BOTTOMLEFT", 7, "TOPRIGHT")    -- left
  Fill(5, 1, "BOTTOMRIGHT", 9, "TOPLEFT")    -- middle
  Fill(6, 3, "BOTTOMLEFT", 9, "TOPRIGHT")    -- right
  Fill(8, 7, "TOPRIGHT", 9, "BOTTOMLEFT")    -- bottom
  local slice = { parts = p }
  function slice:Color(r, g, b, a)
    if type(r) == "table" then r, g, b, a = r[1], r[2], r[3], r[4] end
    for i = 1, 9 do p[i]:SetVertexColor(r, g, b, a or 1) end
  end
  function slice:SetShown(on) for i = 1, 9 do p[i]:SetShown(on) end end
  return slice
end

function UI.Icon(parent, name, size, color, layer, sub)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 2)
  t:SetSize(size, size)
  function t:Use(icon) t:SetTexture(MEDIA .. "Icons\\" .. icon .. (size <= 18 and "-s.tga" or ".tga")) end
  function t:Color(c) c = type(c) == "table" and c or C[c] t:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
  t:Use(name)
  t:Color(color or "text")
  return t
end

function UI.Picture(parent, file, w, h, layer, sub)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  t:SetTexture(MEDIA .. file .. ".tga")
  t:SetSize(w, h)
  return t
end

-- Rounded panel: fill, outline, and a glow that is off until asked for.
function UI.Panel(frame, fill, line, corner)
  frame.fill = UI.Slice(frame, "round", "BACKGROUND", 0, corner or 10)
  frame.fill:Color(C[fill or "card"])
  frame.ring = UI.Slice(frame, "ring", "BORDER", 0, corner or 10)
  frame.ring:Color(C[line or "line"])
  return frame
end

function UI.Card(parent, x, y, w, h, fill, line)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  f:SetPoint("TOPLEFT", x, y)
  return UI.Panel(f, fill, line)
end

local function Glow(frame, size, color, alpha)
  local g = UI.Slice(frame, "glow", "BACKGROUND", -4, size, size * 0.6)
  g:Color(Fade(C[color], alpha or 0))
  return g
end
UI.Glow = Glow

---------------------------------------------------------------- tooltip
local tip
function UI.Tip(owner, text)
  if not tip then
    tip = CreateFrame("Frame", nil, UIParent)
    tip:SetFrameStrata("TOOLTIP")
    tip:SetClampedToScreen(true)
    UI.Panel(tip, "deep", "lineHi", 8)
    tip.text = UI.Text(tip, 11, "regular", "text")
    tip.text:SetPoint("TOPLEFT", 10, -8)
  end
  if not text or text == "" then tip:Hide() return end
  tip.text:SetWidth(0)
  tip.text:SetText(text)
  local w = tip.text:GetStringWidth()
  if w > 230 then w = 230 tip.text:SetWidth(230) end
  tip:SetSize(w + 20, tip.text:GetStringHeight() + 16)
  tip:ClearAllPoints()
  tip:SetPoint("BOTTOM", owner, "TOP", 0, 6)
  tip:Show()
end
local function ShowTip(self) if self.tip then UI.Tip(self, type(self.tip) == "function" and self.tip() or self.tip) end end
local function HideTip() if tip then tip:Hide() end end

---------------------------------------------------------------- buttons
-- primary: the one thing to press. soft: normal. ghost: quiet. danger: ends something.
local KINDS = {
  primary = { text = "white" },
  soft = { fill = C.soft, over = C.softHi, line = C.line, lineOver = C.lineHi, text = "text" },
  ghost = { fill = Fade(C.soft, 0), over = C.soft, text = "muted", textOver = "text" },
  danger = { fill = Fade(C.red, 0.10), over = Fade(C.red, 0.28), text = "red", textOver = "white" },
}

local function Paint(b)
  local k, t, on = KINDS[b.look], b.hover or 0, b:IsEnabled()
  if b.look == "primary" then
    b.hot:SetShown(on)
    b.fill:SetShown(not on)
    b.shine:SetVertexColor(1, 1, 1, on and t * 0.16 or 0)
    b.halo:Color(Fade(C.violet, on and 0.25 + t * 0.45 or 0))
  else
    b.fill:Color(Mix(on and k.fill or Fade(k.fill, k.fill[4] * 0.4), k.over, on and t or 0))
    if b.ring then b.ring:Color(Mix(on and k.line or Fade(k.line, 0.4), k.lineOver, on and t or 0)) end
  end
  local c = on and (t > 0.5 and k.textOver or b.color or k.text) or "dim"
  b.label:SetTextColor(C[c][1], C[c][2], C[c][3])
  if b.icon then b.icon:Color(on and (b.iconColor and t <= 0.5 and b.iconColor or c) or "dim") end
end

-- o: text, icon, kind, w, h, size, onClick, tip, name, template, corner
function UI.Button(parent, o)
  local b = CreateFrame("Button", o.name, parent, o.template)
  b:SetSize(o.w, o.h or 28)
  b.look, b.tip = o.kind or "soft", o.tip
  local corner = o.corner or 8
  b.fill = UI.Slice(b, "round", "BACKGROUND", 1, corner)
  if b.look == "primary" then
    b.fill:Color(C.cardHi)
    b.halo = Glow(b, 22, "violet", 0)
    b.hot = UI.Slice(b, "primary", "BACKGROUND", 2, corner, 0, 0.125, 0.5)
    b.shine = b:CreateTexture(nil, "BACKGROUND", nil, 3)
    b.shine:SetPoint("TOPLEFT", 3, -3)
    b.shine:SetPoint("BOTTOMRIGHT", -3, 3)
    b.shine:SetColorTexture(1, 1, 1, 1)
    b.shine:SetBlendMode("ADD")
  elseif b.look == "soft" then
    b.ring = UI.Slice(b, "ring", "BORDER", 0, corner)
  end
  b.label = UI.Text(b, o.size or 12, "medium", "text")
  b:SetFontString(b.label)
  b:SetPushedTextOffset(0, -1)
  if o.icon then
    b.icon = UI.Icon(b, o.icon, o.iconSize or 14)
    b.iconColor = o.iconColor
  end
  function b:Place() -- icon and text sit in the middle together
    self.label:ClearAllPoints()
    if self.icon then self.icon:ClearAllPoints() end
    local has = (self:GetText() or "") ~= ""
    if self.icon and has then
      self.label:SetPoint("CENTER", self.icon:GetWidth() / 2 + 3, 0)
      self.icon:SetPoint("RIGHT", self.label, "LEFT", -6, 0)
    else
      self.label:SetPoint("CENTER")
      if self.icon then self.icon:SetPoint("CENTER") end
    end
  end
  function b:Label(text)
    if self:GetText() ~= text then self:SetText(text) self:Place() end
  end
  function b:Tone(color) -- lasting color, for example gold for a favourite
    self.color, self.iconColor = color, color
    Paint(self)
  end
  b:SetText(o.text or "")
  b:Place()
  local function Hover(goal)
    UI.Glide(b, goal, 0.12, function(v) b.hover = v Paint(b) end)
  end
  b:SetMotionScriptsWhileDisabled(true)
  b:SetScript("OnEnter", function(self) Hover(1) ShowTip(self) end)
  b:SetScript("OnLeave", function() Hover(0) HideTip() end)
  b:SetScript("OnHide", function() UI.Glide(b, 0, 0.01, function(v) b.hover = v Paint(b) end) HideTip() end)
  b:SetScript("OnEnable", Paint)
  b:SetScript("OnDisable", Paint)
  if o.onClick then b:SetScript("OnClick", o.onClick) end
  Paint(b)
  return b
end

function UI.IconButton(parent, icon, size, o)
  o = o or {}
  o.icon, o.w, o.h, o.kind = icon, size, size, o.kind or "ghost"
  o.iconSize = o.iconSize or math.floor(size * 0.55)
  return UI.Button(parent, o)
end

---------------------------------------------------------------- switch
function UI.Switch(parent, text, onClick, tipText)
  local s = CreateFrame("Button", nil, parent)
  s:SetSize(34, 18)
  s.tip = tipText
  s.fill = UI.Slice(s, "round", "BACKGROUND", 1, 9)
  s.ring = UI.Slice(s, "ring", "BORDER", 0, 9)
  s.knob = UI.Picture(s, "round", 12, 12, "ARTWORK", 1)
  s.label = UI.Text(s, 12, "regular", "text")
  s.label:SetPoint("LEFT", s, "RIGHT", 8, 0)
  local function Draw(v)
    s.at = v
    s.fill:Color(Mix(C.deep, C.violet, v))
    s.ring:Color(Mix(C.line, C.lilac, v))
    s.knob:ClearAllPoints()
    s.knob:SetPoint("LEFT", 3 + 16 * v, 0)
    local c = C[s:IsEnabled() and (v > 0.5 and "white" or "muted") or "dim"]
    s.knob:SetVertexColor(c[1], c[2], c[3])
    local l = C[s:IsEnabled() and "text" or "dim"]
    s.label:SetTextColor(l[1], l[2], l[3])
  end
  function s:Set(on, instantly)
    on = on and true or false
    if on == self.on and not instantly then Draw(self.at or 0) return end
    self.on = on
    if instantly or not self:IsVisible() then self.glide = on and 1 or 0 Draw(on and 1 or 0)
    else UI.Glide(self, on and 1 or 0, 0.14, Draw) end
  end
  function s:Text(words)
    self.label:SetText(words)
    self:SetHitRectInsets(0, -(self.label:GetStringWidth() + 10), -4, -4) -- the words are clickable too
  end
  s:Text(text or "")
  s:SetMotionScriptsWhileDisabled(true)
  s:SetScript("OnEnter", ShowTip)
  s:SetScript("OnLeave", HideTip)
  s:SetScript("OnEnable", function() Draw(s.at or 0) end)
  s:SetScript("OnDisable", function() Draw(s.at or 0) end)
  s:SetScript("OnClick", function() s:Set(not s.on) onClick(s.on) end)
  s:Set(false, true)
  return s
end

---------------------------------------------------------------- tiles you pick
function UI.Tile(parent, icon, text, w, h, onClick, tipText)
  local t = CreateFrame("Button", nil, parent)
  t:SetSize(w, h)
  t.tip = tipText
  t.halo = Glow(t, 26, "violet", 0)
  UI.Panel(t, "card", "line")
  t.icon = UI.Icon(t, icon, h >= 40 and 22 or 16, "muted")
  t.icon:SetPoint("LEFT", h >= 40 and 14 or 10, 0)
  t.name = UI.Text(t, h >= 40 and 13 or 12, "medium", "text")
  t.name:SetPoint("LEFT", t.icon, "RIGHT", h >= 40 and 10 or 7, 0)
  t.name:SetText(text)
  t:SetText(text)
  t.pick, t.hover = 0, 0
  local function Draw()
    local on, v = t:IsEnabled(), math.max(t.pick, t.hover * 0.45)
    t.fill:Color(Mix(C.card, C.softHi, v))
    t.ring:Color(Mix(C.line, C.violet, v))
    t.halo:Color(Fade(C.violet, t.pick * 0.5))
    t.icon:Color(t.pick > 0.5 and "cyan" or on and "lilac" or "dim")
    local c = C[(on or t.pick > 0.5) and "text" or "dim"]
    t.name:SetTextColor(c[1], c[2], c[3])
  end
  local pick, hover = {}, {}
  function t:Pick(on)
    if on == self.picked then Draw() return end
    self.picked = on
    UI.Glide(pick, on and 1 or 0, 0.14, function(v) t.pick = v Draw() end)
  end
  t:SetMotionScriptsWhileDisabled(true)
  t:SetScript("OnEnter", function(self) UI.Glide(hover, 1, 0.12, function(v) t.hover = v Draw() end) ShowTip(self) end)
  t:SetScript("OnLeave", function() UI.Glide(hover, 0, 0.12, function(v) t.hover = v Draw() end) HideTip() end)
  t:SetScript("OnEnable", Draw)
  t:SetScript("OnDisable", Draw)
  t:SetScript("OnClick", onClick)
  Draw()
  return t
end

---------------------------------------------------------------- number box
function UI.Input(parent, w, h, onSave)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, h)
  UI.Panel(e, "deep", "line", 7)
  UI.SetFont(e, 12, "medium")
  e:SetTextColor(C.text[1], C.text[2], C.text[3])
  e:SetTextInsets(9, 6, 0, 0)
  e:SetAutoFocus(false)
  e:SetNumeric(true)
  e:SetMaxLetters(5)
  e:SetScript("OnEditFocusGained", function(self) self.ring:Color(C.violet) self:HighlightText() end)
  e:SetScript("OnEditFocusLost", function(self) self.ring:Color(C.line) self:HighlightText(0, 0) onSave(self) end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return e
end

---------------------------------------------------------------- list with a slim scrollbar
function UI.List(parent, x, y, w, count, rowH, gap, build)
  local list = CreateFrame("Frame", nil, parent)
  list:SetSize(w, count * (rowH + gap) - gap)
  list:SetPoint("TOPLEFT", x, y)
  list.rows, list.items, list.at = {}, {}, 0
  for i = 1, count do
    local row = CreateFrame("Frame", nil, list)
    row:SetSize(w, rowH)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * (rowH + gap))
    UI.Panel(row, "card", "line")
    build(row)
    row:Hide()
    list.rows[i] = row
  end
  list.thumb = list:CreateTexture(nil, "ARTWORK", nil, 1)
  list.thumb:SetSize(3, 30)
  list.thumb:SetColorTexture(C.lineHi[1], C.lineHi[2], C.lineHi[3], 1)
  list.empty = UI.Text(list, 12, "regular", "muted")
  list.empty:SetPoint("TOP", 0, -46)
  list.empty:SetWidth(w - 80)
  list.empty:SetJustifyH("CENTER")
  list.emptyIcon = UI.Icon(list, "spiral", 26, "lineHi")
  list.emptyIcon:SetPoint("BOTTOM", list.empty, "TOP", 0, 8)
  function list:Draw()
    local over = math.max(0, #self.items - count)
    self.at = math.max(0, math.min(over, self.at))
    for i, row in ipairs(self.rows) do
      local item = self.items[i + self.at]
      row:SetShown(item ~= nil)
      if item then item(row) end
    end
    self.thumb:SetShown(over > 0)
    if over > 0 then
      local h, full = math.max(20, self:GetHeight() * count / #self.items), self:GetHeight()
      self.thumb:SetHeight(h)
      self.thumb:ClearAllPoints()
      self.thumb:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, -(full - h) * self.at / over)
    end
    self.empty:SetShown(#self.items == 0)
    self.emptyIcon:SetShown(#self.items == 0)
  end
  -- items: one function per line that fills the row it gets
  function list:Fill(items, emptyText)
    self.items = items
    self.empty:SetText(emptyText or "")
    self:Draw()
  end
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(self, delta) self.at = self.at - delta self:Draw() end)
  return list
end

---------------------------------------------------------------- a row for people: badge, two lines, price, buttons
function UI.PersonRow(row)
  row.badge = UI.Picture(row, "round", 32, 32, "ARTWORK", 0)
  row.badge:SetPoint("LEFT", 10, 0)
  row.icon = UI.Icon(row, "magic-wand", 18, "lilac")
  row.icon:SetPoint("CENTER", row.badge)
  row.top = UI.Line(row, 13, "medium", "text", 250)
  row.top:SetPoint("TOPLEFT", 52, -9)
  row.sub = UI.Line(row, 11, "regular", "muted", 250)
  row.sub:SetPoint("TOPLEFT", 52, -27)
  row.side = UI.IconButton(row, "x", 26)
  row.side:SetPoint("RIGHT", -8, 0)
  row.button = UI.Button(row, { text = "", w = 72, h = 28 })
  row.price = UI.Text(row, 13, "bold", "gold")
  row.price:SetJustifyH("RIGHT")
end

-- o: icon, tint, top, sub, price, label, enabled, onClick, side = { icon, onClick, color, tip }
function UI.FillPerson(row, o)
  local c = C[o.tint or "violet"]
  row.badge:SetVertexColor(c[1], c[2], c[3], 0.18)
  row.icon:Use(o.icon)
  row.icon:Color(o.tint == "violet" and "lilac" or o.tint or "lilac")
  row.top:SetText(o.top)
  row.sub:SetText(o.sub or "")
  row.price:SetText(o.price or "")
  row.button:Label(o.label or "")
  row.button:SetShown(o.label ~= nil)
  row.button:SetEnabled(o.enabled and true or false)
  row.button:SetScript("OnClick", o.onClick)
  row.side:SetShown(o.side ~= nil)
  local edge = o.side and -40 or -10
  row.button:ClearAllPoints()
  row.button:SetPoint("RIGHT", edge, 0)
  row.price:ClearAllPoints()
  row.price:SetPoint("RIGHT", o.label and edge - 82 or edge - 6, 0)
  if o.side then
    row.side.icon:Use(o.side[1])
    row.side:SetScript("OnClick", o.side[2])
    row.side.tip = o.side[4]
    row.side:Tone(o.side[3] or "muted")
  end
end

---------------------------------------------------------------- progress: dots with a line
function UI.Steps(parent, count, w)
  local s = CreateFrame("Frame", nil, parent)
  s:SetSize(w, 46)
  s.dots = {}
  local gap = (w - 72) / (count - 1)
  for i = 1, count do
    local d = { x = 36 + (i - 1) * gap }
    if i > 1 then
      d.line = s:CreateTexture(nil, "BACKGROUND", nil, 1)
      d.line:SetSize(gap - 34, 2)
      d.line:SetPoint("CENTER", s, "TOPLEFT", d.x - gap / 2, -13)
    end
    d.halo = UI.Picture(s, "radial", 58, 58, "BACKGROUND", 2)
    d.halo:SetPoint("CENTER", s, "TOPLEFT", d.x, -13)
    d.halo:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 0.7)
    d.disc = UI.Picture(s, "round", 26, 26, "ARTWORK", 0)
    d.disc:SetPoint("CENTER", s, "TOPLEFT", d.x, -13)
    d.icon = UI.Icon(s, "check", 14, "text")
    d.icon:SetPoint("CENTER", d.disc)
    d.label = UI.Text(s, 10, "medium", "muted")
    d.label:SetPoint("TOP", s, "TOPLEFT", d.x, -32)
    s.dots[i] = d
  end
  -- plan: { icon, label } per dot; at: the dot in progress
  function s:Go(plan, at)
    for i, d in ipairs(self.dots) do
      local done, now = i < at, i == at
      local c = done and C.violet or now and C.blue or C.soft
      d.disc:SetVertexColor(c[1], c[2], c[3])
      d.halo:SetShown(now)
      d.icon:Use(done and "check" or plan[i][1])
      d.icon:Color((done or now) and "white" or "dim")
      d.label:SetText(plan[i][2])
      local l = C[now and "text" or done and "lilac" or "dim"]
      d.label:SetTextColor(l[1], l[2], l[3])
      if d.line then
        local k = i <= at and C.violet or C.soft
        d.line:SetColorTexture(k[1], k[2], k[3], 1)
      end
    end
  end
  return s
end

-- Turning portal swirl for "please wait".
function UI.Spinner(parent, size)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  local glow = UI.Picture(f, "radial", size * 2.2, size * 2.2, "BACKGROUND", 1)
  glow:SetPoint("CENTER")
  glow:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 0.5)
  f.icon = UI.Icon(f, "spiral", size, "cyan")
  f.icon:SetPoint("CENTER")
  local angle = 0
  f:SetScript("OnUpdate", function(_, elapsed)
    angle = (angle - elapsed * 2.4) % (2 * math.pi)
    f.icon:SetRotation(angle)
  end)
  return f
end

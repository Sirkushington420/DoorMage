-- Minimap.lua: the logo on the minimap. Drag it around the edge.
local _, ns = ...
local UI = ns.UI

local button
local function Place()
  local angle = math.rad(ns.db.minimapAngle)
  local radius = Minimap:GetWidth() / 2 + 8
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function FollowMouse()
  local mx, my = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  local x, y = GetCursorPosition()
  ns.db.minimapAngle = math.deg(math.atan2(y / scale - my, x / scale - mx)) % 360
  Place()
end

function ns.ShowMinimapButton(on)
  if on and not button then
    button = CreateFrame("Button", "DoorMageMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    local halo = UI.Picture(button, "radial", 58, 58, "BACKGROUND", 0)
    halo:SetPoint("CENTER")
    halo:SetVertexColor(UI.C.violet[1], UI.C.violet[2], UI.C.violet[3], 0.6)
    local edge = UI.Slice(button, "round", "BACKGROUND", 1, 16)
    edge:Color(UI.C.lineHi)
    local logo = UI.Picture(button, "round-logo", 28, 28, "ARTWORK", 0)
    logo:SetPoint("CENTER")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", function(_, mouse)
      if mouse == "RightButton" and ns.IsMage() then ns.SetDuty(not ns.onDuty) else ns.ToggleWindow() end
    end)
    button:SetScript("OnDragStart", function(self) UI.Tip(self, nil) self:SetScript("OnUpdate", FollowMouse) end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self)
      edge:Color(UI.C.cyan)
      UI.Tip(self, "DoorMage\n" .. UI.Tint("muted", "Click: open" .. (ns.IsMage() and "\nRight click: duty on or off" or "") .. "\nDrag: move"))
    end)
    button:SetScript("OnLeave", function(self) edge:Color(UI.C.lineHi) UI.Tip(self, nil) end)
    Place()
  end
  if button then button:SetShown(on) end
end

ns.On("STARTED", function() ns.ShowMinimapButton(ns.db.minimap) end)
